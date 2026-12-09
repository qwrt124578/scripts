--[[
===========================================================================
  BCNK Loader（仓库第一个脚本 · 入口）
---------------------------------------------------------------------------
  唯一用法：
      script_key="XXXX-XXXX-XXXX-XXXX"
      loadstring(game:HttpGet("https://raw.githubusercontent.com/qwrt124578/scripts/main/BCNK_Loader.lua"))()

  · 不写 script_key 直接执行 = 什么都不发生；
  · 本脚本负责：读卡密 → 设备码验卡（后台）→ 写入会话与一次性启动标记
    → 拉取仓库里的第二个脚本 BCNK_Main.lua 并执行；
  · BCNK_Main.lua 只做服务器识别与功能脚本分发；直接执行它不会生效。
  · 主脚本地址在 MAIN_URL；换仓库/换文件只改这一行。
===========================================================================
]]

-- ==================== 配置 ====================
local CONFIG = {
	API_HOST    = "https://bcnk-auth.sanleo-keygate.workers.dev",
	-- 仓库第二个脚本（BCNK_Main.lua）的 raw 直链
	MAIN_URL    = "https://raw.githubusercontent.com/qwrt124578/scripts/main/BCNK_Main.lua",
	-- 备用主脚本地址（主地址失败时自动回退，留空则不用）
	MAIN_URL_ALT = "",
}

local LS = loadstring or load

-- ==================== 卡密读取 ====================
local function canonKey(raw)
	return tostring(raw == nil and "" or raw):upper():gsub("[^%w]", "")
end

local function readKey()
	local env = (getgenv and getgenv()) or {}
	local cands = { rawget(_G, "script_key"), rawget(_G, "ScriptKey") }
	if type(env) == "table" then
		cands[#cands + 1] = env.script_key
		cands[#cands + 1] = env.ScriptKey
	end
	for i = 1, #cands do
		local c = canonKey(cands[i])
		if #c >= 8 then return c end
	end
	return ""
end

local key = readKey()
if key == "" then
	print('[BCNK] 缺少 script_key，请用 script_key="卡密" + 本加载器 的格式启动')
	return
end

-- ==================== 基础服务（报错提示用） ====================
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local HS = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer and LocalPlayer:WaitForChild("PlayerGui")

local CARD_COLOR = Color3.fromRGB(16, 17, 22)
local TEXT_PRIMARY = Color3.fromRGB(245, 245, 247)
local TEXT_SECONDARY = Color3.fromRGB(152, 152, 158)
local RED = Color3.fromRGB(242, 114, 140)

-- ==================== 报错轻提示（只在失败时出现） ====================
local toastGui, toastFrame, toastTitle, toastDesc, toastScale, toastStroke
local toastToken = 0
local function notify(title, desc, dur)
	if not PlayerGui then return end
	toastToken = toastToken + 1
	local token = toastToken
	pcall(function()
		if toastGui then toastGui:Destroy() end
		toastGui = Instance.new("ScreenGui")
		toastGui.Name = "BCNK_LoaderToast"
		toastGui.ResetOnSpawn = false
		toastGui.IgnoreGuiInset = true
		toastGui.DisplayOrder = 999
		toastGui.Parent = PlayerGui

		toastFrame = Instance.new("Frame")
		toastFrame.AnchorPoint = Vector2.new(0.5, 1)
		toastFrame.Position = UDim2.new(0.5, 0, 1, -28)
		toastFrame.Size = UDim2.new(0, 300, 0, 46)
		toastFrame.BackgroundColor3 = CARD_COLOR
		toastFrame.BorderSizePixel = 0
		toastFrame.ZIndex = 20
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 14)
		corner.Parent = toastFrame
		toastFrame.Parent = toastGui

		toastStroke = Instance.new("UIStroke")
		toastStroke.Color = RED
		toastStroke.Transparency = 0.2
		toastStroke.Parent = toastFrame

		toastTitle = Instance.new("TextLabel")
		toastTitle.BackgroundTransparency = 1
		toastTitle.Position = UDim2.new(0, 12, 0, 6)
		toastTitle.Size = UDim2.new(1, -24, 0, 20)
		toastTitle.Font = Enum.Font.GothamSemibold
		toastTitle.TextSize = 13
		toastTitle.TextColor3 = RED
		toastTitle.TextXAlignment = Enum.TextXAlignment.Left
		toastTitle.Text = tostring(title or "")
		toastTitle.Parent = toastFrame

		toastDesc = Instance.new("TextLabel")
		toastDesc.BackgroundTransparency = 1
		toastDesc.Position = UDim2.new(0, 12, 0, 24)
		toastDesc.Size = UDim2.new(1, -24, 0, 16)
		toastDesc.Font = Enum.Font.Gotham
		toastDesc.TextSize = 12
		toastDesc.TextColor3 = TEXT_SECONDARY
		toastDesc.TextXAlignment = Enum.TextXAlignment.Left
		toastDesc.Text = tostring(desc or "")
		toastDesc.Parent = toastFrame

		toastScale = Instance.new("UIScale")
		toastScale.Scale = 0.92
		toastScale.Parent = toastFrame

		TweenService:Create(toastScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
		task.delay(dur or 5, function()
			if token ~= toastToken then return end
			pcall(function() toastGui:Destroy() end)
		end)
	end)
end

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

local function requestAuth(ak, hwid)
	local body = HS:JSONEncode({ key = ak, hwid = hwid, ver = "BCNK", ts = os.time() })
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
	local q = "/?api=auth&key=" .. urlencode(ak)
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

-- ==================== 验卡 ====================
local hwid = deviceId()
if hwid == "" then
	notify("验证失败", "当前执行器拿不到设备码，无法验证", 6)
	return
end

local data
for attempt = 1, 3 do
	data = requestAuth(key, hwid)
	if data then break end
	if attempt < 3 then sleep(1.4) end
end

if not data then
	notify("验证失败", "连不上验证服务器，请开加速或稍后重试", 6)
	return
end

if data.ok ~= true then
	notify("验证失败", tostring(data.msg or ("验证失败：" .. tostring(data.code or "未知"))), 6)
	return
end

-- ==================== 写入会话 + 一次性启动标记 ====================
local env = (getgenv and getgenv()) or _G
if type(env) == "table" then
	env.BCNK_KEY = key
	env.BCNK_API = CONFIG.API_HOST
	env.BCNK_PLAN = tostring(data.plan or "永久")
	env.BCNK_DEVICE = hwid
	env.BCNK_HWID = hwid
	env.BCNK_VERIFIED = true
end

local boot = table.concat({
	tostring(os.time()),
	tostring(math.random(1, 2147483647)),
	key:sub(1, 4),
}, "|")
if getgenv then
	pcall(function() getgenv().BCNK_BOOT = boot end)
end
pcall(function() _G.BCNK_BOOT = boot end)

-- ==================== 拉取仓库第二个脚本并执行 ====================
local function fetch(url)
	if type(url) ~= "string" or url == "" then return nil end
	local ok, body = pcall(function() return game:HttpGet(url, true) end)
	if ok and type(body) == "string" and #body > 200 then return body end
	return nil
end

local body = fetch(CONFIG.MAIN_URL)
if not body then body = fetch(CONFIG.MAIN_URL_ALT) end
if not body then
	notify("加载失败", "主脚本下载失败，请检查网络或加速", 6)
	return
end

local fn = LS(body)
if type(fn) ~= "function" then
	notify("加载失败", "主脚本解析失败（语法不兼容或被截断）", 6)
	return
end

fn()
