--[[
===========================================================================
  BCNK · DooRs
  界面：灵动岛控制台（iOS Dynamic Island 风格）
  结构：Environment 兼容层 / ESP 渲染库 / 功能载荷 / 灵动岛 UI
        已剥离原框架壳（UI 库、存档、主题、信息页、混淆块）
===========================================================================
]]

local IslandAPI = (function()

-- BCNK 品牌（构建时注入）
local BCNK_BRAND_TITLE = "BCNK"
local BCNK_BRAND_SUB = "DooRs"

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

--==================== 图片资源（下载失败回退内置） ====================
local function resolveImageAsset(url, key)
	local assetApi = getcustomasset or getsynasset
	if not (makefolder and writefile and assetApi) then
		return FALLBACK_ASSET
	end
	local dir = "BNCK"
	local path = dir .. "/" .. key .. ".png"

	local okFolder = pcall(function()
		if not isfolder(dir) then
			makefolder(dir)
		end
	end)
	if not okFolder then return FALLBACK_ASSET end

	if not isfile(path) then
		local okHttp, body = pcall(function() return game:HttpGet(url) end)
		if not okHttp or typeof(body) ~= "string" or #body < 100 then
			return FALLBACK_ASSET
		end
		if not pcall(writefile, path, body) then
			return FALLBACK_ASSET
		end
	end

	local okAsset, asset = pcall(assetApi, path)
	if okAsset and typeof(asset) == "string" and asset ~= "" then
		return asset
	end
	return FALLBACK_ASSET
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
API.API = API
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


-- ===========================================================================
--  BCNK · Obsidian / Abysall Interface 兼容层
--  把 Obsidian 风格的声明式菜单（CreateWindow / AddTab / AddGroupbox /
--  AddToggle / AddSlider / AddDropdown / AddKeyPicker ...）渲染进灵动岛面板。
--  控件对象保留 Obsidian 的数据契约（.Value / :SetValue / :RunChanged /
--  :AddKeyPicker / :AddTooltip ...），因此上层功能代码无需改动。
-- ===========================================================================
function BCNK_MakeObsidianLibrary(API, Fallback)
	local Raw = API.Raw
	local UserInputService = game:GetService("UserInputService")

	local function stub() end
	local VERB = {
		Set = true, Add = true, Get = true, Toggle = true, Update = true, Refresh = true,
		Destroy = true, Open = true, Close = true, Select = true, Apply = true, Display = true,
		Run = true, Reset = true, Sync = true, Press = true, Notify = true, Dismiss = true,
		Remove = true, Show = true, Hide = true, Pop = true, Prompt = true, Queue = true,
		Wait = true, Load = true, Save = true, Make = true, Change = true,
	}

	local function guard(tbl)
		return setmetatable(tbl, {
			__index = function(t, k)
				if type(k) == "string" and Fallback then
					local fallbackValue = Fallback[k]
					if fallbackValue ~= nil then
						return fallbackValue
					end
					local head = k:match("^([A-Z][a-z]+)")
					if head and VERB[head] then
						return stub
					end
				end
				if type(k) == "string" then
					local head = k:match("^([A-Z][a-z]+)")
					if head and VERB[head] then
						return stub
					end
				end
				return nil
			end,
		})
	end

	-- =====================  数据结构  =====================
	local Library = guard({})
	Library.Toggles = {}
	Library.Options = {}
	Library.Tabs = {}
	Library.TabButtons = {}
	Library.DependencyBoxes = {}
	Library.KeybindToggles = {}
	Library.ContextMenus = {}
	Library.Corners = {}
	Library.SpecificCorners = {}
	Library.Registry = {}
	Library.Labels = {}
	Library.Buttons = {}
	Library.Tooltips = {}
	Library.Notifications = {}
	Library.Signals = {}
	Library.UnloadSignals = {}
	Library.Scales = {}
	Library.ScalesOffset = {}
	Library.TabsList = {}
	Library.DraggableElements = {}

	Library.OriginalMinSize = Vector2.new(480, 360)
	Library.MinSize = Vector2.new(480, 360)
	Library.DPIScale = 1
	Library.CornerRadius = 6
	Library.Unloaded = false
	Library.IsLightTheme = false
	Library.ShowCustomCursor = false
	Library.ForceCheckbox = false
	Library.NotifySide = "Right"
	Library.NotifyTweenInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Library.ToggleKeybind = Enum.KeyCode.RightControl
	Library.ShowToggleFrameInKeybinds = false
	Library.IsMobile = true
	Library.DevicePlatform = Enum.Platform.Android

	Library.Scheme = {
		BackgroundColor = Color3.fromRGB(15, 15, 15),
		MainColor = Color3.fromRGB(25, 25, 25),
		AccentColor = Color3.fromRGB(124, 58, 237),
		OutlineColor = Color3.fromRGB(40, 40, 40),
		FontColor = Color3.new(1, 1, 1),
		Font = Font.fromEnum(Enum.Font.Gotham),
		RedColor = Color3.fromRGB(255, 50, 50),
		DestructiveColor = Color3.fromRGB(220, 38, 38),
		DarkColor = Color3.new(0, 0, 0),
		WhiteColor = Color3.new(1, 1, 1),
		BackgroundImage = "",
	}

	-- 键位菜单外壳（部分逻辑会读写它的 Visible / Position）
	local keybindFrame = guard({
		Visible = false,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0, 0, 0, 0),
	})
	function keybindFrame:GetDescendants() return {} end
	function keybindFrame:IsA() return false end
	Library.KeybindFrame = keybindFrame
	Library.KeybindMenu = nil

	-- =====================  元素对象  =====================
	local ELEMENT = {}
	local addKeyPicker, addColorPicker

	local function newElement(kind, islandEl, cfg)
		cfg = cfg or {}
		local el = {
			Type = kind,
			Title = tostring(cfg.Text or cfg.Title or ""),
			Tooltip = cfg.Tooltip,
			Disabled = cfg.Disabled == true,
			Visible = cfg.Visible ~= false,
			Multi = cfg.Multi == true,
			NoUI = cfg.NoUI == true,
			Addons = {},
			Parent = nil,
			TooltipTable = nil,
			_subs = {},
			_island = islandEl,
		}
		return setmetatable(el, {
			__index = function(t, k)
				if k == "Value" then
					local i = rawget(t, "_island")
					if i then return i.Value end
					return rawget(t, "_value")
				end
				local m = ELEMENT[k]
				if m then return m end
				if type(k) == "string" then
					local head = k:match("^([A-Z][a-z]+)")
					if head and VERB[head] then return stub end
				end
				return nil
			end,
			__newindex = function(t, k, v)
				if k == "Value" then
					local i = rawget(t, "_island")
					if i then pcall(function() i:Set(v) end) end
					rawset(t, "_value", v)
					return
				end
				rawset(t, k, v)
			end,
		})
	end

	function ELEMENT:RunChanged(...)
		if self.Disabled then return end
		local legacy = rawget(self, "_changed")
		if type(legacy) == "function" then
			local ok, err = pcall(legacy, ...)
			if not ok then warn("[BCNK] " .. tostring(self.Type) .. " callback: " .. tostring(err)) end
		end
		local subs = rawget(self, "_subs")
		if type(subs) == "table" then
			for _, fn in ipairs(subs) do
				if type(fn) == "function" then
					local ok, err = pcall(fn, ...)
					if not ok then warn("[BCNK] " .. tostring(self.Type) .. " OnChanged: " .. tostring(err)) end
				end
			end
		end
	end

	-- Obsidian 契约：:OnChanged(fn) 订阅控件变更；支持多次注册
	function ELEMENT:OnChanged(fn)
		if type(fn) == "function" then
			local subs = rawget(self, "_subs")
			if type(subs) ~= "table" then subs = {}; rawset(self, "_subs", subs) end
			table.insert(subs, fn)
		end
		return self
	end

	function ELEMENT:SetValue(v)
		local i = self._island
		if not i then return end
		if self.Type == "Slider" then
			pcall(function() i:Set(tonumber(v) or i.Value, false) end)
		elseif self.Type == "KeyPicker" then
			local key = v
			if type(v) == "table" then key = v[1] end
			self._value = tostring(key or "None")
		elseif self.Type == "Dropdown" and self.Multi then
			pcall(function() i:Set(v) end)
		elseif self.Type == "ColorPicker" then
			if typeof and typeof(v) == "Color3" then
				pcall(function() i:Set(v) end)
			end
		else
			pcall(function() i:Set(v) end)
		end
		self:RunChanged()
	end

	function ELEMENT:SetValueRGB(c)
		if self._island and typeof(c) == "Color3" then
			pcall(function() self._island:Set(c) end)
		end
		self:RunChanged()
	end

	function ELEMENT:SetHSVFromRGB(c) return c end
	function ELEMENT:SetValues(list)
		local out = {}
		for _, v in ipairs(list or {}) do table.insert(out, tostring(v)) end
		self.Values = out
		if self._island and self._island.SetValues then
			pcall(function() self._island:SetValues(out) end)
		end
	end
	function ELEMENT:SetText(txt)
		self.Title = tostring(txt)
		if self._island then self._island.Title = tostring(txt) end
	end
	function ELEMENT:SetTitle(txt) self:SetText(txt) end
	function ELEMENT:SetVisible(v) self.Visible = v and true or false end
	function ELEMENT:SetDisabled(v)
		self.Disabled = v and true or false
		if self._island and self._island.row then
			self._island.row.Active = not self.Disabled
		end
	end
	function ELEMENT:SetTooltip() return self end
	function ELEMENT:AddTooltip(cfg)
		self.TooltipTable = { Text = (type(cfg) == "table" and (cfg.Text or cfg.Title)) or tostring(cfg or "") }
		return self
	end
	function ELEMENT:AddKeyPicker(idx, info) return addKeyPicker(self, idx, info) end
	function ELEMENT:AddColorPicker(idx, info) return addColorPicker(self, idx, info) end
	function ELEMENT:Toggle()
		local i = self._island
		if not i then return end
		pcall(function() i:Set(not i.Value) end)
		self:RunChanged()
	end
	function ELEMENT:Display() end
	function ELEMENT:Refresh() end

	-- =====================  键位  =====================
	local keyPickers = {}

	addKeyPicker = function(parentToggle, idx, info)
		info = info or {}
		local defaultKey = info.Default or "None"
		-- 按键激活由库级 InputBegan 监听统一派发（父开关同步 / OnChanged），
		-- 这里回调保持空，避免与全局监听重复触发。
		local islandEl = Raw.addKeybind(parentToggle and parentToggle._page or currentPageRef, {
			title = tostring(info.Text or idx or "按键"),
			flag = idx,
			value = defaultKey,
			callback = function() end,
		})
		local kp = newElement("KeyPicker", islandEl, {
			Text = info.Text or idx,
			Tooltip = info.Tooltip,
		})
		kp.Mode = info.Mode or "Toggle"
		kp.SyncToggleState = info.SyncToggleState == true
		kp.ParentToggle = parentToggle
		kp.NoUI = info.NoUI == true
		kp.Value = tostring(defaultKey)
		kp._island = islandEl
		rawset(kp, "_value", tostring(defaultKey))
		table.insert(keyPickers, kp)
		if idx then Library.Options[idx] = kp end
		return kp
	end

	-- =====================  颜色  =====================
	addColorPicker = function(parentEl, idx, info)
		info = info or {}
		local page = parentEl and (parentEl._page or (parentEl.Parent and parentEl.Parent._page)) or currentPageRef
		local islandEl = Raw.addColorpicker(page, {
			title = tostring(info.Text or idx or "颜色"),
			flag = idx,
			default = typeof(info.Default) == "Color3" and info.Default or Color3.fromRGB(124, 58, 237),
		})
		local cp = newElement("ColorPicker", islandEl, {
			Text = info.Text or idx,
			Tooltip = info.Tooltip,
		})
		if idx then Library.Options[idx] = cp end
		if info.Callback then
			rawset(cp, "_changed", function()
				info.Callback(cp.Value)
			end)
		end
		return cp
	end

	-- =====================  分组 / 页面  =====================
	local currentPageRef = nil
	local usedTitles = {}

	local function uniqueTitle(base)
		local name = tostring(base or "分组")
		if not usedTitles[name] then
			usedTitles[name] = 1
			return name
		end
		usedTitles[name] = usedTitles[name] + 1
		return ("%s · %d"):format(name, usedTitles[name])
	end

	local function normalizeValues(list)
		local out = {}
		if type(list) ~= "table" then return out end
		local ok = pcall(function()
			for _, v in ipairs(list) do
				if type(v) == "table" then
					table.insert(out, tostring(v.Title or v.title or v.text or v[1] or ""))
				else
					table.insert(out, tostring(v))
				end
			end
		end)
		if #out == 0 then
			for k, v in pairs(list) do
				if type(k) == "string" then table.insert(out, k) end
			end
			table.sort(out)
		end
		return out
	end

	local addGroupbox -- forward

	local function makeGroupbox(tab, name, side)
		local pageTitle = uniqueTitle(name)
		local page = Raw.newPage(tab._group, pageTitle)
		currentPageRef = page
		local G = guard({
			Name = tostring(name or "分组"),
			Title = tostring(name or "分组"),
			Side = side,
			Tab = tab,
			_page = page,
		})
		tab.Groupboxes[tostring(name or "分组")] = G
		page.groupbox = G

		function G:AddToggle(idx, info)
			if type(info) == "function" then info = { Callback = info } end
			info = info or {}
			if type(idx) == "table" then
				info = idx
				idx = info.Index or info.Text
			end
			idx = tostring(idx or info.Text or "toggle")
			local callback = info.Callback
			local el
			local islandEl = Raw.addToggle(page, {
				title = tostring(info.Text or idx),
				flag = idx,
				value = info.Default == true,
				invokeOnCreate = false,
				callback = function(v)
					if callback then callback(v) end
					if el then el:RunChanged(v) end
				end,
			})
			el = newElement("Toggle", islandEl, {
				Text = info.Text or idx,
				Tooltip = info.Tooltip,
				Disabled = info.Disabled,
				Visible = info.Visible,
			})
			el.Parent = G
			el._page = page
			Library.Toggles[idx] = el
			return el
		end

		function G:AddSlider(idx, info)
			info = info or {}
			if type(idx) == "table" then
				info = idx
				idx = info.Index or info.Text
			end
			idx = tostring(idx or info.Text or "slider")
			local callback = info.Callback
			local el
			local islandEl = Raw.addSlider(page, {
				title = tostring(info.Text or idx),
				flag = idx,
				min = info.Min or 0,
				max = info.Max or 100,
				step = info.Rounding or info.Step or 0,
				value = info.Default or info.Min or 0,
				callback = function(v)
					if callback then callback(v) end
					if el then el:RunChanged(v) end
				end,
			})
			el = newElement("Slider", islandEl, {
				Text = info.Text or idx,
				Tooltip = info.Tooltip,
				Disabled = info.Disabled,
				Visible = info.Visible,
			})
			el.Prefix = info.Prefix
			el.Suffix = info.Suffix
			el.Min = info.Min
			el.Max = info.Max
			el._page = page
			Library.Options[idx] = el
			return el
		end

		function G:AddDropdown(idx, info)
			info = info or {}
			if type(idx) == "table" then
				info = idx
				idx = info.Index or info.Text
			end
			idx = tostring(idx or info.Text or "dropdown")
			local values = normalizeValues(info.Values or info.Options or {})
			local callback = info.Callback
			local isMulti = info.Multi == true

			local el
			local islandEl
			if isMulti then
				local mdef = info.Default
				local defMap = nil
				if type(mdef) == "table" then
					defMap = {}
					for i = 1, #mdef do
						local v = mdef[i]
						v = type(v) == "number" and values[v] or v
						defMap[v] = true
					end
				end
				islandEl = Raw.addMultiDropdown(page, {
					title = tostring(info.Text or idx),
					flag = idx,
					values = values,
					value = defMap,
					callback = function(tbl)
						if callback then callback(tbl) end
						if el then
							local list = {}
							if type(tbl) == "table" then
								for _, v in ipairs(values) do
									if tbl[v] == true then table.insert(list, v) end
								end
							end
							el:RunChanged(list)
						end
					end,
				})
			else
				local def = info.Default
				if type(def) == "table" then
					def = def[1]
					if type(def) == "number" then def = values[def] end
					def = def or values[1]
				elseif type(def) == "number" then
					def = values[def] or values[1]
				end
				islandEl = Raw.addDropdown(page, {
					title = tostring(info.Text or idx),
					flag = idx,
					values = values,
					value = def or info.Default or values[1],
					callback = function(v)
						if callback then callback(v) end
						if el then el:RunChanged(v) end
					end,
				})
			end

			el = newElement("Dropdown", islandEl, {
				Text = info.Text or idx,
				Tooltip = info.Tooltip,
				Disabled = info.Disabled,
				Visible = info.Visible,
				Multi = isMulti,
			})
			el.Values = values
			el._page = page
			Library.Options[idx] = el
			return el
		end

		function G:AddButton(idx, info)
			if type(idx) == "table" then
				info = idx
				idx = info.Index or info.Text
			elseif type(idx) == "function" then
				info = { Func = idx }
				idx = "button"
			elseif type(info) == "function" then
				info = { Func = info }
			end
			info = info or {}
			local fn = info.Func or info.Callback
			local islandEl = Raw.addButton(page, {
				title = tostring(info.Text or idx or "按钮"),
				flag = idx,
				callback = function()
					if fn then
						local ok, err = pcall(fn)
						if not ok then warn("[BCNK] button " .. tostring(info.Text or idx) .. ": " .. tostring(err)) end
					end
				end,
			})
			local el = newElement("Button", islandEl, { Text = info.Text or idx })
			el._page = page
			return el
		end

		function G:AddLabel(text, wrap)
			local content = text
			local cfg = {}
			if type(text) == "table" then
				cfg = text
				content = text.Text or text.Title or ""
			end
			local islandEl = Raw.addParagraph(page, tostring(content or ""), cfg.Description)
			local el = newElement("Label", islandEl, { Text = content })
			el._page = page
			function el:AddColorPicker(idx2, info2)
				local cp = addColorPicker(el, idx2, info2)
				cp.Parent = self
				cp._page = page
				return cp
			end
			function el:AddToggle(idx2, info2) return G:AddToggle(idx2, info2) end
			function el:AddSlider(idx2, info2) return G:AddSlider(idx2, info2) end
			function el:AddButton(idx2, info2) return G:AddButton(idx2, info2) end
			function el:AddDropdown(idx2, info2) return G:AddDropdown(idx2, info2) end
			function el:AddKeyPicker(idx2, info2) return addKeyPicker(el, idx2, info2) end
			function el:SetText(txt)
				self.Title = tostring(txt)
			end
			return el
		end

		function G:AddDivider(text)
			Raw.addParagraph(page, tostring((type(text) == "table" and (text.Text or "")) or text or ""), nil)
			return G
		end

		function G:AddColorPicker(idx, info) return addColorPicker(G, idx, info) end
		function G:AddKeyPicker(idx, info) return addKeyPicker(G, idx, info) end

		function G:AddInput(idx, info)
			info = info or {}
			if type(idx) == "table" then
				info = idx
				idx = info.Index or info.Text
			end
			idx = tostring(idx or info.Text or "input")
			local callback = info.Callback or info.Finished
			local el
			local islandEl = Raw.addInput(page, {
				title = tostring(info.Text or idx),
				flag = idx,
				value = info.Default or "",
				placeholder = info.Placeholder or "",
				callback = function(v)
					if type(callback) == "function" then callback(v) end
					if el then el:RunChanged(v) end
				end,
			})
			el = newElement("Input", islandEl, { Text = info.Text or idx })
			el._page = page
			Library.Options[idx] = el
			return el
		end

		function G:AddImage(name, info)
			info = info or {}
			Raw.addParagraph(page, tostring(info.Text or name or ""), nil)
			local el = newElement("Image", nil, { Text = name })
			el._page = page
			return el
		end

		function G:AddTooltip(cfg) return G end
		function G:AddDependencyBox() return G end

		return G
	end

	-- =====================  标签页  =====================
	local function makeTab(window, name, icon)
		local tabName = tostring(name or "页面")
		local group = Raw.newGroup(tabName)
		local Tab = guard({
			Name = tabName,
			Title = tabName,
			Icon = icon,
			Groupboxes = {},
			Tabboxes = {},
			_group = group,
			Window = window,
		})
		window.Tabs[#window.Tabs + 1] = Tab
		Library.Tabs[#Library.Tabs + 1] = Tab
		table.insert(Library.TabsList, Tab)

		function Tab:AddLeftGroupbox(gname) return makeGroupbox(self, gname, "Left") end
		function Tab:AddRightGroupbox(gname) return makeGroupbox(self, gname, "Right") end
		function Tab:AddGroupbox(cfg)
			if type(cfg) == "table" then
				return makeGroupbox(self, cfg.Name or cfg.Title or "分组", cfg.Side or "Left")
			end
			return makeGroupbox(self, cfg, "Left")
		end
		function Tab:AddTabbox(cfg)
			local side = "Left"
			local name = cfg
			if type(cfg) == "table" then
				name = cfg.Name or cfg.Title
				side = cfg.Side == 2 and "Right" or (cfg.Side or "Left")
			end
			local box = makeGroupbox(self, name or "分栏", side)
			function box:AddTab(tabName)
				return makeGroupbox(self.Tab, tostring(self.Name) .. " · " .. tostring(tabName), side)
			end
			return box
		end
		function Tab:AddLeftTabbox(name) return Tab:AddTabbox({ Side = "Left", Name = name }) end
		function Tab:AddRightTabbox(name) return Tab:AddTabbox({ Side = "Right", Name = name }) end
		function Tab:Select()
			local first = next(self.Groupboxes)
			if first and self.Groupboxes[first] and self.Groupboxes[first]._page then
				Raw.selectPage(self.Groupboxes[first]._page)
			end
		end
		function Tab:UpdateWarningBox(cfg)
			cfg = cfg or {}
			self.WarningBox = cfg
			if cfg.Visible == false then return end
			local first = next(self.Groupboxes)
			if first and self.Groupboxes[first] and self.Groupboxes[first]._page then
				Raw.addParagraph(self.Groupboxes[first]._page, tostring(cfg.Title or ""), cfg.Text)
			end
		end
		return Tab
	end

	-- =====================  窗口  =====================
	local Window
	local fakeMain = guard({
		Visible = true,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0, 0, 0, 0),
	})
	function fakeMain:GetDescendants() return {} end
	function fakeMain:IsA() return false end
	function fakeMain:FindFirstChild() return nil end

	function Library:CreateWindow(cfg)
		cfg = cfg or {}
		local win = guard({
			Title = API.Brand.title,
			Footer = API.Brand.sub,
			Tabs = {},
			MainFrame = fakeMain,
			Active = true,
			IsOpen = false,
		})
		win.Options = Library.Options
		win.Toggles = Library.Toggles

		function win:AddTab(name, icon) return makeTab(win, name, icon) end
		function win:SelectTab(index)
			local tab = type(index) == "number" and win.Tabs[index] or index
			if type(tab) == "table" and tab.Select then tab:Select() end
		end
		function win:Open() API.OpenPanel() end
		function win:Close() API.ClosePanel() end
		function win:Destroy() API.Destroy() end
		function win:SetTitle(t) self.Title = tostring(t) end
		function win:SetFooter(t) self.Footer = tostring(t) end
		function win:AddDialog(idx, dialogCfg)
			return BCNK_ObsidianDialog(API, dialogCfg)
		end
		function win:Notify(c)
			Library:Notify(c)
		end

		Window = win
		Library.Window = win
		return win
	end

	-- =====================  库级方法  =====================
	function Library:Notify(...)
		local info = select(1, ...)
		local title, desc
		if type(info) == "table" then
			title = tostring(info.Title or API.Brand.title)
			desc = tostring(info.Description or info.Content or "")
		elseif info ~= nil then
			title = API.Brand.title
			desc = tostring(info)
		else
			title = API.Brand.title
			desc = tostring(select(2, ...) or "")
		end
		pcall(API.Notify, title, desc)
	end

	function Library:Unload()
		if Library.Unloaded then return end
		Library.Unloaded = true
		pcall(function()
			if Window and Window.Close then Window:Close() end
		end)
		pcall(API.Destroy)
	end

	function Library:SafeCallback(fn, ...)
		if type(fn) == "function" then
			local ok, err = pcall(fn, ...)
			if not ok then warn("[BCNK] callback: " .. tostring(err)) end
			return ok
		end
		return false
	end

	function Library:Toggle(value)
		if value == true then
			API.OpenPanel()
		elseif value == false then
			API.ClosePanel()
		else
			API.TogglePanel()
		end
	end
	Library._unloadCbs = {}
	function Library:OnUnload(fn)
		if type(fn) == "function" then table.insert(Library._unloadCbs, fn) end
		return fn
	end
	function Library:RunUnloadCallbacks()
		for i = #Library._unloadCbs, 1, -1 do
			pcall(Library._unloadCbs[i])
			Library._unloadCbs[i] = nil
		end
	end
	Library.OldNotify = Library.Notify
	function Library:GiveSignal(conn)
		table.insert(Library.Signals, conn)
		table.insert(Library.UnloadSignals, conn)
		return conn
	end
	function Library:AddToRegistry(...) end
	function Library:RemoveFromRegistry(...) end
	function Library:AddContextMenu()
		return guard({})
	end
	function Library:AddBlank()
		return guard({})
	end
	function Library:UpdateObjectColor() end
	function Library:GenerateRandomString(n)
		local len = tonumber(n) or 12
		local pool = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
		local out = {}
		for i = 1, len do
			local idx = math.random(1, #pool)
			out[i] = pool:sub(idx, idx)
		end
		return table.concat(out)
	end
	function Library:GetTextBounds(text, size)
		return Vector2.new(#tostring(text or "") * ((tonumber(size) or 14) * 0.55), tonumber(size) or 14)
	end
	function Library:UpdateDependencyBoxes() end
	function Library:UpdateColorsUsingRegistry() end
	function Library:UpdateNotificationPositions() end
	function Library:SetNotifySide() end
	function Library:SetDPIScale(v) Library.DPIScale = tonumber(v) or 1 end
	function Library:SetFont(font)
		if typeof(font) == "EnumItem" then Library.Scheme.Font = font end
	end
	function Library:SetBackgroundImage(url)
		if type(url) == "string" then Library.Scheme.BackgroundImage = url end
	end
	function Library:AddDraggableMenu()
		local holder = guard({ Visible = false })
		return holder, holder, holder, holder, holder
	end
	function Library:AddDraggableLabel(text)
		local obj = guard({ Text = tostring(text or "") })
		function obj:SetText(t) self.Text = tostring(t or "") end
		function obj:Remove() end
		return obj
	end
	function Library:AddOutline() end
	function Library:AddDraggable() end
	function Library:SetTheme() end
	function Library:Validate(info, template)
		if type(info) ~= "table" then info = {} end
		if type(template) == "table" then
			for k, v in pairs(template) do
				if info[k] == nil then info[k] = v end
			end
		end
		return info
	end
	function Library:GetCurrentConfig() return nil end
	function Library:Dialog() end

	-- =====================  预设设置项（主题系统依赖）  =====================
	local function preset(key, typeName, value)
		local el = newElement(typeName, nil, { Text = key })
		rawset(el, "_value", value)
		Library.Options[key] = el
		return el
	end
	preset("FontFace", "Dropdown", "Gotham")
	preset("BackgroundImage", "Input", "")
	preset("FontColor", "ColorPicker", Library.Scheme.FontColor)
	preset("MainColor", "ColorPicker", Library.Scheme.MainColor)
	preset("AccentColor", "ColorPicker", Library.Scheme.AccentColor)
	preset("BackgroundColor", "ColorPicker", Library.Scheme.BackgroundColor)
	preset("OutlineColor", "ColorPicker", Library.Scheme.OutlineColor)
	preset("Scheme1", "ColorPicker", Library.Scheme.AccentColor)

	-- =====================  键位监听  =====================
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if not input.KeyCode then return end
		local name = input.KeyCode.Name
		for _, kp in ipairs(keyPickers) do
			local bound = (kp._island and kp._island.Binding) or kp.Value
			if bound and bound ~= "None" and bound == name then
				if kp.SyncToggleState and kp.ParentToggle then
					if kp.Mode == "Toggle" then
						kp.ParentToggle:Toggle()
					else
						kp:RunChanged(true, input.KeyCode)
					end
				else
					kp:RunChanged(true, input.KeyCode)
				end
			end
		end
	end)

	Library.__keyPickers = keyPickers
	return Library
end

--------------------------------------------------------------------------
--  轻量确认框（替代 Obsidian 的 Dialog）
--------------------------------------------------------------------------
function BCNK_ObsidianDialog(API, cfg)
	cfg = cfg or {}
	local gui = API.Gui
	local dialog = { Dismissed = false }

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "BCNK_Dialog"
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.new(1, 0, 1, 0)
	backdrop.ZIndex = 90
	backdrop.Parent = gui

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.new(0.5, 0, 0.5, 0)
	card.Size = UDim2.new(0, 320, 0, 176)
	card.BackgroundColor3 = Color3.fromRGB(20, 21, 28)
	card.BorderSizePixel = 0
	card.ZIndex = 91
	card.Parent = backdrop
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = card

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 18, 0, 16)
	title.Size = UDim2.new(1, -36, 0, 24)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 17
	title.TextColor3 = Color3.fromRGB(245, 245, 247)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = tostring(cfg.Title or "确认")
	title.ZIndex = 92
	title.Parent = card

	local desc = Instance.new("TextLabel")
	desc.BackgroundTransparency = 1
	desc.Position = UDim2.new(0, 18, 0, 48)
	desc.Size = UDim2.new(1, -36, 0, 72)
	desc.Font = Enum.Font.Gotham
	desc.TextSize = 13
	desc.TextWrapped = true
	desc.TextYAlignment = Enum.TextYAlignment.Top
	desc.TextColor3 = Color3.fromRGB(180, 180, 190)
	desc.Text = tostring(cfg.Description or "")
	desc.ZIndex = 92
	desc.Parent = card

	function dialog:Dismiss()
		self.Dismissed = true
		if backdrop then backdrop:Destroy() end
	end

	local buttons = {}
	for name, def in pairs(cfg.FooterButtons or {}) do
		table.insert(buttons, { Name = name, Def = def })
	end
	table.sort(buttons, function(a, b)
		return (tonumber(a.Def.Order) or 0) < (tonumber(b.Def.Order) or 0)
	end)

	local x = 18
	for _, item in ipairs(buttons) do
		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 1)
		btn.Position = UDim2.new(1, -x, 1, -16)
		btn.Size = UDim2.new(0, 96, 0, 32)
		btn.BackgroundColor3 = item.Name == "Cancel" and Color3.fromRGB(44, 45, 56) or Color3.fromRGB(124, 58, 237)
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamSemibold
		btn.TextSize = 13
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Text = tostring(item.Def.Title or item.Name)
		btn.ZIndex = 92
		btn.Parent = card
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0, 8)
		bc.Parent = btn
		x = x + 104

		btn.MouseButton1Click:Connect(function()
			dialog:Dismiss()
			if type(item.Def.Callback) == "function" then
				pcall(item.Def.Callback, dialog)
			end
		end)
	end

	return dialog
end


-- ===== Environment 执行器兼容层 =====

local __Environment = (function()
local Environment = {}
local Log = {}
local Tested = 0
local Failed = 0
local Passed = 0

local BrokenFeatures = {
	["Volcano"] = {"run_on_actor", "oth"},
	["Opiumware"] = {"gethiddenproperty"},
	["Solara"] = {"require"},
	["Xeno"] = {"require"},
}

local RootEnv = getfenv(0)

local function GetGlobal(Path)
	local Value = RootEnv
	while Value ~= nil and Path ~= "" do
		local Name, NextPath = string.match(Path, "^([^.]+)%.?(.*)$")
		Value = Value[Name]
		Path = NextPath
	end
	return Value
end

local Global = setmetatable({}, {
	__index = function(Self, Name)
		return GetGlobal(Name)
	end,
})

local Services = setmetatable({}, {
	__index = function(Self, Name)
		return game:GetService(Name)
	end,
})

local Results = {}

local function AddResult(Name, Text, DidPass)
	table.insert(Results, Text)
	Log[Name] = {
		Passed = DidPass,
		Reason = Text,
	}
end

Environment.Results = Results
Environment.PrintResults = function()
	local Executor = Environment.identifyexecutor and Environment.identifyexecutor() or "Unknown"
	print("Test Result")
	for _, Result in ipairs(Results) do
		print(Result)
		task.wait()
	end
	print("Executor - " .. Executor)
	print("Tests Passed: " .. Passed .. "/" .. Tested)
	print("Test Score: " .. math.floor((Passed / Tested) * 100 + 0.5) .. "%")
end

local function RunTest(Name, Test, InternalName)
	local TimedOut = false
	Tested = Tested + 1

	local ExecutorName = Global.identifyexecutor and Global.identifyexecutor() or "Unknown"
	local BrokenList = BrokenFeatures[ExecutorName]
	if BrokenList and table.find(BrokenList, Name) then
		AddResult(Name, "❌ " .. Name .. " failed: test has been skipped", false)
		Failed = Failed + 1
		return
	end

	local TargetGlobal = Global[Name]
	if not TargetGlobal then
		AddResult(Name, "❌ " .. Name .. " failed: function is nil", false)
		Failed = Failed + 1
		return
	end

	local Time = 0
	local Finished = false

	task.spawn(function()
		local Success, Result = pcall(Test)
		if not TimedOut then
			if Success then
				local Key = InternalName or Name
				Environment[Key] = TargetGlobal
				AddResult(Name, "✅ " .. Name, true)
				Passed = Passed + 1
			else
				AddResult(Name, "❌ " .. Name .. " failed: " .. tostring(Result), false)
				Failed = Failed + 1
			end
		end
		Finished = true
	end)

	while not Finished do
		Time = Time + 1
		if Time > 100 then
			AddResult(Name, "❌ " .. Name .. " failed: test timed out", false)
			Failed = Failed + 1
			TimedOut = true
			break
		end
		task.wait(0.1)
	end
end

RunTest("getgenv", function()
	assert(typeof(Global.getgenv()) == "table", "Did not return a table")
	Global.getgenv().Example = "Test"
	assert(Example == "Test", "Failed to set a global variable")
	Global.getgenv().Example = nil
end)

RunTest("getrenv", function()
	assert(Environment.getgenv, "getgenv is required to test")
	local Env = Global.getrenv()
	assert(typeof(Env) == "table", "Did not return a table")
	assert(typeof(Env.print) == "function", "Did not return an environment table")
	assert(Global.getrenv ~= Global.getgenv, "getrenv is an alias of getgenv")
	assert(Global.getgenv() ~= Global.getrenv(), "Returned executor environment")
	local Success = pcall(function()
		return Env.loadstring([[return 10]])()
	end)
	assert(Success == false, "Should error when calling loadstring from roblox environment")
end)

RunTest("getgc", function()
	local TestFunction = function()
		return 10
	end
	local TestTable = { Value = 10 }
	local YesTables = Global.getgc(true)
	local NoTables = Global.getgc(false)
	assert(table.find(YesTables, TestTable), "Failed to find a table")
	assert(table.find(YesTables, TestFunction), "Failed to find a function")
	assert(not table.find(NoTables, TestTable), "Should not return a table when called with false")
	assert(table.find(NoTables, TestFunction), "Failed to find a function")
end)

RunTest("identifyexecutor", function()
	assert(typeof(Global.identifyexecutor()) == "string", "Did not return a string")
end)

RunTest("cloneref", function()
	local TestPart = Instance.new("Part")
	local Clone = Global.cloneref(TestPart)
	assert(typeof(Clone) == "Instance", "Should return an Instance")
	assert(TestPart ~= Clone, "Clone should not be equal to original")
	TestPart.Name = "Test"
	assert(Clone.Name == "Test", "Changing the original did not change the clone")
	TestPart:Destroy()
end)

RunTest("gethui", function()
	local Hui = Global.gethui()
	assert(typeof(Hui) == "Instance", "Should return an instance")
	local ValidClasses = { "ScreenGui", "Folder", "BasePlayerGui", "CoreGui" }
	if not Hui:IsDescendantOf(Services.CoreGui) and Hui.ClassName ~= "CoreGui" or not table.find(ValidClasses, Hui.ClassName) then
		error("Did not return a valid gui container")
	end
end)

RunTest("getcallbackvalue", function()
	local TestBindable = Instance.new("BindableFunction")
	TestBindable.OnInvoke = function(Value)
		return Value * 10
	end
	local Callback = Global.getcallbackvalue(TestBindable, "OnInvoke")
	local Success, Result = pcall(function()
		assert(typeof(Callback) == "function", "Did not return a function")
		assert(Callback(5) == 50, "Did not return the callback value")
	end)
	TestBindable:Destroy()
	assert(Success, Result)
end)

RunTest("getinstances", function()
	local TestPart1 = Instance.new("Part")
	local TestPart2 = Instance.new("Part", Services.Workspace)
	local InstanceList = Global.getinstances()
	local Found1 = table.find(InstanceList, TestPart1)
	local Found2 = table.find(InstanceList, TestPart2)
	TestPart1:Destroy()
	TestPart2:Destroy()
	assert(Found2, "Did not return an instance")
	assert(Found1, "Did not return an instance parented to nil")
end)

RunTest("getnilinstances", function()
	local TestPart1 = Instance.new("Part")
	local TestPart2 = Instance.new("Part", Services.Workspace)
	local InstanceList = Global.getnilinstances()
	local FoundNil = table.find(InstanceList, TestPart1)
	local FoundParented = table.find(InstanceList, TestPart2)
	TestPart1:Destroy()
	TestPart2:Destroy()
	assert(not FoundParented, "Returned an instance not parented to nil")
	assert(FoundNil, "Did not return an instance parented to nil")
end)

RunTest("fireproximityprompt", function()
	local TestPart = Instance.new("Part", Services.Workspace)
	local TestPrompt = Instance.new("ProximityPrompt", TestPart)
	local Fired = false
	local Connection = TestPrompt.Triggered:Connect(function()
		Fired = true
	end)
	Global.fireproximityprompt(TestPrompt)
	local Tries = 0
	while not Fired and Tries < 10 do
		Tries = Tries + 1
		task.wait(0.1)
	end
	Connection:Disconnect()
	TestPart:Destroy()
	assert(Fired == true, "Failed to fire a proximity prompt")
end)

RunTest("fireclickdetector", function()
	local TestPart = Instance.new("Part", Services.Workspace)
	local TestClick = Instance.new("ClickDetector", TestPart)
	local Fired = false
	local Connection = TestClick.MouseClick:Connect(function()
		Fired = true
	end)
	Global.fireclickdetector(TestClick)
	local Tries = 0
	while not Fired and Tries < 10 do
		Tries = Tries + 1
		task.wait(0.1)
	end
	Connection:Disconnect()
	TestPart:Destroy()
	assert(Fired == true, "Failed to fire a click detector")
end)

RunTest("firetouchinterest", function()
	local TestPart1 = Instance.new("Part", Services.Workspace)
	TestPart1.Position = Vector3.new(0, 1000, 0)
	local TestPart2 = Instance.new("Part", Services.Workspace)
	TestPart2.Position = Vector3.new(0, 1000, 0)
	local Fired = false
	local Connection = TestPart1.Touched:Connect(function(Child)
		if Child == TestPart2 then
			Fired = true
		end
	end)
	Global.firetouchinterest(TestPart1, TestPart2, 0)
	task.wait()
	Global.firetouchinterest(TestPart1, TestPart2, 1)
	local Tries = 0
	while not Fired and Tries < 10 do
		Tries = Tries + 1
		task.wait(0.1)
	end
	Connection:Disconnect()
	TestPart1:Destroy()
	TestPart2:Destroy()
	assert(Fired == true, "Failed to fire a touch interest")
end)

RunTest("clonefunction", function()
	local TestFunction = function()
		return 10
	end
	local TestClone = Global.clonefunction(TestFunction)
	assert(TestFunction ~= TestClone, "Returned the original function")
	assert(TestFunction() == TestClone(), "Clone did not return the same as the original")
end)

RunTest("newcclosure", function()
	local TestFunction = function()
		return 10
	end
	local TestC = Global.newcclosure(TestFunction)
	assert(TestFunction ~= TestC, "Returned the original function")
	assert(TestFunction() == TestC(), "Did not return the same value as the original")
	assert(TestC() == 10, "Did not return the correct value")
	assert(debug.info(TestC, "s") == "[C]", "Did not return a C function")
end)

RunTest("hookfunction", function()
	local TestFunction = function()
		return 10
	end
	local TestC = Global.newcclosure(function()
		return 25
	end)
	local TestHook = function()
		return 100
	end
	local Old = Global.hookfunction(TestFunction, TestHook)
	local OldC = Global.hookfunction(TestC, TestHook)
	assert(TestFunction ~= TestHook, "Original and hook are the same function")
	assert(debug.info(TestC, "s") == "[C]", "Hooked C function is no longer in C")
	assert(TestFunction() == 100, "Did not change the return value")
	assert(Old() == 10, "Did not return the original function")
	assert(OldC() == 25, "Did not return the original C function")
end)

RunTest("restorefunction", function()
	assert(Environment.hookfunction, "hookfunction is required to test")
	local TestFunction = function()
		return 10
	end
	local TestHook = function()
		return 100
	end
	Global.hookfunction(TestFunction, TestHook)
	Global.restorefunction(TestFunction)
	assert(TestFunction() == 10, "Failed to unhook a function")
end)

RunTest("isfunctionhooked", function()
	assert(Environment.hookfunction, "hookfunction is required to test")
	assert(Environment.restorefunction, "restorefunction is required to test")
	local TestFunction = function()
		return 10
	end
	local TestHook = function()
		return 100
	end
	Global.hookfunction(TestFunction, TestHook)
	assert(Global.isfunctionhooked(TestFunction) == true, "Did not return true for a hooked function")
	Global.restorefunction(TestFunction)
	assert(Global.isfunctionhooked(TestFunction) == false, "Did not return false for an unhooked function")
end)

RunTest("isexecutorclosure", function()
	assert(Environment.newcclosure, "newcclosure is required to test")
	local TestFunction = function()
		return 10
	end
	local TestC = Global.newcclosure(TestFunction)
	assert(Global.isexecutorclosure(TestFunction) == true, "Did not return true for an executor function")
	assert(Global.isexecutorclosure(Global.newcclosure) == true, "Did not return true for an executor global")
	assert(Global.isexecutorclosure(warn) == false, "Did not return false for a Roblox global")
	assert(Global.isexecutorclosure(TestC) == true, "Did not return true for an executor C function")
end)

RunTest("getnamecallmethod", function()
	pcall(function()
		game:ExampleNamecall()
	end)
	assert(typeof(Global.getnamecallmethod()) == "string", "Did not return a string")
	assert(Global.getnamecallmethod() == "ExampleNamecall", "Did not return the correct method")
end)

RunTest("hookmetamethod", function()
	assert(Environment.getnamecallmethod, "getnamecallmethod is required to test")
	assert(Environment.newcclosure, "newcclosure is required to test")
	local TestTable = setmetatable({}, {
		__index = Global.newcclosure(function()
			return "normal"
		end),
	})
	Global.hookmetamethod(TestTable, "__index", Global.newcclosure(function()
		return "hooked"
	end))
	assert(TestTable.Example == "hooked", "Failed to hook a metamethod")
end)

RunTest("getrawmetatable", function()
	local TestTable = { __metatable = "Locked!" }
	local TestObject = setmetatable({}, TestTable)
	assert(Global.getrawmetatable(TestObject) == TestTable, "Did not return the metatable")
end)

RunTest("setrawmetatable", function()
	assert(Environment.getrawmetatable, "getrawmetatable is required to test")
	local TestTable = { __metatable = "Locked!" }
	local TestObject = setmetatable({}, TestTable)
	Global.setrawmetatable(TestObject, {
		__index = function()
			return "Edited!"
		end,
	})
	assert(TestObject.Example == "Edited!", "Failed to set the metatable")
end)

RunTest("isreadonly", function()
	local TestTable = {}
	local FrozenTable = table.freeze({})
	assert(Global.isreadonly(TestTable) == false, "Did not return false for a writeable table")
	assert(Global.isreadonly(FrozenTable) == true, "Did not return true for a readonly table")
end)

RunTest("setreadonly", function()
	assert(Environment.isreadonly, "isreadonly is required to test")
	local TestTable = { Value = 10 }
	table.freeze(TestTable)
	Global.setreadonly(TestTable, false)
	TestTable.Value = 100
	assert(Global.isreadonly(TestTable) == false, "Failed to set readonly")
end)

RunTest("Drawing.new", function()
	assert(typeof(Global.Drawing.new) == "function", "Drawing.new is not a function")
	local NewShape = Global.Drawing.new("Circle")
	NewShape.Visible = false
	NewShape.Radius = 10
	NewShape.Thickness = 1
	NewShape.Filled = false
	NewShape.NumSides = 10
	NewShape:Remove()
end, "Drawing_New")

RunTest("Drawing.Fonts", function()
	assert(typeof(Global.Drawing.Fonts) == "table", "Drawing.Fonts is not a table")
end, "Drawing_Fonts")

RunTest("writefile", function()
	Global.writefile("BCNK_Test_File", "example")
	assert(Global.isfile("BCNK_Test_File") == true, "Failed to create a file")
	assert(Global.readfile("BCNK_Test_File") == "example", "File does not contain expected data")
end)

RunTest("isfile", function()
	assert(Global.isfile("BCNK_Test_File") == true, "Did not return true for a valid file")
end)

RunTest("readfile", function()
	assert(Global.readfile("BCNK_Test_File") == "example", "Did not return the expected data")
end)

RunTest("appendfile", function()
	Global.appendfile("BCNK_Test_File", "_appended")
	assert(Global.readfile("BCNK_Test_File") == "example_appended", "Failed to append content to a file")
end)

RunTest("loadfile", function()
	Global.writefile("BCNK_Test_Load", [[return 25]])
	assert(Global.loadfile("BCNK_Test_Load")() == 25, "Failed to load and execute a file")
end)

RunTest("delfile", function()
	Global.delfile("BCNK_Test_File")
	Global.delfile("BCNK_Test_Load")
	assert(Global.isfile("BCNK_Test_File") == false, "Failed to delete a file")
end)

RunTest("makefolder", function()
	Global.makefolder("BCNK_Test_Folder")
	assert(Global.isfolder("BCNK_Test_Folder") == true, "Failed to create a folder")
end)

RunTest("delfolder", function()
	Global.delfolder("BCNK_Test_Folder")
	assert(Global.isfolder("BCNK_Test_Folder") == false, "Failed to delete a folder")
end)

RunTest("listfiles", function()
	Global.makefolder("BCNK_ListFiles_Test")
	Global.writefile("BCNK_ListFiles_Test/Test1", "test 1")
	Global.writefile("BCNK_ListFiles_Test/Test2", "test 2")
	local FilesList = Global.listfiles("BCNK_ListFiles_Test")
	local Found1 = false
	local Found2 = false
	assert(#FilesList == 2, "Did not return the correct number of files")
	for _, File in ipairs(FilesList) do
		local Content = Global.readfile(File)
		if Content == "test 1" then
			Found1 = true
		elseif Content == "test 2" then
			Found2 = true
		end
	end
	Global.delfolder("BCNK_ListFiles_Test")
	assert(Found1 == true, "Did not return the first file")
	assert(Found2 == true, "Did not return the second file")
end)

RunTest("getcustomasset", function()
	assert(Environment.writefile, "writefile is required to test")
	local Content = ""
	Global.writefile("BCNK_Test_Image", Content)
	local Asset = Global.getcustomasset("BCNK_Test_Image")
	local TestImage = Instance.new("ImageLabel", Services.CoreGui.RobloxGui)
	TestImage.Image = Asset
	local Tries = 0
	while not TestImage.IsLoaded and Tries < 10 do
		Tries = Tries + 1
		task.wait(0.1)
	end
	local IsLoaded = TestImage.IsLoaded
	TestImage:Destroy()
	Global.delfile("BCNK_Test_Image")
	assert(string.find(Asset, "rbxasset://"), "Should return an rbxasset id")
	assert(IsLoaded == true, "Failed to load a PNG image")
end)

RunTest("gethiddenproperty", function()
	local TestPart = Instance.new("Part")
	local Value = Global.gethiddenproperty(TestPart, "NetworkIsSleeping")
	TestPart:Destroy()
	assert(Value == false, "Did not return the correct property value")
end)

RunTest("sethiddenproperty", function()
	assert(Environment.gethiddenproperty, "gethiddenproperty is required to test")
	local TestPart = Instance.new("Part")
	Global.sethiddenproperty(TestPart, "NetworkIsSleeping", true)
	local Value = Global.gethiddenproperty(TestPart, "NetworkIsSleeping")
	TestPart:Destroy()
	assert(Value == true, "Failed to set a hidden property")
end)

RunTest("getthreadidentity", function()
	local Identity = Global.getthreadidentity()
	assert(typeof(Identity) == "number", "Did not return a number")
	assert(Identity > 0, "Returned an invalid identity")
	assert(Identity < 9, "Returned an invalid identity")
end)

RunTest("setthreadidentity", function()
	assert(Environment.getthreadidentity, "getthreadidentity is needed to test")
	local Old = Global.getthreadidentity()
	Global.setthreadidentity(2)
	assert(Services.CoreGui == nil, "Capabilities do not match set identity")
	Global.setthreadidentity(Old)
end)

RunTest("isnetworkowner", function()
	local Test = Instance.new("Part", Services.Workspace)
	local RootPart = Services.Players.LocalPlayer.Character.HumanoidRootPart
	local TestPart

	for _, Part in ipairs(Services.Workspace:GetDescendants()) do
		if Part:IsA("BasePart") and Part.Anchored then
			TestPart = Part
			break
		end
	end

	RootPart.Anchored = true
	local IsOwned = Global.isnetworkowner(RootPart)
	RootPart.Anchored = false

	local IsClientOwned = Global.isnetworkowner(Test)
	local IsNotOwned = TestPart and Global.isnetworkowner(TestPart)
	Test:Destroy()

	assert(TestPart ~= nil, "Skipped, no anchored part to test with")
	assert(IsClientOwned == true, "Did not return true for a client owned part")
	assert(IsNotOwned == false, "Did not return false for a non client owned part")
	assert(IsOwned == true, "Did not return true for a client owned anchored part")
end)

RunTest("firesignal", function()
	local TestEvent = Instance.new("RemoteEvent")
	local Fired = false
	local Value1, Value2, Value3
	local Connection = TestEvent.OnClientEvent:Connect(function(Arg1, Arg2, Arg3)
		Fired = true
		Value1 = Arg1
		Value2 = Arg2
		Value3 = Arg3
	end)
	Global.firesignal(TestEvent.OnClientEvent, "Example", 10, true)
	local Tries = 0
	while not Fired and Tries < 10 do
		Tries = Tries + 1
		task.wait(0.1)
	end
	Connection:Disconnect()
	TestEvent:Destroy()
	assert(Fired == true, "Failed to fire a signal")
	assert(Value1 == "Example", "Fired signal with incorrect data")
	assert(Value2 == 10, "Fired signal with incorrect data")
	assert(Value3 == true, "Fired signal with incorrect data")
end)

RunTest("replicatesignal", function()
	local TestButton = Instance.new("Frame")
	Global.replicatesignal(TestButton.MouseWheelForward, 69, 420)
	local Success = pcall(function()
		Global.replicatesignal(TestButton.MouseWheelForward)
		Global.replicatesignal(TestButton.MouseWheelForward, 69)
	end)
	TestButton:Destroy()
	assert(Success == false, "Did not throw an error with invalid arguments")
end)

RunTest("getconnections", function()
	local Fired = false
	local Connection = game.ChildAdded:Connect(function(Child)
		if Child == "Example" then
			Fired = true
		end
	end)
	for _, Conn in ipairs(getconnections(game.ChildAdded)) do
		Conn:Fire("Example")
	end
	local Tries = 0
	while not Fired and Tries < 10 do
		Tries = Tries + 1
		task.wait(0.1)
	end
	Connection:Disconnect()
	assert(Fired == true, "Failed to fire a connection's signals")
end)

RunTest("require", function()
	local TestScript = Global.require(Services.Players.LocalPlayer.PlayerScripts.PlayerModule)
	assert(typeof(TestScript) == "table", "Did not return a table")
	assert(typeof(TestScript.GetControls) == "function", "Did not return the expected data")
	local Original = TestScript.GetControls
	TestScript.GetControls = function()
		return "test"
	end
	assert(TestScript.GetControls() == "test", "Unable to change module values")
	TestScript.GetControls = Original
	TestScript = nil
end)

-- 未纳入自检、但功能层直接调用的按键全局：存在则透传，缺失保持 nil
Environment.keypress = Global.keypress
Environment.keyrelease = Global.keyrelease

return Environment

end)()

-- ===== ESP 渲染库 =====

local __ESP = (function()
local Library = {
	Font = Enum.Font.RobotoCondensed,
	Rainbow = false,
	Tracers = false,
	Unloaded = false,
	ShowDistance = false,
	MatchColors = true,
	Arrows = false,
	TextTransparency = 0,
	TracerOrigin = "Bottom",
	FillTransparency = 0.75,
	OutlineTransparency = 0,
	TextOutlineTransparency = 0,
	FadeTime = 0,
	RenderLimit = 240,
	TracerSize = 0.5,
	ArrowRadius = 200,
	TextSize = 20,
	DistanceSizeRatio = 1,
	OutlineColor = Color3.fromRGB(255, 255, 255),
	RainbowColor = Color3.fromRGB(255, 255, 255),

	ElementsEnabled = {},
	TransparencyEnabled = {},
	Highlights = {},
	Labels = {},
	Frames = {},
	Lines = {},
	ArrowsTable = {},
	ColorTable = {},
	TextTable = {},
	ConnectionsTable = {},
	Objects = {},
	TotalObjects = {},
}

local RainbowState = {
	HueSetup = 0,
	Hue = 0,
	Step = 0,
	Color = Color3.new(),
}

local CloneReference = cloneref or function(O) return O end
local Players = CloneReference(game:GetService("Players"))
local CoreGui = getgenv and CloneReference(game:GetService("CoreGui")) or Players.LocalPlayer.PlayerGui
local Workspace = CloneReference(workspace)
local RunService = CloneReference(game:GetService("RunService"))
local TweenService = CloneReference(game:GetService("TweenService"))
local UserInputService = CloneReference(game:GetService("UserInputService"))
local Debris = CloneReference(game:GetService("Debris"))
local LocalPlayer = Players.LocalPlayer

local function GetHiddenUI()
	if gethui then return gethui() end
	local Folder = Instance.new("Folder", CoreGui)
	Folder.Name = ("%032x"):format(math.random(0, 2^31))
	return Folder
end

function Library:GenerateRandomString()
	local Chars = {}
	local Pool = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	local PoolLen = #Pool
	for I = 1, 24 do
		local Idx = math.random(1, PoolLen)
		Chars[I] = Pool:sub(Idx, Idx)
	end
	return table.concat(Chars)
end

local HiddenUI = GetHiddenUI()
local Camera = Workspace.CurrentCamera

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.Name = Library:GenerateRandomString()
ScreenGui.Parent = HiddenUI

local HighlightsFolder = Instance.new("Folder")
HighlightsFolder.Name = Library:GenerateRandomString()
HighlightsFolder.Parent = ScreenGui

local BillboardsFolder = Instance.new("Folder")
BillboardsFolder.Name = Library:GenerateRandomString()
BillboardsFolder.Parent = ScreenGui

local TracersFrame = Instance.new("Frame")
TracersFrame.Size = UDim2.new(1, 0, 1, 0)
TracersFrame.BackgroundTransparency = 1
TracersFrame.Visible = false
TracersFrame.Name = Library:GenerateRandomString()
TracersFrame.Parent = ScreenGui

local ArrowsFrame = Instance.new("Frame")
ArrowsFrame.Size = UDim2.new(1, 0, 1, 0)
ArrowsFrame.BackgroundTransparency = 1
ArrowsFrame.Visible = false
ArrowsFrame.Name = Library:GenerateRandomString()
ArrowsFrame.Parent = ScreenGui

local ArrowTemplate = Instance.new("ImageLabel")
ArrowTemplate.Image = "rbxassetid://16368985219"
ArrowTemplate.Size = UDim2.new(0, 50, 0, 50)
ArrowTemplate.AnchorPoint = Vector2.new(0.5, 0.5)
ArrowTemplate.BackgroundTransparency = 1
ArrowTemplate.ImageTransparency = 1
local ArrowConstraint = Instance.new("UIAspectRatioConstraint")
ArrowConstraint.AspectRatio = 1
ArrowConstraint.Name = Library:GenerateRandomString()
ArrowConstraint.Parent = ArrowTemplate

local TweenInfoQuad = TweenInfo.new(0, Enum.EasingStyle.Quad)
local function MakeTween(Instance_, Props)
	local Info = TweenInfo.new(Library.FadeTime, Enum.EasingStyle.Quad)
	return TweenService:Create(Instance_, Info, Props)
end

local function PlayTween(Instance_, Props)
	MakeTween(Instance_, Props):Play()
end

local function DestroyObjectData(Object)
	local Highlight = Library.Highlights[Object]
	if Highlight then
		Highlight:Destroy()
		Library.Highlights[Object] = nil
	end

	local Frame = Library.Frames[Object]
	if Frame then
		Frame:Destroy()
		Library.Frames[Object] = nil
	end

	local LineData = Library.Lines[Object]
	if LineData then
		if LineData[1] then LineData[1]:Destroy() end
		Library.Lines[Object] = nil
	end

	local Arrow = Library.ArrowsTable[Object]
	if Arrow then
		Arrow:Destroy()
		Library.ArrowsTable[Object] = nil
	end

	local Conns = Library.ConnectionsTable[Object]
	if Conns then
		for _, Conn in ipairs(Conns) do
			Conn:Disconnect()
		end
		Library.ConnectionsTable[Object] = nil
	end

	Library.Labels[Object] = nil
	Library.ColorTable[Object] = nil
	Library.TextTable[Object] = nil
	Library.ElementsEnabled[Object] = nil
	Library.TransparencyEnabled[Object] = nil
	Library.Objects[Object] = nil

	for Idx = #Library.TotalObjects, 1, -1 do
		if Library.TotalObjects[Idx] == Object then
			table.remove(Library.TotalObjects, Idx)
			break
		end
	end
end

function Library:AddESP(Parameters)
	local Object = Parameters.Object
	if Library.ElementsEnabled[Object] == true or Library.Unloaded == true then return end
	if not Object:IsA("BasePart") and not Object:IsA("Model") then return end

	Library.ElementsEnabled[Object] = true
	Library.TransparencyEnabled[Object] = false
	Library.ConnectionsTable[Object] = Library.ConnectionsTable[Object] or {}

	if Library.Highlights[Object] then
		Library.Highlights[Object]:Destroy()
		Library.Highlights[Object] = nil
	end

	local Highlight = Instance.new("Highlight")
	Highlight.FillTransparency = 1
	Highlight.OutlineTransparency = 1
	Highlight.Name = Library:GenerateRandomString()
	Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	Highlight.Adornee = Object
	Highlight.Parent = HighlightsFolder
	Library.Highlights[Object] = Highlight

	local TextFrame = Instance.new("Frame")
	TextFrame.Visible = false
	TextFrame.Name = Library:GenerateRandomString()
	TextFrame.Size = UDim2.fromScale(1, 1)
	TextFrame.BackgroundTransparency = 1
	TextFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	TextFrame.Parent = BillboardsFolder

	local TextLabel = Instance.new("TextLabel")
	TextLabel.Name = Library:GenerateRandomString()
	TextLabel.BackgroundTransparency = 1
	TextLabel.Text = Parameters.Text
	TextLabel.TextTransparency = 1
	TextLabel.TextStrokeTransparency = Library.TextOutlineTransparency
	TextLabel.Size = UDim2.new(1, 0, 1, 0)
	TextLabel.Font = Library.Font
	TextLabel.TextSize = Library.TextSize
	TextLabel.RichText = true
	TextLabel.TextColor3 = Parameters.Color
	TextLabel.Parent = TextFrame

	Library.Frames[Object] = TextFrame
	Library.Labels[Object] = TextLabel
	Library.ColorTable[Object] = Parameters.Color
	Library.TextTable[Object] = Parameters.Text
	Library.Objects[Object] = Object
	table.insert(Library.TotalObjects, Object)

	PlayTween(Highlight, { FillTransparency = Library.FillTransparency })
	PlayTween(Highlight, { OutlineTransparency = Library.OutlineTransparency })

	local TextFadeIn = MakeTween(TextLabel, { TextTransparency = Library.TextTransparency })
	TextFadeIn.Completed:Once(function()
		Library.TransparencyEnabled[Object] = true
	end)
	TextFadeIn:Play()
	PlayTween(TextLabel, { TextStrokeTransparency = Library.TextOutlineTransparency })

	local LineFrame = Instance.new("Frame")
	LineFrame.Size = UDim2.new(0, 0, 0, 0)
	LineFrame.BackgroundTransparency = 1
	LineFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	LineFrame.Name = Library:GenerateRandomString()
	LineFrame.Parent = TracersFrame

	local Stroke = Instance.new("UIStroke")
	Stroke.Thickness = Library.TracerSize
	Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	Stroke.Transparency = 1
	Stroke.Name = Library:GenerateRandomString()
	Stroke.Parent = LineFrame

	PlayTween(LineFrame, { BackgroundTransparency = 0 })
	PlayTween(Stroke, { Transparency = 0 })
	Library.Lines[Object] = { LineFrame, Stroke }

	task.spawn(function()
		local Last = 0
		local MinInterval = 1 / Library.RenderLimit

		local function Render()
			if not Object or not Object:IsDescendantOf(game) then
				Library:RemoveESP(Object)
				return
			end

			local ObjectPos = Object:GetPivot().Position
			local ScreenPoint, OnScreen = Camera:WorldToViewportPoint(ObjectPos)

			local Frame = Library.Frames[Object]
			local Label = Library.Labels[Object]
			local CachedHighlight = Library.Highlights[Object]
			local LineData = Library.Lines[Object]

			if LineData and LineData[1] then
				LineData[1].Visible = OnScreen
			end

			if Frame then
				Frame.Visible = OnScreen
				if OnScreen then
					Frame.Position = UDim2.new(0, ScreenPoint.X, 0, ScreenPoint.Y)
				end
			end

			if not OnScreen then
				if CachedHighlight then
					CachedHighlight:Destroy()
					Library.Highlights[Object] = nil
					CachedHighlight = nil
				end
			elseif Library.ElementsEnabled[Object] == true and not CachedHighlight then
				CachedHighlight = Instance.new("Highlight")
				CachedHighlight.FillTransparency = 1
				CachedHighlight.OutlineTransparency = 1
				CachedHighlight.Name = Library:GenerateRandomString()
				CachedHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				CachedHighlight.Adornee = Object
				CachedHighlight.Parent = HighlightsFolder
				Library.Highlights[Object] = CachedHighlight
			end

			local ActiveColor = Library.Rainbow and RainbowState.Color or Library.ColorTable[Object] or Color3.fromRGB(255, 255, 255)

			if Label then
				Label.TextColor3 = ActiveColor
			end

			if CachedHighlight then
				local Distance = math.floor((Camera.CFrame.Position - ObjectPos).Magnitude)
				local DistanceText = Library.ShowDistance
					and ("\n" .. '<font size="' .. math.round(Library.TextSize * Library.DistanceSizeRatio) .. '">[' .. Distance .. ']</font>')
					or ""
				if Label then
					Label.Text = Library.TextTable[Object] .. DistanceText
				end

				CachedHighlight.Enabled = true
				CachedHighlight.FillColor = ActiveColor
				CachedHighlight.OutlineColor = Library.MatchColors and ActiveColor or Library.OutlineColor

				if Library.TransparencyEnabled[Object] == true then
					CachedHighlight.FillTransparency = Library.FillTransparency
					CachedHighlight.OutlineTransparency = Library.OutlineTransparency
					if Label then
						Label.TextTransparency = Library.TextTransparency
						Label.TextStrokeTransparency = Library.TextOutlineTransparency
					end
				end
			end

			if LineData and CachedHighlight and Library.Tracers == true and OnScreen then
				local ScreenSize = Camera.ViewportSize
				local Origin

				if Library.TracerOrigin == "Center" then
					Origin = Vector2.new(ScreenSize.X / 2, ScreenSize.Y / 2)
				elseif Library.TracerOrigin == "Top" then
					Origin = Vector2.new(ScreenSize.X / 2, 0)
				elseif Library.TracerOrigin == "Mouse" then
					local MouseLoc = UserInputService:GetMouseLocation()
					Origin = Vector2.new(LocalPlayer:GetMouse().X, MouseLoc.Y)
				else
					Origin = Vector2.new(ScreenSize.X / 2, ScreenSize.Y)
				end

				local Destination = Vector2.new(ScreenPoint.X, ScreenPoint.Y)
				local MidPoint = (Origin + Destination) / 2
				local Rotation = math.deg(math.atan2(Destination.Y - Origin.Y, Destination.X - Origin.X))
				local Length = (Origin - Destination).Magnitude
				local LF = LineData[1]
				local SK = LineData[2]

				LF.Position = UDim2.new(0, MidPoint.X, 0, MidPoint.Y)
				LF.Size = UDim2.new(0, Length, 0, 1)
				LF.Rotation = Rotation
				LF.BackgroundColor3 = ActiveColor
				LF.BorderSizePixel = 0
				LF.Visible = true
				SK.Color = ActiveColor
				SK.Thickness = Library.TracerSize
			end

			if Library.Arrows == true then
				local Arrow = Library.ArrowsTable[Object]
				if Arrow == nil and Library.ElementsEnabled[Object] == true then
					Arrow = ArrowTemplate:Clone()
					Arrow.Name = Library:GenerateRandomString()
					Arrow:WaitForChild(ArrowConstraint.Name, 5)
					Arrow.Parent = ArrowsFrame
					Library.ArrowsTable[Object] = Arrow
					PlayTween(Arrow, { ImageTransparency = 0 })
				elseif Arrow and Library.ElementsEnabled[Object] == true then
					if OnScreen and ScreenPoint.Z > 0 then
						Arrow.Visible = false
					else
						local ScreenSize = Camera.ViewportSize
						local ScreenCenter = Vector2.new(ScreenSize.X / 2, ScreenSize.Y / 2)
						local ToObj = (ObjectPos - Camera.CFrame.Position).Unit
						local Dir = Vector2.new(ScreenPoint.X, ScreenPoint.Y) - ScreenCenter
						if Camera.CFrame.LookVector:Dot(ToObj) < 0 then
							Dir = -Dir
						end
						local Angle = math.atan2(Dir.Y, Dir.X)
						local Radius = math.min(ScreenSize.X, ScreenSize.Y) / 2 - (400 - Library.ArrowRadius)
						local ArrowPos = ScreenCenter + Dir.Unit * Radius

						Arrow.Position = UDim2.new(0, ArrowPos.X, 0, ArrowPos.Y)
						Arrow.Rotation = math.deg(Angle) - 90
						Arrow.Visible = true
						Arrow.ImageColor3 = Library.Rainbow and Library.RainbowColor or Library.ColorTable[Object]
					end
				end
			end
		end

		local Connection
		Connection = RunService.Heartbeat:Connect(function(Delta)
			Last = Last + Delta
			if Last >= 1 / Library.RenderLimit then
				Last = 0
				if Library.ElementsEnabled[Object] ~= true then
					Connection:Disconnect()
					return
				end
				Render()
			end
		end)
		table.insert(Library.ConnectionsTable[Object], Connection)
	end)
end

function Library:RemoveESP(Object)
	if Library.Unloaded == true or Library.ElementsEnabled[Object] ~= true then return end
	Library.ElementsEnabled[Object] = false
	Library.TransparencyEnabled[Object] = false

	local Label = Library.Labels[Object]
	if Label then
		PlayTween(Label, { TextTransparency = 1 })
	end

	local LineData = Library.Lines[Object]
	if LineData then
		if LineData[1] then PlayTween(LineData[1], { BackgroundTransparency = 1 }) end
		if LineData[2] then PlayTween(LineData[2], { Transparency = 1 }) end
	end

	local Highlight = Library.Highlights[Object]
	if Highlight then
		PlayTween(Highlight, { FillTransparency = 1 })
		PlayTween(Highlight, { OutlineTransparency = 1 })
	end

	local Arrow = Library.ArrowsTable[Object]
	if Arrow then
		PlayTween(Arrow, { ImageTransparency = 1 })
	end

	local FadeTime = Library.FadeTime

	if not Object.Parent then
		task.delay(FadeTime + 0.05, function()
			if Library.ElementsEnabled[Object] == false then
				DestroyObjectData(Object)
			end
		end)
	else
		task.delay(FadeTime + 0.05, function()
			if Library.ElementsEnabled[Object] == false then
				DestroyObjectData(Object)
			else
				local ReHighlight = Library.Highlights[Object]
				if ReHighlight then
					PlayTween(ReHighlight, { FillTransparency = Library.FillTransparency })
					PlayTween(ReHighlight, { OutlineTransparency = Library.OutlineTransparency })
				end
			end
		end)
	end
end

function Library:UpdateObjectText(Object, Text)
	if Library.TextTable[Object] ~= nil then
		Library.TextTable[Object] = Text
	end
end

function Library:UpdateObjectColor(Object, Color)
	Library.ColorTable[Object] = Color
	if Library.Labels[Object] and Library.Rainbow ~= true then
		Library.Labels[Object].TextColor3 = Color
	end
end

function Library:SetColorTable(Name, Color)
	Library.ColorTable[Name] = Color
end

function Library:SetFadeTime(Number)
	Library.FadeTime = Number
end

function Library:SetRenderLimit(Number)
	Library.RenderLimit = Number
end

function Library:SetTextTransparency(Number)
	Library.TextTransparency = Number
	for _, Label in pairs(Library.Labels) do
		Label.TextTransparency = Number
	end
end

function Library:SetFillTransparency(Number)
	Library.FillTransparency = Number
	for _, Highlight in pairs(Library.Highlights) do
		if Highlight:IsA("Highlight") then
			Highlight.FillTransparency = Number
		end
	end
end

function Library:SetOutlineTransparency(Number)
	Library.OutlineTransparency = Number
	for _, Highlight in pairs(Library.Highlights) do
		if Highlight:IsA("Highlight") then
			Highlight.OutlineTransparency = Number
		end
	end
end

function Library:SetTextSize(Number)
	Library.TextSize = Number
	for _, Label in pairs(Library.Labels) do
		Label.TextSize = Number
	end
end

function Library:SetTextOutlineTransparency(Number)
	Library.TextOutlineTransparency = Number
	for _, Label in pairs(Library.Labels) do
		Label.TextStrokeTransparency = Number
	end
end

function Library:SetFont(Font)
	Library.Font = Font
	for _, Label in pairs(Library.Labels) do
		Label.Font = Font
	end
end

function Library:SetOutlineColor(Color)
	Library.OutlineColor = Color
end

function Library:SetRainbow(Value)
	Library.Rainbow = Value
end

function Library:SetShowDistance(Value)
	Library.ShowDistance = Value
end

function Library:SetMatchColors(Value)
	Library.MatchColors = Value
end

function Library:SetTracers(Value)
	Library.Tracers = Value
	TracersFrame.Visible = Value
end

function Library:SetArrows(Value)
	Library.Arrows = Value
	ArrowsFrame.Visible = Value
end

function Library:SetArrowRadius(Value)
	Library.ArrowRadius = Value
end

function Library:SetTracerOrigin(Value)
	Library.TracerOrigin = Value
end

function Library:SetDistanceSizeRatio(Value)
	Library.DistanceSizeRatio = Value
end

function Library:SetTracerSize(Value)
	Library.TracerSize = 0.5 * Value
end

function Library:Unload()
	if Library.Unloaded then return end
	Library.Unloaded = true
	for _, Object in pairs(Library.Objects) do
		Library:RemoveESP(Object)
	end
	for _, Conns in pairs(Library.ConnectionsTable) do
		for _, Conn in ipairs(Conns) do
			Conn:Disconnect()
		end
	end
	RainbowConnection:Disconnect()
	CameraConnection:Disconnect()
	ScreenGui.Enabled = false
end

RainbowConnection = RunService.RenderStepped:Connect(function(Delta)
	RainbowState.Step = RainbowState.Step + Delta
	if RainbowState.Step >= (1 / 60) then
		RainbowState.Step = 0
		RainbowState.HueSetup = RainbowState.HueSetup + (1 / 400)
		if RainbowState.HueSetup > 1 then RainbowState.HueSetup = 0 end
		RainbowState.Hue = RainbowState.HueSetup
		RainbowState.Color = Color3.fromHSV(RainbowState.Hue, 0.8, 1)
		Library.RainbowColor = RainbowState.Color
	end
end)

CameraConnection = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	Camera = Workspace.CurrentCamera
end)

if getgenv then
	getgenv().ESPLibrary = Library
end

return Library

end)()

-- ===== 内联功能模块：STX 通知 / DeathFarm / Verity 自动农场 =====

local __STX = (function()
-- orignal resource: https://github.com/BocusLuke/UI/blob/main/STX

local GUI = game:GetService("CoreGui"):FindFirstChild("STX_Nofitication")
if not GUI then
    local STX_Nofitication = Instance.new("ScreenGui")
    local STX_NofiticationUIListLayout = Instance.new("UIListLayout")
    STX_Nofitication.Name = "STX_Nofitication"
    STX_Nofitication.Parent = game.CoreGui
    STX_Nofitication.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    STX_Nofitication.ResetOnSpawn = false
    
    STX_NofiticationUIListLayout.Name = "STX_NofiticationUIListLayout"
    STX_NofiticationUIListLayout.Parent = STX_Nofitication
    STX_NofiticationUIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    STX_NofiticationUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
    STX_NofiticationUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
else
end

local Nofitication = {}

local GUI = game:GetService("CoreGui"):FindFirstChild("STX_Nofitication")
function Nofitication:Notify(nofdebug, middledebug, all)
    local SelectedType = string.lower(tostring(middledebug.Type))
    local ambientShadow = Instance.new("ImageLabel")
    local Window = Instance.new("Frame")
    local Outline_A = Instance.new("Frame")
    local WindowTitle = Instance.new("TextLabel")
    local WindowDescription = Instance.new("TextLabel")
    
    ambientShadow.Name = "ambientShadow"
    ambientShadow.Parent = GUI
    ambientShadow.AnchorPoint = Vector2.new(0.5, 0.5)
    ambientShadow.BackgroundTransparency = 1.000
    ambientShadow.BorderSizePixel = 0
    ambientShadow.Position = UDim2.new(0.91525954, 0, 0.936809778, 0)
    ambientShadow.Size = UDim2.new(0, 0, 0, 0)
    ambientShadow.Image = "rbxassetid://1316045217"
    ambientShadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
    ambientShadow.ImageTransparency = 0.400
    ambientShadow.ScaleType = Enum.ScaleType.Slice
    ambientShadow.SliceCenter = Rect.new(10, 10, 118, 118)
    
    Window.Name = "Window"
    Window.Parent = ambientShadow
    Window.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    Window.BorderSizePixel = 0
    Window.Position = UDim2.new(0, 5, 0, 5)
    Window.Size = UDim2.new(0, 230, 0, 80)
    Window.ZIndex = 2
    
    Outline_A.Name = "Outline_A"
    Outline_A.Parent = Window
    Outline_A.BackgroundColor3 = middledebug.OutlineColor
    Outline_A.BorderSizePixel = 0
    Outline_A.Position = UDim2.new(0, 0, 0, 25)
    Outline_A.Size = UDim2.new(0, 230, 0, 2)
    Outline_A.ZIndex = 5
    
    WindowTitle.Name = "WindowTitle"
    WindowTitle.Parent = Window
    WindowTitle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    WindowTitle.BackgroundTransparency = 1.000
    WindowTitle.BorderColor3 = Color3.fromRGB(27, 42, 53)
    WindowTitle.BorderSizePixel = 0
    WindowTitle.Position = UDim2.new(0, 8, 0, 2)
    WindowTitle.Size = UDim2.new(0, 222, 0, 22)
    WindowTitle.ZIndex = 4
    WindowTitle.Font = Enum.Font.GothamSemibold
    WindowTitle.Text = nofdebug.Title
    WindowTitle.TextColor3 = Color3.fromRGB(220, 220, 220)
    WindowTitle.TextSize = 12.000
    WindowTitle.TextXAlignment = Enum.TextXAlignment.Left
    
    WindowDescription.Name = "WindowDescription"
    WindowDescription.Parent = Window
    WindowDescription.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    WindowDescription.BackgroundTransparency = 1.000
    WindowDescription.BorderColor3 = Color3.fromRGB(27, 42, 53)
    WindowDescription.BorderSizePixel = 0
    WindowDescription.Position = UDim2.new(0, 8, 0, 34)
    WindowDescription.Size = UDim2.new(0, 216, 0, 40)
    WindowDescription.ZIndex = 4
    WindowDescription.Font = Enum.Font.GothamSemibold
    WindowDescription.Text = nofdebug.Description
    WindowDescription.TextColor3 = Color3.fromRGB(180, 180, 180)
    WindowDescription.TextSize = 12.000
    WindowDescription.TextWrapped = true
    WindowDescription.TextXAlignment = Enum.TextXAlignment.Left
    WindowDescription.TextYAlignment = Enum.TextYAlignment.Top

    if SelectedType == "default" then
        local function ORBHB_fake_script()
            local script = Instance.new('LocalScript', ambientShadow)
        
            ambientShadow:TweenSize(UDim2.new(0, 240, 0, 90), "Out", "Linear", 0.2)
            Window.Size = UDim2.new(0, 230, 0, 80)
            if typeof(middledebug.Time) == "Instance" then
                middledebug.Time.Destroying:Wait()
            else
                Outline_A:TweenSize(UDim2.new(0, 0, 0, 2), "Out", "Linear", middledebug.Time)
                wait(middledebug.Time)
            end
        
            ambientShadow:TweenSize(UDim2.new(0, 0, 0, 0), "Out", "Linear", 0.2)
            
            wait(0.2)
            ambientShadow:Destroy()
        end
        coroutine.wrap(ORBHB_fake_script)()
    elseif SelectedType == "image" then
        ambientShadow:TweenSize(UDim2.new(0, 240, 0, 90), "Out", "Linear", 0.2)
        Window.Size = UDim2.new(0, 230, 0, 80)
        WindowTitle.Position = UDim2.new(0, 24, 0, 2)
        local ImageButton = Instance.new("ImageButton")
        ImageButton.Parent = Window
        ImageButton.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        ImageButton.BackgroundTransparency = 1.000
        ImageButton.BorderSizePixel = 0
        ImageButton.Position = UDim2.new(0, 4, 0, 4)
        ImageButton.Size = UDim2.new(0, 18, 0, 18)
        ImageButton.ZIndex = 5
        ImageButton.AutoButtonColor = false
        ImageButton.Image = all.Image
        ImageButton.ImageColor3 = all.ImageColor

        local function ORBHB_fake_script()
            local script = Instance.new('LocalScript', ambientShadow)

            if typeof(middledebug.Time) == "Instance" then
                middledebug.Time.Destroying:Wait()
            else
                Outline_A:TweenSize(UDim2.new(0, 0, 0, 2), "Out", "Linear", middledebug.Time)
                wait(middledebug.Time)
            end
        
            ambientShadow:TweenSize(UDim2.new(0, 0, 0, 0), "Out", "Linear", 0.2)
            
            wait(0.2)
            ambientShadow:Destroy()
        end
        coroutine.wrap(ORBHB_fake_script)()
    elseif SelectedType == "option" then
        ambientShadow:TweenSize(UDim2.new(0, 240, 0, 110), "Out", "Linear", 0.2)
        Window.Size = UDim2.new(0, 230, 0, 100)
        local Uncheck = Instance.new("ImageButton")
        local Check = Instance.new("ImageButton")
        
        Uncheck.Name = "Uncheck"
        Uncheck.Parent = Window
        Uncheck.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        Uncheck.BackgroundTransparency = 1.000
        Uncheck.BorderSizePixel = 0
        Uncheck.Position = UDim2.new(0, 7, 0, 76)
        Uncheck.Size = UDim2.new(0, 18, 0, 18)
        Uncheck.ZIndex = 5
        Uncheck.AutoButtonColor = false
        Uncheck.Image = "http://www.roblox.com/asset/?id=6031094678"
        Uncheck.ImageColor3 = Color3.fromRGB(255, 84, 84)
        
        Check.Name = "Check"
        Check.Parent = Window
        Check.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        Check.BackgroundTransparency = 1.000
        Check.BorderSizePixel = 0
        Check.Position = UDim2.new(0, 28, 0, 76)
        Check.Size = UDim2.new(0, 18, 0, 18)
        Check.ZIndex = 5
        Check.AutoButtonColor = false
        Check.Image = "http://www.roblox.com/asset/?id=6031094667"
        Check.ImageColor3 = Color3.fromRGB(83, 230, 50)

        local function ORBHB_fake_script()
            local script = Instance.new('LocalScript', ambientShadow)
        
            local Stilthere = true
            local function Unchecked()
                pcall(function()
                    all.Callback(false)
                end)
                ambientShadow:TweenSize(UDim2.new(0, 0, 0, 0), "Out", "Linear", 0.2)
                
                wait(0.2)
                ambientShadow:Destroy()
                Stilthere = false
            end
            local function Checked()
                pcall(function()
                    all.Callback(true)
                end)
                ambientShadow:TweenSize(UDim2.new(0, 0, 0, 0), "Out", "Linear", 0.2)
                
                wait(0.2)
                ambientShadow:Destroy()
                Stilthere = false
            end
            Uncheck.MouseButton1Click:Connect(Unchecked)
            Check.MouseButton1Click:Connect(Checked)
            
            Outline_A:TweenSize(UDim2.new(0, 0, 0, 2), "Out", "Linear", middledebug.Time)
    
            wait(middledebug.Time)

            if Stilthere == true then
        
                ambientShadow:TweenSize(UDim2.new(0, 0, 0, 0), "Out", "Linear", 0.2)
                
                wait(0.2)
                ambientShadow:Destroy()
            end
        end
        coroutine.wrap(ORBHB_fake_script)()
    end
end

return Nofitication

end)()

local function __DeathFarm()
while not game:IsLoaded() do
	task.wait(1)
end

print("BCNK · DooRs 死亡农场")


local Services = setmetatable({}, {
	__index = function(self, Key)
		return game:GetService(Key)
	end
})

local QueueTeleport = queue_on_teleport or queueonteleport
local TeleportCode = ""

local LocalPlayer = Services.Players.LocalPlayer
local RemotesFolder = Services.ReplicatedStorage:FindFirstChild("RemotesFolder")
local CurrentRooms = Services.Workspace:FindFirstChild("CurrentRooms")
local GameData = Services.ReplicatedStorage:FindFirstChild("GameData")

local function SendCaption(Text)
	if firesignal then
		firesignal(RemotesFolder.Caption.OnClientEvent, "[BCNK] " .. Text)
	else
		RemotesFolder.CaptionClient:Fire("[BCNK] " .. Text)
	end
end

if game.PlaceId == 6516141723 then
	SendCaption("Joining a run...")
	QueueTeleport(TeleportCode)
	RemotesFolder.CreateElevator:FireServer({
		Mods = {},
		Settings = {},
		Destination = "Hotel",
		FriendsOnly = false,
		MaxPlayers = "1"
	})
	return
end

if GameData and GameData.Floor.Value ~= "Hotel" then
	QueueTeleport([==[
		local RemotesFolder = game:GetService("ReplicatedStorage").RemotesFolder
		local function SendCaption(Text)
			if firesignal then
				firesignal(RemotesFolder.Caption.OnClientEvent, "[BCNK] " .. Text)
			else
				RemotesFolder.CaptionClient:Fire("[BCNK] " .. Text)
			end
		end

		local QueueTeleport = queue_on_teleport or queueonteleport
		QueueTeleport([=[-- 传送后重载已禁用]=])

		SendCaption("Joining a run...")
		RemotesFolder.CreateElevator:FireServer({
			Mods = {},
			Settings = {},
			Destination = "Hotel",
			FriendsOnly = false,
			MaxPlayers = "1"
		})
		
	]==])
	RemotesFolder.Lobby:FireServer()
	return
end

if game.PlaceId ~= 6839171747 then
	QueueTeleport([==[
		local RemotesFolder = game:GetService("ReplicatedStorage").RemotesFolder
		local function SendCaption(Text)
			if firesignal then
				firesignal(RemotesFolder.Caption.OnClientEvent, "[BCNK] " .. Text)
			else
				RemotesFolder.CaptionClient:Fire("[BCNK] " .. Text)
			end
		end

		local QueueTeleport = queue_on_teleport or queueonteleport
		QueueTeleport([=[-- 传送后重载已禁用]=])

		SendCaption("Joining a run...")
		RemotesFolder.CreateElevator:FireServer({
			Mods = {},
			Settings = {},
			Destination = "Hotel",
			FriendsOnly = false,
			MaxPlayers = "1"
		})
		
	]==])
	Services.TeleportService:Teleport(6516141723)
	return
end

if #CurrentRooms:GetChildren() > 1 or LocalPlayer.Character then
	SendCaption("Run has already started, joining a new run for best experience...")
	QueueTeleport(TeleportCode)
	RemotesFolder.PlayAgain:FireServer()
	return
end

while #CurrentRooms:GetChildren() < 1 or not LocalPlayer.Character do
	task.wait(1)
end

local MainUI = LocalPlayer.PlayerGui:WaitForChild("MainUI", 9e9)

if MainUI:FindFirstChild("ItemShop") then
	MainUI.ItemShop.Visible = false
	RemotesFolder.PreRunShop:FireServer({}, true)
end

task.wait(1)
fireproximityprompt(Services.Workspace:FindFirstChild("SkipPrompt", true))
Services.Workspace:FindFirstChild("Luggage_Cart_Crouch", true):Destroy()

local function WalkPosition(TargetPosition)
	local RootPart = LocalPlayer.Character:WaitForChild("HumanoidRootPart", 9e9)
	local Humanoid = LocalPlayer.Character:WaitForChild("Humanoid", 9e9)

	local Finished = false
	local Connection = Services.RunService.RenderStepped:Connect(function()
		Humanoid:MoveTo(TargetPosition)
		if LocalPlayer:DistanceFromCharacter(TargetPosition) < 6 then
			Finished = true
		end
	end)

	while task.wait() do
		if Finished then
			Connection:Disconnect()
			break
		end
	end
	task.wait()

	return true
end
task.wait(1)

for Index, Object in pairs(CurrentRooms["0"].Assets:GetChildren()) do
	if Object.Name == "Potted_Plant" then
		Object.Collision.CanCollide = false
	end
end

SendCaption("Getting the key...")
local Door = CurrentRooms["0"]:FindFirstChild("Door")
Door.Lock.CanCollide = false
WalkPosition(Door.Lock.Position)

local Key = CurrentRooms["0"]:FindFirstChild("KeyObtain", true)
WalkPosition(Key.Hitbox.Position)
fireproximityprompt(Key:FindFirstChild("ModulePrompt", true))

SendCaption("Got the key, opening the door...")
local Door = CurrentRooms["0"]:FindFirstChild("Door")
Door.Lock.CanCollide = false
WalkPosition(Door.Lock.Position)
fireproximityprompt(Door:FindFirstChild("UnlockPrompt", true))

while not CurrentRooms:FindFirstChild("2") do
	task.wait()
end

if replicatesignal then
	replicatesignal(LocalPlayer.Kill)
else
	SendCaption("Please wait around 20 seconds to die")
	RemotesFolder.Underwater:FireServer(true)
end

LocalPlayer:GetAttributeChangedSignal("Alive"):Wait()
SendCaption("Player has died, joining a new run...")

RemotesFolder.PlayAgain:FireServer()
QueueTeleport(TeleportCode)

end

local function __VerityFarm()
if _G.loaddededdijoepfiuewjpfiuewpjiofwe then return else _G.loaddededdijoepfiuewjpfiuewpjiofwe = "ofpewofew" end

local Properties = {
	ui = {
		Name = "IndexellUselessCandyFarm",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 10000,
		Parent = cloneref(game:GetService("CoreGui"))
	},
	button = {
		Name = "Button that buttons the button",
		BackgroundColor3 = Color3.fromRGB(255, 106, 0),
		Position = UDim2.new(0.127, 0,0.671, 0),
		Size = UDim2.new(0.137, 0,0.078, 0),
		AnchorPoint = Vector2.new(0.5,0.5),
		Text = "Waiting..",
		TextColor3 = Color3.fromRGB(255, 170, 0),
		TextScaled = true,
		FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json",Enum.FontWeight.Bold,Enum.FontStyle.Normal)
	},
	ratio = {
		AspectRatio = 3.674
	}
}

local InfoMSG = Instance.new("Hint",workspace)

InfoMSG.Text = "Loading Candy Farm.."

local function useProperties(d,v)
	local Info = Properties[v]
	if Info then
		for i,b in pairs(Info) do
			d[i] = b
		end
	end
end

local UI = Instance.new("ScreenGui")
local Button = Instance.new("TextButton",UI)
local ratiothing = Instance.new("UIAspectRatioConstraint",Button)

useProperties(UI,"ui")
useProperties(Button,"button")
useProperties(ratiothing,"ratio")

local Enabled = false
local CandyTotalValue = 0
local Status = "Reach door 2 first"

local Temp = Instance.new("ProximityPrompt")
local success, result = pcall(function()
	return fireproximityprompt(Temp)
end)
Temp:Destroy()

if not success then
	UI:Destroy()
	InfoMSG.Text = identifyexecutor().." does not support 'fireproximityprompt'!"
	warn("Failed to load Candy Farm (fireproximityprompt not supported):",result)
	game.Debris:AddItem(InfoMSG,3.5)
	return
end

game.ReplicatedStorage.RemotesFolder.EngageMinigame.OnClientEvent:Connect(function(v,v2,v3)
	if v == "HalloweenPerkTerminal" and v3 and v3.Token and Enabled then
		local Remote = v2.TerminalRemote
		local ElTable = Remote:InvokeServer("Fetch")
		Remote:InvokeServer("Ping")
		Remote:InvokeServer("Submit",3)
		game.ReplicatedStorage.RemotesFolder.MinigameControl:FireServer(v3.Token)
		Remote:InvokeServer("Release")
	end
end)

task.spawn(function()
	while task.wait() do
		InfoMSG.Text = "CandyFarm | Val: "..tostring(CandyTotalValue).." | S: "..Status.." | room: "..tostring(game.Players.LocalPlayer:GetAttribute("CurrentRoom"))
	end
end)

repeat task.wait() until game.Players.LocalPlayer:GetAttribute("CurrentRoom") == 2

Status = "none"
Button.Text = "Farm: off"

local function initiateFarm()
	Enabled = not Enabled
	Status = "none"
	
	Button.Text = "Farm: "..(Enabled and "on" or "off")
	
	if Enabled then
		local dontbring = false
		task.spawn(function()
			while Enabled do
				local found = 0
				for _, d in pairs(workspace.Drops:GetChildren()) do
					if d:GetAttribute("PlayerName") == game.Players.LocalPlayer.Name and d:GetAttribute("SalvageWeight") then
						if not dontbring then
							d:PivotTo(game.Players.LocalPlayer.Character:GetPivot())
						end
						found = found + (d:GetAttribute("Value"))
					end
				end
				CandyTotalValue = found
				game.ReplicatedStorage.RemotesFolder.Crouch:FireServer(false,true) --super secret remote
				task.wait()
			end
			CandyTotalValue = 0
		end)
		task.spawn(function()
			while Enabled do
				Status = "searching"
				local Room = workspace.CurrentRooms:FindFirstChild(tostring(game.Players.LocalPlayer:GetAttribute("CurrentRoom")))
				if not Room then
					task.wait()
					continue
				end
				if Room.Name == "0" then
					repeat
						task.wait()
					until workspace.CurrentRooms["1"].Assets.ManorCutsceneStuff.SFX.Playing
					repeat
						task.wait()
						game:GetService("ReplicatedStorage"):WaitForChild("FloorReplicated"):WaitForChild("ClientRemote"):WaitForChild("SkipCutscene"):WaitForChild("Remote"):FireServer(1,true)
					until not workspace.CurrentRooms["1"].Assets.ManorCutsceneStuff.SFX.Playing
				end
				if Room:FindFirstChild("SalvageItems") then
					local Items = Room:FindFirstChild("SalvageItems")
					if #Items:GetChildren() > 0 then
						Status = "getting items"
						for _, d in pairs(Items:GetChildren()) do
							repeat
								game.Players.LocalPlayer.Character:PivotTo(d.Main.CFrame)
								fireproximityprompt(d.ModulePrompt)
								task.wait()
							until not d.Parent or not d or not Enabled
							for _, v in pairs(game.Players.LocalPlayer.Character:GetChildren()) do
								if v:GetAttribute("SalvageWeight") then
									game.ReplicatedStorage.RemotesFolder.DropItem:FireServer(v)
								end
							end
							for _, v in pairs(game.Players.LocalPlayer.Backpack:GetChildren()) do
								if v:GetAttribute("SalvageWeight") then
									game.ReplicatedStorage.RemotesFolder.DropItem:FireServer(v)
								end
							end
						end
						local Cauldron = Room:FindFirstChild("DepotHalloween",true)
						if not Cauldron and Room.Name == "51" then
							Cauldron = Room.Assets.GiantScrapper
						end
						dontbring = true
						while task.wait(1) do
							local found = 0
							--game.Players.LocalPlayer.Character:PivotTo(Cauldron.Base.CFrame+Vector3.new(0,6,0))
							for _, d in pairs(workspace.Drops:GetChildren()) do
								if d:GetAttribute("PlayerName") == game.Players.LocalPlayer.Name and d:GetAttribute("SalvageWeight") then
									if Cauldron.Name == "GiantScrapper" then
										d:PivotTo(Cauldron:WaitForChild("Liquid").CFrame+Vector3.new(0,4,0))
									else
										d:PivotTo(Cauldron:WaitForChild("Base").CFrame+Vector3.new(0,6,0))
									end
									found = found + (1)
								end
							end
							Status = "selling/grinding items"
							if found == 0 or not Enabled then
								Status = "searching"
								break
							end
						end
						dontbring = false
					end
				end
				if Room:FindFirstChild("HalloweenTerminal",true) and not Room:FindFirstChild("HalloweenTerminal",true):GetAttribute("ok") then
					local Terminal = Room:FindFirstChild("HalloweenTerminal",true)
					Status = "doing terminal"
					repeat
						game.Players.LocalPlayer.Character:PivotTo(Terminal.PrimaryPart.CFrame)
						fireproximityprompt(Terminal.Attachment.ActivateEventPrompt)
						task.wait()
					until game.Players.LocalPlayer.Character:GetAttribute("InMinigame") == "HalloweenPerkTerminal"
					Room:FindFirstChild("HalloweenTerminal",true):SetAttribute("ok",true)
					Status = "searching"
				end
				game.Players.LocalPlayer.Character:PivotTo(Room.Door:WaitForChild("Door").CFrame)
				if Room >= 50 then
					UI:Destroy()
					Enabled = false
					Status = "none"
					break
				end
				task.wait()
			end
		end)
	end
end

Button.MouseButton1Up:Connect(function()
	initiateFarm()
end)

end


-- ===== 灵动岛接管层 =====
local Lib = BCNK_MakeObsidianLibrary(IslandAPI)
Lib.Options.MenuKeybind = { Value = "RightControl" }

local function bcnkInfoTab(Win)
	local tab = Win:AddTab("信息", "info")
	local box = tab:AddLeftGroupbox("关于")
	box:AddLabel("BCNK · DooRs")
	box:AddDivider()
	box:AddLabel("点击屏幕顶部灵动岛展开 / 收起面板")
	box:AddLabel("面板开关键：RightControl")
	box:AddLabel("拖拽面板标题栏可移动位置")
	return tab
end

local function bcnkSettingsTab(Win)
	local tab = Win:AddTab("设置", "settings")
	local left = tab:AddLeftGroupbox("操作")
	left:AddLabel("开关键：RightControl")
	left:AddLabel("关闭面板：再点一次顶部灵动岛")
	left:AddDivider()
	left:AddLabel("存档目录：BCNK/DooRs")
	return tab
end

local __Interface = {
	Library = Lib,
	SaveManager = {},
	ThemeManager = {},
	ApplyInfoTab = bcnkInfoTab,
	ApplySettingsTab = bcnkSettingsTab,
}

getgenv().__AbysallInterface = __Interface
getgenv().__AbysallPreload = {
	Environment = __Environment,
	ESPLibrary = __ESP,
	["16Notice"] = function() end,
	Legit = true,
	Interface = __Interface,
}
getgenv().Abysall = getgenv().__AbysallPreload

IslandAPI.API.ShowLoader()
IslandAPI.API.StartAutoLoad(2.4)

task.spawn(function()
	task.wait(0.2)
	IslandAPI.API.FlushNav()
	IslandAPI.API.FeaturesReady()
end)

-- ===== 主载荷 =====

--	Functions.Notify({Title = "Used For Notifications."})
-- 	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
-- 	Risky = Floor ~= "Mines" (Means it only works on mines)

local LoadStart = tick()


getgenv().Abysall = getgenv().__AbysallPreload

shared.Hastelepasta = true

local Abysall = getgenv().Abysall
local function CloneReference(Object)
    if Abysall and Abysall.Environment.cloneref then
        return Abysall.Environment.cloneref(Object)
    end
    return Object
end

local Services = setmetatable({}, {
    __index = function(Self, Name)
        return CloneReference(game:GetService(Name))
    end
})

Abysall.TotalExecutions = 1
Abysall.UILibrary = "Obsidian"

Abysall.Interface = getgenv().__AbysallInterface
Abysall.Analytics = { Track = function() end }

Abysall.SavePath = "Doors/Game"

local Library = Abysall.Interface.Library
local SaveManager = Abysall.Interface.SaveManager
local ThemeManager = Abysall.Interface.ThemeManager

local Toggles = Library.Toggles
local Options = Library.Options

local function CloneReference(Object)
	if Abysall and Abysall.Environment.cloneref then
		return Abysall.Environment.cloneref(Object)
	end
	return Object
end

local Services = setmetatable({}, {
	__index = function(Self, Name)
		return CloneReference(game:GetService(Name))
	end
})



-- archives and stairwell locals
local TimeShowerSourceLabel
local TimeShowerToken = 0
local TimeShowerConnection
local BypassDronesStampedeConnection
local HonchoCorrectBoxConnection
local HonchoAutoDepositConnection
local HonchoESPObjects = {}
local HonchoProcessedRooms = {}
local HonchoDepositCache = {}
local AntiClosetTrash_Connection
local AntiRansom_Connection
local ForgetMeNotConnection
local ForgetMeNotToken = 0
local ForgetMeNotRunning = false
local ForgetMeNotProcessing = {}
local ForgetMeNotNotified = {}
local WaterBypassConnection
local WaterParts = {}
local AlmaConnection
local AntiScribbles_Connection
local DroneConnection
local DroneWalkedIntoParents = {}
local OrbitDroppedItemsConnection
local OrbitDroppedItemsAngle = 0
local OrbitDroppedItemsLastTeleport = 0
local OrbitDroppedItemsPauseUntil = 0
local droppedItemsIntervalRunning = false
local Connections = {}



local Globals = {}
local Connections = {}
local ESPConnections = {}
local Groupboxes = {}
local FakePrompts = {}
local Functions = {}
local PartProperties = {}

local Objects = {
	Prompts = {},
	Objectives = {},
	Doors = {},
	HidingSpots = {},
	Entities = {},
	SeekObstructions = {},
	Items = {},
	Chests = {},
	Currency = {},
	Ladders = {},
	Misc = {},
	Obstructions = {},
	EventTriggers = {},
	JumpscareModules = {},
	SeekHighlights = {},
	EyestalkHighlights = {},
	SeekNodes = {},
	SeekDuckBoards = {},
	SeekBridges = {},
	PathLights = {},
	RiftDoors = {},
	VendingMachines = {},
	WaterCoolers = {},
	LargePrinters = {},
	Trashcans = {},
	CoinRolls = {},
	Terminals = {}
}

Globals.IncompatibleMessage = "你的注入器不支持此功能"

Functions.CheckCompatability = function(Array)
	for _, Name in Array do
		if not Abysall.Environment[Name] then
			return false
		end
	end
	return true
end


-- DontGroup
local LocalPlayer = Services.Players.LocalPlayer


local PortraitName = "MirrorRig_Portrait_" .. LocalPlayer.Name


local Entities = {
	["Weaveling"] = {
		Alias = "Weaveling",
		NotifyMessage = { Title = "Weaveling 已生成", Body = "试着抓住它" }
	},
	["Creak-HALLOWEEN26"] = {
		Alias = "CreakHalloween",
		NotifyMessage = { Title = "Sir Abraham Creakstopher II 已生成", Body = "它很可爱"}
	},
	["TV_Stand"] = {
		Alias = "Noise_TV",
		NotifyMessage = { Title = "Noise TV已生成", Body = "别碰它" }
	},
	[PortraitName] = {
		Alias = "Portrait",
		NotifyMessage = { Title = "'Portrait' 已生成", Body = "它可以复制道具" }
	},
	["StemsEntity"] = {
	    Alias = 'Balls',
		NotifyMessage = { Title = "Balls", Body = "球"}
	},
	["NoiseModel"] = {
		Alias = 'Noise',
		NotifyMessage = { Title = "'Noise' 已生成", Body = "别碰它" }
	},
	["Creak"] = {
		Alias = "Creak",
		NotifyMessage = { Title = "'Creak' 已生成", Body = "别碰它" }
	},
	["DronesStampede"] = {
		Alias = "DronesStampede",
		NotifyMessage = { Title = "'Drones Stampede' 已生成", Body = "找个地方躲起来" }
	},
	["TellerRig"] = {
		Alias = "Teller",
		NotifyMessage = { Title = "'Teller' 已生成", Body = "它只是烦人" }
	},
	["Scribbles"] = {
		Alias = "Scribbles",
		NotifyMessage = { Title = "'Scribbles' 已生成", Body = "找个地方躲起来" }
	},
	["BashMoving"] = {
		Alias = "Bash",
		NotifyMessage = { Title = "'Bash' 已生成", Body = "找个地方躲起来"}
	},
	["RushMoving"] = {
		Alias = "Rush",
		NotifyMessage = { Title = "'Rush' 已生成", Body = "找个地方躲起来" }
	},
	["AmbushMoving"] = {
		Alias = "Ambush",
		NotifyMessage = { Title = "'Ambush' 已生成", Body = "找个地方躲起来" }
	},
	["Eyes"] = {
		Alias = "Eyes",
		NotifyMessage = { Title = "'Eyes' 已生成", Body = "别看它" }
	},
	["Lookman"] = {
		Alias = "Eyes",
		NotifyMessage = { Title = "'Eyes' 已生成", Body = "别看它" }
	},
	["BackdoorRush"] = {
		Alias = "Blitz",
		NotifyMessage = { Title = "'Blitz' 已生成", Body = "找个地方躲起来" }
	},
	["BackdoorLookman"] = {
		Alias = "Lookman",
		NotifyMessage = { Title = "'Lookman' 已生成", Body = "别看它的眼睛" }
	},
	["Groundskeeper"] = {
		Alias = "Groundskeeper",
		NotifyMessage = { Title = "'Groundskeeper' 已生成", Body = "不要踩到草地" }
	},
	["A60"] = {
		Alias = "A-60",
		NotifyMessage = { Title = "'A-60' 已生成", Body = "找个地方躲起来" }
	},
	["A120"] = {
		Alias = "A-120",
		NotifyMessage = { Title = "'A-120' 已生成", Body = "找个地方躲起来" }
	},
	["GloombatSwarm"] = {
		Alias = "Gloombat Swarm",
		NotifyMessage = { Title = "'Gloombat Swarm' 已生成", Body = "关闭所有光源" }
	},
	["GlitchRush"] = {
		Alias = "RNIUSHCG==",
		NotifyMessage = { Title = "'RNIUSHCG==' 已生成", Body = "找个地方躲起来" }
	},
	["GlitchAmbush"] = {
		Alias = "AR0xMBUSH",
		NotifyMessage = { Title = "'AR0xMBUSH' 已生成", Body = "找个地方躲起来" }
	},
	["MonumentEntity"] = {
		Alias = "Monument",
		NotifyMessage = { Title = "'Monument' 已生成", Body = "盯着它时它无法移动" }
	},
	["JeffTheKiller"] = {
		Alias = "Jeff the Killer",
		NotifyMessage = { Title = "'Jeff the Killer' 已生成", Body = "别碰到它" }
	},
	["CustomEntity"] = {
		Alias = "Custom Entity",
		NotifyMessage = { Title = "'Custom Entity' 已生成", Body = "找个地方躲起来" }
	},
	["FrozenAmbush"] = {
		Alias = "Frozen Ambush",
		NotifyMessage = { Title = "'Frozen Ambush' 已生成", Body = "找个地方躲起来" }
	},
	["SallyMoving"] = {
		Alias = "Sally",
		NotifyMessage = { Title = "'Sally' 已生成", Body = "丢个道具给它" }
	}
}

local EntityIcons = {
	["RushMoving"]      = "rbxassetid://10716032262",
	["AmbushMoving"]    = "rbxassetid://10110576663",
	["A60"]             = "rbxassetid://12571092295",
	["A120"]            = "rbxassetid://12711591665",
	["BackdoorRush"]    = "rbxassetid://16602023490",
	["Eyes"]            = "rbxassetid://10183704772",
	["Lookman"]         = "rbxassetid://10183704772",
	["BackdoorLookman"] = "rbxassetid://16764872677",
	["GloombatSwarm"]   = "rbxassetid://79221203116470",
	["Halt"]            = "rbxassetid://11331795398",
	["JeffTheKiller"]   = "rbxassetid://94479432156278",
	["GlitchRush"]      = "rbxassetid://73859273102919",
	["GlitchAmbush"]    = "rbxassetid://88369678433359",
	["SallyMoving"]     = "rbxassetid://10840888070",
	["MonumentEntity"]  = "rbxassetid://88933556873017",
	["Groundskeeper"]   = "rbxassetid://114991380115557"
}

local ItemNames = {
    ["AbrahamHat"]       = "Hat",
    ["LargeScrew"]       = "Screw",
    ["KeyJewelry"]       = "Jewerly Key",
    ["Leftovers"]        = "Lunch Box",
    ["Haybale"]          = "Haybale",
    ["WizardHat"]        = "Wizard Hat",
    ["CandyBasket"]      = "Candy Basket",
    ["BrokenHeadstone"]  = "Broken Headstone",
    ["GiantGummyworm"]   = "Giant Gummyworm",
    ["ChocolateCrate"]   = "Crate of Chocolate",
    ["CandyBucket"]      = "Candy Bucket",
    ["LargeCandyBag"]    = "Large Candy Bag",
    ["SmallCauldron"]    = "Small Cauldron",
    ["ObjectScanner"]    = "Scanner",
    ["Drive"]            = "Drive",
	["DinkyLamp"]         = "Lamp",
	["BottleCrate"]       = "18+ Bottles",
	["GweenSodaPack"]     = "Gween Soda Pack",
	["BrokenMonitor"]     = "Broken Monitor",
	["JerryCan"]          = "Jerry Can",
 	["SallyToyObtain"]    = "Sally Toy",
	["Leftovers"]         = "Lunch Box",
	["HoneyPot"]          = "Honey Pot",
	["FihFlakes"]         = "Fih Food",
	["SecretCD"]          = "CD Disc",
	["Pizza"]             = "Pizza",
	["PaperPlanePickup"]  = "Paper Plane",
	["Lighter"]           = "Lighter",
	["Flashlight"]        = "Flashlight",
	["Lockpick"]          = "Lockpicks",
	["Vitamins"]          = "Vitamins",
	["Bandage"]           = "Bandage",
	["StarVial"]          = "Starlight Vial",
	["StarBottle"]        = "Starlight Bottle",
	["StarJug"]           = "Starlight Barrel",
	["Shakelight"]        = "Gummy Flashlight",
	["Straplight"]        = "Straplight",
	["Bulklight"]         = "Spotlight",
	["Battery"]           = "Battery",
	["Candle"]            = "Candle",
	["Crucifix"]          = "Crucifix",
	["CrucifixWall"]      = "Crucifix",
	["Glowsticks"]        = "Glowstick",
	["SkeletonKey"]       = "Skeleton Key",
	["Candy"]             = "Candy",
	["ShieldMini"]        = "Mini Shield Potion",
	["ShieldBig"]         = "Big Shield Potion",
	["BandagePack"]       = "Bandage Pack",
	["BatteryPack"]       = "Battery Pack",
	["RiftCandle"]        = "Moonlight Candle",
	["LaserPointer"]      = "Laser Pointer",
	["HolyGrenade"]       = "Holy Hand Grenade",
	["Shears"]            = "Shears",
	["Smoothie"]          = "Smoothie",
	["Cheese"]            = "Cheese",
	["Bread"]             = "Bread",
	["AlarmClock"]        = "Alarm Clock",
	["RiftSmoothie"]      = "Moonlight Smoothie",
	["GweenSoda"]         = "Gween Soda",
	["GlitchCube"]        = "Glitch Fragment",
	["Scanner"]           = "Tablet",
	["Bomb"]              = "Bomb",
	["Knockbomb"]         = "Knockbomb",
	["Nanner"]            = "Nanner",
	["BigBomb"]           = "Big Bomb",
	["SnakeBox"]          = "Hiding Box",
	["GoldGun"]           = "Golden Gun",
	["StopSign"]          = "Stop Sign",
	["TipJar"]            = "Tip Jar",
	["Lantern"]           = "Lantern",
	["IronKey"]           = "Iron Key",
	["LotusPetal"]        = "Lotus Petal",
	["Compass"]           = "Compass",
	["LotusPetalPickup"]  = "Lotus Petal",
	["LanternLitItem"]    = "Lantern",
	["KeyIron"]           = "Iron Key",
	["IronKeyForCrypt"]   = "Iron Key",
	["LotusHolder"]       = "Lotus Petal",
	["Multitool"]         = "Multitool",
	["RiftJar"]           = "Rift Jar",
	["AloeVera"]          = "Aloe Vera",
	["Donut"]             = "Donut",
	["Lotus"]             = "Lotus",
	["BoxingGloves"]      = "Boxing Gloves"
}

local CutsceneNames = {
    "Figure",
    "FigureEnd",
    "FigureHotelEnd",
    "FigureHotelFire",
    "SeekIntroFools",
    "SeekIntroHotel",
    "SeekIntroMines",
    "SeekIntroMines2",
    "SerewSeekDrain",
    "SewerSeekLower",
    "GrumbleNestEnd",
    "EyestalkIntro",
}

local Character
local Humanoid
local RootPart

local Collision
local CollisionClone
local CollisionPart
local CollisionPartClone

local Camera = workspace:FindFirstChild("Camera")

local RemotesFolder   = Services.ReplicatedStorage:FindFirstChild("RemotesFolder")
local LiveModifiers   = Services.ReplicatedStorage:FindFirstChild("LiveModifiers")
local FloorReplicated = Services.ReplicatedStorage:FindFirstChild("FloorReplicated")

local CurrentRooms    = Services.Workspace:FindFirstChild("CurrentRooms")

local Drops           = Services.Workspace:FindFirstChild("Drops")
local GameData        = Services.ReplicatedStorage:WaitForChild("GameData")
local Floor           = GameData:WaitForChild("Floor").Value
local LatestRoom      = GameData:WaitForChild("LatestRoom")
local FinishedLoadingRoom = GameData:FindFirstChild("FinishedLoadingRoom")
local RunService = game:GetService("RunService")

if FinishedLoadingRoom then
	FinishedLoadingRoom:Destroy()
end

local function GetHiddenContainer()
	if Functions.CheckCompatability({"gethui"}) then
		return Abysall.Environment.gethui()
	end
	return Services.CoreGui
end

local NotificationLibrary = {
	LiveNotifications = 0,
	Notifications = 1
}

local Container = Instance.new("ScreenGui")
Container.Name = Abysall.ESPLibrary:GenerateRandomString()
Container.Parent = GetHiddenContainer()
Container.DisplayOrder = 32767
Container.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

if not Library.Scheme then
	Library.Scheme = setmetatable({}, {
		__index = function(Self, Name)
			return Library[Name]
		end
	})
end

function NotificationLibrary:Notify(TitleText, Desc, Delay)
	task.spawn(function()
		local Notification = Instance.new("Frame")
		local Line = Instance.new("Frame")
		local Warning = Instance.new("ImageLabel")
		local UICorner = Instance.new("UICorner")
		local UICorner2 = Instance.new("UICorner")
		local Title = Instance.new("TextLabel")
		local Description = Instance.new("TextLabel")

		Notification.Name = "Notification"
		Notification.Parent = Container
		Notification.BackgroundColor3 = Library.Scheme.BackgroundColor
		Notification.BackgroundTransparency = 0.4
		Notification.BorderSizePixel = 0
		Notification.Position = UDim2.new(1, 5, 0, 60 + (60 * NotificationLibrary.LiveNotifications))
		Notification.Size = UDim2.new(0, 420, 0, 50)
		Notification:SetAttribute("ID", NotificationLibrary.Notifications)
		Notification:SetAttribute("CurrentPosition", Notification.Position)

		Line.Name = "Line"
		Line.Parent = Notification
		Line.BackgroundColor3 = Library.Scheme.AccentColor
		Line.BorderSizePixel = 0
		Line.Position = UDim2.new(0, 0, 1, -3)
		Line.Size = UDim2.new(0, 0, 0, 3)

		Warning.Name = "Warning"
		Warning.Parent = Notification
		Warning.BackgroundTransparency = 1
		Warning.Position = UDim2.new(0, 10, 0, 5)
		Warning.Size = UDim2.new(0, 40, 0, 40)
		Warning.Image = "rbxassetid://3944668821"
		Warning.ImageColor3 = Library.Scheme.AccentColor
		Warning.ScaleType = Enum.ScaleType.Fit

		UICorner.CornerRadius = UDim.new(0, 20)
		UICorner.Parent = Warning

		UICorner2.CornerRadius = UDim.new(0, 4)
		UICorner2.Parent = Notification

		Title.Name = "Title"
		Title.Parent = Notification
		Title.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		Title.BackgroundTransparency = 1
		Title.Position = UDim2.new(0, 60, 0.155, 0)
		Title.Size = UDim2.new(0, 205, 0, 15)
		Title.Text = TitleText or "..."
		Title.TextColor3 = Library.Scheme.FontColor
		Title.TextSize = 10
		Title.TextStrokeTransparency = 0.75
		Title.TextXAlignment = Enum.TextXAlignment.Left

		Description.Name = "Description"
		Description.Parent = Notification
		Description.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		Description.BackgroundTransparency = 1
		Description.Position = UDim2.new(0, 60, 0.483, 0)
		Description.Size = UDim2.new(0, 205, 0, 18)
		Description.Text = Desc or "..."
		Description.TextColor3 = Library.Scheme.FontColor
		Description.TextTransparency = 0.1
		Description.TextSize = 10
		Description.TextStrokeTransparency = 0.75
		Description.TextXAlignment = Enum.TextXAlignment.Left

		NotificationLibrary.LiveNotifications = NotificationLibrary.LiveNotifications + (1)
		NotificationLibrary.Notifications = NotificationLibrary.Notifications + (1)

		Services.TweenService:Create(
			Notification,
			TweenInfo.new(1, Enum.EasingStyle.Exponential),
			{ Position = UDim2.new(1, -370, 0, Notification.Position.Y.Offset) }
		):Play()

		task.wait(0.25)
		if typeof(Delay) == "Instance" then
			Delay.Destroying:Wait()
		else
			Services.TweenService:Create(
				Line,
				TweenInfo.new(Delay - 0.25, Enum.EasingStyle.Linear),
				{ Size = UDim2.new(0, 400, 0, 3) }
			):Play()
			task.wait(Delay - 0.25)
		end

		Notification:SetAttribute("Destroying", true)

		Services.TweenService:Create(
			Notification,
			TweenInfo.new(0.75, Enum.EasingStyle.Exponential, Enum.EasingDirection.In),
			{ Position = UDim2.new(1, 5, 0, Notification.Position.Y.Offset) }
		):Play()

		NotificationLibrary.LiveNotifications = NotificationLibrary.LiveNotifications - (1)

		local NotifId = Notification:GetAttribute("ID")
		local NotifY = Notification:GetAttribute("CurrentPosition").Y.Offset

		for _, Object in Container:GetChildren() do
			if Object.Name == "Notification"
				and Object:GetAttribute("ID")
				and Object:GetAttribute("ID") > NotifId
				and Object:GetAttribute("Destroying") ~= true
				and Object.Position.Y.Offset ~= 60
			then
				local NewY = Object:GetAttribute("CurrentPosition").Y.Offset - 60
				Object:SetAttribute("CurrentPosition", UDim2.new(1, -450, 0, NewY))
				Services.TweenService:Create(
					Object,
					TweenInfo.new(1, Enum.EasingStyle.Exponential, Enum.EasingDirection.InOut),
					{ Position = UDim2.new(1, -370, 0, NewY) }
				):Play()
			end
		end

		task.wait(0.75)
		Notification:Destroy()
	end)
end

Globals.DoorsNotify = function(NotifyOptions)
	local function PlaySound(Parent, SoundId, Volume)
		local Sound = Instance.new("Sound")
		Sound.SoundId = SoundId
		Sound.Volume = Volume or 1
		Sound.Parent = Parent
		task.spawn(function()
			task.wait(0.1)
			Sound:Play()
			Sound.Ended:Wait()
			Sound:Destroy()
		end)
	end

	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
	local UIContainer = PlayerGui:FindFirstChild("GlobalUI") or PlayerGui:FindFirstChild("MainUI")
	if not UIContainer then return end

	local AchievementsHolder = UIContainer:FindFirstChild("AchievementsHolder")
	if not AchievementsHolder then return end

	local Achievement = AchievementsHolder.Achievement:Clone()
	Achievement.Size = UDim2.new(0, 0, 0, 0)
	Achievement.Frame.Position = UDim2.new(1.1, 0, 0, 0)
	Achievement.Name = "LiveAchievement"
	Achievement.Visible = true

	Achievement.Frame.TextLabel.Text = NotifyOptions.Style or "NOTIFICATION"
	Achievement.Frame.Details.Title.Text = NotifyOptions.Title or "Sem Título"
	Achievement.Frame.Details.Desc.Text = NotifyOptions.Description or "Sem Descrição"
	Achievement.Frame.Details.Reason.Text = NotifyOptions.Reason or ""
	Achievement.Frame.ImageLabel.Image = (NotifyOptions.Image ~= "" and NotifyOptions.Image) or "rbxassetid://6023426923"

	local Color = NotifyOptions.Color or Color3.new(1, 1, 1)
	Achievement.Frame.TextLabel.TextColor3 = Color
	Achievement.Frame.UIStroke.Color = Color
	Achievement.Frame.Glow.ImageColor3 = Color
	Achievement.Parent = AchievementsHolder

	PlaySound(AchievementsHolder, "rbxassetid://10469938989", 1)

	task.spawn(function()
		Achievement:TweenSize(UDim2.new(1, 0, 0.2, 0), "In", "Quad", 0.8, true)
		task.wait(0.8)
		Achievement.Frame:TweenPosition(UDim2.new(0, 0, 0, 0), "Out", "Quad", 0.5, true)
		Services.TweenService:Create(
			Achievement.Frame.Glow,
			TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ ImageTransparency = 1 }
		):Play()

		if typeof(NotifyOptions.Time) == "Instance" then
			NotifyOptions.Time.Destroying:Wait()
		else
			task.wait(NotifyOptions.Time or 5)
		end

		Achievement.Frame:TweenPosition(UDim2.new(1.1, 0, 0, 0), "In", "Quad", 0.5, true)
		task.wait(0.5)
		Achievement:TweenSize(UDim2.new(1, 0, -0.1, 0), "InOut", "Quad", 0.5, true)
		task.wait(0.5)
		Achievement:Destroy()
	end)
end

Globals.STX = __STX
Functions.Notify = function(Settings)
	local HiddenContainer = GetHiddenContainer()

	if not Settings.Body then
		Settings.Body = "..."
	end

	if not Options.NotifyStyle or Options.NotifyStyle.Value == "Abysall" then
		local Sound = Instance.new("Sound", HiddenContainer)
		Sound.SoundId = "rbxassetid://8784885431"
		Sound.Volume = (Toggles.NotifyPlaySound and Toggles.NotifyPlaySound.Value and Options.NotifySoundVolume.Value) or (Toggles.NotifyPlaySound and 0 or 3)
		Sound.PlayOnRemove = true
		Sound:Destroy()
		NotificationLibrary:Notify(Settings.Title, Settings.Body, Settings.Time or 5)
	elseif Options.NotifyStyle.Value == "Doors" then
		local IsEntity = false
		local EntityName = ""
		for Index, Object in pairs(Entities) do
			if Object.NotifyMessage.Title == Settings.Title or Object.NotifyMessage.Body == Settings.Body then
				IsEntity = true
				EntityName = Index
			end
		end
		Globals.DoorsNotify({
			Title = "BCNK",
			Description = Settings.Title,
			Reason = Settings.Body,
			Style = IsEntity and "WARNING" or "NOTIFICATION",
			Color = IsEntity and Color3.fromRGB(255, 0, 0) or Color3.fromRGB(255, 222, 189),
			Image = Settings.Image,
			Time = Settings.Time
		})
	elseif Options.NotifyStyle.Value == "STX" then
		local Sound = Instance.new("Sound", HiddenContainer)
		Sound.SoundId = "rbxassetid://4590657391"
		Sound.Volume = (Toggles.NotifyPlaySound and Toggles.NotifyPlaySound.Value and Options.NotifySoundVolume.Value) or (Toggles.NotifyPlaySound and 0 or 3)
		Sound.PlayOnRemove = true
		Sound:Destroy()

		if Settings.Image then
			Globals.STX:Notify(
				{Title = "BCNK", Description = Settings.Title .. "\n" .. Settings.Body},
				{OutlineColor = Library.Scheme.AccentColor,Time = Settings.Time or 5, Type = "image"},
				{Image = Settings.Image, ImageColor = Color3.fromRGB(255, 255, 255)}
			)
		else
			Globals.STX:Notify(
				{Title = "BCNK", Description = Settings.Title .. "\n" .. Settings.Body},
				{OutlineColor = Library.Scheme.AccentColor,Time = Settings.Time or 5, Type = "default"}
			)
		end
	else
		local Sound = Instance.new("Sound", HiddenContainer)
		Sound.SoundId = "rbxassetid://4590662766"
		Sound.Volume = (Toggles.NotifyPlaySound and Toggles.NotifyPlaySound.Value and Options.NotifySoundVolume.Value) or (Toggles.NotifyPlaySound and 0 or 3)
		Sound.PlayOnRemove = true
		Sound:Destroy()
		Library:OldNotify({ Title = Settings.Title, Description = Settings.Body, Time = Settings.Time })
	end
end

Functions.Caption = function(Text, PlaySound)
	if typeof(PlaySound) ~= "boolean" then
		PlaySound = true
	end
	local CaptionValue = Instance.new("NumberValue")
	local Caption = Globals.MainUI:WaitForChild("MainFrame"):WaitForChild("Caption"):Clone()
	local CaptionSound = Globals.MainUI:WaitForChild("Initiator"):WaitForChild("Main_Game"):WaitForChild("Reminder"):WaitForChild("Caption")
	local CaptionSoundClone = CaptionSound:Clone()
	CaptionSoundClone.Parent = CaptionSound.Parent
	CaptionSoundClone.Volume = 0.1

	Caption.Destroying:Connect(function()
		CaptionValue:Destroy()
	end)

	for _, Child in Globals.MainUI:GetChildren() do
		if Child.Name == "LiveCaption" then
			Child:Destroy()
		end
	end

	Caption.Parent = Globals.MainUI
	Caption.Visible = true
	Caption.Name = "LiveCaption"
	Caption.Text = Text

	if PlaySound then
		CaptionSoundClone:Play()
	end

	Services.Debris:AddItem(CaptionSoundClone, 5)

	local HolderTween = Services.TweenService:Create(CaptionValue, TweenInfo.new(3), { Value = 100 })
	HolderTween:Play()
	HolderTween.Completed:Connect(function()
		CaptionValue:Destroy()
		Services.TweenService:Create(Caption, TweenInfo.new(4, Enum.EasingStyle.Linear), { TextTransparency = 1 }):Play()
		Services.TweenService:Create(Caption, TweenInfo.new(4, Enum.EasingStyle.Linear), { TextStrokeTransparency = 1 }):Play()
	end)
end

Functions.GetHasteTime = function()
	local TimeRemaining = FloorReplicated.DigitalTimer.Value
	local Minutes = math.floor(TimeRemaining / 60)
	local Seconds = TimeRemaining - (Minutes * 60)
	local MinutesText = Minutes < 10 and ("0" .. tostring(Minutes)) or tostring(Minutes)
	local SecondsText = Seconds < 10 and ("0" .. tostring(Seconds)) or tostring(Seconds)
	return MinutesText .. ":" .. SecondsText
end

Library.OldNotify = Library.Notify
Library.Notify = function(Data, Body, Time)
	Functions.Notify({ Title = Body, Time = Time or 5 })
end

if not LocalPlayer.Character or not CurrentRooms:FindFirstChildOfClass("Model") then
	Functions.Notify({ Title = "等游戏加载..." })
	while not LocalPlayer.Character or not CurrentRooms:FindFirstChildOfClass("Model") do
		task.wait()
	end
	task.wait(4)
end

if not RemotesFolder then
	if Services.ReplicatedStorage:FindFirstChild("EntityInfo") then
		RemotesFolder = Services.ReplicatedStorage:FindFirstChild("EntityInfo")
	elseif Services.ReplicatedStorage:FindFirstChild("Bricks") then
		RemotesFolder = Services.ReplicatedStorage:FindFirstChild("Bricks")
	end
end

if Floor == "Hotel" and RemotesFolder.Name == "Bricks" then
	Floor = "OldHotel"
end

if not LiveModifiers then
	LiveModifiers = Instance.new("Folder")
end

if not FloorReplicated then
	FloorReplicated = Instance.new("Folder")
end

local FakeEvents = {
	Screech = Instance.new("RemoteEvent"),
	Shade   = Instance.new("RemoteEvent"),
	A90     = Instance.new("RemoteEvent"),
	Surge   = Instance.new("RemoteEvent"),
}

FakeEvents.Screech.Name  = "Screech"
FakeEvents.Shade.Name    = "ShadeResult"
FakeEvents.A90.Name      = "A90"
FakeEvents.Surge.Name    = "SurgeRemote"

FakeEvents.Screech_Real = RemotesFolder:WaitForChild("Screech")
FakeEvents.Shade_Real   = RemotesFolder:WaitForChild("ShadeResult")
FakeEvents.A90_Real     = RemotesFolder:FindFirstChild("A90")
FakeEvents.Surge_Real   = RemotesFolder:FindFirstChild("SurgeRemote")

if RemotesFolder:FindFirstChild("FootstepRemoteThatWeNeed") then
    local RealRemote = RemotesFolder:FindFirstChild("FootstepRemoteThatWeNeed")
    RealRemote:Destroy()

    local FakeRemote = Instance.new("RemoteEvent", RemotesFolder)
    FakeRemote.Name = "FootstepRemoteThatWeNeed"
end

Globals.FogInstances = {}
Globals.OldFog = Services.Lighting.FogEnd

for _, Object in Services.Lighting:GetChildren() do
	if Object:IsA("Atmosphere") then
		Object:SetAttribute("Density_Old", Object.Density)

		local AtmoConnection = Object:GetPropertyChangedSignal("Density"):Connect(function()
			if Object.Density ~= 0 then
				Object:SetAttribute("Density_Old", Object.Density)
			end
			if Toggles.RemoveCameraFog.Value then
				Object.Density = 0
			end
		end)

		Object.Destroying:Once(function()
			AtmoConnection:Disconnect()
		end)

		table.insert(Connections, AtmoConnection)
		table.insert(Globals.FogInstances, Object)
	end
end

Globals.SeekNodesFolder = Instance.new("Folder", Services.Workspace)
Globals.SeekNodesFolder.Name = Abysall.ESPLibrary:GenerateRandomString()

Globals.RoomsNodesFolder = Instance.new("Folder", Services.Workspace)
Globals.RoomsNodesFolder.Name = Abysall.ESPLibrary:GenerateRandomString()

Functions.SendChat = function(Message)
	local Folder = Services.ReplicatedStorage:FindFirstChild("DefaultChatSystemEvents") or Instance.new("Folder")
	local Event = Folder:FindFirstChild("SayMessageRequest") or Instance.new("RemoteEvent")
	Event:FireServer(Message, "All")
	local Channel = (Services.TextChatService:FindFirstChild("TextChannels") and Services.TextChatService.TextChannels:FindFirstChild("RBXGeneral")) or Instance.new("TextChannel")
	Channel:SendAsync(Message)
end

Functions.IsCrouching = function()
	if Floor == "Fools" or Floor == "OldHotel" then
		return Character:GetAttribute("Crouching")
	end
	return CollisionPart.CollisionGroup == "PlayerCrouching"
end

Functions.GetInjuriesSpeed = function()
	return 0.075 * (Humanoid.MaxHealth - Humanoid.Health)
end

Functions.GetCurrentSpeed = function()
	local Speed = 15
	Speed = Speed + (Character:GetAttribute("SpeedBoost") or 0)
	Speed = Speed + (Character:GetAttribute("SpeedBoostBehind") or 0)
	Speed = Speed + (Character:GetAttribute("SpeedBoostExtra") or 0)
	Speed = Speed + ((Floor == "Party" and 10 or 0))
	Speed = Speed + ((LiveModifiers:FindFirstChild("PlayerFast") and 3 or 0))
	Speed = Speed + ((LiveModifiers:FindFirstChild("PlayerFaster") and 6 or 0))
	Speed = Speed + ((LiveModifiers:FindFirstChild("PlayerFastest") and 20 or 0))
	Speed = Speed - ((LiveModifiers:FindFirstChild("PlayerSlow") and 3 or 0))
	Speed = Speed - ((LiveModifiers:FindFirstChild("PlayerSlowHealth") and Functions.GetInjuriesSpeed() or 0))
	if Functions.IsCrouching() then
		if LiveModifiers:FindFirstChild("PlayerCrouchSlow") then
			Speed = Speed - (8)
		elseif LiveModifiers:FindFirstChild("PlayerSlow") then
			Speed = Speed - (8)
		else
			Speed = Speed - (5)
		end
	end
	return Speed
end

Functions.GetMousePosition = function()
	if Library.IsMobile then
		return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
	end
	local MouseLocation = Services.UserInputService:GetMouseLocation()
	return Vector2.new(MouseLocation.X, MouseLocation.Y)
end

Functions.FormatOxygen = function(Oxygen)
	return "氧气: " .. (math.floor(Oxygen * 10) / 10) .. "%"
end

Functions.IsHidePersistent = function()
	return Floor == "Mines"
		or Floor == "Ripple"
		or Floor == "Party"
		or LiveModifiers:FindFirstChild("HideLevel2") ~= nil
end

Functions.GetPlayerFromMouse = function(TargetPart, MaxDistance)
	local Closest
	local ClosestDistance = math.huge

	for _, Player in Services.Players:GetPlayers() do
		local Char = Player.Character
		if Char then
			local Target = Char:FindFirstChild(TargetPart)
			if Target then
				local Result = Camera:WorldToViewportPoint(Target.Position)
				local ScreenPos = Vector2.new(Result.X, Result.Y)
				local Distance = (Functions.GetMousePosition() - ScreenPos).Magnitude
				if Player.Name ~= LocalPlayer.Name and Distance < ClosestDistance and Distance < MaxDistance then
					Closest = Target
					ClosestDistance = Distance
				end
			end
		end
	end
	return Closest
end

local EntityDistances = {
	["RushMoving"]    = 85,
	["Scribbles"]	  = 100,
	["BashMoving"]    = 150,
	["DronesStampede"] = 100,
	["AmbushMoving"]  = 150,
	["A60"]           = 125,
	["A120"]          = 85,
	["GlitchRush"]    = 90,
	["GlitchAmbush"]  = 175,
	["BackdoorRush"]  = 85,
	["CustomEntity"]  = 85,
}

Functions.GetNearestEntity = function(CheckDisabled, List, UseRaycasting)
	local Nearest = { Distance = math.huge, Object = nil }

	for _, Entity in Objects.Entities do
		if not Entity or not Entity:IsA("Model") or not Entity:IsDescendantOf(Services.Workspace) then continue end
		if not EntityDistances[Entity.Name] or not Entity.PrimaryPart then continue end

		local EntityData = Entities[Entity.Name]
		if not EntityData then continue end
		if List and List[EntityData.Alias] then continue end

		local Distance = LocalPlayer:DistanceFromCharacter(Entity.PrimaryPart.Position)
		if Distance < EntityDistances[Entity.Name] and Distance < Nearest.Distance then
			if not CheckDisabled or Entity:GetAttribute("Inactive") ~= true then
				Nearest.Distance = Distance
				Nearest.Object = Entity
			end
		end
	end
	return Nearest.Object
end

Functions.GetNearestFigure = function()
	local Nearest = { Distance = math.huge, Object = nil }
	local FigureNames = { FigureRig = true, FigureRagdoll = true, Figure = true }

	for _, Object in Objects.Entities do
		if Object:IsA("Model") and Object.PrimaryPart and FigureNames[Object.Name] then
			local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
			if Distance < Nearest.Distance and Distance < 25 then
				Nearest.Distance = Distance
				Nearest.Object = Object
			end
		end
	end
	return Nearest.Object
end

Functions.GetNearestHidingSpot = function()
	local Nearest = { Distance = math.huge, Object = nil }
	local LastHideSpot = Character:FindFirstChild("LastHideSpot")

	local function IsHidingSpotName(Name)
		if typeof(Name) ~= "string" then return false end
		return string.find(string.lower(Name), "hidingspot") or string.find(string.lower(Name), "hiding_spot")
	end

	local function GetHidePrompt(Object)
	if not Object then return nil end

	local Prompt = Object:FindFirstChild("HidePrompt") or Object:FindFirstChild("HidingPrompt")
	if Prompt then return Prompt end

	for _, Child in Object:GetDescendants() do
		if (Child:IsA("ProximityPrompt") or Child:IsA("InteractPrompt"))
			and (Child.Name == "HidePrompt" or Child.Name == "HidingPrompt" or IsHidingSpotName(Child.Name))
		then
			return Child
		end
	end

	if IsHidingSpotName(Object.Name) or IsHidingSpotName(Object.Parent and Object.Parent.Name) then
		return Object:FindFirstChild("HidePrompt") or Object:FindFirstChild("HidingPrompt")
	end

	return nil
	end

	local function TryObject(Object)
		if not Object or not Object:IsDescendantOf(Services.Workspace) then return end
		if not Object.PrimaryPart and not Object:FindFirstChildOfClass("BasePart") then return end
		local Prompt = GetHidePrompt(Object)
		if not Prompt then return end
		local PrimaryPart = Object.PrimaryPart or Object:FindFirstChildOfClass("BasePart")
		if not PrimaryPart then return end
		local Distance = LocalPlayer:DistanceFromCharacter(PrimaryPart.Position)
		if Distance < Prompt.MaxActivationDistance and Distance < Nearest.Distance then
			local Persistent = Functions.IsHidePersistent()
			if not Persistent or (LastHideSpot and LastHideSpot.Value ~= Object) or not LastHideSpot then
				Nearest.Distance = Distance
				Nearest.Object = Object
			end
		end
	end

	for _, Object in Objects.HidingSpots do
		TryObject(Object)
	end

	return Nearest.Object
end

Functions.GetNearestTurnNode = function()
	local Nearest = { Distance = math.huge, Object = nil }

	for _, Node in Objects.SeekNodes do
		local Distance = LocalPlayer:DistanceFromCharacter(Node.Position)
		if Distance < Options.AutoSteerMinecartTurnDistance.Value and Distance < Nearest.Distance then
			Nearest.Distance = Distance
			Nearest.Object = Node
		end
	end
	return Nearest.Object
end

Functions.GetNearestDuckBoard = function()
	local Nearest = { Distance = math.huge, Object = nil }

	for _, Board in Objects.SeekDuckBoards do
		if Board.PrimaryPart then
			local Distance = LocalPlayer:DistanceFromCharacter(Board.PrimaryPart.Position)
			if Distance < Options.AutoSteerMinecartDuckDistance.Value and Distance < Nearest.Distance then
				Nearest.Distance = Distance
				Nearest.Object = Board
			end
		end
	end
	return Nearest.Object
end

Functions.GetCurrentAnchor = function()
	local AnchorCode = Globals.MainUI.AnchorHintFrame.AnchorCode.Text
	for _, Anchor in Objects.Objectives do
		if Anchor.Name == "MinesAnchor" and Anchor:FindFirstChild("Sign") then
			if Anchor.Sign.TextLabel.Text == AnchorCode then
				return Anchor
			end
		end
	end
end

Functions.GetMinecart = function()
	return Camera:FindFirstChild("MinecartRig") ~= nil
end

Functions.HasItem = function(Name, OnlyCharacter)
	if not OnlyCharacter and LocalPlayer.Backpack:FindFirstChild(Name) then
		return LocalPlayer.Backpack:FindFirstChild(Name)
	elseif Character:FindFirstChild(Name) then
		return Character:FindFirstChild(Name)
	end
end

Functions.GetFlyVelocity = function()
	if Humanoid.MoveDirection == Vector3.zero then
		return Humanoid.MoveDirection
	end
	local LookFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
	local FlatFrame = CFrame.new(Camera.CFrame.Position, Camera.CFrame.Position + LookFlat)
	local Velocity = (Camera.CFrame * CFrame.new(FlatFrame:VectorToObjectSpace(Humanoid.MoveDirection))).Position - Camera.CFrame.Position
	if Velocity == Vector3.zero then
		return Velocity
	end
	return Velocity.Unit
end

Globals.PromptContainer = Instance.new("Folder")
Globals.PromptContainer.Name = "PromptContainer"
Globals.PromptContainer.Parent = GetHiddenContainer()

local ESPBlacklist = {}

local ESPLabelCN = {
	["Moonlight Door"] = "月光门", ["Vending Machine"] = "贩卖机", ["Water Cooler"] = "饮水机",
	["Large Printer"] = "打印机", ["Trashcan"] = "垃圾桶", ["Coin Roll"] = "金币", ["Terminal"] = "终端",
	["Ladder"] = "梯子", ["Door Key"] = "门钥匙", ["Electrical Key"] = "电器间钥匙",
	["Generator"] = "发电机", ["Generator Fuse"] = "发电机保险丝", ["Hint Book"] = "书",
	["Fuse Breaker"] = "保险丝拉杆", ["Hint Paper"] = "密码纸", ["Package Deposit"] = "包裹投递口",
	["Present"] = "礼物", ["Gate Lever"] = "闸门拉杆", ["Gate Button"] = "闸门按钮",
	["Water Pump"] = "水泵", ["Vine Lever"] = "藤蔓拉杆", ["Scrapper"] = "粉碎机",
	["Cellar"] = "地窖", ["Fih Tank"] = "Fih 鱼缸", ["Fish Tank"] = "鱼缸", ["Garage Door"] = "车库门",
	["Fire Alarm"] = "警报器", ["Shopping Cart"] = "购物车", ["Mirror"] = "镜子", ["Candy Magic"] = "糖果",
	["Closet"] = "衣柜", ["Locker"] = "储物柜", ["Bed"] = "床", ["Double Bed"] = "双人床",
	["Vent"] = "通风管道", ["Dumpster"] = "垃圾箱", ["Hiding Spot"] = "躲藏点", ["Hiding_Spot"] = "躲藏点",
	["Chest"] = "箱子", ["Locked Chest"] = "上锁的箱子", ["Toolbox"] = "工具箱", ["Locked Toolbox"] = "上锁的工具箱",
	["Vine Chest"] = "藤蔓箱子", ["Toolshed"] = "工具棚", ["Locked Item Locker"] = "上锁物品柜", ["Mouse"] = "老鼠洞",
	["Stardust Pile"] = "星尘", ["Gloombat Eggs"] = "Gloombat 蛋", ["Mandrake Hole"] = "曼德拉草洞",
	["Custom Entity"] = "自定义实体",
	["Hat"] = "帽子", ["Screw"] = "螺丝", ["Jewerly Key"] = "珠宝钥匙", ["Lunch Box"] = "午餐盒",
	["Haybale"] = "干草堆", ["Wizard Hat"] = "巫师帽", ["Candy Basket"] = "糖果篮", ["Broken Headstone"] = "破碎墓碑",
	["Giant Gummyworm"] = "巨型软糖虫", ["Crate of Chocolate"] = "巧克力箱", ["Candy Bucket"] = "糖果桶",
	["Large Candy Bag"] = "大糖果袋", ["Small Cauldron"] = "小坩埚", ["Scanner"] = "扫描仪", ["Drive"] = "硬盘",
	["Lamp"] = "台灯", ["18+ Bottles"] = "空酒瓶", ["Gween Soda Pack"] = "Gween 汽水包", ["Broken Monitor"] = "坏显示器",
	["Jerry Can"] = "油桶", ["Sally Toy"] = "Sally 玩具", ["Honey Pot"] = "蜂蜜罐", ["Fih Food"] = "Fih 食物",
	["CD Disc"] = "CD 光盘", ["Pizza"] = "披萨", ["Paper Plane"] = "纸飞机", ["Lighter"] = "打火机",
	["Flashlight"] = "手电筒", ["Lockpicks"] = "开锁器", ["Vitamins"] = "维生素", ["Bandage"] = "绷带",
	["Starlight Vial"] = "星光安瓿", ["Starlight Bottle"] = "星光瓶", ["Starlight Barrel"] = "星光桶",
	["Gummy Flashlight"] = "手电", ["Straplight"] = "绑带灯", ["Spotlight"] = "探照灯", ["Battery"] = "电池",
	["Candle"] = "蜡烛", ["Crucifix"] = "十字架", ["Glowstick"] = "荧光棒", ["Skeleton Key"] = "骷髅钥匙",
	["Candy"] = "糖果", ["Mini Shield Potion"] = "星光剂", ["Big Shield Potion"] = "星光桶",
	["Bandage Pack"] = "绷带包", ["Battery Pack"] = "电池包", ["Moonlight Candle"] = "月光蜡烛",
	["Laser Pointer"] = "激光笔", ["Holy Hand Grenade"] = "圣手榴弹", ["Shears"] = "剪刀", ["Smoothie"] = "冰沙",
	["Cheese"] = "奶酪", ["Bread"] = "面包", ["Alarm Clock"] = "闹钟", ["Moonlight Smoothie"] = "月光冰沙",
	["Gween Soda"] = "Gween 汽水", ["Glitch Fragment"] = "故障碎片", ["Tablet"] = "平板", ["Bomb"] = "炸弹",
	["Knockbomb"] = "震门炸弹", ["Nanner"] = "香蕉", ["Big Bomb"] = "大炸弹", ["Hiding Box"] = "伪装盒",
	["Golden Gun"] = "黄金枪", ["Stop Sign"] = "路障牌", ["Tip Jar"] = "小费罐", ["Lantern"] = "提灯",
	["Iron Key"] = "铁钥匙", ["Lotus Petal"] = "莲花瓣", ["Compass"] = "指南针", ["Multitool"] = "多功能工具",
	["Rift Jar"] = "裂隙罐", ["Aloe Vera"] = "芦荟", ["Donut"] = "甜甜圈", ["Lotus"] = "莲花",
	["Boxing Gloves"] = "拳击手套", ["Green Herb"] = "草药",
}

Functions.TranslateESPLabel = function(Text)
	if typeof(Text) ~= "string" then
		return Text
	end

	if ESPLabelCN[Text] then
		return ESPLabelCN[Text]
	end

	local DoorNumber = Text:match("^Door (%d+)$")
	if DoorNumber then
		return "门 " .. DoorNumber
	end

	if Text:match("^Gold Pile %[") then
		return Text:gsub("^Gold Pile %[", "金币 [")
	end
	if Text:match("^Anchor %[") then
		return Text:gsub("^Anchor %[", "锚点 [")
	end
	if Text:match("^Time Lever %[") then
		return Text:gsub("^Time Lever %[", "时间拉杆 [")
	end
	if Text:match("^Deposit %(") then
		return Text:gsub("^Deposit %(", "投递口 (")
	end
	if Text:match("^Correct Box %(") then
		return Text:gsub("^Correct Box %(", "正确的箱子 (")
	end

	return Text
end

Functions.FindNextClosedDoor = function(StartRoomOverride)
	local LiveRooms = workspace:FindFirstChild("CurrentRooms")
	if not LiveRooms then
		return nil, nil
	end

	local StartRoom = tonumber(StartRoomOverride)
		or tonumber(LatestRoom.Value)
		or tonumber(LocalPlayer:GetAttribute("CurrentRoom"))
		or 0

	local BestDoor, BestNumber = nil, math.huge

	for _, Room in ipairs(LiveRooms:GetChildren()) do
		local RoomNum = tonumber(Room.Name)
		if RoomNum and RoomNum >= StartRoom and RoomNum < BestNumber then
			local Door = Room:FindFirstChild("Door")
			if Door and Door:IsA("Model") then
				local OpenAttr = Door:GetAttribute("Open")
				local OpenedAttr = Door:GetAttribute("Opened")
				if (OpenAttr == false or OpenAttr == nil) and OpenedAttr ~= true then
					BestNumber = RoomNum
					BestDoor = Door
				end
			end
		end
	end

	return BestDoor, BestNumber
end

Functions.OpenDoorAndWait = function(Door, Timeout)
	if not Door then
		return false
	end

	Timeout = Timeout or 12

	local Char = LocalPlayer.Character
	if Char then
		pcall(function()
			Char:PivotTo(Door:GetPivot())
		end)
	end

	local StartTime = tick()

	while tick() - StartTime < Timeout do
		if not Door.Parent then
			return true
		end

		if Door:GetAttribute("Opened") == true or Door:GetAttribute("Open") == true then
			return true
		end

		local ClientOpen = Door:FindFirstChild("ClientOpen")
		if ClientOpen then
			pcall(function() ClientOpen:FireServer() end)
			pcall(function() ClientOpen:Fire() end)
		end

		task.wait(0.08)
	end

	return Door:GetAttribute("Opened") == true or Door:GetAttribute("Open") == true
end

Functions.AddESP = function(ESPOptions, RoomBased)
	local Object = ESPOptions.Object

	ESPOptions.Text = Functions.TranslateESPLabel(ESPOptions.Text)

	if table.find(ESPBlacklist, Object) then
		return
	end

	if RoomBased then
		local CurrentRoom = tonumber(LocalPlayer:GetAttribute("CurrentRoom"))
		local ObjectRoom = tonumber(Object:GetAttribute("ParentRoom"))

		if ObjectRoom == CurrentRoom or (table.find(Objects.Doors, Object) and ObjectRoom == CurrentRoom + 1) then
			Abysall.ESPLibrary:AddESP(ESPOptions)
		end

		local RoomConnection = LocalPlayer:GetAttributeChangedSignal("CurrentRoom"):Connect(function()
			if Abysall.ESPLibrary.ColorTable[Object] then
				ESPOptions.Color = Abysall.ESPLibrary.ColorTable[Object]
			end

			local NewCurrentRoom = tonumber(LocalPlayer:GetAttribute("CurrentRoom"))
			local ObjRoom = tonumber(Object:GetAttribute("ParentRoom"))

			if ObjRoom == NewCurrentRoom or (table.find(Objects.Doors, Object) and ObjRoom == NewCurrentRoom + 1) then
				Abysall.ESPLibrary:AddESP(ESPOptions)
			else
				Abysall.ESPLibrary:RemoveESP(Object)
			end
		end)

		table.insert(Connections, RoomConnection)
		ESPConnections[Object] = RoomConnection

		Object.Destroying:Once(function()
			RoomConnection:Disconnect()
			if Abysall then
				Abysall.ESPLibrary:RemoveESP(Object)
			end
			local Pos = table.find(Connections, RoomConnection)
			if Pos then table.remove(Connections, Pos) end
		end)
	else
		Abysall.ESPLibrary:AddESP(ESPOptions)
	end
end

Functions.RemoveESP = function(Object)
	local Conn = ESPConnections[Object]
	if Conn then
		Conn:Disconnect()
		ESPConnections[Object] = nil
		local Pos = table.find(Connections, Conn)
		if Pos then table.remove(Connections, Pos) end
	end
	Abysall.ESPLibrary:RemoveESP(Object)
end

Functions.BlacklistESP = function(Object)
	table.insert(ESPBlacklist, Object)
end

Functions.GetDoorNumber = function(Object)
	local DoorNumber = tonumber(Object.Parent.Name) or tonumber(Object.Parent.Parent.Name)
	if DoorNumber then
		DoorNumber = DoorNumber + 1
	end
	if Floor == "Mines" then
		DoorNumber = DoorNumber + 100
	end
	if Floor == "Backdoor" then
		DoorNumber = DoorNumber - 50
	end

	return tostring(DoorNumber)
end

Functions.GetLibraryCode = function()
	local Paper = Character:FindFirstChild("LibraryHintPaper")
		or Character:FindFirstChild("LibraryHintPaperHard")
		or LocalPlayer.Backpack:FindFirstChild("LibraryHintPaper")
		or LocalPlayer.Backpack:FindFirstChild("LibraryHintPaperHard")

	if Paper and Paper:FindFirstChild("UI") then
		local Code = {}
		local CodeLength = Floor == "Fools" and 10 or 5
		for I = 1, CodeLength do Code[I] = "_" end

		local HintChildren = LocalPlayer.PlayerGui.PermUI.Hints:GetChildren()
		local UIChildren = Paper.UI:GetChildren()

		for _, Hint in HintChildren do
			for _, UIChild in UIChildren do
				if Hint:IsA("ImageLabel") and UIChild:IsA("ImageLabel")
					and Hint.ImageRectOffset == UIChild.ImageRectOffset
					and Code[tonumber(UIChild.Name)]
				then
					Code[tonumber(UIChild.Name)] = Hint.TextLabel.Text
				end
			end
		end
		return table.concat(Code)
	end
	return Floor == "Fools" and "__________" or "_____"
end

Globals.UsedRandomCodes = {}
Functions.GetRandomCode = function()
    local CodeTemplate = Functions.GetLibraryCode()
    if not CodeTemplate then
        return nil
    end

    local NewCode
    local Tries = 0
    repeat
        NewCode = CodeTemplate:gsub("_", function()
            return tostring(math.random(0, 9))
        end)
        Tries = Tries + 1
    until not Globals.UsedRandomCodes[NewCode] or Tries >= 10

    Globals.UsedRandomCodes[NewCode] = true
    return NewCode
end

local Window = Library:CreateWindow({
	Title = "BCNK",
	Footer = "DooRs",
	NotifySide = "Right",
	ShowCustomCursor = false,
	AutoShow = true,
	Center = true,
	TabPadding = 3,
	MenuFadeTime = 0,
	CornerRadius = 6,
})



Abysall.Interface.ApplyInfoTab(Window)

local Tabs = {
	General = Window:AddTab("通用", "house"),
	Exploits = Window:AddTab("漏洞", "shield"),
	Visuals = Window:AddTab("视觉", "eye"),
	Floors = Window:AddTab("楼层", "earth"),
	Archives = Window:AddTab("档案馆", "rbxassetid://104508835882225"),
	Stairwell = Window:AddTab("楼梯间", "rbxassetid://80017304328364"),
	Halloween = Window:AddTab("万圣节", "rbxassetid://101034055693026"),
	Utility = Window:AddTab("其它", "rbxassetid://80017304328364"),
}

Groupboxes.General_Character = Tabs.General:AddLeftGroupbox("角色")
Groupboxes.General_Character:AddSlider("SpeedBoostSlider", {
	Text = "移动速度", Min = 0, Max = 100, Default = 0, Rounding = 0, Compact = true
})
Groupboxes.General_Character:AddToggle("SpeedBoostToggle", {
	Text = "启用移速", Default = false, Tooltip = "自定义移速"
})
Groupboxes.General_Character:AddToggle("FlyToggle", {
	Text = "启用飞行", Default = false, Tooltip = "允许你自由飞行"
})
Toggles.FlyToggle:AddKeyPicker("FlyKeybind", {
	Text = "飞行", Default = "F", Mode = "Toggle", SyncToggleState = true
})
Groupboxes.General_Character:AddSlider("FlySpeed", {
	Text = "飞行速度", Min = 0, Max = 115, Default = 20, Rounding = 0, Compact = true
})
Groupboxes.General_Character:AddDivider()
Groupboxes.General_Character:AddToggle("NoclipToggle", {
	Text = "穿墙", Default = false, Tooltip = "允许你穿过实体物体"
})
Groupboxes.General_Character:AddToggle("RemoveClosetDelay", {
	Text = "移除衣柜退出延迟", Default = false,
	Tooltip = "移除出柜延迟"
})
Groupboxes.General_Character:AddToggle("RemoveAcceleration", {
	Text = "防滑", Default = false, Tooltip = "防止移动时产生惯性"
})

local CustomPhysics

Options.SpeedBoostSlider:OnChanged(function(Value)
	if RemotesFolder:FindFirstChild("Crouch") then
		RemotesFolder.Crouch:FireServer(Value and true or Functions.IsCrouching(), true)
	end
end)

Toggles.NoclipToggle:AddKeyPicker("NoclipKeybind", {
	Text = "穿墙", Default = "N", Mode = "Toggle", SyncToggleState = true
})
Toggles.RemoveAcceleration:OnChanged(function(Value)
	for Index, Old in PartProperties do
		Index.CustomPhysicalProperties = Value and CustomPhysics or Old
	end
end)

Groupboxes.General_Character:AddDivider()
Groupboxes.General_Character:AddToggle("EnableCharacterJump", {
	Text = "启用跳跃", Default = false, Tooltip = "允许你跳跃"
})
Groupboxes.General_Character:AddToggle("EnableCharacterSlide", {
	Text = "启用滑行", Default = false, Tooltip = "允许你滑行"
})
Groupboxes.General_Character:AddToggle("InfiniteJumps", {
	Text = "启用跳跃", Default = false, Tooltip = "允许你在空中连续跳跃"
})

local OldJump = false
local OldSlide = false

Toggles.SpeedBoostToggle:OnChanged(function(Value)
	if Humanoid then
		Humanoid.WalkSpeed = Functions.GetCurrentSpeed() + (Value and Options.SpeedBoostSlider.Value or 0)
	end
end)
Toggles.EnableCharacterJump:OnChanged(function(Value)
	if Character then
		Character:SetAttribute("CanJump", Value and true or OldJump)
	end
end)
Toggles.EnableCharacterSlide:OnChanged(function(Value)
	if Character then
		Character:SetAttribute("CanSlide", Value and true or OldSlide)
	end
end)

Groupboxes.General_Self = Tabs.General:AddLeftGroupbox("自身")
Groupboxes.General_Self:AddToggle("DoorReachToggle", {
	Text = "开门距离", Default = false, Tooltip = "允许你在远距离开门"
})
Groupboxes.General_Self:AddToggle("DisableIdleKick", {
	Text = "反挂机", Default = false, Tooltip = "防止挂机 20 分钟被踢出"
})
Toggles.DisableIdleKick:OnChanged(function(Value)
	if Functions.CheckCompatability({"getconnections"}) then
		for _, Conn in Abysall.Environment.getconnections(LocalPlayer.Idled) do
			if Value then Conn:Disable() else Conn:Enable() end
		end
	end
end)
LocalPlayer.Idled:Connect(function()
	if Toggles.DisableIdleKick.Value then
		Services.VirtualUser:CaptureController()
		Services.VirtualUser:ClickButton2(Vector2.new())
	end
end)

Groupboxes.General_Self:AddDivider()
Groupboxes.General_Self:AddSlider("PromptReachSlider", {
	Text = "交互距离", Min = 1, Max = 2, Default = 1, Rounding = 1, Compact = true
})
Groupboxes.General_Self:AddToggle("InstantPrompts", {
	Text = "立即交互", Default = false, Tooltip = "所有交互 instantly 触发"
})
Groupboxes.General_Self:AddToggle("PromptClip", {
	Text = "穿墙交互", Default = false, Tooltip = "允许你隔墙触发交互"
})

Options.PromptReachSlider:OnChanged(function(Value)
	for _, Prompt in Objects.Prompts do
		Prompt.MaxActivationDistance = Prompt:GetAttribute("MaxActivationDistance_Old") * Value
	end
end)
Toggles.InstantPrompts:OnChanged(function(Value)
	for _, Prompt in Objects.Prompts do
		Prompt.HoldDuration = Value and 0 or Prompt:GetAttribute("HoldDuration_Old")
	end
end)
Toggles.PromptClip:OnChanged(function(Value)
	for _, Prompt in Objects.Prompts do
		Prompt.RequiresLineOfSight = Value and false or Prompt:GetAttribute("RequiresLineOfSight_Old")
	end
end)

Groupboxes.Self_Automation = Tabs.General:AddRightGroupbox("自动化")
Groupboxes.Self_Automation:AddToggle("AutoBreakerBox", {
	Text = "自动解点箱", Default = false, Tooltip = "自动解电箱"
})
Groupboxes.Self_Automation:AddToggle("AutoSolveAnchors", {
	Text = "自动解锚点", Default = false,
	Tooltip = "交互锚点时自动输入密码"
})
Toggles.AutoBreakerBox:OnChanged(function(Value)
	if Value and CurrentRooms:FindFirstChild("ElevatorBreaker", true) then
		if not Globals.BreakerBoxInteracted then
			if not Globals.BreakerBoxNotified then
				Functions.Notify({ Title = "与电箱交互", Body = "会自动跳过接电环节" })
				Globals.BreakerBoxInteracted = true
			end
		else
			RemotesFolder.EBF:FireServer()
		end
	end
end)

Groupboxes.Self_Automation:AddToggle("AutoHeartbeatMinigame", { Text = "自动心跳小游戏", Default = false, Tooltip = "让 Figure 心跳小游戏永不甘心", Disabled = not Functions.CheckCompatability({"hookmetamethod", "newcclosure", "getnamecallmethod"}), DisabledTooltip = Globals.IncompatibleMessage })
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoUnlockPadlockToggle", {
	Text = "自动解挂锁", Default = false, Tooltip = "自动向图书馆挂锁输入密码"
})
Groupboxes.Self_Automation:AddSlider("AutoUnlockPadlockSlider", {
	Text = "解锁距离", Min = 1, Max = 50, Default = 10, Rounding = 0, Compact = true
})
Groupboxes.Self_Automation:AddToggle("AutoLibraryGuessCode", {
	Text = "猜测图书馆密码", Default = false,
	Tooltip = "收集书的过程猜测图书馆密码"
})
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoLibrary", {
	Text = "自动图书馆", Default = false,
	Tooltip = "自动收集书和密码纸"
})
Groupboxes.Self_Automation:AddToggle("SkipSeekHotel", {
	Text = "跳过 Seek 追逐战（酒店）",
	Default = false,
	Tooltip = "跳过整个 Seek 追逐战",
})
Groupboxes.Self_Automation:AddToggle("AutoBreakerRoom", {
	Text = "自动电箱房",
	Default = false,
	Tooltip = "自动完成酒店 100 号房的电闸流程",
})
Groupboxes.Self_Automation:AddDivider()
Toggles.AutoHotel = Groupboxes.Self_Automation:AddToggle("AutoHotel", {
	Text = "自动酒店",
	Tooltip = "自动推进酒店楼层",
	Risky = Floor ~= "Ballz",
	Default = false
})
Toggles.AutoHotelIgnoreEntities = Groupboxes.Self_Automation:AddToggle("AutoHotelIgnoreEntities", {
	Text = "忽略实体",
	Tooltip = "跳过所有实体动画",
	Default = false
})
Groupboxes.Self_Automation:AddSlider("AutoHotelRoomProcess", {
	Text = "房间处理速度（秒）", Min = 0.1, Max = 2, Default = 0.5, Rounding = 1, Compact = true
})
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoInteractToggle", {
	Text = "自动交互", Default = false, Tooltip = "自动交互"
})
Toggles.AutoInteractToggle:AddKeyPicker("AutoInteractKeybind", {
    Text = "自动交互",
    Default = "R",
    Mode = "Toggle",
    SyncToggleState = true
})
Groupboxes.Self_Automation:AddDropdown("AutoInteractIgnoreList", {
	Text = "忽略列表",
	Values = { "Glitch Fragments", "Jeff Items", "Dropped Items", "Currency", "Minecarts", "Locks" },
	Default = { "Glitch Fragments", "Jeff Items", "Dropped Items" },
	Multi = true, AllowNull = true
})
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoClosetToggle", {
	Text = "自动柜子", Default = false,
	Tooltip = "有实体靠近时自动躲进附近的衣柜"
})
Toggles.AutoClosetToggle:AddKeyPicker("AutoClosetKeybind", {
	Text = "自动柜子", Default = "Q", Mode = "Toggle", SyncToggleState = true
})
Groupboxes.Self_Automation:AddDropdown("AutoClosetEntityList", {
	Text = "忽略列表",
	Values = { "Rush", "Ambush", "Blitz", "DronesStampede", "Scribbles", "A-60", "A-120", "AR0xMBUSH", "RNIUSHCG==" },
	Multi = true, AllowNull = true
})
Groupboxes.Self_Automation:AddToggle("SpectateEntityToggle", {
	Text = "观看实体",
	Default = false,
	Tooltip = "自动躲藏时视角跟随实体"
})
Groupboxes.Self_Automation:AddDropdown("SpecateEntityMode", {
	Values = {"Player to Entity", "Entity to Player"},
	Default = 1,
	AllowNull = true
})

Groupboxes.Self_Misc = Tabs.General:AddRightGroupbox("杂项")
Groupboxes.Self_Misc:AddButton({
	Text = "再来一局", Tooltip = "单点新的一局再点一次取消", DoubleClick = true,
	Func = function() RemotesFolder.PlayAgain:FireServer() end
})
Groupboxes.Self_Misc:AddButton({
	Text = "返回大厅", Tooltip = "传送回大厅", DoubleClick = true,
	Func = function() RemotesFolder.Lobby:FireServer() end
})
Groupboxes.Self_Misc:AddButton({
	Text = "复活",
	Tooltip = "若有复活次数且本局没复活过则自动复活",
	DoubleClick = true,
	Func = function() RemotesFolder.Revive:FireServer() end
})
Groupboxes.Self_Misc:AddButton({
	Text = "重置角色",
	Tooltip = "在服务器上杀死你的角色（不支持 replicatesignal 约需 20 秒）",
	DoubleClick = true,
	Func = function()
		Globals.SelfKilled = true
		if Functions.CheckCompatability({"replicatesignal"}) then
			Abysall.Environment.replicatesignal(LocalPlayer.Kill)
		else
			if RemotesFolder:FindFirstChild("Underwater") then
				RemotesFolder.Underwater:FireServer(true)
			else
				Humanoid.Health = 0
			end
		end
	end
})


Tabs.General:UpdateWarningBox({
	Visible = true,
	Title = "风险警告",
	Text = "红色标记的功能有些可能不起作用",
})


Toggles.SkipSeekHotel:OnChanged(function(Value)
	if not Value then return end
	if Floor ~= "Hotel" then return end

	task.spawn(function()
		print("started")

		local currentRooms

		repeat
			if not Toggles.SkipSeekHotel.Value or Floor ~= "Hotel" then
				return
			end
			currentRooms = workspace:FindFirstChild("CurrentRooms")
			task.wait()
		until currentRooms

		print("got currentrooms")

		local lastTriggerRoom = nil

		while Toggles.SkipSeekHotel.Value and Floor == "Hotel" do
			local triggerRoom = nil

			print("waiting for trigger")

			repeat
				if not Toggles.SkipSeekHotel.Value or Floor ~= "Hotel" then
					return
				end

				currentRooms = workspace:FindFirstChild("CurrentRooms")
				local currentRoomNum = tonumber(LocalPlayer:GetAttribute("CurrentRoom"))

				if currentRoomNum and currentRoomNum ~= lastTriggerRoom then
					local room = currentRooms and currentRooms:FindFirstChild(tostring(currentRoomNum))
					if room then
						local trigger = room:WaitForChild("TriggerEventCollision", 0.5)
						if trigger then
							triggerRoom = currentRoomNum
							print("found trigger in", triggerRoom)
						end
					end
				end

				task.wait()
			until triggerRoom

			lastTriggerRoom = triggerRoom

			local roomNum = triggerRoom

			while Toggles.SkipSeekHotel.Value and Floor == "Hotel" do
				roomNum = roomNum + (1)
				print("looking for room", roomNum)

				local room
				repeat
					if not Toggles.SkipSeekHotel.Value or Floor ~= "Hotel" then
						return
					end
					currentRooms = workspace:FindFirstChild("CurrentRooms")
					room = currentRooms and currentRooms:FindFirstChild(tostring(roomNum))
					task.wait()
				until room

				print("found room", roomNum)

				local hasSeekArm = false
				local assets = room:FindFirstChild("Assets")
				if assets then
					for _, child in ipairs(assets:GetChildren()) do
						if child.Name == "Seek_Arm" then
							hasSeekArm = true
							print("found seek arm")
							break
						end
					end
				end

				local door
				repeat
					if not Toggles.SkipSeekHotel.Value or Floor ~= "Hotel" then
						return
					end
					door = room:FindFirstChild("Door", true)
					task.wait()
				until door

				print("found door, teleporting")

				repeat
					if not Toggles.SkipSeekHotel.Value or Floor ~= "Hotel" then
						return
					end
					if Character then
						Character:PivotTo(door:GetPivot())
					end
					task.wait()
				until door:GetAttribute("Opened") == true

				print("door opened")

				if hasSeekArm then
					if not Character then
						return
					end

					print("voiding")

					local voidCFrame = Character:GetPivot() + Vector3.new(0, -2500, 0)

					task.wait(0.25)

					for _ = 1, 20 do
						Character:PivotTo(voidCFrame)
						task.wait()
					end

					task.wait(0.3)

					for _ = 1, 15 do
						Character:PivotTo(voidCFrame)
						task.wait()
					end

					task.wait(0.2)

					for _ = 1, 10 do
						Character:PivotTo(voidCFrame)
						task.wait()
					end

					print("done voiding")
					break
				end
			end
		end
	end)
end)

Toggles.AutoLibrary:OnChanged(function(AutoLibraryEnabled)
	if AutoLibraryConnection then
		task.cancel(AutoLibraryConnection)
		AutoLibraryConnection = nil
	end

	if AutoLibraryRoomConnection then
		AutoLibraryRoomConnection:Disconnect()
		AutoLibraryRoomConnection = nil
	end

	if not AutoLibraryEnabled then
		return
	end

	AutoLibraryConnection = task.spawn(function()
		local AutoLibraryPlayers = game:GetService("Players")
		local AutoLibraryLocalPlayer = AutoLibraryPlayers.LocalPlayer
		local AutoLibraryCharacter = AutoLibraryLocalPlayer.Character or AutoLibraryLocalPlayer.CharacterAdded:Wait()
		local AutoLibraryHumanoidRootPart = AutoLibraryCharacter:WaitForChild("HumanoidRootPart")

		local AutoLibraryCurrentRooms = workspace:WaitForChild("CurrentRooms")
		local AutoLibraryRoom50 = AutoLibraryCurrentRooms:WaitForChild("50")
		local AutoLibraryLiveHintBooks = {}
		local AutoLibraryHintPaperObtained = false

		local function AutoLibraryIsInRoom50(AutoLibraryObject)
			return AutoLibraryObject
				and AutoLibraryObject:IsDescendantOf(AutoLibraryRoom50)
				and AutoLibraryObject:IsDescendantOf(AutoLibraryCurrentRooms)
				and AutoLibraryObject:IsDescendantOf(workspace)
		end

		local function AutoLibraryIsActuallyInRoom50()
			return tonumber(AutoLibraryLocalPlayer:GetAttribute("CurrentRoom")) == 50
		end

		while AutoLibraryEnabled and not AutoLibraryIsActuallyInRoom50() do
			task.wait(0.05)
		end

		if not AutoLibraryEnabled then
			return
		end

		local function AutoLibraryHasHintPaper()
			AutoLibraryCharacter = AutoLibraryLocalPlayer.Character

			if not AutoLibraryCharacter then
				return false
			end

			local AutoLibraryBackpackPaper = AutoLibraryLocalPlayer.Backpack:FindFirstChild("LibraryHintPaper", true)
			local AutoLibraryCharacterPaper = AutoLibraryCharacter:FindFirstChild("LibraryHintPaper", true)

			return AutoLibraryBackpackPaper ~= nil or AutoLibraryCharacterPaper ~= nil
		end

		local function AutoLibraryGetObjectCFrame(AutoLibraryObject)
			if not AutoLibraryIsActuallyInRoom50() then
				return nil
			end

			if not AutoLibraryIsInRoom50(AutoLibraryObject) then
				return nil
			end

			if AutoLibraryObject:IsA("Model") then
				return AutoLibraryObject:GetPivot()
			elseif AutoLibraryObject:IsA("BasePart") then
				return AutoLibraryObject.CFrame
			end

			local AutoLibraryObjectPart = AutoLibraryObject:FindFirstChildWhichIsA("BasePart", true)

			if AutoLibraryObjectPart then
				return AutoLibraryObjectPart.CFrame
			end

			return nil
		end

		local function AutoLibraryFindBooks(AutoLibraryObject)
			if not AutoLibraryIsActuallyInRoom50() then
				return
			end

			if not AutoLibraryIsInRoom50(AutoLibraryObject) then
				return
			end

			if AutoLibraryObject.Name == "LiveHintBook" then
				if not table.find(AutoLibraryLiveHintBooks, AutoLibraryObject) then
					table.insert(AutoLibraryLiveHintBooks, AutoLibraryObject)
				end
			end

			for _, AutoLibraryDescendant in ipairs(AutoLibraryObject:GetDescendants()) do
				if AutoLibraryDescendant.Name == "LiveHintBook"
					and AutoLibraryIsInRoom50(AutoLibraryDescendant) then

					if not table.find(AutoLibraryLiveHintBooks, AutoLibraryDescendant) then
						table.insert(AutoLibraryLiveHintBooks, AutoLibraryDescendant)
					end
				end
			end
		end

		for _, AutoLibraryDescendant in ipairs(AutoLibraryRoom50:GetDescendants()) do
			if not AutoLibraryEnabled or not AutoLibraryIsActuallyInRoom50() then
				return
			end

			if AutoLibraryDescendant.Name == "LiveHintBook"
				and AutoLibraryIsInRoom50(AutoLibraryDescendant) then

				if not table.find(AutoLibraryLiveHintBooks, AutoLibraryDescendant) then
					table.insert(AutoLibraryLiveHintBooks, AutoLibraryDescendant)
				end
			end
		end

		AutoLibraryRoomConnection = AutoLibraryRoom50.DescendantAdded:Connect(function(AutoLibraryAddedObject)
			if not AutoLibraryEnabled then
				return
			end

			if not AutoLibraryIsActuallyInRoom50() then
				return
			end

			if not AutoLibraryIsInRoom50(AutoLibraryAddedObject) then
				return
			end

			AutoLibraryFindBooks(AutoLibraryAddedObject)
		end)

		while AutoLibraryEnabled
			and AutoLibraryIsActuallyInRoom50()
			and #AutoLibraryLiveHintBooks < 3 do

			for _, AutoLibraryDescendant in ipairs(AutoLibraryRoom50:GetDescendants()) do
				if not AutoLibraryEnabled or not AutoLibraryIsActuallyInRoom50() then
					return
				end

				if AutoLibraryDescendant.Name == "LiveHintBook"
					and AutoLibraryIsInRoom50(AutoLibraryDescendant)
					and not table.find(AutoLibraryLiveHintBooks, AutoLibraryDescendant) then

					table.insert(AutoLibraryLiveHintBooks, AutoLibraryDescendant)
				end
			end

			if #AutoLibraryLiveHintBooks >= 3 then
				break
			end

			task.wait(0.05)
		end

		while AutoLibraryEnabled
			and AutoLibraryIsActuallyInRoom50()
			and not AutoLibraryHintPaperObtained do

			if AutoLibraryHasHintPaper() then
				AutoLibraryHintPaperObtained = true
				break
			end

			for AutoLibraryIndex = #AutoLibraryLiveHintBooks, 1, -1 do
				if not AutoLibraryIsActuallyInRoom50() then
					return
				end

				local AutoLibraryLiveHintBook = AutoLibraryLiveHintBooks[AutoLibraryIndex]

				if not AutoLibraryIsInRoom50(AutoLibraryLiveHintBook) then
					table.remove(AutoLibraryLiveHintBooks, AutoLibraryIndex)
					continue
				end

				while AutoLibraryEnabled
					and AutoLibraryIsActuallyInRoom50()
					and not AutoLibraryHintPaperObtained
					and AutoLibraryLiveHintBook.Parent
					and AutoLibraryIsInRoom50(AutoLibraryLiveHintBook) do

					if AutoLibraryHasHintPaper() then
						AutoLibraryHintPaperObtained = true
						break
					end

					AutoLibraryCharacter = AutoLibraryLocalPlayer.Character or AutoLibraryLocalPlayer.CharacterAdded:Wait()
					AutoLibraryHumanoidRootPart = AutoLibraryCharacter:FindFirstChild("HumanoidRootPart")

					if not AutoLibraryHumanoidRootPart then
						task.wait()
						continue
					end

					local AutoLibraryBookCFrame = AutoLibraryGetObjectCFrame(AutoLibraryLiveHintBook)

					if AutoLibraryBookCFrame
						and AutoLibraryIsActuallyInRoom50()
						and AutoLibraryIsInRoom50(AutoLibraryLiveHintBook) then

						AutoLibraryHumanoidRootPart.CFrame = AutoLibraryBookCFrame
					end

					for _, AutoLibraryPromptDescendant in ipairs(AutoLibraryLiveHintBook:GetDescendants()) do
						if AutoLibraryPromptDescendant:IsA("ProximityPrompt")
							and AutoLibraryIsInRoom50(AutoLibraryPromptDescendant)
							and AutoLibraryIsActuallyInRoom50() then

							fireproximityprompt(AutoLibraryPromptDescendant)
						end
					end

					task.wait(0.05)
				end

				if AutoLibraryHintPaperObtained then
					break
				end
			end

			if AutoLibraryHasHintPaper() then
				AutoLibraryHintPaperObtained = true
				break
			end

			local AutoLibraryHintPaper = AutoLibraryRoom50:FindFirstChild("LibraryHintPaper", true)

			if AutoLibraryHintPaper
				and AutoLibraryIsInRoom50(AutoLibraryHintPaper)
				and AutoLibraryIsActuallyInRoom50() then

				while AutoLibraryEnabled
					and AutoLibraryIsActuallyInRoom50()
					and not AutoLibraryHintPaperObtained
					and AutoLibraryHintPaper.Parent
					and AutoLibraryIsInRoom50(AutoLibraryHintPaper) do

					if AutoLibraryHasHintPaper() then
						AutoLibraryHintPaperObtained = true
						break
					end

					AutoLibraryCharacter = AutoLibraryLocalPlayer.Character or AutoLibraryLocalPlayer.CharacterAdded:Wait()
					AutoLibraryHumanoidRootPart = AutoLibraryCharacter:FindFirstChild("HumanoidRootPart")

					if not AutoLibraryHumanoidRootPart then
						task.wait()
						continue
					end

					local AutoLibraryPaperCFrame = AutoLibraryGetObjectCFrame(AutoLibraryHintPaper)

					if AutoLibraryPaperCFrame
						and AutoLibraryIsActuallyInRoom50()
						and AutoLibraryIsInRoom50(AutoLibraryHintPaper) then

						AutoLibraryHumanoidRootPart.CFrame = AutoLibraryPaperCFrame * CFrame.new(0, 5, 0)
					end

					for _, AutoLibraryPromptDescendant in ipairs(AutoLibraryHintPaper:GetDescendants()) do
						if AutoLibraryPromptDescendant:IsA("ProximityPrompt")
							and AutoLibraryIsInRoom50(AutoLibraryPromptDescendant)
							and AutoLibraryIsActuallyInRoom50() then

							fireproximityprompt(AutoLibraryPromptDescendant)
						end
					end

					task.wait(0.05)
				end
			end

			task.wait(0.05)
		end
	end)
end)

Toggles.AutoBreakerRoom:OnChanged(function(AutoBreakerRoomEnabled)
	if AutoBreakerRoomConnection then
		task.cancel(AutoBreakerRoomConnection)
		AutoBreakerRoomConnection = nil
	end

	if AutoBreakerRoomRoomConnection then
		AutoBreakerRoomRoomConnection:Disconnect()
		AutoBreakerRoomRoomConnection = nil
	end

	if not AutoBreakerRoomEnabled then
		return
	end

	local AutoBreakerRoomGateFireTime = 5
	local AutoBreakerRoomWaitAfterLever = 5
	local AutoBreakerRoomBreakerSecondTime = 10
	local AutoBreakerRoomWaitBeforeWeb = 4
	local AutoBreakerRoomWebDuration = 20

	AutoBreakerRoomConnection = task.spawn(function()
		local AutoBreakerRoomPlayers = game:GetService("Players")
		local AutoBreakerRoomCurrentRooms = workspace:WaitForChild("CurrentRooms")
		local AutoBreakerRoom100 = AutoBreakerRoomCurrentRooms:WaitForChild("100")

		local function AutoBreakerRoomIsActuallyInRoom100()
			return tonumber(AutoBreakerRoomPlayers.LocalPlayer:GetAttribute("CurrentRoom")) == 100
		end

		local function AutoBreakerRoomIsInRoom100(AutoBreakerRoomObject)
			return AutoBreakerRoomObject
				and AutoBreakerRoomObject.Parent
				and AutoBreakerRoomObject:IsDescendantOf(AutoBreakerRoom100)
				and AutoBreakerRoomObject:IsDescendantOf(AutoBreakerRoomCurrentRooms)
		end

		local function AutoBreakerRoomGetObjectCFrame(AutoBreakerRoomObject)
			if not AutoBreakerRoomIsActuallyInRoom100() or not AutoBreakerRoomIsInRoom100(AutoBreakerRoomObject) then
				return nil
			end

			if AutoBreakerRoomObject:IsA("Model") then
				return AutoBreakerRoomObject:GetPivot()
			elseif AutoBreakerRoomObject:IsA("BasePart") then
				return AutoBreakerRoomObject.CFrame
			end

			local AutoBreakerRoomPart = AutoBreakerRoomObject:FindFirstChildWhichIsA("BasePart", true)
			return AutoBreakerRoomPart and AutoBreakerRoomPart.CFrame
		end

		local function AutoBreakerRoomGetHRP()
			local AutoBreakerRoomCharacter = AutoBreakerRoomPlayers.LocalPlayer.Character
			return AutoBreakerRoomCharacter and AutoBreakerRoomCharacter:FindFirstChild("HumanoidRootPart")
		end

		local function AutoBreakerRoomActivate(AutoBreakerRoomObject)
			if not AutoBreakerRoomObject then
				return
			end

			if AutoBreakerRoomObject:IsA("ProximityPrompt") then
				fireproximityprompt(AutoBreakerRoomObject)
				return
			end

			for _, AutoBreakerRoomDescendant in ipairs(AutoBreakerRoomObject:GetDescendants()) do
				if AutoBreakerRoomDescendant:IsA("ProximityPrompt") then
					fireproximityprompt(AutoBreakerRoomDescendant)
				end
			end
		end

		local function AutoBreakerRoomConstantTPAndActivate(AutoBreakerRoomTarget, AutoBreakerRoomDuration, AutoBreakerRoomInterval, AutoBreakerRoomOffset)
			AutoBreakerRoomInterval = AutoBreakerRoomInterval or 0.04
			AutoBreakerRoomOffset = AutoBreakerRoomOffset or CFrame.new()
			local AutoBreakerRoomEndTime = os.clock() + (AutoBreakerRoomDuration or 3)

			while AutoBreakerRoomEnabled
				and AutoBreakerRoomIsActuallyInRoom100()
				and AutoBreakerRoomIsInRoom100(AutoBreakerRoomTarget)
				and os.clock() < AutoBreakerRoomEndTime do

				local AutoBreakerRoomHRP = AutoBreakerRoomGetHRP()
				local AutoBreakerRoomCF = AutoBreakerRoomGetObjectCFrame(AutoBreakerRoomTarget)

				if AutoBreakerRoomHRP and AutoBreakerRoomCF then
					AutoBreakerRoomHRP.CFrame = AutoBreakerRoomCF * AutoBreakerRoomOffset
				end

				AutoBreakerRoomActivate(AutoBreakerRoomTarget)
				task.wait(AutoBreakerRoomInterval)
			end
		end

		while AutoBreakerRoomEnabled do
			while AutoBreakerRoomEnabled and not AutoBreakerRoomIsActuallyInRoom100() do
				task.wait(0.1)
			end

			if not AutoBreakerRoomEnabled then
				return
			end

			local AutoBreakerRoomPoles = {}

			while AutoBreakerRoomEnabled and AutoBreakerRoomIsActuallyInRoom100() do
				AutoBreakerRoomPoles = {}

				for _, AutoBreakerRoomDescendant in ipairs(AutoBreakerRoom100:GetDescendants()) do
					if AutoBreakerRoomDescendant.Name == "LiveBreakerPolePickup" and AutoBreakerRoomIsInRoom100(AutoBreakerRoomDescendant) then
						if not table.find(AutoBreakerRoomPoles, AutoBreakerRoomDescendant) then
							table.insert(AutoBreakerRoomPoles, AutoBreakerRoomDescendant)
						end
					end
				end

				if #AutoBreakerRoomPoles == 0 then
					break
				end

				for _, AutoBreakerRoomPole in ipairs(AutoBreakerRoomPoles) do
					if not AutoBreakerRoomEnabled or not AutoBreakerRoomIsActuallyInRoom100() then
						break
					end

					if AutoBreakerRoomIsInRoom100(AutoBreakerRoomPole) then
						AutoBreakerRoomConstantTPAndActivate(AutoBreakerRoomPole, 2.8, 0.03)
						task.wait(0.12)
					end
				end

				task.wait(0.05)
			end

			if not AutoBreakerRoomEnabled or not AutoBreakerRoomIsActuallyInRoom100() then
				continue
			end

			local AutoBreakerRoomIndustrialGate = AutoBreakerRoom100:FindFirstChild("IndustrialGate")
			local AutoBreakerRoomBox = AutoBreakerRoomIndustrialGate and AutoBreakerRoomIndustrialGate:FindFirstChild("Box")
			local AutoBreakerRoomLever = AutoBreakerRoomBox and AutoBreakerRoomBox:FindFirstChild("Lever")
			local AutoBreakerRoomActivateEventPrompt = AutoBreakerRoomBox and AutoBreakerRoomBox:FindFirstChild("ActivateEventPrompt")

			if AutoBreakerRoomActivateEventPrompt and AutoBreakerRoomLever then
				local function AutoBreakerRoomGetLeverCFrame()
					if AutoBreakerRoomLever:IsA("Model") then
						return AutoBreakerRoomLever:GetPivot()
					elseif AutoBreakerRoomLever:IsA("BasePart") then
						return AutoBreakerRoomLever.CFrame
					end
					local AutoBreakerRoomPart = AutoBreakerRoomLever:FindFirstChildWhichIsA("BasePart", true)
					return AutoBreakerRoomPart and AutoBreakerRoomPart.CFrame
				end

				local AutoBreakerRoomInitialLeverCFrame = AutoBreakerRoomGetLeverCFrame()
				local AutoBreakerRoomLeverEndTime = os.clock() + 10

				while AutoBreakerRoomEnabled
					and AutoBreakerRoomIsActuallyInRoom100()
					and AutoBreakerRoomIsInRoom100(AutoBreakerRoomLever)
					and os.clock() < AutoBreakerRoomLeverEndTime do

					local AutoBreakerRoomCurrentLeverCFrame = AutoBreakerRoomGetLeverCFrame()

					if AutoBreakerRoomCurrentLeverCFrame and AutoBreakerRoomInitialLeverCFrame
						and AutoBreakerRoomCurrentLeverCFrame ~= AutoBreakerRoomInitialLeverCFrame then
						break
					end

					local AutoBreakerRoomHRP = AutoBreakerRoomGetHRP()
					local AutoBreakerRoomCF = AutoBreakerRoomGetObjectCFrame(AutoBreakerRoomBox)

					if AutoBreakerRoomHRP and AutoBreakerRoomCF then
						AutoBreakerRoomHRP.CFrame = AutoBreakerRoomCF
					end

					AutoBreakerRoomActivate(AutoBreakerRoomActivateEventPrompt)
					task.wait(0.04)
				end
			end

			if not AutoBreakerRoomEnabled or not AutoBreakerRoomIsActuallyInRoom100() then
				continue
			end

			task.wait(AutoBreakerRoomWaitAfterLever)

			if not AutoBreakerRoomEnabled or not AutoBreakerRoomIsActuallyInRoom100() then
				continue
			end

			local AutoBreakerRoomElevatorBreakerEmpty = AutoBreakerRoom100:FindFirstChild("ElevatorBreakerEmpty")
			if not AutoBreakerRoomElevatorBreakerEmpty then
				continue
			end

			local AutoBreakerRoomBreakerPrompt = AutoBreakerRoomElevatorBreakerEmpty:FindFirstChild("Prompt")
			if not AutoBreakerRoomBreakerPrompt then
				continue
			end

			local AutoBreakerRoomBreakerOffset = CFrame.new(0, -1.8, 0)

			while AutoBreakerRoomEnabled and AutoBreakerRoomIsActuallyInRoom100() do
				if AutoBreakerRoomElevatorBreakerEmpty:FindFirstChild("BreakerSwitchInBox") then
					break
				end

				local AutoBreakerRoomHRP = AutoBreakerRoomGetHRP()
				local AutoBreakerRoomCF = AutoBreakerRoomGetObjectCFrame(AutoBreakerRoomElevatorBreakerEmpty)

				if AutoBreakerRoomHRP and AutoBreakerRoomCF then
					AutoBreakerRoomHRP.CFrame = AutoBreakerRoomCF * AutoBreakerRoomBreakerOffset
				end

				AutoBreakerRoomActivate(AutoBreakerRoomBreakerPrompt)
				task.wait(0.04)
			end

			if not AutoBreakerRoomEnabled or not AutoBreakerRoomIsActuallyInRoom100() then
				continue
			end

			task.wait(10)

			AutoBreakerRoomConstantTPAndActivate(
				AutoBreakerRoomElevatorBreakerEmpty,
				AutoBreakerRoomBreakerSecondTime,
				0.04,
				AutoBreakerRoomBreakerOffset
			)

			task.wait(AutoBreakerRoomWaitBeforeWeb)

			if not AutoBreakerRoomEnabled or not AutoBreakerRoomIsActuallyInRoom100() then
				continue
			end

			local AutoBreakerRoomElevatorCar = AutoBreakerRoom100:FindFirstChild("ElevatorCar")
			local AutoBreakerRoomWeb = AutoBreakerRoomElevatorCar and AutoBreakerRoomElevatorCar:FindFirstChild("Web", true)

			if AutoBreakerRoomWeb then
				local AutoBreakerRoomEndTime = os.clock() + AutoBreakerRoomWebDuration

				while AutoBreakerRoomEnabled and AutoBreakerRoomIsActuallyInRoom100() and os.clock() < AutoBreakerRoomEndTime do
					local AutoBreakerRoomHRP = AutoBreakerRoomGetHRP()
					local AutoBreakerRoomCF = AutoBreakerRoomGetObjectCFrame(AutoBreakerRoomWeb)

					if AutoBreakerRoomHRP and AutoBreakerRoomCF then
						AutoBreakerRoomHRP.CFrame = AutoBreakerRoomCF
					end

					task.wait(0.04)
				end
			end

			while AutoBreakerRoomEnabled and AutoBreakerRoomIsActuallyInRoom100() do
				task.wait(0.5)
			end
		end
	end)
end)



local AutoHotelConnection
local AutoHotelLibraryConnection
local AutoHotelLibraryRoomConnection
local AutoHotelSeekConnection
local AutoHotelEntityPause = false
local AutoHotelRoomProcessTime = 0.5
local AutoHotelProcessedRooms = {}

local AutoHotelEntityNames = {
	["RushMoving"] = true,
	["Scribbles"] = true,
	["BashMoving"] = true,
	["DronesStampede"] = true,
	["AmbushMoving"] = true,
	["A60"] = true,
	["A120"] = true,
	["GlitchRush"] = true,
	["GlitchAmbush"] = true,
	["BackdoorRush"] = true,
	["CustomEntity"] = true,
}

local function AutoHotelIsEntityPresent()
	if Toggles.AutoHotelIgnoreEntities and Toggles.AutoHotelIgnoreEntities.Value then
		return false
	end
	for _, AutoHotelChild in ipairs(workspace:GetChildren()) do
		if AutoHotelEntityNames[AutoHotelChild.Name] then
			return true
		end
	end
	return false
end

local function AutoHotelWaitForEntities(AutoHotelSeconds)
	if Toggles.AutoHotelIgnoreEntities and Toggles.AutoHotelIgnoreEntities.Value then
		return
	end

	task.wait(AutoHotelSeconds or 5)

	while AutoHotelIsEntityPresent() do
		task.wait(0.15)
	end
end

local function AutoHotelGetNextClosedDoor()
	if not Character then return nil, nil end

	local AutoHotelGameData = game:GetService("ReplicatedStorage"):FindFirstChild("GameData")
	if not AutoHotelGameData then return nil, nil end

	local AutoHotelLatestRoom = AutoHotelGameData:FindFirstChild("LatestRoom")
	if not AutoHotelLatestRoom then return nil, nil end

	local AutoHotelStartRoom = AutoHotelLatestRoom.Value
	local AutoHotelBestDoor, AutoHotelBestNumber = nil, math.huge
	local AutoHotelCurrentRooms = workspace:FindFirstChild("CurrentRooms")

	if AutoHotelCurrentRooms then
		for _, AutoHotelRoom in ipairs(AutoHotelCurrentRooms:GetChildren()) do
			local AutoHotelRoomNum = tonumber(AutoHotelRoom.Name)
			if AutoHotelRoomNum and AutoHotelRoomNum ~= 100 and AutoHotelRoomNum >= AutoHotelStartRoom and AutoHotelRoomNum < AutoHotelBestNumber then
				local AutoHotelDoor = AutoHotelRoom:FindFirstChild("Door")
				if AutoHotelDoor and AutoHotelDoor:IsA("Model") then
					local AutoHotelOpenAttr = AutoHotelDoor:GetAttribute("Open")
					if AutoHotelOpenAttr == false or AutoHotelOpenAttr == nil then
						AutoHotelBestNumber = AutoHotelRoomNum
						AutoHotelBestDoor = AutoHotelDoor
					end
				end
			end
		end
	end

	return AutoHotelBestDoor, AutoHotelBestNumber
end

local function AutoHotelFindKeyObtain(AutoHotelRoom)
	local AutoHotelFound = nil
	local function AutoHotelScan(AutoHotelParent)
		if AutoHotelFound then return end
		for _, AutoHotelChild in ipairs(AutoHotelParent:GetChildren()) do
			if AutoHotelChild.Name == "KeyObtain" then
				AutoHotelFound = AutoHotelChild
				return
			end
			AutoHotelScan(AutoHotelChild)
			if AutoHotelFound then return end
		end
	end
	AutoHotelScan(AutoHotelRoom)
	return AutoHotelFound
end

local function AutoHotelHandleKey(AutoHotelRoomNum)
	local AutoHotelCurrentRooms = workspace:FindFirstChild("CurrentRooms")
	if not AutoHotelCurrentRooms then return false end

	local AutoHotelRoom = AutoHotelCurrentRooms:FindFirstChild(tostring(AutoHotelRoomNum))
	if not AutoHotelRoom then return false end

	local AutoHotelDoor = AutoHotelRoom:FindFirstChild("Door")
	if not AutoHotelDoor or not AutoHotelDoor:FindFirstChild("Lock") then
		return false
	end

	local AutoHotelKeyObtain = AutoHotelFindKeyObtain(AutoHotelRoom)
	if not AutoHotelKeyObtain then return false end

	local AutoHotelStart = tick()
	while tick() - AutoHotelStart < 12 do
		if LocalPlayer.Backpack:FindFirstChild("Key") or (Character and Character:FindFirstChild("Key")) then
			return true
		end

		if Character then
			Character:PivotTo(AutoHotelKeyObtain:GetPivot())
		end

		for _, AutoHotelDesc in ipairs(AutoHotelKeyObtain:GetDescendants()) do
			if AutoHotelDesc:IsA("ProximityPrompt") then
				fireproximityprompt(AutoHotelDesc)
			end
		end

		task.wait(0.12)
	end
	return false
end

local function AutoHotelProcessRoom(AutoHotelRoomNum)
	if AutoHotelProcessedRooms[AutoHotelRoomNum] then
		return
	end
	task.wait(AutoHotelRoomProcessTime)
	AutoHotelProcessedRooms[AutoHotelRoomNum] = true
end

local function AutoHotelRunLibrary()
	local AutoHotelCurrentRooms = workspace:WaitForChild("CurrentRooms")
	local AutoHotelRoom50 = AutoHotelCurrentRooms:WaitForChild("50")
	local AutoHotelLiveHintBooks = {}
	local AutoHotelHintPaperObtained = false

	local function AutoHotelIsInRoom50(AutoHotelObj)
		return AutoHotelObj and AutoHotelObj:IsDescendantOf(AutoHotelRoom50)
	end

	local function AutoHotelIsActuallyInRoom50()
		return tonumber(LocalPlayer:GetAttribute("CurrentRoom")) == 50
	end

	while Toggles.AutoHotel.Value and not AutoHotelIsActuallyInRoom50() do
		task.wait(0.1)
	end
	if not Toggles.AutoHotel.Value then return end

	AutoHotelWaitForEntities(5)

	local function AutoHotelHasHintPaper()
		local AutoHotelChar = LocalPlayer.Character
		if not AutoHotelChar then return false end
		return LocalPlayer.Backpack:FindFirstChild("LibraryHintPaper", true) or AutoHotelChar:FindFirstChild("LibraryHintPaper", true)
	end

	local function AutoHotelGetCFrame(AutoHotelObj)
		if not AutoHotelIsActuallyInRoom50() or not AutoHotelIsInRoom50(AutoHotelObj) then return nil end
		if AutoHotelObj:IsA("Model") then return AutoHotelObj:GetPivot() end
		if AutoHotelObj:IsA("BasePart") then return AutoHotelObj.CFrame end
		local AutoHotelPart = AutoHotelObj:FindFirstChildWhichIsA("BasePart", true)
		return AutoHotelPart and AutoHotelPart.CFrame
	end

	local function AutoHotelCollectBooks()
		for _, AutoHotelDesc in ipairs(AutoHotelRoom50:GetDescendants()) do
			if AutoHotelDesc.Name == "LiveHintBook" and AutoHotelIsInRoom50(AutoHotelDesc) and not table.find(AutoHotelLiveHintBooks, AutoHotelDesc) then
				table.insert(AutoHotelLiveHintBooks, AutoHotelDesc)
			end
		end
	end

	AutoHotelCollectBooks()

	AutoHotelLibraryRoomConnection = AutoHotelRoom50.DescendantAdded:Connect(function(AutoHotelAdded)
		if Toggles.AutoHotel.Value and AutoHotelIsActuallyInRoom50() and AutoHotelIsInRoom50(AutoHotelAdded) then
			if AutoHotelAdded.Name == "LiveHintBook" and not table.find(AutoHotelLiveHintBooks, AutoHotelAdded) then
				table.insert(AutoHotelLiveHintBooks, AutoHotelAdded)
			end
		end
	end)

	while Toggles.AutoHotel.Value and AutoHotelIsActuallyInRoom50() and #AutoHotelLiveHintBooks < 3 do
		AutoHotelCollectBooks()
		if #AutoHotelLiveHintBooks >= 3 then break end
		task.wait(0.1)
	end

	while Toggles.AutoHotel.Value and AutoHotelIsActuallyInRoom50() and not AutoHotelHintPaperObtained do
		if AutoHotelHasHintPaper() then
			AutoHotelHintPaperObtained = true
			break
		end

		for AutoHotelIndex = #AutoHotelLiveHintBooks, 1, -1 do
			local AutoHotelBook = AutoHotelLiveHintBooks[AutoHotelIndex]
			if not AutoHotelIsInRoom50(AutoHotelBook) then
				table.remove(AutoHotelLiveHintBooks, AutoHotelIndex)
				continue
			end

			while Toggles.AutoHotel.Value and AutoHotelIsActuallyInRoom50() and not AutoHotelHintPaperObtained and AutoHotelBook.Parent and AutoHotelIsInRoom50(AutoHotelBook) do
				if AutoHotelHasHintPaper() then
					AutoHotelHintPaperObtained = true
					break
				end

				local AutoHotelChar = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
				local AutoHotelHRP = AutoHotelChar:FindFirstChild("HumanoidRootPart")
				if not AutoHotelHRP then
					task.wait()
					continue
				end

				local AutoHotelCF = AutoHotelGetCFrame(AutoHotelBook)
				if AutoHotelCF then
					AutoHotelHRP.CFrame = AutoHotelCF
				end

				for _, AutoHotelPrompt in ipairs(AutoHotelBook:GetDescendants()) do
					if AutoHotelPrompt:IsA("ProximityPrompt") then
						fireproximityprompt(AutoHotelPrompt)
					end
				end
				task.wait(0.08)
			end
			if AutoHotelHintPaperObtained then break end
		end

		if AutoHotelHasHintPaper() then
			AutoHotelHintPaperObtained = true
			break
		end

		local AutoHotelPaper = AutoHotelRoom50:FindFirstChild("LibraryHintPaper", true)
		if AutoHotelPaper and AutoHotelIsInRoom50(AutoHotelPaper) then
			while Toggles.AutoHotel.Value and AutoHotelIsActuallyInRoom50() and not AutoHotelHintPaperObtained and AutoHotelPaper.Parent do
				if AutoHotelHasHintPaper() then
					AutoHotelHintPaperObtained = true
					break
				end

				local AutoHotelChar = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
				local AutoHotelHRP = AutoHotelChar:FindFirstChild("HumanoidRootPart")
				if AutoHotelHRP then
					local AutoHotelCF = AutoHotelGetCFrame(AutoHotelPaper)
					if AutoHotelCF then
						AutoHotelHRP.CFrame = AutoHotelCF * CFrame.new(0, 5, 0)
					end
				end

				for _, AutoHotelPrompt in ipairs(AutoHotelPaper:GetDescendants()) do
					if AutoHotelPrompt:IsA("ProximityPrompt") then
						fireproximityprompt(AutoHotelPrompt)
					end
				end
				task.wait(0.08)
			end
		end
		task.wait(0.1)
	end
end

local function AutoHotelHandleSeek()
	local AutoHotelLastTriggerRoom = nil

	while Toggles.AutoHotel.Value do
		local AutoHotelCurrentRooms = workspace:FindFirstChild("CurrentRooms")
		if not AutoHotelCurrentRooms then
			task.wait(0.2)
			continue
		end

		local TriggerRoomNum = nil

		for _, Room in ipairs(AutoHotelCurrentRooms:GetChildren()) do
			local Num = tonumber(Room.Name)
			if Num and Num ~= AutoHotelLastTriggerRoom then
				local Trigger = Room:FindFirstChild("TriggerEventCollision")
					or Room:FindFirstChild("TriggerEventCollision", true)

				if Trigger then
					TriggerRoomNum = Num
					break
				end
			end
		end

		if not TriggerRoomNum then
			task.wait(0.15)
			continue
		end

		AutoHotelLastTriggerRoom = TriggerRoomNum

		AutoHotelEntityPause = true
		AutoHotelWaitForEntities(10)
		AutoHotelEntityPause = false
	end
end

Toggles.AutoHotel:OnChanged(function(AutoHotelEnabled)
	if AutoHotelConnection then
		task.cancel(AutoHotelConnection)
		AutoHotelConnection = nil
	end
	if AutoHotelLibraryConnection then
		task.cancel(AutoHotelLibraryConnection)
		AutoHotelLibraryConnection = nil
	end
	if AutoHotelLibraryRoomConnection then
		AutoHotelLibraryRoomConnection:Disconnect()
		AutoHotelLibraryRoomConnection = nil
	end
	if AutoHotelSeekConnection then
		task.cancel(AutoHotelSeekConnection)
		AutoHotelSeekConnection = nil
	end

	AutoHotelEntityPause = false
	table.clear(AutoHotelProcessedRooms)

	if not AutoHotelEnabled then return end

	if Options.AutoHotelRoomProcess then
		AutoHotelRoomProcessTime = Options.AutoHotelRoomProcess.Value
		Options.AutoHotelRoomProcess:OnChanged(function(Value)
			AutoHotelRoomProcessTime = Value
		end)
	end

	local AutoHotelCurrentRooms = workspace:FindFirstChild("CurrentRooms")
	if AutoHotelCurrentRooms then
		AutoHotelCurrentRooms.ChildAdded:Connect(function(AutoHotelChild)
			local AutoHotelNum = tonumber(AutoHotelChild.Name)
			if AutoHotelNum then
				AutoHotelProcessRoom(AutoHotelNum)
			end
		end)
	end

	AutoHotelSeekConnection = task.spawn(AutoHotelHandleSeek)

	task.spawn(function()
		while Toggles.AutoHotel.Value do
			if AutoHotelIsEntityPresent() then
				AutoHotelEntityPause = true
				while AutoHotelIsEntityPresent() and Toggles.AutoHotel.Value do
					task.wait(0.15)
				end
				AutoHotelEntityPause = false
			end
			task.wait(0.2)
		end
	end)

	AutoHotelConnection = task.spawn(function()
		while Toggles.AutoHotel.Value do
			if AutoHotelEntityPause then
				task.wait(0.1)
				continue
			end

			local AutoHotelDoor, AutoHotelRoomNum = AutoHotelGetNextClosedDoor()

			if AutoHotelDoor and AutoHotelRoomNum and Character then
				if AutoHotelRoomNum == 50 then
					if not AutoHotelLibraryConnection then
						AutoHotelLibraryConnection = task.spawn(function()
							AutoHotelRunLibrary()
							AutoHotelLibraryConnection = nil
						end)
					end
					task.wait(0.4)
				else
					AutoHotelProcessRoom(AutoHotelRoomNum)
					AutoHotelHandleKey(AutoHotelRoomNum)
					if Character and not AutoHotelEntityPause then
						Character:PivotTo(AutoHotelDoor:GetPivot() * CFrame.new(0, -1, 0))
					end
				end
			end
			task.wait(0.15)
		end
	end)
end)


Groupboxes.Debug = Tabs.General:AddRightGroupbox("调试")
Groupboxes.Debug:AddButton({
	Text = "梯子卡死修复",
	Tooltip = "修复梯子软卡死",
	Func = function()
   		LocalPlayer:SetAttribute("Climbing", false)
	end
})
Groupboxes.Debug:AddButton({
	Text = "获取当前楼层",
	Tooltip = "打印当前楼层到控制台",
	Func = function()
		print("Current Floor:", GameData:WaitForChild("Floor").Value)
	end
})
Groupboxes.Debug:AddButton({
	Text = "获取当前房间",
	Tooltip = "打印当前房间号到控制台",
	Func = function()
		print("Current Room:", LocalPlayer:GetAttribute("CurrentRoom"))
	end
})
Groupboxes.Debug:AddButton({
	Text = "虚空",
	Tooltip = "把角色传送到 Y -120（虚空）",
	Func = function()
		if not Character then return end
		local Pivot = Character:GetPivot()
		-- Too lazy to loop this
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
		Character:PivotTo(Pivot + Vector3.new(0, -120 - Pivot.Position.Y, 0))
	end
})
Groupboxes.Debug:AddButton({
	Text = "死亡",
	Tooltip = "死亡",
	Func = function()
		Globals.Deathing = true
		LocalPlayer.Character.Humanoid.Health = 0
	end
})
Groupboxes.Debug:AddButton({
	Text = "离开柜子",
	Tooltip = "退出当前衣柜",
	Func = function()
		if RemotesFolder and RemotesFolder:FindFirstChild("CamLock") then
			RemotesFolder.CamLock:FireServer()
		end
	end
})
local TpNextDoorConnection

local function getNextClosedDoor()
	if not Character then return nil end

	local GameData = game:GetService("ReplicatedStorage"):FindFirstChild("GameData")
	if not GameData then return nil end

	local LatestRoom = GameData:FindFirstChild("LatestRoom")
	if not LatestRoom then return nil end

	local startRoom = LatestRoom.Value
	local bestDoor = nil
	local bestNumber = math.huge

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj.Name == "Door" and obj:IsA("Model") then
			local openAttr = obj:GetAttribute("Open")
			if openAttr == false or openAttr == nil then
				local roomModel = obj.Parent
				local roomNum = tonumber(roomModel and roomModel.Name)

				if roomNum and roomNum >= startRoom and roomNum < bestNumber then
					bestNumber = roomNum
					bestDoor = obj
				end
			end
		end
	end

	return bestDoor
end

Groupboxes.Debug:AddButton({
	Text = "传送到下一扇门",
	Tooltip = "传送到下一个未打开的门",
	Func = function()
		local door = getNextClosedDoor()
		if door then
			Character:PivotTo(door:GetPivot() * CFrame.new(0, -1, 0))
		end
	end
})

Toggles.TpNextDoor = Groupboxes.Debug:AddToggle("TpNextDoor", {
	Text = "自动传送到下一扇门",
	Tooltip = "持续传送到下一个未打开的门",
	Default = false
})

Toggles.TpNextDoor:OnChanged(function(TpNextDoorEnabled)
	if TpNextDoorConnection then
		task.cancel(TpNextDoorConnection)
		TpNextDoorConnection = nil
	end

	if not TpNextDoorEnabled then
		return
	end

	TpNextDoorConnection = task.spawn(function()
		while Toggles.TpNextDoor.Value do
			local door = getNextClosedDoor()
			if door and Character then
				Character:PivotTo(door:GetPivot() * CFrame.new(0, -1, 0))
			end
			task.wait(0.15)
		end
		TpNextDoorConnection = nil
	end)
end)


Groupboxes.Exploits_Bypass = Tabs.Exploits:AddLeftGroupbox("绕过 / 实体")

Groupboxes.Exploits_Bypass:AddToggle("BypassGiggle",         { Text = "绕过 Giggle",           Default = false, Tooltip = "免受 Giggle 攻击" })
Groupboxes.Exploits_Bypass:AddToggle("BypassDupe",           { Text = "绕过 Dupe",             Default = false, Tooltip = "防止打开 Dupe 的假门" })
Groupboxes.Exploits_Bypass:AddToggle("BypassEyes",           { Text = "绕过 Eyes",             Default = false, Tooltip = "免受 Eyes 伤害" })
Groupboxes.Exploits_Bypass:AddToggle("BypassLookman",        { Text = "绕过 Lookman",          Default = false, Tooltip = "免受 Lookman 伤害" })
Groupboxes.Exploits_Bypass:AddToggle("BypassGloombatEggs",   { Text = "绕过 Gloombat 蛋",    Default = false, Tooltip = "免疫踩到 Gloombat 蛋的伤害" })
Groupboxes.Exploits_Bypass:AddToggle("BypassSeekObstructions", { Text = "绕过 Seek 触手", Default = false, Tooltip = "免受 Seek 追逐中障碍物的伤害" })
Groupboxes.Exploits_Bypass:AddToggle("BypassVacuum",         { Text = "绕过 Vacuum",           Default = false, Tooltip = "防止掉进 Vacuum 假门" })
Groupboxes.Exploits_Bypass:AddToggle("BypassKillbricks",     { Text = "绕过 Killbrick",       Default = false, Tooltip = "免受岩浆伤害" })
Groupboxes.Exploits_Bypass:AddToggle("BypassSeekingWall",    { Text = "绕过 ScaryWall",     Default = false, Tooltip = "免受 ScaryWall 伤害" })
Groupboxes.Exploits_Bypass:AddToggle("BypassSnare",          { Text = "绕过 Snare",            Default = false, Tooltip = "防止 Snare 困住你" })
Groupboxes.Exploits_Bypass:AddToggle("BypassBanana",         { Text = "绕过 香蕉皮",           Default = false, Tooltip = "防止香蕉皮滑倒（有时不生效）" })
Groupboxes.Exploits_Bypass:AddToggle("BypassJeff",           { Text = "绕过 Jeff",             Default = false, Tooltip = "防止 Jeff the Killer 刺你（有时不生效）" })


Toggles.BypassGiggle:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if Object.Name == "GiggleCeiling" then
			Object:WaitForChild("Hitbox").CanTouch = not Value
		end
	end
end)
Toggles.BypassDupe:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if Object.Name == "DoorFake" or Object.Name == "FakeDoor" then
			Object:WaitForChild("Hidden").CanTouch = not Value
			if Object:FindFirstChild("Lock") then
				Object.Lock.UnlockPrompt.Enabled = not Value
			end
		end
	end
end)
Toggles.BypassEyes:OnChanged(function(Value)
	if Value and Globals.IsEyes then
		if Floor == "Fools" or Floor == "OldHotel" then
			RemotesFolder.MotorReplication:FireServer(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
		else
			RemotesFolder.MotorReplication:FireServer(-650)
		end
	end
end)
Toggles.BypassLookman:OnChanged(function(Value)
	if Value and Globals.IsLookman then
		if Floor == "Fools" or Floor == "OldHotel" then
			RemotesFolder.MotorReplication:FireServer(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
		else
			RemotesFolder.MotorReplication:FireServer(-650)
		end
	end
end)
Toggles.BypassGloombatEggs:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then
				Part.CanTouch = not Value
			end
		end
	end
end)
Toggles.BypassSeekObstructions:OnChanged(function(Value)
	for _, Object in Objects.SeekObstructions do
		Object.CanTouch = not Value
		if Object.Name == "SeekFloodline" then
			Object.CanCollide = Value
		end
	end
	for _, Object in Objects.SeekBridges do
		Object.CanCollide = Value
		Object.Transparency = Value and 0 or 1
	end
end)
Toggles.BypassVacuum:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if Object.Name == "SideroomSpace" then
			Object:WaitForChild("Collision").CanCollide = Value
			Object:WaitForChild("Collision").CanTouch = not Value
		end
	end
end)
Toggles.BypassKillbricks:OnChanged(function(Value)
	for _, Object in Objects.Obstructions do
		if Object.Name == "Lava" then Object.CanTouch = not Value end
	end
end)
Toggles.BypassSeekingWall:OnChanged(function(Value)
	for _, Object in Objects.Obstructions do
		if Object.Name == "ScaryWall" then
			for _, Part in Object:GetDescendants() do
				if Part:IsA("BasePart") then
					Part.CanTouch = not Value
					Part.CanCollide = not Value
				end
			end
		end
	end
end)
Toggles.BypassSnare:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if Object.Name == "Snare" then
			for _, Part in Object:GetDescendants() do
				if Part:IsA("BasePart") then Part.CanTouch = not Value end
			end
		end
	end
end)
Toggles.BypassBanana:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if Object.Name == "BananaPeel" then Object.CanTouch = not Value end
	end
end)
Toggles.BypassJeff:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if Object.Name == "JeffTheKiller" then
			for _, Part in Object:GetDescendants() do
				if Part:IsA("BasePart") then
					Part.CanCollide = not Value
					Part.CanTouch = not Value
				end
			end
			Object:WaitForChild("Humanoid").Health = 0
		end
	end
end)







-- Archives

Groupboxes.Archives_Misc = Tabs.Archives:AddRightGroupbox("漏洞 / 绕过")
Groupboxes.Archives_Misc:AddToggle("AntiRansom", { Text = "防 Ransom", Default = false, Tooltip = "阻止 Ransom 攻击你" })
Groupboxes.Archives_Misc:AddToggle("AntiClosetTrash", { Text = "防 Closet Trash", Default = false, Tooltip = "阻止衣柜垃圾刷新" })
Groupboxes.Archives_Misc:AddToggle("ForgetMeNotSolver", { Text = "忽忘我跳过", Default = false, Tooltip = "与 ForgetMeNotVineDoors 互动后，自动连续传送下一扇门并开门，每扇开启后才传下一扇，直到流程结束" })
Groupboxes.Archives_Misc:AddToggle("TimeShower", { Text = "时间显示", Default = false, Tooltip = "显示档案馆时钟时间" })
Groupboxes.Archives_Misc:AddToggle("BypassDronesStampede", { Text = "停止时间 / 防 Drones", Default = false, Tooltip = "阻止 Drones 奔跑群攻击你" })
Groupboxes.Archives_Misc:AddToggle("HonchoCorrectBoxESP", { Text = "正确的箱子ESP / 自动交互", Default = false, Tooltip = "在 Honcho 流程中ESP正确的档案馆箱子并自动投递" })
Toggles.HonchoCorrectBoxESP:AddColorPicker("HonchoBoxESPColor", { Text = "正确箱子ESP", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })
Groupboxes.Archives_Misc:AddDivider()

local ArchivesESP_PlaceGate = 6839171747

Groupboxes.Archives_Misc:AddToggle("VendingMachineESPToggle", {
	Text = "贩卖机 ESP", Default = false,
	Tooltip = "高亮档案馆内的贩卖机"
})
Toggles.VendingMachineESPToggle:AddColorPicker("VendingMachineESPColor", { Text = "Vending Machine", Default = Color3.fromRGB(170, 0, 255), Transparency = 0 })
Groupboxes.Archives_Misc:AddToggle("WaterCoolerESPToggle", {
	Text = "饮水机 ESP", Default = false,
	Tooltip = "高亮档案馆内的饮水机"
})
Toggles.WaterCoolerESPToggle:AddColorPicker("WaterCoolerESPColor", { Text = "Water Cooler", Default = Color3.fromRGB(0, 200, 255), Transparency = 0 })
Groupboxes.Archives_Misc:AddToggle("LargePrinterESPToggle", {
	Text = "打印机 ESP", Default = false,
	Tooltip = "高亮档案馆内的大型打印机"
})
Toggles.LargePrinterESPToggle:AddColorPicker("LargePrinterESPColor", { Text = "Large Printer", Default = Color3.fromRGB(255, 170, 0), Transparency = 0 })
Groupboxes.Archives_Misc:AddToggle("TrashcanESPToggle", {
	Text = "垃圾桶 ESP", Default = false,
	Tooltip = "高亮档案馆内的垃圾桶仅在房间代码 6839171747 的游戏中生效"
})
Toggles.TrashcanESPToggle:AddColorPicker("TrashcanESPColor", { Text = "Trashcan", Default = Color3.fromRGB(120, 255, 120), Transparency = 0 })
Groupboxes.Archives_Misc:AddToggle("CoinRollESPToggle", {
	Text = "档案馆金币 ESP", Default = false,
	Tooltip = "高亮档案馆内的金币"
})
Toggles.CoinRollESPToggle:AddColorPicker("CoinRollESPColor", { Text = "Coin Roll", Default = Color3.fromRGB(255, 255, 0), Transparency = 0 })
Groupboxes.Archives_Misc:AddToggle("TerminalESPToggle", {
	Text = "终端 ESP", Default = false,
	Tooltip = "高亮档案馆内的终端机"
})
Toggles.TerminalESPToggle:AddColorPicker("TerminalESPColor", { Text = "Terminal", Default = Color3.fromRGB(255, 80, 80), Transparency = 0 })
local function ApplyArchivesESP_VendingMachine()
	for _, Object in Objects.VendingMachines do
		if Toggles.VendingMachineESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "自动贩卖机", Color = Options.VendingMachineESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
local function ApplyArchivesESP_WaterCooler()
	for _, Object in Objects.WaterCoolers do
		if Toggles.WaterCoolerESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "饮水机", Color = Options.WaterCoolerESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
local function ApplyArchivesESP_LargePrinter()
	for _, Object in Objects.LargePrinters do
		if Toggles.LargePrinterESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "打印机", Color = Options.LargePrinterESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
local function ApplyArchivesESP_Trashcan()
	for _, Object in Objects.Trashcans do
		if Toggles.TrashcanESPToggle.Value and game.PlaceId == ArchivesESP_PlaceGate then
			Functions.AddESP({ Object = Object, Text = "垃圾桶", Color = Options.TrashcanESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
local function ApplyArchivesESP_CoinRoll()
	for _, Object in Objects.CoinRolls do
		if Toggles.CoinRollESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "金币", Color = Options.CoinRollESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
local function ApplyArchivesESP_Terminal()
	for _, Object in Objects.Terminals do
		if Toggles.TerminalESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "终端", Color = Options.TerminalESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end

Toggles.VendingMachineESPToggle:OnChanged(ApplyArchivesESP_VendingMachine)
Options.VendingMachineESPColor:OnChanged(function(Value)
	for _, Object in Objects.VendingMachines do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)
Toggles.WaterCoolerESPToggle:OnChanged(ApplyArchivesESP_WaterCooler)
Options.WaterCoolerESPColor:OnChanged(function(Value)
	for _, Object in Objects.WaterCoolers do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)
Toggles.LargePrinterESPToggle:OnChanged(ApplyArchivesESP_LargePrinter)
Options.LargePrinterESPColor:OnChanged(function(Value)
	for _, Object in Objects.LargePrinters do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)
Toggles.TrashcanESPToggle:OnChanged(ApplyArchivesESP_Trashcan)
Options.TrashcanESPColor:OnChanged(function(Value)
	for _, Object in Objects.Trashcans do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)
Toggles.CoinRollESPToggle:OnChanged(ApplyArchivesESP_CoinRoll)
Options.CoinRollESPColor:OnChanged(function(Value)
	for _, Object in Objects.CoinRolls do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)
Toggles.TerminalESPToggle:OnChanged(ApplyArchivesESP_Terminal)
Options.TerminalESPColor:OnChanged(function(Value)
	for _, Object in Objects.Terminals do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)


TimeShowerLabel = Instance.new("TextLabel")
TimeShowerLabel.Name = "TimeShower"
TimeShowerLabel.AnchorPoint = Vector2.new(0, 1)
TimeShowerLabel.Position = UDim2.new(0, 12, 1, -12)
TimeShowerLabel.Size = UDim2.new(0, 180, 0, 32)
TimeShowerLabel.BackgroundTransparency = 1
TimeShowerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TimeShowerLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
TimeShowerLabel.TextStrokeTransparency = 0.35
TimeShowerLabel.Font = Enum.Font.GothamBold
TimeShowerLabel.TextSize = 18
TimeShowerLabel.TextXAlignment = Enum.TextXAlignment.Left
TimeShowerLabel.Text = "Time: --:--"
TimeShowerLabel.Visible = false
TimeShowerLabel.Parent = Container



local function GetArchivesClockLabel(Room)
	local Assets = Room and Room:FindFirstChild("Assets", true)
	local Clock = Assets and Assets:FindFirstChild("ArchivesClock", true)
	local Time = Clock and Clock:FindFirstChild("Time", true)
	local TextLabel = Time and Time:FindFirstChild("TextLabel")
	return (TextLabel and TextLabel:IsA("TextLabel")) and TextLabel or nil
end

local function ResolveClockLabel()
	if TimeShowerSourceLabel and TimeShowerSourceLabel.Parent and TimeShowerSourceLabel:IsDescendantOf(game) then
		return TimeShowerSourceLabel
	end
	local currentRooms = workspace:FindFirstChild("CurrentRooms")
	if not currentRooms then return nil end
	local rooms = {}
	for _, room in ipairs(currentRooms:GetChildren()) do
		local num = tonumber(room.Name)
		if num then
			rooms[#rooms + 1] = { room = room, num = num }
		end
	end
	table.sort(rooms, function(a, b) return a.num > b.num end)
	for i = 1, math.min(6, #rooms) do
		local label = GetArchivesClockLabel(rooms[i].room)
		if label then
			TimeShowerSourceLabel = label
			return label
		end
	end
	return nil
end

local function ResolveClockRemote()
	local label = ResolveClockLabel()
	if not label then return nil end
	local clock = label:FindFirstAncestor("ArchivesClock")
	if not clock then return nil end
	local remote = clock:FindFirstChild("LookedAtRemote", true)
	return (remote and remote:IsA("RemoteEvent")) and remote or nil
end

task.spawn(function()
	local lastCheckedRoomCount = 0
	while game:IsLoaded() do
		local currentRooms = workspace:FindFirstChild("CurrentRooms")
		if currentRooms then
			local roomCount = 0
			for _, child in ipairs(currentRooms:GetChildren()) do
				if tonumber(child.Name) then
					roomCount = roomCount + (1)
				end
			end
			if roomCount > 0 and (lastCheckedRoomCount == 0 or roomCount - lastCheckedRoomCount >= 10) then
				ResolveClockLabel()
				lastCheckedRoomCount = roomCount
			end
		end
		task.wait(0.5)
	end
end)

local function StopTimeShower()
	TimeShowerToken = TimeShowerToken + (1)
	if TimeShowerConnection then
		TimeShowerConnection:Disconnect()
		TimeShowerConnection = nil
	end
	if TimeShowerLabel then
		TimeShowerLabel.Visible = false
		TimeShowerLabel.Text = "Time: --:--"
	end
end

Toggles.TimeShower:OnChanged(function(Value)
	StopTimeShower()
	if not Value then return end
	local Token = TimeShowerToken
	TimeShowerLabel.Visible = true
	TimeShowerConnection = Services.RunService.Heartbeat:Connect(function()
		if Token ~= TimeShowerToken then return end
		local TextLabel = ResolveClockLabel()
		TimeShowerLabel.Text = TextLabel and ("时间: " .. TextLabel.Text) or "时间: --:--"
	end)
end)

Toggles.BypassDronesStampede:OnChanged(function(enabled)
	if BypassDronesStampedeConnection then
		task.cancel(BypassDronesStampedeConnection)
		BypassDronesStampedeConnection = nil
	end
	if not enabled then return end
	BypassDronesStampedeConnection = task.spawn(function()
		while Toggles.BypassDronesStampede.Value do
			local remote = ResolveClockRemote()
			if remote then
				remote:FireServer()
				task.wait(0.5)
			else
				task.wait(0.25)
			end
		end
	end)
end)

local function ClearHonchoESP()
	if HonchoCorrectBoxConnection then
		HonchoCorrectBoxConnection:Disconnect()
		HonchoCorrectBoxConnection = nil
	end
	if HonchoAutoDepositConnection then
		HonchoAutoDepositConnection:Disconnect()
		HonchoAutoDepositConnection = nil
	end
	for _, Object in pairs(HonchoESPObjects) do
		if Object and Object.Parent then
			Functions.RemoveESP(Object)
		end
	end
	table.clear(HonchoESPObjects)
	table.clear(HonchoProcessedRooms)
	table.clear(HonchoDepositCache)
end

Toggles.HonchoCorrectBoxESP:OnChanged(function(Value)
	ClearHonchoESP()
	if not Value then return end
	-- DontGroup
	local CurrentRooms = workspace:FindFirstChild("CurrentRooms")
	if not CurrentRooms then return end

	local function GetESPColor()
		return (Options.HonchoBoxESPColor and Options.HonchoBoxESPColor.Value) or Color3.fromRGB(0, 255, 0)
	end

	local function AddHonchoESP(Object, Text)
		Functions.AddESP({ Object = Object, Text = Text, Color = GetESPColor() }, true)
		HonchoESPObjects[#HonchoESPObjects + 1] = Object
		Object.Destroying:Once(function()
			Functions.RemoveESP(Object)
			local pos = table.find(HonchoESPObjects, Object)
			if pos then table.remove(HonchoESPObjects, pos) end
		end)
	end

	local function ProcessHonchoRoom(Room)
		if not tonumber(Room.Name) or not Room.Parent or HonchoProcessedRooms[Room] then return end
		HonchoProcessedRooms[Room] = true
		task.wait(3)
		if not Toggles.HonchoCorrectBoxESP.Value or not Room.Parent then
			HonchoProcessedRooms[Room] = nil
			return
		end
		local HonchoRoom = Room:FindFirstChild("ArchivesHonchoRoom", true)
		if not HonchoRoom then
			HonchoProcessedRooms[Room] = nil
			return
		end
		local BoxIDs = {}
		local RoomNumber = tonumber(Room.Name)
		for _, Desc in ipairs(Room:GetDescendants()) do
			local name = Desc.Name
			if name == "ArchivesPackageDeposit" or name:match("^ArchivesPackageDeposit") then
				local id = Desc:GetAttribute("BoxID")
				if id ~= nil then
					local idStr = tostring(id)
					BoxIDs[idStr] = true
					HonchoDepositCache[idStr] = Desc
					AddHonchoESP(Desc, "存入 (" .. idStr .. ")")
					Desc.Destroying:Once(function()
						if HonchoDepositCache[idStr] == Desc then
							HonchoDepositCache[idStr] = nil
						end
					end)
				end
			end
		end
		if not next(BoxIDs) then
			HonchoProcessedRooms[Room] = nil
			return
		end
		for _, Child in ipairs(HonchoRoom:GetDescendants()) do
			if Child.Name == "ArchivesStorageBox" then
				local ToolBoxID = Child:GetAttribute("Tool_BoxID")
				if ToolBoxID ~= nil and BoxIDs[tostring(ToolBoxID)] then
					if not Child:GetAttribute("ParentRoom") then
						Child:SetAttribute("ParentRoom", RoomNumber)
					end
					Child.Name = "ArchivesStorageBoxCorrect"
					AddHonchoESP(Child, "正确的箱子 (" .. tostring(ToolBoxID) .. ")")
				end
			end
		end
	end

	for _, Room in ipairs(CurrentRooms:GetChildren()) do
		task.spawn(ProcessHonchoRoom, Room)
	end

	HonchoCorrectBoxConnection = CurrentRooms.ChildAdded:Connect(function(Room)
		task.spawn(ProcessHonchoRoom, Room)
	end)

	local lastCheck = 0
	HonchoAutoDepositConnection = game:GetService("RunService").Heartbeat:Connect(function()
		if not Toggles.HonchoCorrectBoxESP.Value then return end
		local now = os.clock()
		if now - lastCheck < 0.1 then return end
		lastCheck = now
		local Character = LocalPlayer and LocalPlayer.Character
		local HumanoidRootPart = Character and Character:FindFirstChild("HumanoidRootPart")
		if not Character or not HumanoidRootPart then return end
		local BoxCandidates = {}
		for _, Object in ipairs(Character:GetChildren()) do
			if (Object:IsA("Tool") or Object:IsA("Model")) and (Object.Name == "ArchivesStorageBox" or Object.Name == "ArchivesStorageBoxCorrect") then
				BoxCandidates[#BoxCandidates + 1] = Object
			end
		end
		local Drops = workspace:FindFirstChild("Drops")
		if Drops then
			for _, Object in ipairs(Drops:GetChildren()) do
				if Object.Name == "ArchivesStorageBox" or Object.Name == "ArchivesStorageBoxCorrect" then
					BoxCandidates[#BoxCandidates + 1] = Object
				end
			end
		end
		for _, Box in ipairs(BoxCandidates) do
			if not (Box and Box.Parent) then continue end
			local BoxID = Box:GetAttribute("Tool_BoxID") or Box:GetAttribute("BoxID")
			if BoxID == nil then continue end
			local Deposit = HonchoDepositCache[tostring(BoxID)]
			if not Deposit or not Deposit.Parent then continue end
			if Box.Parent == Drops and not Box:GetAttribute("HonchoCorrectESP") then
				Box:SetAttribute("HonchoCorrectESP", true)
				AddHonchoESP(Box, "Correct Box (" .. tostring(BoxID) .. ")")
			end
			if Box.Parent == Character then
				local DepositPart = Deposit:IsA("BasePart") and Deposit or Deposit:FindFirstChildWhichIsA("BasePart", true)
				if DepositPart and (HumanoidRootPart.Position - DepositPart.Position).Magnitude <= 10 then
					local Prompt = Deposit:FindFirstChildWhichIsA("ProximityPrompt", true)
					if Prompt then
						fireproximityprompt(Prompt)
					end
				end
			end
		end
	end)
end)


Groupboxes.Archives_Bypasses = Tabs.Archives:AddLeftGroupbox("绕过")
Groupboxes.Archives_Bypasses:AddToggle("BypassWater", { Text = "绕过 带电水", Default = false, Tooltip = "免受电水伤害" })
Groupboxes.Archives_Bypasses:AddToggle("BypassAlma", { Text = "绕过 Alma", Default = false, Tooltip = "阻止 Alma 刷新" })
Groupboxes.Archives_Bypasses:AddToggle("BypassDrones", { Text = "绕过 Drones", Default = false, Tooltip = "阻止 Drones 攻击你" })
Groupboxes.Archives_Bypasses:AddToggle("AntiScribbles", { Text = "绕过 Scribbles", Default = false, Tooltip = "阻止 Scribbles 攻击你" })

Groupboxes.Archives_Experimental = Tabs.Archives:AddLeftGroupbox("插件")

Toggles.AntiClosetTrash:OnChanged(function(Value)
	if AntiClosetTrash_Connection then
		AntiClosetTrash_Connection:Disconnect()
		AntiClosetTrash_Connection = nil
	end
	if not Value then return end
	AntiClosetTrash_Connection = workspace.ChildAdded:Connect(function(Child)
		if not Toggles.AntiClosetTrash.Value then return end
		local Name = Child.Name
		if Name:sub(1, 6) == "Binder" or Name:sub(1, 4) == "Shoe" or Name:sub(1, 5) == "Shelf" then
			Child:Destroy()
		end
	end)
end)

Toggles.AntiRansom:OnChanged(function(Value)
	if AntiRansom_Connection then
		AntiRansom_Connection:Disconnect()
		AntiRansom_Connection = nil
	end
	if not Value then return end
	AntiRansom_Connection = workspace.ChildAdded:Connect(function(Child)
		if Child.Name == "Ransom" and Toggles.AntiRansom.Value then
			Child:Destroy()
			print("Ransom gone hehehehehehehehe")
		end
	end)
end)

Toggles.ForgetMeNotSolver:OnChanged(function(Value)
	if ForgetMeNotConnection then
		ForgetMeNotConnection:Disconnect()
		ForgetMeNotConnection = nil
	end
	table.clear(ForgetMeNotProcessing)
	table.clear(ForgetMeNotNotified)
	ForgetMeNotToken = ForgetMeNotToken + (1)

	if not Value then
		return
	end

	local Token = ForgetMeNotToken

	local function VineDoorStillPresent()
		local LiveRooms = workspace:FindFirstChild("CurrentRooms")
		if not LiveRooms then
			return false
		end

		for _, Room in ipairs(LiveRooms:GetChildren()) do
			if tonumber(Room.Name) and Room:FindFirstChild("ForgetMeNotVineDoors", true) then
				return true
			end
		end

		return false
	end

	local function StartVineDoorChain()
		if ForgetMeNotProcessing.Chain then
			return
		end
		ForgetMeNotProcessing.Chain = true

		task.spawn(function()
			while Toggles.ForgetMeNotSolver.Value and Token == ForgetMeNotToken do
				local Door, DoorNum = Functions.FindNextClosedDoor(tonumber(LatestRoom.Value) or 0)

				if not Door then
					break
				end

				local Opened = Functions.OpenDoorAndWait(Door, 12)

				if not VineDoorStillPresent() then
					break
				end

				if not Opened then
					task.wait(0.5)
				end
			end

			ForgetMeNotProcessing.Chain = nil
		end)
	end

	local function HookOpenedSignal(Object)
		if ForgetMeNotNotified[Object] then
			return
		end
		ForgetMeNotNotified[Object] = true

		local Conn
		Conn = Object:GetAttributeChangedSignal("Opened"):Connect(function()
			if Object:GetAttribute("Opened") ~= true then
				return
			end

			if Toggles.ForgetMeNotSolver.Value and Token == ForgetMeNotToken then
				StartVineDoorChain()
			end
		end)

		table.insert(Connections, Conn)
		Object.Destroying:Once(function()
			if Conn then
				Conn:Disconnect()
			end
		end)
	end

	local function ProcessVineModel(VineModel)
		if not VineModel or ForgetMeNotNotified[VineModel] then
			return
		end

		HookOpenedSignal(VineModel)

		for _, Desc in ipairs(VineModel:GetDescendants()) do
			if (Desc:IsA("Model") or Desc:IsA("BasePart"))
				and (Desc.Name == "Door" or Desc:GetAttribute("Opened") ~= nil)
			then
				HookOpenedSignal(Desc)
			end
		end

		VineModel.DescendantAdded:Connect(function(NewDesc)
			if not Toggles.ForgetMeNotSolver.Value or Token ~= ForgetMeNotToken then
				return
			end

			if NewDesc.Name == "Door" or NewDesc:GetAttribute("Opened") ~= nil then
				HookOpenedSignal(NewDesc)
			end
		end)
	end

	local function ScanExistingVineDoors()
		local LiveRooms = workspace:FindFirstChild("CurrentRooms")
		if not LiveRooms then
			return
		end

		for _, Room in ipairs(LiveRooms:GetChildren()) do
			if tonumber(Room.Name) then
				local Vine = Room:FindFirstChild("ForgetMeNotVineDoors", true)
				if Vine then
					ProcessVineModel(Vine)
				end
			end
		end
	end

	ScanExistingVineDoors()

	local LiveRoomsOnStart = workspace:FindFirstChild("CurrentRooms")
	if LiveRoomsOnStart then
		ForgetMeNotConnection = LiveRoomsOnStart.DescendantAdded:Connect(function(Added)
			if Added.Name == "ForgetMeNotVineDoors"
				and Toggles.ForgetMeNotSolver.Value and Token == ForgetMeNotToken then
				task.spawn(ProcessVineModel, Added)
			end
		end)
	end
end)

Toggles.BypassWater:OnChanged(function(Value)
	Functions.Notify({ Title = "注意：位置欺骗会使此功能失效！" })

	if WaterBypassConnection then
		WaterBypassConnection:Disconnect()
		WaterBypassConnection = nil
	end

	if not Value then
		for _, WaterBypassPart in pairs(WaterParts) do
			if WaterBypassPart then
				WaterBypassPart:Destroy()
			end
		end
		table.clear(WaterParts)
		return
	end
	-- DontGroup
	local CurrentRooms = workspace.CurrentRooms

	local function ProcessWaterBypassRoom(WaterBypassRoom)
		if not tonumber(WaterBypassRoom.Name) then return end

		task.wait(3)

		local WaterBypassWater = WaterBypassRoom:FindFirstChild("Water")
		if not WaterBypassWater or WaterParts[WaterBypassWater] then return end

		local WaterBypassPart = Instance.new("Part")
		WaterBypassPart.Name = "WaterBypass"
		WaterBypassPart.Anchored = true
		WaterBypassPart.CanCollide = true
		WaterBypassPart.CanTouch = false
		WaterBypassPart.CanQuery = false
		WaterBypassPart.Transparency = 0.25
		WaterBypassPart.Color = Color3.fromRGB(0, 150, 255)
		WaterBypassPart.Material = Enum.Material.ForceField

		local WaterBypassSize, WaterBypassCFrame
		if WaterBypassWater:IsA("BasePart") then
			WaterBypassSize = WaterBypassWater.Size
			WaterBypassCFrame = WaterBypassWater.CFrame
		elseif WaterBypassWater:IsA("Model") then
			WaterBypassCFrame, WaterBypassSize = WaterBypassWater:GetBoundingBox()
		else
			WaterBypassSize = Vector3.new(10, 1.5, 10)
			WaterBypassCFrame = WaterBypassWater:GetPivot()
		end

		WaterBypassPart.Size = WaterBypassSize + Vector3.new(0, 0.5, 0)
		WaterBypassPart.CFrame = WaterBypassCFrame * CFrame.new(0, 0.25, 0)

		if WaterBypassPart.Size.Y > 3 then
			WaterBypassPart:Destroy()
			Functions.Notify({ Title = "已移除防带电水模型：防止卡死" })
			return
		end

		WaterBypassPart.Parent = WaterBypassRoom
		WaterParts[WaterBypassWater] = WaterBypassPart
	end

	local WaterBypassLatestRoomNumber = tonumber(LatestRoom.Value) or 0
	for WaterBypassRoomNumber = math.max(0, WaterBypassLatestRoomNumber - 4), WaterBypassLatestRoomNumber do
		local WaterBypassRoom = CurrentRooms:FindFirstChild(tostring(WaterBypassRoomNumber))
		if WaterBypassRoom then
			task.spawn(ProcessWaterBypassRoom, WaterBypassRoom)
		end
	end

	WaterBypassConnection = CurrentRooms.ChildAdded:Connect(function(WaterBypassRoom)
		task.spawn(ProcessWaterBypassRoom, WaterBypassRoom)
	end)
end)

Toggles.BypassAlma:OnChanged(function(Value)
	if AlmaConnection then
		AlmaConnection:Disconnect()
		AlmaConnection = nil
	end
	if Value then
		for _, child in ipairs(workspace:GetChildren()) do
			if child.Name == "Alma" then child:Destroy() end
		end
		AlmaConnection = workspace.ChildAdded:Connect(function(child)
			if child.Name == "Alma" then child:Destroy() end
		end)
	end
end)

Toggles.AntiScribbles:OnChanged(function(Value)
	if AntiScribbles_Connection then
		AntiScribbles_Connection:Disconnect()
		AntiScribbles_Connection = nil
	end
	if not Value then return end
	AntiScribbles_Connection = workspace.ChildAdded:Connect(function(Child)
		if Child.Name == "Scribbles" and Toggles.AntiScribbles.Value then
			local ExploitSribbleWarning = Child:FindFirstChild("IfYoureExploitingDeleteThis")
			if ExploitSribbleWarning then ExploitSribbleWarning:Destroy() end
		end
	end)
end)

Toggles.BypassDrones:OnChanged(function(Value)
	local RS = game:GetService("ReplicatedStorage")
	local function ProcessDrones(drones)
		local WalkedInto = drones:FindFirstChild("WalkedInto") or drones:WaitForChild("WalkedInto", 3)
		if WalkedInto and not DroneWalkedIntoParents[WalkedInto] then
			DroneWalkedIntoParents[WalkedInto] = drones
			WalkedInto.Parent = RS
		end
	end
	if Value then
		for _, child in ipairs(workspace:GetChildren()) do
			if child.Name == "Drones" then ProcessDrones(child) end
		end
		if DroneConnection then DroneConnection:Disconnect() end
		DroneConnection = workspace.ChildAdded:Connect(function(child)
			if child.Name == "Drones" then ProcessDrones(child) end
		end)
	else
		for WalkedInto, originalParent in pairs(DroneWalkedIntoParents) do
			if WalkedInto and WalkedInto.Parent and originalParent and originalParent.Parent then
				WalkedInto.Parent = originalParent
			end
		end
		table.clear(DroneWalkedIntoParents)
		if DroneConnection then
			DroneConnection:Disconnect()
			DroneConnection = nil
		end
	end
end)

Groupboxes.Stairwell_Misc = Tabs.Stairwell:AddLeftGroupbox("功能 / 绕过 / 杂项")



Groupboxes.Stairwell_Misc:AddDivider()
Groupboxes.Stairwell_Misc:AddToggle("BypassNoise", { Text = "Noise TV破坏", Default = false, Tooltip = "在 Noise 拿电视时将其破坏" })
Groupboxes.Stairwell_Misc:AddToggle("AntiNoise", { Text = ".绕过 Noise", Default = false, Tooltip = "移动时不发出声音（对游戏隐藏你的移动）" })


Groupboxes.Stairwell_Misc:AddToggle("DroppedItemValue", { Text = "物品数量", Default = false, Tooltip = "显示掉落物数量" })

Groupboxes.Stairwell_Misc:AddToggle("KillAllWithCart", {
	Text = "击杀所有人（需要 ≥1 辆购物车）",
	Default = false,
})
Groupboxes.Stairwell_Misc:AddToggle("FlingCreak", {
	Text = "卡出 Creak（需要 ≥5 辆购物车）",
	Default = false,
	ToolTip = "DONT TOUCH THE CARTS URSELF, U WILL DIE"
})
Groupboxes.Stairwell_Misc:AddToggle("CreakAggressionMeter", {
    Text = "Creak 攻击欲望条",
    Default = false,
    Tooltip = "在 Creak 头顶显示攻击欲望"
})

local CreakAggressionMetersTable = {}
local CreakAggressionCamera = Workspace.CurrentCamera
local CreakAggressionChildAddedConnection = nil

local function CleanupCreakAggressionMeter(CreakModel)
    local CreakMeterData = CreakAggressionMetersTable[CreakModel]
    if not CreakMeterData then return end

    CreakAggressionMetersTable[CreakModel] = nil

    if CreakMeterData.RenderConnection then
        CreakMeterData.RenderConnection:Disconnect()
    end
    if CreakMeterData.DestroyConnection then
        CreakMeterData.DestroyConnection:Disconnect()
    end

    for _, CreakDrawingObject in ipairs(CreakMeterData.Drawings) do
        pcall(function() CreakDrawingObject:Remove() end)
    end
end

local function GetCreakAggressionValue(CreakModel)
    local CreakAnimator = CreakModel:FindFirstChildOfClass("Animator")
        or (CreakModel:FindFirstChild("AnimationController") and CreakModel.AnimationController:FindFirstChildOfClass("Animator"))
        or CreakModel:FindFirstChildOfClass("AnimationController")

    if not CreakAnimator then return nil end

    for _, CreakAnimationTrack in ipairs(CreakAnimator:GetPlayingAnimationTracks()) do
        if CreakAnimationTrack.Name == "CreakGraph" or (CreakAnimationTrack.Animation and CreakAnimationTrack.Animation.Name == "CreakGraph") then
            local CreakSuccess, CreakAggressionValue = pcall(CreakAnimationTrack.GetParameter, CreakAnimationTrack, "Aggression")
            if CreakSuccess and typeof(CreakAggressionValue) == "number" then
                return math.clamp(CreakAggressionValue, 0, 1)
            end
        end
    end
    return nil
end

local function CreateCreakAggressionDrawings()
    local CreakDrawingList = {}

    local function CreateCreakDrawing(CreakDrawingType)
        local CreakNewDrawing = Drawing.new(CreakDrawingType)
        table.insert(CreakDrawingList, CreakNewDrawing)
        return CreakNewDrawing
    end

    local CreakTitleText = CreateCreakDrawing("Text")
    CreakTitleText.Text = "攻击欲望 --%"
    CreakTitleText.Size = 16
    CreakTitleText.Font = Drawing.Fonts.Plex
    CreakTitleText.Color = Color3.fromRGB(255, 255, 255)
    CreakTitleText.Center = true
    CreakTitleText.Outline = true
    CreakTitleText.Visible = false

    local CreakBarBackground = CreateCreakDrawing("Square")
    CreakBarBackground.Size = Vector2.new(112, 6)
    CreakBarBackground.Filled = true
    CreakBarBackground.Color = Color3.fromRGB(58, 58, 64)
    CreakBarBackground.Transparency = 0.15
    CreakBarBackground.Visible = false

    local CreakBarFill = CreateCreakDrawing("Square")
    CreakBarFill.Size = Vector2.new(0, 6)
    CreakBarFill.Filled = true
    CreakBarFill.Visible = false

    return {
        Drawings = CreakDrawingList,
        TitleText = CreakTitleText,
        BarBackground = CreakBarBackground,
        BarFill = CreakBarFill
    }
end

local function AddCreakAggressionMeter(CreakModel)
    if not Toggles.CreakAggressionMeter.Value or CreakModel.Name ~= "Creak" or CreakAggressionMetersTable[CreakModel] then
        return
    end

    local CreakHeadPart = CreakModel:FindFirstChild("Head")
    if not CreakHeadPart or not CreakHeadPart:IsA("BasePart") then return end

    local CreakMeterData = CreateCreakAggressionDrawings()
    CreakAggressionMetersTable[CreakModel] = CreakMeterData

    CreakMeterData.RenderConnection = RunService.RenderStepped:Connect(function()
        if not Toggles.CreakAggressionMeter.Value or not CreakModel.Parent or not CreakHeadPart.Parent then
            CleanupCreakAggressionMeter(CreakModel)
            return
        end

        if not CreakAggressionCamera or not CreakAggressionCamera.Parent then
            CreakAggressionCamera = Workspace.CurrentCamera
            if not CreakAggressionCamera then return end
        end

        local CreakScreenPosition, CreakIsOnScreen = CreakAggressionCamera:WorldToViewportPoint(CreakHeadPart.Position + Vector3.new(0, 1.85, 0))
        if not (CreakIsOnScreen and CreakScreenPosition.Z > 0) then
            CreakMeterData.TitleText.Visible = false
            CreakMeterData.BarBackground.Visible = false
            CreakMeterData.BarFill.Visible = false
            return
        end

        CreakMeterData.TitleText.Position = Vector2.new(CreakScreenPosition.X, CreakScreenPosition.Y - 28)
        CreakMeterData.BarBackground.Position = Vector2.new(CreakScreenPosition.X - 56, CreakScreenPosition.Y - 6)
        CreakMeterData.BarFill.Position = CreakMeterData.BarBackground.Position

        local CreakAggressionValue = GetCreakAggressionValue(CreakModel)

        if not CreakAggressionValue then
            CreakMeterData.TitleText.Text = "攻击欲望 --%"
            CreakMeterData.TitleText.Color = Color3.fromRGB(200, 200, 200)
            CreakMeterData.BarFill.Size = Vector2.new(0, 6)
            CreakMeterData.TitleText.Visible = true
            CreakMeterData.BarBackground.Visible = true
            CreakMeterData.BarFill.Visible = false
            return
        end

        CreakMeterData.TitleText.Text = "攻击欲望 " .. math.floor(CreakAggressionValue * 100 + 0.5) .. "%"
        CreakMeterData.TitleText.Color = Color3.fromRGB(255, 255, 255)
        CreakMeterData.BarFill.Size = Vector2.new(112 * CreakAggressionValue, 6)
        CreakMeterData.BarFill.Color = Color3.fromRGB(70, 220, 100):Lerp(Color3.fromRGB(255, 55, 55), CreakAggressionValue)
        CreakMeterData.TitleText.Visible = true
        CreakMeterData.BarBackground.Visible = true
        CreakMeterData.BarFill.Visible = true
    end)

    CreakMeterData.DestroyConnection = CreakModel.Destroying:Connect(function()
        CleanupCreakAggressionMeter(CreakModel)
    end)
end

local function StartCreakAggressionListener()
    if CreakAggressionChildAddedConnection then return end

    local CreakLiveEntitiesFolder = Workspace:FindFirstChild("LiveEntities")
    if not CreakLiveEntitiesFolder then return end

    CreakAggressionChildAddedConnection = CreakLiveEntitiesFolder.ChildAdded:Connect(function(CreakNewChild)
        if CreakNewChild.Name == "Creak" then
            AddCreakAggressionMeter(CreakNewChild)
        end
    end)
end

local function StopCreakAggressionListener()
    if CreakAggressionChildAddedConnection then
        CreakAggressionChildAddedConnection:Disconnect()
        CreakAggressionChildAddedConnection = nil
    end
end

Toggles.CreakAggressionMeter:OnChanged(function(CreakToggleEnabled)
    if CreakToggleEnabled then
        for _, CreakEntityModel in ipairs(Objects.Entities or {}) do
            AddCreakAggressionMeter(CreakEntityModel)
        end

        local CreakLiveEntitiesFolder = Workspace:FindFirstChild("LiveEntities")
        local CreakExistingModel = CreakLiveEntitiesFolder and CreakLiveEntitiesFolder:FindFirstChild("Creak")
        if CreakExistingModel then
            AddCreakAggressionMeter(CreakExistingModel)
        end

        StartCreakAggressionListener()
    else
        StopCreakAggressionListener()

        for CreakEntityModel in pairs(CreakAggressionMetersTable) do
            CleanupCreakAggressionMeter(CreakEntityModel)
        end
    end
end)

Toggles.KillAllWithCart:OnChanged(function(KillAllWithCartState)
	if not KillAllWithCartState then return end

	local KillAllWithCartIndex = 1

	task.spawn(function()
		while Toggles.KillAllWithCart.Value do
			local KillAllWithCartCarts = {}
			for _, KillAllWithCartModel in ipairs(workspace.Misc:GetChildren()) do
				if KillAllWithCartModel.Name == "ShoppingCart" and KillAllWithCartModel:IsA("Model") then
					KillAllWithCartCarts[#KillAllWithCartCarts + 1] = KillAllWithCartModel
				end
			end

			local KillAllWithCartAlivePlayers = {}
			for _, KillAllWithCartPlayer in ipairs(game.Players:GetPlayers()) do
				if KillAllWithCartPlayer ~= game.Players.LocalPlayer and KillAllWithCartPlayer.Character then
					local KillAllWithCartHumanoid = KillAllWithCartPlayer.Character:FindFirstChildOfClass("Humanoid")
					if KillAllWithCartHumanoid and KillAllWithCartHumanoid.Health > 0 then
						KillAllWithCartAlivePlayers[#KillAllWithCartAlivePlayers + 1] = KillAllWithCartPlayer
					end
				end
			end

			if #KillAllWithCartCarts > 0 and #KillAllWithCartAlivePlayers > 0 then
				if KillAllWithCartIndex > #KillAllWithCartAlivePlayers then
					KillAllWithCartIndex = 1
				end
				local KillAllWithCartTarget = KillAllWithCartAlivePlayers[KillAllWithCartIndex]
				local KillAllWithCartTargetCFrame = KillAllWithCartTarget.Character:GetPivot()
				for KillAllWithCartCartIndex = 1, #KillAllWithCartCarts do
					KillAllWithCartCarts[KillAllWithCartCartIndex]:PivotTo(KillAllWithCartTargetCFrame)
				end
				KillAllWithCartIndex = KillAllWithCartIndex + 1
			end
			task.wait(0)
		end
	end)
end)

Toggles.FlingCreak:OnChanged(function(FlingCreakState)
	if not FlingCreakState then return end

	task.spawn(function()
		while Toggles.FlingCreak.Value do
			local creak = workspace:FindFirstChild("LiveEntities") and workspace.LiveEntities:FindFirstChild("Creak")
			if creak then
				local targetCFrame = creak:GetPivot()
				for _, model in ipairs(workspace.Misc:GetChildren()) do
					if model.Name == "ShoppingCart" and model:IsA("Model") then
						model:PivotTo(targetCFrame)
					end
				end
			end
			task.wait(0.10)
		end
	end)
end)




Groupboxes.Stairwell_Misc:AddDivider()


Groupboxes.Stairwell_Misc:AddToggle("DisableStairwellCrusherCollision", {
	Text = "禁用 粉压机",
	Default = false,
})
Groupboxes.Stairwell_Misc:AddToggle("DeleteStairwellCrusherExceptBasicWall", {
	Text = "删除 粉压机",
	Default = false,
})
Groupboxes.Stairwell_Misc:AddToggle("MeldRemover", {
	Text = "移除 Meld",
	Default = false,
})

Groupboxes.Stairwell_Misc:AddToggle("StairwellLandingSpam", {
	Text = "传送至垃圾桶并丢弃垃圾",
	Tooltip = "可与环绕功能配合，或收集所有掉落物",
	Default = false,
})

Toggles.DisableStairwellCrusherCollision:OnChanged(function(DisableStairwellCrusherCollisionState)
	if not DisableStairwellCrusherCollisionState then return end

	task.spawn(function()
		while Toggles.DisableStairwellCrusherCollision.Value do
			for _, DisableStairwellCrusherRoom in ipairs(workspace.CurrentRooms:GetChildren()) do
				local DisableStairwellCrusherAssets = DisableStairwellCrusherRoom:FindFirstChild("Assets")
				if DisableStairwellCrusherAssets then
					for _, DisableStairwellCrusherContainer in ipairs(DisableStairwellCrusherAssets:GetChildren()) do
						if DisableStairwellCrusherContainer.Name == "StairwellCrusherContainer1" then
							for _, DisableStairwellCrusherDescendant in ipairs(DisableStairwellCrusherContainer:GetDescendants()) do
								if DisableStairwellCrusherDescendant:IsA("BasePart") and DisableStairwellCrusherDescendant.CanCollide then
									local DisableStairwellCrusherUnderBasicWall = false
									local DisableStairwellCrusherParent = DisableStairwellCrusherDescendant.Parent
									while DisableStairwellCrusherParent and DisableStairwellCrusherParent ~= DisableStairwellCrusherContainer do
										if DisableStairwellCrusherParent.Name == "BasicWall" then
											DisableStairwellCrusherUnderBasicWall = true
											break
										end
										DisableStairwellCrusherParent = DisableStairwellCrusherParent.Parent
									end
									if not DisableStairwellCrusherUnderBasicWall then
										DisableStairwellCrusherDescendant.CanCollide = false
									end
								end
							end
						end

						local DisableStairwellCrusher = DisableStairwellCrusherContainer:FindFirstChild("StairwellCrusher")
						if DisableStairwellCrusher then
							local DisableStairwellCrusherOuterTrigger = DisableStairwellCrusher:FindFirstChild("OuterTrigger")
							local DisableStairwellCrusherCoreTrigger = DisableStairwellCrusher:FindFirstChild("CoreTrigger")
							if DisableStairwellCrusherOuterTrigger then
								DisableStairwellCrusherOuterTrigger:Destroy()
							end
							if DisableStairwellCrusherCoreTrigger then
								DisableStairwellCrusherCoreTrigger:Destroy()
							end
						end
					end
				end
			end
			task.wait(0.5)
		end
	end)
end)
Toggles.DeleteStairwellCrusherExceptBasicWall:OnChanged(function(DeleteStairwellCrusherExceptBasicWallState)
	if not DeleteStairwellCrusherExceptBasicWallState then return end

	task.spawn(function()
		while Toggles.DeleteStairwellCrusherExceptBasicWall.Value do
			for _, DeleteStairwellCrusherRoom in ipairs(workspace.CurrentRooms:GetChildren()) do
				local DeleteStairwellCrusherAssets = DeleteStairwellCrusherRoom:FindFirstChild("Assets")
				if DeleteStairwellCrusherAssets then
					for _, DeleteStairwellCrusherContainer in ipairs(DeleteStairwellCrusherAssets:GetChildren()) do
						if DeleteStairwellCrusherContainer.Name == "StairwellCrusherContainer1" then
							local DeleteStairwellCrusherToDestroy = {}
							for _, DeleteStairwellCrusherDescendant in ipairs(DeleteStairwellCrusherContainer:GetDescendants()) do
								local DeleteStairwellCrusherUnderBasicWall = false
								local DeleteStairwellCrusherParent = DeleteStairwellCrusherDescendant.Parent
								while DeleteStairwellCrusherParent and DeleteStairwellCrusherParent ~= DeleteStairwellCrusherContainer do
									if DeleteStairwellCrusherParent.Name == "BasicWall" then
										DeleteStairwellCrusherUnderBasicWall = true
										break
									end
									DeleteStairwellCrusherParent = DeleteStairwellCrusherParent.Parent
								end
								if not DeleteStairwellCrusherUnderBasicWall and DeleteStairwellCrusherDescendant.Name ~= "BasicWall" then
									DeleteStairwellCrusherToDestroy[#DeleteStairwellCrusherToDestroy + 1] = DeleteStairwellCrusherDescendant
								end
							end
							for _, DeleteStairwellCrusherInstance in ipairs(DeleteStairwellCrusherToDestroy) do
								if DeleteStairwellCrusherInstance and DeleteStairwellCrusherInstance.Parent then
									DeleteStairwellCrusherInstance:Destroy()
								end
							end
						end
					end
				end
			end
			task.wait(0.5)
		end
	end)
end)

Toggles.MeldRemover:OnChanged(function(State)
	if not State then return end
	task.spawn(function()
		while Toggles.MeldRemover.Value do
			for _, room in pairs(workspace.CurrentRooms:GetChildren()) do
				for _, folderName in ipairs({"Assets", "Parts"}) do
					local folder = room:FindFirstChild(folderName)
					if folder then
						for _, child in ipairs(folder:GetChildren()) do
							if child.Name == "MeldWall"
								or child.Name == "Boleahghth29tdgfhy2thuy2htuu259uhh3u" -- no qeustions asked
							then
								child:Destroy()
							end
						end
					end
				end
				for _, name in ipairs({"MeldData", "MeldPads", "Meldview", "Meld"}) do
					local obj = room:FindFirstChild(name)
					if obj and obj:IsA("Folder") then
						obj:Destroy()
					end
				end
			end
			task.wait(0.5)
		end
	end)
end)




local StairwellLandingToken = 0

Toggles.StairwellLandingSpam:OnChanged(function(Value)
	StairwellLandingToken = StairwellLandingToken + (1)

	if not Value then
		return
	end

	local CurrentToken = StairwellLandingToken

	task.spawn(function()
		-- DontGroup
		local CurrentRooms = workspace.CurrentRooms
		local LocalPlayer = Services.Players.LocalPlayer

		while Toggles.StairwellLandingSpam.Value and CurrentToken == StairwellLandingToken do
			local StairwellModels = {}

			for _, Room in ipairs(CurrentRooms:GetChildren()) do
				local StairwellLandingLogic = Room:FindFirstChild("StairwellLandingLogic")

				if StairwellLandingLogic then
					for _, Model in ipairs(StairwellLandingLogic:GetChildren()) do
						if Model:IsA("Model") then
							local Prompts = {}

							for _, Object in ipairs(Model:GetDescendants()) do
								if Object:IsA("ProximityPrompt") then
									Prompts[#Prompts + 1] = Object
								end
							end

							if #Prompts > 0 then
								StairwellModels[#StairwellModels + 1] = {
									Model = Model,
									Prompts = Prompts,
								}
							end
						end
					end
				end
			end

			table.sort(StairwellModels, function(First, Second)
				local FirstRoom = First.Model.Parent and First.Model.Parent.Parent
				local SecondRoom = Second.Model.Parent and Second.Model.Parent.Parent

				return (tonumber(FirstRoom and FirstRoom.Name) or math.huge) <
					(tonumber(SecondRoom and SecondRoom.Name) or math.huge)
			end)

			for _, Data in ipairs(StairwellModels) do
				if not Toggles.StairwellLandingSpam.Value or CurrentToken ~= StairwellLandingToken then
					break
				end

				local Model = Data.Model

				while Model.Parent
					and Model:IsDescendantOf(workspace)
					and Toggles.StairwellLandingSpam.Value
					and CurrentToken == StairwellLandingToken do

					local Character = LocalPlayer.Character
					local HumanoidRootPart = Character and Character:FindFirstChild("HumanoidRootPart")

					if HumanoidRootPart then
						HumanoidRootPart.CFrame = Model:GetPivot() + Vector3.new(0, 5, 0)

						for Index = 1, #Data.Prompts do
							local Prompt = Data.Prompts[Index]

							if Prompt.Parent and Prompt.Enabled and fireproximityprompt then
								fireproximityprompt(Prompt)
							end
						end

						if keypress and keyrelease then
							keypress(0x58)
							task.wait(0.03)
							keyrelease(0x58)
						elseif Abysall
							and Abysall.Environment
							and Abysall.Environment.keypress
							and Abysall.Environment.keyrelease then

							Abysall.Environment.keypress(0x58)
							task.wait(0.03)
							Abysall.Environment.keyrelease(0x58)
						end
					end

					Services.RunService.Heartbeat:Wait()
				end
			end

			Services.RunService.Heartbeat:Wait()
		end
	end)
end)


Groupboxes.Stairwell_Misc:AddDivider()

Groupboxes.Stairwell_Misc:AddButton("TP Shopping Carts To Player", function()
	local ShoppingCartTargetName = Options.ShoppingCartTarget.Value
	local ShoppingCartTargetPlayer = game.Players:FindFirstChild(ShoppingCartTargetName)
	if not ShoppingCartTargetPlayer or not ShoppingCartTargetPlayer.Character then return end
	local ShoppingCartTargetCFrame = ShoppingCartTargetPlayer.Character:GetPivot()
	for _, ShoppingCartModel in ipairs(workspace.Misc:GetChildren()) do
		if ShoppingCartModel.Name == "ShoppingCart" and ShoppingCartModel:IsA("Model") then
			ShoppingCartModel:PivotTo(ShoppingCartTargetCFrame)
		end
	end
end)

Groupboxes.Stairwell_Misc:AddDropdown("ShoppingCartTarget", {
	Text = "购物车目标",
	Values = (function()
		local ShoppingCartPlayerNames = {}
		for _, ShoppingCartPlayer in ipairs(game.Players:GetPlayers()) do
			ShoppingCartPlayerNames[#ShoppingCartPlayerNames + 1] = ShoppingCartPlayer.Name
		end
		return ShoppingCartPlayerNames
	end)(),
	Default = game.Players.LocalPlayer.Name,
})

Groupboxes.Stairwell_Misc:AddButton("Refresh Players", function()
	local ShoppingCartPlayerNames = {}
	for _, ShoppingCartPlayer in ipairs(game.Players:GetPlayers()) do
		ShoppingCartPlayerNames[#ShoppingCartPlayerNames + 1] = ShoppingCartPlayer.Name
	end
	Options.ShoppingCartTarget:SetValues(ShoppingCartPlayerNames)
end)

Groupboxes.Stairwell_Experimental = Tabs.Stairwell:AddRightGroupbox("实验")


local function TPDropsToNearestGrinder()
    local TPDropsToNearestGrinderDropsFolder =
        workspace:FindFirstChild("Drops")

    local TPDropsToNearestGrinderRootPart =
        Character and Character:FindFirstChild("HumanoidRootPart")

    if not TPDropsToNearestGrinderDropsFolder
        or not TPDropsToNearestGrinderRootPart
        or not CurrentRooms then
        return
    end

    local TPDropsToNearestGrinderPlayerPosition =
        TPDropsToNearestGrinderRootPart.Position

    local TPDropsToNearestGrinderNearestGrinder = nil
    local TPDropsToNearestGrinderNearestDistance = math.huge

    for _, TPDropsToNearestGrinderRoom in
        ipairs(CurrentRooms:GetChildren()) do

        local TPDropsToNearestGrinderScrapper =
            TPDropsToNearestGrinderRoom:FindFirstChild(
                "StairwellScrapper",
                true
            )

        if TPDropsToNearestGrinderScrapper then
            for _, TPDropsToNearestGrinderObject in
                ipairs(TPDropsToNearestGrinderScrapper:GetDescendants()) do

                if TPDropsToNearestGrinderObject.Name == "Grinder1"
                    and (
                        TPDropsToNearestGrinderObject:IsA("Model")
                        or TPDropsToNearestGrinderObject:IsA("BasePart")
                    ) then

                    local TPDropsToNearestGrinderPosition =
                        TPDropsToNearestGrinderObject:GetPivot().Position

                    local TPDropsToNearestGrinderDistance =
                        (
                            TPDropsToNearestGrinderPlayerPosition
                            - TPDropsToNearestGrinderPosition
                        ).Magnitude

                    if TPDropsToNearestGrinderDistance
                        < TPDropsToNearestGrinderNearestDistance then

                        TPDropsToNearestGrinderNearestDistance =
                            TPDropsToNearestGrinderDistance

                        TPDropsToNearestGrinderNearestGrinder =
                            TPDropsToNearestGrinderObject
                    end
                end
            end
        end
    end

    if not TPDropsToNearestGrinderNearestGrinder then
        return
    end

    local TPDropsToNearestGrinderCFrame =
        TPDropsToNearestGrinderNearestGrinder:GetPivot()

    for _, TPDropsToNearestGrinderDropItem in
        ipairs(TPDropsToNearestGrinderDropsFolder:GetChildren()) do

        if TPDropsToNearestGrinderDropItem:IsA("Model")
            or TPDropsToNearestGrinderDropItem:IsA("BasePart") then

            TPDropsToNearestGrinderDropItem:PivotTo(
                TPDropsToNearestGrinderCFrame
            )
        end
    end
end

Groupboxes.Stairwell_Experimental:AddButton({
    Text = "传送所有掉落物到最近粉碎机",
    Func = TPDropsToNearestGrinder,
    DoubleClick = false,
    Tooltip = "把所有掉落物传送到离你最近的粉碎机",
})

local function BringDroppedItems()
	local workspaceDropsFolder = workspace:FindFirstChild("Drops")
	if LocalPlayer and LocalPlayer.Character then
		local playerHumanoidRootPart = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		if playerHumanoidRootPart and workspaceDropsFolder then
			for _, itemToBring in ipairs(workspaceDropsFolder:GetChildren()) do
				if itemToBring:IsA("Model") then
					itemToBring:PivotTo(playerHumanoidRootPart.CFrame)
				elseif itemToBring:IsA("BasePart") then
					itemToBring.CFrame = playerHumanoidRootPart.CFrame
				end
			end
		end
	end
end

Groupboxes.Stairwell_Experimental:AddButton({
	Text = "收集道具",
	Func = function() BringDroppedItems() end,
	DoubleClick = false,
	Tooltip = "收集所有道具"
})

Groupboxes.Stairwell_Experimental:AddToggle("EnableDroppedItemsInterval", {
	Text = "启用间隔收集",
	Default = false,
	Tooltip = "按所选间隔自动收集道具"
})

Groupboxes.Stairwell_Experimental:AddSlider("DroppedItemsInterval", {
	Text = "收集间隔",
	Default = 1,
	Min = 0,
	Max = 60,
	Rounding = 1,
	Compact = false,
	Tooltip = "自动收集道具的频率"
})

Toggles.EnableDroppedItemsInterval:OnChanged(function(enabled)
	if enabled then
		if droppedItemsIntervalRunning then return end
		droppedItemsIntervalRunning = true
		task.spawn(function()
			while Toggles.EnableDroppedItemsInterval.Value do
				BringDroppedItems()
				local interval = Options.DroppedItemsInterval.Value
				if interval <= 0 then
					task.wait()
				else
					task.wait(interval)
				end
			end
			droppedItemsIntervalRunning = false
		end)
	end
end)

Groupboxes.Stairwell_Experimental:AddDivider()

Groupboxes.Stairwell_Experimental:AddToggle("OrbitDroppedItems", {
	Text = "道具环绕",
	Default = false,
	Tooltip = "让道具环绕你 每10秒拉近一次防止消失"
})

Groupboxes.Stairwell_Experimental:AddSlider("OrbitDroppedItemsHeight", {
	Text = "高度",
	Default = 2,
	Min = -20,
	Max = 20,
	Rounding = 1,
	Compact = false,
	Tooltip = "环绕高度"
})

Groupboxes.Stairwell_Experimental:AddSlider("OrbitDroppedItemsDistance", {
	Text = "距离",
	Default = 5,
	Min = 0,
	Max = 50,
	Rounding = 1,
	Compact = false,
	Tooltip = "环绕半径"
})

Groupboxes.Stairwell_Experimental:AddSlider("OrbitDroppedItemsSpeed", {
	Text = "速度",
	Default = 2,
	Min = 0,
	Max = 20,
	Rounding = 1,
	Compact = false,
	Tooltip = "环绕速度"
})

Toggles.OrbitDroppedItems:OnChanged(function(OrbitDroppedItemsEnabled)
	if OrbitDroppedItemsConnection then
		OrbitDroppedItemsConnection:Disconnect()
		OrbitDroppedItemsConnection = nil
	end
	if not OrbitDroppedItemsEnabled then return end
	OrbitDroppedItemsAngle = 0
	OrbitDroppedItemsLastTeleport = tick()
	OrbitDroppedItemsPauseUntil = 0
	OrbitDroppedItemsConnection = RunService.Heartbeat:Connect(function(OrbitDroppedItemsDeltaTime)
		if not LocalPlayer or not LocalPlayer.Character then return end
		local OrbitDroppedItemsHumanoidRootPart = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		local OrbitDroppedItemsDropsFolder = workspace:FindFirstChild("Drops")
		if not OrbitDroppedItemsHumanoidRootPart or not OrbitDroppedItemsDropsFolder then return end
		local OrbitDroppedItemsHeightValue = Options.OrbitDroppedItemsHeight.Value
		local OrbitDroppedItemsDistanceValue = Options.OrbitDroppedItemsDistance.Value
		local OrbitDroppedItemsSpeedValue = Options.OrbitDroppedItemsSpeed.Value
		local OrbitDroppedItemsCurrentTime = tick()
		local OrbitDroppedItemsList = {}
		for _, OrbitDroppedItemsObject in ipairs(OrbitDroppedItemsDropsFolder:GetChildren()) do
			if OrbitDroppedItemsObject:IsA("Model") or OrbitDroppedItemsObject:IsA("BasePart") then
				OrbitDroppedItemsList[#OrbitDroppedItemsList + 1] = OrbitDroppedItemsObject
			end
		end
		local OrbitDroppedItemsCount = #OrbitDroppedItemsList
		if OrbitDroppedItemsCount == 0 then return end
		if OrbitDroppedItemsCurrentTime - OrbitDroppedItemsLastTeleport >= 10 then
			OrbitDroppedItemsLastTeleport = OrbitDroppedItemsCurrentTime
			OrbitDroppedItemsPauseUntil = OrbitDroppedItemsCurrentTime + 2
			local OrbitDroppedItemsCenterPosition = OrbitDroppedItemsHumanoidRootPart.Position
			for _, OrbitDroppedItemsObject in ipairs(OrbitDroppedItemsList) do
				if OrbitDroppedItemsObject:IsA("Model") then
					OrbitDroppedItemsObject:PivotTo(CFrame.new(OrbitDroppedItemsCenterPosition))
				else
					OrbitDroppedItemsObject.CFrame = CFrame.new(OrbitDroppedItemsCenterPosition)
				end
			end
		end
		if OrbitDroppedItemsCurrentTime < OrbitDroppedItemsPauseUntil then return end
		OrbitDroppedItemsAngle = OrbitDroppedItemsAngle + (OrbitDroppedItemsDeltaTime * OrbitDroppedItemsSpeedValue)
		for OrbitDroppedItemsIndex, OrbitDroppedItemsObject in ipairs(OrbitDroppedItemsList) do
			local OrbitDroppedItemsObjectAngle = OrbitDroppedItemsAngle + ((OrbitDroppedItemsIndex - 1) / OrbitDroppedItemsCount) * math.pi * 2
			local OrbitDroppedItemsOffset = Vector3.new(
				math.cos(OrbitDroppedItemsObjectAngle) * OrbitDroppedItemsDistanceValue,
				OrbitDroppedItemsHeightValue,
				math.sin(OrbitDroppedItemsObjectAngle) * OrbitDroppedItemsDistanceValue
			)
			local OrbitDroppedItemsPosition = OrbitDroppedItemsHumanoidRootPart.Position + OrbitDroppedItemsOffset
			if OrbitDroppedItemsObject:IsA("Model") then
				OrbitDroppedItemsObject:PivotTo(CFrame.new(OrbitDroppedItemsPosition))
			else
				OrbitDroppedItemsObject.CFrame = CFrame.new(OrbitDroppedItemsPosition)
			end
		end
	end)
end)

Toggles.AntiNoise:OnChanged(function(value)
	for i = #Connections, 1, -1 do
		local conn = Connections[i]
		if conn and conn.Disconnect then
			conn:Disconnect()
		end
		table.remove(Connections, i)
	end
	if not value then return end
	local antiNoiseConn = RunService.PreSimulation:Connect(function(dt)
		if not value then return end
		if not LocalPlayer:GetAttribute("Alive") then return end
		local character = LocalPlayer.Character
		if not character then return end
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local camera = workspace.CurrentCamera
		if not rootPart or not humanoid or not camera then return end
		if humanoid.Health <= 0 then return end
		if rootPart.Anchored then return end
		local state = humanoid:GetState()
		if state == Enum.HumanoidStateType.Dead
			or state == Enum.HumanoidStateType.Ragdoll
			or state == Enum.HumanoidStateType.Climbing
			or state == Enum.HumanoidStateType.Swimming then
			return
		end
		humanoid.AutoRotate = false
		humanoid:Move(Vector3.zero, false)
		local inputVector = Controls:GetMoveVector()
		local inputMagnitude = inputVector.Magnitude
		if inputMagnitude <= 0 then
			rootPart.AssemblyLinearVelocity = Vector3.zero
			return
		end
		local cameraCFrame = camera.CFrame
		local cameraForward = Vector3.new(cameraCFrame.LookVector.X, 0, cameraCFrame.LookVector.Z)
		local cameraRight = Vector3.new(cameraCFrame.RightVector.X, 0, cameraCFrame.RightVector.Z)
		if cameraForward.Magnitude < 0.001 or cameraRight.Magnitude < 0.001 then return end
		cameraForward = cameraForward.Unit
		cameraRight = cameraRight.Unit
		local worldDirection = (cameraRight * inputVector.X) + (cameraForward * -inputVector.Z)
		if worldDirection.Magnitude <= 0 then return end
		worldDirection = worldDirection.Unit
		local finalSpeed = humanoid.WalkSpeed * math.clamp(inputMagnitude, 0, 1)
		local clampedDt = math.clamp(dt, 0, 1 / 30)
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.CFrame = rootPart.CFrame + (worldDirection * finalSpeed * clampedDt)
		rootPart.CFrame = CFrame.new(rootPart.Position, rootPart.Position + worldDirection)
	end)
	Connections[#Connections + 1] = antiNoiseConn
end)

Toggles.BypassNoise:OnChanged(function(value)
	for i = #Connections, 1, -1 do
		local existingConnection = Connections[i]
		if existingConnection and existingConnection.Disconnect then
			existingConnection:Disconnect()
		end
		table.remove(Connections, i)
	end

	if not value then return end

	local function checkBypassNoiseTvStand(targetTvStand)
		if not targetTvStand:IsA("Model") then return end
		if targetTvStand.Name ~= "TV_Stand" then return end

		local tvStandCurrentCFrame = targetTvStand:GetPivot()

		if tvStandCurrentCFrame.Position.Y > -119 then
			targetTvStand:PivotTo(CFrame.new(
				tvStandCurrentCFrame.Position.X,
				-120,
				tvStandCurrentCFrame.Position.Z
			))
		end
	end

	local bypassNoiseMiscFolder = workspace:FindFirstChild("Misc")
	if not bypassNoiseMiscFolder then return end

	local bypassNoiseMiscChildAddedConnection = bypassNoiseMiscFolder.ChildAdded:Connect(function(bypassNoiseNewChild)
		checkBypassNoiseTvStand(bypassNoiseNewChild)
	end)

	Connections[#Connections + 1] = bypassNoiseMiscChildAddedConnection

	for _, bypassNoiseMiscChild in ipairs(bypassNoiseMiscFolder:GetChildren()) do
		checkBypassNoiseTvStand(bypassNoiseMiscChild)
	end
end)

Toggles.DroppedItemValue:OnChanged(function(DroppedItemValue)
	local DroppedItemValueScreenGui = game:GetService("CoreGui"):FindFirstChild("DropsCoinCounter")
	if not DroppedItemValue then
		if DroppedItemValueScreenGui then DroppedItemValueScreenGui:Destroy() end
		return
	end
	local DroppedItemValueWorkspaceDrops = workspace:WaitForChild("Drops")
	if DroppedItemValueScreenGui then DroppedItemValueScreenGui:Destroy() end
	DroppedItemValueScreenGui = Instance.new("ScreenGui")
	DroppedItemValueScreenGui.Name = "DropsCoinCounter"
	DroppedItemValueScreenGui.ResetOnSpawn = false
	DroppedItemValueScreenGui.Parent = game:GetService("CoreGui")
	local DroppedItemValueCoinText = Instance.new("TextLabel")
	DroppedItemValueCoinText.Name = "CoinText"
	DroppedItemValueCoinText.AnchorPoint = Vector2.new(0.5, 0)
	DroppedItemValueCoinText.Position = UDim2.new(0.5, 0, 0.02, 0)
	DroppedItemValueCoinText.Size = UDim2.new(0, 250, 0, 40)
	DroppedItemValueCoinText.BackgroundTransparency = 1
	DroppedItemValueCoinText.Text = "物品: 0"
	DroppedItemValueCoinText.TextSize = 24
	DroppedItemValueCoinText.Font = Enum.Font.GothamBold
	DroppedItemValueCoinText.TextColor3 = Color3.fromRGB(255, 255, 255)
	DroppedItemValueCoinText.TextStrokeTransparency = 0.5
	DroppedItemValueCoinText.Parent = DroppedItemValueScreenGui
	local DroppedItemValueCountedDrops = {}
	task.spawn(function()
		while Toggles.DroppedItemValue.Value do
			for _, DroppedItemValueDrop in ipairs(DroppedItemValueWorkspaceDrops:GetChildren()) do
				if DroppedItemValueDrop:IsA("Model") and not DroppedItemValueCountedDrops[DroppedItemValueDrop] then
					DroppedItemValueDrop:SetAttribute("CoinsChecked", true)
					DroppedItemValueCountedDrops[DroppedItemValueDrop] = true
				end
			end
			for DroppedItemValueDrop in pairs(DroppedItemValueCountedDrops) do
				if not DroppedItemValueDrop.Parent or DroppedItemValueDrop.Parent ~= DroppedItemValueWorkspaceDrops then
					DroppedItemValueCountedDrops[DroppedItemValueDrop] = nil
				end
			end
			local DroppedItemValueTotalItems = 0
			for DroppedItemValueDrop in pairs(DroppedItemValueCountedDrops) do
				if DroppedItemValueDrop.Parent == DroppedItemValueWorkspaceDrops then
					DroppedItemValueTotalItems = DroppedItemValueTotalItems + (1)
				end
			end
			DroppedItemValueCoinText.Text = "Items: " .. DroppedItemValueTotalItems
			task.wait(1)
		end
		if DroppedItemValueScreenGui and DroppedItemValueScreenGui.Parent then
			DroppedItemValueScreenGui:Destroy()
		end
	end)
end)

-- Utility
Groupboxes.Utility_Info = Tabs.Utility:AddLeftGroupbox("房间副标题")
Groupboxes.Utility_Path = Tabs.Utility:AddRightGroupbox("下一扇门路径副标题")

local function UtilityFormatDoorNumber(RoomNumber)
	local Num = (tonumber(RoomNumber) or 0) + 1
	if Floor == "Mines" then
		Num = Num + (100)
	elseif Floor == "Backdoor" then
		Num = Num - (50)
	end
	return tostring(Num)
end

local function UtilityFindNextClosedDoor()
	local LiveCurrentRooms = workspace:FindFirstChild("CurrentRooms")
	if not LiveCurrentRooms then return nil, nil end
	local StartRoom = tonumber(LatestRoom.Value) or tonumber(LocalPlayer:GetAttribute("CurrentRoom")) or 0
	local BestDoor, BestNumber = nil, math.huge
	for _, Room in ipairs(LiveCurrentRooms:GetChildren()) do
		local RoomNum = tonumber(Room.Name)
		if RoomNum and RoomNum >= StartRoom and RoomNum < BestNumber then
			local Door = Room:FindFirstChild("Door")
			if Door and Door:IsA("Model") then
				local OpenAttr = Door:GetAttribute("Open")
				if OpenAttr == false or OpenAttr == nil then
					BestNumber = RoomNum
					BestDoor = Door
				end
			end
		end
	end
	return BestDoor, BestNumber
end

local DoorNumberLabel = Instance.new("TextLabel")
DoorNumberLabel.Name = "DoorNumberLabel"
DoorNumberLabel.AnchorPoint = Vector2.new(0.5, 0)
DoorNumberLabel.Position = UDim2.new(0.5, 0, 0, 14)
DoorNumberLabel.Size = UDim2.new(0, 420, 0, 42)
DoorNumberLabel.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
DoorNumberLabel.BackgroundTransparency = 0.55
DoorNumberLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
DoorNumberLabel.Font = Enum.Font.GothamBold
DoorNumberLabel.TextSize = 20
DoorNumberLabel.TextStrokeTransparency = 0.5
DoorNumberLabel.Text = "房间 -- | 门 --"
DoorNumberLabel.Visible = false
local DoorNumberCorner = Instance.new("UICorner")
DoorNumberCorner.CornerRadius = UDim.new(0, 10)
DoorNumberCorner.Parent = DoorNumberLabel
DoorNumberLabel.Parent = Container

Groupboxes.Utility_Info:AddToggle("ShowDoorNumberToggle", {
	Text = "显示当前门牌号", Default = false,
	Tooltip = "在屏幕顶部显示当前房间与下一扇门的门牌号"
})

Toggles.ShowDoorNumberToggle:OnChanged(function(Value)
	DoorNumberLabel.Visible = Value
	if not Value then
		DoorNumberLabel.Text = "房间 -- | 门 --"
	end
end)

task.spawn(function()
	while task.wait(0.5) do
		if Toggles.ShowDoorNumberToggle.Value then
			local CurrentRoom = tonumber(LocalPlayer:GetAttribute("CurrentRoom")) or tonumber(LatestRoom.Value) or 0
			local _, NextDoorRoomNum = UtilityFindNextClosedDoor()
			local Text = "房间 " .. tostring(CurrentRoom) .. " | 门 " .. UtilityFormatDoorNumber(CurrentRoom)
			if NextDoorRoomNum then
				Text = Text .. "  →  文本: " .. UtilityFormatDoorNumber(NextDoorRoomNum)
			end
			DoorNumberLabel.Text = Text
		end
	end
end)

Groupboxes.Utility_Path:AddToggle("NextDoorPathESP", {
	Text = "下一扇门路径 ESP", Default = false,
	Tooltip = "绘制到下一扇未开门的实时路径默认每秒重扫 在独立协程运行不卡顿"
})
Toggles.NextDoorPathESP:AddColorPicker("NextDoorPathESPColor", { Text = "路径颜色", Default = Color3.fromRGB(0, 255, 128), Transparency = 0 })
Groupboxes.Utility_Path:AddSlider("NextDoorPathScanRate", { Text = "扫描间隔（秒）", Min = 0.2, Max = 5, Default = 1, Rounding = 1, Compact = true })
Groupboxes.Utility_Path:AddSlider("NextDoorPathThickness", { Text = "线条粗细", Min = 0.05, Max = 1, Default = 0.2, Rounding = 2, Compact = true })
Groupboxes.Utility_Path:AddSlider("NextDoorPathTransparency", { Text = "路径透明度", Min = 0, Max = 1, Default = 0.25, Rounding = 2, Compact = true })

Globals.NextDoorPathFolder = Instance.new("Folder")
Globals.NextDoorPathFolder.Name = Abysall.ESPLibrary:GenerateRandomString()
Globals.NextDoorPathFolder.Parent = Services.Workspace

local NextDoorPathToken = 0

local function ClearNextDoorPath()
	if Globals.NextDoorPathFolder then
		Globals.NextDoorPathFolder:ClearAllChildren()
	end
end

Toggles.NextDoorPathESP:OnChanged(function(Value)
	NextDoorPathToken = NextDoorPathToken + (1)
	ClearNextDoorPath()
	if not Value then return end
	local Token = NextDoorPathToken

	task.spawn(function()
		while Toggles.NextDoorPathESP.Value and Token == NextDoorPathToken do
			local Character = LocalPlayer.Character
			local Root = Character and Character:FindFirstChild("HumanoidRootPart")
			local Door, DoorRoomNum = UtilityFindNextClosedDoor()

			if Root and Door and DoorRoomNum then
				local TargetPart = Door:FindFirstChild("Door") or Door.PrimaryPart or Door:FindFirstChildWhichIsA("BasePart", true)
				local TargetPos = TargetPart and TargetPart:IsA("BasePart") and TargetPart.Position or (TargetPart and TargetPart:GetPivot().Position)

				if TargetPos and (Root.Position - TargetPos).Magnitude <= 2000 then
					local Success, Path = pcall(function()
						local NewPath = Services.PathfindingService:CreatePath({
							AgentCanJump = true,
							AgentCanClimb = false,
							WaypointSpacing = 4,
							AgentRadius = 1.5,
							AgentHeight = 4
						})
						NewPath:ComputeAsync(Root.Position, TargetPos)
						return NewPath
					end)

					if Success and Path and Path.Status == Enum.PathStatus.Success
						and Token == NextDoorPathToken and Toggles.NextDoorPathESP.Value then

						ClearNextDoorPath()

						local ColorValue = Options.NextDoorPathESPColor.Value
						local TransparencyValue = Options.NextDoorPathTransparency.Value
						local ThicknessValue = Options.NextDoorPathThickness.Value
						local PreviousAttachment = nil
						local NodeCount = 0

						for _, Waypoint in ipairs(Path:GetWaypoints()) do
							NodeCount = NodeCount + (1)
							if NodeCount > 300 then break end

							local Node = Instance.new("Part")
							Node.Anchored = true
							Node.CanCollide = false
							Node.CanQuery = false
							Node.CanTouch = false
							Node.CastShadow = false
							Node.Size = Vector3.new(0.3, 0.3, 0.3)
							Node.Position = Waypoint.Position + Vector3.new(0, 1, 0)
							Node.Color = ColorValue
							Node.Material = Enum.Material.Neon
							Node.Transparency = TransparencyValue
							Node.Parent = Globals.NextDoorPathFolder

							local Attachment = Instance.new("Attachment")
							Attachment.Name = "PathAttachment"
							Attachment.Parent = Node

							if PreviousAttachment then
								local Beam = Instance.new("Beam")
								Beam.FaceCamera = true
								Beam.Width0 = ThicknessValue
								Beam.Width1 = ThicknessValue
								Beam.LightEmission = 1
								Beam.LightInfluence = 0
								Beam.Color = ColorSequence.new(ColorValue)
								Beam.Transparency = NumberSequence.new(TransparencyValue)
								Beam.Attachment0 = Attachment
								Beam.Attachment1 = PreviousAttachment
								Beam.Parent = Node
							end

							PreviousAttachment = Attachment
						end

						local Marker = Instance.new("Part")
						Marker.Anchored = true
						Marker.CanCollide = false
						Marker.CanQuery = false
						Marker.CanTouch = false
						Marker.CastShadow = false
						Marker.Shape = Enum.PartType.Ball
						Marker.Size = Vector3.new(2, 2, 2)
						Marker.Position = TargetPos + Vector3.new(0, 4, 0)
						Marker.Color = ColorValue
						Marker.Material = Enum.Material.Neon
						Marker.Transparency = math.clamp(TransparencyValue + 0.2, 0, 1)
						Marker.Parent = Globals.NextDoorPathFolder
					end
				end
			end

			task.wait(Options.NextDoorPathScanRate.Value or 1)
		end
		ClearNextDoorPath()
	end)
end)



-- Halloween
Groupboxes.Halloween_Misc = Tabs.Halloween:AddLeftGroupbox("功能 / 绕过")
--[[
 Groupboxes.Halloween_Misc:AddButton({
	Text = "糖果农场",
	Func = function() __VerityFarm() end,
	DoubleClick = false,
	Tooltip = "作者 Indexell"
}) 
--]]
Groupboxes.Halloween_Misc:AddToggle("SkipCutsenesHalloween", {
	Text = "跳过过场动画", Default = false,
	Tooltip = "跳过过场动画"
})
Groupboxes.Halloween_Misc:AddToggle("RemoveFogHalloween", {
    Text = "除雾",
    Default = false,
    Tooltip = "移除额外迷雾"
})
Groupboxes.Halloween_Misc:AddButton({
	Text = "收集掉落的糖果",
	Func = function() BringDroppedItems() end,
	DoubleClick = false,
	Tooltip = "收集所有掉落的糖果（用于补给站）"
})

Groupboxes.Halloween_Misc:AddToggle("EnableDroppedItemsIntervalHalloween", {
	Text = "启用间隔收集",
	Default = false,
	Tooltip = "按所选间隔自动收集糖果掉落物"
})

Groupboxes.Halloween_Misc:AddSlider("DroppedItemsIntervalHalloween", {
	Text = "收集间隔",
	Default = 1,
	Min = 0,
	Max = 60,
	Rounding = 1,
	Compact = false,
	Tooltip = "自动收集掉落物的频率"
})

Toggles.EnableDroppedItemsIntervalHalloween:OnChanged(function(enabled)
	if enabled then
		if droppedItemsIntervalRunning then return end
		droppedItemsIntervalRunning = true
		task.spawn(function()
			while Toggles.EnableDroppedItemsIntervalHalloween.Value do
				BringDroppedItems()
				local interval = Options.DroppedItemsIntervalHalloween.Value
				if interval <= 0 then
					task.wait()
				else
					task.wait(interval)
				end
			end
			droppedItemsIntervalRunning = false
		end)
	end
end)

Toggles.SkipCutsenesHalloween:OnChanged(function(Value)
    if Value then
        task.spawn(function()
            local Event = game:GetService("ReplicatedStorage").FloorReplicated.ClientRemote.SkipCutscene.Remote

            while Toggles.SkipCutsenesHalloween.Value do
                Event:FireServer(1, true)
                Event:FireServer(2, true)


                task.wait(0.5)
            end
        end)
    end
end)
Toggles.RemoveFogHalloween:OnChanged(function(Value)
    if Value then
        task.spawn(function()
            while Toggles.RemoveFogHalloween.Value do
                for _, v in ipairs(workspace:GetDescendants()) do
                    if v.Name == "FogScout" or v.Name == "FogHolder" then
                        v:Destroy()
                    end
                end

                task.wait(0.5)
            end
        end)
    end
end)
-- hi

Groupboxes.Exploits_BypassRight = Tabs.Exploits:AddRightGroupbox("绕过")
Groupboxes.Exploits_BypassRight:AddToggle("DisableAnticheat", {
	Text = "反作弊绕过", Default = false,
	Tooltip = "与梯子交互后废掉反作弊"
})
Groupboxes.Exploits_BypassRight:AddToggle("VelocityManipulationToggle", {
	Text = "速度操控", Default = false,
	Tooltip = "让角色缓慢前进，规避游戏的防穿墙检测"
})
Toggles.DisableAnticheat:OnChanged(function(Value)
	if Globals.AnticheatDisabled == true and not Value then
		RemotesFolder.ClimbLadder:FireServer()
		Globals.AnticheatDisabled = false
	end
end)
Toggles.VelocityManipulationToggle:AddKeyPicker("VelocityManipulationKeybind", {
	Text = "速度操控", Default = "V",
	Mode = Library.IsMobile and "Toggle" or "Hold", SyncToggleState = true
})
Groupboxes.Exploits_BypassRight:AddDropdown("VelocityManipulationMode", {
	Values = {"平移", "轴心"}, Text = "移动方式",
	Default = 1,
})

Groupboxes.Exploits_BypassRight:AddDivider()
Groupboxes.Exploits_BypassRight:AddToggle("InfiniteItemsToggle", {
	Text = "无限道具", Default = false,
	Tooltip = "允许部分道具使用不消耗次数",
	Disabled = not Functions.CheckCompatability({"fireproximityprompt"}),
	DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Exploits_BypassRight:AddDropdown("InfiniteItemsList", {
	Text = "道具列表",
	Values = { "Lockpicks", "Skeleton Key", "Shears", "Multitool" },
	Multi = true, AllowNull = true,
	Disabled = not Functions.CheckCompatability({"fireproximityprompt"}),
	DisabledTooltip = Globals.IncompatibleMessage
})

Groupboxes.Exploits_BypassRight:AddToggle("InfCrucifix", {
	Text = "无限十字架",
	Default = false,
	Tooltip = "有风险！可能死亡或丢失十字架建议低延迟、帧率稳定时使用",
	Risky = Floor ~= "Ballz",
})


local InfCrucifixDropTable = {
	RushMoving   = 54,
	AmbushMoving = 67,
	A60          = 70,
	GlitchRush   = 120,
	GlitchAmbush = 155,
	A120         = 75,

}



Toggles.InfCrucifix:OnChanged(function(Value)
	print("i allive")
	local InfCrucifixRaycastParams = RaycastParams.new()
	InfCrucifixRaycastParams.FilterType = Enum.RaycastFilterType.Blacklist

	local InfCrucifixConnection
	InfCrucifixConnection = RunService.RenderStepped:Connect(function()
		if not Toggles.InfCrucifix.Value then
			if InfCrucifixConnection then
				InfCrucifixConnection:Disconnect()
			end
			return
		end

		local InfCrucifixCharacter = game.Players.LocalPlayer
		if not InfCrucifixCharacter then
			return
		end

		local InfCrucifixCollision = InfCrucifixCharacter:FindFirstChild("CollisionPart")
		if not InfCrucifixCollision then
			return
		end

		InfCrucifixRaycastParams.FilterDescendantsInstances = {InfCrucifixCharacter}

		for _, InfCrucifixEntity in ipairs(Workspace:GetChildren()) do
			local InfCrucifixMaxDistance = InfCrucifixDropTable[InfCrucifixEntity.Name]
			if not InfCrucifixMaxDistance or not InfCrucifixEntity.PrimaryPart then
				continue
			end

			InfCrucifixEntity.PrimaryPart.CanCollide = true
			InfCrucifixEntity.PrimaryPart.CanQuery = true

			local InfCrucifixOrigin = InfCrucifixCollision.Position
			local InfCrucifixDirection = InfCrucifixEntity.PrimaryPart.Position - InfCrucifixOrigin
			local InfCrucifixRayResult = Workspace:Raycast(InfCrucifixOrigin, InfCrucifixDirection, InfCrucifixRaycastParams)

			if not InfCrucifixRayResult or not InfCrucifixRayResult.Instance:IsDescendantOf(InfCrucifixEntity) then
				continue
			end

			local InfCrucifixDistance = (InfCrucifixCollision.Position - InfCrucifixEntity.PrimaryPart.Position).Magnitude
			if InfCrucifixDistance >= InfCrucifixMaxDistance then
				continue
			end

			local InfCrucifixTool = InfCrucifixCharacter:FindFirstChildOfClass("Tool")
			if not InfCrucifixTool or InfCrucifixTool.Name ~= "Crucifix" then
				continue
			end

			task.spawn(function()
				ReplicatedStorage.RemotesFolder.DropItem:FireServer(InfCrucifixTool)
				task.wait(0.54)
				print("hi")
				local InfCrucifixDrops = Workspace:FindFirstChild("Drops")
				if not InfCrucifixDrops then
					return
				end

				local InfCrucifixDropped = InfCrucifixDrops:FindFirstChild("Crucifix")
				if not InfCrucifixDropped then
					return
				end

				local InfCrucifixPrompt = InfCrucifixDropped:FindFirstChildOfClass("ProximityPrompt")
				if InfCrucifixPrompt then
					fireproximityprompt(InfCrucifixPrompt)
				end
			end)
			print ("hi")
			task.wait(0.6)
		end
	end)
end)


Groupboxes.Exploits_BypassRight:AddDivider()
Groupboxes.Exploits_BypassRight:AddToggle("PositionSpoof", {
	Text = "位置欺骗", Default = false,
	Tooltip = "让服务器认为你在地下 免疫 Rush 类实体"
})
Groupboxes.Exploits_BypassRight:AddToggle("CrouchSpoof", {
	Text = "下蹲欺骗", Default = false, Tooltip = "让游戏认为你一直蹲着"
})
Toggles.PositionSpoof:OnChanged(function(Value)
	if Floor ~= "Fools" and Floor ~= "OldHotel" then
		if Value then
			RootPart.CFrame = RootPart.CFrame * CFrame.new(0, -2.346, 0)
			Humanoid.HipHeight = 0.05
			RemotesFolder.Crouch:FireServer(true, true)
		else
			RootPart.CFrame = RootPart.CFrame * CFrame.new(0, 2.346, 0)
			Humanoid.HipHeight = 2.396
		end
	end
end)
Toggles.PositionSpoof:AddKeyPicker("PositionSpoof", {
	Text = "位置伪装", Default = "B", Mode = "Toggle", SyncToggleState = true
})
Toggles.CrouchSpoof:OnChanged(function(Value)
	if RemotesFolder:FindFirstChild("Crouch") then
		RemotesFolder.Crouch:FireServer(Value and true or Functions.IsCrouching(), true)
	end
end)

do
	local Offset = Vector3.new(0, 2.346, 0)
	local Applied = nil
	Services.RunService:BindToRenderStep("AbysallGodCamRevert", 1, function()
		local Cam = Services.Workspace.CurrentCamera
		if Applied and Cam and Cam.CFrame == Applied then
			Cam.CFrame = Applied - Offset
		end
		Applied = nil
	end)
	Services.RunService:BindToRenderStep("AbysallGodCam", 2001, function()
		local Cam = Services.Workspace.CurrentCamera
		if not Cam or not Toggles.PositionSpoof.Value then return end
		if Floor == "Fools" or Floor == "OldHotel" or not Character or not Humanoid then return end
		if Humanoid.HipHeight > 1 or Character:GetAttribute("Hiding") == true then return end
		Applied = Cam.CFrame + Offset
		Cam.CFrame = Applied
	end)
	Library:OnUnload(function()
		pcall(function() Services.RunService:UnbindFromRenderStep("AbysallGodCamRevert") end)
		pcall(function() Services.RunService:UnbindFromRenderStep("AbysallGodCam") end)
	end)
end

Groupboxes.Exploits_Remove = Tabs.Exploits:AddRightGroupbox("移除")
Groupboxes.Exploits_Remove:AddToggle("RemoveScreech", { Text = "移除 Screech",  Default = false, Tooltip = "阻止 Screech 刷新" })
Groupboxes.Exploits_Remove:AddToggle("RemoveHalt",    { Text = "移除 Halt",     Default = false, Tooltip = "阻止 Halt 刷新" })
Groupboxes.Exploits_Remove:AddToggle("RemoveA90",     { Text = "移除 A-90",     Default = false, Tooltip = "阻止 A-90 刷新" })
Groupboxes.Exploits_Remove:AddToggle("RemoveDread",   { Text = "移除 Dread",    Default = false, Tooltip = "阻止 Dread 刷新" })
Groupboxes.Exploits_Remove:AddToggle("RemoveSurge", { Text = "移除 Surge", Default = false, Tooltip = "阻止 Surge 刷新"})
Groupboxes.Exploits_Remove:AddDivider()
Groupboxes.Exploits_Remove:AddToggle("NoScreechDamage", { Text = "无 Screech 伤害", Default = false, Tooltip = "免受 Screech 伤害" })
Groupboxes.Exploits_Remove:AddToggle("NoHaltDamage",    { Text = "无 Halt 伤害",    Default = false, Tooltip = "免受 Halt 伤害" })
Groupboxes.Exploits_Remove:AddToggle("NoA90Damage",     { Text = "无 A-90 伤害",    Default = false, Tooltip = "免受 A-90 伤害" })
Groupboxes.Exploits_Remove:AddToggle("NoSurgeDamage",   { Text = "无 Surge 伤害",   Default = false, Tooltip = "免受 Surge 伤害" })

Toggles.NoScreechDamage:OnChanged(function(Value)
	if Value then
		FakeEvents.Screech.Parent = RemotesFolder
		FakeEvents.Screech_Real.Parent = nil
	else
		FakeEvents.Screech_Real.Parent = RemotesFolder
		FakeEvents.Screech.Parent = nil
	end
end)
Toggles.NoHaltDamage:OnChanged(function(Value)
	if Value then
		FakeEvents.Shade.Parent = RemotesFolder
		FakeEvents.Shade_Real.Parent = nil
	else
		FakeEvents.Shade_Real.Parent = RemotesFolder
		FakeEvents.Shade.Parent = nil
	end
end)
Toggles.NoA90Damage:OnChanged(function(Value)
	if RemotesFolder:FindFirstChild("A90") then
		if Value then
			FakeEvents.A90.Parent = RemotesFolder
			FakeEvents.A90_Real.Parent = nil
		else
			FakeEvents.A90_Real.Parent = RemotesFolder
			FakeEvents.A90.Parent = nil
		end
	end
end)
Toggles.NoSurgeDamage:OnChanged(function(Value)
	if RemotesFolder:FindFirstChild("SurgeRemote") then
		if Value then
			FakeEvents.Surge.Parent = RemotesFolder
			FakeEvents.Surge_Real.Parent = nil
		else
			FakeEvents.Surge_Real.Parent = RemotesFolder
			FakeEvents.Surge.Parent = nil
		end
	end
end)

local Modules = {}

Toggles.RemoveScreech:OnChanged(function(Value)
	if Value then
		task.spawn(function()
			while Toggles.RemoveScreech.Value do
				local Camera = workspace:FindFirstChild("Camera")

				if Camera then
					local Screech = Camera:FindFirstChild("Screech")

					if Screech then
						Screech:Destroy()
					end
				end

				task.wait()
			end
		end)
	end
end)
Toggles.RemoveHalt:OnChanged(function(Value)
	Modules.Shade.Name = Value and "Shade_Disabled" or "Shade"
end)
Toggles.RemoveA90:OnChanged(function(Value)
	if Modules.A90 then
		Modules.A90.Name = Value and "A90_Disabled" or "A90"
	end
end)
Toggles.RemoveDread:OnChanged(function(Value)
	if Modules.Dread then
		Modules.Dread.Name = Value and "Dread_Disabled" or "Dread"
	end
end)
Toggles.RemoveSurge:OnChanged(function(Value)
	if Globals.SurgeFrame then
		Globals.SurgeFrame.Name = (Value and "SurgeVignette_Disabled" or "SurgeVignette")
	end
end)

Groupboxes.Exploits_Delete = Tabs.Exploits:AddRightGroupbox("删除")
Groupboxes.Exploits_Delete:AddButton({
	Text = "检测并删除推车",
	DoubleClick = false,
	Tooltip = "扫描整个地图 找到名为 Luggage_Cart_Crouch 的物件后直接移除",
	Func = function()
		local Count = 0
		local Target = "Luggage_Cart_Crouch"
		local function Sweep(Root)
			if Root.Name == Target then
				Root:Destroy()
				Count = Count + (1)
			end
			for _, Child in ipairs(Root:GetChildren()) do
				Sweep(Child)
			end
		end
		task.spawn(function()
			Sweep(Services.Workspace)
			local CurrentRooms = Services.Workspace:FindFirstChild("CurrentRooms")
			if CurrentRooms then Sweep(CurrentRooms) end
			Functions.Notify({ Title = "行李推车删除完成，共移除 " .. tostring(Count) .. " 个" })
		end)
	end,
})

Groupboxes.Exploits_Audio = Tabs.Exploits:AddLeftGroupbox("音频")
Globals.JamMuffle = Services.SoundService:WaitForChild("Main"):FindFirstChild("Jamming") or Instance.new("EqualizerSoundEffect")

Groupboxes.Exploits_Audio:AddToggle("RemoveFootstepSounds",    { Text = "移除 脚步声",    Default = false, Tooltip = "移除 脚步声" })
Groupboxes.Exploits_Audio:AddToggle("RemoveJamminMusic",       { Text = "移除 Jammin 效果",       Default = false, Tooltip = "移除 Jammin 符饰效果" })
Groupboxes.Exploits_Audio:AddToggle("RemoveInteractingSounds", { Text = "移除 交互声音", Default = false, Tooltip = "移除交互提示的声音" })

Toggles.RemoveJamminMusic:OnChanged(function(Value)
	local Jam = Globals.MainUI.Initiator.Main_Game.Health:FindFirstChild("Jam")
	if Jam then
		Jam.Volume = Value and 0 or 0.45
		Globals.JamMuffle.Enabled = LiveModifiers:FindFirstChild("Jammin") and not Value or false
	end
end)
Toggles.RemoveInteractingSounds:OnChanged(function(Value)
	local PS = Globals.MainUI.Initiator.Main_Game.PromptService
	PS.Triggered.Volume   = Value and 0 or 0.04
	PS.Holding.Volume     = Value and 0 or 0.1
	PS.Notification.Volume = Value and 0 or 0.03
	Globals.MainUI.Initiator.Main_Game.Reminder.Caption.Volume = Value and 0 or 0.1
end)

Groupboxes.Visuals_LeftTab = Tabs.Visuals:AddLeftTabbox("视觉 / 效果")
Groupboxes.Visuals_Camera = Groupboxes.Visuals_LeftTab:AddTab("镜头")
Groupboxes.Visuals_Camera:AddToggle("AmbientToggle", { Text = "高亮", Default = false, Tooltip = "将环境光颜色改为自定义值" })
Groupboxes.Visuals_Camera:AddSlider("FieldOfView", { Text = "视野", Min = 1, Max = 120, Default = 70, Rounding = 0 })
Groupboxes.Visuals_Camera:AddToggle("FOVToggle", {    Text = "自定义视野",    Default = false,    Tooltip = "仅在此开关启用时应用 FOV 滑块" })
Toggles.FOVToggle:AddKeyPicker("FovToggle", {Text = "自定义 Fov", Default = "O", Mode = "Toggle", SyncToggleState = true})
Groupboxes.Visuals_Camera:AddDivider()
Groupboxes.Visuals_Camera:AddToggle("RemoveCameraShake", {
	Text = "移除视角抖动", Default = false, Tooltip = "移动时移除视角抖动",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Visuals_Camera:AddToggle("RemoveCameraBobbing", {
	Text = "移除视角晃动", Default = false, Tooltip = "移动时禁止视角晃动",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Visuals_Camera:AddToggle("RemoveCutscenes", { Text = "移除过场动画", Default = false, Tooltip = "移除所有非必要过场动画" })
Groupboxes.Visuals_Camera:AddToggle("RemoveCameraFog", { Text = "除雾", Default = false, Tooltip = "移除所有镜头雾效" })
Groupboxes.Visuals_Camera:AddDivider()
Groupboxes.Visuals_Camera:AddToggle("ThirdPersonToggle", { Text = "第三人称", Default = false, Tooltip = "拉远镜头，从背后观察你的角色" })
Toggles.ThirdPersonToggle:AddKeyPicker("ThirdPersonKeybind", { Text = "第三人称", Default = "T", Mode = "Toggle", SyncToggleState = true })
Groupboxes.Visuals_Camera:AddSlider("ThirdPersonOffsetX", { Text = "X 偏移", Min = -10, Max = 10, Default = 1.5, Rounding = 1, Compact = true })
Groupboxes.Visuals_Camera:AddSlider("ThirdPersonOffsetY", { Text = "Y 偏移", Min = -10, Max = 10, Default = 1,   Rounding = 1, Compact = true })
Groupboxes.Visuals_Camera:AddSlider("ThirdPersonOffsetZ", { Text = "Z 偏移", Min = -10, Max = 10, Default = 5,   Rounding = 1, Compact = true })
Groupboxes.Visuals_Camera:AddToggle("ThirdPersonWallCheck", { Text = "墙体检测", Default = false, Tooltip = "第三人称镜头遇墙自动拉近" })
Groupboxes.Visuals_Camera:AddDivider()
Groupboxes.Visuals_Camera:AddToggle("ViewmodelOffsetToggle", {
	Text = "手持模型偏移", Default = false, Tooltip = "修改手持道具时的第一人称模型偏移",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Visuals_Camera:AddSlider("ViewmodelOffsetX", { Text = "X 偏移", Min = -10, Max = 10, Default = 0, Rounding = 1, Compact = true, Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage })
Groupboxes.Visuals_Camera:AddSlider("ViewmodelOffsetY", { Text = "Y 偏移", Min = -10, Max = 10, Default = 0, Rounding = 1, Compact = true, Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage })
Groupboxes.Visuals_Camera:AddSlider("ViewmodelOffsetZ", { Text = "Z 偏移", Min = -10, Max = 10, Default = 0, Rounding = 1, Compact = true, Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage })

Toggles.AmbientToggle:AddColorPicker("AmbientColor", { Text = "高亮", Default = Color3.fromRGB(255, 255, 255), Transparency = 0 })
Toggles.AmbientToggle:OnChanged(function(Value)
	local OldAmbient = CurrentRooms:FindFirstChild(tostring(LocalPlayer:GetAttribute("CurrentRoom"))):GetAttribute("Ambient")
	Services.TweenService:Create(Services.Lighting, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), {
		Ambient = Value and Options.AmbientColor.Value or OldAmbient
	}):Play()
end)

local Main_Game
local ClientModules

Toggles.RemoveCameraBobbing:OnChanged(function(Value)
	if Main_Game then Main_Game.spring.Speed = Value and 9e9 or 8 end
end)
Toggles.RemoveCameraFog:OnChanged(function(Value)
	Services.Lighting.FogEnd = Value and 10000000 or Globals.OldFog
	for _, Object in Globals.FogInstances do
		Object.Density = Value and 0 or Object:GetAttribute("Density_Old")
	end
end)
Toggles.RemoveCutscenes:OnChanged(function(Value)
    local Cutscenes = Globals.MainUI.Initiator.Main_Game.RemoteListener.Cutscenes
    for _, Object in pairs(Cutscenes:GetChildren()) do
        if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") or table.find(CutsceneNames, Object:GetAttribute("OriginalName")) and Object:IsA("ModuleScript") then
            Object.Name = (Value and Object.Name .. "_Disabled" or Object:GetAttribute("OriginalName"))
        end
    end
    for _, Object in pairs(FloorReplicated:GetChildren()) do
        if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") or table.find(CutsceneNames, Object:GetAttribute("OriginalName")) and Object:IsA("ModuleScript") then
            Object.Name = (Value and Object.Name .. "_Disabled" or Object:GetAttribute("OriginalName"))
        end
    end
end)

Groupboxes.Visuals_Effects = Groupboxes.Visuals_LeftTab:AddTab("效果")
Groupboxes.Visuals_Effects:AddToggle("TransparentHidingSpotsToggle", { Text = "躲藏点透明", Default = false, Tooltip = "进入躲藏点后使其透明" })
Groupboxes.Visuals_Effects:AddSlider("TransparentHidingSpotsSlider", { Text = "透明度", Min = 0, Max = 1, Default = 0.5, Rounding = 2, Compact = true })

local function ApplyHidingTransparency(Value, SliderValue)
	for _, Object in Objects.HidingSpots do
		local IsHiding = false
		for _, Child in Object:GetDescendants() do
			if Child.Name == "HiddenPlayer" and Child.Value == Character then
				IsHiding = true
				break
			end
		end
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") and Part:GetAttribute("Transparency_Old") then
				Services.TweenService:Create(Part, TweenInfo.new(0.25, Enum.EasingStyle.Linear), {
					Transparency = (Value and IsHiding) and SliderValue or Part:GetAttribute("Transparency_Old")
				}):Play()
			end
		end
	end
end

Toggles.TransparentHidingSpotsToggle:OnChanged(function(Value)
	ApplyHidingTransparency(Value, Options.TransparentHidingSpotsSlider.Value)
end)
Options.TransparentHidingSpotsSlider:OnChanged(function(Value)
	ApplyHidingTransparency(Toggles.TransparentHidingSpotsToggle.Value, Value)
end)

Groupboxes.Visuals_Effects:AddDivider()
Groupboxes.Visuals_Effects:AddToggle("DisableGlitchJumpscare",   { Text = "禁用 Glitch 惊吓",   Default = false, Tooltip = "禁用 Glitch 的惊吓画面" })
Groupboxes.Visuals_Effects:AddToggle("DisableTimothyJumpscare",  { Text = "禁用 Timothy 惊吓",  Default = false, Tooltip = "禁用 Timothy 的惊吓画面" })
Groupboxes.Visuals_Effects:AddToggle("DisableVoidJumpscare",     { Text = "禁用 Void 惊吓",     Default = false, Tooltip = "禁用 Void 的惊吓画面" })
Groupboxes.Visuals_Effects:AddDivider()
Groupboxes.Visuals_Effects:AddToggle("DisableHideVignette",      { Text = "禁用躲藏暗角",      Default = false, Tooltip = "禁用 躲藏屏幕暗角" })
Groupboxes.Visuals_Effects:AddToggle("DisableFiredampEffect",    { Text = "禁用瓦斯效果",    Default = false, Tooltip = "禁用 瓦斯屏幕效果" })
Groupboxes.Visuals_Effects:AddToggle("DisableEntityJumpscares",  { Text = "禁用实体惊吓",  Default = false, Tooltip = "禁用 Rush、Ambush 等实体的惊吓画面" })

Toggles.DisableGlitchJumpscare:OnChanged(function(Value)
	Modules.Glitch.Name = Value and "Glitch_Disabled" or "Glitch"
end)
Toggles.DisableTimothyJumpscare:OnChanged(function(Value)
	Modules.SpiderJumpscare.Name = Value and "SpiderJumpscare_Disabled" or "SpiderJumpscare"
end)
Toggles.DisableVoidJumpscare:OnChanged(function(Value)
	if Modules.Void then Modules.Void.Name = Value and "Void_Disabled" or "Void" end
end)
Toggles.DisableHideVignette:OnChanged(function(Value)
	local Vignette = Globals.MainUI:FindFirstChild("HideVignette") or Globals.MainUI.MainFrame:FindFirstChild("HideVignette")
	if Vignette then Vignette.Image = Value and "Disabled" or "rbxassetid://6100076320" end
end)
Toggles.DisableFiredampEffect:OnChanged(function(Value)
	for _, Object in CurrentRooms:GetChildren() do
		if Value then
			Object:SetAttribute("Firedamp", false)
			for _, FiredampObj in Camera:GetChildren() do
				if FiredampObj.Name == "LiveFiredamp" then FiredampObj:Destroy() end
			end
		else
			Object:SetAttribute("Firedamp", Object:GetAttribute("Firedamp_Old"))
		end
	end
	local Old = LocalPlayer:GetAttribute("CurrentRoom")
	LocalPlayer:SetAttribute("CurrentRoom", 0)
	task.wait()
	LocalPlayer:SetAttribute("CurrentRoom", Old)
end)
Toggles.DisableEntityJumpscares:OnChanged(function(Value)
	local Jumpscares = Globals.MainUI.Initiator.Main_Game.RemoteListener:FindFirstChild("Jumpscares")
		or Globals.MainUI.Initiator.Main_Game.RemoteListener:FindFirstChild("Jumpscares_Disabled")
	if Jumpscares then
		Jumpscares.Name = Value and "Jumpscares_Disabled" or "Jumpscares"
		for _, Object in Objects.JumpscareModules do
			Object.Name = Value and (Object:GetAttribute("OriginalName") .. "_Disabled") or Object:GetAttribute("OriginalName")
		end
	end
end)

Groupboxes.Visuals_RightTab     = Tabs.Visuals:AddRightTabbox("实体 / 设置")
Groupboxes.Visuals_Entities     = Groupboxes.Visuals_RightTab:AddTab("实体")
Groupboxes.Visuals_EntitySettings = Groupboxes.Visuals_RightTab:AddTab("设置")

Groupboxes.Visuals_Entities:AddDropdown("EntityList", {
	Text = "实体列表",
	Values = { "Rush","Bash","Scribbles","Teller","DronesStampede","Creak","Noise","Noise_TV","Balls","Portrait","CreakHalloween","Weaveling","Ambush","Eyes","Halt","Blitz","Lookman","Gloombat Swarm","A-60","A-120","Sally","Jeff the Killer","Groundskeeper","Monument","AR0xMBUSH","RNIUSHCG==" },
	Multi = true, AllowNull = true
})
Groupboxes.Visuals_Entities:AddToggle("NotifyEntities",    { Text = "实体生成提示",    Default = false, Tooltip = "实体刷新时发送通知" })
Groupboxes.Visuals_Entities:AddDivider()
Groupboxes.Visuals_Entities:AddToggle("ShowEntityPath", {
    Text = "显示实体路径",
    Default = false,
    Tooltip = "显示实体的寻路路径点"
})


Groupboxes.Visuals_Entities:AddSlider("ShowEntityPathNodeTransparency", {
    Text = "节点透明度",
    Default = 0,
    Min = 0,
    Max = 1,
    Rounding = 2,
    Compact = false,
    Tooltip = "路径节点显示时的透明度"
})

Groupboxes.Visuals_Entities:AddSlider("ShowEntityPathLineTransparency", {
    Text = "线条透明度",
    Default = 0.15,
    Min = 0,
    Max = 1,
    Rounding = 2,
    Compact = false,
    Tooltip = "路径线条透明度"
})

Groupboxes.Visuals_Entities:AddSlider("ShowEntityPathLineThickness", {
    Text = "线条粗细",
    Default = 0.3,
    Min = 0.08,
    Max = 1.2,
    Rounding = 2
})

local ShowEntityPathLines = {}

local function ShowEntityPathClearAllLines()
    for _, ShowEntityPathRoomLines in pairs(ShowEntityPathLines) do
        for _, ShowEntityPathLine in ipairs(ShowEntityPathRoomLines) do
            if ShowEntityPathLine and ShowEntityPathLine.Parent then
                ShowEntityPathLine:Destroy()
            end
        end
    end
    table.clear(ShowEntityPathLines)
end

local function ShowEntityPathCreateLine(ShowEntityPathPoint1, ShowEntityPathPoint2, ShowEntityPathTransparency, ShowEntityPathThickness, ShowEntityPathParent)
    local ShowEntityPathDistance = (ShowEntityPathPoint1 - ShowEntityPathPoint2).Magnitude
    if ShowEntityPathDistance < 0.05 then
        return nil
    end

    local ShowEntityPathLinePart = Instance.new("Part")
    ShowEntityPathLinePart.Name = "PathLine"
    ShowEntityPathLinePart.Anchored = true
    ShowEntityPathLinePart.CanCollide = false
    ShowEntityPathLinePart.CanQuery = false
    ShowEntityPathLinePart.CanTouch = false
    ShowEntityPathLinePart.CastShadow = false
    ShowEntityPathLinePart.Material = Enum.Material.ForceField
    ShowEntityPathLinePart.Color = Color3.fromRGB(0, 255, 210)
    ShowEntityPathLinePart.Transparency = ShowEntityPathTransparency
    ShowEntityPathLinePart.Size = Vector3.new(ShowEntityPathThickness, ShowEntityPathThickness, ShowEntityPathDistance)
    ShowEntityPathLinePart.CFrame = CFrame.lookAt(ShowEntityPathPoint1, ShowEntityPathPoint2) * CFrame.new(0, 0, -ShowEntityPathDistance / 2)
    ShowEntityPathLinePart.Parent = ShowEntityPathParent
    return ShowEntityPathLinePart
end

local function ShowEntityPathGetSortedNodes(ShowEntityPathNodes)
    local ShowEntityPathSortedNodes = {}
    for _, ShowEntityPathNode in ipairs(ShowEntityPathNodes:GetChildren()) do
        if ShowEntityPathNode:IsA("BasePart") then
            local ShowEntityPathNodeNumber = tonumber(ShowEntityPathNode.Name)
            if ShowEntityPathNodeNumber then
                table.insert(ShowEntityPathSortedNodes, {
                    Part = ShowEntityPathNode,
                    Number = ShowEntityPathNodeNumber
                })
            end
        end
    end
    table.sort(ShowEntityPathSortedNodes, function(a, b)
        return a.Number < b.Number
    end)
    return ShowEntityPathSortedNodes
end

local function ShowEntityPathSetNodeTransparency(ShowEntityPathTransparency)
    for _, ShowEntityPathRoom in ipairs(workspace.CurrentRooms:GetChildren()) do
        local ShowEntityPathNodes = ShowEntityPathRoom:FindFirstChild("PathfindNodes")
        if ShowEntityPathNodes then
            for _, ShowEntityPathNode in ipairs(ShowEntityPathNodes:GetChildren()) do
                if ShowEntityPathNode:IsA("BasePart") then
                    ShowEntityPathNode.Transparency = ShowEntityPathTransparency
                end
            end
        end
    end
end

local function ShowEntityPathSetLineTransparency(ShowEntityPathTransparency)
    for _, ShowEntityPathRoomLines in pairs(ShowEntityPathLines) do
        for _, ShowEntityPathLine in ipairs(ShowEntityPathRoomLines) do
            if ShowEntityPathLine and ShowEntityPathLine.Parent then
                ShowEntityPathLine.Transparency = ShowEntityPathTransparency
            end
        end
    end
end

local function ShowEntityPathUpdateAll()
    local ShowEntityPathShow = Toggles.ShowEntityPath.Value
    local ShowEntityPathNodeTransparency = ShowEntityPathShow and Options.ShowEntityPathNodeTransparency.Value or 1
    local ShowEntityPathLineTransparency = Options.ShowEntityPathLineTransparency.Value
    local ShowEntityPathLineThickness = Options.ShowEntityPathLineThickness.Value

    ShowEntityPathClearAllLines()

    if not ShowEntityPathShow then
        ShowEntityPathSetNodeTransparency(1)
        return
    end

    ShowEntityPathSetNodeTransparency(ShowEntityPathNodeTransparency)

    local ShowEntityPathValidRooms = {}
    for _, ShowEntityPathRoom in ipairs(workspace.CurrentRooms:GetChildren()) do
        if ShowEntityPathRoom:FindFirstChild("PathfindNodes") then
            table.insert(ShowEntityPathValidRooms, ShowEntityPathRoom)
        end
    end

    table.sort(ShowEntityPathValidRooms, function(a, b)
        return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
    end)

    for _, ShowEntityPathRoom in ipairs(ShowEntityPathValidRooms) do
        local ShowEntityPathNodes = ShowEntityPathRoom.PathfindNodes
        local ShowEntityPathSortedNodes = ShowEntityPathGetSortedNodes(ShowEntityPathNodes)

        if #ShowEntityPathSortedNodes > 0 then
            local ShowEntityPathRoomLines = {}

            for i = 1, #ShowEntityPathSortedNodes - 1 do
                local ShowEntityPathFrom = ShowEntityPathSortedNodes[i].Part
                local ShowEntityPathTo = ShowEntityPathSortedNodes[i + 1].Part

                local ShowEntityPathLine = ShowEntityPathCreateLine(
                    ShowEntityPathFrom.Position,
                    ShowEntityPathTo.Position,
                    ShowEntityPathLineTransparency,
                    ShowEntityPathLineThickness,
                    ShowEntityPathRoom
                )
                if ShowEntityPathLine then
                    table.insert(ShowEntityPathRoomLines, ShowEntityPathLine)
                end
            end

            if #ShowEntityPathRoomLines > 0 then
                ShowEntityPathLines[ShowEntityPathRoom] = ShowEntityPathRoomLines
            end
        end
    end
end

Toggles.ShowEntityPath:OnChanged(function()
    if ShowEntityPathChildAddedConnection then
        ShowEntityPathChildAddedConnection:Disconnect()
        ShowEntityPathChildAddedConnection = nil
    end

    ShowEntityPathUpdateAll()

    if Toggles.ShowEntityPath.Value then
        ShowEntityPathChildAddedConnection = workspace.CurrentRooms.ChildAdded:Connect(function(ShowEntityPathRoom)
            if ShowEntityPathRoom:WaitForChild("PathfindNodes", 5) then
                task.wait(0.1)
                ShowEntityPathUpdateAll()
            end
        end)
    end
end)

Options.ShowEntityPathNodeTransparency:OnChanged(function()
    if Toggles.ShowEntityPath.Value then
        ShowEntityPathSetNodeTransparency(Options.ShowEntityPathNodeTransparency.Value)
    end
end)

Options.ShowEntityPathLineTransparency:OnChanged(function()
    if Toggles.ShowEntityPath.Value then
        ShowEntityPathSetLineTransparency(Options.ShowEntityPathLineTransparency.Value)
    end
end)

Options.ShowEntityPathLineThickness:OnChanged(function()
    if Toggles.ShowEntityPath.Value then
        ShowEntityPathUpdateAll()
    end
end)


Groupboxes.Visuals_Entities:AddDivider()

local ItemsToNotify = {}
for Index, Name in pairs(ItemNames) do
	if not table.find(ItemsToNotify, Name) then
		table.insert(ItemsToNotify, Name)
	end
end
table.sort(ItemsToNotify)

Groupboxes.Visuals_Entities:AddDropdown("NotifyItemList", {
	Text = "道具列表",
	Values = ItemsToNotify,
	Multi = true, AllowNull = true
})
Groupboxes.Visuals_Entities:AddToggle("NotifyItemsToggle",    { Text = "道具生成提示",    Default = false, Tooltip = "道具刷新时发送通知" })
Groupboxes.Visuals_Entities:AddToggle("NotifyItemsShowDistance",    { Text = "显示距离",    Default = false, Tooltip = "在通知中显示道具的距离" })
Groupboxes.Visuals_Entities:AddDivider()
Groupboxes.Visuals_Entities:AddToggle("NotifyLibraryCode", { Text = "图书馆密码提示", Default = false, Tooltip = "自动解出图书馆挂锁密码" })
Groupboxes.Visuals_Entities:AddToggle("NotifyOxygen",      { Text = "氧气水平提示", Default = false, Tooltip = "显示剩余氧气量" })
Groupboxes.Visuals_Entities:AddToggle("NotifyHasteTime",   { Text = "Haste 倒计时提示",   Default = false, Tooltip = "显示 Haste 刷新前的剩余时间" })

Globals.LibraryCodeFound = false
Toggles.NotifyLibraryCode:OnChanged(function(Value)
	if Value then
		local Code = Functions.GetLibraryCode()
		if Code and not Code:find("_") and not Globals.LibraryCodeFound and CurrentRooms:FindFirstChild("50") then
			local Lock = Services.Workspace:FindFirstChild("Padlock", true)
			Functions.Notify({ Title = "找到挂锁密码！", Body = "密码是：" .. Code, Time = Toggles.NotifyKeepNotifications.Value and Lock or 15 })
			Globals.LibraryCodeFound = true
		end
	end
end)

Groupboxes.Visuals_EntitySettings:AddToggle("EntityChatToggle", { Text = "聊天提示", Default = false, Tooltip = "实体刷新时在聊天框发送消息" })
Groupboxes.Visuals_EntitySettings:AddInput("EntityChatMessage", { Text = "消息", Default = "spawned!", Numeric = false, Placeholder = "消息" })
Groupboxes.Visuals_EntitySettings:AddDivider()
Groupboxes.Visuals_EntitySettings:AddDropdown("NotifyStyle", { Text = "通知样式", Values = { "Abysall", "Doors", "STX", "Library" }, Default = 1 })
Groupboxes.Visuals_EntitySettings:AddSlider("NotifySoundVolume", { Text = "通知音量", Min = 0, Max = 10, Default = 3, Rounding = 1 })
Groupboxes.Visuals_EntitySettings:AddToggle("NotifyPlaySound", { Text = "播放声音", Default = true, Tooltip = "通知播放提示音" })
Groupboxes.Visuals_EntitySettings:AddToggle("NotifyKeepNotifications", { Text = "保持通知显示", Default = false, Tooltip = "部分通知会一直显示直到不再需要" })
Groupboxes.Visuals_EntitySettings:AddButton({ Text = "测试通知", DoubleClick = false, Tooltip = "发送一条测试通知，查看当前通知样式", Func = function()
	Functions.Notify({Title = "这是一条通知"})
end})

Groupboxes.Visuals_ESP          = Tabs.Visuals:AddRightTabbox("ESP / 设置")
Groupboxes.Visuals_ESP_Toggles  = Groupboxes.Visuals_ESP:AddTab("ESP")

Groupboxes.Visuals_ESP_Toggles:AddDropdown("ESPStylePreset", {
	Text = "ESP风格", Values = { "Abysall", "MSP" }, Default = "Abysall",
	Tooltip = "只换各类ESP的颜色与文字字体，不影响开关与勾选项"
})

local ItemESPChoices = {}
do
	local Seen = {}
	for _, Label in pairs(ItemNames) do
		if not Seen[Label] then
			Seen[Label] = true
			table.insert(ItemESPChoices, Label)
		end
	end
	table.insert(ItemESPChoices, "Green Herb")
	table.sort(ItemESPChoices)
end

local ObjectiveESPChoices = {
	"Door Key", "Electrical Key", "Generator Fuse", "Generator",
	"Hint Book", "Hint Paper", "Fuse Breaker", "Time Lever", "Anchor",
	"Water Pump", "Vine Lever", "Gate Lever", "Gate Button", "Present",
	"Garage Door", "Mirror", "Shopping Cart", "Fire Alarm", "Scrapper",
	"Candy Magic", "Box Deposit", "Cellar", "Fish Tank",
}
Groupboxes.Visuals_ESP_Toggles:AddToggle("ObjectiveESPToggle", {
	Text = "目标点ESP", Default = false,
	Tooltip = "高亮任务目标物件 在下方逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDropdown("ObjectiveESPOptions", {
	Text = "目标勾选",
	Values = ObjectiveESPChoices,
	Default = ObjectiveESPChoices,
	Multi = true,
	AllowNull = true
})
Toggles.ObjectiveESPToggle:AddColorPicker("ObjectiveESPColor", { Text = "目标点", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })

Groupboxes.Visuals_ESP_Toggles:AddToggle("DoorESPToggle", {
	Text = "门", Default = false,
	Tooltip = "显示所有门"
})
Toggles.DoorESPToggle:AddColorPicker("DoorESPColor", { Text = "门", Default = Color3.fromRGB(0, 200, 255), Transparency = 0 })

local HidingSpotESPChoices = { "Closet", "Locker", "Hiding_Spot", "Hiding Spot", "Bed", "Double Bed", "Vent", "Dumpster" }
Groupboxes.Visuals_ESP_Toggles:AddToggle("HidingSpotESPToggle", {
	Text = "躲藏点", Default = false,
	Tooltip = "高亮衣柜、储物柜、床、通风管等躲藏点，可在下方逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDropdown("HidingSpotESPOptions", {
	Text = "躲藏点勾选",
	Values = HidingSpotESPChoices,
	Default = HidingSpotESPChoices,
	Multi = true,
	AllowNull = true
})
Toggles.HidingSpotESPToggle:AddColorPicker("HidingSpotESPColor", { Text = "躲藏点", Default = Color3.fromRGB(255, 170, 0), Transparency = 0 })

Groupboxes.Visuals_ESP_Toggles:AddToggle("PlayerESPToggle", {
	Text = "玩家", Default = false, Tooltip = "高亮其他玩家角色"
})
Toggles.PlayerESPToggle:AddColorPicker("PlayerESPColor", { Text = "玩家", Default = Color3.fromRGB(255, 255, 255), Transparency = 0 })

local ChestESPChoices = { "Chest", "Locked Chest", "Toolbox", "Locked Toolbox", "Vine Chest", "Toolshed", "Locked Item Locker", "Mouse" }
Groupboxes.Visuals_ESP_Toggles:AddToggle("ChestESPToggle", {
	Text = "宝箱", Default = false,
	Tooltip = "高亮宝箱与工具箱，可在下方逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDropdown("ChestESPOptions", {
	Text = "宝箱勾选",
	Values = ChestESPChoices,
	Default = ChestESPChoices,
	Multi = true,
	AllowNull = true
})
Toggles.ChestESPToggle:AddColorPicker("ChestESPColor", { Text = "宝箱", Default = Color3.fromRGB(255, 255, 0), Transparency = 0 })

Groupboxes.Visuals_ESP_Toggles:AddToggle("ItemESPToggle", {
	Text = "道具", Default = false,
	Tooltip = "高亮可拾取道具，可在下方逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDropdown("ItemESPOptions", {
	Text = "道具勾选",
	Values = ItemESPChoices,
	Default = ItemESPChoices,
	Multi = true,
	AllowNull = true
})
Toggles.ItemESPToggle:AddColorPicker("ItemESPColor", { Text = "道具", Default = Color3.fromRGB(170, 0, 255), Transparency = 0 })

local CurrencyESPChoices = { "Gold Pile", "Stardust Pile" }
Groupboxes.Visuals_ESP_Toggles:AddToggle("CurrencyESPToggle", {
	Text = "金币", Default = false,
	Tooltip = "高亮金币堆与星尘堆，可在下方逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDropdown("CurrencyESPOptions", {
	Text = "金币勾选",
	Values = CurrencyESPChoices,
	Default = CurrencyESPChoices,
	Multi = true,
	AllowNull = true
})
Toggles.CurrencyESPToggle:AddColorPicker("CurrencyESPColor", { Text = "货币", Default = Color3.fromRGB(255, 255, 0), Transparency = 0 })

Groupboxes.Visuals_ESP_Toggles:AddDivider()

Groupboxes.Visuals_ESP_Toggles:AddToggle("LadderESPToggle", {
	Text = "梯子", Default = false, Tooltip = "高亮所有梯子（单一名称，无需勾选）"
})
Toggles.LadderESPToggle:AddColorPicker("LadderESPColor", { Text = "梯子", Default = Color3.fromRGB(3, 67, 71), Transparency = 0 })

local MiscESPChoices = { "Garage Door", "Fire Alarm", "Shopping Cart", "Fish Tank", "Other" }
Groupboxes.Visuals_ESP_Toggles:AddToggle("MiscESPToggle", {
	Text = "杂项", Default = false,
	Tooltip = "高亮车库门、火警器、购物车等杂项物件，可在下方逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDropdown("MiscESPOptions", {
	Text = "杂项勾选",
	Values = MiscESPChoices,
	Default = MiscESPChoices,
	Multi = true,
	AllowNull = true
})
Toggles.MiscESPToggle:AddColorPicker("MiscESPColor", { Text = "杂项", Default = Color3.fromRGB(255, 255, 255), Transparency = 0 })

Groupboxes.Visuals_ESP_Toggles:AddToggle("RiftDoorESPToggle", {
	Text = "月光门", Default = false, Tooltip = "高亮月光之门（单一名称，无需勾选）"
})
Toggles.RiftDoorESPToggle:AddColorPicker("RiftDoorESPColor", { Text = "月光之门", Default = Color3.fromRGB(170, 0, 255), Transparency = 0 })

Groupboxes.Visuals_ESP_Toggles:AddToggle("EntityESPToggle", {
	Text = "实体", Default = false,
	Tooltip = "高亮实体，在下方实体列表中逐项勾选"
})
Groupboxes.Visuals_ESP_Toggles:AddDivider()
Groupboxes.Visuals_ESP_Toggles:AddDropdown("EntityESPOptions", {
	Text = "实体列表",
	Values = { "Rush","Bash","Scribbles","Teller","DronesStampede","Creak","Noise","Noise_TV","Balls","Portrait","CreakHalloween","Weaveling","Ambush","Eyes","Dupe","Figure","Blitz","Lookman","Snare","Giggle","Gloombat Eggs","Grumble","A-60","A-120","Sally","Jeff the Killer","Groundskeeper","Mandrake Hole","Monument","Bramble","AR0xMBUSH","RNIUSHCG==" },
	Default = { "Rush","Bash","Scribbles","Teller","DronesStampede","Creak","Noise","Noise_TV","Balls","Portrait","CreakHalloween","Weaveling","Ambush","Eyes","Dupe","Figure","Blitz","Lookman","Snare","Giggle","Gloombat Eggs","Grumble","A-60","A-120","Sally","Jeff the Killer","Groundskeeper","Mandrake Hole","Monument","Bramble","AR0xMBUSH","RNIUSHCG==" },
	Multi = true,
	AllowNull = true
})
Toggles.EntityESPToggle:AddColorPicker("EntityESPColor", { Text = "实体", Default = Color3.fromRGB(255, 0, 0), Transparency = 0 })

Groupboxes.Visuals_ESP_Settings = Groupboxes.Visuals_ESP:AddTab("设置")

local function ESPChoiceSelected(OptionsKey, Label)
	local Opt = Options[OptionsKey]
	if not Opt or type(Opt.Value) ~= "table" or not Label then
		return false
	end
	local V = Opt.Value[Label]
	return V ~= nil and V ~= false
end

local CategoryToggleMap = {
	Objectives = "ObjectiveESPToggle",
	Doors = "DoorESPToggle",
	["Hiding Spots"] = "HidingSpotESPToggle",
	Players = "PlayerESPToggle",
	Chests = "ChestESPToggle",
	Items = "ItemESPToggle",
	Currency = "CurrencyESPToggle",
	Ladders = "LadderESPToggle",
	Misc = "MiscESPToggle",
	["Rift Door"] = "RiftDoorESPToggle",
	Entities = "EntityESPToggle",
}
local CategoryOptionsMap = {
	Objectives = "ObjectiveESPOptions",
	["Hiding Spots"] = "HidingSpotESPOptions",
	Chests = "ChestESPOptions",
	Items = "ItemESPOptions",
	Currency = "CurrencyESPOptions",
	Misc = "MiscESPOptions",
	Entities = "EntityESPOptions",
}

local function VisualESPEnabled(Category, ChoiceLabel)
	local T = Toggles[CategoryToggleMap[Category]]
	if not T or not T.Value then
		return false
	end
	if ChoiceLabel ~= nil then
		local OptKey = CategoryOptionsMap[Category]
		if OptKey then
			return ESPChoiceSelected(OptKey, ChoiceLabel)
		end
	end
	return true
end

local ObjectiveLabels = {
	["DepotHalloween"] 		   = "Candy Magic",
	["StairwellLockpickDoor"]  = "Garage Door",
	["Mirror"]				   = "Mirror",
	["ShoppingCart"]		   = "Shopping Cart",
	["StairwellFireAlarm"]     = "Fire Alarm",
	["StairwellScrapper"]	   = "Scrapper",
	["ArchivesPackageDeposit"] = "BoxDeposit",
	["Cellar"] 			   = "Cellar",
	["ArchivesFihTank"]        = "Fih Tank",
	["KeyObtain"]              = "Door Key",
	["ElectricalKeyObtain"]    = "Electrical Key",
	["MinesGenerator"]         = "Generator",
	["FuseObtain"]             = "Generator Fuse",
	["LiveHintBook"]           = "Hint Book",
	["LiveBreakerPolePickup"]  = "Fuse Breaker",
	["LibraryHintPaper"]       = "Hint Paper",
	["PickupItem"]             = "Hint Paper",
	["CringlePresent"]         = "Present",
	["LeverForGate"]           = "Gate Lever",
	["MinesGateButton"]        = "Gate Button",
	["GardenGateButton"]       = "Gate Button",
}

local ObjectiveFamilyFix = {
	["BoxDeposit"] = "Box Deposit",
	["Fih Tank"]   = "Fish Tank",
}

local function ApplyVisualESP_Objective()
	for _, Object in Objects.Objectives do
		local Family, Text, Target
		local Name = Object.Name
		if Name == "TimerLever" then
			Family = "Time Lever"
			Text = "手机拉杆 [+" .. tostring(Object:GetAttribute("AddTime")) .. "秒]"
			Target = Object
		elseif Name == "MinesAnchor" then
			Family = "Anchor"
			Text = "锚点 [" .. Object:WaitForChild("Sign").TextLabel.Text .. "]"
			Target = Object
		elseif Name == "WaterPump" then
			Family = "Water Pump"
			Text = "水泵"
			Target = Object.Wheel
		elseif Name == "VineGuillotine" then
			Family = "Vine Lever"
			Text = "藤蔓拉杆"
			Target = Object.Lever
		else
			local Label = ObjectiveLabels[Name]
			if Label then
				Family = ObjectiveFamilyFix[Label] or Label
				Text = Family
				Target = Object
			end
		end
		if Toggles.ObjectiveESPToggle.Value and Family and ESPChoiceSelected("ObjectiveESPOptions", Family) then
			Functions.AddESP({ Object = Target, Text = Text, Color = Options.ObjectiveESPColor.Value }, true)
		else
			Functions.RemoveESP(Object)
			if Target and Target ~= Object then
				Functions.RemoveESP(Target)
			end
		end
	end
end
Toggles.ObjectiveESPToggle:OnChanged(ApplyVisualESP_Objective)
Options.ObjectiveESPOptions:OnChanged(ApplyVisualESP_Objective)
Options.ObjectiveESPColor:OnChanged(function(Value)
	for _, Object in Objects.Objectives do
		Abysall.ESPLibrary:UpdateObjectColor(Object, Value)
	end
end)

local function ApplyVisualESP_Door()
	for _, Object in Objects.Doors do
		if Toggles.DoorESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "门 " .. Functions.GetDoorNumber(Object), Color = Options.DoorESPColor.Value }, true)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.DoorESPToggle:OnChanged(ApplyVisualESP_Door)
Options.DoorESPColor:OnChanged(function(Value)
	for _, Object in Objects.Doors do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local HidingSpotLabels = {
	Wardrobe = "Closet", ["Backdoor_Wardrobe"] = "Closet", Toolshed = "Closet",
	RetroWardrobe = "Closet", ["Wardrobe-FOOLS26"] = "Closet",
	Locker_Large = "Locker", Rooms_Locker = "Hiding_Spot", Rooms_Locker_Fridge = "Locker",
	Bed = "Bed", Double_Bed = "Double Bed", CircularVent = "Vent", Dumpster = "Dumpster"
}
local function ApplyVisualESP_HidingSpot()
	for _, Object in Objects.HidingSpots do
		local Label = HidingSpotLabels[Object.Name] or (string.find(string.lower(Object.Name), "hidingspot") and "Hiding Spot" or nil)
		if Toggles.HidingSpotESPToggle.Value and Label and ESPChoiceSelected("HidingSpotESPOptions", Label) then
			Functions.AddESP({ Object = Object, Text = Label, Color = Options.HidingSpotESPColor.Value }, true)
		else
			if Label then Functions.RemoveESP(Object) end
		end
	end
end
Toggles.HidingSpotESPToggle:OnChanged(ApplyVisualESP_HidingSpot)
Options.HidingSpotESPOptions:OnChanged(ApplyVisualESP_HidingSpot)
Options.HidingSpotESPColor:OnChanged(function(Value)
	for _, Object in Objects.HidingSpots do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local function ApplyVisualESP_Player()
	task.wait()
	for _, Player in Services.Players:GetPlayers() do
		if Player.Character and Player ~= LocalPlayer then
			if Toggles.PlayerESPToggle.Value and Player:GetAttribute("Alive") == true then
				Functions.AddESP({ Object = Player.Character, Text = Player.Name, Color = Options.PlayerESPColor.Value })
			else
				Functions.RemoveESP(Player.Character)
			end
		end
	end
end
Toggles.PlayerESPToggle:OnChanged(ApplyVisualESP_Player)
Options.PlayerESPColor:OnChanged(function(Value)
	for _, Player in Services.Players:GetPlayers() do
		if Player.Character and Player ~= LocalPlayer then
			Abysall.ESPLibrary:UpdateObjectColor(Player.Character, Value)
		end
	end
end)

local ChestLabels = {
	ChestBox = true, ChestBoxLocked = true, Toolbox = true, Toolbox_Locked = true,
	Chest_Vine = "Vine Chest", Toolshed_Small = "Toolshed", Locker_Small_Locked = "Locked Item Locker", MouseHole = "Mouse"
}
local function ApplyVisualESP_Chest()
	for _, Object in Objects.Chests do
		local Label
		if Object.Name == "ChestBox" or Object.Name == "ChestBoxLocked" then
			Label = Object:GetAttribute("Locked") and "Locked Chest" or "Chest"
		elseif Object.Name == "Toolbox" or Object.Name == "Toolbox_Locked" then
			Label = Object:GetAttribute("Locked") and "Locked Toolbox" or "Toolbox"
		elseif ChestLabels[Object.Name] and ChestLabels[Object.Name] ~= true then
			Label = ChestLabels[Object.Name]
		end
		if Toggles.ChestESPToggle.Value and Label and ESPChoiceSelected("ChestESPOptions", Label) then
			Functions.AddESP({ Object = Object, Text = Label, Color = Options.ChestESPColor.Value }, true)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.ChestESPToggle:OnChanged(ApplyVisualESP_Chest)
Options.ChestESPOptions:OnChanged(ApplyVisualESP_Chest)
Options.ChestESPColor:OnChanged(function(Value)
	for _, Object in Objects.Chests do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local function ApplyVisualESP_Item()
	for _, Object in Objects.Items do
		local Label = ItemNames[Object.Name] or (Object.Name == "Green_Herb" and "Green Herb")
		if Toggles.ItemESPToggle.Value and Label and ESPChoiceSelected("ItemESPOptions", Label) then
			Functions.AddESP({ Object = Object, Text = Label, Color = Options.ItemESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.ItemESPToggle:OnChanged(ApplyVisualESP_Item)
Options.ItemESPOptions:OnChanged(ApplyVisualESP_Item)
Options.ItemESPColor:OnChanged(function(Value)
	for _, Object in Objects.Items do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local function ApplyVisualESP_Currency()
	for _, Object in Objects.Currency do
		local Family, Text
		if Object.Name == "GoldPile" and Object:GetAttribute("GoldValue") then
			Family = "金币"
			Text = "Gold Pile [" .. tostring(Object:GetAttribute("GoldValue")) .. "]"
		elseif Object.Name == "StardustPickup" then
			Family = "Stardust Pile"
			Text = "星尘"
		end
		if Toggles.CurrencyESPToggle.Value and Family and ESPChoiceSelected("CurrencyESPOptions", Family) then
			Functions.AddESP({ Object = Object, Text = Text, Color = Options.CurrencyESPColor.Value }, true)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.CurrencyESPToggle:OnChanged(ApplyVisualESP_Currency)
Options.CurrencyESPOptions:OnChanged(ApplyVisualESP_Currency)
Options.CurrencyESPColor:OnChanged(function(Value)
	for _, Object in Objects.Currency do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local function ApplyVisualESP_Ladder()
	for _, Object in Objects.Ladders do
		if Toggles.LadderESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "梯子", Color = Options.LadderESPColor.Value }, true)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.LadderESPToggle:OnChanged(ApplyVisualESP_Ladder)
Options.LadderESPColor:OnChanged(function(Value)
	for _, Object in Objects.Ladders do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local function ApplyVisualESP_Misc()
	for _, Object in Objects.Misc do
		local Label = Object.Name
		if Object.Name == "StairwellLockpickDoor" or Object.Name == "StiarwellLockpickDoor" then
			Label = "Garage Door"
		elseif Object.Name == "StairwellFireAlarm" then
			Label = "Fire Alarm"
		elseif Object.Name == "ShoppingCart" then
			Label = "Shopping Cart"
		elseif Object.Name == "ArchivesFihTank" or Object.Name == "ArchivesFishTank" then
			Label = "Fish Tank"
		end
		local Family = (Label == Object.Name) and "Other" or Label
		if Toggles.MiscESPToggle.Value and ESPChoiceSelected("MiscESPOptions", Family) then
			Functions.AddESP({ Object = Object, Text = Label, Color = Options.MiscESPColor.Value }, true)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.MiscESPToggle:OnChanged(ApplyVisualESP_Misc)
Options.MiscESPOptions:OnChanged(ApplyVisualESP_Misc)
Options.MiscESPColor:OnChanged(function(Value)
	for _, Object in Objects.Misc do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local function ApplyVisualESP_RiftDoor()
	for _, Object in Objects.RiftDoors do
		if Toggles.RiftDoorESPToggle.Value then
			Functions.AddESP({ Object = Object, Text = "月光门", Color = Options.RiftDoorESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.RiftDoorESPToggle:OnChanged(ApplyVisualESP_RiftDoor)
Options.RiftDoorESPColor:OnChanged(function(Value)
	for _, Object in Objects.RiftDoors do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local EntityESPLabels = {
	JeffTheKiller = "Jeff the Killer", GiggleCeiling = "Giggle",
	Snare = "Snare", GrumbleRig = "Grumble",
	Drakobloxxer = "Drakobloxxer", Hole = "Mandrake Hole", Groundskeeper = "Groundskeeper",
	LiveEntityBramble = "Bramble", Figure = "Figure", FigureRig = "Figure", FigureRagdoll = "Figure",
	FakeDoor = "Dupe", DoorFake = "Dupe"
}

local NodeEntities = {
	Rush = true, Bash = true, Scribbles = true, DronesStampede = true, Ambush = true, Eyes = true, Blitz = true, Lookman = true, ["A-60"] = true, ["A-120"] = true, Sally = true, ["Jeff The Killer"] = true, Monument = true, ["AR0xMBUSH"] = true, ["RNIUSHCG=="] = true
}

local function ApplyVisualESP_Entity()
	for _, Object in Objects.Entities do
		if Toggles.EntityESPToggle.Value then
			local Label = EntityESPLabels[Object.Name]
			if not Label and Entities[Object.Name] then Label = Entities[Object.Name].Alias end
			if Label and ESPChoiceSelected("EntityESPOptions", Label) then
				Functions.AddESP({ Object = Object, Text = Label, Color = Options.EntityESPColor.Value }, NodeEntities[Label] ~= true)
			else
				Functions.RemoveESP(Object)
			end
		else
			Functions.RemoveESP(Object)
		end
	end
end
Toggles.EntityESPToggle:OnChanged(ApplyVisualESP_Entity)
Options.EntityESPOptions:OnChanged(ApplyVisualESP_Entity)
Options.EntityESPColor:OnChanged(function(Value)
	for _, Object in Objects.Entities do Abysall.ESPLibrary:UpdateObjectColor(Object, Value) end
end)

local ESPStyleSchemes = {
	Abysall = {
		Objective = Color3.fromRGB(0, 255, 0), Door = Color3.fromRGB(0, 200, 255),
		HidingSpot = Color3.fromRGB(255, 170, 0), Player = Color3.fromRGB(255, 255, 255),
		Chest = Color3.fromRGB(255, 255, 0), Item = Color3.fromRGB(170, 0, 255),
		Currency = Color3.fromRGB(255, 255, 0), Ladder = Color3.fromRGB(3, 67, 71),
		Misc = Color3.fromRGB(255, 255, 255), RiftDoor = Color3.fromRGB(170, 0, 255),
		Entity = Color3.fromRGB(255, 0, 0), Font = "GothamBold",
	},
	MSP = {
		Objective = Color3.fromRGB(0, 255, 0), Door = Color3.fromRGB(0, 244, 255),
		HidingSpot = Color3.fromRGB(0, 100, 0), Player = Color3.fromRGB(255, 255, 255),
		Chest = Color3.fromRGB(150, 75, 0), Item = Color3.fromRGB(255, 0, 240),
		Currency = Color3.fromRGB(255, 255, 0), Ladder = Color3.fromRGB(255, 255, 255),
		Misc = Color3.fromRGB(255, 255, 255), RiftDoor = Color3.fromRGB(0, 244, 255),
		Entity = Color3.fromRGB(255, 0, 0), Font = "RobotoCondensed",
	},
}

local function SetESPStyleElement(El, V)
	if El and type(El.SetValue) == "function" then
		El:SetValue(V)
	elseif El then
		El.Value = V
	end
end

Options.ESPStylePreset:OnChanged(function(Value)
	local Style
	if type(Value) == "string" and ESPStyleSchemes[Value] then
		Style = Value
	elseif Value == 2 then
		Style = "MSP"
	else
		Style = "Abysall"
	end
	local Scheme = ESPStyleSchemes[Style]
	local function ApplyStyleColor(OptKey, ListGetter, Col)
		pcall(function() SetESPStyleElement(Options[OptKey], Col) end)
		pcall(function()
			for _, Object in ListGetter() do
				Abysall.ESPLibrary:UpdateObjectColor(Object, Col)
			end
		end)
	end

	ApplyStyleColor("ObjectiveESPColor",  function() return Objects.Objectives end,  Scheme.Objective)
	ApplyStyleColor("DoorESPColor",       function() return Objects.Doors end,       Scheme.Door)
	ApplyStyleColor("HidingSpotESPColor", function() return Objects.HidingSpots end, Scheme.HidingSpot)
	ApplyStyleColor("PlayerESPColor",     function() return {} end,                  Scheme.Player)
	ApplyStyleColor("ChestESPColor",      function() return Objects.Chests end,      Scheme.Chest)
	ApplyStyleColor("ItemESPColor",       function() return Objects.Items end,       Scheme.Item)
	ApplyStyleColor("CurrencyESPColor",   function() return Objects.Currency end,    Scheme.Currency)
	ApplyStyleColor("LadderESPColor",     function() return Objects.Ladders end,     Scheme.Ladder)
	ApplyStyleColor("MiscESPColor",       function() return Objects.Misc end,        Scheme.Misc)
	ApplyStyleColor("RiftDoorESPColor",   function() return Objects.RiftDoors end,   Scheme.RiftDoor)
	ApplyStyleColor("EntityESPColor",     function() return Objects.Entities end,    Scheme.Entity)

	pcall(function() Abysall.ESPLibrary:SetFont(Enum.Font[Scheme.Font]) end)
	pcall(function() SetESPStyleElement(Options.ESPTextFont, Scheme.Font) end)
	local Appliers = {
		ApplyVisualESP_Objective, ApplyVisualESP_Door, ApplyVisualESP_HidingSpot,
		ApplyVisualESP_Player, ApplyVisualESP_Chest, ApplyVisualESP_Item,
		ApplyVisualESP_Currency, ApplyVisualESP_Ladder, ApplyVisualESP_Misc,
		ApplyVisualESP_RiftDoor, ApplyVisualESP_Entity,
	}
	for _, Fn in ipairs(Appliers) do
		pcall(Fn)
	end
end)

Groupboxes.Visuals_ESP_Settings:AddToggle("ESPRainbow",     { Text = "彩虹效果", Default = false, Tooltip = "让ESP目标呈现彩虹变色" })
Groupboxes.Visuals_ESP_Settings:AddToggle("ESPShowDistance",{ Text = "显示距离",  Default = true,  Tooltip = "显示你与目标之间的距离" })
Groupboxes.Visuals_ESP_Settings:AddDivider()
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPFillTransparency",        { Text = "填充透明度",         Min = 0, Max = 1, Default = 0.75, Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPOutlineTransparency",     { Text = "轮廓透明度",      Min = 0, Max = 1, Default = 0,    Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTextTransparency",        { Text = "文本透明度",         Min = 0, Max = 1, Default = 0,    Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTextOutlineTransparency", { Text = "文本描边透明度", Min = 0, Max = 1, Default = 0,    Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPFadeTime",                { Text = "显示时间",                 Min = 0, Max = 1, Default = 0.25, Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPRenderLimit",             { Text = "渲染距离",              Min = 30, Max = 240, Default = 240, Rounding = 0, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTextSize",                { Text = "文本大小",                 Min = 12, Max = 24, Default = 20, Rounding = 0, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddDropdown("ESPTextFont", {
	Text = "文字字体",
	Values = { "Legacy","Arial","ArialBold","SourceSans","SourceSansBold","SourceSansLight","SourceSansItalic","Bodoni","Garamond","Cartoon","Code","Highway","SciFi","Arcade","Fantasy","Antique","SourceSansSemibold","Gotham","GothamMedium","GothamBold","GothamBlack","AmaticSC","Bangers","Creepster","DenkOne","Fondamento","FredokaOne","GrenzeGotisch","IndieFlower","JosefinSans","Jura","Kalam","LuckiestGuy","Merriweather","Michroma","Nunito","Oswald","PatrickHand","PermanentMarker","Roboto","RobotoCondensed","RobotoMono","Sarpanch","SpecialElite","TitilliumWeb","Ubuntu","BuilderSans","BuilderSansMedium","BuilderSansBold","BuilderSansExtraBold","Arimo","ArimoBold" },
	Default = 12
})
Groupboxes.Visuals_ESP_Settings:AddDivider()
Groupboxes.Visuals_ESP_Settings:AddDropdown("ESPTracersOrigin",  { Text = "射线起点", Values = { "Bottom","Center","Top","Mouse" }, Default = 1 })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTracerThickness",  { Text = "射线粗细", Min = 0.5, Max = 2, Default = 0.75, Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddToggle("ESPTracersToggle",    { Text = "启用射线", Default = false, Tooltip = "向ESP目标绘制射线" })
Groupboxes.Visuals_ESP_Settings:AddDivider()
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPArrowsRadius",     { Text = "箭头半径", Min = 100, Max = 500, Default = 250, Rounding = 0, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddToggle("ESPArrowsToggle",     { Text = "启用箭头", Default = false, Tooltip = "显示指向屏幕外目标的箭头" })

Abysall.ESPLibrary:SetRainbow(false)
Abysall.ESPLibrary:SetShowDistance(true)
Abysall.ESPLibrary:SetFillTransparency(0.75)
Abysall.ESPLibrary:SetOutlineTransparency(0)
Abysall.ESPLibrary:SetTextTransparency(0)
Abysall.ESPLibrary:SetTextOutlineTransparency(0)
Abysall.ESPLibrary:SetRenderLimit(240)
Abysall.ESPLibrary:SetFadeTime(0.25)
Abysall.ESPLibrary:SetTextSize(20)
Abysall.ESPLibrary:SetFont(Enum.Font.Highway)
Abysall.ESPLibrary:SetTracers(false)
Abysall.ESPLibrary:SetTracerSize(0.75)
Abysall.ESPLibrary:SetTracerOrigin("Bottom")
Abysall.ESPLibrary:SetArrows(false)
Abysall.ESPLibrary:SetArrowRadius(250)
Abysall.ESPLibrary:SetDistanceSizeRatio(0.8)

Toggles.ESPRainbow:OnChanged(function(V)        Abysall.ESPLibrary:SetRainbow(V) end)
Toggles.ESPShowDistance:OnChanged(function(V)   Abysall.ESPLibrary:SetShowDistance(V) end)
Options.ESPFillTransparency:OnChanged(function(V)        Abysall.ESPLibrary:SetFillTransparency(V) end)
Options.ESPOutlineTransparency:OnChanged(function(V)     Abysall.ESPLibrary:SetOutlineTransparency(V) end)
Options.ESPTextTransparency:OnChanged(function(V)        Abysall.ESPLibrary:SetTextTransparency(V) end)
Options.ESPTextOutlineTransparency:OnChanged(function(V) Abysall.ESPLibrary:SetTextOutlineTransparency(V) end)
Options.ESPFadeTime:OnChanged(function(V)        Abysall.ESPLibrary:SetFadeTime(V) end)
Options.ESPRenderLimit:OnChanged(function(V)     Abysall.ESPLibrary:SetRenderLimit(V) end)
Options.ESPTextSize:OnChanged(function(V)        Abysall.ESPLibrary:SetTextSize(V) end)
Options.ESPTextFont:OnChanged(function(V)        Abysall.ESPLibrary:SetFont(Enum.Font[V]) end)
Toggles.ESPTracersToggle:OnChanged(function(V)   Abysall.ESPLibrary:SetTracers(V) end)
Options.ESPTracersOrigin:OnChanged(function(V)   Abysall.ESPLibrary:SetTracerOrigin(V) end)
Options.ESPTracerThickness:OnChanged(function(V) Abysall.ESPLibrary:SetTracerSize(V) end)
Toggles.ESPArrowsToggle:OnChanged(function(V)    Abysall.ESPLibrary:SetArrows(V) end)
Options.ESPArrowsRadius:OnChanged(function(V)    Abysall.ESPLibrary:SetArrowRadius(V) end)

Tabs.Floors:UpdateWarningBox({
	Visible = true,
	Title = "兼容性提示",
	Text = "红色标记的功能在当前楼层不生效",
})
Groupboxes.Floors_Automation = Tabs.Floors:AddRightGroupbox("自动化")

Groupboxes.Floors_Automation:AddToggle("SkipSeekMines", {
	Text = "跳过 Seek 追逐战（矿井）",
	Default = false,
	Tooltip = "跳过整个 Seek 追逐战",
	Risky = Floor ~= "Mines"
})

Toggles.SkipSeekMines:OnChanged(function(Value)
	if Value then
		if Floor ~= "Mines" then
			return
		end
		task.spawn(function()
			local MinesSkipSeekCurrentRooms

			repeat
				if not Toggles.SkipSeekMines.Value then
					return
				end

				MinesSkipSeekCurrentRooms = workspace:FindFirstChild("CurrentRooms")
				task.wait()
			until MinesSkipSeekCurrentRooms

			local MinesSkipSeekStartRoom

			repeat
				if not Toggles.SkipSeekMines.Value then
					return
				end

				MinesSkipSeekCurrentRooms = workspace:FindFirstChild("CurrentRooms")

				if MinesSkipSeekCurrentRooms then
					MinesSkipSeekStartRoom = MinesSkipSeekCurrentRooms:FindFirstChild("42")
				end

				task.wait()
			until MinesSkipSeekStartRoom

			local MinesSkipSeekStartDoor

			repeat
				if not Toggles.SkipSeekMines.Value then
					return
				end

				MinesSkipSeekStartDoor = MinesSkipSeekStartRoom:FindFirstChild("Door", true)
				task.wait()
			until MinesSkipSeekStartDoor

			repeat
				if not Toggles.SkipSeekMines.Value then
					return
				end

				task.wait()
			until MinesSkipSeekStartDoor:GetAttribute("Opened") == true

			if Character and Character:GetAttribute("Minecarting") == true then
				Character:SetAttribute("Minecarting", false)
			end

			for _, MinesSkipSeekRoomNumber in ipairs({
				43, 44, 45, 46, 47, 48, 49,
				78, 79, 80, 81, 82, 83
			}) do
				if not Toggles.SkipSeekMines.Value then
					return
				end

				local MinesSkipSeekRoom

				repeat
					if not Toggles.SkipSeekMines.Value then
						return
					end

					MinesSkipSeekCurrentRooms = workspace:FindFirstChild("CurrentRooms")

					if MinesSkipSeekCurrentRooms then
						MinesSkipSeekRoom = MinesSkipSeekCurrentRooms:FindFirstChild(
							tostring(MinesSkipSeekRoomNumber)
						)
					end

					task.wait()
				until MinesSkipSeekRoom

				local MinesSkipSeekDoor

				repeat
					if not Toggles.SkipSeekMines.Value then
						return
					end

					MinesSkipSeekDoor = MinesSkipSeekRoom:FindFirstChild("Door", true)
					task.wait()
				until MinesSkipSeekDoor

				repeat
					if not Toggles.SkipSeekMines.Value then
						return
					end

					if Character then
						Character:PivotTo(MinesSkipSeekDoor:GetPivot())
					end

					task.wait()
				until MinesSkipSeekDoor:GetAttribute("Opened") == true

				if MinesSkipSeekRoomNumber == 49 or MinesSkipSeekRoomNumber == 83 then
					if not Character then
						return
					end

					local MinesSkipSeekVoidPivot = Character:GetPivot()
					MinesSkipSeekVoidPivot = MinesSkipSeekVoidPivot + Vector3.new(0, -1000, 0)

					task.wait(0.3)

					for MinesSkipSeekVoidCount = 1, 12 do
						Character:PivotTo(MinesSkipSeekVoidPivot)
					end

					for MinesSkipSeekVoidCount = 1, 12 do
						Character:PivotTo(MinesSkipSeekVoidPivot)
					end

					for MinesSkipSeekVoidCount = 1, 12 do
						Character:PivotTo(MinesSkipSeekVoidPivot)
					end

					task.wait(0.3)

					for MinesSkipSeekVoidCount = 1, 6 do
						Character:PivotTo(MinesSkipSeekVoidPivot)
					end
				end

				if MinesSkipSeekRoomNumber == 83 then
					return
				end
			end
		end)
	end
end)

Groupboxes.Floors_Automation:AddToggle("AutoSteerMinecart", {
	Text = "自动矿车", Default = false, Tooltip = "自动完成矿车追逐",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Automation:AddSlider("AutoSteerMinecartTurnDistance", {
	Text = "拐弯距离", Min = 20, Max = 40, Default = 30, Rounding = 0,
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Automation:AddSlider("AutoSteerMinecartDuckDistance", {
	Text = "下蹲距离", Min = 20, Max = 40, Default = 30, Rounding = 0,
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Automation:AddDivider()
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalk",             { Text = "自动房间",       Default = false, Tooltip = "在 The Rooms 中自动移动并躲避实体" })
Groupboxes.Floors_Automation:AddSlider("RoomsAutoWalkPathfindTimeout", { Text = "寻路延迟", Min = 0.5, Max = 3, Default = 1, Rounding = 1 })
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalkIgnoreA60",    { Text = "绕过 A-60",      Default = false, Tooltip = "存在 A-60 时继续行走，并自动开启位置伪装" })
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalkShowPathToggle", { Text = "显示路径",       Default = false, Tooltip = "显示 Rooms 自动寻路的当前路径" })
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalkSpoofFootsteps", {
    Text = "伪装脚步声", Default = false, Tooltip = "让其他逻辑看起来像在正常行走",
    Disabled = not Functions.CheckCompatability({"hookmetamethod", "newcclosure", "getnamecallmethod"}), DisabledTooltip = Globals.IncompatibleMessage
})

Toggles.RoomsAutoWalk:OnChanged(function()
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "PathNode" then Object:Destroy() end
	end
end)
Toggles.RoomsAutoWalkShowPathToggle:AddColorPicker("RoomsAutoWalkShowPathColor", { Text = "路径", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })
Toggles.RoomsAutoWalkShowPathToggle:OnChanged(function(Value)
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "PathNode" then Object.Transparency = Value and 0.5 or 1 end
	end
end)
Options.RoomsAutoWalkShowPathColor:OnChanged(function(Value)
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "PathNode" then Object.Color = Value end
	end
end)

Functions.RoomsAutoWalk = {}
Functions.RoomsAutoWalk.GetNearestHidingSpot = function()
	local Nearest = { Distance = math.huge, Object = nil }
	for _, Object in Objects.HidingSpots do
		if Object.PrimaryPart and Object:FindFirstChild("HidePrompt") then
			local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
			if Distance < Nearest.Distance and Object.PrimaryPart.Position.Y > -10 then
				local HiddenPlayer = Object:FindFirstChild("HiddenPlayer", true)
				if HiddenPlayer and not HiddenPlayer.Value then
					Nearest.Distance = Distance
					Nearest.Object = Object
				end
			end
		end
	end
	return Nearest.Object
end

local RoomsEntityList = { "RushMoving","AmbushMoving","BackdoorRush","A60","A120","CustomEntity","GlitchRush","GlitchAmbush" }
Functions.RoomsAutoWalk.GetPathfindTarget = function()
	for _, Object in Services.Workspace:GetChildren() do
		if table.find(RoomsEntityList, Object.Name) and Object.PrimaryPart then
			local Y = Object.PrimaryPart.Position.Y
			if Y > -10 and Y < 150 then
				if Object.Name == "A60" and not Toggles.RoomsAutoWalkIgnoreA60.Value or Object.Name ~= "A60" then
					return Functions.RoomsAutoWalk.GetNearestHidingSpot() or CurrentRooms[tostring(LatestRoom.Value)]:FindFirstChild("RoomExit")
				end
			end
		end
	end
	return CurrentRooms[tostring(LatestRoom.Value)]:FindFirstChild("RoomExit")
end

Connections.RoomsAutoWalkHandler = Services.RunService.Heartbeat:Connect(function()
	if Floor ~= "Rooms" or not Toggles.RoomsAutoWalk.Value or Globals.RoomsAutoWalkActive or not CollisionPart or LatestRoom.Value >= 1000 then return end
	Globals.RoomsAutoWalkActive = true

	local Path = Services.PathfindingService:CreatePath({
		AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4,
		AgentRadius = 1.5, AgentHeight = 1.5, Costs = { StuckPart = 8 }
	})

	if Toggles.RoomsAutoWalkIgnoreA60.Value and not Toggles.PositionSpoof.Value then
		Toggles.PositionSpoof:SetValue(true)
	end

	local TargetPart = Functions.RoomsAutoWalk.GetPathfindTarget()
	if not TargetPart then
		Globals.RoomsAutoWalkActive = false
		return
	end

	local TargetPosition
	if TargetPart.Name == "RoomExit" then
		TargetPosition = TargetPart.Position
	elseif TargetPart:FindFirstChild("HidePrompt") then
		for _, Part in TargetPart:GetDescendants() do
			if Part:IsA("BasePart") then Part.CanCollide = false end
		end
		TargetPosition = TargetPart.PrimaryPart.Position
	end

	if CollisionPart.Anchored and not TargetPart:FindFirstChild("HidePrompt") then
		Character:SetAttribute("Hiding", true)
		RemotesFolder.CamLock:FireServer()
		Character:SetAttribute("Hiding", false)
	end
	-- DontGroup
	local CurrentRoom = CurrentRooms[tostring(LatestRoom.Value)]
	if CurrentRoom:FindFirstChild("Door") then
		CurrentRoom.Door.Door.CanCollide = false
	end

	if not TargetPosition or LocalPlayer:DistanceFromCharacter(TargetPosition) >= 750 then
		Globals.RoomsAutoWalkActive = false
		return
	end

	Path:ComputeAsync(CollisionPart.Position, TargetPosition)
	local Waypoints = Path:GetWaypoints()

	if #Waypoints == 0 then
		local RoomExit = CurrentRoom:FindFirstChild("RoomExit")
		if RoomExit then Humanoid:MoveTo(RoomExit.Position) end
		Globals.RoomsAutoWalkActive = false
		return
	end

	for _, Node in Globals.RoomsNodesFolder:GetChildren() do
		if Node.Name == "PathNode" then Node:Destroy() end
	end

	for _, Waypoint in Waypoints do
		local Block = Instance.new("Part", Globals.RoomsNodesFolder)
		Block.Transparency = Toggles.RoomsAutoWalkShowPathToggle.Value and 0.5 or 1
		Block.Size = Vector3.one
		Block.Position = Waypoint.Position
		Block.Shape = Enum.PartType.Ball
		Block.CanCollide = false
		Block.Anchored = true
		Block.Name = "PathNode"
		Block.Color = Options.RoomsAutoWalkShowPathColor.Value
		Block.Material = Enum.Material.Neon
	end

	local Stuck = false
	for _, Waypoint in Waypoints do
		if Stuck or not Toggles.RoomsAutoWalk.Value then break end

		local Finished = false
		local Start = tick()

		local StepConnection = Services.RunService.RenderStepped:Connect(function()
			if Stuck or not Toggles.RoomsAutoWalk.Value then Finished = true return end

			local NewTarget = Functions.RoomsAutoWalk.GetPathfindTarget()
			if NewTarget and NewTarget:FindFirstChild("HidePrompt") and not TargetPart:FindFirstChild("HidePrompt") then
				Finished = true return
			end
			if TargetPart:FindFirstChild("HidePrompt") then
				local HidePrompt = TargetPart:FindFirstChild("HidePrompt")
				if LocalPlayer:DistanceFromCharacter(TargetPosition) < HidePrompt.MaxActivationDistance
					and Character:GetAttribute("Hiding") ~= true
				then
					Functions.ForceFirePrompt(HidePrompt)
				end
			end
			local FlatPos = Vector3.new(Waypoint.Position.X, RootPart.Position.Y, Waypoint.Position.Z)
			if LocalPlayer:DistanceFromCharacter(FlatPos) < 5 then Finished = true end
			Humanoid:MoveTo(Waypoint.Position)
		end)

		while not Finished do
			if tick() - Start > Options.RoomsAutoWalkPathfindTimeout.Value then
				local StuckBlock = Instance.new("Part", Globals.RoomsNodesFolder)
				StuckBlock.Transparency = 1
				StuckBlock.Size = Vector3.one
				StuckBlock.CFrame = Collision.CFrame
				StuckBlock.Shape = Enum.PartType.Ball
				StuckBlock.CanCollide = false
				StuckBlock.Anchored = true
				StuckBlock.Name = "StuckPart"
				local Modifier = Instance.new("PathfindingModifier", StuckBlock)
				Modifier.Label = "StuckPart"
				Stuck = true
				break
			end
			task.wait()
		end
		StepConnection:Disconnect()
		Humanoid:MoveTo(RootPart.Position)
	end

	Globals.RoomsAutoWalkActive = false
end)

Connections.RoomsHandler = CurrentRooms.ChildAdded:Connect(function(Room)
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "StuckPart" then Object:Destroy() end
	end

	if Room:GetAttribute("RawName") and string.find(Room:GetAttribute("RawName"), "Eyestalk") then
        local PreviousNode = nil

		local function CreateEyestalkNode(WaypointPos)
			local NewNode = Instance.new("Part")
			NewNode.Size = Vector3.one
			NewNode.Transparency = 1
			NewNode.Parent = Globals.SeekNodesFolder
			NewNode.Anchored = true
			NewNode.Position = WaypointPos
			NewNode.CanCollide = false
			NewNode.Name = "SeekLightNode"

			local PrevNode = PreviousNode or NewNode
			PreviousNode = NewNode

			local NewBeam = Instance.new("Beam")
			NewBeam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Options.ShowEyestalkPathColor.Value), ColorSequenceKeypoint.new(1, Options.ShowEyestalkPathColor.Value) })
			NewBeam.FaceCamera = true
			NewBeam.Width0 = 0.2
			NewBeam.Width1 = 0.2
			NewBeam.Brightness = 10
			NewBeam.LightInfluence = 0
			NewBeam.LightEmission = 0
			NewBeam.Enabled = true

			local Vis = Toggles.ShowEyestalkPathToggle.Value and 0 or 1
			NewBeam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, Vis), NumberSequenceKeypoint.new(1, Vis) })
			NewBeam.Parent = Globals.SeekNodesFolder

			local A0 = Instance.new("Attachment", NewNode)
			local A1 = Instance.new("Attachment", PrevNode)
			NewBeam.Attachment0 = A0
			NewBeam.Attachment1 = A1

			table.insert(Objects.EyestalkHighlights, NewBeam)
		end

		Room:WaitForChild("RoomEntrance", 9e9)
		Room:WaitForChild("RoomExit", 9e9)

		while not Room:GetAttribute("PathFound") do
			if Toggles.ShowEyestalkPathToggle.Value then
				local EyePath = game:GetService("PathfindingService"):CreatePath({
					AgentCanJump = false, AgentCanClimb = false, WaypointSpacing = 2, AgentRadius = 1, AgentHeight = 1
				})
				EyePath:ComputeAsync(RootPart.Position, Room.RoomExit.Position)
				if EyePath.Status == Enum.PathStatus.Success then
					Room:SetAttribute("PathFound", true)
					for _, Waypoint in EyePath:GetWaypoints() do
						CreateEyestalkNode(Waypoint.Position)
						task.wait()
					end
                    break
				end
			end
			task.wait(0.25)
		end
	end
end)

Groupboxes.Floors_Completion = Tabs.Floors:AddRightGroupbox("自动")
Groupboxes.Floors_Completion:AddButton({
    Text = "自动完成200门水坝",
    Tooltip = "自动传送到每个水泵并交互",
    Func = function()
        if LatestRoom.Value < 100 or Floor ~= "Mines" then
            Functions.Notify({Title = "必须在房间 200 才能执行此操作"})
            return
        end

		local IsCutscene = false
		local CutsceneConnection = RemotesFolder.Cutscene.OnClientEvent:Connect(function()
			IsCutscene = true
			task.wait(7)
			IsCutscene = false
		end)

        local function GetNextPump()
            local Highest = {
                Height = -69420,
                Object = nil
            }
            for _, Object in pairs(Objects.Objectives) do
                if Object.Name == "WaterPump" and Object:GetAttribute("BCNK_Completed") ~= true then
                    if Object.PrimaryPart and Object.PrimaryPart.Position.Y > Highest.Height then
                        Highest.Object = Object
                        Highest.Height = Object.PrimaryPart.Position.Y
                    end
                end
            end
            return Highest.Object
        end

        local function HandlePump(Pump)

            while task.wait(0.1) do
				if IsCutscene then
					continue
				end

                Character:PivotTo(Pump:GetPivot())

                local Prompt = Pump:FindFirstChild("ValvePrompt", true)
                if Prompt then
                    Functions.ForceFirePrompt(Prompt)
                end

                if Pump:GetAttribute("BCNK_Completed") then
                    break
                end
            end
        end

        Functions.Notify({Title = "正在尝试完成水阀", Body = "请稍候"})
        while task.wait(0.1) do
            local Pump = GetNextPump()
            if Pump then
                HandlePump(Pump)
            else
                break
            end
        end
        Functions.Notify({Title = "水阀已全部完成"})
    end
})

Groupboxes.Floors_Completion:AddButton({
    Text = "自动完成Cringle",
    Tooltip = "立即完成该任务",
    Func = function()
        local TouchPart = CurrentRooms:FindFirstChild("RippleExitDoor", true)
        if TouchPart then
            Character:PivotTo(TouchPart:GetPivot())
        end
    end
})

Groupboxes.Floors_Visuals = Tabs.Floors:AddLeftGroupbox("视觉")
Groupboxes.Floors_Visuals:AddToggle("ShowSeekPathToggle", {
	Text = "显示 Seek 路径", Default = false, Tooltip = "在 Seek 追逐中显示正确路线",
	Risky = Floor ~= "Mines"
})
Toggles.ShowSeekPathToggle:AddColorPicker("ShowSeekPathColor", { Text = "Seek 路径", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })

local function UpdateBeamVisibility(BeamTable, ColorKey, Visible)
	local Vis = Visible and 0 or 1
	local Seq = NumberSequence.new({ NumberSequenceKeypoint.new(0, Vis), NumberSequenceKeypoint.new(1, Vis) })
	for _, Beam in BeamTable do Beam.Transparency = Seq end
end
local function UpdateBeamColor(BeamTable, Value)
	local Seq = ColorSequence.new({ ColorSequenceKeypoint.new(0, Value), ColorSequenceKeypoint.new(1, Value) })
	for _, Beam in BeamTable do Beam.Color = Seq end
end

Toggles.ShowSeekPathToggle:OnChanged(function(V)  UpdateBeamVisibility(Objects.SeekHighlights, "ShowSeekPathColor", V) end)
Options.ShowSeekPathColor:OnChanged(function(V)   UpdateBeamColor(Objects.SeekHighlights, V) end)

Groupboxes.Floors_Visuals:AddToggle("ShowEyestalkPathToggle", {
	Text = "显示 Eyestalk 路径", Default = false, Tooltip = "在 Eyestalk 追逐中显示正确路线",
	Risky = Floor ~= "Garden"
})
Toggles.ShowEyestalkPathToggle:AddColorPicker("ShowEyestalkPathColor", { Text = "Eyestalk 路径", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })
Toggles.ShowEyestalkPathToggle:OnChanged(function(V) UpdateBeamVisibility(Objects.EyestalkHighlights, "ShowEyestalkPathColor", V) end)
Options.ShowEyestalkPathColor:OnChanged(function(V)  UpdateBeamColor(Objects.EyestalkHighlights, V) end)

Groupboxes.Floors_Bypass = Tabs.Floors:AddLeftGroupbox("绕过")
Groupboxes.Floors_Bypass:AddToggle("RemoveSeekTrigger", {
	Text = "删除 Seek 触发器", Default = false, Tooltip = "禁用 Seek 追逐触发器",
	Risky = not (Floor == "Fools" or Floor == "OldHotel"),
	Disabled = not Functions.CheckCompatability({"firetouchinterest"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Bypass:AddToggle("RemoveFigure", {
	Text = "删除 Figure", Default = false, Tooltip = "彻底移除实体 Figure（不一定生效）",
	Risky = not (Floor == "Fools" or Floor == "OldHotel" or Floor == "Mines"),
	Disabled = not Functions.CheckCompatability({"isnetworkowner"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Bypass:AddToggle("AutoRevive", {
	Text = "无限复活", Default = false, Tooltip = "死亡后自动无限复活",
	Risky = not (Floor == "Fools" or Floor == "OldHotel")
})
Groupboxes.Floors_Bypass:AddToggle("FigureGodmode", {
	Text = "防 Figure", Default = false, Tooltip = "免受 Figure 伤害",
	Risky = not (Floor == "Fools" or Floor == "OldHotel")
})
Groupboxes.Floors_Bypass:AddDivider()
Groupboxes.Floors_Bypass:AddToggle("RemoveBasementGate",  { Text = "移除地下室闸门",   Default = false, Tooltip = "移除地下室房间的闸门",            Risky = not (Floor == "Fools" or Floor == "OldHotel") })
Groupboxes.Floors_Bypass:AddToggle("RemovePaintingsDoor", { Text = "移除油画房石门",  Default = false, Tooltip = "移除油画房的壁炉门", Risky = not (Floor == "Fools" or Floor == "OldHotel") })
Groupboxes.Floors_Bypass:AddToggle("RemoveSkeletonDoor",  { Text = "移除骷髅门",   Default = false, Tooltip = "移除医务室的骷髅门",    Risky = Floor ~= "Fools" })

local ObstructionNames = { ThingToOpen = "RemoveBasementGate", MovingDoor = "RemovePaintingsDoor", Wax_Door = "RemoveSkeletonDoor" }
for ObjName, ToggleName in ObstructionNames do
	Toggles[ToggleName]:OnChanged(function(Value)
		for _, Object in Objects.Obstructions do
			if Object.Name == ObjName then
				Object:PivotTo(Value and CFrame.new(-10000, -10000, -10000) or Object:GetAttribute("OriginalPosition"))
			end
		end
	end)
end

Groupboxes.Floors_Farming = Tabs.Floors:AddLeftGroupbox("刷取旋钮（已被屏蔽）")
Groupboxes.Floors_Farming:AddToggle("KnobFarm", {
    Text = "旋钮刷取",
    Default = false,
    Tooltip = "自动刷旋钮，反复死亡并复活",
	Risky = Floor ~= "Ballz",
})

Groupboxes.Floors_Farming:AddButton({
    Text = "开始旋钮刷取",
    Tooltip = "开始刷旋钮，金币足够时点击此按钮",
    Func = function()
		if LatestRoom.Value ~= 0 then
			Functions.Notify({Title = "必须在房间 0 才能使用此功能"})
			return
		end

		if LocalPlayer.PlayerGui:FindFirstChild("TopbarUI") then 
			local GoldCount = LocalPlayer.PlayerGui.TopbarUI.Topbar.StatsTopbarHandler.StatModules.Gold.GoldVal
			if GoldCount.Value <= 0 then
				Functions.Notify({Title = "必须有金币才能执行此操作"})
				return
			end
		end

        Globals.KnobFarmStarted = true
    end
})

Groupboxes.Floors_Farming:AddDivider()
Groupboxes.Floors_Farming:AddButton({
	Text = "开始死亡刷取",
	DoubleClick = true,
	Tooltip = "自动刷死亡次数，不断加入新对局",
	Func = function()
		__DeathFarm()
	end,

	Disabled = not Functions.CheckCompatability({"fireproximityprompt", "firesignal"}),
	DisabledTooltip = Globals.ImcompatibleMessage
})
Groupboxes.Floors_Farming:AddButton({
	Text = "复制死亡刷取 Loadstring",
	DoubleClick = false,
	Tooltip = "复制死亡刷取 loadstring 到剪贴板",
	Func = function()
		toclipboard([==[
			__DeathFarm()
		]==])
		Library:Notify("Loadstring 已复制到剪贴板")
	end,

	Disabled = not Functions.CheckCompatability({"fireproximityprompt", "firesignal"}),
	DisabledTooltip = Globals.ImcompatibleMessage
})

Toggles.KnobFarm:OnChanged(function(Value)
    if Value then
        Functions.Notify({Title = "请先收集一些金币", Body = "准备好后点击「开始旋钮刷取」"})
	else
		Globals.KnobFarmStarted = false
    end
end)

Globals.KnobFarmActive = false
Globals.KnobFarmStarted = false
Connections.KnobFarm = Services.RunService.Heartbeat:Connect(function()
	if Toggles.KnobFarm.Value and Globals.KnobFarmStarted then
		if not Globals.KnobFarmActive then
			Globals.KnobFarmActive = true
			if Functions.CheckCompatability({"replicatesignal"}) then
				Abysall.Environment.replicatesignal(LocalPlayer.Kill)
			else
				LocalPlayer.Character.Humanoid.Health = 0
			end
			while task.wait() do
				if LocalPlayer:GetAttribute("Alive") then
					break
				end
			end
			RemotesFolder.Statistics:FireServer()
			task.wait(0.25)
			Globals.KnobFarmActive = false
		end
	end
end)

local MainHook
local OtherHook
if Functions.CheckCompatability({"hookmetamethod", "newcclosure", "getnamecallmethod"}) then
	MainHook = Abysall.Environment.hookmetamethod(game, "__namecall", Abysall.Environment.newcclosure(function(Self, ...)
		local Args = { ... }
		if Abysall and Abysall.Environment then
			local Method = Abysall.Environment.getnamecallmethod()

			if Self.Name == "Crouch" and Method == "FireServer" then
				if Toggles.CrouchSpoof.Value or Toggles.PositionSpoof.Value then
					Args[1] = true
				end
				Args[2] = true
			end

			if Self.Name == "ClutchHeartbeat" and Method == "FireServer" and Toggles.AutoHeartbeatMinigame.Value or Self.Name == "HideMonster" and Method == "FireServer" and Toggles.AutoHeartbeatMinigame.Value then
				return
			end

			if Self.Name == "MotorReplication" and Method == "FireServer" then
				local DoBypass = (Toggles.BypassEyes.Value and Globals.IsEyes) or (Toggles.BypassLookman.Value and Globals.IsLookman)
				if DoBypass then
					if Floor == "Fools" or Floor == "OldHotel" then
						Args[1] = 0 Args[2] = (Globals.SpoofOffset == 200 and 65 or -65) Args[3] = 0 Args[4] = false
					else
						Args[1] = -650
					end
				end
			end
		end
		return MainHook(Self, table.unpack(Args))
	end))

    OtherHook = Abysall.Environment.hookmetamethod(game, "__index", Abysall.Environment.newcclosure(function(Self, Property)
        local Real = OtherHook(Self, Property)

        if Property == "MoveDirection" and Self == Humanoid and Globals.RoomsAutoWalkActive and Toggles.RoomsAutoWalkSpoofFootsteps.Value and Floor == "Rooms" and not Character:GetAttribute("Hiding") then
            return RootPart.CFrame.LookVector
        end
        
        return Real
    end))
end

if Services.ReplicatedStorage:FindFirstChild("ModulesClient") then
	ClientModules = Services.ReplicatedStorage.ModulesClient
else
	ClientModules = Services.ReplicatedStorage.ClientModules
end

Modules = {
	Glitch         = ClientModules.EntityModules.Glitch,
	Shade          = ClientModules.EntityModules.Shade,
	Void           = ClientModules.EntityModules:FindFirstChild("Void"),
	SpiderJumpscare = nil,
	A90            = nil,
	Screech        = nil,
	Dread          = nil,
	GlitchScreech  = nil,
}

local CharacterOldConnectionKeys = {
	"MainHandler", "JumpHandler", "SlideHandler", "LibraryCodeHandler1", "LibraryCodeHandler2",
	"OxygenConnection", "AnimationHandler", "AutoHideConnection", "AutoReviveHandler",
	"SHMFixer", "AnticheatDisabler", "AnticheatEnableDetector1", "AnticheatEnableDetector2",
	"AutoSteerMinecartDuckHandler", "AutoSolveAnchorsConnection", "InfiniteJumpsConnection1", "InfiniteJumpsConnection2",
	"FootstepHandler"
}

Globals.IsTyping = false
Connections.TextBoxConnection1 = Services.UserInputService.TextBoxFocused:Connect(function()
	Globals.IsTyping = true
end)
Connections.TextBoxConnection2 = Services.UserInputService.TextBoxFocusReleased:Connect(function()
	Globals.IsTyping = false
end)

Functions.HandleCharacter = function(NewCharacter)
	for _, Key in CharacterOldConnectionKeys do
		if Connections[Key] then
			Connections[Key]:Disconnect()
			Connections[Key] = nil
		end
	end

	while not LocalPlayer.PlayerGui:FindFirstChild("MainUI") do
		task.wait()
	end

	Character = NewCharacter
	Humanoid = NewCharacter:WaitForChild("Humanoid", 9e9)
	RootPart = NewCharacter:FindFirstChild("HumanoidRootPart")
	Camera   = Services.Workspace.CurrentCamera

	Globals.OldCamera = Camera
	Globals.MainUI = LocalPlayer.PlayerGui.MainUI

	Collision = NewCharacter:WaitForChild("Collision")
	CollisionPart  = NewCharacter:FindFirstChild("CollisionPart") or NewCharacter:FindFirstChild("Collision")
	CollisionClone = Collision:Clone()
	CollisionClone.Parent = NewCharacter
	CollisionClone.Name = "CollisionClone"
	CollisionClone.Massless = true

	CollisionPartClone = CollisionPart:Clone()
	CollisionPartClone.Parent = NewCharacter
	CollisionPartClone.Name = "CollisionPartClone"
	CollisionPartClone.CanCollide = false
	CollisionPartClone.Massless = true

	if CollisionPartClone:FindFirstChild("CollisionCrouch") then
		CollisionPartClone.CollisionCrouch:Destroy()
	end

	Character:SetAttribute("SpeedBoost", 0)
	Character:SetAttribute("SpeedBoostBehind", 0)
	Character:SetAttribute("SpeedBoostExtra", 0)

	OldJump  = NewCharacter:GetAttribute("CanJump")
	OldSlide = NewCharacter:GetAttribute("CanSlide")

	if Toggles.EnableCharacterJump.Value  then Character:SetAttribute("CanJump",  true) end
	if Toggles.EnableCharacterSlide.Value then Character:SetAttribute("CanSlide", true) end

	if Functions.CheckCompatability({"require"}) then
		Main_Game = Abysall.Environment.require(Globals.MainUI.Initiator.Main_Game)
	end

	if Main_Game and Toggles.RemoveCameraBobbing.Value then
		Main_Game.spring.Speed = 9e9
	end

	if Main_Game and Functions.CheckCompatability({"require"}) then
		local Controls = require(LocalPlayer.PlayerScripts.PlayerModule):GetControls()
		local OriginalGetMoveVector = Controls.GetMoveVector
		Globals.OriginalGetMoveVector = OriginalGetMoveVector
		Controls.GetMoveVector = function(...)
			if Toggles.AutoSteerMinecart.Value and Floor == "Mines" then
				local Node = Globals.NearestTurnNode
				if Node and Functions.GetMinecart() then
					local Turn = Node:GetAttribute("Turn")
					return Turn == "Left" and Vector3.new(-1, 0, 0) or Turn == "Right" and Vector3.new(1, 0, 0) or Vector3.zero
				end
			end
			return OriginalGetMoveVector(...)
		end
	end

	Globals.AutoMinecartDucked = false
	Globals.LastDuck = tick()
	Connections.AutoSteerMinecartDuckHandler = Services.RunService.Heartbeat:Connect(function()
		if not Toggles.AutoSteerMinecart.Value or not Functions.GetMinecart() or tick() - Globals.LastDuck < 0.1 then return end
		Globals.NearestTurnNode = Functions.GetNearestTurnNode()

		if not Globals.AutoMinecartDucked and Functions.GetNearestDuckBoard() then
			Main_Game.crouch(true)
			Globals.AutoMinecartDucked = true
		elseif not Functions.GetNearestDuckBoard() and Globals.AutoMinecartDucked then
			Main_Game.crouch(false)
			Globals.AutoMinecartDucked = false
		end
		if Main_Game then
			Main_Game.fovtarget = Options.FieldOfView.Value
		else
			Camera.FieldOfView = Options.FieldOfView.Value
		end
		Globals.LastDuck = tick()
	end)

	Globals.AnticheatDisabled = false

	local UIModules = Globals.MainUI.Initiator.Main_Game.RemoteListener.Modules
	Modules.A90             = UIModules:FindFirstChild("A90")
	Modules.Screech         = UIModules.Screech
	Modules.Dread           = UIModules:FindFirstChild("Dread")
	Modules.SpiderJumpscare = UIModules.SpiderJumpscare

	if Toggles.RemoveScreech.Value    then Modules.Screech.Name = "Screech_Disabled" print ("screech gone") end
	if Toggles.RemoveA90.Value and Modules.A90   then Modules.A90.Name = "A90_Disabled" end
	if Toggles.RemoveDread.Value and Modules.Dread then Modules.Dread.Name = "Dread_Disabled" end
	if Toggles.DisableTimothyJumpscare.Value then Modules.SpiderJumpscare.Name = "SpiderJumpscare_Disabled" end

	if Toggles.DisableHideVignette.Value then
		local Vignette = Globals.MainUI:FindFirstChild("HideVignette") or Globals.MainUI.MainFrame:FindFirstChild("HideVignette")
		if Vignette then Vignette.Image = "Disabled" end
	end
	if Toggles.RemoveInteractingSounds.Value then
		local PS = Globals.MainUI.Initiator.Main_Game.PromptService
		PS.Triggered.Volume = 0
		PS.Holding.Volume   = 0
		PS.Notification.Volume = 0
		Globals.MainUI.Initiator.Main_Game.Reminder.Caption.Volume = 0
	end
	if Toggles.DisableEntityJumpscares.Value then
		local JS = Globals.MainUI.Initiator.Main_Game.RemoteListener:FindFirstChild("Jumpscares")
		if JS then JS.Name = "Jumpscares_Disabled" end
	end
    local Cutscenes = Globals.MainUI.Initiator.Main_Game.RemoteListener.Cutscenes
    for _, Object in pairs(Cutscenes:GetChildren()) do
        if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") then
            Object:SetAttribute("OriginalName", Object.Name)
            if Toggles.RemoveCutscenes.Value then
                Object.Name = Object.Name .. "_Disabled"
            end
        end
    end
    for _, Object in pairs(FloorReplicated:GetChildren()) do
        if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") then
            Object:SetAttribute("OriginalName", Object.Name)
            if Toggles.RemoveCutscenes.Value then
                Object.Name = Object.Name .. "_Disabled"
            end
        end
    end

	CustomPhysics = PhysicalProperties.new(
		100,
		RootPart.CustomPhysicalProperties.Friction,
		RootPart.CustomPhysicalProperties.Elasticity,
		RootPart.CustomPhysicalProperties.FrictionWeight,
		RootPart.CustomPhysicalProperties.ElasticityWeight
	)
	for _, Part in NewCharacter:GetDescendants() do
		if Part:IsA("BasePart") then
			PartProperties[Part] = Part.CustomPhysicalProperties
			if Toggles.RemoveAcceleration.Value then
				Part.CustomPhysicalProperties = CustomPhysics
			end
		end
	end

	Connections.LibraryCodeHandler1 = LocalPlayer.PlayerGui.PermUI.Hints.ChildAdded:Connect(function()
		if Toggles.NotifyLibraryCode.Value then
			local Code = Functions.GetLibraryCode()
			if Code and not Code:find("_") and not Globals.LibraryCodeFound then
				local Lock = Services.Workspace:FindFirstChild("Padlock", true)
				Functions.Notify({ Title = "找到挂锁密码！", Body = "密码是：" .. Code, Time = Toggles.NotifyKeepNotifications.Value and Lock or 15 })
				Globals.LibraryCodeFound = true
			end
		end
	end)

	Connections.LibraryCodeHandler2 = Character.ChildAdded:Connect(function(Child)
		if (Child.Name == "LibraryHintPaper" or Child.Name == "LibraryHintPaperHard") and Toggles.NotifyLibraryCode.Value then
			local Code = Functions.GetLibraryCode()
			if Code and not Code:find("_") and not Globals.LibraryCodeFound then
				local Lock = Services.Workspace:FindFirstChild("Padlock", true)
				Functions.Notify({ Title = "找到挂锁密码！", Body = "密码是：" .. Code, Time = Toggles.NotifyKeepNotifications.Value and Lock or 15 })
				Globals.LibraryCodeFound = true
			end
		end
	end)

	Connections.FootstepHandler = Character.ChildAdded:Connect(function(Object)
		if Object:IsA("Sound") and Object.Name == "Sound" and Toggles.RemoveFootstepSounds.Value then
			Object.Volume = 0
		end
	end)

	Globals.OldOxygen = Character:GetAttribute("Oxygen")
	Connections.OxygenConnection = Character:GetAttributeChangedSignal("Oxygen"):Connect(function()
		local NewOxy = Character:GetAttribute("Oxygen")
		if NewOxy < Globals.OldOxygen and Toggles.NotifyOxygen.Value then
			Functions.Caption(Functions.FormatOxygen(NewOxy), true)
		end
		Globals.OldOxygen = NewOxy
	end)

	Connections.AutoReviveHandler = LocalPlayer:GetAttributeChangedSignal("Alive"):Connect(function()
		if LocalPlayer:GetAttribute("Alive") == false and Toggles.AutoRevive.Value then
			if Floor == "Fools" or Floor == "OldHotel" then
				while LocalPlayer:GetAttribute("Alive") ~= true do
					RemotesFolder.Revive:FireServer()
					task.wait(0.5)
				end
			end
		end
	end)

	Connections.SHMFixer = RootPart:GetPropertyChangedSignal("Anchored"):Connect(function()
		task.wait()
		if Floor == "Fools" and RootPart.Anchored and Character:GetAttribute("Hiding") ~= true then
			RootPart.Anchored = false
		end
	end)

	Connections.AnticheatDisabler = Character:GetAttributeChangedSignal("Climbing"):Connect(function()
		if Character:GetAttribute("Climbing") == true and Toggles.DisableAnticheat.Value and not Globals.AnticheatDisabled then
			task.wait(0.25)
			Character:SetAttribute("Climbing", false)
			Functions.Notify({ Title = "已成功废掉反作弊", Body = "过场动画或 Halt 房间后会重新启用" })
			Globals.AnticheatDisabled = true
		end
	end)

	Connections.AnticheatEnableDetector1 = RemotesFolder:WaitForChild("Cutscene").OnClientEvent:Connect(function(CutsceneName)
		if Globals.AnticheatDisabled and not CutsceneName:find("SewerSeek") then
			Globals.AnticheatDisabled = false
			Functions.Notify({ Title = "反作弊已重新启用", Body = "再次与梯子交互以重新废掉" })
		end
	end)

	Connections.AnticheatEnableDetector2 = RemotesFolder:WaitForChild("UseEnemyModule").OnClientEvent:Connect(function(ModuleName)
		if ModuleName == "Void" or ModuleName == "Glitch" then
			if Globals.AnticheatDisabled then
				Globals.AnticheatDisabled = false
				Functions.Notify({ Title = "反作弊已重新启用", Body = "再次与梯子交互以重新废掉" })
			end
			LocalPlayer:SetAttribute("CurrentRoom", LatestRoom.Value)
		end
	end)

	Connections.AnimationHandler = Character.ChildAdded:Connect(function()
		local ToolNames = { "Lockpick","Shears","SkeletonKey","Key","GeneratorFuse","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
		local Tool
		for _, Name in ToolNames do
			Tool = Character:FindFirstChild(Name)
			if Tool then break end
		end
		if not Tool then return end

		local UseAnim = Tool:FindFirstChild("use", true) or Tool:FindFirstChild("promptanim", true)
		if UseAnim then
			UseAnim = Humanoid:LoadAnimation(UseAnim)
			UseAnim.Priority = Enum.AnimationPriority.Action4
			Globals.UseAnimation = UseAnim
		end
		local UseAnimBreak = Tool:FindFirstChild("usefinish", true) or Tool:FindFirstChild("promptanimend", true) or Tool:FindFirstChild("lockpickuse", true)
		if UseAnimBreak then
			UseAnimBreak = Humanoid:LoadAnimation(UseAnimBreak)
			UseAnimBreak.Priority = Enum.AnimationPriority.Action4
			Globals.UseAnimationBreak = UseAnimBreak
		end
	end)

	Connections.JumpHandler = Character:GetAttributeChangedSignal("CanJump"):Connect(function()
		local Val = Character:GetAttribute("CanJump")
		if Toggles.EnableCharacterJump.Value and Val ~= true or not Toggles.EnableCharacterJump.Value then
			OldJump = Val
		end
		if Toggles.EnableCharacterJump.Value then Character:SetAttribute("CanJump", true) end
	end)

	Connections.SlideHandler = Character:GetAttributeChangedSignal("CanSlide"):Connect(function()
		local Val = Character:GetAttribute("CanSlide")
		if Toggles.EnableCharacterSlide.Value and Val ~= true or not Toggles.EnableCharacterSlide.Value then
			OldSlide = Val
		end
		if Toggles.EnableCharacterSlide.Value then Character:SetAttribute("CanSlide", true) end
	end)

	Connections.InfiniteJumpsConnection1 = Services.UserInputService.InputBegan:Connect(function(Input)
		if Input.KeyCode == Enum.KeyCode.Space and Toggles.InfiniteJumps.Value and not Globals.IsTyping then
			Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end)

	local JumpButton = Globals.MainUI.MainFrame.MobileButtons:FindFirstChild("JumpButton")
	if JumpButton then
		Connections.InfiniteJumpsConnection2 = JumpButton.MouseButton1Down:Connect(function()
			if Toggles.InfiniteJumps.Value then
				Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end)
	end

	Globals.SpoofOffset = 0
	Globals.LastAutoHide = tick()
	Connections.AutoHideConnection = Services.RunService.Heartbeat:Connect(function()
		if not Toggles.AutoClosetToggle.Value or tick() - Globals.LastAutoHide <= 0.1 then
			Globals.AutoClosetActive = false
			return
		end
		local Entity = Functions.GetNearestEntity(true, Options.AutoClosetEntityList.Value)
		local EntityNearby = Entity and LocalPlayer:DistanceFromCharacter(Entity.PrimaryPart.Position) <= (EntityDistances[Entity.Name] or 150)
		if Character:GetAttribute("Hiding") == true then
			Globals.AutoClosetActive = false
			Globals.SpectateEntity = nil
			if not EntityNearby then
				RemotesFolder.CamLock:FireServer()
			end
			Globals.LastAutoHide = tick()
			return
		end
		if not Entity then
			Globals.SpectateEntity = nil
			Globals.AutoClosetActive = false
			Globals.LastAutoHide = tick()
			return
		end
		if not EntityNearby then
			Globals.SpectateEntity = nil
			Globals.AutoClosetActive = false
			Globals.LastAutoHide = tick()
			return
		end
		local Closet = Functions.GetNearestHidingSpot()
		if Character:GetAttribute("Hiding") ~= true and Closet then
			local Prompt = Closet:FindFirstChild("HidePrompt")
				or Closet:FindFirstChild("HidingPrompt")
				or Closet:FindFirstChild("HidePrompt", true)
				or Closet:FindFirstChild("HidingPrompt", true)

			if not Prompt then
				for _, Child in Closet:GetDescendants() do
					if (Child:IsA("ProximityPrompt") or Child:IsA("InteractPrompt"))
						and (Child.Name == "HidePrompt" or Child.Name == "HidingPrompt")
					then
						Prompt = Child
						break
					end
				end
			end

			if Prompt then
				Globals.AutoClosetActive = true
				Functions.ForceFirePrompt(Prompt)
			end
		end
		if Character:GetAttribute("Hiding") then
			if Toggles.SpectateEntityToggle.Value and Entity.PrimaryPart then
				Globals.SpectateEntity = Entity
			end
		end
		Globals.LastAutoHide = tick()
	end)

	Globals.LastAutoAnchor = tick()
	Connections.AutoSolveAnchorsConnection = Services.RunService.Heartbeat:Connect(function()
		if not Toggles.AutoSolveAnchors.Value then return end
		if not Globals.MainUI:FindFirstChild("AnchorHintFrame") then return end
		if tick() - Globals.LastAutoAnchor <= 0.1 then return end
		local Anchor = Functions.GetCurrentAnchor()
		if Anchor and LocalPlayer:DistanceFromCharacter(Anchor.PrimaryPart.Position) < Anchor.ActivateEventPrompt.MaxActivationDistance and not Anchor:GetAttribute("Activated") then
			Anchor:WaitForChild("AnchorRemote"):InvokeServer(Globals.MainUI.AnchorHintFrame.Code.Text)
		end
		Globals.LastAutoAnchor = tick()
	end)

	Globals.ManipulateBody = Instance.new("BodyVelocity")
	Globals.ManipulateBody.MaxForce = Vector3.new(9e9, 9e9, 9e9)

	Globals.FlyBody = Instance.new("BodyVelocity")
	Globals.FlyBody.MaxForce = Vector3.new(9e9, 9e9, 9e9)

	Globals.SelfKilled = false
	Globals.ThirdPersonParts = {}
	for _, Object in Character:GetDescendants() do
		if Object:IsA("Accessory") and Object:FindFirstChild("Handle") then
			table.insert(Globals.ThirdPersonParts, Object.Handle)
		end
	end
	table.insert(Globals.ThirdPersonParts, Character:WaitForChild("Head"))

	Globals.LastAnimationCheck = tick()
	Globals.LastCrouchFire = tick()
	Globals.OriginalC1 = Character.LowerTorso.Root.C1

	local RayParams = RaycastParams.new()
	RayParams.FilterType = Enum.RaycastFilterType.Exclude

	local MainFrame = Globals.MainUI:FindFirstChild("MainFrame")
	if MainFrame and MainFrame:FindFirstChild("SurgeVignette") then
		Globals.SurgeFrame = MainFrame.SurgeVignette
		if Toggles.RemoveSurge.Value then
			Globals.SurgeFrame.Name = "SurgeVignette_Disabled"
		end
	end

	Connections.MainHandler = Services.RunService.RenderStepped:Connect(function()
		if Services.Workspace:FindFirstChild("Camera") then
			Camera = Services.Workspace:FindFirstChild("Camera")
		end

		if Toggles.SpeedBoostToggle.Value then
			Humanoid.WalkSpeed = Functions.GetCurrentSpeed() + Options.SpeedBoostSlider.Value
		end

		if Globals.Lagging or (Options.SpeedBoostSlider.Value <= 6 and Options.FlySpeed.Value <= 21) then
			CollisionPartClone.Massless = true
		end

		Globals.IsEyes    = Services.Workspace:FindFirstChild("Eyes") ~= nil or Services.Workspace:FindFirstChild("Lookman") ~= nil
		Globals.IsLookman = Services.Workspace:FindFirstChild("BackdoorLookman") ~= nil

		if Toggles.AmbientToggle.Value then
			Services.TweenService:Create(Services.Lighting, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), { Ambient = Options.AmbientColor.Value }):Play()
		end

		if Main_Game then
			if Toggles.RemoveCameraShake.Value     then Main_Game.csgo = CFrame.new() end
			if Toggles.ViewmodelOffsetToggle.Value then
				Main_Game.tooloffset = Vector3.new(Options.ViewmodelOffsetX.Value, Options.ViewmodelOffsetY.Value, Options.ViewmodelOffsetZ.Value)
			else
				Main_Game.tooloffset = Vector3.zero
			end
		end

		if Globals.SelfKilled and Globals.MainUI:FindFirstChild("Statistics") then
			Globals.MainUI.Statistics.Death.Text = "死于 BCNK"
		end

		if Globals.Deathing and Globals.MainUI:FindFirstChild("Statistics") then
			Globals.MainUI.Statistics.Death.Text = "死于 Verity"
		end

		local MainFrame = Globals.MainUI:FindFirstChild("MainFrame")
		if MainFrame then
			local Effects = MainFrame.Healthbar:FindFirstChild("Effects")
			if Effects and Effects:FindFirstChild("Crouching") then
				Effects.Crouching.Visible = Functions.IsCrouching()
			end
		end

		if (Toggles.CrouchSpoof.Value or Toggles.PositionSpoof.Value) and RemotesFolder:FindFirstChild("Crouch") then
			RemotesFolder.Crouch:FireServer(true, true)
		end

		if Floor ~= "Fools" and Floor ~= "OldHotel" and not Camera:FindFirstChild("MinecartRig") then
			RootPart.CanCollide = false
		end

		for _, Part in Character:GetChildren() do
			if Part:IsA("BasePart") then Part.CanCollide = false end
		end

		if LocalPlayer:GetAttribute("Alive") == true then
			Services.SoundService:WaitForChild("Main").Volume = 1
		end

		if Floor == "OldHotel" or Floor == "Fools" then
			local SpoofOffset = Toggles.PositionSpoof.Value and Functions.GetNearestEntity() and 200 or Toggles.FigureGodmode.Value and Functions.GetNearestFigure() and 200 or 0
			Globals.SpoofOffset = SpoofOffset
			Collision.Position = RootPart.Position + Vector3.new(0, SpoofOffset, 0)
			Collision.CanCollide = false
			if Floor == "Fools" then
				Collision.CollisionCrouch.CanCollide = false
				CollisionClone.CollisionCrouch.CanCollide = false
			end
			RootPart.CanCollide = not (Toggles.NoclipToggle.Value or Toggles.VelocityManipulationToggle.Value)
		else
			Collision.CanCollide = false
			if Collision:FindFirstChild("CollisionCrouch") then Collision.CollisionCrouch.CanCollide = false end

			if CollisionClone:FindFirstChild("CollisionCrouch") then
				local IsCrouch = Functions.IsCrouching()
				CollisionClone.CanCollide = not (Toggles.NoclipToggle.Value or Toggles.VelocityManipulationToggle.Value or IsCrouch)
				CollisionClone.CollisionCrouch.CanCollide = not (Toggles.NoclipToggle.Value or Toggles.VelocityManipulationToggle.Value or not IsCrouch)
			else
				RootPart.CanCollide = not (Toggles.NoclipToggle.Value or Toggles.VelocityManipulationToggle.Value)
			end

			local SpoofY = Toggles.PositionSpoof.Value and 2.328 or 0.18
			Collision.Position     = RootPart.Position + Vector3.new(0, SpoofY, 0)
			CollisionPart.Position = RootPart.Position + Vector3.new(0, SpoofY, 0)

			if Collision:FindFirstChild("CollisionCrouch") and CollisionClone:FindFirstChild("CollisionCrouch") then
				local CrouchY = Toggles.PositionSpoof.Value and 1.328 or -0.982
				Collision.CollisionCrouch.Position = RootPart.Position + Vector3.new(0, CrouchY, 0)
				CollisionClone.CollisionCrouch.CollisionGroup = Collision.CollisionCrouch.CollisionGroup
			end
			if CollisionClone:FindFirstChild("CollisionCrouch") then
				CollisionClone.CollisionCrouch.Position = RootPart.Position + Vector3.new(0, Toggles.PositionSpoof.Value and 0.75 or -0.982, 0)
			end
		end

		CollisionClone.CollisionGroup = Collision.CollisionGroup
		CollisionClone.Position = RootPart.Position + Vector3.new(0, Toggles.PositionSpoof.Value and 1.75 or 0.18, 0)

		if Toggles.VelocityManipulationToggle.Value and Options.VelocityManipulationMode.Value == "平移" then
			Globals.ManipulateBody.Parent = RootPart
			Globals.ManipulateBody.Velocity = RootPart.CFrame.LookVector * 2.25
		else
			Globals.ManipulateBody.Parent = nil
		end

		if Toggles.VelocityManipulationToggle.Value and Options.VelocityManipulationMode.Value == "轴心" and Floor ~= "Fools" and Floor ~= "OldHotel" then
			Character:PivotTo(Camera:GetPivot() * CFrame.new(0, 0, 2560))
		end

		if Toggles.FlyToggle.Value then
			Globals.FlyBody.Parent = RootPart
			Globals.FlyBody.Velocity = Functions.GetFlyVelocity() * Options.FlySpeed.Value
		else
			Globals.FlyBody.Parent = nil
		end

		local DoEyesBypass = (Toggles.BypassEyes.Value and Globals.IsEyes) or (Toggles.BypassLookman.Value and Globals.IsLookman)
		if DoEyesBypass then
			if Floor == "Fools" or Floor == "OldHotel" then
				RemotesFolder.MotorReplication:FireServer(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
			else
				RemotesFolder.MotorReplication:FireServer(-650)
			end
		end

		if RemotesFolder:FindFirstChild("Crouch") and tick() - Globals.LastCrouchFire > 0.1 then
			local IsCrouch = Functions.IsCrouching()
			if Toggles.CrouchSpoof.Value or Toggles.PositionSpoof.Value then IsCrouch = true end
			RemotesFolder.Crouch:FireServer(IsCrouch, true)
			Globals.LastCrouchFire = tick()
		end

		if tick() - Globals.LastAnimationCheck > 0.1 then
			local Sliding = false
			for _, Anim in Humanoid:GetPlayingAnimationTracks() do
				if Anim.Name == "Slide" then Sliding = true break end
			end
			Globals.Sliding = Sliding
			Globals.LastAnimationCheck = tick()
		end

		Character:SetAttribute("Sliding", Globals.Sliding)
		if Character:GetAttribute("Crouching") ~= Functions.IsCrouching() then
			Character:SetAttribute("Crouching", Functions.IsCrouching())
		end

		RayParams.FilterDescendantsInstances = { Character }
		local TPOffset = CFrame.new(Options.ThirdPersonOffsetX.Value, Options.ThirdPersonOffsetY.Value, Options.ThirdPersonOffsetZ.Value)
		local Direction = (Camera.CFrame * TPOffset).Position - Camera.CFrame.Position
		local WallResult = Services.Workspace:Spherecast(Camera.CFrame.Position, 0.2, Direction, RayParams)

		if Toggles.ThirdPersonToggle.Value then
			if Toggles.ThirdPersonWallCheck.Value and WallResult and WallResult.Instance.CanCollide then
				local NewPos = Camera.CFrame.Position + Direction.Unit * WallResult.Distance
				Camera.CFrame = CFrame.new(NewPos, NewPos + Camera.CFrame.LookVector)
			else
				Camera.CFrame = Camera.CFrame * TPOffset
			end
		end

		for _, Part in Globals.ThirdPersonParts do
			Part.Transparency = Toggles.ThirdPersonToggle.Value and 0 or 1
			Part.LocalTransparencyModifier = Toggles.ThirdPersonToggle.Value and 0 or 1
		end

		if Globals.SpectateEntity and Toggles.AutoClosetToggle.Value and Toggles.SpectateEntityToggle.Value then
			local Entity = Globals.SpectateEntity

			local CamPosition
			if Options.SpecateEntityMode.Value == "Player to Entity" then
				CamPosition = CFrame.lookAt(Character.Head.Position, Entity.PrimaryPart.Position)
			else
				CamPosition = CFrame.lookAt(Entity.PrimaryPart.Position, Character.Head.Position)
			end

			Camera.CFrame = CamPosition
		end

		if Toggles.FOVToggle.Value then
			if Main_Game then
				task.wait()
				Main_Game.fovtarget = Options.FieldOfView.Value
			else
				Camera.FieldOfView = Options.FieldOfView.Value
			end
		end

		if Toggles.RemoveClosetDelay.Value
			and Humanoid.MoveDirection ~= Vector3.zero
			and (CollisionPart.Anchored or RootPart.Anchored)
			and Character:GetAttribute("AnimatingClient") ~= true
			and Character:GetAttribute("Hiding") == true
		then
			RemotesFolder.CamLock:FireServer()
		end

		local ClosestPlayer = { Distance = math.huge, Object = nil }
		for _, Player in Services.Players:GetPlayers() do
			if Player.Character and Player ~= LocalPlayer then
				local Root = Player.Character:FindFirstChild("HumanoidRootPart")
				if Root then
					local D = (Camera.CFrame.Position - Root.Position).Magnitude
					if D < ClosestPlayer.Distance then
						ClosestPlayer.Distance = D
						ClosestPlayer.Object = Player
					end
				end
			end
		end
		if ClosestPlayer.Object and LocalPlayer:GetAttribute("Alive") ~= true then
			LocalPlayer:SetAttribute("CurrentRoom", ClosestPlayer.Object:GetAttribute("CurrentRoom"))
		end
	end)

	task.wait(1)
	if Toggles.PositionSpoof.Value and Floor ~= "Fools" and Floor ~= "OldHotel" then
		RootPart.CFrame = RootPart.CFrame * CFrame.new(0, -2.346, 0)
		Humanoid.HipHeight = 0.05
		RemotesFolder.Crouch:FireServer(true, true)
	end

	local Jam = Globals.MainUI.Initiator.Main_Game.Health:FindFirstChild("Jam")
	if Jam and Toggles.RemoveJamminMusic.Value then
		Jam.Volume = 0
		Globals.JamMuffle.Enabled = false
	end
end

Functions.HandleHidingTransparency = function(Model)
	local Parts = {}
	for _, Part in Model:GetDescendants() do
		if Part:IsA("BasePart") then
			Part:SetAttribute("Transparency_Old", Part.Transparency)
			table.insert(Parts, Part)
		end
		if Part.Name == "HiddenPlayer" then
			local HideConn = Part:GetPropertyChangedSignal("Value"):Connect(function()
				for _, P in Parts do
					if P:GetAttribute("Transparency_Old") then
						Services.TweenService:Create(P, TweenInfo.new(0.25, Enum.EasingStyle.Linear), {
							Transparency = (Part.Value == Character and Toggles.TransparentHidingSpotsToggle.Value)
								and Options.TransparentHidingSpotsSlider.Value
								or P:GetAttribute("Transparency_Old")
						}):Play()
					end
				end
			end)
			table.insert(Connections, HideConn)
			Model.Destroying:Once(function()
				HideConn:Disconnect()
				local Pos = table.find(Connections, HideConn)
				if Pos then table.remove(Connections, Pos) end
			end)
		end
	end
end

Functions.HandleObject = function(Object)
	for _, Room in CurrentRooms:GetChildren() do
		if Object:IsDescendantOf(Room) then
			Object:SetAttribute("ParentRoom", tonumber(Room.Name))
			break
		end
		task.wait()
	end

	if Object.Parent == CurrentRooms then
		local FiredampVal = Object:GetAttribute("Firedamp")
		Object:SetAttribute("Firedamp_Old", FiredampVal ~= nil and FiredampVal or false)
		if Toggles.DisableFiredampEffect.Value then
			Object:SetAttribute("Firedamp", false)
		end
	end

	local Name = Object.Name

	if Name == "KeyObtain" then
		task.spawn(function()
			task.wait(0.5)
			if Object.Parent then
				if VisualESPEnabled("Objectives", "Door Key") then Functions.AddESP({ Object = Object, Text = "钥匙", Color = Options.ObjectiveESPColor.Value }, true) end
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "ElectricalKeyObtain" then
		task.spawn(function()
			task.wait(0.5)
			if Object.Parent then
				if VisualESPEnabled("Objectives", "Electrical Key") then Functions.AddESP({ Object = Object, Text = "电器间钥匙", Color = Options.ObjectiveESPColor.Value }, true) end
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "TimerLever" then
		task.spawn(function()
			task.wait(0.5)
			if Object.Parent then
				Object:SetAttribute("AddTime", Object.TakeTimer.TextLabel.Text == "01:00" and 60 or 30)
				if VisualESPEnabled("Objectives", "Time Lever") then Functions.AddESP({ Object = Object, Text = "时间拉杆 [+" .. Object:GetAttribute("AddTime") .. "s]", Color = Options.ObjectiveESPColor.Value }, true) end
				Object:WaitForChild("Main").SoundToPlay.Played:Once(function()
					Functions.RemoveESP(Object)
					Functions.BlacklistESP(Object)
				end)
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "DepotHalloween" then
		if VisualESPEnabled("Objectives", "Candy Magic") then Functions.AddESP({ Object = Object, Text = "糖果魔法", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "StairwellLockpickDoor" then
		if VisualESPEnabled("Misc", "车库门") then Functions.AddESP({ Object = Object, Text = "车库门", Color = Options.MiscESPColor.Value }, true) end
		table.insert(Objects.Misc, Object)
	elseif Name == "Mirror" then
		if VisualESPEnabled("Misc", "其他") then Functions.AddESP({ Object = Object, Text = "镜子", Color = Options.MiscESPColor.Value }, true) end
		table.insert(Objects.Misc, Object)
	elseif Name == "StairwellFireAlarm" then
		if VisualESPEnabled("Misc", "火警报警器") then Functions.AddESP({ Object = Object, Text = "警报器", Color = Options.MiscESPColor.Value }, true) end
		table.insert(Objects.Misc, Object)
	elseif Name == "ShoppingCart" then
		if VisualESPEnabled("Misc", "购物车") then Functions.AddESP({ Object = Object, Text = "购物车", Color = Options.MiscESPColor.Value }, true) end
		table.insert(Objects.Misc, Object)
	elseif Name == "StairwellScrapper" then
		if VisualESPEnabled("Objectives", "粉碎机") then Functions.AddESP({ Object = Object, Text = "粉碎机", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "ArchivesPackageDeposit" then
		if VisualESPEnabled("Objectives", "箱子存放点") then Functions.AddESP({ Object = Object, Text = "包裹存放点", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "Cellar" then
		if VisualESPEnabled("Objectives", "地窖") then Functions.AddESP({ Object = Object, Text = "地窖", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "ArchivesFihTank" then
		if VisualESPEnabled("Misc", "鱼缸") then Functions.AddESP({ Object = Object, Text = "鱼缸", Color = Options.MiscESPColor.Value }, true) end
		table.insert(Objects.Misc, Object)
	elseif Name == "LiveHintBook" then
		if VisualESPEnabled("Objectives", "书") then Functions.AddESP({ Object = Object, Text = "书", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "LiveBreakerPolePickup" then
		if VisualESPEnabled("Objectives", "保险丝") then Functions.AddESP({ Object = Object, Text = "保险丝", Color = Options.ObjectiveESPColor.Value }, true) end
		for _, Child in Object:GetChildren() do
			if Child.Name == "ActivateEventPrompt" and (Child.MaxActivationDistance == 5 or Child:GetAttribute("MaxActivationDistance_Old") == 5) then
				Child:Destroy()
			end
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "LibraryHintPaper" or Name == "PickupItem" then
		if VisualESPEnabled("Objectives", "Hint Paper") then Functions.AddESP({ Object = Object, Text = "Hint Paper", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "MinesAnchor" then
		if VisualESPEnabled("Objectives", "Anchor") then Functions.AddESP({ Object = Object, Text = "Anchor [" .. Object:WaitForChild("Sign").TextLabel.Text .. "]", Color = Options.ObjectiveESPColor.Value }, true) end
		Object:GetAttributeChangedSignal("Activated"):Once(function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "WaterPump" then
		if VisualESPEnabled("Objectives", "水泵") then Functions.AddESP({ Object = Object:WaitForChild("Wheel"), Text = "水泵", Color = Options.ObjectiveESPColor.Value }, true) end
		Object:WaitForChild("Wheel").Sound.Played:Once(function()
			Object:SetAttribute("BCNK_Completed", true)

			Functions.RemoveESP(Object.Wheel)
			Functions.BlacklistESP(Object.Wheel)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "CringlePresent" then
		if VisualESPEnabled("Objectives", "礼物") then Functions.AddESP({ Object = Object, Text = "礼物", Color = Options.ObjectiveESPColor.Value }, true) end
		Object:WaitForChild("ToolProp").Highlight:Destroy()
		table.insert(Objects.Objectives, Object)
	elseif Name == "LeverForGate" then
		if VisualESPEnabled("Objectives", "大门拉杆") then Functions.AddESP({ Object = Object, Text = "大门拉杆", Color = Options.ObjectiveESPColor.Value }, true) end
		Object:WaitForChild("Main").SoundToPlay.Played:Once(function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "VineGuillotine" then
		if VisualESPEnabled("Objectives", "藤蔓拉杆") then Functions.AddESP({ Object = Object.Lever, Text = "藤蔓拉杆", Color = Options.ObjectiveESPColor.Value }, true) end
		Object.Lever:WaitForChild("ActivateEventPrompt"):GetAttributeChangedSignal("Interactions"):Once(function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "MandrakeLive" then
		if VisualESPEnabled("Objectives") and Options.EntityESPOptions.Value["Mandrake Hole"] then Functions.AddESP({ Object = Object.Hole, Text = "Mandrake Hole", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object.Hole)
	elseif Name == "MinesGenerator" then
		task.spawn(function()
			task.wait(0.75)
			if Object.Parent then
				if VisualESPEnabled("Objectives", "发电机") then Functions.AddESP({ Object = Object, Text = "发电机", Color = Options.ObjectiveESPColor.Value }, true) end
				Object:WaitForChild("Lever").Sound.Played:Once(function()
					Functions.RemoveESP(Object)
					Functions.BlacklistESP(Object)
				end)
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "FuseObtain" then
		if VisualESPEnabled("Objectives", "发电机保险丝") then Functions.AddESP({ Object = Object, Text = "发电机保险丝", Color = Options.ObjectiveESPColor.Value }, true) end
		Object:WaitForChild("Hitbox").FuseModel:GetPropertyChangedSignal("LocalTransparencyModifier"):Once(function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "MinesGateButton" then
		if VisualESPEnabled("Objectives", "大门按钮") then Functions.AddESP({ Object = Object, Text = "大门按钮", Color = Options.ObjectiveESPColor.Value }, true) end
		Object.Parent:WaitForChild("MinesGate").Main.SoundOpen.Played:Once(function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "GardenGateButton" then
		if VisualESPEnabled("Objectives", "大门按钮") then Functions.AddESP({ Object = Object, Text = "大门按钮", Color = Options.ObjectiveESPColor.Value }, true) end
		Object.Parent:WaitForChild("GardenGate").Collision.Sound.Played:Once(function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "RiftDoor" or Name == "MoonlightRiftDoor" then
		if VisualESPEnabled("Rift Door") then Functions.AddESP({ Object = Object, Text = "月光门", Color = Options.RiftDoorESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.RiftDoors, Object)
	elseif typeof(Name) == "string" and (Name:find("VendingMachine") ~= nil or Name == "Vendor_ShakelightVendingMachine") then
		if Toggles.VendingMachineESPToggle.Value then Functions.AddESP({ Object = Object, Text = "售货机", Color = Options.VendingMachineESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.VendingMachines, Object)
	elseif Name == "ArchivesWaterCooler" or Name == "WaterCooler" then
		if Toggles.WaterCoolerESPToggle.Value then Functions.AddESP({ Object = Object, Text = "饮水机", Color = Options.WaterCoolerESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.WaterCoolers, Object)
	elseif Name == "ArchivesLargePrinter" then
		if Toggles.LargePrinterESPToggle.Value then Functions.AddESP({ Object = Object, Text = "打印机", Color = Options.LargePrinterESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.LargePrinters, Object)
	elseif Name == "ArchivesTrashcan" or Name == "Trashcan" then
		if Toggles.TrashcanESPToggle.Value and game.PlaceId == ArchivesESP_PlaceGate then Functions.AddESP({ Object = Object, Text = "垃圾桶", Color = Options.TrashcanESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.Trashcans, Object)
	elseif Name == "CoinRoll" then
		if Toggles.CoinRollESPToggle.Value then Functions.AddESP({ Object = Object, Text = "金币", Color = Options.CoinRollESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.CoinRolls, Object)
	elseif Name == "ArchivesTerminal" then
		if Toggles.TerminalESPToggle.Value then Functions.AddESP({ Object = Object, Text = "终端", Color = Options.TerminalESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		table.insert(Objects.Terminals, Object)
	elseif Name == "Ladder" then
		if VisualESPEnabled("Ladders") then Functions.AddESP({ Object = Object, Text = "梯子", Color = Options.LadderESPColor.Value }, true) end
		table.insert(Objects.Ladders, Object)
	elseif Name == "Door" and Object.Parent and tonumber(Object.Parent.Name) then
		local DoorParts = {}
		for _, Child in Object:GetChildren() do
			if Child.Name == "Door" and Child:IsA("BasePart") then
				table.insert(DoorParts, Child)
			end
		end

		if #DoorParts == 2 then
			local HighlightModel = Instance.new("Model", Object)
			HighlightModel.Name = "HighlightModel"
			Instance.new("Humanoid", HighlightModel).Name = "HighlightHumanoid"
			HighlightModel:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))

			for _, DoorPart in DoorParts do
				local HP = Instance.new("Part", HighlightModel)
				HP.Transparency = 0.999
				HP.Size = DoorPart.Size
				HP.CanCollide = false
				HP.CFrame = DoorPart.CFrame
				HP.Name = "HighlightPart"
				HP.Material = Enum.Material.Plastic
				HP:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))
				local W = Instance.new("WeldConstraint", HP)
				W.Part0 = HP W.Part1 = DoorPart W.Enabled = true
			end
			table.insert(Objects.Doors, HighlightModel)
			if VisualESPEnabled("Doors") then Functions.AddESP({ Object = HighlightModel, Text = "门 " .. Functions.GetDoorNumber(Object), Color = Options.DoorESPColor.Value }, true) end
		else
			local Root = Object:WaitForChild("Door", 9e9)
			local HP = Instance.new("Part", Object)
			HP.Transparency = 0.999
			HP.Size = Root.Size
			HP.CanCollide = false
			HP.CFrame = Root.CFrame
			HP.Name = "HighlightPart"
			HP.Material = Enum.Material.Plastic
			HP:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))
			local W = Instance.new("WeldConstraint", HP)
			W.Part0 = HP W.Part1 = Root W.Enabled = true
			Instance.new("Humanoid", Object).Name = "HighlightHumanoid"
			table.insert(Objects.Doors, HP)
			if VisualESPEnabled("Doors") then Functions.AddESP({ Object = HP, Text = "门 " .. Functions.GetDoorNumber(Object), Color = Options.DoorESPColor.Value }, true) end
		end

		local LastDoorFire = tick()
		local DoorConn = Services.RunService.Heartbeat:Connect(function()
			if Object:FindFirstChild("Door") and Object:FindFirstChild("ClientOpen") then
				if LocalPlayer:DistanceFromCharacter(Object.Door.Position) < 75
					and tick() - LastDoorFire > 0.1
					and (Toggles.DoorReachToggle.Value or Functions.GetMinecart())
				then
					Object.ClientOpen:FireServer()
					LastDoorFire = tick()
				end
			end
		end)
		Object.Destroying:Once(function()
			DoorConn:Disconnect()
		end)
		Object:WaitForChild("Door"):WaitForChild("Open").Played:Once(function()
			DoorConn:Disconnect()
		end)
		table.insert(Connections, DoorConn)

	elseif Name == "PathLights" then
		local ObjectsToHighlight = {}
		local PLConn = Object.ChildAdded:Connect(function(Child)
			table.insert(ObjectsToHighlight, Child)
		end)
		for _, Child in Object:GetChildren() do
			table.insert(ObjectsToHighlight, Child)
		end

		local function CreateSeekNode(Light)
			if Light.Name ~= "SeekGuidingLight" or Light:GetAttribute("Highlighted") then return end
			Light:SetAttribute("Highlighted", true)

			local NewNode = Instance.new("Part")
			NewNode.Size = Vector3.one
			NewNode.Transparency = 1
			NewNode.Parent = Globals.SeekNodesFolder
			NewNode.Anchored = true
			NewNode.CFrame = Light.CFrame
			NewNode.CanCollide = false
			NewNode.Name = "SeekLightNode"

			local PrevNode2 = PreviousNode or NewNode
			PreviousNode = NewNode

			local Beam = Instance.new("Beam")
			Beam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Options.ShowSeekPathColor.Value), ColorSequenceKeypoint.new(1, Options.ShowSeekPathColor.Value) })
			Beam.FaceCamera = true
			Beam.Width0 = 0.2
			Beam.Width1 = 0.2
			Beam.Brightness = 10
			Beam.LightInfluence = 0
			Beam.LightEmission = 0
			Beam.Enabled = true
			local Vis = Toggles.ShowSeekPathToggle.Value and 0 or 1
			Beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, Vis), NumberSequenceKeypoint.new(1, Vis) })
			Beam.Parent = Globals.SeekNodesFolder
			local A0 = Instance.new("Attachment", NewNode)
			local A1 = Instance.new("Attachment", PrevNode2)
			Beam.Attachment0 = A0
			Beam.Attachment1 = A1
			table.insert(Objects.SeekHighlights, Beam)
			Light:Destroy()
		end

		task.spawn(function()
			while task.wait() do
				local Light = table.remove(ObjectsToHighlight, 1)
				if Light then CreateSeekNode(Light) end
			end
		end)

		table.insert(Connections, PLConn)
		table.insert(Objects.PathLights, Object)
		Object.Destroying:Once(function() PLConn:Disconnect() end)
	elseif Name == "SeekMovingNewClone" then
		local Connection = Object.Destroying:Connect(function()
			for _, Folder in pairs(Objects.PathLights) do
				Folder:ClearAllChildren()
			end
			Globals.SeekNodesFolder:ClearAllChildren()
		end)
		table.insert(Connections, Connection)
	elseif Name == "Bridge" then
		for _, Child in Object:GetChildren() do
			if Child.Name == "PlayerBarrier" and Child.Size.Y == 2.75 and (Child.Rotation.X == 0 or Child.Rotation.X == 180) then
				local NewBridge = Child:Clone()
				NewBridge.CFrame = NewBridge.CFrame * CFrame.new(0, 0, -5)
				NewBridge.Name = Abysall.ESPLibrary:GenerateRandomString()
				NewBridge.Size = Vector3.new(NewBridge.Size.X, NewBridge.Size.Y, 11)
				NewBridge.Parent = Object
				NewBridge.CanCollide = Toggles.BypassSeekObstructions.Value
				NewBridge.Color = Color3.fromRGB(0, 255, 255)
				NewBridge.Transparency = Toggles.BypassSeekObstructions.Value and 0 or 1
				NewBridge.Material = Enum.Material.ForceField
				table.insert(Objects.SeekBridges, NewBridge)
			end
			task.wait()
		end
    elseif Name == "MinecartRig" then
        Globals.Minecart = Object
	elseif Name == "RunnerNodes" then
		local function IsBehind(Part1, Part2)
			local P1 = (Part1.CFrame + Part1.CFrame.LookVector).Position
			local P2 = (Part1.CFrame + Part1.CFrame.LookVector * -1).Position
			return (P1 - Part2.Position).Magnitude > (P2 - Part2.Position).Magnitude
		end
		local function GetDirection(Part1, Part2)
			local RightDist = Part1.CFrame.RightVector:Dot(Part1.Position - Part2.Position)
			if RightDist > 0.5    then return IsBehind(Part1, Part2) and "Right" or "Left" end
			if RightDist < -0.5   then return IsBehind(Part1, Part2) and "Left" or "Right" end
			return "Straight"
		end
		local function GetClosestNode(Node)
			local Best, BestDist = nil, math.huge
			local NodeID2 = tonumber(Node.Name:split("MinecartNode")[2])
			for _, OtherNode in Object:GetChildren() do
				local OtherID = tonumber(OtherNode.Name:split("MinecartNode")[2])
				if OtherNode ~= Node and OtherID and NodeID2 and OtherID > NodeID2 then
					local D = (Node.Position - OtherNode.Position).Magnitude
					if D < BestDist and OtherNode:GetAttribute("DistanceBlacklist") ~= true then
						BestDist = D Best = OtherNode
					end
				end
			end
			return Best
		end

		for _, Node in Object:GetChildren() do
			local NodeID = tonumber(Node.Name:split("MinecartNode")[2])
			if Node:GetAttribute("DeathType") then Node:SetAttribute("DistanceBlacklist", true) end
			for I = 1, 20 do
				local NextNode = NodeID and Object:FindFirstChild("MinecartNode" .. NodeID + I)
				if NextNode and NextNode:GetAttribute("DeathType") ~= nil then
					Node:SetAttribute("DistanceBlacklist", true)
				end
			end
			local PrevNode3 = NodeID and Object:FindFirstChild("MinecartNode" .. NodeID - 1)
			if PrevNode3 and PrevNode3:GetAttribute("ForceConnect") then
				Node:SetAttribute("DistanceBlacklist", nil)
			end
			task.wait()
		end

		for _, Node in Object:GetChildren() do
			if Node:GetAttribute("ForceConnect") then
				local NextNode = GetClosestNode(Node)
				if NextNode then
					Node:SetAttribute("Turn", GetDirection(Node, NextNode))
					table.insert(Objects.SeekNodes, Node)
				end
			end
			task.wait()
		end

	elseif Name == "EyestalkEndCutscene" then
		Object.Name = "_EyestalkEndCutscene"
	elseif Name == "DuckBoard" then
		table.insert(Objects.SeekDuckBoards, Object)
	elseif HidingSpotLabels[Name] or string.find(string.lower(Name), "hidingspot") then
		local Label = HidingSpotLabels[Name] or (string.find(string.lower(Name), "hidingspot") and "Hiding Spot" or nil)
		if Label and VisualESPEnabled("Hiding Spots", Label) then Functions.AddESP({ Object = Object, Text = Label, Color = Options.HidingSpotESPColor.Value }, true) end
		Functions.HandleHidingTransparency(Object)
		table.insert(Objects.HidingSpots, Object)
	elseif Object:FindFirstChild("HidingPrompt") or Object:FindFirstChild("HidePrompt") then
		Functions.HandleHidingTransparency(Object)
		table.insert(Objects.HidingSpots, Object)
	elseif Name == "Lava" then
		if Toggles.BypassKillbricks.Value then Object.CanTouch = false end
		table.insert(Objects.Obstructions, Object)
	elseif Name == "ScaryWall" then
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then
				Part.CanTouch = not Toggles.BypassSeekingWall.Value
				Part.CanCollide = not Toggles.BypassSeekingWall.Value

                local Connection1 = Part:GetPropertyChangedSignal("CanTouch"):Connect(function()
                    if Part.CanTouch == Toggles.BypassSeekingWall.Value then
                        Part.CanTouch = not Toggles.BypassSeekingWall.Value
                    end
                end)
                local Connection2 = Part:GetPropertyChangedSignal("CanCollide"):Connect(function()
                    if Part.CanCollide == Toggles.BypassSeekingWall.Value then
                        Part.CanCollide = not Toggles.BypassSeekingWall.Value
                    end
                end)

                table.insert(Connections, Connection1)
                table.insert(Connections, Connection2)
            end
		end
		table.insert(Objects.Obstructions, Object)
	elseif Name == "ChestBox" or Name == "ChestBoxLocked" then
		local ChestFam = Object:GetAttribute("Locked") and "上锁的箱子" or "箱子"
		if VisualESPEnabled("Chests", ChestFam) then Functions.AddESP({ Object = Object, Text = ChestFam, Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Toolbox" or Name == "Toolbox_Locked" then
		local ChestFam = Object:GetAttribute("Locked") and "上锁的工具箱" or "工具箱"
		if VisualESPEnabled("Chests", ChestFam) then Functions.AddESP({ Object = Object, Text = ChestFam, Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Chest_Vine" then
		if VisualESPEnabled("Chests", "藤蔓箱子") then Functions.AddESP({ Object = Object, Text = "藤蔓箱子", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Toolshed_Small" then
		if VisualESPEnabled("Chests", "工具棚") then Functions.AddESP({ Object = Object, Text = "工具棚", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Locker_Small_Locked" then
		if VisualESPEnabled("Chests", "上锁的物品柜") then Functions.AddESP({ Object = Object, Text = "上锁的物品柜", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "MouseHole" then
		if VisualESPEnabled("Chests", "老鼠洞") then Functions.AddESP({ Object = Object, Text = "老鼠洞", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif ItemNames[Name] and Object:FindFirstChild("ModulePrompt") then
		if VisualESPEnabled("Items", ItemNames[Name]) then Functions.AddESP({ Object = Object, Text = ItemNames[Name], Color = Options.ItemESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		if Name == "LotusHolder" or Name == "LotusPetalPickup" then
			Object.Handle:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
				Abysall.ESPLibrary:RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end

		if Toggles.NotifyItemsToggle.Value and Options.NotifyItemList.Value[ItemNames[Name]] and Object.Parent.Name ~= "Drops" then
			if Toggles.NotifyItemsShowDistance.Value then
				Functions.Notify({ Title = "物品 " .. ItemNames[Name] .. " 已生成", Body = "距离你 " .. math.round(LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)) .. " 格远" })
			else
				Functions.Notify({ Title = "物品 " .. ItemNames[Name] .. " 已生成"})
			end
		end

		table.insert(Objects.Items, Object)
	elseif Name == "Green_Herb" then
		if VisualESPEnabled("Items", "草药") then Functions.AddESP({ Object = Object, Text = "草药", Color = Options.ItemESPColor.Value }, true) end
		table.insert(Objects.Items, Object)
	elseif Name == "GoldPile" and Object:GetAttribute("GoldValue") then
		if VisualESPEnabled("Currency", "金币") then Functions.AddESP({ Object = Object, Text = "金币 [" .. Object:GetAttribute("GoldValue") .. "]", Color = Options.CurrencyESPColor.Value }, true) end
		table.insert(Objects.Currency, Object)
	elseif Name == "StardustPickup" then
		if VisualESPEnabled("Currency", "星尘") then Functions.AddESP({ Object = Object, Text = "星尘", Color = Options.CurrencyESPColor.Value }, true) end
		table.insert(Objects.Currency, Object)
	elseif Name == "GiggleCeiling" then
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Giggle"] then Functions.AddESP({ Object = Object, Text = "Giggle", Color = Options.EntityESPColor.Value }, true) end
		if Toggles.BypassGiggle.Value then Object:WaitForChild("Hitbox").CanTouch = false end
		table.insert(Objects.Entities, Object)
	elseif Name == "GloomPile" then
		if Toggles.BypassGloombatEggs.Value then
			for _, Part in Object:GetDescendants() do
				if Part:IsA("BasePart") then Part.CanTouch = false
				end
			end
		end
		local Connection = Object.DescendantAdded:Connect(function(Part)
			if Part:IsA("BasePart") then Part.CanTouch = false end
		end)

		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Gloombat Eggs"] then
			Functions.AddESP({ Object = Object, Text = "Gloombat 蛋", Color = Options.EntityESPColor.Value })
		end

		table.insert(Connections, Connection)
		table.insert(Objects.Entities, Object)
	elseif Name == "TriggerEventCollision" and Functions.CheckCompatability({"firetouchinterest"}) then
		if (Floor == "Fools" or Floor == "OldHotel") and Toggles.RemoveSeekTrigger.Value then
			task.spawn(function()
				while Object:IsDescendantOf(game) do
					for _, Part in Object:GetChildren() do
						if Part:IsA("BasePart") then
							Abysall.Environment.firetouchinterest(RootPart, Part, 0)
							task.wait()
							Abysall.Environment.firetouchinterest(RootPart, Part, 1)
						end
					end
					task.wait()
				end
			end)
		end
		table.insert(Objects.EventTriggers, Object)
	elseif Name == "DoorFake" or Name == "FakeDoor" then
		if Object.Parent and Object:FindFirstChild("Hidden") then
			if Toggles.BypassDupe.Value then
				Object:WaitForChild("Hidden").CanTouch = false
				local Lock = Object:FindFirstChild("Lock")
				if Lock and Lock:FindFirstChild("UnlockPrompt") then Lock.UnlockPrompt.Enabled = false end
			end
			if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Dupe"] then
				Functions.AddESP({ Object = Object, Text = "假门", Color = Options.EntityESPColor.Value }, true)
			end
			table.insert(Objects.Entities, Object)
		end
	elseif Name == "SideroomSpace" then
		if Toggles.BypassVacuum.Value then
			Object:WaitForChild("Collision").CanCollide = true
			Object:WaitForChild("Collision").CanTouch = false
		end
		table.insert(Objects.Entities, Object)
	elseif Name == "Snare" then
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Snare"] then Functions.AddESP({ Object = Object, Text = "荆棘", Color = Options.EntityESPColor.Value }, true) end
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then Part.CanTouch = not Toggles.BypassSnare.Value end
		end
		local Connection = Object.DescendantAdded:Connect(function(Part)
			if Part:IsA("BasePart") then Part.CanTouch = not Toggles.BypassSnare.Value end
		end)
		table.insert(Connections, Connection)
		table.insert(Objects.Entities, Object)

		if Object:FindFirstChild("Snare") then
			Object:WaitForChild("Snare"):WaitForChild("Roots").Transparency = 1
			Object:WaitForChild("Snare"):WaitForChild("SnareBase").Transparency = 1
		end
		if Object:FindFirstChild("Void") then
			Object.Void.Transparency = 0
			Object.Void.Color = Color3.fromRGB(76, 67, 55)
		end
	elseif Name == "Seek_Arm" or Name == "ChandelierObstruction" then
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then
				Part.CanTouch = not Toggles.BypassSeekObstructions.Value
				table.insert(Objects.SeekObstructions, Part)
			end
		end
	elseif Name == "SeekFloodline" then
		Object.CanCollide = Toggles.BypassSeekObstructions.Value
		local FloodConn = Object:GetPropertyChangedSignal("CanCollide"):Connect(function()
			if Object.CanCollide ~= Toggles.BypassSeekObstructions.Value then
				Object.CanCollide = Toggles.BypassSeekObstructions.Value
			end
		end)
		Object.Destroying:Once(function() FloodConn:Disconnect() end)
		table.insert(Objects.SeekObstructions, Object)
	elseif Object:GetAttribute("RawName") and Object:GetAttribute("RawName"):find("Halt") or Object:GetAttribute("Shade") == true then
		if Toggles.NotifyEntities.Value and Options.EntityList.Value["Halt"] then
			Functions.Notify({ Title = "'Halt' 将在下一房间生成", Image = EntityIcons["Halt"] })
			if Toggles.EntityChatToggle.Value then Functions.SendChat("Halt next room!") end
		end
		local HaltLogConn
		HaltLogConn = Services.LogService.MessageOut:Connect(function(Message)
			if Message == "client teleporting" then
				if Globals.AnticheatDisabled then
					Globals.AnticheatDisabled = false
					Functions.Notify({ Title = "反作弊已重新启用", Body = "再次与梯子交互以重新废掉" })
				end
				HaltLogConn:Disconnect()
			end
		end)
	elseif Name == "BananaPeel" then
		if Toggles.BypassBanana.Value then Object.CanTouch = false end
		table.insert(Objects.Entities, Object)
	elseif Name == "JeffTheKiller" then
		if Toggles.BypassJeff.Value then
			for _, Part in Object:GetDescendants() do
				if Part:IsA("BasePart") then Part.CanCollide = false Part.CanTouch = false end
			end
			Object:WaitForChild("Humanoid").Health = 0
		end
	elseif Name == "GrumbleRig" then
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Grumble"] then Functions.AddESP({ Object = Object, Text = "Grumble", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
	elseif Name == "LiveEntityBramble" then
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Bramble"] then Functions.AddESP({ Object = Object, Text = "Bramble", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
	elseif Name == "Groundskeeper" then
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Groundskeeper"] then Functions.AddESP({ Object = Object, Text = "Groundskeeper", Color = Options.EntityESPColor.Value }, true) end
		if Toggles.NotifyEntities.Value and Options.EntityList.Value["Groundskeeper"] then
			local ED = Entities["Groundskeeper"]
			Functions.Notify({ Title = ED.NotifyMessage.Title, Body = ED.NotifyMessage.Body, Image = EntityIcons["Groundskeeper"] })
		end
		table.insert(Objects.Entities, Object)
	elseif Name == "Figure" or Name == "FigureRig" or Name == "FigureRagdoll" then
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then
				Part.CanTouch = false
			end
		end
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value["Figure"] then Functions.AddESP({ Object = Object, Text = "Figure", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
		if Toggles.RemoveFigure.Value and Functions.CheckCompatability({"isnetworkowner"}) then
			if Floor == "Mines" then
				for _, Part in Object:GetDescendants() do
					if Part:IsA("BasePart") then
						task.spawn(function()
							if Abysall.Environment.isnetworkowner(Part) then
								Part.Position = Vector3.new(-49999, -49999, -49999)
							end
						end)
					end
				end
			elseif Floor == "OldHotel" or Floor == "Fools" then
				CurrentRooms.ChildAdded:Wait()
				for _, Part in Object:GetDescendants() do
					if Part:IsA("BasePart") then
						Part.CanCollide = false
						task.spawn(function()
							while Abysall.Environment.isnetworkowner(Part) do
								Part.Position = Vector3.new(math.random(-29999,29999), math.random(-29999,29999), math.random(-29999,29999))
								task.wait()
							end
						end)
					end
				end
			end
		end
	elseif (Name == "ThingToOpen" or Name == "MovingDoor") and (Floor == "Fools" or Floor == "OldHotel")
		or Name == "Wax_Door" and Floor == "Fools"
	then
		Object:SetAttribute("OriginalPosition", Object:GetPivot())
		local ToggleMap = { ThingToOpen = "RemoveBasementGate", MovingDoor = "RemovePaintingsDoor", Wax_Door = "RemoveSkeletonDoor" }
		if ToggleMap[Name] and Toggles[ToggleMap[Name]].Value then
			Object:PivotTo(CFrame.new(-10000, -10000, -10000))
		end
		table.insert(Objects.Obstructions, Object)
	elseif Name == "ElevatorBreaker" then
		if Toggles.AutoBreakerBox.Value and not Globals.BreakerBoxNotified then
			Functions.Notify({ Title = "与交互", Body = "会自动跳过接电环节" })
			Globals.BreakerBoxNotified = true
		end
		Connections.BreakerConnection = Object:WaitForChild("SurfaceGui").Frame.Code:GetPropertyChangedSignal("Text"):Connect(function()
			if Toggles.AutoBreakerBox.Value then
				if not Globals.BreakerBoxStartNotified and (Floor == "Fools" or Floor == "OldHotel") then
					Functions.Notify({ Title = "正在尝试解决电箱", Body = "请稍候" })
					Globals.BreakerBoxStartNotified = true
				end
				RemotesFolder.EBF:FireServer()
			end
			Globals.BreakerBoxInteracted = true
		end)
	elseif Name == "ElevatorCar" then
		local ElevConn = Object.DescendantAdded:Connect(function(Desc)
			if Toggles.AutoBreakerBox.Value and Desc.Name == "TouchInterest" and not Globals.BreakerBoxFinishedNotified then
				Functions.Notify({ Title = "电箱已成功解决", Body = "去坐电梯吧！" })
				Globals.BreakerBoxFinishedNotified = true
			end
		end)
		Object.Destroying:Once(function() ElevConn:Disconnect() end)
	elseif Object.ClassName == "ProximityPrompt" and not Object:GetAttribute("FakePrompt") then
		if Object:HasTag("DisableWhenEnabledOnClient") then Object:RemoveTag("DisableWhenEnabledOnClient") end

		Object:SetAttribute("HoldDuration_Old", Object.HoldDuration)
		Object:SetAttribute("RequiresLineOfSight_Old", Object.RequiresLineOfSight)
		Object:SetAttribute("MaxActivationDistance_Old", Object.MaxActivationDistance)

		if Toggles.InstantPrompts.Value    then Object.HoldDuration = 0 end
		if Toggles.PromptClip.Value        then Object.RequiresLineOfSight = false end
		Object.MaxActivationDistance = Object:GetAttribute("MaxActivationDistance_Old") * Options.PromptReachSlider.Value

		local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }

		if Functions.CheckCompatability({"fireproximityprompt"}) and Floor ~= "OldHotel" and Floor ~= "Fools" then
			local IsLockPrompt = LockPromptNames[Object.Name] and Object.Parent.Name ~= "Handle" and Object.Parent.Name ~= "LockHolder"
				or (Object.Parent and Object.Parent:GetAttribute("Locked") == true)
				or (Object.Parent and Object.Parent.Parent and Object.Parent.Parent.Name == "Locker_Small_Locked" and Object.Name == "ActivateEventPrompt")

			if IsLockPrompt then
				local FakePrompt = Object:Clone()
				FakePrompt:SetAttribute("FakePrompt", true)
				task.wait()
				FakePrompt.Parent = Object.Parent

				FakePrompt:SetAttribute("HoldDuration_Old", Object:GetAttribute("HoldDuration_Old"))
				FakePrompt:SetAttribute("RequiresLineOfSight_Old", Object:GetAttribute("RequiresLineOfSight_Old"))
				FakePrompt:SetAttribute("MaxActivationDistance_Old", Object:GetAttribute("MaxActivationDistance_Old"))

				FakePrompt.HoldDuration = Object.HoldDuration
				FakePrompt.RequiresLineOfSight = Object.RequiresLineOfSight
				FakePrompt.MaxActivationDistance = Object.MaxActivationDistance

				if Toggles.InstantPrompts.Value    then FakePrompt.HoldDuration = 0 end
				if Toggles.PromptClip.Value        then FakePrompt.RequiresLineOfSight = false end
				FakePrompt.MaxActivationDistance = FakePrompt:GetAttribute("MaxActivationDistance_Old") * Options.PromptReachSlider.Value

				FakePrompts[FakePrompt] = Object
				pcall(function() Object.Parent = Globals.PromptContainer end)

				local FPEnabledConn = Object:GetPropertyChangedSignal("Enabled"):Connect(function()
					FakePrompt.Enabled = Object.Enabled
				end)
				Object:GetPropertyChangedSignal("ActionText"):Once(function()
					Object.Parent = FakePrompt.Parent
					FakePrompt:Destroy()
					FPEnabledConn:Disconnect()
				end)
				Object.Destroying:Once(function()
					FakePrompt:Destroy()
					FPEnabledConn:Disconnect()
				end)
				table.insert(Connections, FPEnabledConn)
				table.insert(Objects.Prompts, FakePrompt)

				FakePrompt.Enabled = false
				task.wait()
				FakePrompt.Enabled = Object.Enabled
			end
		end
		table.insert(Objects.Prompts, Object)
	elseif Name == "Padlock" then
		local PadlockConn = Services.RunService.Heartbeat:Connect(function()
			if Object.PrimaryPart then
				local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
				if Toggles.AutoUnlockPadlockToggle.Value then
					local Code = Functions.GetLibraryCode()
					if Code and tonumber(Code) and Distance < Options.AutoUnlockPadlockSlider.Value then
						RemotesFolder.PL:FireServer(Code)
					end
				end
				if Toggles.AutoLibraryGuessCode.Value and LatestRoom.Value == 50 then
					local Code = Functions.GetRandomCode()
					if Code then RemotesFolder.PL:FireServer(Code) end
				end
			end
		end)
		Object.Destroying:Once(function()
			PadlockConn:Disconnect()
		end)
	end
end

Connections.PromptAnimationFixer1 = Services.ProximityPromptService.PromptButtonHoldBegan:Connect(function(Object)
	if not Object:GetAttribute("FakePrompt") then return end
	local ToolNames = { "Lockpick","Shears","SkeletonKey","Key","GeneratorFuse","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local AnimateToolNames = { "Lockpick","Shears","SkeletonKey","Key","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local Tool
	for _, N in ToolNames do Tool = Character:FindFirstChild(N) if Tool then break end end

	local Prompt = Object
	local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }
	local IsLockPrompt = LockPromptNames[Object.Name]
		or (Object.Parent and Object.Parent:GetAttribute("Locked") == true)
		or (Object.Parent and Object.Parent.Parent and Object.Parent.Parent.Name == "Locker_Small_Locked" and Object.Name == "ActivateEventPrompt")
	if IsLockPrompt then
		if Options.AutoInteractIgnoreList.Value["Locks"] then return end
		local KeyItems = { "Key","GeneratorFuse","KeyBackdoor","KeyElectrical","KeyIron","Lockpick","SkeletonKey","Shears","Multitool" }
		local OffhandKeyItems = { "Key","GeneratorFuse","KeyElectrical","KeyIron" }
		local HasKey = false
		for _, K in KeyItems do if Functions.HasItem(K, true) then HasKey = true break end end
		for _, K in OffhandKeyItems do if Functions.HasItem(K) then HasKey = true break end end
		if not HasKey then return end
	end

	if Prompt.Parent.Name == "CuttableVines" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Chest_Vine" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Cellar" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) then return end
	if Prompt.Parent.Name == "SkullLock" and not Functions.HasItem("SkeletonKey", true) then return end
	if Prompt.Parent.Name == "Lock1" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Lock2" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) then return end
	if Functions.HasItem("Shears", true) and IsLockPrompt and Prompt.Parent.Name ~= "CuttableVines" and Prompt.Parent.Name ~= "Chest_Vine" and Prompt.Parent.Name ~= "Cellar" then return end
	
	if Tool and table.find(AnimateToolNames, Tool.Name) and Globals.UseAnimation then
		Globals.UseAnimationBreak:Stop()
		Globals.UseAnimation:Stop()
		Globals.UseAnimation:Play()
		if Tool.Name == "Shears" then Tool:WaitForChild("Handle"):WaitForChild("sound_prompt"):Play() end
	end
end)

Globals.ObjectQueue = {}
local AllowedInstances = {
	Lava=true, GoldPile=true, KeyObtain=true, Drakobloxxer=true, FuseObtain=true,
	MinesGenerator=true, JeffTheKiller=true, Snare=true, FakeDoor=true, DoorFake=true, SideroomSpace=true,
	ChestBox=true, ChestBoxLocked=true, Chest_Vine=true, Locker_Small_Locked=true, Toolbox=true,
	Toolbox_Locked=true, Wardrobe=true, ["Wardrobe-FOOLS26"]=true, Toolshed=true, Toolshed_Small=true,
	Bed=true, MinesAnchor=true, Double_Bed=true, RetroWardrobe=true, Backdoor_Wardrobe=true,
	Rooms_Locker=true, Rooms_Locker_Fridge=true, Locker_Large=true, FigureRig=true, FigureRagdoll=true,
	TimerLever=true, Lever=true, Seek_Arm=true, ChandelierObstruction=true, ScaryWall=true, Ladder=true,
	CircularVent=true, Dumpster=true, SquareGrate=true, TriggerEventCollision=true, GrumbleRig=true,
	GiggleCeiling=true, MinesGateButton=true, ElectricalKeyObtain=true, LibraryHintPaper=true,
	WaterPump=true, CringlePresent=true, Wheel=true, PickupItem=true, LiveHintBook=true,
	LiveBreakerPolePickup=true, LeverForGate=true, GloomPile=true, SeekFloodline=true, Door=true,
	Green_Herb=true, Bridge=true, MouseHole=true, BananaPeel=true, NannerPeel=true, PowerupPad=true,
	IndustrialGate=true, CollisionFloor=true, ElevatorCar=true, Wax_Door=true, ThingToOpen=true,
	MovingDoor=true, StardustPickup=true, Hole=true, Groundskeeper=true, MandrakeLive=true,
	GardenGateButton=true, LotusPetalPickup=true, VineGuillotine=true, LiveEntityBramble=true, ArchivesFihTank=true,
	RiftSpawn=true, ElevatorBreaker=true, RunnerNodes=true, PathLights=true, DuckBoard=true,
	Padlock=true, EyestalkEndCutscene=true, MinecartRig=true, SeekMovingNewClone=true, Cellar=true, ArchivesPackageDeposit=true, StairwellScrapper=true,
	StairwellFireAlarm=true, ShoppingCart=true, Mirror=true, StairwellLockpickDoor=true, DepotHalloween=true,
	RiftDoor=true, MoonlightRiftDoor=true, Vendor_ShakelightVendingMachine=true, VendingMachine=true,
	ArchivesWaterCooler=true, WaterCooler=true, ArchivesLargePrinter=true,
	ArchivesTrashcan=true, Trashcan=true, CoinRoll=true, ArchivesTerminal=true
}

Functions.QueueObject = function(Object)
	if TimeShowerClone and Object:IsDescendantOf(TimeShowerClone) then
		return
	end
	local IsHidingSpot = typeof(Object.Name) == "string" and string.find(string.lower(Object.Name), "hidingspot")
	local IsVendingMachine = typeof(Object.Name) == "string" and Object.Name:find("VendingMachine") ~= nil
	if not AllowedInstances[Object.Name] and not IsHidingSpot and not IsVendingMachine and Object.ClassName ~= "ProximityPrompt" and Object.Parent ~= CurrentRooms and not ItemNames[Object.Name] then
		return
	end
	table.insert(Globals.ObjectQueue, Object)
end

Globals.QueueDone = true
Connections.QueueConnection = Services.RunService.RenderStepped:Connect(function()
	local Object = table.remove(Globals.ObjectQueue, 1)
	if Object then
		Functions.HandleObject(Object)
	end
end)

for _, Object in Services.Workspace:GetDescendants() do
	task.spawn(function() Functions.QueueObject(Object) end)
end

Connections.InstanceHandler = Services.Workspace.DescendantAdded:Connect(function(Object)
	Functions.QueueObject(Object)
end)

for _, Player in Services.Players:GetPlayers() do
	if Player ~= LocalPlayer then
		if Player.Character and VisualESPEnabled("Players") then
			Functions.AddESP({ Object = Player.Character, Text = Player.Name, Color = Options.PlayerESPColor.Value })
		end
		local CharConn = Player.CharacterAdded:Connect(function(NewCharacter)
			if VisualESPEnabled("Players") then
				Functions.AddESP({ Object = NewCharacter, Text = Player.Name, Color = Options.PlayerESPColor.Value })
			end
		end)
		local DeadConn = Player:GetAttributeChangedSignal("Alive"):Connect(function()
			if Player:GetAttribute("Alive") ~= true and Player.Character then
				Functions.RemoveESP(Player.Character)
			end
		end)
		table.insert(Connections, CharConn)
		table.insert(Connections, DeadConn)
		Player.Destroying:Once(function()
			CharConn:Disconnect()
			DeadConn:Disconnect()
		end)
	end
end

Connections.PlayerHandler = Services.Players.PlayerAdded:Connect(function(Player)
	if Player == LocalPlayer then return end
	if Player.Character and VisualESPEnabled("Players") then
		Functions.AddESP({ Object = Player.Character, Text = Player.Name, Color = Options.PlayerESPColor.Value })
	end
	local CharConn = Player.CharacterAdded:Connect(function(NewCharacter)
		if VisualESPEnabled("Players") then
			Functions.AddESP({ Object = NewCharacter, Text = Player.Name, Color = Options.PlayerESPColor.Value })
		end
	end)
	local DeadConn = Player:GetAttributeChangedSignal("Alive"):Connect(function()
		if Player:GetAttribute("Alive") ~= true and Player.Character then
			Functions.RemoveESP(Player.Character)
		end
	end)
	table.insert(Connections, CharConn)
	table.insert(Connections, DeadConn)
	Player.Destroying:Once(function()
		CharConn:Disconnect()
		DeadConn:Disconnect()
	end)
end)

local PromptsToFire = {}
local PromptCooldown = {}

Functions.FirePrompt      = Abysall.Environment.fireproximityprompt
Functions.ForceFirePrompt = Abysall.Environment.fireproximityprompt

if not Functions.FirePrompt then
	Functions.FirePrompt = function(Prompt)
		if not Prompt:IsA("ProximityPrompt") or PromptCooldown[Prompt] or table.find(PromptsToFire, Prompt) or not Camera then return end
		table.insert(PromptsToFire, Prompt)
	end
	Functions.ForceFirePrompt = Functions.FirePrompt

	task.spawn(function()
		while task.wait() do
			local Prompt = table.remove(PromptsToFire, 1)
			if not Prompt then continue end
			PromptCooldown[Prompt] = true

			local OldDist   = Prompt.MaxActivationDistance
			local OldEnable = Prompt.Enabled
			local OldParent = Prompt.Parent
			local OldHold   = Prompt.HoldDuration
			local OldLOS    = Prompt.RequiresLineOfSight

			Prompt.MaxActivationDistance = 99999
			Prompt.Enabled = true
			Prompt.HoldDuration = 0
			Prompt.RequiresLineOfSight = false

			local TempPart = Instance.new("Part")
			TempPart.Parent = Services.Workspace
			TempPart.CanCollide = false TempPart.CanQuery = false TempPart.CanTouch = false
			TempPart.Anchored = true TempPart.Transparency = 1
			TempPart.Size = Vector3.new(0.001, 0.001, 0.001)
			TempPart.Position = Camera.CFrame:ToWorldSpace(CFrame.new(0, 0, -0.1)).Position

			if not Prompt or not OldParent then
				TempPart:Destroy()
				PromptCooldown[Prompt] = nil
				continue
			end

			pcall(function() Prompt.Parent = TempPart end)

			local Shown, Fired = false, false

			local ShownConn = Services.ProximityPromptService.PromptShown:Connect(function(P)
				if P == Prompt then Shown = true end
			end)
			local FiredConn = Prompt.Triggered:Connect(function() Fired = true end)

			local T1 = 0
			while not Shown and T1 < 5 do T1 = T1 + (1) task.wait() end

			local T2 = 0
			while not Fired and T2 < 5 do
				Prompt:InputHoldBegin()
				Prompt:InputHoldEnd()
				T2 = T2 + (1) task.wait()
			end

			Prompt.MaxActivationDistance = OldDist
			Prompt.Enabled = OldEnable
			Prompt.HoldDuration = OldHold
			Prompt.RequiresLineOfSight = OldLOS
			pcall(function() Prompt.Parent = OldParent end)
			task.wait()
			PromptCooldown[Prompt] = nil
			TempPart:Destroy()
			ShownConn:Disconnect()
			FiredConn:Disconnect()
		end
	end)
end

local AutoInteractBlacklist = {
	HidePrompt=true, RiftPrompt=true, StarRiftPrompt=true, InteractPrompt=true, ClimbPrompt=true,
	DonatePrompt=true, DialoguePrompt=true, RevivePrompt=true, EnterPrompt=true, AnimatePrompt=true,
	ToolEventPrompt=true, Prompt=true, PropPrompt=true
}

local TriggerDebounce = false

local function GetHidingSpotModel(Prompt)
	if not Prompt or not Prompt.Parent then return false end
	local Model = Prompt.Parent
	while Model and not Model:IsA("Model") do
		Model = Model.Parent
	end
	if not Model then return nil end

	local Name = string.lower(Model.Name)
	if not string.find(Name, "hidingspot") and not string.find(Name, "hiding_spot") then
		return nil
	end
	return Model
end

local function HasHidePrompt(Model)
	return Model and (Model:FindFirstChild("HidePrompt") or Model:FindFirstChild("HidingPrompt")) ~= nil
end

local function IsHidingSpotPrompt(Prompt)
	if not Prompt or not Prompt.Parent then return false end
	if Prompt.Name ~= "HidePrompt" and Prompt.Name ~= "HidingPrompt" then return false end
	return HasHidePrompt(GetHidingSpotModel(Prompt))
end

Functions.TriggerPrompt = function(Prompt)
	if not Prompt or not Prompt.Parent then return end
	if Character:GetAttribute("Hiding") == true then return end
	local HidingSpot = GetHidingSpotModel(Prompt)
	if HidingSpot and Prompt.Name ~= "InteractPrompt" then return end
	local IsHidingSpotInteractPrompt = HidingSpot and Prompt.Name == "InteractPrompt"
	if AutoInteractBlacklist[Prompt.Name] and not IsHidingSpotPrompt(Prompt) and not IsHidingSpotInteractPrompt then return end
	if (Prompt.Name == "HidePrompt" or Prompt.Name == "HidingPrompt") and not IsHidingSpotPrompt(Prompt) then return end
	if (Prompt.Name == "HidePrompt" or Prompt.Name == "HidingPrompt" or IsHidingSpotPrompt(Prompt)) then
		if not Toggles.AutoClosetToggle.Value then return end
		local Entity = Functions.GetNearestEntity(true, Options.AutoClosetEntityList.Value)
		if not Entity then return end
		local EntityDistance = LocalPlayer:DistanceFromCharacter(Entity.PrimaryPart.Position)
		if EntityDistance > (EntityDistances[Entity.Name] or 150) then return end
	end
	if TriggerDebounce then return end

	local ParentItem = Functions.HasItem(Prompt.Parent.Name)
	if ParentItem and ParentItem:GetAttribute("Durability") and ParentItem:GetAttribute("DurabilityMax")
		and ParentItem:GetAttribute("Durability") >= ParentItem:GetAttribute("DurabilityMax")
	then return end

	local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }
	local IsLockPrompt = LockPromptNames[Prompt.Name]
		or (Prompt.Parent and Prompt.Parent:GetAttribute("Locked") == true)
		or (Prompt.Parent and Prompt.Parent.Parent and Prompt.Parent.Parent.Name == "Locker_Small_Locked" and Prompt.Name == "ActivateEventPrompt")

	if IsLockPrompt then
		if Options.AutoInteractIgnoreList.Value["Locks"] then return end
		local KeyItems = { "Key","GeneratorFuse","KeyBackdoor","KeyElectrical","KeyIron","Lockpick","SkeletonKey","Shears","Multitool" }
		local OffhandKeyItems = { "Key","GeneratorFuse","KeyElectrical","KeyIron" }
		local HasKey = false
		for _, K in KeyItems do if Functions.HasItem(K, true) then HasKey = true break end end
		for _, K in OffhandKeyItems do if Functions.HasItem(K) then HasKey = true break end end
		if not HasKey then return end
	end

	if Prompt.Parent.Name == "CuttableVines" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Chest_Vine" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Cellar" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) then return end
	if Prompt.Parent.Name == "SkullLock" and not Functions.HasItem("SkeletonKey", true) then return end
	if Prompt.Parent.Name == "Lock1" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Lock2" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) then return end
	if Functions.HasItem("Shears", true) and IsLockPrompt and Prompt.Parent.Name ~= "CuttableVines" and Prompt.Parent.Name ~= "Chest_Vine" and Prompt.Parent.Name ~= "Cellar" then return end

	if Prompt.Parent.Name == "GlitchCube" and Options.AutoInteractIgnoreList.Value["Glitch Fragments"] then return end

	if (Prompt.Parent.Name == "KeyObtain" and (Functions.HasItem("Key") or Functions.HasItem("KeyBackdoor")))
		or (Prompt.Parent.Name == "ElectricalKeyObtain" and Functions.HasItem("KeyElectrical"))
	then return end

	if Prompt:IsDescendantOf(Drops) and Options.AutoInteractIgnoreList.Value["Dropped Items"] then return end
	if Prompt.Parent.Name == "TrackLever" then return end
	if Prompt.Name == "ActivateEventPrompt" and (Prompt.ActionText == "Close"
		or Prompt.Parent.Name == "ElevatorBreaker"
		or (Prompt.Parent.Parent and Prompt.Parent.Parent.Name == "IndustrialGate"))
	then return end
	if Prompt.Name == "ActivateEventPrompt" and (Prompt.Parent.Name == "Padlock" or Prompt.Parent.Name == "MinesAnchor") then return end
	if Prompt.Parent.Name == "LeverForGate" and Prompt:GetAttribute("Interactions") then return end
	if Prompt.Parent.Parent and (Prompt.Parent.Parent.Name == "DoorFake" or Prompt.Parent.Parent.Name == "FakeDoor") then return end
	if Prompt.Parent:GetAttribute("JeffShop") and Options.AutoInteractIgnoreList.Value["Jeff Items"] then return end
	if Prompt:GetAttribute("AutoInteractIgnore") then return end
	if Prompt.Name == "PushPrompt" and Options.AutoInteractIgnoreList.Value["Minecarts"] then return end
	if (Prompt.Parent.Name == "GoldPile" or Prompt.Parent.Name == "StardustPickup") and Options.AutoInteractIgnoreList.Value["Currency"] then return end

	if Prompt.Parent.Name == "Bandage" then
		local BPack = Functions.HasItem("BandagePack")
		if Humanoid.Health >= Humanoid.MaxHealth and not BPack then return end
		if BPack and BPack:GetAttribute("Durability") >= BPack:GetAttribute("DurabilityMax") then return end
	end

	if Prompt.Parent.Name == "Battery" then
		local Tool = Character:FindFirstChildOfClass("Tool")
		local BPack = Functions.HasItem("BatteryPack")
		if not Tool and not BPack then return end
		if Tool and Tool:GetAttribute("LightSource") then
			if Tool:GetAttribute("Durability") and Tool:GetAttribute("DurabilityMax")
				and Tool:GetAttribute("Durability") > Tool:GetAttribute("DurabilityMax")
			then return end
		elseif not BPack then
			return
		end
		if BPack and BPack:GetAttribute("Durability") >= BPack:GetAttribute("DurabilityMax") then return end
	end

	if Prompt.Name == "HerbPrompt" then
		local Effects = Globals.MainUI.MainFrame.Healthbar:FindFirstChild("Effects")
		if Effects and Effects.HerbGreenEffect.Visible then return end
	end

	if (Prompt.Parent.Name == "LibraryHintPaper" or Prompt.Parent.Name == "PickupItem") and (Functions.HasItem("LibraryHintPaper") or Functions.HasItem("LibraryHintPaperHard")) then return end
	if Prompt.Parent.Name == "AlarmClock" and Functions.HasItem("AlarmClock") then return end
	if Prompt.Parent.Name == "KeyObtainFake" or Prompt.Parent.Name == "TithingPlate" then return end
	if Prompt.Parent.Name == "StarBottle" then return end
    -- archives
	if Prompt.parent.Name == "ArchivesStorageBox" then return end
	if Prompt.Parent.Name == "Briefcase" then return end
	if Prompt.Name == "SinkPrompt" or Prompt.Parent.Name == "Faucet" then return end
	if Prompt.Parent.Name == "PaperPlanePickup" or Prompt.Parent.Name == "PaperPlane" then return end
	if Prompt.Name == "ManualOpenPrompt" or Prompt.Name == "EntryPrompt" then return end
	if Prompt.Parent.Parent.Name == "ArchivesLargePrinter" then return end
	if Prompt.Name == "TrashcanPrompt" then return end
	if Prompt.Parent.Name == "Keyboard" then return end
	if Prompt.Name == "CartPrompt" or Prompt.Parent.Parent.Name == "ArchivesOfficeChair" then return end
	if Prompt.Parent.Name == "ArchivesTerminal" then return end
	if Prompt.Name == "VendorPrompt" then return end
    if Prompt.Parent.Name == "SeatPart" or Prompt.Name == "SeatPrompt" then return end


	-- Stairwell
	if Prompt.Parent.Parent.Parent.Parent.Name == "CandyVault" then return end
	if Prompt.Parent.Name == "StairwellScrapper" then return end
	if Prompt.Name == "PortraitDupePrompt" or Prompt.Parent.Name == "MirrorTool" then return end
	if Prompt.Name == "LaptopPrompt" or Prompt.Parent.Name == "SecretLaptop" then return end
	if Prompt.Parent.Name == "StairwellFireAlarm" or Prompt.Parent.Parent.Name == "StairwellFireAlarm" then return end
	if Prompt.Parent.name == "CobblerFriendly" then return end
	if Prompt.Parent.Name == "StairwellTerminal" then return end
	if Prompt.Parent.Parent.Name == "MeldChord" then return end

	Functions.FirePrompt(Prompt)
	TriggerDebounce = true
	if Floor == "OldHotel" then task.wait() end
	TriggerDebounce = false
end

Globals.LastAutoInteractFire = tick()
Connections.AutoInteract = Services.RunService.Heartbeat:Connect(function()
	local Active = Toggles.AutoInteractToggle.Value or Options.AutoInteractKeybind:GetState()
    if not Active then return end
    if tick() - Globals.LastAutoInteractFire < 1/60 then return end

	for _, Prompt in Objects.Prompts do
        if Prompt:GetAttribute("ParentRoom") and tonumber(Prompt:GetAttribute("ParentRoom")) ~= tonumber(LocalPlayer:GetAttribute("CurrentRoom")) then continue end

		if Prompt.Parent and (Prompt.Parent:IsA("BasePart") or Prompt.Parent:IsA("Model")) then
			local Distance
			if Prompt.Parent:IsA("BasePart") then
				Distance = LocalPlayer:DistanceFromCharacter(Prompt.Parent.Position)
			else
				Distance = LocalPlayer:DistanceFromCharacter(Prompt.Parent:GetPivot().Position)
			end
			if Distance <= Prompt.MaxActivationDistance and Prompt.Enabled or Distance <= Prompt.MaxActivationDistance and Prompt.Name == "LongPushPrompt" or Distance <= Prompt.MaxActivationDistance and Prompt.Name == "BigPropPrompt" then
				task.spawn(Functions.TriggerPrompt, Prompt)
			end
		end
	end
    Globals.LastAutoInteractFire = tick()
end)

Connections.InfiniteItemsHandler = Services.ProximityPromptService.PromptTriggered:Connect(function(Object)
	if not Object:GetAttribute("FakePrompt") then return end

	local ToolNames = { "Lockpick","Shears","SkeletonKey","Key","GeneratorFuse","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local AnimateToolNames = { "Lockpick","Shears","SkeletonKey","Key","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local Tool
	for _, N in ToolNames do Tool = Character:FindFirstChild(N) if Tool then break end end

	local Prompt = Object
	local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }
	local IsLockPrompt = LockPromptNames[Object.Name]
		or (Object.Parent and Object.Parent:GetAttribute("Locked") == true)
		or (Object.Parent and Object.Parent.Parent and Object.Parent.Parent.Name == "Locker_Small_Locked" and Object.Name == "ActivateEventPrompt")
	if IsLockPrompt then
		if Options.AutoInteractIgnoreList.Value["Locks"] then return end
		local KeyItems = { "Key","GeneratorFuse","KeyBackdoor","KeyElectrical","KeyIron","Lockpick","SkeletonKey","Shears","Multitool" }
		local OffhandKeyItems = { "Key","GeneratorFuse","KeyElectrical","KeyIron" }
		local HasKey = false
		for _, K in KeyItems do if Functions.HasItem(K, true) then HasKey = true break end end
		for _, K in OffhandKeyItems do if Functions.HasItem(K) then HasKey = true break end end
		if not HasKey then return end
	end

	if Prompt.Parent.Name == "CuttableVines" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Chest_Vine" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Cellar" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) then return end
	if Prompt.Parent.Name == "SkullLock" and not Functions.HasItem("SkeletonKey", true) then return end
	if Prompt.Parent.Name == "Lock1" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Lock2" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) then return end
	if Functions.HasItem("Shears", true) and IsLockPrompt and Prompt.Parent.Name ~= "CuttableVines" and Prompt.Parent.Name ~= "Chest_Vine" and Prompt.Parent.Name ~= "Cellar" then return end

	if Tool and table.find(AnimateToolNames, Tool.Name) and Globals.UseAnimation and Globals.UseAnimationBreak then
		Globals.UseAnimation:Stop()
		Globals.UseAnimationBreak:Stop()
		Globals.UseAnimationBreak:Play()
		if Tool.Name == "Shears" then Tool:WaitForChild("Handle"):WaitForChild("sound_prompt"):Play() end
	end

	local AnyTool = Character:FindFirstChildOfClass("Tool")
	local ToolData = AnyTool and ItemNames[AnyTool.Name]
	if AnyTool and ToolData and Toggles.InfiniteItemsToggle.Value and Options.InfiniteItemsList.Value[ToolData] then
		Drops.ChildAdded:Once(function(NewTool)
			local Prompt = NewTool:FindFirstChild("ModulePrompt")
			local RealPrompt = FakePrompts[Object]
			Functions.FirePrompt(Prompt)
			Functions.FirePrompt(RealPrompt)
		end)
		Character.ChildAdded:Once(function(NewTool)
			if NewTool.Name == "Shears" then NewTool:WaitForChild("Handle"):WaitForChild("sound_promptend"):Play() end
		end)
		RemotesFolder.DropItem:FireServer(AnyTool)
	else
		local RealPrompt = FakePrompts[Object]
		Functions.FirePrompt(RealPrompt)
	end
end)

Connections.FloorReplicatedHandler = FloorReplicated.DescendantAdded:Connect(function(Object)
	if Object.Name == "GlitchScreech" then
		Modules.GlitchScreech = Object
		if Toggles.RemoveScreech.Value then Object.Name = "GlitchScreech_Disabled" end
	end
	if Object.Name:find("Jumpscare") and Object:IsA("ModuleScript")
		and not Object.Name:find("Eyestalk") and not Object.Name:find("Groundskeeper") and not Object.Name:find("Monument")
	then
		Object:SetAttribute("OriginalName", Object.Name)
		if Toggles.DisableEntityJumpscares.Value then Object.Name = Object.Name .. "_Disabled" end
		table.insert(Objects.JumpscareModules, Object)
	end
end)

if FloorReplicated:FindFirstChild("DigitalTimer") then
	Connections.HasteTimerConnection = FloorReplicated.DigitalTimer:GetPropertyChangedSignal("Value"):Connect(function()
		if Toggles.NotifyHasteTime.Value then Functions.Caption(Functions.GetHasteTime(), true) end
	end)
end

Connections.FogHandler = Services.Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
	if Services.Lighting.FogEnd ~= 10000000 then
		Globals.OldFog = Services.Lighting.FogEnd
	end
	if Toggles.RemoveCameraFog.Value then
		Services.Lighting.FogEnd = 10000000
	end
end)

Connections.FogHandler2 = Services.Lighting.DescendantAdded:Connect(function(Object)
	if not Object:IsA("Atmosphere") then return end
	Object:SetAttribute("Density_Old", Object.Density)
	if Toggles.RemoveCameraFog.Value then Object.Density = 0 end

	local AtmoConn2 = Object:GetPropertyChangedSignal("Density"):Connect(function()
		if Object.Density ~= 0 then Object:SetAttribute("Density_Old", Object.Density) end
		if Toggles.RemoveCameraFog.Value then Object.Density = 0 end
	end)
	Object.Destroying:Once(function() AtmoConn2:Disconnect() end)
	table.insert(Connections, AtmoConn2)
	table.insert(Globals.FogInstances, Object)
end)

local RusherAliases = { Rush=true, Bash=true, Scribbles=true, DronesStampede=true, Ambush=true, Eyes=true, Lookman=true, Blitz=true, ["A-60"]=true, ["A-120"]=true, AR0xMBUSH=true, ["RNIUSHCG=="]=true, ["Custom Entity"]=true }

local function HandleEntitySpawn(Entity)
	if not Entity or typeof(Entity) ~= "Instance" then return end

	local Model = Entity
	if Entity:IsA("Humanoid") then
		Model = Entity.Parent
	end
	if not Model or not Model:IsA("Model") then return end

	local EntityData = Entities[Model.Name]
	if not EntityData then return end
	if Model:GetAttribute("Abysall_EntityHandled") then return end
	Model:SetAttribute("Abysall_EntityHandled", true)

	while not Model.PrimaryPart do
		for _, Child in Model:GetChildren() do
			if Child:IsA("BasePart") then Model.PrimaryPart = Child end
		end
		if not Model.PrimaryPart then task.wait() end
	end
	task.wait(0.1)

	if not Model.PrimaryPart or LocalPlayer:DistanceFromCharacter(Model.PrimaryPart.Position) >= 10000 then return end

	local Alias = EntityData.Alias
	local RealAlias = Alias
	if Options.EntityList.Value[Alias] and Toggles.NotifyEntities.Value then
		local NotifyTitle = EntityData.NotifyMessage.Title
		local NotifyBody  = EntityData.NotifyMessage.Body
		local NotifyImage = EntityIcons[Model.Name]

		if Model.Name == "RushMoving" and Model.PrimaryPart.Name ~= "RushNew" then
			NotifyTitle = NotifyTitle:gsub("Rush", Model.PrimaryPart.Name)
			NotifyImage = Model.PrimaryPart:WaitForChild("Attachment").ParticleEmitter.Texture
			Alias = Model.PrimaryPart.Name
		end

		Functions.Notify({ Title = NotifyTitle, Body = NotifyBody, Image = NotifyImage, Time = Toggles.NotifyKeepNotifications.Value and Model or nil })

		if Toggles.EntityChatToggle.Value then
			Functions.SendChat(Alias .. " " .. Options.EntityChatMessage.Value)
		end
	end

	if Model.Name ~= "GloombatSwarm" then
		if VisualESPEnabled("Entities") and Options.EntityESPOptions.Value[RealAlias] then
			if Model.Name == "MonumentEntity" then
				Functions.AddESP({ Object = Model.Top, Text = Alias, Color = Options.EntityESPColor.Value })
			else
				Functions.AddESP({ Object = Model, Text = Alias, Color = Options.EntityESPColor.Value })
			end
		end
		table.insert(Objects.Entities, Model)
	end

	if RusherAliases[EntityData.Alias] then
		Instance.new("Humanoid", Model).Name = "HighlightHumanoid"
		local Root = Model.PrimaryPart
		if Root then Root.Transparency = 0.999 Root.Material = Enum.Material.Plastic end
	end

	if Model.Name == "Lookman" then
		CurrentRooms.ChildAdded:Wait()
		task.wait(10)
		Model:Destroy()
	end
end

Connections.EntityHandler = Services.Workspace.ChildAdded:Connect(HandleEntitySpawn)
Connections.EntityDescendantHandler = Services.Workspace.DescendantAdded:Connect(function(Descendant)
	local EntityModel = Descendant:IsA("Humanoid") and Descendant.Parent or Descendant
	if EntityModel and EntityModel:IsA("Model") and Entities[EntityModel.Name] then
		task.defer(function()
			HandleEntitySpawn(Descendant)
		end)
	end
end)

local LastClean = tick()
Connections.Cleaner = Services.RunService.Heartbeat:Connect(function()
	if tick() - LastClean <= 0.5 then return end
	LastClean = tick()

	for ArrayName, Array in Objects do
		local I = #Array
		while I >= 1 do
			local Object = Array[I]
			if Object == nil or not Object:IsDescendantOf(Services.Workspace) then
				table.remove(Array, I)
				local Conn = ESPConnections[Object]
				if Conn then
					Conn:Disconnect()
					ESPConnections[Object] = nil
					local Pos = table.find(Connections, Conn)
					if Pos then table.remove(Connections, Pos) end
				end
			end
			I = I - (1)
		end
	end
end)

local LastPromptFix = tick()
Connections.PromptFixer = Services.RunService.Heartbeat:Connect(function()
	if tick() - LastPromptFix <= 0.5 then return end
	LastPromptFix = tick()
	for _, Prompt in Objects.Prompts do
		if Prompt:HasTag("DisableWhenEnabledOnClient") then
			Prompt:RemoveTag("DisableWhenEnabledOnClient")
		end
	end
end)

if LocalPlayer.Character then
	task.spawn(function() Functions.HandleCharacter(LocalPlayer.Character) end)
end

LocalPlayer.CharacterAdded:Connect(function(NewCharacter)
	if Connections.MainHandler then
		Connections.MainHandler:Disconnect()
		Connections.MainHandler = nil
	end
	task.wait(0.5)
	Functions.HandleCharacter(NewCharacter)
end)

Library:OnUnload(function()
	StopTimeShower(true)
	for Key, Connection in Connections do
		if type(Key) == "string" then
			pcall(function() Connection:Disconnect() end)
		else
			pcall(function() Key:Disconnect() end)
			pcall(function() Connection:Disconnect() end)
		end
	end

	for _, Object in Objects.Entities do
		if Object.Name == "Snare" or Object.Name == "GiggleCeiling" then
			local Hitbox = Object:FindFirstChild("Hitbox")
			if Hitbox then Hitbox.CanTouch = true end
		end
		if Object.Name == "GloomPile" then
			for _, Part in Object:GetDescendants() do
				if Part:IsA("BasePart") then Part.CanTouch = true end
			end
		end
		if Object.Name == "FakeDoor" or Object.Name == "DoorFake" then
			local Hidden = Object:FindFirstChild("Hidden")
			if Hidden then Hidden.CanTouch = true end
			local Lock = Object:FindFirstChild("Lock")
			if Lock and Lock:FindFirstChild("UnlockPrompt") then Lock.UnlockPrompt.Enabled = true end
		end
		if Object.Name == "SideroomSpace" then
			local Coll = Object:FindFirstChild("Collision")
			if Coll then Coll.CanCollide = false Coll.CanTouch = true end
		end
	end

	for _, Object in Objects.SeekBridges do Object:Destroy() end

	for _, Fog in Globals.FogInstances do
		Fog.Density = Fog:GetAttribute("Density_Old")
	end
	Services.Lighting.FogEnd = Globals.OldFog

	local Vignette = Globals.MainUI:FindFirstChild("HideVignette") or Globals.MainUI.MainFrame:FindFirstChild("HideVignette")
	if Vignette then Vignette.Image = "rbxassetid://6100076320" end

	local ModuleRestores = {
		Screech = "Screech", Glitch = "Glitch", Shade = "Shade",
		SpiderJumpscare = "SpiderJumpscare", A90 = "A90", Dread = "Dread", Void = "Void"
	}
	for Key, OriginalName in ModuleRestores do
		if Modules[Key] then Modules[Key].Name = OriginalName end
	end

	FakeEvents.Screech:Destroy()
	FakeEvents.Screech_Real.Parent = RemotesFolder
	FakeEvents.Shade:Destroy()
	FakeEvents.Shade_Real.Parent = RemotesFolder

	if FakeEvents.A90_Real then
		FakeEvents.A90:Destroy()
		FakeEvents.A90_Real.Parent = RemotesFolder
	end
	if FakeEvents.Surge_Real then
		FakeEvents.Surge:Destroy()
		FakeEvents.Surge_Real.Parent = RemotesFolder
	end

	Globals.SeekNodesFolder:Destroy()
	Globals.RoomsNodesFolder:Destroy()
	Globals.ManipulateBody:Destroy()
	if Globals.NextDoorPathFolder then Globals.NextDoorPathFolder:Destroy() end
	if DoorNumberLabel then DoorNumberLabel:Destroy() end

	local OldAmbient = CurrentRooms:FindFirstChild(tostring(LocalPlayer:GetAttribute("CurrentRoom"))):GetAttribute("Ambient")
	Services.TweenService:Create(Services.Lighting, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), { Ambient = OldAmbient }):Play()

	for _, Prompt in Objects.Prompts do
		if FakePrompts[Prompt] then
			FakePrompts[Prompt].Parent = Prompt.Parent
			Prompt:Destroy()
		end
		if Prompt.Parent then
			Prompt.HoldDuration = Prompt:GetAttribute("HoldDuration_Old") or Prompt.HoldDuration
			Prompt.RequiresLineOfSight = Prompt:GetAttribute("RequiresLineOfSight_Old") or Prompt.RequiresLineOfSight
			Prompt.MaxActivationDistance = Prompt:GetAttribute("MaxActivationDistance_Old") or Prompt.MaxActivationDistance
		end
	end

	Character:SetAttribute("CanJump",  OldJump)
	Character:SetAttribute("CanSlide", OldSlide)

	for _, Object in Services.Workspace:GetDescendants() do
		task.spawn(function() Functions.RemoveESP(Object) end)
	end

	Humanoid.WalkSpeed  = Functions.GetCurrentSpeed()
	Humanoid.JumpPower  = 5
	Humanoid.HipHeight  = 2.367

	local BaseY = 0.18
	Collision.Position          = RootPart.Position + Vector3.new(0, BaseY, 0)
	CollisionPart.Position      = RootPart.Position + Vector3.new(0, BaseY, 0)
	CollisionPartClone.Position = RootPart.Position + Vector3.new(0, BaseY, 0)

	if Collision:FindFirstChild("CollisionCrouch") then
		Collision.CollisionCrouch.Position = RootPart.Position + Vector3.new(0, -0.982, 0)
	end

	CollisionClone:Destroy()
	CollisionPartClone:Destroy()
	Abysall.ESPLibrary:Unload()

	if Main_Game then
		Main_Game.fovtarget   = 70
		Main_Game.spring.Speed = 8
		Main_Game.tooloffset   = Vector3.zero
	end

	if Globals.OriginalGetMoveVector then 
		local Controls = require(LocalPlayer.PlayerScripts.PlayerModule):GetControls()
		Controls.GetMoveVector = Globals.OriginalGetMoveVector
	end
	
	getgenv().Abysall = nil
	shared.Hastelepasta = false
end)



local AbysallFPSHooked = {}

local function AbysallFPSVisible(Object)
	if not Object or not Object.Parent then
		return false
	end

	if not Object:IsA("TextLabel") or not Object.Visible then
		return false
	end

	local Current = Object.Text
	return typeof(Current) == "string" and Current:match("%d") ~= nil and Current:match("FPS") ~= nil
end

local function AbysallApplyFPSPrefix(Object, State)
	if State.Applying then
		return
	end

	if not AbysallFPSVisible(Object) then
		return
	end

	local NewText = Object.Text
	if typeof(NewText) ~= "string" then
		return
	end

	if not NewText:match("FPS") or NewText:find("Abysall") then
		return
	end

	State.Applying = true
	Object.Text = "Abysall | " .. NewText
	State.Applying = false
end

local function AbysallTryHookFPSLabel(Object)
	if not Object or not Object:IsA("TextLabel") or AbysallFPSHooked[Object] then
		return
	end

	local Name = Object.Name
	local Current = Object.Text
	local NameHit = typeof(Name) == "string"
		and (Name:match("FPS") or Name:match("Ping") or Name:match("Watermark") or Name:match("Stats"))
	local TextHit = typeof(Current) == "string" and Current:match("FPS")

	if not NameHit and not TextHit then
		return
	end

	AbysallFPSHooked[Object] = true

	local State = { Applying = false }

	local TextConn = Object:GetPropertyChangedSignal("Text"):Connect(function()
		AbysallApplyFPSPrefix(Object, State)
	end)

	local VisibleConn = Object:GetPropertyChangedSignal("Visible"):Connect(function()
		AbysallApplyFPSPrefix(Object, State)
	end)

	Object.Destroying:Once(function()
		TextConn:Disconnect()
		VisibleConn:Disconnect()
		AbysallFPSHooked[Object] = nil
	end)

	AbysallApplyFPSPrefix(Object, State)
end

local AbysallFPSRootsHooked = {}

local function AbysallScanFPSRoot(Root)
	if not Root then
		return
	end

	for _, Desc in ipairs(Root:GetDescendants()) do
		AbysallTryHookFPSLabel(Desc)
	end
end

local function AbysallWatchFPSRoot(Root)
	if not Root or AbysallFPSRootsHooked[Root] then
		return
	end

	AbysallFPSRootsHooked[Root] = Root.DescendantAdded:Connect(function(Desc)
		AbysallTryHookFPSLabel(Desc)
	end)

	AbysallScanFPSRoot(Root)
end

AbysallWatchFPSRoot(Services.CoreGui)
AbysallWatchFPSRoot(GetHiddenContainer())

task.delay(3, AbysallScanFPSRoot, Services.CoreGui)
task.delay(3, AbysallScanFPSRoot, GetHiddenContainer())
task.delay(20, function()
	AbysallScanFPSRoot(Services.CoreGui)
	AbysallScanFPSRoot(GetHiddenContainer())
end)
-- MainUI 未就绪时不再阻塞加载卡收尾，保证面板仍可召唤
if Globals.MainUI then
	Abysall.Interface.ApplySettingsTab(Window)
	Functions.Notify({ Title = "加载成功，用时 " .. math.floor((tick() - LoadStart) * 1000) / 1000 .. " 秒" , Body = "按 " .. tostring(Options.MenuKeybind.Value) .. " 键开关 UI"})
end

-- ===== 加载动画收尾 =====
IslandAPI.API.FlushNav()
IslandAPI.API.SetLoaderProgress(1, "加载完成", "按 RightControl 打开面板")
IslandAPI.API.FeaturesReady()
