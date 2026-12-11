--[[
===========================================================================
  BCNK · 卡密验证（独立脚本 · 灵动岛）
---------------------------------------------------------------------------
  只管一件事：验卡密。
    · 有 script_key / CONFIG.KEY → 静默验，不弹任何界面；
    · 没有 → 弹灵动岛验证卡，输入永久卡；
    · 通过 → 写入会话（BCNK_KEY / BCNK_HWID / BCNK_VERIFIED …）
             → 自动交棒给「BCNK_加载器.lua」继续跑；
    · 失败 → 只在底部弹一条红字，没有任何其它提示窗；
    · 只校验设备码：首验锁设备，换机返回 1004；
    · 不读取、不写入、不绑定任何罗布乐思账号。
---------------------------------------------------------------------------
  用法
    A) 只要验证（放到其它脚本前面做前置闸门）：
       loadstring(game:HttpGet(".../BCNK_卡密验证.lua"))()
    B) 带卡密静默验证（不弹卡）：
       script_key="XXXX-XXXX-XXXX-XXXX"
       loadstring(game:HttpGet(".../BCNK_卡密验证.lua"))()
    C) 也可以直接跑 BCNK_加载器.lua：没验证过它会自动来拉本文件。
---------------------------------------------------------------------------
  验证通过后的会话变量（供加载器/其它脚本读取）
    getgenv().BCNK_KEY / BCNK_HWID / BCNK_PLAN / BCNK_API
    getgenv().BCNK_VERIFIED = true
    getgenv().BCNK_LAST_VERIFY = 时间戳
---------------------------------------------------------------------------
  后台
    https://bcnk-auth.sanleo-keygate.workers.dev   （?api=auth）
===========================================================================
]]

-- ==================== 配置 ====================
local CONFIG = {
	API_HOST   = "https://bcnk-auth.sanleo-keygate.workers.dev",
	TITLE      = "BCNK 授权验证",
	KEY        = "",    -- 兜底卡密；留空 = 读 script_key / 弹卡输入
	CHAIN      = true,  -- 验证通过后自动加载「BCNK_加载器.lua」
	REPO       = "https://raw.githubusercontent.com/qwrt124578/scripts/main/",
	LOADER_URL = "https://raw.githubusercontent.com/qwrt124578/scripts/main/BCNK_%E5%8A%A0%E8%BD%BD%E5%99%A8.lua", -- 验证通过后 loadstring 拉这一份
	KEEP_UI    = false, -- 通过后是否保留顶部胶囊
}

local chainLoad
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local HS = game:GetService("HttpService")
local LS = loadstring or load
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ==================== 外观常量 ====================
local S = {
	CompactSize = Vector2.new(190, 32),
	CardW = 430,
	CardH = 216,
	CornerRadius = 38,

	CardColor = Color3.fromRGB(16, 17, 22),
	IslandColor = Color3.new(0, 0, 0),
	TextPrimary = Color3.fromRGB(245, 245, 247),
	TextSecondary = Color3.fromRGB(152, 152, 158),
	TextDim = Color3.fromRGB(120, 122, 138),
	Accent = Color3.fromRGB(124, 58, 237),
	AccentBlue = Color3.fromRGB(37, 99, 235),
	Green = Color3.fromRGB(95, 212, 138),
	Red = Color3.fromRGB(242, 114, 140),
}

local IMAGES = {
	Card = "https://raw.githubusercontent.com/951357nvjn/background/refs/heads/main/1.jpg",
}
local FALLBACK_ASSET = "rbxassetid://10292092406"

-- ==================== 清理上次残留 ====================
for _, obj in ipairs(PlayerGui:GetChildren()) do
	if obj:IsA("ScreenGui") then
		local n = tostring(obj.Name)
		if n == "BCNK_AuthGate" or n == "BCNK_Island" or n == "DynamicIsland"
			or n:find("DynamicIsland") or n:find("IslandUI") then
			pcall(function() obj:Destroy() end)
		end
	end
end

-- ==================== 背景图资源（失败回退内置） ====================
local function resolveImageAsset(url, key)
	local assetApi = getcustomasset or getsynasset
	if not (makefolder and writefile and assetApi) then
		return FALLBACK_ASSET
	end
	local dir = "BCNK"
	local path = dir .. "/" .. key .. ".png"
	if not pcall(function()
		if not isfolder(dir) then makefolder(dir) end
	end) then
		return FALLBACK_ASSET
	end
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

-- ==================== 基础构造 ====================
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

-- ==================== Gui 骨架 ====================
local gui = Instance.new("ScreenGui")
gui.Name = "BCNK_AuthGate"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = PlayerGui

-- ==================== 顶部胶囊 ====================
local island = Instance.new("Frame")
island.Name = "Island"
island.AnchorPoint = Vector2.new(0.5, 0)
island.Position = UDim2.new(0.5, 0, 0, 10)
island.Size = UDim2.new(0, S.CompactSize.X, 0, S.CompactSize.Y)
island.BackgroundColor3 = S.IslandColor
island.BorderSizePixel = 0
island.ClipsDescendants = true
island.ZIndex = 10
island.Parent = gui
roundCorner(island, S.CornerRadius)

local islandScale = Instance.new("UIScale")
islandScale.Scale = 1
islandScale.Parent = island

local brandLabel = label(island, {
	text = "BCNK",
	font = Enum.Font.GothamBold,
	textSize = 14,
	size = UDim2.new(0, 80, 1, 0),
	pos = UDim2.new(0, 16, 0, 0),
})

local islandState = label(island, {
	text = "未验证",
	font = Enum.Font.GothamMedium,
	textSize = 12,
	color = S.TextSecondary,
	align = Enum.TextXAlignment.Right,
	size = UDim2.new(0, 76, 1, 0),
	pos = UDim2.new(1, -100, 0, 0),
})

local islandDot = Instance.new("Frame")
islandDot.AnchorPoint = Vector2.new(0, 0.5)
islandDot.Position = UDim2.new(1, -14, 0.5, 0)
islandDot.Size = UDim2.new(0, 7, 0, 7)
islandDot.BackgroundColor3 = Color3.fromRGB(70, 72, 84)
islandDot.BorderSizePixel = 0
islandDot.Parent = island
Instance.new("UICorner", islandDot).CornerRadius = UDim.new(1, 0)

-- ==================== 卡密验证卡 ====================
local CARD_W, CARD_H = S.CardW, S.CardH
local card = Instance.new("Frame")
card.Name = "AuthCard"
card.AnchorPoint = Vector2.new(0.5, 0.5)
card.Position = UDim2.new(0.5, 0, 0.5, 0)
card.Size = UDim2.new(0, CARD_W, 0, CARD_H)
card.BackgroundColor3 = S.CardColor
card.BackgroundTransparency = 1
card.ClipsDescendants = true
card.Visible = false
card.ZIndex = 6
card.Parent = gui
roundCorner(card, 26)

local cardScale = Instance.new("UIScale")
cardScale.Scale = 1
cardScale.Parent = card

local cardBg = Instance.new("ImageLabel")
cardBg.Name = "Background"
cardBg.Size = UDim2.new(1, 0, 1, 0)
cardBg.BackgroundTransparency = 1
cardBg.Image = resolveImageAsset(IMAGES.Card, "authcard")
cardBg.ScaleType = Enum.ScaleType.Crop
cardBg.ZIndex = 0
cardBg.Parent = card

local cardShade = Instance.new("Frame")
cardShade.Size = UDim2.new(1, 0, 1, 0)
cardShade.BackgroundColor3 = Color3.fromRGB(8, 9, 13)
cardShade.BackgroundTransparency = 0.6
cardShade.BorderSizePixel = 0
cardShade.ZIndex = 1
cardShade.Parent = card

local cardLine = Instance.new("Frame")
cardLine.Position = UDim2.new(0, 26, 0, 18)
cardLine.Size = UDim2.new(1, -52, 0, 2)
cardLine.BackgroundColor3 = S.AccentBlue
cardLine.BorderSizePixel = 0
cardLine.ZIndex = 2
cardLine.Parent = card
Instance.new("UICorner", cardLine).CornerRadius = UDim.new(1, 0)

local cardTitle = label(card, {
	text = CONFIG.TITLE,
	font = Enum.Font.GothamBold,
	textSize = 24,
	size = UDim2.new(1, -52, 0, 30),
	pos = UDim2.new(0, 26, 0, 26),
})

local cardInput = Instance.new("TextBox")
cardInput.Name = "AuthKey"
cardInput.Position = UDim2.new(0, 26, 0, 84)
cardInput.Size = UDim2.new(1, -52, 0, 46)
cardInput.BackgroundColor3 = Color3.fromRGB(24, 25, 32)
cardInput.BackgroundTransparency = 0.25
cardInput.BorderSizePixel = 0
cardInput.Text = ""
cardInput.PlaceholderText = "XXXX-XXXX-XXXX-XXXX"
cardInput.PlaceholderColor3 = Color3.fromRGB(122, 122, 136)
cardInput.TextColor3 = S.TextPrimary
cardInput.Font = Enum.Font.Code
cardInput.TextSize = 15
cardInput.TextXAlignment = Enum.TextXAlignment.Center
cardInput.ClearTextOnFocus = false
cardInput.ZIndex = 4
cardInput.Parent = card
roundCorner(cardInput, 10)

local cardInputStroke = Instance.new("UIStroke")
cardInputStroke.Color = Color3.fromRGB(52, 54, 66)
cardInputStroke.Thickness = 1
cardInputStroke.Parent = cardInput

local cardBtn = Instance.new("TextButton")
cardBtn.Name = "AuthBtn"
cardBtn.Position = UDim2.new(0, 26, 0, 146)
cardBtn.Size = UDim2.new(1, -52, 0, 46)
cardBtn.BackgroundColor3 = S.Accent
cardBtn.BorderSizePixel = 0
cardBtn.Text = "验证卡密"
cardBtn.Font = Enum.Font.GothamBold
cardBtn.TextSize = 15
cardBtn.TextColor3 = S.TextPrimary
cardBtn.AutoButtonColor = true
cardBtn.ZIndex = 4
cardBtn.Parent = card
roundCorner(cardBtn, 10)

cardTitle.ZIndex = 3

-- ==================== 轻提示 ====================
local toast = Instance.new("Frame")
toast.Name = "Toast"
toast.AnchorPoint = Vector2.new(0.5, 1)
toast.Position = UDim2.new(0.5, 0, 1, -28)
toast.Size = UDim2.new(0, 300, 0, 46)
toast.BackgroundColor3 = S.CardColor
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

local toastScale = Instance.new("UIScale")
toastScale.Scale = 1
toastScale.Parent = toast

local toastToken = 0
-- 只有报错才弹；isErr=true 时标题与描边走红色
local function notify(title, desc, dur, isErr)
	toastToken = toastToken + 1
	local token = toastToken
	toastTitle.Text = tostring(title or "")
	toastDesc.Text = tostring(desc or "")
	toastTitle.TextColor3 = isErr and S.Red or S.TextPrimary
	toastStroke.Color = isErr and S.Red or Color3.fromRGB(58, 60, 70)
	toastStroke.Transparency = isErr and 0.2 or 0.4
	toast.Visible = true
	toast.BackgroundTransparency = 1
	toastScale.Scale = 0.92
	TweenService:Create(toast, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		BackgroundTransparency = 0.08,
	}):Play()
	TweenService:Create(toastScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	task.delay(dur or 2.6, function()
		if token ~= toastToken then return end
		local t = TweenService:Create(toast, TweenInfo.new(0.2), {
			BackgroundTransparency = 1,
		})
		t.Completed:Connect(function()
			if token == toastToken then toast.Visible = false end
		end)
		t:Play()
		TweenService:Create(toastStroke, TweenInfo.new(0.2), { Transparency = 1 }):Play()
	end)
end

-- ==================== 自适应缩放 ====================
local function fitScale()
	local cam = workspace.CurrentCamera
	local vp = (cam and cam.ViewportSize) or gui.AbsoluteSize
	if vp.X < 1 or vp.Y < 1 then vp = gui.AbsoluteSize end
	cardScale.Scale = math.clamp(math.min((vp.X - 28) / CARD_W, (vp.Y - 96) / CARD_H), 0.5, 1)
	islandScale.Scale = math.clamp(math.min(1, vp.X / 820, vp.Y / 560), 0.62, 1)
	toastScale.Scale = math.clamp(math.min(1, (vp.X - 40) / 300), 0.6, 1)
end
pcall(fitScale)

-- ==================== 卡面操作 ====================
local busy = false
local submitFn = nil

local function setStatus(text, color)
	-- 卡面只留标题/输入框/按钮，状态与错误一律走底部轻提示
	if color == S.Red then
		notify("提示", tostring(text or ""), 4, true)
	end
end

local function setBusy(v)
	busy = v and true or false
	if busy then
		cardBtn.Text = "验证中..."
		cardBtn.BackgroundColor3 = Color3.fromRGB(58, 45, 96)
		cardInput.TextEditable = false
		cardInputStroke.Color = Color3.fromRGB(70, 52, 118)
	else
		cardBtn.Text = "验证卡密"
		cardBtn.BackgroundColor3 = S.Accent
		cardInput.TextEditable = true
		cardInputStroke.Color = Color3.fromRGB(52, 54, 66)
	end
end

local function showCard()
	cardInput.Text = ""
	setBusy(false)
	card.Visible = true
	card.Size = UDim2.new(0, CARD_W * 0.72, 0, CARD_H * 0.72)
	card.BackgroundTransparency = 1
	cardBg.ImageTransparency = 1
	cardShade.BackgroundTransparency = 1
	TweenService:Create(card, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.12), {
		Size = UDim2.new(0, CARD_W, 0, CARD_H), BackgroundTransparency = 0,
	}):Play()
	TweenService:Create(cardBg, TweenInfo.new(0.34), { ImageTransparency = 0 }):Play()
	TweenService:Create(cardShade, TweenInfo.new(0.34), { BackgroundTransparency = 0.6 }):Play()
end

local function hideCard()
	if not card.Visible then return end
	local t = TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = UDim2.new(0, CARD_W * 0.86, 0, CARD_H * 0.86), BackgroundTransparency = 1,
	})
	t.Completed:Connect(function()
		card.Visible = false
	end)
	t:Play()
end

local function fireSubmit()
	if busy then return end
	if not submitFn then return end
	local ok, err = pcall(submitFn, cardInput.Text or "")
	if not ok then warn("[BCNK][auth] 回调出错：" .. tostring(err)) end
end

cardBtn.MouseButton1Click:Connect(fireSubmit)
cardInput.FocusLost:Connect(function(enterPressed)
	if enterPressed then fireSubmit() end
end)

-- ==================== 设备码 ====================
-- 只认执行器硬件码 / 客户端 ID；拿不到就留空，绝不拿账号 UserId 顶替
local function deviceId()
	local fns = {
		function() return gethwid and gethwid() end,
		function() return syn and syn.get_hwid and syn.get_hwid() end,
		function() return get_hwid and get_hwid() end,
	}
	for i = 1, #fns do
		local ok, v = pcall(fns[i])
		if ok and type(v) == "string" and #v > 0 then return v end
	end
	local ok, cid = pcall(function()
		return game:GetService("RbxAnalyticsService"):GetClientId()
	end)
	if ok and type(cid) == "string" and #cid > 0 then return "rbx-" .. cid end
	return ""
end

-- ==================== 外部卡密注入（FlowAuth 同款 script_key） ====================
local function canonKey(raw)
	return tostring(raw == nil and "" or raw):upper():gsub("[^%w]", "")
end

-- ==================== 网络 ====================
local function pick(...)
	for i = 1, select("#", ...) do
		local f = select(i, ...)
		if type(f) == "function" then return f end
	end
	return nil
end
local REQ = pick(syn and syn.request, http_request, request, http and http.request)

local function urlencode(s)
	return (tostring(s):gsub("[^%w%-%.%_%~]", function(c)
		return ("%%%02X"):format(c:byte())
	end))
end

local function decode(body)
	if type(body) ~= "string" or #body == 0 then return nil end
	local ok, d = pcall(function() return HS:JSONDecode(body) end)
	if ok and type(d) == "table" then
		if type(d.data) == "table" and d.ok == nil then d = d.data end
		if d.ok ~= nil then return d end
	end
	return nil
end

local function requestAuth(key, hwid)
	local body = HS:JSONEncode({ key = key, hwid = hwid, ver = "BCNK", ts = os.time() })
	if REQ then
		local ok, res = pcall(REQ, {
			Url = CONFIG.API_HOST .. "/?api=auth",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = body,
		})
		if ok and type(res) == "table" and type(res.Body) == "string" then
			local d = decode(res.Body)
			if d then return d end
		end
	end
	-- 弱执行器 / 中转：GET 折参数
	local q = "/?api=auth&key=" .. urlencode(key)
		.. "&hwid=" .. urlencode(hwid)
		.. "&ver=BCNK&ts=" .. tostring(os.time())
	local okG, raw = pcall(function() return game:HttpGet(CONFIG.API_HOST .. q, true) end)
	if okG and type(raw) == "string" then
		local d = decode(raw)
		if d then return d end
	end
	return nil
end

local function sleep(t)
	local t0 = os.clock()
	while os.clock() - t0 < t do task.wait(0.05) end
end

-- ==================== 交棒给加载器 ====================
local function httpGet(url)
	if REQ then
		local ok, res = pcall(REQ, { Url = url, Method = "GET" })
		if ok and type(res) == "table" and type(res.Body) == "string" and #res.Body > 0 then
			return res.Body
		end
	end
	local ok, body = pcall(function() return game:HttpGet(url, true) end)
	if ok and type(body) == "string" and #body > 0 then return body end
	return nil
end

chainLoad = function()
	-- 被加载器拉起来的情况：由那个加载器自己分发，别再拉一遍
	local env = (getgenv and getgenv()) or {}
	if env.BCNK_GATE_PULLED or env.BCNK_LOADER_ACTIVE then return end

	-- 直接 loadstring(game:HttpGet(URL, true))() 的等价实现
	local base = CONFIG.REPO .. urlencode("BCNK_加载器.lua")
	local url  = CONFIG.LOADER_URL ~= "" and CONFIG.LOADER_URL or base

	local body
	for _, u in ipairs(url == base and { url } or { url, base }) do
		body = httpGet(u)
		if body and #body > 128 then break end
		body = nil
		sleep(0.5)
	end

	if not body then
		warn("[BCNK][gate] 加载器拉取失败：" .. tostring(url))
		notify("加载器拉取失败", "请检查网络后重新执行", 4, true)
		return
	end

	-- 加载器已经拿到手，这时候才收验证界面
	if not CONFIG.KEEP_UI then pcall(function() gui:Destroy() end) end

	local fn, err = LS(body)
	if type(fn) ~= "function" then
		warn("[BCNK][gate] 加载器解析失败：" .. tostring(err))
		notify("加载器解析失败", "仓库文件可能损坏，请联系管理员", 4, true)
		return
	end
	local ok, e = pcall(fn)
	if not ok then
		warn("[BCNK][gate] 加载器执行出错：" .. tostring(e))
		notify("加载器执行出错", tostring(e), 4, true)
	end
end

-- ==================== 验证流程 ====================
local passed = false
local hwid = ""
local passHook = nil

local function afterPass(key, data)
	passed = true
	islandState.Text = "已授权"
	islandState.TextColor3 = S.Green
	islandDot.BackgroundColor3 = S.Green
	island:TweenSize(UDim2.new(0, S.CompactSize.X + 12, 0, S.CompactSize.Y), Enum.EasingDirection.Out, Enum.EasingStyle.Quint, 0.22, true)

	local env = (getgenv and getgenv()) or _G
	if type(env) == "table" then
		env.BCNK_KEY = key
		env.BCNK_API = CONFIG.API_HOST
		env.BCNK_PLAN = tostring(data and data.plan or "永久")
		env.BCNK_DEVICE = hwid
		env.BCNK_HWID = hwid
		env.BCNK_VERIFIED = true
	end

	env.BCNK_LAST_VERIFY = os.time()

	if type(passHook) == "function" then
		pcall(passHook, key, data)
	end

	-- 验证通过 → 交棒给加载器；界面等加载器拉成功后再收（拉失败要留着脸显示报错）
	if CONFIG.CHAIN then
		task.delay(0.4, chainLoad)
	elseif not CONFIG.KEEP_UI then
		task.delay(0.35, function()
			pcall(function() gui:Destroy() end)
		end)
	end
end

local function onSubmit(rawText)
	if passed then return end
	local key = tostring(rawText or ""):upper():gsub("[^%w]", "")
	if #key < 8 then
		setStatus("卡密格式不正确，请检查后重试", S.Red)
		return
	end
	if hwid == "" then
		setStatus("当前执行器拿不到设备码，无法验证", S.Red)
		return
	end

	setBusy(true)
	setStatus("正在连接验证服务器…", S.TextSecondary)

	task.spawn(function()
		local data
		for attempt = 1, 3 do
			data = requestAuth(key, hwid)
			if data then break end
			if attempt < 3 then sleep(1.4) end
		end

		if not data then
			setBusy(false)
			setStatus("连不上验证服务器，请开加速或稍后重试", S.Red)
			return
		end

		if data.ok ~= true then
			setBusy(false)
			setStatus(tostring(data.msg or ("验证失败：" .. tostring(data.code or "未知"))), S.Red)
			return
		end

		setBusy(true)
		afterPass(key, data)
		sleep(0.45)
		hideCard()
	end)
end

submitFn = onSubmit

-- 静默验证：外部给了 script_key 就不弹卡，直接验；失败只报错
local function headlessAuth(key)
	if #key < 8 then
		islandState.Text = "验证失败"
		islandState.TextColor3 = S.Red
		notify("验证失败", "卡密格式不正确，请检查后重试", 6, true)
		return false
	end
	if hwid == "" then
		islandState.Text = "无设备码"
		islandState.TextColor3 = S.Red
		notify("验证失败", "当前执行器拿不到设备码，无法验证", 6, true)
		return false
	end
	islandState.Text = "验证中"
	islandState.TextColor3 = S.TextSecondary
	local data
	for attempt = 1, 3 do
		data = requestAuth(key, hwid)
		if data then break end
		if attempt < 3 then sleep(1.4) end
	end
	if not data then
		islandState.Text = "验证失败"
		islandState.TextColor3 = S.Red
		notify("验证失败", "连不上验证服务器，请开加速或稍后重试", 6, true)
		return false
	end
	if data.ok ~= true then
		islandState.Text = "验证失败"
		islandState.TextColor3 = S.Red
		notify("验证失败", tostring(data.msg or ("验证失败：" .. tostring(data.code or "未知"))), 6, true)
		return false
	end
	afterPass(key, data)
	return true
end

-- 对外暴露（供其它脚本或本脚本二次调用）
local Gate = {}
Gate.Passed = function() return passed end
Gate.Device = function() return hwid end
Gate.Show = showCard
Gate.Notify = notify
Gate.OnPass = function(fn) passHook = fn end
Gate.Destroy = function() pcall(function() gui:Destroy() end) end

-- ==================== 启动 ====================
task.spawn(function()
	hwid = deviceId()
	if hwid == "" then
		islandState.Text = "无设备码"
		islandState.TextColor3 = S.Red
	end

	-- 卡密来源：CONFIG.KEY → script_key（全局/_G/getgenv）
	local preset = canonKey(CONFIG.KEY)
	if preset == "" then
		local env = (getgenv and getgenv()) or {}
		local cands = {
			rawget(_G, "script_key"), rawget(_G, "ScriptKey"), rawget(_G, "SCRIPT_KEY"),
			env.script_key, env.ScriptKey, env.SCRIPT_KEY,
		}
		for i = 1, #cands do
			local c = canonKey(cands[i])
			if #c >= 8 then preset = c break end
		end
	end

	if preset ~= "" then
		headlessAuth(preset)   -- 有卡密：静默验，不弹卡
	else
		showCard()             -- 没卡密：弹卡输入
	end
end)

return Gate
