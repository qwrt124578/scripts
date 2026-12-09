--[[
===========================================================================
  BCNK Main（仓库第二个脚本 · 分发器）
---------------------------------------------------------------------------
  · 只能由 BCNK_Loader.lua 在验卡通过后加载；直接执行本文件什么都不会发生；
  · 本文件不做卡密验证：识别当前服务器 → 拉取对应功能脚本；
  · 未适配服务器：只弹红色报错 → 静默上报后台 → 踢出对局；
  · 不读取、不写入、不绑定任何罗布乐思账号（UserId / 昵称都不碰）。
---------------------------------------------------------------------------
  一行加载（写在用户那边，script_key 配合 Loader）：
      script_key="XXXX-XXXX-XXXX-XXXX"
      loadstring(game:HttpGet("https://raw.githubusercontent.com/qwrt124578/scripts/main/BCNK_Loader.lua"))()
===========================================================================
]]

-- ==================== 配置 ====================
local CONFIG = {
	API_HOST   = "https://bcnk-auth.sanleo-keygate.workers.dev",
	SCRIPT_URL = "",     -- 强制加载地址；留空 = 按当前游戏自动匹配
	REPORT     = true,   -- 未适配服务器自动上报给后台，方便管理员补加
	KICK_UNADAPTED = true, -- 未适配时踢出对局（关掉则只提示不踢）
}

-- ==================== 启动守卫（必须走 Loader） ====================
-- 本文件是第二个脚本：直接执行不会做任何事。
-- 只有 Loader 写入的一次性启动标记 BCNK_BOOT 还在，才继续往下跑。
local BOOT_OK = (function()
	local env = (getgenv and getgenv()) or {}
	local boot = env.BCNK_BOOT or rawget(_G, "BCNK_BOOT")
	if type(boot) ~= "string" or #boot < 6 then return false end
	env.BCNK_BOOT = nil
	pcall(function() _G.BCNK_BOOT = nil end)
	return true
end)()

if not BOOT_OK then
	print("[BCNK] 缺少加载器上下文，主脚本不执行（请用 Loader 格式启动）")
	return
end

-- ==================== 基础服务 ====================
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local HS = game:GetService("HttpService")
local LS = loadstring or load
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local S = {
	CardColor = Color3.fromRGB(16, 17, 22),
	TextPrimary = Color3.fromRGB(245, 245, 247),
	TextSecondary = Color3.fromRGB(152, 152, 158),
	Red = Color3.fromRGB(242, 114, 140),
}

-- ==================== 清理上次残留 ====================
for _, obj in ipairs(PlayerGui:GetChildren()) do
	if obj:IsA("ScreenGui") then
		local n = tostring(obj.Name)
		if n == "BCNK_AuthGate" or n == "BCNK_Main" or n == "BCNK_Island"
			or n == "DynamicIsland" or n:find("DynamicIsland") or n:find("IslandUI") then
			pcall(function() obj:Destroy() end)
		end
	end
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

-- ==================== 轻提示（只有报错用） ====================
local gui = Instance.new("ScreenGui")
gui.Name = "BCNK_Main"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = PlayerGui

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

local function sleep(t)
	local t0 = os.clock()
	while os.clock() - t0 < t do task.wait(0.05) end
end

-- ==================== 游戏 → 脚本分发 ====================
-- 脚本仓库（raw 直链前缀）
local REPO = "https://raw.githubusercontent.com/qwrt124578/scripts/main/"
-- 记住的映射（执行器支持写文件时生效）
local MAP_FILE = "BCNK/game_map.txt"

-- 脚本清单：file 必须与仓库里的文件名完全一致
local SCRIPTS = {
	{ id = "DooRs", file = "DooRs.lua", label = "DooRs · DOORS",
	  match = { "doors" } },
	{ id = "不要停止", file = "不要停止.lua", label = "不要停止",
	  match = { "do not stop", "dont stop", "don't stop", "不要停止" } },
	{ id = "伪造鸡蛋", file = "伪造鸡蛋.lua", label = "伪造鸡蛋",
	  match = { "fake an egg", "fake egg", "伪造鸡蛋" } },
	{ id = "危险抢劫案", file = "危险抢劫案.lua", label = "危险抢劫案",
	  match = { "dangerous robbery", "dangerous heist", "risky heist", "危险抢劫案" } },
	{ id = "圣地亚哥", file = "圣地亚哥.lua", label = "圣地亚哥",
	  match = { "san diego", "圣地亚哥" } },
	{ id = "圣奥里付费版", file = "圣奥里付费版.lua", label = "圣奥里",
	  match = { "san aurie", "san auri", "圣奥里" } },
	{ id = "犯罪模拟器", file = "犯罪模拟器_付费版UI_v2修复拾取.lua", label = "犯罪模拟器",
	  match = { "criminal simulator", "crime simulator", "犯罪模拟器" } },
	{ id = "萨瓦纳生命", file = "萨瓦纳生命.lua", label = "萨瓦纳生命",
	  match = { "savannah life", "savanna life", "savannah", "savanna", "萨瓦纳" } },
}

-- 已核实的 PlaceId 直通（同一游戏宇宙下的全部子场景，按 universe 分组）
local PLACE_MAP = {
	-- DOORS（universe 2440500124）
	["6516141723"]      = "DooRs",          -- DOORS 👁️ 大厅
	["6839171747"]      = "DooRs",          -- DOORS (GAME) 对局
	["10549820578"]     = "DooRs",          -- DOORS: APRIL FOOLS 2023
	["12308344607"]     = "DooRs",          -- DOORS LOBBY VOICE
	["87716067947993"]  = "DooRs",          -- DOORS: PARTY
	["110258689672367"] = "DooRs",          -- DOORS: BEFORE HOTEL+

	-- Do Not Stop.（universe 10772946647，公路/地图系列）
	["73944063866340"]  = "不要停止",        -- County Road 13
	["76065553551463"]  = "不要停止",        -- East Hollow Way
	["81271298082422"]  = "不要停止",        -- Highway Zero
	["96093536014086"]  = "不要停止",        -- Solstice Avenue
	["98531913151071"]  = "不要停止",        -- Endless Mode
	["104171809510415"] = "不要停止",        -- Calliope Road
	["107530102033104"] = "不要停止",        -- Route 1610
	["108375498051497"] = "不要停止",        -- Tournament Map
	["111081709255588"] = "不要停止",        -- All Souls Road
	["116779912472448"] = "不要停止",        -- Do Not Stop.
	["117653142673937"] = "不要停止",        -- Serpent River Road
	["129862496496546"] = "不要停止",        -- Whiteout Ridge
	["135063149697562"] = "不要停止",        -- Santa's Workshop
	["137070863487426"] = "不要停止",        -- Misty Mountain Pass

	-- Fake an Egg（universe 10769384180）
	["97289366402005"]  = "伪造鸡蛋",        -- [NIGHT] Fake an Egg
	["106858858618730"] = "伪造鸡蛋",        -- Trading Plaza

	-- Risky Heist 💰（universe 10773629747，危险抢劫案）
	["109368660016870"] = "危险抢劫案",      -- Risky Heist 💰

	-- San Diego Roleplay（universe 9855761734，圣地亚哥）
	["85602609167428"]  = "圣地亚哥",        -- Voice Chat Servers
	["120620617702616"] = "圣地亚哥",        -- Final Staged Update
	["124325722504289"] = "圣地亚哥",        -- Pro Servers
	["126575734135271"] = "圣地亚哥",        -- The Underground
	["136020512003847"] = "圣地亚哥",        -- [🏠MANSIONS] San Diego Roleplay
	["137751739828545"] = "圣地亚哥",        -- Elite Servers
	["140163100351091"] = "圣地亚哥",        -- Large Servers

	-- San Aurie（universe 6619936488，圣奥里付费版）
	["104841616983113"] = "圣奥里付费版",    -- San Aurie

	-- Criminal Simulator（universe 10769851460，犯罪模拟器）
	["73251213967624"]  = "犯罪模拟器",      -- Game | Criminal Simulator
	["83048653078891"]  = "犯罪模拟器",      -- [❄️LABS] Criminal Simulator 💰

	-- Savannah Life（universe 6174994284，萨瓦纳生命）
	["18214855317"]     = "萨瓦纳生命",      -- Savannah Life
}

local function findScript(id)
	for _, s in ipairs(SCRIPTS) do
		if s.id == id then return s end
	end
	return nil
end

-- 关键词是否含非 ASCII（中文直接 find，英文按整词匹配，避免 outdoors 命中 doors）
local function hasWideChar(s)
	for i = 1, #s do
		if s:byte(i) > 127 then return true end
	end
	return false
end

local function nameHas(name, kw)
	if hasWideChar(kw) then
		return name:find(kw, 1, true) ~= nil
	end
	local pat = "%f[%w]" .. (kw:gsub("%-", "%%-")) .. "%f[%W]"
	return name:find(pat) ~= nil
end

local function findByName(gname)
	local low = string.lower(gname)
	for _, s in ipairs(SCRIPTS) do
		for _, kw in ipairs(s.match) do
			if nameHas(low, string.lower(kw)) or nameHas(gname, kw) then
				return s, kw
			end
		end
	end
	return nil
end

-- 当前游戏名（拿不到返回空串）
local function gameName()
	local info, done = nil, false
	task.spawn(function()
		local ok, v = pcall(function()
			return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
		end)
		if ok and type(v) == "table" then info = v end
		done = true
	end)
	local t0 = os.clock()
	while not done and (os.clock() - t0) < 5 do task.wait(0.1) end
	if info and type(info.Name) == "string" then return info.Name end
	return ""
end

-- PlaceId → 记住的脚本 id
local function readSaved(place)
	if not (isfile and readfile) then return nil end
	local ok, body = pcall(function()
		if not isfile(MAP_FILE) then return nil end
		return readfile(MAP_FILE)
	end)
	if not ok or type(body) ~= "string" then return nil end
	for line in body:gmatch("[^\r\n]+") do
		local k, v = line:match("^(%d+)|(.+)$")
		if k == place and v then return v end
	end
	return nil
end

local function saveChoice(place, id)
	if not (writefile and makefolder and isfile) then return end
	pcall(function()
		if not (isfolder and isfolder("BCNK")) then makefolder("BCNK") end
	end)
	local old = ""
	pcall(function()
		if isfile(MAP_FILE) then old = readfile(MAP_FILE) or "" end
	end)
	local lines = {}
	for line in old:gmatch("[^\r\n]+") do
		if line:match("^(%d+)|") ~= place then lines[#lines + 1] = line end
	end
	lines[#lines + 1] = tostring(place) .. "|" .. tostring(id)
	pcall(writefile, MAP_FILE, table.concat(lines, "\n"))
end

local function scriptURL(entry)
	return REPO .. urlencode(entry.file)
end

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

local reportDone = false

-- 静默上报未适配服务器；reportDone 置位表示"已经发出去/已放弃"
local function reportUnfit(place, gname)
	reportDone = false
	if not CONFIG.REPORT then reportDone = true return end
	if not (HS and HS.RequestAsync and HS.JSONEncode) then reportDone = true return end
	local env = (getgenv and getgenv()) or {}
	local okBody, body = pcall(function()
		return HS:JSONEncode({
			place = tonumber(place) or tostring(place),
			name  = tostring(gname or ""),
			hwid  = tostring(env.BCNK_HWID or env.BCNK_DEVICE or ""),
			key   = tostring(env.BCNK_KEY or ""),
		})
	end)
	if not okBody or type(body) ~= "string" then reportDone = true return end
	task.spawn(function()
		pcall(function()
			HS:RequestAsync({
				Url = CONFIG.API_HOST .. "?api=report",
				Method = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body = body,
			})
		end)
		reportDone = true
	end)
end

-- 踢出对局：优先 Kick，不行就换服，再不行断线
local function kickOut(msg)
	pcall(function()
		LocalPlayer:Kick(msg)
	end)
	-- 被踢成功后脚本通常已随断线终止；还能走到这里说明 Kick 没生效
	task.wait(0.3)
	if not LocalPlayer.Parent then return true end
	local teleported = false
	pcall(function()
		game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer)
		teleported = true
	end)
	if teleported then return true end
	pcall(function() game:Shutdown() end)
	return false
end

-- ==================== 下载并执行 ====================
local function runURL(url, labelText)
	local body = httpGet(url)
	if not body or #body < 32 then
		notify("加载失败", "「" .. labelText .. "」下载失败，请检查网络或加速", 5, true)
		return false
	end

	local okLoad, chunk = pcall(LS, body)
	if not okLoad or type(chunk) ~= "function" then
		notify("加载失败", "「" .. labelText .. "」无法解析（可能语法不兼容）", 5, true)
		return false
	end

	sleep(0.35)
	pcall(function() gui:Destroy() end)

	local okRun, err = pcall(chunk)
	if not okRun then
		warn("[BCNK][dispatch] 「" .. tostring(labelText) .. "」执行出错：" .. tostring(err))
		print("[BCNK] 脚本执行出错：" .. tostring(err))
	end
	return true
end

local function runScript(entry)
	return runURL(scriptURL(entry), entry.label)
end

-- ==================== 启动 ====================
task.spawn(function()
	-- 1) 手动指定优先
	local fixed = tostring(CONFIG.SCRIPT_URL or ""):gsub("%s", "")
	if fixed ~= "" then
		runURL(fixed, "指定脚本")
		return
	end

	-- 2) 识别当前游戏
	local place = tostring(game.PlaceId or "")
	local entry, how = nil, ""

	local byPlace = PLACE_MAP[place]
	if byPlace then
		entry = findScript(byPlace)
		how = "place"
	end

	if not entry then
		local saved = readSaved(place)
		if saved then
			entry = findScript(saved)
			how = "saved"
		end
	end

	local gname = ""
	if not entry then
		gname = gameName()
		if gname ~= "" then
			local s, kw = findByName(gname)
			if s then
				entry = s
				how = "name:" .. tostring(kw)
				saveChoice(place, s.id)   -- 记住该宇宙后续子场景，下次直通
			end
		end
	end

	if entry then
		print(("[BCNK][dispatch] %s ← %s（%s）"):format(entry.label, how, place))
		runScript(entry)
		return
	end

	-- 3) 没识别出来 → 说明这个服务器还没适配：报错 + 上报 + 踢出
	print(("[BCNK][dispatch] 未适配服务器 placeId=%s game=%s"):format(place, gname ~= "" and gname or "?"))
	notify("服务器未适配", "请联系管理员适配后再进行", 3.5, true)
	reportUnfit(place, gname)                       -- 静默上报，不弹窗
	-- 等上报落地（最多 3.5 秒，避免踢线把请求掐断），再踢出对局
	if CONFIG.KICK_UNADAPTED then
		local t0 = os.clock()
		while not reportDone and (os.clock() - t0) < 3.5 do task.wait(0.1) end
		task.wait(0.8)
		kickOut("服务器未适配，请联系管理员适配后再进行。\n服务器 ID：" .. tostring(place))
	end
end)
