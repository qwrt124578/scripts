--[[
    BCNK | 致命猴子 / Fatal Apes — v4.3 重制版
    ------------------------------------------------------------------
    - 图片加载改为本地缓存优先 + 后台异步回填，主线程不再被 HttpGet 卡住
    - 删除“自动”页；扫描固定自动运行，不再暴露扫描间隔
    - 新增“移动”页：修改移速 / 穿墙（Noclip）
    - 配置目录自动创建；新增保存配置 / 卸载脚本按钮
    - ESP 容器与相机空值保护；全图 Descendants 缓存 3 秒，降低扫描开销
    - 保留原版：深度扫描、五类 ESP、最近目标、TP、一键刷钱、子宇宙记录
]]

local IslandAPI = (function()

-- BCNK 品牌（构建时注入）
local BCNK_BRAND_TITLE = "BNCK"
local BCNK_BRAND_SUB = "致命猴子"

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

--==================== 外观常量 ====================
local S = {
	CompactSize = Vector2.new(190, 32),
	ExpandedSize = Vector2.new(300, 66),
	PanelW = 580,
	PanelH = 360,
	LoaderW = 420,
	LoaderH = 230,
	CornerRadius = 38,
	TopOffset = 10,

	IslandColor = Color3.new(0, 0, 0),
	PanelColor = Color3.fromRGB(16, 17, 22),
	RowColor = Color3.fromRGB(12, 13, 18),
	TextPrimary = Color3.fromRGB(245, 245, 247),
	TextSecondary = Color3.fromRGB(152, 152, 158),
	Accent = Color3.fromRGB(124, 58, 237),
	AccentBlue = Color3.fromRGB(37, 99, 235),
	Green = Color3.fromRGB(34, 197, 94),

	Ease = Enum.EasingStyle.Quint,
	Duration = 0.38,
}

local IMAGES = {
	Loader = "https://raw.githubusercontent.com/951357nvjn/background/refs/heads/main/1.jpg",
	PanelPool = {
		"https://raw.githubusercontent.com/951357nvjn/background/refs/heads/main/1.jpg",
		"https://raw.githubusercontent.com/951357nvjn/background/refs/heads/main/3.jpg",
		"https://raw.githubusercontent.com/951357nvjn/background/refs/heads/main/4.jpg",
	},
}

local FALLBACK_ASSET = "rbxassetid://10292092406"

--==================== 清理旧实例 ====================
for _, guiObj in ipairs(PlayerGui:GetChildren()) do
	if guiObj:IsA("ScreenGui") then
		local n = guiObj.Name
		if n == "DynamicIsland" or n == "IslandUI" or n == "DynamicIslandUI"
			or n == "BCNK_Island" or tostring(n):find("DynamicIsland") or tostring(n):find("IslandUI") then
			pcall(function() guiObj:Destroy() end)
		end
	end
end

--==================== 图片资源（本地缓存优先 / 远程异步回填，主流程零阻塞） ====================
-- 卡死原因：原版在脚本顶层同步 game:HttpGet 拉 raw.githubusercontent 的图，
-- 该域名在国内经常长时间无响应，而 HttpGet 本身不给超时，整条加载线程就死等，
-- 表现为“执行后一直卡在加载”。现在改成：建 UI 时只读本地缓存，没有就立刻用内置图；
-- 远程下载丢到独立线程，什么时候回来什么时候换图，永远不挡主流程。
local ENABLE_REMOTE_IMAGES = true   -- 想彻底断网改成 false
local IMAGE_TIMEOUT = 8             -- 单次下载超过这个秒数只记日志，不再等它
local IMAGE_RETRY = 1               -- 失败重试次数
local IMAGE_DIR = "BNCK"
local IMAGE_EXTS = { ".png", ".jpg", ".jpeg", ".webp" }

local imageAssetCache = {}
local imageFetching = {}
local imageAssetByUrl = {}

local function imageAssetApi()
	return getcustomasset or getsynasset
end

local function imageDirReady()
	if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
		return false
	end
	if isfolder(IMAGE_DIR) then
		return true
	end
	return pcall(makefolder, IMAGE_DIR)
end

local function imageExtFor(url)
	local ext = tostring(url or ""):match("%.(%a+)%s*$")
	ext = ext and ("." .. ext:lower()) or ".png"
	for _, e in ipairs(IMAGE_EXTS) do
		if e == ext then
			return ext
		end
	end
	return ".png"
end

-- 只读本地：不联网、不写盘
local function localImageAsset(key)
	local cached = imageAssetCache[key]
	if cached then
		return cached
	end
	local api = imageAssetApi()
	if not (api and type(isfile) == "function") then
		return nil
	end
	for _, ext in ipairs(IMAGE_EXTS) do
		local path = IMAGE_DIR .. "/" .. key .. ext
		if isfile(path) then
			local ok, asset = pcall(api, path)
			if ok and typeof(asset) == "string" and asset ~= "" then
				imageAssetCache[key] = asset
				return asset
			end
		end
	end
	return nil
end

-- 同步取图：只管本地缓存和内置图，绝不阻塞
local function resolveImageAsset(url, key)
	return localImageAsset(key) or FALLBACK_ASSET
end

-- 异步拉图：独立线程下载，成功后写盘并把 asset 回填给控件
local function queueImageFetch(url, key, apply)
	if not ENABLE_REMOTE_IMAGES then
		return
	end
	if type(url) ~= "string" or not url:match("^https?://") then
		return
	end
	if imageAssetCache[key] then
		if apply then
			pcall(apply, imageAssetCache[key])
		end
		return
	end
	if imageAssetByUrl[url] then
		if apply then
			pcall(apply, imageAssetByUrl[url])
		end
		return
	end
	if imageFetching[key] then
		return
	end
	if not (imageDirReady() and type(writefile) == "function" and imageAssetApi()) then
		return
	end

	imageFetching[key] = true
	local ext = imageExtFor(url)
	local path = IMAGE_DIR .. "/" .. key .. ext

	-- 看门狗：只负责提示，下载线程被 HttpGet 拖住也不会影响任何人
	task.delay((IMAGE_TIMEOUT * (IMAGE_RETRY + 1)) + 2, function()
		if imageFetching[key] then
			warn("[BNCK] 背景图仍在等待响应，已继续使用内置图: " .. tostring(key))
		end
	end)

	task.spawn(function()
		for attempt = 0, IMAGE_RETRY do
			local body
			local ok = pcall(function()
				body = game:HttpGet(url)
			end)
			if ok and typeof(body) == "string" and #body > 100 then
				local saved = pcall(writefile, path, body)
				local asset = saved and localImageAsset(key) or nil
				if not asset then
					local apiOk, a = pcall(imageAssetApi(), path)
					if apiOk and typeof(a) == "string" and a ~= "" then
						asset = a
					end
				end
				if asset then
					imageAssetCache[key] = asset
					imageAssetByUrl[url] = asset
					imageFetching[key] = nil
					if apply then
						pcall(apply, asset)
					end
					return
				end
			end
			if attempt < IMAGE_RETRY then
				task.wait(1)
			end
		end
		imageFetching[key] = nil
		warn("[BNCK] 背景图下载失败，已使用内置图: " .. tostring(key))
	end)
end

--==================== 基础构造helper ====================
local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(radius or 0, radius == nil and 0 or 10)
	c.Parent = parent
	return c
end

local function roundCorner(parent, px)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px or 10)
	c.Parent = parent
	return c
end

local function label(parent, opts)
	opts = opts or {}
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = opts.pos or UDim2.new(0, 0, 0, 0)
	l.Size = opts.size or UDim2.new(1, 0, 1, 0)
	l.Font = opts.font or Enum.Font.Gotham
	l.TextSize = opts.textSize or 14
	l.TextColor3 = opts.color or S.TextPrimary
	l.TextXAlignment = opts.align or Enum.TextXAlignment.Left
	l.TextYAlignment = opts.valign or Enum.TextYAlignment.Center
	l.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	l.TextStrokeTransparency = opts.stroke == nil and 0.55 or opts.stroke
	l.TextWrapped = opts.wrap or false
	l.RichText = false
	l.Text = opts.text or ""
	l.Parent = parent
	return l
end

--==================== Gui 骨架 ====================
local gui = Instance.new("ScreenGui")
gui.Name = "BCNK_Island"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = PlayerGui

--==================== 时钟胶囊 ====================
local island = Instance.new("Frame")
island.Name = "Island"
island.Visible = false
island.AnchorPoint = Vector2.new(0.5, 0)
island.Position = UDim2.new(0.5, 0, 0, S.TopOffset)
island.Size = UDim2.new(0, S.CompactSize.X, 0, S.CompactSize.Y)
island.BackgroundColor3 = S.IslandColor
island.BorderSizePixel = 0
island.ClipsDescendants = true
island.Active = false
island.ZIndex = 10
island.Parent = gui
roundCorner(island, S.CornerRadius)

local islandScale = Instance.new("UIScale")
islandScale.Scale = 1
islandScale.Parent = island

local leading = Instance.new("Frame")
leading.Name = "Leading"
leading.BackgroundTransparency = 1
leading.AnchorPoint = Vector2.new(0, 0.5)
leading.Position = UDim2.new(0, 14, 0.5, 0)
leading.Size = UDim2.new(0, 70, 0, 22)
leading.Parent = island

local leadingTitle = label(leading, {
	text = "00:00",
	font = Enum.Font.GothamSemibold,
	textSize = 13,
})

local camera = Instance.new("Frame")
camera.Name = "Camera"
camera.AnchorPoint = Vector2.new(0.5, 0.5)
camera.Position = UDim2.new(0.5, 0, 0.5, 0)
camera.Size = UDim2.new(0, 58, 0, 18)
camera.BackgroundColor3 = Color3.fromRGB(28, 8, 20)
camera.BorderSizePixel = 0
camera.Parent = island
Instance.new("UICorner", camera).CornerRadius = UDim.new(1, 0)

local lens = Instance.new("Frame")
lens.AnchorPoint = Vector2.new(1, 0.5)
lens.Position = UDim2.new(1, -10, 0.5, 0)
lens.Size = UDim2.new(0, 10, 0, 10)
lens.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
lens.BorderSizePixel = 0
lens.Parent = camera
Instance.new("UICorner", lens).CornerRadius = UDim.new(1, 0)

local lensGlint = Instance.new("Frame")
lensGlint.AnchorPoint = Vector2.new(0.35, 0.3)
lensGlint.Size = UDim2.new(0, 2, 0, 2)
lensGlint.BackgroundColor3 = Color3.fromRGB(112, 154, 214)
lensGlint.BorderSizePixel = 0
lensGlint.Parent = lens

local trailing = Instance.new("Frame")
trailing.Name = "Trailing"
trailing.BackgroundTransparency = 1
trailing.AnchorPoint = Vector2.new(1, 0.5)
trailing.Position = UDim2.new(1, -14, 0.5, 0)
trailing.Size = UDim2.new(0, 58, 0, 22)
trailing.Parent = island

local trailingTitle = label(trailing, {
	text = BCNK_BRAND_TITLE,
	font = Enum.Font.GothamBold,
	textSize = 14,
	align = Enum.TextXAlignment.Right,
})

local expandedRoot = Instance.new("Frame")
expandedRoot.Name = "Expanded"
expandedRoot.BackgroundTransparency = 1
expandedRoot.Position = UDim2.new(0, 22, 0, 18)
expandedRoot.Size = UDim2.new(1, -44, 1, -36)
expandedRoot.Visible = false
expandedRoot.Parent = island

local expTitle = label(expandedRoot, {
	text = BCNK_BRAND_TITLE,
	font = Enum.Font.GothamSemibold,
	textSize = 16,
	size = UDim2.new(1, 0, 0, 22),
})

local expSubtitle = label(expandedRoot, {
	text = "",
	font = Enum.Font.Gotham,
	textSize = 13,
	color = S.TextSecondary,
	size = UDim2.new(1, 0, 0, 18),
	pos = UDim2.new(0, 0, 0, 28),
})

--==================== 加载卡 ====================
local loader = Instance.new("Frame")
loader.Name = "Loader"
loader.AnchorPoint = Vector2.new(0.5, 0.5)
loader.Position = UDim2.new(0.5, 0, 0.5, 0)
loader.Size = UDim2.new(0, S.LoaderW, 0, S.LoaderH)
loader.BackgroundColor3 = S.PanelColor
loader.BackgroundTransparency = 1
loader.ClipsDescendants = true
loader.Visible = false
loader.Parent = gui
roundCorner(loader, 26)

local loaderScale = Instance.new("UIScale")
loaderScale.Scale = 1
loaderScale.Parent = loader

local loaderBg = Instance.new("ImageLabel")
loaderBg.Name = "Background"
loaderBg.Size = UDim2.new(1, 0, 1, 0)
loaderBg.BackgroundTransparency = 1
loaderBg.Image = resolveImageAsset(IMAGES.Loader, "loader")
queueImageFetch(IMAGES.Loader, "loader", function(asset)
	loaderBg.Image = asset
end)
loaderBg.ScaleType = Enum.ScaleType.Crop
loaderBg.ZIndex = 0
loaderBg.Parent = loader
roundCorner(loaderBg, 26)

local loaderShade = Instance.new("Frame")
loaderShade.Size = UDim2.new(1, 0, 1, 0)
loaderShade.BackgroundColor3 = Color3.fromRGB(8, 9, 13)
loaderShade.BackgroundTransparency = 0.55
loaderShade.BorderSizePixel = 0
loaderShade.ZIndex = 1
loaderShade.Parent = loader
roundCorner(loaderShade, 26)

local loaderStroke = Instance.new("UIStroke")
loaderStroke.Color = Color3.fromRGB(48, 49, 58)
loaderStroke.Thickness = 0
loaderStroke.Transparency = 1
loaderStroke.Parent = loader

local loaderTitle = label(loader, {
	text = BCNK_BRAND_TITLE,
	font = Enum.Font.GothamBold,
	textSize = 24,
	size = UDim2.new(1, -56, 0, 30),
	pos = UDim2.new(0, 28, 0, 26),
	stroke = 1,
})

local loaderSubtitle = label(loader, {
	text = BCNK_BRAND_SUB,
	font = Enum.Font.Gotham,
	textSize = 13,
	color = S.TextSecondary,
	size = UDim2.new(1, -56, 0, 18),
	pos = UDim2.new(0, 28, 0, 60),
	stroke = 1,
})

local loaderStatus = label(loader, {
	text = "正在加载...",
	font = Enum.Font.GothamMedium,
	textSize = 14,
	size = UDim2.new(1, -100, 0, 18),
	pos = UDim2.new(0, 28, 0, 112),
	stroke = 1,
})

local loaderPercent = label(loader, {
	text = "0%",
	font = Enum.Font.GothamBold,
	textSize = 15,
	align = Enum.TextXAlignment.Right,
	size = UDim2.new(0, 60, 0, 18),
	pos = UDim2.new(1, -88, 0, 112),
	stroke = 1,
})

local loaderTrack = Instance.new("Frame")
loaderTrack.Position = UDim2.new(0, 28, 0, 148)
loaderTrack.Size = UDim2.new(1, -56, 0, 6)
loaderTrack.BackgroundColor3 = Color3.fromRGB(38, 38, 44)
loaderTrack.BorderSizePixel = 0
loaderTrack.ClipsDescendants = true
loaderTrack.Parent = loader
Instance.new("UICorner", loaderTrack).CornerRadius = UDim.new(1, 0)

local loaderFill = Instance.new("Frame")
loaderFill.Size = UDim2.new(0, 0, 1, 0)
loaderFill.BackgroundColor3 = S.Accent
loaderFill.BorderSizePixel = 0
loaderFill.Parent = loaderTrack
Instance.new("UICorner", loaderFill).CornerRadius = UDim.new(1, 0)

local loaderShine = Instance.new("Frame")
loaderShine.AnchorPoint = Vector2.new(0, 0.5)
loaderShine.Position = UDim2.new(0, -90, 0.5, 0)
loaderShine.Size = UDim2.new(0, 90, 1, 0)
loaderShine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
loaderShine.BackgroundTransparency = 0.78
loaderShine.BorderSizePixel = 0
loaderShine.ZIndex = 3
loaderShine.Parent = loaderTrack
Instance.new("UICorner", loaderShine).CornerRadius = UDim.new(1, 0)

local loaderFooter = label(loader, {
	text = "等待服务端响应",
	font = Enum.Font.Gotham,
	textSize = 12,
	color = S.TextSecondary,
	size = UDim2.new(1, -56, 0, 16),
	pos = UDim2.new(0, 28, 0, 176),
	stroke = 1,
})

local titleLine = Instance.new("Frame")
titleLine.Position = UDim2.new(0, 28, 0, 18)
titleLine.Size = UDim2.new(1, -56, 0, 2)
titleLine.BackgroundColor3 = S.AccentBlue
titleLine.BorderSizePixel = 0
titleLine.ZIndex = 2
titleLine.Parent = loader
Instance.new("UICorner", titleLine).CornerRadius = UDim.new(1, 0)

--==================== 主面板 ====================
local panel = Instance.new("Frame")
panel.Name = "FeaturePanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.new(0.5, 0, 0.5, 0)
panel.Size = UDim2.new(0, S.PanelW, 0, S.PanelH)
panel.BackgroundColor3 = Color3.fromRGB(18, 19, 24)
panel.BackgroundTransparency = 1
panel.ClipsDescendants = true
panel.Active = false
panel.Visible = false
panel.Parent = gui
local PANEL_RADIUS = 24            -- 展开后四角的圆角
local PANEL_RADIUS_PILL = 44       -- 收在胶囊里时的圆角（药丸形）
local panelCorner = roundCorner(panel, PANEL_RADIUS)

-- 面板描边：展开时才淡入，让四角更"干净"
local panelStroke = Instance.new("UIStroke")
panelStroke.Color = Color3.fromRGB(255, 255, 255)
panelStroke.Thickness = 1
panelStroke.Transparency = 0.88
panelStroke.Parent = panel

local panelScale = Instance.new("UIScale")
panelScale.Scale = 1
panelScale.Parent = panel

-- 内容层：透明容器，方便整体位移 + 统一淡入淡出（内容圆角跟着父面板裁）
local panelSurface = Instance.new("Frame")
panelSurface.Name = "Surface"
panelSurface.BackgroundTransparency = 1
panelSurface.BorderSizePixel = 0
panelSurface.Size = UDim2.new(1, 0, 1, 0)
panelSurface.Position = UDim2.new(0, 0, 0, 0)
panelSurface.ClipsDescendants = true
panelSurface.Active = false
panelSurface.ZIndex = 2
panelSurface.Parent = panel
local surfaceCorner = roundCorner(panelSurface, PANEL_RADIUS)

local panelBg = Instance.new("ImageLabel")
panelBg.Name = "Background"
panelBg.Size = UDim2.new(1, 0, 1, 0)
panelBg.BackgroundTransparency = 1
panelBg.Image = resolveImageAsset(IMAGES.PanelPool[1], "panel_1")
queueImageFetch(IMAGES.PanelPool[1], "panel_1", function(asset)
	panelBg.Image = asset
end)
panelBg.ScaleType = Enum.ScaleType.Crop
panelBg.ZIndex = 0
panelBg.Parent = panelSurface
roundCorner(panelBg, PANEL_RADIUS)

local panelShade = Instance.new("Frame")
panelShade.Size = UDim2.new(1, 0, 1, 0)
panelShade.BackgroundColor3 = Color3.fromRGB(9, 10, 14)
panelShade.BackgroundTransparency = 0.35
panelShade.BorderSizePixel = 0
panelShade.ZIndex = 1
panelShade.Parent = panelSurface
roundCorner(panelShade, PANEL_RADIUS)

-- 标题栏
local panelHeader = Instance.new("Frame")
panelHeader.Name = "Header"
panelHeader.BackgroundTransparency = 1
panelHeader.Position = UDim2.new(0, 18, 0, 12)
panelHeader.Size = UDim2.new(1, -36, 0, 32)
panelHeader.ZIndex = 5
panelHeader.Parent = panelSurface

local panelTitle = label(panelHeader, {
	text = BCNK_BRAND_TITLE,
	font = Enum.Font.GothamBold,
	textSize = 20,
	align = Enum.TextXAlignment.Left,
})

local panelSub = label(panelHeader, {
	text = BCNK_BRAND_SUB,
	font = Enum.Font.Gotham,
	textSize = 13,
	color = S.TextSecondary,
	align = Enum.TextXAlignment.Right,
})

-- 左侧导航
local nav = Instance.new("ScrollingFrame")
nav.Name = "Nav"
nav.BackgroundColor3 = Color3.fromRGB(20, 21, 28)
nav.BackgroundTransparency = 0.35
nav.BorderSizePixel = 0
nav.Position = UDim2.new(0, 14, 0, 52)
nav.Size = UDim2.new(0, 132, 0, S.PanelH - 52 - 46)
nav.CanvasSize = UDim2.new(0, 0, 0, 0)
nav.ScrollBarThickness = 2
nav.ScrollBarImageColor3 = S.Accent
nav.ClipsDescendants = true
nav.Active = false
nav.ZIndex = 5
nav.Parent = panelSurface
roundCorner(nav, 14)

-- 内容区
local content = Instance.new("Frame")
content.Name = "Content"
content.BackgroundTransparency = 1
content.Position = UDim2.new(0, 152, 0, 52)
content.Size = UDim2.new(1, -166, 0, S.PanelH - 52 - 46)
content.ClipsDescendants = true
content.Active = false
content.ZIndex = 5
content.Parent = panelSurface
roundCorner(content, 10)

-- 页签行（当前分组下的页面）
local chipsRow = Instance.new("ScrollingFrame")
chipsRow.Name = "Chips"
chipsRow.BackgroundTransparency = 1
chipsRow.BorderSizePixel = 0
chipsRow.Position = UDim2.new(0, 0, 0, 0)
chipsRow.Size = UDim2.new(1, 0, 0, 34)
chipsRow.CanvasSize = UDim2.new(0, 0, 0, 0)
chipsRow.ScrollBarThickness = 0
chipsRow.ScrollingDirection = Enum.ScrollingDirection.X
chipsRow.ClipsDescendants = true
chipsRow.ZIndex = 5
chipsRow.Parent = content

local pagesHost = Instance.new("Frame")
pagesHost.Name = "Pages"
pagesHost.BackgroundTransparency = 1
pagesHost.Position = UDim2.new(0, 0, 0, 38)
pagesHost.Size = UDim2.new(1, 0, 1, -38)
pagesHost.ClipsDescendants = true
pagesHost.ZIndex = 5
pagesHost.Parent = content
roundCorner(pagesHost, 10)

-- 底部信息
local panelFooter = Instance.new("Frame")
panelFooter.Name = "Footer"
panelFooter.BackgroundTransparency = 1
panelFooter.Position = UDim2.new(0, 14, 1, -36)
panelFooter.Size = UDim2.new(1, -28, 0, 30)
panelFooter.Active = false
panelFooter.ZIndex = 5
panelFooter.Parent = panelSurface

local footerAvatar = Instance.new("ImageLabel")
footerAvatar.Size = UDim2.new(0, 26, 0, 26)
footerAvatar.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
footerAvatar.BorderSizePixel = 0
footerAvatar.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(LocalPlayer.UserId)
footerAvatar.ScaleType = Enum.ScaleType.Crop
footerAvatar.Parent = panelFooter
Instance.new("UICorner", footerAvatar).CornerRadius = UDim.new(1, 0)

local footerName = label(panelFooter, {
	text = LocalPlayer.Name,
	font = Enum.Font.GothamSemibold,
	textSize = 13,
	size = UDim2.new(0, 170, 1, 0),
	pos = UDim2.new(0, 34, 0, 0),
})

task.spawn(function()
	local ok, thumbnail = pcall(function()
		return Players:GetUserThumbnailAsync(
			LocalPlayer.UserId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size150x150
		)
	end)
	if ok and typeof(thumbnail) == "string" and thumbnail ~= "" then
		footerAvatar.Image = thumbnail
	end
end)

--==================== 轻提示（Toast） ====================
local toast = Instance.new("Frame")
toast.Name = "Toast"
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, 58)
toast.Size = UDim2.new(0, 300, 0, 46)
toast.BackgroundColor3 = Color3.fromRGB(16, 17, 22)
toast.BackgroundTransparency = 1
toast.BorderSizePixel = 0
toast.Visible = false
toast.ZIndex = 20
toast.Parent = gui
roundCorner(toast, 14)

local toastStroke = Instance.new("UIStroke")
toastStroke.Color = Color3.fromRGB(58, 60, 70)
toastStroke.Transparency = 1
toastStroke.Parent = toast

local toastTitle = label(toast, {
	text = "",
	font = Enum.Font.GothamSemibold,
	textSize = 13,
	size = UDim2.new(1, -24, 0, 20),
	pos = UDim2.new(0, 12, 0, 6),
})

local toastDesc = label(toast, {
	text = "",
	font = Enum.Font.Gotham,
	textSize = 12,
	color = S.TextSecondary,
	size = UDim2.new(1, -24, 0, 16),
	pos = UDim2.new(0, 12, 0, 24),
})

local toastQueue = {}
local toastBusy = false
local tweenStrokeOut

local function runToastQueue()
	if toastBusy then return end
	toastBusy = true
	task.spawn(function()
		while #toastQueue > 0 do
			local item = table.remove(toastQueue, 1)
			toastTitle.Text = item[1] or ""
			toastDesc.Text = item[2] or ""
			toast.Visible = true
			toast.BackgroundTransparency = 1
			toastStroke.Transparency = 1
			TweenService:Create(toast, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 0.05,
			}):Play()
			TweenService:Create(toastStroke, TweenInfo.new(0.18), { Transparency = 0.35 }):Play()
			task.wait(item[3] or 2.2)
			TweenService:Create(toast, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
			}):Play()
			tweenStrokeOut()
			task.wait(0.2)
			toast.Visible = false
		end
		toastBusy = false
	end)
end

tweenStrokeOut = function()
	TweenService:Create(toastStroke, TweenInfo.new(0.2), { Transparency = 1 }):Play()
end

local quiet = false

local function Notify(title, desc, duration)
	if quiet then return end
	table.insert(toastQueue, { tostring(title or "BCNK"), tostring(desc or ""), duration })
	runToastQueue()
end

--==================== 面板开合 / 胶囊交互 ====================
local state = {
	expanded = false,
	panelOpen = false,
	loading = false,
	progressReady = false,
	featuresReady = false,
	loaderClosing = false,
	overloadToken = 0,
	loadHeartbeat = nil,
	pressing = false,
}

local function animateSize(target)
	TweenService:Create(
		island,
		TweenInfo.new(S.Duration, S.Ease, Enum.EasingDirection.Out),
		{ Size = UDim2.new(0, target.X, 0, target.Y) }
	):Play()
end

local function showExpanded(visible)
	expandedRoot.Visible = visible
	leading.Visible = not visible
	trailing.Visible = not visible
	camera.Visible = not visible
end

local function expand(message, sub)
	if state.expanded then
		if message then expTitle.Text = tostring(message) end
		if sub then expSubtitle.Text = tostring(sub) end
		return
	end
	state.expanded = true
	if message then expTitle.Text = tostring(message) end
	expSubtitle.Text = sub ~= nil and tostring(sub) or ""
	showExpanded(true)
	animateSize(S.ExpandedSize)
end

local function collapse()
	if not state.expanded then return end
	state.expanded = false
	showExpanded(false)
	animateSize(S.CompactSize)
end

--==================== 胶囊 -> 功能面板 的丝滑展开 ====================
-- 思路：面板从胶囊所在的矩形"长"到屏幕中央，尺寸 / 位置 / 圆角 / 底色 同步补间；
-- 内容层延迟一点再整块淡入并轻微上浮，收起来时反向播放。
local PANEL_BG_COLOR = Color3.fromRGB(18, 19, 24)
local PANEL_OPEN_TIME = 0.42
local PANEL_CLOSE_TIME = 0.26
local panelHomePos = UDim2.new(0.5, 0, 0.44, 0)
local panelMoved = false
local panelTweens = {}
local panelAnimToken = 0
local panelSettled = false   -- 是否已经完整展开（用于快速开合时的无缝接力）

local function trackTween(tw)
	panelTweens[#panelTweens + 1] = tw
	return tw
end

local function clearPanelTweens()
	for i = #panelTweens, 1, -1 do
		pcall(function() panelTweens[i]:Cancel() end)
		panelTweens[i] = nil
	end
end

-- 胶囊当前的屏幕矩形 -> 面板起始的 Position / Size（抵消面板 UIScale）
local function capsuleRect()
	local cam = workspace.CurrentCamera
	local vp = (cam and cam.ViewportSize) or gui.AbsoluteSize
	local ap, as = island.AbsolutePosition, island.AbsoluteSize
	local scale = panelScale.Scale > 0 and panelScale.Scale or 1
	local w = math.max(as.X / scale, 1)
	local h = math.max(as.Y / scale, 1)
	local cx = ap.X + as.X * 0.5
	local cy = ap.Y + as.Y * 0.5
	return UDim2.new(0.5, cx - vp.X * 0.5, 0.5, cy - vp.Y * 0.5), UDim2.new(0, w, 0, h)
end

-- 胶囊里的文字/摄像头随展开一起淡掉，收起时淡回来，避免"闪一下"
local islandFadeList = nil
local islandAlpha = Instance.new("NumberValue")
islandAlpha.Value = 1

local function collectTransparency(root, includeRoot)
	local list = {}
	local function push(obj)
		local rec
		if obj:IsA("UIStroke") then
			rec = { inst = obj, bg = obj.Transparency }
		elseif obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
			rec = { inst = obj, bg = obj.BackgroundTransparency, tx = obj.TextTransparency, st = obj.TextStrokeTransparency }
		elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
			rec = { inst = obj, bg = obj.BackgroundTransparency, im = obj.ImageTransparency }
		elseif obj:IsA("GuiObject") then
			rec = { inst = obj, bg = obj.BackgroundTransparency }
		end
		if rec then list[#list + 1] = rec end
	end
	if includeRoot then push(root) end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiObject") or d:IsA("UIStroke") then push(d) end
	end
	return list
end

local function applyAlpha(list, alpha)
	if not list then return end
	alpha = math.clamp(alpha or 1, 0, 1)
	local hide = 1 - alpha
	for i = 1, #list do
		local r = list[i]
		local o = r.inst
		if r.bg then o.BackgroundTransparency = r.bg + (1 - r.bg) * hide end
		if r.tx then o.TextTransparency = r.tx + (1 - r.tx) * hide end
		if r.st then o.TextStrokeTransparency = r.st + (1 - r.st) * hide end
		if r.im then o.ImageTransparency = r.im + (1 - r.im) * hide end
	end
end

islandAlpha.Changed:Connect(function(v)
	applyAlpha(islandFadeList, v)
end)

local function fadeIsland(toAlpha, duration, delay)
	islandFadeList = islandFadeList or collectTransparency(island, false)
	trackTween(TweenService:Create(
		islandAlpha,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay or 0),
		{ Value = toAlpha }
	)):Play()
end

-- 内容层淡入淡出：用一枚 NumberValue 当驱动，逐帧同步所有控件的透明度
local panelFadeList = nil
local surfaceAlpha = Instance.new("NumberValue")
surfaceAlpha.Value = 1

surfaceAlpha.Changed:Connect(function(v)
	applyAlpha(panelFadeList, v)
end)

-- 圆角驱动：用数值补间同步写两个 UICorner，任何客户端都能跑
local radiusDriver = Instance.new("NumberValue")
radiusDriver.Value = PANEL_RADIUS
radiusDriver.Changed:Connect(function(v)
	panelCorner.CornerRadius = UDim.new(0, v)
	surfaceCorner.CornerRadius = UDim.new(0, v)
end)

local function tweenRadius(toValue, duration, style, dir)
	trackTween(TweenService:Create(
		radiusDriver,
		TweenInfo.new(duration, style, dir),
		{ Value = toValue }
	)):Play()
end

local surfaceTween = nil

local function setSurfaceAlphaInstant(a)
	if surfaceTween then
		pcall(function() surfaceTween:Cancel() end)
		surfaceTween = nil
	end
	if not panelFadeList then return end
	surfaceAlpha.Value = a
	applyAlpha(panelFadeList, a)
end

local function fadeSurface(toAlpha, duration, delay)
	if surfaceTween then
		pcall(function() surfaceTween:Cancel() end)
	end
	surfaceTween = trackTween(TweenService:Create(
		surfaceAlpha,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay or 0),
		{ Value = toAlpha }
	))
	surfaceTween:Play()
end

local rebuildNav
local navDirty = false
local paintNav
local renderChips

local function openPanel()
	if state.loading or loader.Visible or not island.Visible then return end
	if navDirty then rebuildNav() end
	if state.panelOpen then return end
	state.panelOpen = true
	collapse()
	clearPanelTweens()
	panelAnimToken = panelAnimToken + 1

	-- 若上一次收起还没播完就又点开，就从当前所在的形态接着长，不跳变
	local resuming = panel.Visible and not panelSettled
	local startPos, startSize = capsuleRect()
	if resuming then
		startPos, startSize = panel.Position, panel.Size
	end

	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = startPos
	panel.Size = startSize
	panel.Visible = true
	if not resuming then
		panel.BackgroundColor3 = S.IslandColor
		radiusDriver.Value = PANEL_RADIUS_PILL -- 收成药丸形，从胶囊那儿接着长
		panelSurface.Position = UDim2.new(0, 0, 0, 10)
		if panelFadeList then applyAlpha(panelFadeList, 1) end
		panelFadeList = collectTransparency(panelSurface, false)
		setSurfaceAlphaInstant(0)
		panelStroke.Transparency = 1
	elseif not panelFadeList then
		panelFadeList = collectTransparency(panelSurface, false)
	end
	panel.BackgroundTransparency = 0

	-- 1) 壳体：从胶囊矩形长到面板矩形，圆角同步从药丸形收到圆角矩形
	local openTween = trackTween(TweenService:Create(
		panel,
		TweenInfo.new(PANEL_OPEN_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{
			Position = panelHomePos,
			Size = UDim2.new(0, S.PanelW, 0, S.PanelH),
			BackgroundColor3 = PANEL_BG_COLOR,
		}
	))
	openTween.Completed:Connect(function()
		if state.panelOpen then panelSettled = true end
	end)
	openTween:Play()

	tweenRadius(PANEL_RADIUS, PANEL_OPEN_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

	trackTween(TweenService:Create(
		panelSurface,
		TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.04),
		{ Position = UDim2.new(0, 0, 0, 0) }
	)):Play()

	-- 2) 内容：略晚一点整块淡入，配合上浮，看起来更顺
	fadeSurface(1, 0.30, 0.10)
	trackTween(TweenService:Create(
		panelStroke,
		TweenInfo.new(0.34, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.10),
		{ Transparency = 0.88 }
	)):Play()
end

local function closePanel()
	if not state.panelOpen then return end
	state.panelOpen = false
	clearPanelTweens()
	local wasSettled = panelSettled
	panelSettled = false
	panelAnimToken = panelAnimToken + 1
	local token = panelAnimToken

	if wasSettled then
		panelHomePos = panel.Position  -- 记住拖动后的位置，下次还开在这里
	end
	local startPos, startSize = capsuleRect()

	local morph = trackTween(TweenService:Create(
		panel,
		TweenInfo.new(PANEL_CLOSE_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
		{
			Position = startPos,
			Size = startSize,
			BackgroundColor3 = S.IslandColor,
		}
	))
	morph.Completed:Connect(function()
		if token ~= panelAnimToken then return end
		panel.Visible = false
		setSurfaceAlphaInstant(1)   -- 回到静止状态，下次打开不会残留半透明
	end)
	morph:Play()

	tweenRadius(PANEL_RADIUS_PILL, PANEL_CLOSE_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

	trackTween(TweenService:Create(
		panelSurface,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Position = UDim2.new(0, 0, 0, 8) }
	)):Play()

	fadeSurface(0, 0.16, 0)
	trackTween(TweenService:Create(
		panelStroke,
		TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }
	)):Play()
	fadeIsland(1, 0.20, 0.10)
end

local function togglePanel()
	if state.panelOpen then closePanel() else openPanel() end
end

local function destroyAll()
	pcall(function() gui:Destroy() end)
end

-- 胶囊点击：展开/收起面板
local holdTimer = nil
local function hitIsland(input)
	local p = input.Position
	local a = island.AbsolutePosition
	local s = island.AbsoluteSize
	return p.X >= a.X - 8 and p.X <= a.X + s.X + 8
		and p.Y >= a.Y - 8 and p.Y <= a.Y + s.Y + 8
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	if not hitIsland(input) then return end
	state.pressing = true
	holdTimer = task.delay(0.55, function()
		state.pressing = false
		openPanel()
	end)
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	if holdTimer then
		pcall(task.cancel, holdTimer)
		holdTimer = nil
	end
	if state.pressing then
		togglePanel()
	end
	state.pressing = false
end)

-- 拖动标题栏移动面板
do
	local dragging = false
	local startPos, startMouse
	panelHeader.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			startPos = panel.Position
			startMouse = input.Position
			local moveConn, endConn
			moveConn = UserInputService.InputChanged:Connect(function(mv)
				if not dragging then return end
				if mv.UserInputType ~= Enum.UserInputType.MouseMovement
					and mv.UserInputType ~= Enum.UserInputType.Touch then return end
				local delta = mv.Position - startMouse
				panel.Position = UDim2.new(
					startPos.X.Scale, startPos.X.Offset + delta.X,
					startPos.Y.Scale, startPos.Y.Offset + delta.Y
				)
			end)
			endConn = UserInputService.InputEnded:Connect(function()
				if not dragging then return end
				dragging = false
				panelMoved = true
				pcall(function() moveConn:Disconnect() end)
				pcall(function() endConn:Disconnect() end)
			end)
		end
	end)
end

--==================== 加载动画 ====================
local function stopLoadHeartbeat()
	if state.loadHeartbeat then
		pcall(function() state.loadHeartbeat:Disconnect() end)
		state.loadHeartbeat = nil
	end
end

local function setLoaderProgress(ratio, status, footer)
	ratio = math.clamp(ratio or 0, 0, 1)
	loaderFill.Size = UDim2.new(ratio, 0, 1, 0)
	loaderPercent.Text = ("%d%%"):format(math.floor(ratio * 100))
	if status then loaderStatus.Text = tostring(status) end
	if footer then loaderFooter.Text = tostring(footer) end
end

local function openLoader()
	island.Visible = false
	panel.Visible = false
	state.progressReady = false
	state.featuresReady = false
	state.loaderClosing = false
	loader.Visible = true
	loader.Size = UDim2.new(0, S.LoaderW * 0.7, 0, S.LoaderH * 0.7)
	loader.BackgroundTransparency = 1
	TweenService:Create(
		loader,
		TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.12),
		{ Size = UDim2.new(0, S.LoaderW, 0, S.LoaderH), BackgroundTransparency = 0 }
	):Play()
	setLoaderProgress(0, "正在加载...", "等待服务端响应")
end

local tryFinishLoader

local function closeLoader()
	if state.loaderClosing then return end
	state.loaderClosing = true
	state.loading = false
	stopLoadHeartbeat()
	local exit = TweenService:Create(loader, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = UDim2.new(0, S.LoaderW * 0.86, 0, S.LoaderH * 0.86),
		BackgroundTransparency = 1,
	})
	exit.Completed:Connect(function()
		loader.Visible = false
		island.Visible = true
	end)
	exit:Play()
end

function tryFinishLoader()
	if state.loaderClosing then return end
	if state.progressReady and state.featuresReady then
		closeLoader()
	end
end

local LOAD_STATUSES = {
	"正在初始化...",
	"正在拉取资源...",
	"正在校验模块...",
	"正在连接服务端...",
	"正在准备面板...",
}

local function startAutoLoad(duration)
	duration = duration or 3.2
	state.loading = true
	state.overloadToken = state.overloadToken + 1
	local token = state.overloadToken
	local start = os.clock()
	local shineClock = 0

	local heartbeat
	heartbeat = RunService.Heartbeat:Connect(function(dt)
		if token ~= state.overloadToken or not state.loading then return end
		local progress = math.clamp((os.clock() - start) / duration, 0, 1)
		local status = LOAD_STATUSES[math.ceil(progress * #LOAD_STATUSES)] or "正在加载..."
		setLoaderProgress(progress, status, "连接已建立")

		shineClock = shineClock + (dt or 0.03)
		local span = loaderTrack.AbsoluteSize.X
		local x = -90 + ((shineClock * 120) % (span + 180))
		loaderShine.Position = UDim2.new(0, x, 0.5, 0)

		if progress >= 1 then
			pcall(function() heartbeat:Disconnect() end)
			state.loadHeartbeat = nil
			state.progressReady = true
			setLoaderProgress(1, "加载完成", "等待功能就绪")
			task.delay(0.25, tryFinishLoader)
		end
	end)
	state.loadHeartbeat = heartbeat
end

--==================== 页面 / 控件 ====================
local groups = {}
local pages = {}
local pageIndex = {}
local currentPage = nil
local selectPage
local API = {}

local NAV_W = 132
local ROW_GAP = 6

local function newGroup(title)
	local g = { title = title, pages = {} }
	table.insert(groups, g)
	return g
end

local function makeNavButton(text, y, indent, isGroupHeader)
	local btn = Instance.new("TextButton")
	btn.Name = "Nav_" .. tostring(text)
	btn.BackgroundColor3 = isGroupHeader and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(12, 13, 18)
	btn.BackgroundTransparency = isGroupHeader and 1 or 0.45
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Position = UDim2.new(0, 4, 0, y)
	btn.Size = UDim2.new(1, -8, 0, isGroupHeader and 24 or 36)
	btn.Text = ""
	btn.ZIndex = 6
	btn.Parent = nav
	roundCorner(btn, isGroupHeader and 4 or 9)

	local l = label(btn, {
		text = text,
		font = isGroupHeader and Enum.Font.GothamBold or Enum.Font.GothamSemibold,
		textSize = isGroupHeader and 12 or 14,
		color = isGroupHeader and S.TextSecondary or S.TextPrimary,
		size = UDim2.new(1, -16, 1, 0),
		pos = UDim2.new(0, indent, 0, 0),
	})
	return btn, l
end

rebuildNav = function()
	do
		local kids = nav:GetChildren()
		for i = #kids, 1, -1 do
			local c = kids[i]
			if c:IsA("TextButton") then
				pcall(function() c:Destroy() end)
			end
		end
	end
	local y = 8
	for _, g in ipairs(groups) do
		local btn, lb = makeNavButton(g.title, y, 14, false)
		g.navButton = btn
		g.navLabel = lb
		btn.MouseButton1Click:Connect(function()
			local target = g.lastPage or g.pages[1]
			if target then selectPage(target) end
		end)
		y = y + 36
	end
	nav.CanvasSize = UDim2.new(0, 0, 0, y + 6)
	navDirty = false
	if paintNav then paintNav() end
end

renderChips = function(group)
	do
		local kids = chipsRow:GetChildren()
		for i = #kids, 1, -1 do
			local c = kids[i]
			if c:IsA("TextButton") then
				pcall(function() c:Destroy() end)
			end
		end
	end
	local x = 0
	for _, page in ipairs(group.pages) do
		local chip = Instance.new("TextButton")
		chip.Name = "Chip_" .. tostring(page.title)
		chip.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
		chip.BackgroundTransparency = 0.45
		chip.BorderSizePixel = 0
		chip.AutoButtonColor = false
		chip.Position = UDim2.new(0, x, 0, 0)
		chip.Size = UDim2.new(0, 112, 0, 32)
		chip.Text = ""
		chip.ZIndex = 6
		chip.Parent = chipsRow
		roundCorner(chip, 9)
		local l = label(chip, {
			text = tostring(page.title),
			font = Enum.Font.GothamSemibold,
			textSize = 14,
			size = UDim2.new(1, -12, 1, 0),
			pos = UDim2.new(0, 6, 0, 0),
			align = Enum.TextXAlignment.Center,
		})
		page.chip = chip
		page.chipLabel = l
		chip.MouseButton1Click:Connect(function()
			selectPage(page)
		end)
		x = x + 116
	end
	chipsRow.CanvasSize = UDim2.new(0, x + 4, 0, 0)
end

local function newPage(group, title)
	local sc = Instance.new("ScrollingFrame")
	sc.Name = "Page_" .. tostring(title)
	sc.BackgroundTransparency = 1
	sc.BorderSizePixel = 0
	sc.Size = UDim2.new(1, 0, 1, 0)
	sc.Position = UDim2.new(0, 0, 0, 0)
	sc.CanvasSize = UDim2.new(0, 0, 0, 0)
	sc.ScrollBarThickness = 3
	sc.ScrollBarImageColor3 = S.Accent
	sc.ScrollBarImageTransparency = 0.4
	sc.ClipsDescendants = true
	sc.Visible = false
	sc.ZIndex = 5
	sc.Parent = pagesHost

	navDirty = true
	local page = { title = title, group = group, scroller = sc, y = 2 }
	table.insert(group.pages, page)
	table.insert(pages, page)
	pageIndex[title] = page
	return page
end

paintNav = function()
	for _, g in ipairs(groups) do
		local active = currentPage ~= nil and currentPage.group == g
		if g.navButton then
			g.navButton.BackgroundTransparency = active and 0.12 or 0.45
			g.navLabel.TextColor3 = active and S.TextPrimary or S.TextSecondary
		end
	end
end

selectPage = function(page)
	if type(page) == "number" then page = pages[page] end
	if not page then return end
	for _, p in ipairs(pages) do
		p.scroller.Visible = (p == page)
	end
	if page.group then page.group.lastPage = page end
	if currentPage == nil or currentPage.group ~= page.group then
		if renderChips and page.group then renderChips(page.group) end
	end
	currentPage = page
	if navDirty then rebuildNav() end
	paintNav()
	if currentPage.group then
		for _, p in ipairs(currentPage.group.pages) do
			if p.chip then
				p.chip.BackgroundTransparency = (p == currentPage) and 0.15 or 0.45
				p.chipLabel.TextColor3 = (p == currentPage) and S.TextPrimary or S.TextSecondary
			end
		end
	end
end

local function rowBase(page, height, clickable)
	local row
	if clickable == false then
		row = Instance.new("Frame")
	else
		row = Instance.new("TextButton")
		row.AutoButtonColor = false
		row.Text = ""
	end
	row.BackgroundColor3 = S.RowColor
	row.BackgroundTransparency = 0.35
	row.BorderSizePixel = 0
	row.Position = UDim2.new(0, 0, 0, page.y)
	row.Size = UDim2.new(1, -6, 0, height)
	row.ZIndex = 6
	row.Parent = page.scroller
	roundCorner(row, 10)

	page.y = page.y + height + ROW_GAP
	page.scroller.CanvasSize = UDim2.new(0, 0, 0, page.y + 8)
	return row
end

--== 页内元素 ==--
local function addSection(page, title)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.new(0, 0, 0, page.y)
	holder.Size = UDim2.new(1, -6, 0, 28)
	holder.ZIndex = 6
	holder.Parent = page.scroller

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 0, 16)
	bar.Position = UDim2.new(0, 2, 0.5, -6)
	bar.BackgroundColor3 = S.Accent
	bar.BorderSizePixel = 0
	bar.Parent = holder
	Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

	label(holder, {
		text = tostring(title or ""),
		font = Enum.Font.GothamBold,
		textSize = 14,
		color = S.TextSecondary,
		size = UDim2.new(1, -16, 1, 0),
		pos = UDim2.new(0, 12, 0, 0),
	})

	page.y = page.y + 28 + 4
	page.scroller.CanvasSize = UDim2.new(0, 0, 0, page.y + 8)
	return nil
end

local function addSpace(page, h)
	page.y = page.y + (h or 6)
	page.scroller.CanvasSize = UDim2.new(0, 0, 0, page.y + 8)
end

local function addParagraph(page, title, desc)
	local height = desc and #tostring(desc) > 0 and 66 or 40
	local row = rowBase(page, height, false)
	label(row, {
		text = tostring(title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 14,
		size = UDim2.new(1, -24, 0, 18),
		pos = UDim2.new(0, 12, 0, 7),
	})
	if desc then
		label(row, {
			text = tostring(desc),
			font = Enum.Font.Gotham,
			textSize = 13,
			color = S.TextSecondary,
			size = UDim2.new(1, -24, 0, 26),
			pos = UDim2.new(0, 12, 0, 24),
			wrap = true,
			valign = Enum.TextYAlignment.Top,
		})
	end
	return nil
end

local function addToggle(page, opts)
	opts = opts or {}
	local row = rowBase(page, 52)
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 15,
		size = UDim2.new(1, -96, 1, 0),
		pos = UDim2.new(0, 14, 0, 0),
		wrap = true,
	})

	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -14, 0.5, 0)
	track.Size = UDim2.new(0, 48, 0, 27)
	track.BackgroundColor3 = Color3.fromRGB(62, 64, 72)
	track.BorderSizePixel = 0
	track.ZIndex = 7
	track.Parent = row
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = UDim2.new(0, 3, 0.5, 0)
	knob.Size = UDim2.new(0, 21, 0, 21)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 8
	knob.Parent = track
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local element = { kind = "toggle", Title = opts.title, Flag = opts.flag, Value = opts.value and true or false }

	local function render()
		track.BackgroundColor3 = element.Value and S.Accent or Color3.fromRGB(62, 64, 72)
		knob.Position = element.Value and UDim2.new(1, -27, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
	end

	function element:Set(v)
		element.Value = v and true or false
		render()
	end
	function element:Get() return element.Value end

	row.MouseButton1Click:Connect(function()
		element.Value = not element.Value
		render()
		if opts.callback then
			local ok, err = pcall(opts.callback, element.Value)
			if not ok then warn("[Island] toggle " .. tostring(opts.title) .. ": " .. tostring(err)) end
		end
	end)

	render()
	if opts.invokeOnCreate then
		pcall(opts.callback, element.Value)
	end
	return element
end

local function addSlider(page, opts)
	opts = opts or {}
	local row = rowBase(page, 64)
	row.BackgroundTransparency = 0.35

	local titleLabel = label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 14,
		size = UDim2.new(1, -100, 0, 18),
		pos = UDim2.new(0, 14, 0, 8),
	})

	local valueLabel = label(row, {
		text = "",
		font = Enum.Font.GothamBold,
		textSize = 14,
		color = S.Accent,
		align = Enum.TextXAlignment.Right,
		size = UDim2.new(0, 76, 0, 18),
		pos = UDim2.new(1, -84, 0, 8),
	})

	local track = Instance.new("Frame")
	track.Position = UDim2.new(0, 14, 0, 40)
	track.Size = UDim2.new(1, -28, 0, 10)
	track.BackgroundColor3 = Color3.fromRGB(48, 49, 60)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.ZIndex = 7
	track.Parent = row
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = S.Accent
	fill.BorderSizePixel = 0
	fill.ZIndex = 8
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local minValue = tonumber(opts.min) or 0
	local maxValue = tonumber(opts.max) or 100
	local step = tonumber(opts.step) or 0
	if maxValue <= minValue then maxValue = minValue + 1 end

	local element = { kind = "slider", Title = opts.title, Flag = opts.flag, Value = tonumber(opts.value) or minValue }

	local function paint()
		local ratio = 0
		if maxValue > minValue then
			ratio = (element.Value - minValue) / (maxValue - minValue)
		end
		ratio = math.clamp(ratio, 0, 1)
		fill.Size = UDim2.new(ratio, 0, 1, 0)
		local shown = element.Value
		if step >= 1 then
			valueLabel.Text = ("%d"):format(math.floor(shown + 0.5))
		else
			valueLabel.Text = ("%.2f"):format(shown)
		end
	end

	local function apply(raw, fire)
		raw = math.clamp(tonumber(raw) or minValue, minValue, maxValue)
		if step > 0 then
			raw = minValue + math.floor((raw - minValue) / step + 0.5) * step
		end
		element.Value = math.clamp(raw, minValue, maxValue)
		paint()
		if fire and opts.callback then
			local ok, err = pcall(opts.callback, element.Value)
			if not ok then warn("[Island] slider " .. tostring(opts.title) .. ": " .. tostring(err)) end
		end
	end

	function element:Set(v, fire)
		apply(v, fire == true)
	end
	function element:Get() return element.Value end

	local dragging = false
	local function pickFromX(x)
		local abs = track.AbsolutePosition.X
		local width = math.max(track.AbsoluteSize.X, 1)
		apply(minValue + (maxValue - minValue) * math.clamp((x - abs) / width, 0, 1), true)
	end

	row.MouseButton1Down:Connect(function()
		dragging = true
	end)
	row.MouseButton1Click:Connect(function()
		local p = UserInputService:GetMouseLocation()
		if p then pickFromX(p.X) end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			pickFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	paint()
	return element
end

local function addDropdown(page, opts)
	opts = opts or {}
	local row = rowBase(page, 52)
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 15,
		size = UDim2.new(0.5, -18, 1, 0),
		pos = UDim2.new(0, 14, 0, 0),
		wrap = true,
	})

	local valueLabel = label(row, {
		text = "",
		font = Enum.Font.GothamMedium,
		textSize = 14,
		color = S.Accent,
		align = Enum.TextXAlignment.Right,
		size = UDim2.new(0.5, -28, 1, 0),
		pos = UDim2.new(0.5, 0, 0, 0),
	})

	local chevron = label(row, {
		text = "›",
		font = Enum.Font.GothamBold,
		textSize = 16,
		color = S.TextSecondary,
		align = Enum.TextXAlignment.Right,
		size = UDim2.new(0, 14, 1, 0),
		pos = UDim2.new(1, -16, 0, 0),
	})

	local list = {}
	local rawList = opts.values
	if type(rawList) == "table" then
		for _, v in ipairs(rawList) do
			if type(v) == "table" then
				table.insert(list, tostring(v.Title or v.title or v.text or ""))
			else
				table.insert(list, tostring(v))
			end
		end
	end
	if #list == 0 then table.insert(list, tostring(opts.value or "无")) end

	local element = { kind = "dropdown", Title = opts.title, Flag = opts.flag, Values = list }
	element.Value = opts.value ~= nil and tostring(opts.value) or list[1]

	local function paint()
		valueLabel.Text = tostring(element.Value)
	end

	local function indexOf(v)
		for i, item in ipairs(element.Values) do
			if item == v then return i end
		end
		return nil
	end

	function element:Set(v)
		element.Value = tostring(v)
		paint()
	end
	function element:Get() return element.Value end
	function element:Refresh(values)
		local newList = {}
		for _, v in ipairs(values or {}) do
			table.insert(newList, tostring(v))
		end
		if #newList == 0 then table.insert(newList, element.Value) end
		element.Values = newList
		if not indexOf(element.Value) then element.Value = newList[1] end
		paint()
	end

	row.MouseButton1Click:Connect(function()
		local idx = indexOf(element.Value) or 0
		local nextIdx = idx % #element.Values + 1
		element.Value = element.Values[nextIdx]
		paint()
		if opts.callback then pcall(opts.callback, element.Value) end
	end)

	paint()
	return element
end


--== 多选下拉（覆盖式浮层） ==--
local multiOverlay = nil
local function closeMultiOverlay()
	if multiOverlay then
		pcall(function() multiOverlay:Destroy() end)
		multiOverlay = nil
	end
end

local function addMultiDropdown(page, opts)
	opts = opts or {}
	local row = rowBase(page, 52)
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 15,
		size = UDim2.new(0.52, -18, 1, 0),
		pos = UDim2.new(0, 14, 0, 0),
		wrap = true,
	})

	local valueLabel = label(row, {
		text = "",
		font = Enum.Font.GothamMedium,
		textSize = 13,
		color = S.Accent,
		align = Enum.TextXAlignment.Right,
		size = UDim2.new(0.48, -30, 1, 0),
		pos = UDim2.new(0.5, 0, 0, 0),
	})

	label(row, {
		text = "▾",
		font = Enum.Font.GothamBold,
		textSize = 15,
		color = S.TextSecondary,
		align = Enum.TextXAlignment.Right,
		size = UDim2.new(0, 14, 1, 0),
		pos = UDim2.new(1, -16, 0, 0),
	})

	local element = {
		kind = "multidropdown",
		Title = opts.title,
		Flag = opts.flag,
		Values = {},
		Value = {},
	}

	local function refreshSummary()
		local picked = {}
		for _, v in ipairs(element.Values) do
			if element.Value[v] then table.insert(picked, v) end
		end
		if #picked == 0 then
			valueLabel.Text = "未选择"
		elseif #picked <= 2 then
			valueLabel.Text = table.concat(picked, " / ")
		else
			valueLabel.Text = ("%s 等 %d 项"):format(tostring(picked[1]), #picked)
		end
	end

	function element:SetValues(list)
		element.Values = {}
		for _, v in ipairs(list or {}) do
			table.insert(element.Values, tostring(v))
		end
		refreshSummary()
	end
	function element:Set(picked)
		element.Value = {}
		if type(picked) == "table" then
			for _, v in ipairs(element.Values) do
				if picked[v] == true then element.Value[v] = true end
			end
		end
		refreshSummary()
	end
	function element:Get() return element.Value end

	if opts.values then element:SetValues(opts.values) end
	if opts.value then element:Set(opts.value) end
	refreshSummary()

	local function popOverlay()
		closeMultiOverlay()
		if #element.Values == 0 then return end

		local host = panelSurface
		local scroller = host:FindFirstChild("Pages")
		local originX, originY
		if scroller and currentPage then
			local p = row.AbsolutePosition
			local h = currentPage.scroller.AbsolutePosition
			originX = p.X - h.X
			originY = p.Y - h.Y + row.AbsoluteSize.Y + 2
		else
			originX, originY = 12, 12
		end

		local listH = math.min(#element.Values * 42 + 8, 260)
		local listW = math.max(row.AbsoluteSize.X - 6, 180)

		local overlay = Instance.new("Frame")
		overlay.Name = "MultiDropdown"
		overlay.BackgroundColor3 = Color3.fromRGB(24, 25, 33)
		overlay.BackgroundTransparency = 0.02
		overlay.BorderSizePixel = 0
		overlay.Position = UDim2.new(0, originX, 0, originY)
		overlay.Size = UDim2.new(0, listW, 0, listH)
		overlay.ZIndex = 40
		overlay.ClipsDescendants = true
		overlay.Parent = currentPage and currentPage.scroller or host
		roundCorner(overlay, 12)

		local scroll = Instance.new("ScrollingFrame")
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.Size = UDim2.new(1, -8, 1, -8)
		scroll.Position = UDim2.new(0, 4, 0, 4)
		scroll.CanvasSize = UDim2.new(0, 0, 0, #element.Values * 42)
		scroll.ScrollBarThickness = 2
		scroll.ScrollBarImageColor3 = S.Accent
		scroll.ZIndex = 41
		scroll.Parent = overlay

		for i, value in ipairs(element.Values) do
			local item = Instance.new("TextButton")
			item.AutoButtonColor = false
			item.BackgroundColor3 = Color3.fromRGB(30, 31, 40)
			item.BackgroundTransparency = 0.25
			item.BorderSizePixel = 0
			item.Position = UDim2.new(0, 0, 0, (i - 1) * 42)
			item.Size = UDim2.new(1, 0, 0, 38)
			item.Font = Enum.Font.GothamMedium
			item.TextSize = 14
			item.TextXAlignment = Enum.TextXAlignment.Left
			item.Text = ""
			item.ZIndex = 42
			item.Parent = scroll
			roundCorner(item, 8)

			local tick = Instance.new("Frame")
			tick.AnchorPoint = Vector2.new(1, 0.5)
			tick.Position = UDim2.new(1, -12, 0.5, 0)
			tick.Size = UDim2.new(0, 16, 0, 16)
			tick.BackgroundColor3 = element.Value[value] and S.Accent or Color3.fromRGB(56, 58, 70)
			tick.BorderSizePixel = 0
			tick.ZIndex = 43
			tick.Parent = item
			Instance.new("UICorner", tick).CornerRadius = UDim.new(1, 0)

			label(item, {
				text = tostring(value),
				font = Enum.Font.GothamMedium,
				textSize = 14,
				size = UDim2.new(1, -46, 1, 0),
				pos = UDim2.new(0, 12, 0, 0),
			})

			item.MouseButton1Click:Connect(function()
				element.Value[value] = not element.Value[value] or nil
				if not element.Value[value] then element.Value[value] = nil end
				tick.BackgroundColor3 = element.Value[value] and S.Accent or Color3.fromRGB(56, 58, 70)
				refreshSummary()
				if opts.callback then
					local snapshot = {}
					for _, v in ipairs(element.Values) do
						if element.Value[v] then snapshot[v] = true end
					end
					pcall(opts.callback, snapshot)
				end
			end)
		end

		multiOverlay = overlay
	end

	row.MouseButton1Click:Connect(function()
		if multiOverlay and multiOverlay.Parent == (currentPage and currentPage.scroller or panelSurface) then
			closeMultiOverlay()
		else
			popOverlay()
		end
	end)

	return element
end


--== 状态回显行（可实时改内容） ==--
local function addStatus(page, opts)
	opts = opts or {}
	local row = rowBase(page, 58, false)
	label(row, {
		text = tostring(opts.title or "状态"),
		font = Enum.Font.GothamSemibold,
		textSize = 14,
		size = UDim2.new(1, -24, 0, 18),
		pos = UDim2.new(0, 12, 0, 8),
	})
	local value = label(row, {
		text = tostring(opts.content or "-"),
		font = Enum.Font.GothamMedium,
		textSize = 13,
		color = S.Accent,
		size = UDim2.new(1, -24, 0, 22),
		pos = UDim2.new(0, 12, 0, 28),
		wrap = true,
	})
	local element = { kind = "status", Title = opts.title, Value = value.Text }
	function element:SetContent(t)
		element.Value = tostring(t or "-")
		value.Text = element.Value
	end
	function element:SetTitle(t)
		element.Title = tostring(t or "")
	end
	function element:Set(t) element:SetContent(t) end
	function element:Get() return element.Value end
	return element
end

local function addDivider(page, text)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.new(0, 0, 0, page.y)
	holder.Size = UDim2.new(1, -6, 0, 18)
	holder.ZIndex = 6
	holder.Parent = page.scroller

	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0, 0.5)
	line.Position = UDim2.new(0, 0, 0.5, 0)
	line.Size = UDim2.new(1, 0, 0, 1)
	line.BackgroundColor3 = Color3.fromRGB(48, 49, 60)
	line.BorderSizePixel = 0
	line.ZIndex = 6
	line.Parent = holder

	if text and #tostring(text) > 0 then
		label(holder, {
			text = tostring(text),
			font = Enum.Font.GothamMedium,
			textSize = 12,
			color = S.TextSecondary,
			size = UDim2.new(0, 120, 0, 16),
			pos = UDim2.new(0, 0, 0, 1),
		})
	end

	page.y = page.y + 18 + 2
	page.scroller.CanvasSize = UDim2.new(0, 0, 0, page.y + 8)
	return nil
end

local COLOR_LIST = {
	{ "红色", Color3.fromRGB(255, 0, 0) },
	{ "黄色", Color3.fromRGB(255, 255, 0) },
	{ "绿色", Color3.fromRGB(0, 255, 0) },
	{ "蓝色", Color3.fromRGB(0, 150, 255) },
	{ "紫色", Color3.fromRGB(150, 0, 255) },
	{ "白色", Color3.fromRGB(255, 255, 255) },
	{ "黑色", Color3.fromRGB(0, 0, 0) },
	{ "青色", Color3.fromRGB(0, 255, 255) },
	{ "橙色", Color3.fromRGB(255, 165, 0) },
	{ "粉色", Color3.fromRGB(255, 105, 180) },
}

local function addColorpicker(page, opts)
	opts = opts or {}
	local row = rowBase(page, 52)
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 15,
		size = UDim2.new(1, -108, 1, 0),
		pos = UDim2.new(0, 14, 0, 0),
	})

	local swatch = Instance.new("Frame")
	swatch.AnchorPoint = Vector2.new(1, 0.5)
	swatch.Position = UDim2.new(1, -14, 0.5, 0)
	swatch.Size = UDim2.new(0, 36, 0, 26)
	swatch.BackgroundColor3 = opts.default or Color3.fromRGB(255, 0, 0)
	swatch.BorderSizePixel = 0
	swatch.ZIndex = 7
	swatch.Parent = row
	roundCorner(swatch, 7)

	local element = { kind = "colorpicker", Title = opts.title, Flag = opts.flag, Value = swatch.BackgroundColor3 }
	local index = 1

	function element:Get() return element.Value end
	function element:Set(c)
		element.Value = c
		swatch.BackgroundColor3 = c
		for i, item in ipairs(COLOR_LIST) do
			if item[2] == c then index = i break end
		end
	end

	row.MouseButton1Click:Connect(function()
		index = index % #COLOR_LIST + 1
		local item = COLOR_LIST[index]
		element.Value = item[2]
		swatch.BackgroundColor3 = item[2]
		if opts.callback then pcall(opts.callback, item[2]) end
	end)

	return element
end

local function addButton(page, opts)
	opts = opts or {}
	local row = rowBase(page, 46)
	local textColor = opts.color or S.TextPrimary
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 15,
		color = textColor,
		align = Enum.TextXAlignment.Center,
		size = UDim2.new(1, -20, 1, 0),
		pos = UDim2.new(0, 10, 0, 0),
		wrap = true,
	})
	local element = { kind = "button", Title = opts.title, Flag = opts.flag }
	function element:Press() end
	row.MouseButton1Click:Connect(function()
		if opts.callback then
			local ok, err = pcall(opts.callback)
			if not ok then warn("[Island] button " .. tostring(opts.title) .. ": " .. tostring(err)) end
		end
	end)
	return element
end

local function addInput(page, opts)
	opts = opts or {}
	local row = rowBase(page, 54)
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 14,
		size = UDim2.new(0.42, -14, 1, 0),
		pos = UDim2.new(0, 14, 0, 0),
	})

	local box = Instance.new("TextBox")
	box.AnchorPoint = Vector2.new(1, 0.5)
	box.Position = UDim2.new(1, -12, 0.5, 0)
	box.Size = UDim2.new(0.55, 0, 0, 32)
	box.BackgroundColor3 = Color3.fromRGB(30, 31, 40)
	box.BackgroundTransparency = 0.1
	box.BorderSizePixel = 0
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.GothamMedium
	box.TextSize = 14
	box.TextColor3 = S.TextPrimary
	box.PlaceholderText = opts.placeholder or ""
	box.Text = tostring(opts.value or "")
	box.ZIndex = 7
	box.Parent = row
	roundCorner(box, 8)

	local element = { kind = "input", Title = opts.title, Flag = opts.flag, Value = box.Text }
	function element:Get() return box.Text end
	function element:Set(v)
		box.Text = tostring(v)
		element.Value = box.Text
	end

	box.FocusLost:Connect(function()
		element.Value = box.Text
		if opts.callback then pcall(opts.callback, box.Text) end
	end)

	return element
end

local function addKeybind(page, opts)
	opts = opts or {}
	local row = rowBase(page, 50)
	label(row, {
		text = tostring(opts.title or ""),
		font = Enum.Font.GothamSemibold,
		textSize = 15,
		size = UDim2.new(1, -118, 1, 0),
		pos = UDim2.new(0, 14, 0, 0),
	})

	local chip = Instance.new("TextLabel")
	chip.AnchorPoint = Vector2.new(1, 0.5)
	chip.Position = UDim2.new(1, -14, 0.5, 0)
	chip.Size = UDim2.new(0, 82, 0, 28)
	chip.BackgroundColor3 = Color3.fromRGB(30, 31, 40)
	chip.BorderSizePixel = 0
	chip.Font = Enum.Font.GothamBold
	chip.TextSize = 12
	chip.TextColor3 = S.Accent
	chip.Text = opts.value and tostring(opts.value.Name or opts.value) or "未绑定"
	chip.ZIndex = 7
	chip.Parent = row
	roundCorner(chip, 7)

	local element = { kind = "keybind", Title = opts.title, Flag = opts.flag, Value = chip.Text, Binding = nil }
	local capturing = false

	local function bind(codeName)
		element.Binding = codeName
		chip.Text = codeName
		if opts.callback then pcall(opts.callback, codeName) end
	end

	function element:Set(v)
		element.Binding = tostring(v)
		chip.Text = tostring(v)
	end

	row.MouseButton1Click:Connect(function()
		capturing = true
		chip.Text = "按一个键..."
	end)

	UserInputService.InputBegan:Connect(function(input)
		if capturing then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				capturing = false
				local code = input.KeyCode and (input.KeyCode.Name or tostring(input.KeyCode)) or "Unknown"
				bind(code)
			end
			return
		end
		if element.Binding and input.UserInputType == Enum.UserInputType.Keyboard then
			local code = input.KeyCode and (input.KeyCode.Name or tostring(input.KeyCode)) or nil
			if code and code == element.Binding then
				if opts.callback then pcall(opts.callback, code) end
			end
		end
	end)

	return element
end

--==================== WindUI 兼容层 ====================
local flagRegistry = {}

local function registerFlag(flag, element)
	if type(flag) ~= "string" or flag == "" then return end
	flagRegistry[flag] = element
end

local function colorToText(c)
	local ok, r, g, b = pcall(function()
		return math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
	end)
	if ok and r then return ("%d,%d,%d"):format(r, g, b) end
	return nil
end

local function collectState()
	local out = {}
	for flag, element in pairs(flagRegistry) do
		local v = element.Value
		if v ~= nil then
			if typeof(v) == "Color3" then
				out[flag] = colorToText(v) or "255,0,0"
			elseif type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
				out[flag] = v
			end
		end
	end
	return out
end

local function applyState(stateTable)
	if type(stateTable) ~= "table" then return end
	for flag, value in pairs(stateTable) do
		local element = flagRegistry[flag]
		if element and element.Set then
			if element.kind == "colorpicker" and type(value) == "string" then
				local r, g, b = value:match("^(%d+),(%d+),(%d+)$")
				if r then
					pcall(function() element:Set(Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))) end)
				end
			else
				pcall(function() element:Set(value) end)
			end
		end
	end
end

local ConfigManager = {}
function ConfigManager:AllConfigs()
	local list = {}
	local ok = pcall(function()
		if listfiles and isfolder and isfolder("BCNK/configs") then
			for _, path in ipairs(listfiles("BCNK/configs")) do
				local name = tostring(path):match("([^/\\]+)%.json$")
				if name then table.insert(list, name) end
			end
		end
	end)
	if not ok or #list == 0 then list = { "default" } end
	return list
end

function ConfigManager:Config(name)
	name = tostring(name or "default")
	local cfg = {}
	function cfg:Save()
		local payload = collectState()
		local ok = pcall(function()
			if not writefile then return false end
			if makefolder and isfolder and not isfolder("BCNK/configs") then
				makefolder("BCNK")
				makefolder("BCNK/configs")
			end
			local json = game:GetService("HttpService"):JSONEncode(payload)
			writefile("BCNK/configs/" .. name .. ".json", json)
		end)
		ConfigManager.last = payload
		return ok
	end
	function cfg:Load()
		local loaded = nil
		pcall(function()
			if readfile and isfile and isfile("BCNK/configs/" .. name .. ".json") then
				local body = readfile("BCNK/configs/" .. name .. ".json")
				loaded = game:GetService("HttpService"):JSONDecode(body)
			end
		end)
		if not loaded and tostring(name) == "default" then
			loaded = ConfigManager.last
		end
		if loaded then
			applyState(loaded)
			return true
		end
		return false
	end
	return cfg
end

function ConfigManager:CreateConfig(name)
	return self:Config(name)
end

local function makePageMethods(tab)
	function tab:Section(cfg)
		addSection(tab._page, cfg and cfg.Title or "")
		return tab
	end
	function tab:Paragraph(cfg)
		cfg = cfg or {}
		addParagraph(tab._page, cfg.Title or "", cfg.Desc)
		return tab
	end
	function tab:Space()
		addSpace(tab._page, 6)
		return tab
	end
	function tab:Toggle(cfg)
		cfg = cfg or {}
		local el = addToggle(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			value = cfg.Default == true,
			callback = cfg.Callback,
			invokeOnCreate = cfg.Default == true,
		})
		registerFlag(cfg.Flag, el)
		return el
	end
	function tab:Slider(cfg)
		cfg = cfg or {}
		local v = cfg.Value
		local minV, maxV, defV
		if type(v) == "table" then
			minV, maxV, defV = v.Min, v.Max, v.Default
		else
			minV, maxV, defV = cfg.Min, cfg.Max, cfg.Default
		end
		local el = addSlider(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			min = minV,
			max = maxV,
			step = cfg.Step,
			value = defV,
			callback = cfg.Callback,
		})
		registerFlag(cfg.Flag, el)
		return el
	end
	function tab:Dropdown(cfg)
		cfg = cfg or {}
		local el = addDropdown(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			values = cfg.Values or cfg.Options,
			value = cfg.Value,
			callback = cfg.Callback,
		})
		registerFlag(cfg.Flag, el)
		return el
	end
	function tab:Colorpicker(cfg)
		cfg = cfg or {}
		local el = addColorpicker(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			default = cfg.Default,
			callback = cfg.Callback,
		})
		registerFlag(cfg.Flag, el)
		return el
	end
	function tab:Button(cfg)
		cfg = cfg or {}
		return addButton(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			color = cfg.Color,
			callback = cfg.Callback,
		})
	end
	function tab:Input(cfg)
		cfg = cfg or {}
		local el = addInput(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			value = cfg.Value,
			placeholder = cfg.Placeholder,
			callback = cfg.Callback,
		})
		registerFlag(cfg.Flag, el)
		return el
	end
	function tab:Keybind(cfg)
		cfg = cfg or {}
		local el = addKeybind(tab._page, {
			title = cfg.Title,
			flag = cfg.Flag,
			value = cfg.Value,
			callback = cfg.Callback,
		})
		return el
	end
	function tab:Label(cfg)
		cfg = cfg or {}
		addParagraph(tab._page, cfg.Title or cfg.Text or "", cfg.Desc)
		return tab
	end
	function tab:Select()
		selectPage(tab._page)
	end
	tab.Options = {}
	return tab
end

local function makeSection(groupTitle)
	local g = newGroup(groupTitle)
	local obj = { _group = g, Title = groupTitle }
	function obj:Tab(cfg)
		cfg = cfg or {}
		local page = newPage(g, tostring(cfg.Title or "页面"))
		local tab = { _page = page, _group = g, Title = cfg.Title }
		return makePageMethods(tab)
	end
	function obj:Tag() return obj end
	function obj:Space() return obj end
	return obj
end

local windowObject

local function makeWindow(cfg)
	cfg = cfg or {}
	local win = {
		Title = cfg.Title or "BCNK",
		ConfigManager = ConfigManager,
		CurrentConfig = ConfigManager:Config("default"),
		UIElements = nil,
	}
	function win:Section(c)
		c = c or {}
		return makeSection(tostring(c.Title or "分组"))
	end
	function win:Tab(c)
		c = c or {}
		local g = newGroup("远程购买")
		local page = newPage(g, tostring(c.Title or "页面"))
		local tab = { _page = page, _group = g, Title = c.Title }
		return makePageMethods(tab)
	end
	function win:Tag() return win end
	function win:Notify(c)
		c = c or {}
		Notify(c.Title or "BCNK", c.Desc or c.Content or "", c.Duration)
	end
	function win:GetInstance() return nil end
	function win:DisableTopbarButtons() end
	function win:Open() openPanel() end
	function win:Close() closePanel() end
	function win:SelectTab(index)
		if type(index) == "number" then selectPage(index) end
	end
	function win:Destroy() destroyAll() end
	function win:SetStatus(text) API.SetStatus(text) end
	windowObject = win
	return win
end

local WindUI = {}
function WindUI:CreateWindow(cfg) return makeWindow(cfg) end
function WindUI:Notify(c)
	c = c or {}
	Notify(c.Title or "BCNK", c.Desc or c.Content or "", c.Duration)
end
function WindUI:GetWindow() return windowObject end

--==================== 规格表渲染（纯 UI 版） ====================
local function RenderSpec(spec)
	for _, groupDef in ipairs(spec or {}) do
		local g = newGroup(tostring(groupDef.title or "分组"))
		for _, pageDef in ipairs(groupDef.pages or {}) do
			local page = newPage(g, tostring(pageDef.title or "页面"))
			for _, el in ipairs(pageDef.elements or {}) do
				local kind = el.kind
				if kind == "section" then
					addSection(page, el.title)
				elseif kind == "space" then
					addSpace(page, el.h or 6)
				elseif kind == "toggle" then
					local item = addToggle(page, { title = el.title, flag = el.flag, value = el.default == true })
					registerFlag(el.flag, item)
				elseif kind == "slider" then
					local item = addSlider(page, {
						title = el.title, flag = el.flag, min = el.min, max = el.max,
						step = el.step, value = el.default,
					})
					registerFlag(el.flag, item)
				elseif kind == "dropdown" then
					local item = addDropdown(page, {
						title = el.title, flag = el.flag, values = el.values, value = el.value,
					})
					registerFlag(el.flag, item)
				elseif kind == "colorpicker" then
					local item = addColorpicker(page, { title = el.title, flag = el.flag })
					registerFlag(el.flag, item)
				elseif kind == "button" then
					addButton(page, {
						title = el.title,
						callback = function()
							Notify(el.title or "按钮", "纯 UI 版：这里只演示界面，没有任何功能", 1.4)
						end,
					})
				elseif kind == "input" then
					local item = addInput(page, { title = el.title, flag = el.flag, value = el.value })
					registerFlag(el.flag, item)
				elseif kind == "keybind" then
					addKeybind(page, { title = el.title, flag = el.flag })
				elseif kind == "paragraph" then
					addParagraph(page, el.title, el.desc)
				end
			end
		end
	end
	rebuildNav()
	if #pages > 0 then selectPage(pages[1]) end
end

--==================== 对外 API ====================
API.WindUI = WindUI
API.Notify = Notify
API.Gui = gui
API.Panel = panel
API.Island = island
API.RenderSpec = RenderSpec
API.pages = pages
API.groups = groups
API.config = ConfigManager
API.Brand = { title = BCNK_BRAND_TITLE, sub = BCNK_BRAND_SUB }
API.Raw = {
	newGroup = newGroup,
	newPage = newPage,
	selectPage = selectPage,
	rebuildNav = rebuildNav,
	addSection = addSection,
	addSpace = addSpace,
	addParagraph = addParagraph,
	addToggle = addToggle,
	addSlider = addSlider,
	addDropdown = addDropdown,
	addMultiDropdown = addMultiDropdown,
	addColorpicker = addColorpicker,
	addButton = addButton,
	addInput = addInput,
	addKeybind = addKeybind,
	addStatus = addStatus,
	addDivider = addDivider,
	closeMultiOverlay = closeMultiOverlay,
}
API.SelectPage = selectPage

function API.GetWindow() return windowObject end
function API.AddGroup(title) return makeSection(title) end
function API.AddPage(group, cfg) return makeSection(group or "分组"):Tab(cfg) end
function API.SelectPage(p) selectPage(p) end
function API.OpenPanel() openPanel() end
function API.ClosePanel() closePanel() end
function API.TogglePanel() togglePanel() end
function API.ShowLoader() openLoader() end
function API.StartAutoLoad(d) startAutoLoad(d) end
function API.CloseLoader() tryFinishLoader() end
function API.FeaturesReady()
	state.featuresReady = true
	tryFinishLoader()
end
function API.SetLoaderProgress(r, s, f) setLoaderProgress(r, s, f) end
function API.Destroy() destroyAll() end
function API.FlushNav() rebuildNav() end
function API.SetQuiet(v) quiet = v and true or false end
function API.ShowToast(t, d, dur) Notify(t, d, dur) end
function API.SetStatus(text)
	-- 右下角就绪提示已按要求移除，状态文字不再显示在面板上。
end
function API.SetCompact(left, right)
	if left ~= nil then leadingTitle.Text = tostring(left) end
	if right ~= nil then trailingTitle.Text = tostring(right) end
end
function API.Expand(t, d) expand(t, d) end
function API.Collapse() collapse() end
function API.Flush() rebuildNav() end

-- 时钟
local function updateClock()
	local now = os.time() + 8 * 3600
	local d = os.date("!*t", now)
	leadingTitle.Text = string.format("%d:%02d", d.hour, d.min)
end
updateClock()
RunService.Heartbeat:Connect(updateClock)

-- 自适应缩放：小屏自动缩小面板，避免超出屏幕
local function fitScale()
	local cam = workspace.CurrentCamera
	local vp = (cam and cam.ViewportSize) or gui.AbsoluteSize
	if vp.X < 1 or vp.Y < 1 then vp = gui.AbsoluteSize end

	local touch = UserInputService.TouchEnabled
	local sidePad = touch and 14 or 28
	local topPad = touch and 58 or 28
	local bottomPad = touch and 82 or 28

	local availW = math.max(vp.X - sidePad * 2, 180)
	local availH = math.max(vp.Y - topPad - bottomPad, 180)
	local s = math.clamp(math.min(availW / S.PanelW, availH / S.PanelH), 0.36, 1)

	panelScale.Scale = s
	loaderScale.Scale = math.clamp(math.min((vp.X - 28) / S.LoaderW, s), 0.45, 1)
	islandScale.Scale = math.clamp(math.min(1, vp.X / 820, vp.Y / 560), 0.62, 1)

	if not panelMoved then
		panelHomePos = UDim2.new(0.5, 0, 0, topPad + availH / 2)
	end
end
pcall(fitScale)

-- 转屏/窗口变化时重新适配一次（每 60 帧检查）
do
	local tickCount = 0
	RunService.Heartbeat:Connect(function()
		tickCount = tickCount + 1
		if tickCount % 60 ~= 0 then return end
		pcall(fitScale)
	end)
end

-- 兜底：页面建完就选中第一页
rebuildNav()
selectPage(1)

return API
end)()

--[[ =========================================================================
  FATAL APES — 全图扫描器  v4.0 BCNK 重制版
  Place: gub_dev《致命猴子 / Fatal Apes》实验室恐怖图，含多张子地图
  ---------------------------------------------------------------------------
  设计前提：本作没有战斗，怪物只能躲。所以核心不是自瞄，是"看清整张图"
  A. 深度扫描：Workspace 下钻 8 层、1.5 万节点预算，覆盖主图 + 子地图
  B. 五类分类：物品 / 出售点 / 怪物 / 出口 / 子地图（各配色、各上限）
  C. 侧栏清单：每类数量 + 最近目标名字与距离，一眼读完
  D. 扫描全自动运行；UI 保留视觉 / 传送 / 移动 / 刷钱
  E. 一键 TP：传送到最近物品（可选，默认不自动）
  F. 报告：分类清单 + 全部 ProximityPrompt 字段 + Remote 列表
  ========================================================================= ]]

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")
local TeleportService   = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
local Camera      = Workspace.CurrentCamera

-- 相机可能比脚本晚一点就绪；最多等 5 秒，避免顶层直接索引 nil。
do
    local waited = 0
    while not Camera and waited < 5 do
        task.wait(0.1)
        waited += 0.1
        Camera = Workspace.CurrentCamera
    end
end

local function cameraPosition()
    return (Camera and Camera.CFrame.Position) or Vector3.zero
end

local ENV = (getgenv and getgenv()) or _G
if ENV.FATAL_SCAN then
    pcall(function() ENV.FATAL_SCAN:Unload() end)
end

-- ============================ 1. 配置 =====================================
local CFG = {
    Scan = {
        MaxDepth = 8,
        Budget   = 15000,
    },

    Cat = {
        sell = {
            on = true, color = Color3.fromRGB(120, 255, 160), max = 14,
            tags = { "sell", "recycler", "scrap", "exchange" },
            prompts = { "sell", "trade", "scrap" },
        },
        shop = {
            on = true, color = Color3.fromRGB(255, 140, 220), max = 16,
            tags = { "buy", "shop", "store", "vendor", "radar" },
            prompts = { "buy", "radar" },
        },
        item = {
            on = true, color = Color3.fromRGB(255, 214, 90), max = 120,
            tags = { "gold", "golds", "copper", "meat", "coin", "cash", "money",
                     "key", "keycard", "card", "battery", "flashlight", "med", "medkit",
                     "bandage", "tool", "weapon", "axe", "bat", "crowbar", "loot", "gem",
                     "collectible", "evidence", "sample", "vial", "note", "scrap", "ticket",
                     "token", "food", "water" },
            prompts = { "take", "grab", "pick", "collect", "steal" },
        },
        monster = {
            on = true, color = Color3.fromRGB(255, 62, 62), max = 40,
            tags = { "monster", "ape", "ghost", "entity", "experiment", "subject",
                     "smiler", "hunter", "beast", "creature", "infected", "mutant",
                     "lurker", "sandman", "ashy", "scar", "lost" },
            prompts = {},
        },
        exit = {
            on = true, color = Color3.fromRGB(110, 220, 255), max = 28,
            tags = { "exit", "escape", "hatch", "elevator", "lift", "stairs", "ladder",
                     "vent", "tunnel", "gate" },
            prompts = {},
        },
        submap = {
            on = true, color = Color3.fromRGB(190, 130, 255), max = 16,
            tags = { "level", "zone", "area", "floor", "sector", "room", "submap", "lab", "wing", "map" },
            minParts = 60,
            geoParts = 150,
            prompts = {},
        },
    },

    TP = { OffsetY = 3 },

    Alert = { Enabled = true, Range = 60 },

    Visual = {
        Box = false,
        Tracer = false,
        Skeleton = false,
    },

    Farm = {
        SellEvery = 2,
        MaxTPGap = 80,
        CycleWait = 1.0,
        IdleWait = 2.5,
        Auto = false,
        MaxItems = 80,
        StepWait = 0.35,
        SellRounds = 6,
    },

    Move = {
        SpeedEnabled = false,
        Speed = 40,
        Noclip = false,
    },

    Spawn = { Enabled = true },

    Store = { file = "FATAL_SCAN/config.lua" },
}

-- 扫描固定为自动运行；不再对外暴露间隔配置。
local SCAN_INTERVAL = 1.2

-- ============================ 1.5 持久化 ==================================
local compile = loadstring or load

local function fsReady()
    return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function ser(v, depth)
    if depth > 6 then
        return "nil"
    end
    local tv = typeof(v)
    if tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then
            return "nil"
        end
        -- PlaceId 这类 11 位整数必须原样写，%.6g 会截成 15318100000
        if v % 1 == 0 and math.abs(v) < 9e15 then
            return string.format("%d", v)
        end
        return string.format("%.6g", v)
    elseif tv == "boolean" then
        return tostring(v)
    elseif tv == "string" then
        return string.format("%q", v)
    elseif tv == "Color3" then
        return string.format("Color3.fromRGB(%d,%d,%d)",
            math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5))
    elseif tv == "EnumItem" then
        local cls, name = string.match(tostring(v), "^(%w+)%.(%w+)$")
        return cls and string.format("Enum.%s.%s", cls, name) or "nil"
    elseif tv == "table" then
        local out = {}
        for k, val in pairs(v) do
            local key = (type(k) == "string" and string.match(k, "^[%a_][%w_]*$"))
                    and k or ("[" .. ser(k, depth + 1) .. "]")
            out[#out + 1] = key .. "=" .. ser(val, depth + 1)
        end
        return "{" .. table.concat(out, ",") .. "}"
    end
    return "nil"
end

local function merge(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then
        return
    end
    for k, v in pairs(src) do
        local cur = dst[k]
        if type(v) == "table" and type(cur) == "table" then
            merge(cur, v)
        elseif cur ~= nil and type(cur) == type(v) then
            dst[k] = v
        end
    end
end

local function ensureStoreDir()
    if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
        return
    end
    if not isfolder("FATAL_SCAN") then
        pcall(makefolder, "FATAL_SCAN")
    end
end

local function saveConfig()
    if not fsReady() then
        return false
    end
    ensureStoreDir()
    local ok = pcall(writefile, CFG.Store.file, "return " .. ser(CFG, 1))
    return ok
end

local function loadConfig()
    if not fsReady() or not isfile(CFG.Store.file) then
        return false
    end
    local ok, txt = pcall(readfile, CFG.Store.file)
    if not ok or type(txt) ~= "string" then
        return false
    end
    local chunk = compile(txt)
    if not chunk then
        return false
    end
    local okRun, data = pcall(chunk)
    if not okRun or type(data) ~= "table" then
        return false
    end
    merge(CFG, data)
    return true
end

ensureStoreDir()
loadConfig()

-- ============================ 1.6 子宇宙索引 ==============================
-- 子地图 = 同一 GameId 下的独立 Place；本地按 PlaceId 逐条累积
local UNIV_FILE = "FATAL_SCAN/universe.lua"
local UNIV = { gameId = 0, main = 0, places = {} }
local Reg
local updateLabels
local entryValid
local equipScrap
local trySell

local function loadUniverse()
    if not fsReady() or not isfile(UNIV_FILE) then
        return
    end
    local ok, txt = pcall(readfile, UNIV_FILE)
    if not ok or type(txt) ~= "string" then
        return
    end
    local chunk = compile(txt)
    if not chunk then
        return
    end
    local okRun, data = pcall(chunk)
    if okRun and type(data) == "table" then
        UNIV.gameId = tonumber(data.gameId) or UNIV.gameId
        UNIV.main = tonumber(data.main) or UNIV.main
        if type(data.places) == "table" then
            for id, rec in pairs(data.places) do
                if type(rec) == "table" then
                    UNIV.places[tonumber(id)] = rec
                end
            end
        end
    end
end

local function saveUniverse()
    if not fsReady() then
        return false
    end
    return pcall(writefile, UNIV_FILE, "return " .. ser(UNIV, 1))
end

loadUniverse()

local function recordPlace()
    local gid = tonumber(game.GameId) or 0
    if gid ~= 0 then
        UNIV.gameId = gid
    end
    local pid = tonumber(game.PlaceId) or 0
    if pid == 0 then
        return
    end
    if UNIV.main == 0 or UNIV.places[UNIV.main] == nil then
        UNIV.main = pid
    end
    local counts = {}
    for _, cat in ipairs({ "item", "sell", "shop", "monster", "exit", "submap" }) do
        local n = 0
        for _ in pairs(Reg[cat]) do
            n = n + 1
        end
        counts[cat] = n
    end
    local function sumCounts(c)
        local t = 0
        for _, v in pairs(c or {}) do
            t = t + (tonumber(v) or 0)
        end
        return t
    end
    local prevMain = UNIV.places[UNIV.main]
    if UNIV.main ~= pid and prevMain and type(prevMain.counts) == "table"
        and sumCounts(prevMain.counts) == 0 and sumCounts(counts) > 0 then
        UNIV.main = pid
    end

    local prev = UNIV.places[pid]
    local changed = true
    if prev and type(prev.counts) == "table" then
        changed = false
        for k, v in pairs(counts) do
            if tonumber(prev.counts[k]) ~= v then
                changed = true
                break
            end
        end
    end
    UNIV.places[pid] = {
        name = tostring(game.Name or ""),
        ts = os.time(),
        counts = counts,
    }
    if changed then
        saveUniverse()
    end
end

local saveToken = 0
local function scheduleSave()
    saveToken = saveToken + 1
    local token = saveToken
    task.delay(1.0, function()
        if token == saveToken then
            saveConfig()
        end
    end)
end

-- ============================ 2. 工具 =====================================
local function lower(s)
    return string.lower(tostring(s or ""))
end

-- CamelCase 拆词：ScrapRecycler → scrap recycler；LurkerKill → lurker kill
local function normName(name)
    local out = tostring(name or "")
    out = string.gsub(out, "(%l)(%u)", "%1 %2")
    out = string.gsub(out, "(%u)(%u%l)", "%1 %2")
    return string.lower(out)
end

local function tokensOf(name)
    local raw = normName(name)
    local joined = string.gsub(raw, "%s+", "")
    local out = {}
    for w in string.gmatch(raw, "%a+") do
        out[#out + 1] = w
    end
    return out, raw, joined
end

local function matchTags(name, tags)
    if not tags or #tags == 0 then
        return nil
    end
    local toks, raw, joined = tokensOf(name)
    for i = 1, #tags do
        local tag = string.lower(tags[i])
        if raw == tag or joined == tag then
            return tag
        end
        for j = 1, #toks do
            if toks[j] == tag then
                return tag
            end
        end
    end
    return nil
end

local function matchPrompt(text, list)
    if not text or text == "" then
        return false
    end
    local raw = lower(text)
    for i = 1, #list do
        if string.find(raw, lower(list[i]), 1, true) then
            return true
        end
    end
    return false
end

local function getHumanoid(model)
    return model:FindFirstChildOfClass("Humanoid")
end

local function getRoot(model)
    local order = { "HumanoidRootPart", "UpperTorso", "Torso", "RootPart", "Head" }
    for i = 1, #order do
        local p = model:FindFirstChild(order[i], true)
        if p and p:IsA("BasePart") then
            return p
        end
    end
    if model:IsA("Model") and model.PrimaryPart then
        return model.PrimaryPart
    end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            return d
        end
    end
    return nil
end

local function countParts(model, cap)
    local n = 0
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            n = n + 1
            if n >= (cap or 400) then
                break
            end
        end
    end
    return n
end

-- 只取直属/隔一层的 prompt：模型自身的交互点，不把子模型的算进来
local function localPrompts(inst)
    local out = {}
    for _, c in ipairs(inst:GetChildren()) do
        if c:IsA("ProximityPrompt") then
            if c.Enabled ~= false then
                out[#out + 1] = c
            end
        elseif c:IsA("BasePart") or c:IsA("Attachment") then
            for _, cc in ipairs(c:GetChildren()) do
                if cc:IsA("ProximityPrompt") and cc.Enabled ~= false then
                    out[#out + 1] = cc
                end
            end
        end
    end
    return out
end

local function bfs(root, maxDepth, budget)
    local out, queue, head, visited = {}, {}, 1, 0
    local top = root:GetChildren()
    for i = 1, #top do
        queue[#queue + 1] = { top[i], 1 }
    end
    while head <= #queue do
        local node = queue[head]
        head = head + 1
        visited = visited + 1
        if visited > budget then
            break
        end
        local inst, depth = node[1], node[2]
        out[#out + 1] = { inst = inst, depth = depth }
        if depth < maxDepth then
            local kids = inst:GetChildren()
            for i = 1, #kids do
                local k = kids[i]
                if k:IsA("Model") or k:IsA("Folder") or k:IsA("BasePart") then
                    queue[#queue + 1] = { k, depth + 1 }
                end
            end
        end
    end
    return out
end

-- ============================ 3. 分类器 ===================================
local ORDER = { "sell", "shop", "item", "monster", "exit", "submap" }

-- 服装、商店 NPC、纯触发器不当怪物
local DENY_MONSTER = { "shirt", "pants", "clothing", "accessory", "hat", "mask", "uniform",
                       "shoper", "shopkeeper", "vendor", "merchant", "npc",
                       "kill", "trigger", "spawner", "sensor" }

local function countCollectPrompts(inst, cap)
    local n = 0
    for _, d in ipairs(inst:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            if matchPrompt(d.ActionText, CFG.Cat.item.prompts)
                or matchPrompt(d.ObjectText, CFG.Cat.item.prompts) then
                n = n + 1
                if n >= (cap or 40) then
                    return n
                end
            end
        end
    end
    return n
end

local function isPriceText(text)
    local raw = lower(text)
    if raw == "" then
        return false
    end
    if string.match(raw, "^%s*%d+%s*golds?%s*$") then
        return true
    end
    return #raw <= 24 and string.match(raw, "%d+%s*golds?") ~= nil
end

local function classify(inst, depth, nameSet)
    if not (inst:IsA("Model") or inst:IsA("BasePart") or inst:IsA("Folder")) then
        return nil
    end
    if Players:GetPlayerFromCharacter(inst) then
        return nil
    end
    if LocalPlayer.Character and inst == LocalPlayer.Character then
        return nil
    end

    local name = inst.Name

    if inst:IsA("Folder") then
        if depth <= 3 then
            local parts = countParts(inst, CFG.Cat.submap.geoParts + 10)
            if parts >= CFG.Cat.submap.geoParts then
                return "submap", nil, parts
            end
            if matchTags(name, CFG.Cat.submap.tags) and parts >= CFG.Cat.submap.minParts then
                return "submap", nil, parts
            end
        end
        if matchTags(name, CFG.Cat.sell.tags) then
            return "sell"
        end
        return nil
    end

    -- 大体量 Model 也视作子地图（地图常以 Model 组织）
    if inst:IsA("Model") and depth <= 4 then
        local parts = countParts(inst, CFG.Cat.submap.geoParts + 10)
        if parts >= CFG.Cat.submap.geoParts then
            return "submap", nil, parts
        end
    end

    local prompts = localPrompts(inst)

    -- 1) 出售点
    if matchTags(name, CFG.Cat.sell.tags) then
        return "sell"
    end
    for i = 1, #prompts do
        local p = prompts[i]
        if matchPrompt(p.ActionText, CFG.Cat.sell.prompts)
            or matchPrompt(p.ObjectText, CFG.Cat.sell.prompts) then
            return "sell", p
        end
    end

    -- 2) 商店：ObjectText 形如 "60 Golds"
    for i = 1, #prompts do
        local p = prompts[i]
        if isPriceText(p.ObjectText) or matchPrompt(p.ActionText, CFG.Cat.shop.prompts) then
            return "shop", p
        end
    end

    -- 3) 怪物：排除服装/NPC/触发器；演出模型与本体重名时只留本体
    if not matchTags(name, DENY_MONSTER) then
        local lowerName = string.lower(name)
        if string.find(lowerName, "jumpscare$") and nameSet then
            local base = string.gsub(lowerName, "jumpscare$", "")
            if nameSet[base] then
                return nil
            end
        end
        local hum = getHumanoid(inst)
        if hum and hum.Health > 0 and countParts(inst, 20) >= 3 then
            return "monster"
        end
        if matchTags(name, CFG.Cat.monster.tags) then
            return "monster"
        end
    end

    -- 4) 物品：名称，或 prompt 文案带采集语义
    --    同一容器上挂 ≥2 个采集 prompt（如 Golds 里一排矿）时，容器本身不算物品
    if #prompts <= 1 then
        if matchTags(name, CFG.Cat.item.tags) then
            return "item"
        end
        for i = 1, #prompts do
            local p = prompts[i]
            if matchPrompt(p.ActionText, CFG.Cat.item.prompts)
                or matchPrompt(p.ObjectText, CFG.Cat.item.prompts) then
                return "item", p
            end
        end
    end

    -- 5) 出口
    if matchTags(name, CFG.Cat.exit.tags) then
        return "exit"
    end
    if matchTags(name, { "door", "gate", "vent", "hatch" }) then
        for i = 1, #prompts do
            if matchPrompt(prompts[i].ActionText, { "interact", "open", "enter" }) then
                return "exit", prompts[i]
            end
        end
    end
    return nil
end

-- ============================ 4. ESP ======================================
Reg = { item = {}, sell = {}, shop = {}, monster = {}, exit = {}, submap = {} }

local espFolder = Instance.new("Folder")
espFolder.Name = "FATAL_SCAN_ESP"
if Camera then
    espFolder.Parent = Camera
end

local function makeBB(adornee, color, h, offset)
    local bb = Instance.new("BillboardGui")
    bb.Name = "FS_BB"
    bb.Adornee = adornee
    bb.Size = UDim2.fromOffset(178, h or 38)
    bb.StudsOffsetWorldSpace = Vector3.new(0, offset or 2.6, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 1400
    bb.LightInfluence = 0
    bb.ResetOnSpawn = false

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(0, 0, 0)
    stroke.Thickness = 1.4
    stroke.Transparency = 0.45
    stroke.Parent = bb

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBold
    label.TextSize = 12
    label.TextColor3 = color
    label.TextStrokeTransparency = 0.35
    label.TextWrapped = true
    label.Text = ""
    label.Parent = bb

    bb.Parent = espFolder
    return bb, label
end

local function makeHighlight(model, color)
    local ok, hl = pcall(function()
        local h = Instance.new("Highlight")
        h.Name = "FS_HL"
        h.Adornee = model
        h.FillColor = color
        h.FillTransparency = 0.8
        h.OutlineColor = color
        h.OutlineTransparency = 0.2
        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        h.Parent = espFolder
        return h
    end)
    return ok and hl or nil
end

-- ============================ 5. 扫描 =====================================
local function addEntry(cat, inst, anchor, extra, tag, opts)
    local reg = Reg[cat]
    if reg[inst] then
        reg[inst].part = anchor
        return
    end
    local parent = anchor.Parent
    if not (opts and opts.noDedupe) and cat ~= "submap"
        and parent and (parent:IsA("Model") or parent:IsA("Folder")) and reg[parent] then
        return
    end
    local cfg = CFG.Cat[cat]
    local n = 0
    for _ in pairs(reg) do
        n = n + 1
    end
    if n >= cfg.max then
        return
    end

    local bb, label = makeBB(anchor, cfg.color, 34, 2.4)
    label.TextSize = (cat == "submap") and 13 or 12
    local entry = { bb = bb, label = label, part = anchor, extra = extra, tag = tag }
    if cat == "monster" then
        entry.hl = makeHighlight(inst, cfg.color)
    end
    reg[inst] = entry
end

local lastRecord = 0
local LAST_ERR = ""

local function noteErr(label, err)
    LAST_ERR = label .. ": " .. tostring(err)
    print("[FATAL] " .. LAST_ERR)
end

-- 第一轮：结构分类
local function scanStructure(nodes, nameSet, seen)
    for i = 1, #nodes do
        local node = nodes[i]
        local inst = node.inst
        local cat, prompt, parts = classify(inst, node.depth, nameSet)
        if cat then
            local anchor
            if prompt then
                anchor = prompt.Parent
                if anchor and anchor:IsA("Attachment") then
                    anchor = anchor.Parent
                end
            end
            if not anchor then
                anchor = getRoot(inst) or (inst:IsA("BasePart") and inst)
            end
            if anchor then
                local tag
                if prompt then
                    if cat == "shop" then
                        tag = prompt.ObjectText
                    elseif cat == "item" or cat == "sell" or cat == "exit" then
                        tag = (prompt.ObjectText ~= "" and prompt.ObjectText) or prompt.ActionText
                        if tag == "" then
                            tag = nil
                        end
                    end
                end
                seen[cat][inst] = true
                addEntry(cat, inst, anchor, parts, tag)
            end
        end
    end
end

local function coveredByModel(seenCat, part)
    local node = part
    local lvl = 0
    while node and node ~= Workspace and lvl < 3 do
        if seenCat[node] then
            return true
        end
        node = node.Parent
        lvl = lvl + 1
    end
    return false
end

-- 第二轮：prompt 反查（不依赖命名/层级），顺带清理"一排矿"的容器条目
-- GetDescendants 在大型地图上很贵；缓存 3 秒，避免每 1.2 秒重建整棵列表。
local promptCache, promptCacheAt = nil, 0
local function cachedWorkspaceDescendants()
    local now = os.clock()
    if not promptCache or now - promptCacheAt >= 3 then
        promptCache = Workspace:GetDescendants()
        promptCacheAt = now
    end
    return promptCache
end

local function scanPrompts(seen)
    local all = cachedWorkspaceDescendants()
    local cap = math.min(#all, 40000)
    local itemParents = {}

    for i = 1, cap do
        local d = all[i]
        if d:IsA("ProximityPrompt") and d.Enabled ~= false then
            local part = d.Parent
            if part and part:IsA("Attachment") then
                part = part.Parent
            end
            if part and part:IsA("BasePart") then
                local cat
                if matchPrompt(d.ActionText, CFG.Cat.sell.prompts)
                    or matchPrompt(d.ObjectText, CFG.Cat.sell.prompts) then
                    cat = "sell"
                elseif isPriceText(d.ObjectText) then
                    cat = "shop"
                elseif matchPrompt(d.ActionText, CFG.Cat.item.prompts)
                    or matchPrompt(d.ObjectText, CFG.Cat.item.prompts) then
                    cat = "item"
                elseif matchPrompt(d.ActionText, { "interact", "escape", "leave", "exit" }) then
                    cat = "exit"
                end
                if cat then
                    local tag
                    if cat == "shop" then
                        tag = d.ObjectText
                    elseif cat == "item" or cat == "exit" or cat == "sell" then
                        tag = (d.ObjectText ~= "" and d.ObjectText) or d.ActionText
                        if tag == "" then
                            tag = nil
                        end
                    end
                    -- 物品按点位独立计，其它类别若父模型已覆盖则不重复
                    local already = seen[cat][part]
                        or (cat ~= "item" and coveredByModel(seen[cat], part))
                    if not already then
                        seen[cat][part] = true
                        addEntry(cat, part, part, nil, tag, { noDedupe = true })
                    end
                    if cat == "item" then
                        local p = part.Parent
                        local lvl = 0
                        while p and p ~= Workspace and lvl < 3 do
                            if p:IsA("Model") then
                                itemParents[p] = (itemParents[p] or 0) + 1
                                break
                            end
                            p = p.Parent
                            lvl = lvl + 1
                        end
                    end
                end
            end
        end
    end

    -- 同一容器下 >=2 个采集点：容器整体的条目是噪声，删掉，仅保留各矿点
    for model, cnt in pairs(itemParents) do
        if cnt >= 2 and Reg.item[model] then
            local e = Reg.item[model]
            if e.bb then e.bb:Destroy() end
            if e.hl then e.hl:Destroy() end
            Reg.item[model] = nil
            seen.item[model] = nil
        end
    end
end

local function scanAll()
    LAST_ERR = ""
    local nodes = bfs(Workspace, CFG.Scan.MaxDepth, CFG.Scan.Budget)
    local seen = { item = {}, sell = {}, shop = {}, monster = {}, exit = {}, submap = {} }
    local nameSet = {}

    for i = 1, #nodes do
        local n = tostring(nodes[i].inst.Name)
        nameSet[string.lower(n)] = true
        nameSet[string.gsub(normName(n), "%s+", "")] = true
    end

    local ok1, e1 = pcall(scanStructure, nodes, nameSet, seen)
    if not ok1 then
        noteErr("structure", e1)
    end

    local ok2, e2 = pcall(scanPrompts, seen)
    if not ok2 then
        noteErr("prompts", e2)
    end

    local ok3, e3 = pcall(function()
        for _, cat in ipairs(ORDER) do
            for inst, entry in pairs(Reg[cat]) do
                if not seen[cat][inst] or not inst.Parent then
                    if entry.bb then entry.bb:Destroy() end
                    if entry.hl then entry.hl:Destroy() end
                    Reg[cat][inst] = nil
                end
            end
        end
    end)
    if not ok3 then
        noteErr("cleanup", e3)
    end

    local nowT = os.time()
    if nowT - lastRecord >= 5 then
        lastRecord = nowT
        pcall(recordPlace)
    end
end

-- ============================ 6. 清单与最近目标 ===========================
local nearest = {}
local counts = {}

local function refreshNearest()
    local myPos = cameraPosition()
    for _, cat in ipairs(ORDER) do
        nearest[cat] = nil
        local n = 0
        local best, bestD
        for inst, entry in pairs(Reg[cat]) do
            if entry.part and entry.part.Parent and entryValid(inst) then
                n = n + 1
                local d = (entry.part.Position - myPos).Magnitude
                if not bestD or d < bestD then
                    best, bestD = { inst = inst, part = entry.part, dist = d }, d
                end
            end
        end
        counts[cat] = n
        if best then
            best.tag = Reg[cat][best.inst] and Reg[cat][best.inst].tag or nil
            nearest[cat] = best
        end
    end
end

-- ============================ 7. 状态摘要 =================================
local CAT_LABEL = { item = "物品", sell = "出售", shop = "商店", monster = "怪物", exit = "出口", submap = "子地图" }
local setStatus = function(text) end

local function refreshList()
    local parts = {}
    for _, cat in ipairs(ORDER) do
        parts[#parts + 1] = string.format("%s %d", CAT_LABEL[cat], counts[cat] or 0)
    end
    local line = table.concat(parts, "   ")
    if CFG.Alert.Enabled and nearest.monster and nearest.monster.dist <= CFG.Alert.Range then
        line = line .. string.format("    |    怪物贴近 %dm", math.floor(nearest.monster.dist))
    end
    setStatus(line)
end

-- ============================ 8. 自动交互 / TP =============================
local lastTPPos, lastTPTime = nil, 0

local function firePrompt(prompt)
    if not prompt or not prompt.Enabled then
        return false
    end
    if fireproximityprompt then
        pcall(fireproximityprompt, prompt)
        return true
    end
    pcall(function()
        prompt:InputHoldBegin()
        task.wait(prompt.HoldDuration)
        prompt:InputHoldEnd()
    end)
    return true
end

local function nearestPrompt(cat, range)
    local myPos = cameraPosition()
    local best, bestD
    for inst, entry in pairs(Reg[cat]) do
        if entry.part and entry.part.Parent then
            local d = (entry.part.Position - myPos).Magnitude
            if d <= range and (not bestD or d < bestD) then
                local prompts = localPrompts(inst)
                local prompt
                for _, cand in ipairs(prompts) do
                    if cand.Enabled ~= false then
                        prompt = cand
                        break
                    end
                end
                -- 兜底：prompt 可能挂在子 Part / 子 Model 上，不只直属子节点
                if not prompt then
                    local nested = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
                    if nested and nested.Enabled ~= false then
                        prompt = nested
                    end
                end
                if prompt then
                    best, bestD = prompt, d
                end
            end
        end
    end
    return best, bestD
end

-- 采集/出售点被拿走后 prompt 会 Enabled=false：这种条目不再算"最近"
local function hasLivePrompt(inst)
    local any, live = false, false
    local function walk(node, depth)
        if depth > 3 then
            return
        end
        for _, c in ipairs(node:GetChildren()) do
            if c:IsA("ProximityPrompt") then
                any = true
                if c.Enabled ~= false then
                    live = true
                end
            elseif c:IsA("BasePart") or c:IsA("Attachment") or c:IsA("Model") then
                walk(c, depth + 1)
            end
        end
    end
    walk(inst, 0)
    return any, live
end

entryValid = function(inst)
    if not inst or not inst.Parent then
        return false
    end
    local any, live = hasLivePrompt(inst)
    if any then
        return live
    end
    return true
end

local function teleportTo(cat)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    local camPos = cameraPosition()
    local cands = {}
    for inst, e in pairs(Reg[cat]) do
        if e.part and e.part.Parent and entryValid(inst) then
            cands[#cands + 1] = { entry = e, dist = (e.part.Position - camPos).Magnitude }
        end
    end
    if #cands == 0 then
        return false
    end
    table.sort(cands, function(a, b)
        return a.dist < b.dist
    end)

    -- 同一坐标 5 秒内连续点 TP 视为"这个点已经拿过了"，自动换下一个
    local pick
    for i = 1, #cands do
        local p = cands[i].entry.part.Position
        local sameSpot = lastTPPos and (p - lastTPPos).Magnitude < 6
        if not (sameSpot and (os.clock() - lastTPTime) < 5) then
            pick = cands[i].entry
            break
        end
    end
    pick = pick or cands[1].entry

    root.CFrame = CFrame.new(pick.part.Position + Vector3.new(0, CFG.TP.OffsetY, 0))
    lastTPPos = pick.part.Position
    lastTPTime = os.clock()
    return true
end

local function teleportToNearestItem()
    return teleportTo("item")
end

local SELL_TAGS = { "scrap", "metal", "junk", "copper", "gold", "iron", "parts", "ore" }

local function isSellTool(t)
    if not t:IsA("Tool") then
        return false
    end
    local name = tostring(t.Name):lower()
    for _, tag in ipairs(SELL_TAGS) do
        if name:find(tag, 1, true) then
            return true
        end
    end
    return false
end

-- 废料可能躺在角色、Backpack，或游戏自定义的背包/物品栏 Folder 里
local function toolContainers()
    local list = {}
    local char = LocalPlayer.Character
    if char then
        table.insert(list, char)
    end
    local pack = LocalPlayer:FindFirstChild("Backpack")
    if pack then
        table.insert(list, pack)
    end
    local BAG_TAGS = { "invent", "item", "gear", "hotbar", "bag", "slot" }
    for _, c in ipairs(LocalPlayer:GetChildren()) do
        if c:IsA("Folder") then
            local n = c.Name:lower()
            for _, tag in ipairs(BAG_TAGS) do
                if n:find(tag, 1, true) then
                    table.insert(list, c)
                    break
                end
            end
        end
    end
    return list
end

local function gatherTools()
    local tools, seen = {}, {}
    for _, box in ipairs(toolContainers()) do
        for _, t in ipairs(box:GetChildren()) do
            if t:IsA("Tool") and not seen[t] then
                seen[t] = true
                table.insert(tools, t)
            end
        end
    end
    table.sort(tools, function(a, b)
        local am = isSellTool(a) and 1 or 0
        local bm = isSellTool(b) and 1 or 0
        return am > bm
    end)
    return tools
end

local function statSum()
    local sum = 0
    local ls = LocalPlayer:FindFirstChild("leaderstats")
    if ls then
        for _, v in ipairs(ls:GetChildren()) do
            if v:IsA("IntValue") or v:IsA("NumberValue") then
                sum = sum + (tonumber(v.Value) or 0)
            end
        end
    end
    return sum
end

local function toolCount()
    local n = 0
    for _ in ipairs(gatherTools()) do
        n = n + 1
    end
    return n
end

-- 快捷栏数字键兜底（部分游戏只认输入事件，不认 EquipTool）
local function pressHotbar(i)
    if i < 1 or i > 9 then
        return false
    end
    local key = tostring(i)
    if type(keypress) == "function" then
        pcall(keypress, key)
        return true
    end
    if type(keyclick) == "function" then
        pcall(keyclick, key)
        return true
    end
    local vim
    pcall(function()
        vim = game:GetService("VirtualInputManager")
    end)
    if vim and type(vim.SendKeyEvent) == "function" then
        return pcall(function()
            vim:SendKeyEvent(true, key, false, game)
            task.wait(0.05)
            vim:SendKeyEvent(false, key, false, game)
        end)
    end
    return false
end

local function waitAlive(timeout)
    local t0 = os.clock()
    repeat
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart") then
            return true
        end
        task.wait(0.2)
    until os.clock() - t0 > (timeout or 6)
    return false
end

equipScrap = function()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        return false
    end
    local holding = char:FindFirstChildOfClass("Tool")
    if holding and isSellTool(holding) then
        return true
    end

    local function tryEquip(t)
        if t.Parent == char then
            return true
        end
        pcall(function()
            hum:EquipTool(t)
        end)
        task.wait(0.12)
        if t.Parent == char then
            return true
        end
        -- 游戏屏蔽 Humanoid:EquipTool 时，客户端直接把工具挂到角色上
        pcall(function()
            t.Parent = char
        end)
        task.wait(0.08)
        return t.Parent == char
    end

    local tools = gatherTools()
    for _, t in ipairs(tools) do
        if isSellTool(t) and tryEquip(t) then
            return true
        end
    end
    for _, t in ipairs(tools) do
        if tryEquip(t) then
            return true
        end
    end
    for i = 1, 9 do
        if pressHotbar(i) then
            task.wait(0.15)
            if char:FindFirstChildOfClass("Tool") then
                return true
            end
        end
    end
    return false
end

-- 一次完整出售：确保持有废料 → 触发 → 用"背包工具数是否减少"判断真的卖掉
trySell = function(range)
    range = range or 90
    if not waitAlive(6) then
        return false, "角色未就绪"
    end
    local prompt = nearestPrompt("sell", range)
    if not prompt then
        return false, "范围内没有出售 prompt"
    end
    local before = toolCount()
    local equipped = equipScrap()
    task.wait(0.2)
    if not equipped and before == 0 then
        firePrompt(prompt)
        task.wait(0.25)
        firePrompt(prompt)
        return true, "已触发（无手持工具）"
    end
    for attempt = 1, CFG.Farm.SellRounds do
        if prompt.Enabled == false then
            return true, "已出售"
        end
        equipScrap()
        if attempt > 1 then
            pressHotbar(attempt - 1)
        end
        firePrompt(prompt)
        task.wait(0.4)
        if prompt.Enabled == false then
            return true, "已出售"
        end
        if toolCount() < before then
            return true, "已出售"
        end
        local again = nearestPrompt("sell", range)
        if again then
            prompt = again
        end
    end
    return false, "触发了但背包没减少（没真正拿在手上）"
end

local function sellNow()
    if not nearest.sell then
        return false, "还没有扫到出售点"
    end
    teleportTo("sell")
    task.wait(0.5)
    return trySell(80)
end

local function teleportPlace(id)
    id = tonumber(id)
    if not id or id <= 0 then
        return false, "PlaceId 非法"
    end
    if type(TeleportService) ~= "table" and type(TeleportService) ~= "userdata" then
        return false, "TeleportService 不可用"
    end
    if type(TeleportService.Teleport) ~= "function" then
        return false, "执行器未暴露 TeleportService:Teleport"
    end
    local ok, err = pcall(function()
        TeleportService:Teleport(id, LocalPlayer)
    end)
    if ok then
        return true, "已发起传送 → " .. tostring(id)
    end
    return false, tostring(err)
end

-- ============================ 9. 报告 =====================================
local function fullName(inst)
    local ok, name = pcall(function()
        return inst:GetFullName()
    end)
    return ok and name or inst.Name
end

local function addPlaceCandidate(out, value, src)
    local text = tostring(value)
    for digits in string.gmatch(text, "%d+") do
        local n = tonumber(digits)
        if n and #digits >= 7 and #digits <= 13 and n ~= (tonumber(game.PlaceId) or 0) then
            if not out[n] then
                out[n] = src
            end
        end
    end
end

-- 从属性、PlaceId/Teleport 命名 Value、传送点 prompt 里挖候选子宇宙
local function detectPlaceIds()
    local out = {}
    local nodes = Workspace:GetDescendants()
    local cap = math.min(#nodes, 12000)
    for i = 1, cap do
        local inst = nodes[i]
        local okA, attrs = pcall(function()
            return inst:GetAttributes()
        end)
        if okA and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                local kn = lower(k)
                if string.find(kn, "place") or string.find(kn, "destination")
                    or string.find(kn, "teleport") or string.find(kn, "subplace") then
                    addPlaceCandidate(out, v, fullName(inst) .. " · attr " .. tostring(k))
                end
            end
        end
        if inst:IsA("StringValue") or inst:IsA("NumberValue") or inst:IsA("IntValue") then
            local nm = lower(inst.Name)
            if string.find(nm, "place") or string.find(nm, "destination") or string.find(nm, "teleport") then
                addPlaceCandidate(out, inst.Value, fullName(inst))
            end
        end
        if inst:IsA("Model") and string.find(lower(inst.Name), "teleport") then
            local prompt = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
            if prompt then
                addPlaceCandidate(out, prompt.ObjectText .. " " .. prompt.ActionText,
                    fullName(inst) .. " · prompt")
            end
        end
    end
    return out
end

local function universeLines()
    local L = {}
    L[#L + 1] = string.format("[UNIVERSE] GameId=%s 当前Place=%s 主图=%s",
        tostring(game.GameId or 0), tostring(game.PlaceId or 0), tostring(UNIV.main))
    local ids = {}
    for id in pairs(UNIV.places) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    if #ids == 0 then
        L[#L + 1] = "  (尚未记录任何 Place)"
    end
    for i = 1, #ids do
        local id = ids[i]
        local r = UNIV.places[id]
        local c = r.counts or {}
        L[#L + 1] = string.format("  %s %s%s  item%s sell%s shop%s mon%s exit%s sub%s",
            tostring(id), tostring(r.name or ""), (id == UNIV.main and " [主图]" or ""),
            tostring(c.item or 0), tostring(c.sell or 0), tostring(c.shop or 0),
            tostring(c.monster or 0), tostring(c.exit or 0), tostring(c.submap or 0))
    end
    local cands = detectPlaceIds()
    local cids = {}
    for id in pairs(cands) do
        cids[#cids + 1] = id
    end
    table.sort(cids)
    if #cids > 0 then
        L[#L + 1] = "  候选子宇宙 PlaceId:"
        for i = 1, math.min(#cids, 12) do
            L[#L + 1] = string.format("    %s  ← %s", tostring(cids[i]), tostring(cands[cids[i]]))
        end
    end
    return L
end

local function printUniverse()
    local text = table.concat(universeLines(), "\n")
    print(text)
    if setclipboard then
        pcall(setclipboard, text)
    end
    return text
end

local function bboxCenter(inst)
    if inst:IsA("Model") then
        local ok, cf, size = pcall(function()
            return inst:GetBoundingBox()
        end)
        if ok and cf then
            return cf.Position, size
        end
    end
    local minV, maxV, n
    for _, d in ipairs(inst:GetDescendants()) do
        if d:IsA("BasePart") then
            local p = d.Position
            n = (n or 0) + 1
            if not minV then
                minV, maxV = p, p
            else
                minV = Vector3.new(math.min(minV.X, p.X), math.min(minV.Y, p.Y), math.min(minV.Z, p.Z))
                maxV = Vector3.new(math.max(maxV.X, p.X), math.max(maxV.Y, p.Y), math.max(maxV.Z, p.Z))
            end
            if n >= 300 then
                break
            end
        end
    end
    if minV then
        return (minV + maxV) * 0.5, (maxV - minV)
    end
    return nil, nil
end

local function buildReport()
    local L = {}
    local function add(fmt, ...) L[#L + 1] = string.format(fmt, ...) end

    add("=== FATAL APES SCAN v3.0 ===")
    add("Place: %s | 玩家: %s", tostring(game.PlaceId), tostring(LocalPlayer.Name))

    for _, cat in ipairs(ORDER) do
        local names = {}
        local n = 0
        for inst, e in pairs(Reg[cat]) do
            n = n + 1
            local key = inst.Name
            if cat ~= "shop" and cat ~= "monster" and cat ~= "submap"
                and e.tag and #tostring(e.tag) > 0 then
                key = tostring(e.tag)
            elseif cat == "shop" and e.tag then
                key = string.format("%s [%s]", inst.Name, tostring(e.tag))
            end
            names[key] = (names[key] or 0) + 1
        end
        add("\n[%s] total=%d", cat:upper(), n)
        for k, v in pairs(names) do
            add("  %-36s x%d", tostring(k), v)
        end
        if nearest[cat] then
            local pos = nearest[cat].part.Position
            add("  nearest: %s @ %.0f, %.0f, %.0f (%.0fm)",
                tostring(nearest[cat].inst.Name), pos.X, pos.Y, pos.Z, nearest[cat].dist)
        end
    end

    add("")
    for _, line in ipairs(universeLines()) do
        add("%s", line)
    end

    if LAST_ERR ~= "" then
        add("\n[ERRORS] %s", LAST_ERR)
    end

    local totalBB, shownBB = 0, 0
    for _, cat in ipairs(ORDER) do
        for _, e in pairs(Reg[cat]) do
            if e.bb then
                totalBB = totalBB + 1
                if e.bb.Enabled then
                    shownBB = shownBB + 1
                end
            end
        end
    end
    add("\n[RENDER] esp=%s bb=%d on=%d | 物品ESP=%s 怪物ESP=%s 出口ESP=%s",
        tostring(espFolder.Parent and espFolder.Parent.Name),
        totalBB, shownBB,
        tostring(CFG.Cat.item.on), tostring(CFG.Cat.monster.on), tostring(CFG.Cat.exit.on))

    -- 容器结构：子地图到底叫什么，看这里
    add("\n[CONTAINERS] ≥40 部件的容器（depth≤3）")
    local cons = {}
    for _, node in ipairs(bfs(Workspace, 3, 6000)) do
        local inst = node.inst
        if inst:IsA("Model") or inst:IsA("Folder") then
            local parts = countParts(inst, 400)
            if parts >= 40 then
                local center, size = bboxCenter(inst)
                cons[#cons + 1] = { name = inst.Name, parts = parts, center = center, size = size }
            end
        end
    end
    table.sort(cons, function(a, b) return a.parts > b.parts end)
    for i = 1, math.min(#cons, 24) do
        local c = cons[i]
        if c.center then
            add("  %-28s parts=%-4d center=%.0f,%.0f,%.0f size=%.0fx%.0fx%.0f",
                c.name, c.parts, c.center.X, c.center.Y, c.center.Z,
                c.size and c.size.X or 0, c.size and c.size.Y or 0, c.size and c.size.Z or 0)
        else
            add("  %-28s parts=%d", c.name, c.parts)
        end
    end
    if #cons == 0 then
        add("  (none)")
    end

    add("\n[PROMPTS] 全部交互点")
    local count = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") and count < 160 then
            count = count + 1
            local part = d.Parent
            if part and part:IsA("Attachment") then
                part = part.Parent
            end
            local holder = part
            if part and part:IsA("BasePart") then
                local up = part.Parent
                if up and up ~= Workspace then
                    holder = up
                end
            end
            add("  %-24s act=%-16s obj=%-18s hold=%.1f",
                tostring(holder and holder.Name or "?"),
                tostring(d.ActionText), tostring(d.ObjectText), d.HoldDuration)
        end
    end
    if count == 0 then
        add("  (none)")
    end

    add("\n[REMOTES]")
    local rn = 0
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if (d:IsA("RemoteEvent") or d:IsA("RemoteFunction")) and rn < 80 then
            rn = rn + 1
            add("  %s", d.Name)
        end
    end
    if rn == 0 then
        add("  (none)")
    end

    return table.concat(L, "\n")
end

local function printReport()
    local txt = buildReport()
    print(txt)
    if setclipboard then
        pcall(setclipboard, txt)
    end
    return txt
end

-- ============================ 灵动岛面板状态元素 ============================
local statusEl = nil
local farmStatus = nil
local startFarm, stopFarm

local UI = { Refresh = function() end }
local DRAW = (type(Drawing) == "table" and type(Drawing.new) == "function") and Drawing or nil
if not DRAW then
    task.defer(function()
        print("[FATAL] 当前执行器没有 Drawing 库：方框/天线/骨骼不可用，其余功能正常")
    end)
end
local visCache = setmetatable({}, { __mode = "k" })

local function newDraw(kind)
    if not DRAW then
        return nil
    end
    local ok, obj = pcall(DRAW.new, kind)
    if not ok or not obj then
        return nil
    end
    pcall(function()
        obj.Visible = false
        obj.Transparency = 1
    end)
    return obj
end

local function w2s(pos)
    local ok, sp = pcall(function()
        return Camera:WorldToViewportPoint(pos)
    end)
    if not ok or not sp or sp.Z <= 0 then
        return nil
    end
    return Vector2.new(sp.X, sp.Y)
end

local function getVis(inst)
    local c = visCache[inst]
    if not c then
        c = { bones = {} }
        visCache[inst] = c
    end
    return c
end

local R15_BONES = {
    { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local R6_BONES = {
    { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
    { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local function partPos(inst, name)
    local p = inst:FindFirstChild(name, true)
    if p and p:IsA("BasePart") then
        return p.Position
    end
    return nil
end

local function updateVisuals()
    if not DRAW then
        return
    end
    local used = {}
    local camPos = cameraPosition()
    local list = {}
    for inst, e in pairs(Reg.monster) do
        if e.part and e.part.Parent then
            list[#list + 1] = { inst = inst, entry = e, dist = (e.part.Position - camPos).Magnitude }
        end
    end
    table.sort(list, function(a, b)
        return a.dist < b.dist
    end)

    for i = 1, math.min(#list, 12) do
        local inst = list[i].inst
        local entry = list[i].entry
        local c = getVis(inst)
        used[inst] = true

        if not c.parts then
            c.parts = {}
            for _, d in ipairs(inst:GetDescendants()) do
                if d:IsA("BasePart") then
                    c.parts[#c.parts + 1] = d
                end
            end
        end

        -- 方框
        local minX, minY, maxX, maxY
        for pi = 1, #c.parts do
            local d = c.parts[pi]
            if d and d.Parent then
                local sp = w2s(d.Position)
                if sp then
                    minX = minX and math.min(minX, sp.X) or sp.X
                    maxX = maxX and math.max(maxX, sp.X) or sp.X
                    minY = minY and math.min(minY, sp.Y) or sp.Y
                    maxY = maxY and math.max(maxY, sp.Y) or sp.Y
                end
            end
        end
        if not c.box then
            c.box = newDraw("Square")
            if c.box then
                pcall(function()
                    c.box.Thickness = 1.5
                    c.box.Filled = false
                    c.box.Color = Color3.fromRGB(255, 62, 62)
                end)
            end
        end
        if c.box then
            local show = CFG.Visual.Box and minX ~= nil
            pcall(function()
                c.box.Visible = show
                if show then
                    c.box.Position = Vector2.new(minX - 3, minY - 3)
                    c.box.Size = Vector2.new(maxX - minX + 6, maxY - minY + 6)
                end
            end)
        end

        -- 天线
        local headPos = partPos(inst, "Head") or entry.part.Position
        local headSp = w2s(headPos)
        if not c.tracer then
            c.tracer = newDraw("Line")
            if c.tracer then
                pcall(function()
                    c.tracer.Thickness = 1
                    c.tracer.Color = Color3.fromRGB(255, 62, 62)
                    c.tracer.Transparency = 0.35
                end)
            end
        end
        if c.tracer then
            local show = CFG.Visual.Tracer and headSp ~= nil
            pcall(function()
                c.tracer.Visible = show
                if show then
                    local vp = Camera.ViewportSize
                    c.tracer.From = Vector2.new(vp.X / 2, vp.Y)
                    c.tracer.To = headSp
                end
            end)
        end

        -- 骨骼
        local bones = R15_BONES
        if not inst:FindFirstChild("UpperTorso", true) then
            bones = R6_BONES
        end
        if not c.joints or #c.joints ~= #bones then
            c.joints = {}
            for bi = 1, #bones do
                c.joints[bi] = {
                    partPos(inst, bones[bi][1]),
                    partPos(inst, bones[bi][2]),
                }
            end
        end
        for bi = 1, #bones do
            local pair = c.joints[bi] or {}
            local aPos, bPos = pair[1], pair[2]
            local aSp = aPos and w2s(aPos)
            local bSp = bPos and w2s(bPos)
            local line = c.bones[bi]
            if not line then
                line = newDraw("Line")
                if line then
                    pcall(function()
                        line.Thickness = 1
                        line.Color = Color3.fromRGB(255, 240, 240)
                        line.Transparency = 0.25
                    end)
                end
                c.bones[bi] = line
            end
            if line then
                local show = CFG.Visual.Skeleton and aSp ~= nil and bSp ~= nil
                pcall(function()
                    line.Visible = show
                    if show then
                        line.From = aSp
                        line.To = bSp
                    end
                end)
            end
        end
    end

    for inst, c in pairs(visCache) do
        if not used[inst] then
            if c.box then pcall(function() c.box.Visible = false end) end
            if c.tracer then pcall(function() c.tracer.Visible = false end) end
            for _, line in pairs(c.bones) do
                if line then pcall(function() line.Visible = false end) end
            end
        end
    end
end
local farmRunning = false

local function setFarmStatus(text)
    if farmStatus then
        farmStatus:SetContent(text)
    end
end

local function pickFarmTarget(visited)
    local camPos = cameraPosition()
    local best, bestD
    for inst, e in pairs(Reg.item) do
        if not visited[inst] and e.part and e.part.Parent and entryValid(inst) then
            local d = (e.part.Position - camPos).Magnitude
            if d < 3000 and (not bestD or d < bestD) then
                best, bestD = { inst = inst, part = e.part }, d
            end
        end
    end
    return best
end

local function tpToPart(part)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    root.CFrame = CFrame.new(part.Position + Vector3.new(0, CFG.TP.OffsetY, 0))
    return true
end

-- 落地 → 校验距离 → 触发采集（长按类 prompt 用 InputHold 模拟）
local function collectAt(part)
    if not tpToPart(part) then
        return false
    end
    task.wait(CFG.Farm.StepWait)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if root and (root.Position - part.Position).Magnitude > CFG.Farm.MaxTPGap then
        return false
    end
    local prompt = nearestPrompt("item", 32)
    if not prompt then
        return false
    end
    local beforeTools = toolCount()
    local beforeStats = statSum()
    if type(fireproximityprompt) == "function" then
        firePrompt(prompt)
    else
        pcall(function()
            prompt:InputHoldBegin()
            task.wait(math.max(tonumber(prompt.HoldDuration) or 0.1, 0.05) + 0.1)
            prompt:InputHoldEnd()
        end)
    end
    task.wait(0.3)
    -- 真的捡到才计入待售：prompt 被消耗 / 拿到工具 / leaderstats 数值增长
    if prompt.Enabled == false then
        return true
    end
    if toolCount() > beforeTools then
        return true
    end
    if statSum() > beforeStats then
        return true
    end
    return false
end

-- 卖一轮：传回收机 → 掏背包工具 → 连点 Sell scrap
local function doSell()
    setFarmStatus("前往回收机")
    teleportTo("sell")
    task.wait(0.45)
    local sold = 0
    for _ = 1, 3 do
        if not farmRunning then
            break
        end
        local ok = trySell(90)
        if not ok then
            break
        end
        sold = sold + 1
        local remain = false
        for _, t in ipairs(gatherTools()) do
            if isSellTool(t) then
                remain = true
                break
            end
        end
        if not remain then
            break
        end
        task.wait(0.15)
    end
    return sold
end

stopFarm = function()
    farmRunning = false
    CFG.Farm.Auto = false
    setFarmStatus("已停止")
    UI.Refresh()
end

startFarm = function()
    if farmRunning then
        return true
    end
    farmRunning = true
    CFG.Farm.Auto = true
    UI.Refresh()
    task.spawn(function()
        pcall(scanAll)
        task.wait(0.35)
        local cycles = 0
        local emptyRounds = 0
        local totalSold = 0
        while farmRunning and cycles < 500 do
            cycles = cycles + 1
            local visited = {}
            local collected = 0
            local pending = 0
            local attempts = 0

            while farmRunning and collected < CFG.Farm.MaxItems and attempts < 200 do
                attempts = attempts + 1
                local target = pickFarmTarget(visited)
                if not target then
                    break
                end
                visited[target.inst] = true
                setFarmStatus(string.format("采集 %d | 待售 %d", collected, pending))
                if collectAt(target.part) then
                    collected = collected + 1
                    pending = pending + 1
                end
                if pending >= CFG.Farm.SellEvery then
                    totalSold = totalSold + (doSell() or 0)
                    pending = 0
                end
            end

            if not farmRunning then
                break
            end

            if pending > 0 then
                totalSold = totalSold + (doSell() or 0)
            end

            -- 只有真的卖过东西才去商店，避免一开启就空跑商店/回收机
            if farmRunning and totalSold > 0 and nearest.shop then
                setFarmStatus("前往商店")
                teleportTo("shop")
                task.wait(0.4)
            end

            if collected == 0 then
                emptyRounds = emptyRounds + 1
                if emptyRounds >= 2 then
                    setFarmStatus("全图已采空，自动关闭")
                    break
                end
                setFarmStatus("等待刷新")
                task.wait(CFG.Farm.IdleWait)
            else
                emptyRounds = 0
                task.wait(CFG.Farm.CycleWait)
            end
        end
        farmRunning = false
        CFG.Farm.Auto = false
        UI.Refresh()
        setFarmStatus("完成")
    end)
    return true
end
updateLabels = function()
    local camPos = cameraPosition()
    for _, cat in ipairs(ORDER) do
        local cfg = CFG.Cat[cat]
        for inst, e in pairs(Reg[cat]) do
            if e.bb and e.part and e.part.Parent then
                local d = (e.part.Position - camPos).Magnitude
                if cfg.on and d <= 420 and entryValid(inst) then
                    e.bb.Enabled = true
                    local text
                    if cat == "submap" and e.extra then
                        text = string.format("%s [%d]", inst.Name, e.extra)
                    elseif cat == "shop" and e.tag then
                        text = string.format("%s %s", inst.Name, tostring(e.tag))
                    elseif e.tag and #tostring(e.tag) > 0 then
                        text = tostring(e.tag)
                    else
                        text = inst.Name
                    end
                    e.label.Text = string.format("%s  %dm", text, math.floor(d))
                else
                    e.bb.Enabled = false
                end
            end
        end
    end
end

-- ============================ 灵动岛控件（原手写面板迁移） ============================
local R = IslandAPI.Raw

local visualGroup = R.newGroup("视觉")
local visualPage = R.newPage(visualGroup, "视觉 / ESP")

R.addToggle(visualPage, {
    title = "透视怪物",
    value = CFG.Cat.monster.on,
    callback = function(v)
        CFG.Cat.monster.on = v
        for _, e in pairs(Reg.monster) do
            if e.bb then e.bb.Enabled = v end
            if e.hl then e.hl.Enabled = v end
        end
        pcall(updateLabels)
    end,
})
R.addToggle(visualPage, { title = "方框",   value = CFG.Visual.Box,      callback = function(v) CFG.Visual.Box = v end })
R.addToggle(visualPage, { title = "天线",   value = CFG.Visual.Tracer,    callback = function(v) CFG.Visual.Tracer = v end })
R.addToggle(visualPage, { title = "骨骼",   value = CFG.Visual.Skeleton,  callback = function(v) CFG.Visual.Skeleton = v end })
R.addToggle(visualPage, { title = "出口",   value = CFG.Cat.exit.on,       callback = function(v) CFG.Cat.exit.on = v; pcall(updateLabels) end })
R.addToggle(visualPage, { title = "物品",   value = CFG.Cat.item.on,       callback = function(v) CFG.Cat.item.on = v; pcall(updateLabels) end })
R.addToggle(visualPage, { title = "出售点", value = CFG.Cat.sell.on,       callback = function(v) CFG.Cat.sell.on = v; pcall(updateLabels) end })
R.addToggle(visualPage, { title = "商店",   value = CFG.Cat.shop.on,       callback = function(v) CFG.Cat.shop.on = v; pcall(updateLabels) end })
R.addToggle(visualPage, { title = "怪物贴近提示", value = CFG.Alert.Enabled, callback = function(v) CFG.Alert.Enabled = v; pcall(refreshList) end })
R.addSlider(visualPage, { title = "提示距离", min = 20, max = 200, step = 5, value = CFG.Alert.Range, callback = function(v) CFG.Alert.Range = v end })

local tpGroup = R.newGroup("传送")
local tpPage = R.newPage(tpGroup, "传送")
R.addButton(tpPage, { title = "传送到最近出售点", callback = function()
    local ok = teleportTo("sell")
    print("[FATAL] 出售点 " .. (ok and "已传送" or "未找到"))
end })
R.addButton(tpPage, { title = "传送到最近商店", callback = function()
    local ok = teleportTo("shop")
    print("[FATAL] 商店 " .. (ok and "已传送" or "未找到"))
end })
R.addButton(tpPage, { title = "传送到最近物品（自动捡）", callback = function()
    local ok = teleportTo("item")
    if not ok then
        print("[FATAL] 没有可捡的物品")
        return
    end
    task.wait(0.25)
    local prompt = nearestPrompt("item", 32)
    if prompt then
        firePrompt(prompt)
        print("[FATAL] 已落地并采集")
    else
        print("[FATAL] 已传送，范围内没有采集 prompt")
    end
end })

-- ============================ 移动页：移速 / 穿墙 ============================
local baseWalk = {}
local noclipSaved = {}
local DEFAULT_WALK = 16

local function currentHumanoid()
    local char = LocalPlayer.Character
    return char, char and char:FindFirstChildOfClass("Humanoid")
end

local function applySpeed()
    local char, hum = currentHumanoid()
    if not (char and hum and hum.Health > 0) then
        return false
    end
    if baseWalk[hum] == nil then
        baseWalk[hum] = tonumber(hum.WalkSpeed) or DEFAULT_WALK
    end
    local target = CFG.Move.SpeedEnabled and tonumber(CFG.Move.Speed) or baseWalk[hum]
    if target and math.abs(hum.WalkSpeed - target) > 0.05 then
        pcall(function() hum.WalkSpeed = target end)
    end
    return true
end

local function restoreNoclip()
    if next(noclipSaved) == nil then
        return
    end
    local char = LocalPlayer.Character
    if char then
        for _, obj in ipairs(char:GetDescendants()) do
            if obj:IsA("BasePart") then
                local orig = noclipSaved[obj]
                pcall(function() obj.CanCollide = (orig == nil) and true or orig end)
            end
        end
    end
    for part, orig in pairs(noclipSaved) do
        if part.Parent then
            pcall(function() part.CanCollide = orig end)
        end
    end
    noclipSaved = {}
end

local function applyNoclip()
    local char = currentHumanoid()
    if not char then
        return
    end
    -- 清掉上一具角色留下的引用，避免表无限增长
    for part in pairs(noclipSaved) do
        if not part.Parent then
            noclipSaved[part] = nil
        end
    end
    for _, obj in ipairs(char:GetDescendants()) do
        if obj:IsA("BasePart") then
            if noclipSaved[obj] == nil then
                noclipSaved[obj] = obj.CanCollide
            end
            if obj.CanCollide then
                pcall(function() obj.CanCollide = false end)
            end
        end
    end
end

local function setNoclip(on)
    CFG.Move.Noclip = on and true or false
    if CFG.Move.Noclip then
        applyNoclip()
    else
        restoreNoclip()
    end
end

local function setSpeedEnabled(on)
    CFG.Move.SpeedEnabled = on and true or false
    applySpeed()
end

-- 角色重生后重新绑定；穿墙开启时立刻对新角色生效
LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.35)
    baseWalk = {}
    noclipSaved = {}
    applySpeed()
    if CFG.Move.Noclip then
        applyNoclip()
    end
end)

-- 每帧维持穿墙；移速开启时也持续写回，防止游戏把 WalkSpeed 重置
RunService.Stepped:Connect(function()
    if CFG.Move.SpeedEnabled then
        applySpeed()
    end
    if CFG.Move.Noclip then
        applyNoclip()
    end
end)

local moveGroup = R.newGroup("移动")
local movePage = R.newPage(moveGroup, "移动 / 速度与穿墙")
local moveStatus = R.addStatus(movePage, { title = "移动状态", content = "默认移速 | 穿墙关闭" })

local function refreshMoveStatus()
    if not moveStatus then
        return
    end
    local speedText = CFG.Move.SpeedEnabled and tostring(CFG.Move.Speed) or "默认"
    moveStatus:SetContent(string.format("移速：%s | 穿墙：%s", speedText, CFG.Move.Noclip and "开" or "关"))
end

local speedToggle
speedToggle = R.addToggle(movePage, {
    title = "修改移速",
    value = CFG.Move.SpeedEnabled,
    callback = function(v)
        setSpeedEnabled(v)
        refreshMoveStatus()
    end,
})
R.addSlider(movePage, {
    title = "移动速度", min = 16, max = 300, step = 1,
    value = CFG.Move.Speed,
    callback = function(v)
        CFG.Move.Speed = v
        if CFG.Move.SpeedEnabled then
            applySpeed()
        end
        refreshMoveStatus()
    end,
})
R.addToggle(movePage, {
    title = "穿墙（Noclip）",
    value = CFG.Move.Noclip,
    callback = function(v)
        setNoclip(v)
        refreshMoveStatus()
    end,
})
R.addButton(movePage, { title = "恢复默认移速", callback = function()
    CFG.Move.SpeedEnabled = false
    if speedToggle then speedToggle:Set(false) end
    applySpeed()
    refreshMoveStatus()
end })
R.addParagraph(movePage, "说明", "移速开启后持续写回；穿墙关闭角色所有 BasePart 碰撞，关闭开关或重生后恢复。")

task.spawn(function()
    task.wait(0.6)
    applySpeed()
    if CFG.Move.Noclip then
        applyNoclip()
    end
    refreshMoveStatus()
end)

local farmGroup = R.newGroup("刷钱")
local farmPage = R.newPage(farmGroup, "刷钱")
farmStatus = R.addStatus(farmPage, { title = "刷钱状态", content = "待机" })
R.addToggle(farmPage, {
    title = "一键刷钱",
    value = CFG.Farm.Auto,
    callback = function(v)
        if v then startFarm() else stopFarm() end
    end,
})
R.addSlider(farmPage, {
    title = "每采几个卖一次", min = 1, max = 99, step = 1,
    value = CFG.Farm.SellEvery,
    callback = function(v) CFG.Farm.SellEvery = v end,
})
R.addParagraph(farmPage, "流程", "传送矿点 → 拾取 → 满 N 个回回收机 → 出售 → 继续，采空自动关闭")
R.addButton(farmPage, { title = "一键出售（TP+掏包）", callback = function()
    local ok, msg = sellNow()
    print("[FATAL] " .. tostring(msg))
    if farmStatus then farmStatus:SetContent(tostring(msg)) end
end })
R.addButton(farmPage, { title = "停止刷钱", callback = function() stopFarm() end })
R.addButton(farmPage, { title = "保存配置", callback = function()
    local ok = saveConfig()
    if farmStatus then farmStatus:SetContent(ok and "配置已保存" or "保存失败") end
end })
R.addButton(farmPage, { title = "卸载脚本", callback = function()
    local api = ENV.FATAL_SCAN
    if api and api.Unload then pcall(function() api:Unload() end) end
end })

statusEl = R.addStatus(visualPage, { title = "扫描摘要", content = "" })
setStatus = function(text)
    if statusEl then statusEl:SetContent(text) end
end
local lastScan, lastList, lastLabel, lastVis, lastClock = 0, 0, 0, 0, 0

RunService.RenderStepped:Connect(function()
    local now = os.clock()

    if Workspace.CurrentCamera and Workspace.CurrentCamera ~= Camera then
        Camera = Workspace.CurrentCamera
    end
    -- 相机换代/重生后 ESP 容器可能被卸载，每帧兜底挂回去
    if espFolder and Camera and espFolder.Parent ~= Camera then
        espFolder.Parent = Camera
    end

    if now - lastScan >= SCAN_INTERVAL then
        lastScan = now
        pcall(scanAll)
        pcall(refreshNearest)
    end

    if now - lastList >= 0.3 then
        lastList = now
        pcall(refreshList)
    end

    if now - lastLabel >= 0.15 then
        lastLabel = now
        pcall(updateLabels)
    end

    if now - lastVis >= 0.08 then
        lastVis = now
        pcall(updateVisuals)
    end


end)
local api = {}
function api.Unload()
    saveConfig()
    farmRunning = false
    restoreNoclip()
    CFG.Move.SpeedEnabled = false
    applySpeed()
    IslandAPI.Destroy()
    if espFolder then espFolder:Destroy() end
    if DRAW then
        for _, c in pairs(visCache) do
            if c.box then pcall(function() c.box:Remove() end) end
            if c.tracer then pcall(function() c.tracer:Remove() end) end
            for _, line in pairs(c.bones) do
                if line then pcall(function() line:Remove() end) end
            end
        end
    end
    ENV.FATAL_SCAN = nil
end
function api.Config()
    return CFG
end
function api.Report()
    return printReport()
end
function api.Scan()
    scanAll()
    refreshNearest()
    refreshList()
    return counts
end
function api.TP()
    return teleportToNearestItem()
end
function api.Sell()
    local p = nearestPrompt("sell", 60)
    return p and firePrompt(p) or false
end
function api.Places()
    return UNIV
end
function api.UniverseText()
    return printUniverse()
end
function api.Teleport(id)
    return teleportPlace(id)
end
function api.BackToMain()
    return teleportPlace(UNIV.main)
end
function api.StartFarm()
    return startFarm()
end
function api.StopFarm()
    return stopFarm()
end
function api.SetMain(id)
    id = tonumber(id)
    if not id or id <= 0 then
        return false
    end
    UNIV.main = id
    saveUniverse()
    return true
end
ENV.FATAL_SCAN = api

-- ============================ 启动引导 ============================
IslandAPI.SetQuiet(true)
IslandAPI.ShowLoader()
IslandAPI.StartAutoLoad(3.2)

task.spawn(function()
	IslandAPI.FlushNav()
	if #IslandAPI.pages > 0 then
		IslandAPI.SelectPage(1)
	end
	IslandAPI.SetQuiet(false)
	IslandAPI.FeaturesReady()
end)

pcall(function()
	local env = getgenv and getgenv()
	if env then env.DynamicIsland = IslandAPI end
end)

-- F1 开关面板（与旧版一致）
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.F1 then
		IslandAPI.TogglePanel()
	end
end)

pcall(scanAll)
pcall(refreshNearest)
pcall(refreshList)

print("[FATAL APES] 灵动岛 UI 版已加载 | 点顶部胶囊 / F1 开面板 | 视觉·传送·移动·刷钱 四页")
