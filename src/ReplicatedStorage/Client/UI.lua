-- UI: интерфейс игры. HUD, прогресс переезда горы, магазин, перерождение, коллекция,
-- подарок, комбо, баннеры, подиум, обучение.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local UI = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local fmt = Config.Format
local Sound, remotes

local HEAD = Enum.Font.FredokaOne
local BODY = Enum.Font.GothamBold
local C = Color3.fromRGB
local GOLD = C(255, 210, 80)

local function attr(n) return player:GetAttribute(n) or 0 end

local function new(class, props, children)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then o[k] = v end
	end
	for _, ch in ipairs(children or {}) do ch.Parent = o end
	if props and props.Parent then o.Parent = props.Parent end
	return o
end
local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r or 12) }) end
local function stroke(c, t) return new("UIStroke", { Color = c or C(15, 15, 22), Thickness = t or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function grad(a, b, rot) return new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 }) end
local function text(props, children)
	props.BackgroundTransparency = 1
	props.Font = props.Font or HEAD
	props.TextColor3 = props.TextColor3 or C(255, 255, 255)
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.35
	return new("TextLabel", props, children)
end
local function panel(props, c1, c2)
	props.BackgroundColor3 = C(255, 255, 255)
	local radius = props.Radius or 14
	props.Radius = nil
	local f = new("Frame", props, { corner(radius), stroke(C(15, 15, 22), 2), grad(c1 or C(44, 46, 62), c2 or C(26, 27, 38)) })
	return f
end

local function springButton(b)
	local sc = new("UIScale", { Parent = b })
	b.MouseEnter:Connect(function() TweenService:Create(sc, TweenInfo.new(0.12), { Scale = 1.07 }):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(sc, TweenInfo.new(0.12), { Scale = 1 }):Play() end)
	b.MouseButton1Down:Connect(function() TweenService:Create(sc, TweenInfo.new(0.06), { Scale = 0.93 }):Play() end)
	b.MouseButton1Up:Connect(function() TweenService:Create(sc, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1.05 }):Play() end)
	return b
end
local function button(props, c1, c2)
	props.BackgroundColor3 = C(255, 255, 255)
	props.Font = props.Font or HEAD
	props.TextColor3 = props.TextColor3 or C(255, 255, 255)
	props.TextStrokeTransparency = 0.4
	props.AutoButtonColor = false
	local radius = props.Radius or 12
	props.Radius = nil
	local b = new("TextButton", props, { corner(radius), stroke(C(15, 15, 22), 2), grad(c1, c2) })
	return springButton(b)
end

local function pop(obj, from)
	local sc = obj:FindFirstChild("PopScale") or new("UIScale", { Name = "PopScale", Parent = obj })
	sc.Scale = from or 0.6
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- общий набор для других клиентских модулей (стройка, искатель)
UI.Kit = { new = new, corner = corner, stroke = stroke, grad = grad, text = text, panel = panel, button = button, pop = pop, HEAD = HEAD, BODY = BODY, GOLD = GOLD }

----------------------------------------------------------------------
local gui, root
local hud = {}
local windows = {}

local BAG_ICON = { pack = "🎒", barrow = "🛒", minecart = "🚃", truck = "🚚", megatruck = "🚛", airship = "🎈", portal = "🌀" }
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII" }

local function tierBadge(parent, i, n, size)
	local col = Color3.fromHSV((0.08 + (i / n) * 0.75) % 1, 0.65, 0.95)
	local f = new("Frame", { Size = UDim2.fromOffset(size, size), BackgroundColor3 = C(255, 255, 255), Parent = parent }, { corner(size), stroke(C(15, 15, 22), 2), grad(col, col:Lerp(C(0, 0, 0), 0.35)) })
	text({ Size = UDim2.fromScale(1, 1), Text = ROMAN[i] or tostring(i), TextScaled = true, Parent = f }, { new("UITextSizeConstraint", { MaxTextSize = 22 }) })
	return f
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function buildHUD()
	local left = panel({ Name = "HUD", Size = UDim2.fromOffset(310, 150), Position = UDim2.fromOffset(12, 12), Parent = root })
	local coinIcon = new("Frame", { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(10, 8), BackgroundColor3 = C(255, 255, 255), Parent = left }, { corner(22), stroke(C(120, 80, 0), 2), grad(C(255, 230, 110), C(230, 150, 20)) })
	text({ Size = UDim2.fromScale(1, 1), Text = "$", TextSize = 28, TextColor3 = C(255, 250, 220), Parent = coinIcon })
	hud.coins = text({ Size = UDim2.new(1, -70, 0, 44), Position = UDim2.fromOffset(62, 8), Text = "0", TextSize = 38, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = left })
	hud.mult = text({ Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(12, 54), Text = "", TextSize = 15, Font = BODY, TextColor3 = C(210, 180, 255), TextXAlignment = Enum.TextXAlignment.Left, Parent = left })

	hud.bagIcon = text({ Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(8, 76), Text = "🎒", TextSize = 28, Parent = left })
	local bar = new("Frame", { Size = UDim2.new(1, -60, 0, 30), Position = UDim2.fromOffset(48, 78), BackgroundColor3 = C(22, 22, 30), Parent = left }, { corner(9) })
	hud.bagStroke = stroke(C(10, 10, 15), 2)
	hud.bagStroke.Parent = bar
	hud.bagFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C(255, 255, 255), Parent = bar }, { corner(9) })
	hud.bagGrad = grad(C(130, 230, 120), C(60, 165, 70))
	hud.bagGrad.Parent = hud.bagFill
	hud.bagShine = new("Frame", { Size = UDim2.new(1, 0, 0.4, 0), BackgroundColor3 = C(255, 255, 255), BackgroundTransparency = 0.8, Parent = hud.bagFill }, { corner(9) })
	hud.bagText = text({ Size = UDim2.fromScale(1, 1), Text = "0 / 12", TextSize = 18, ZIndex = 3, Parent = bar })
	hud.bagBar = bar
	hud.info = text({ Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(12, 118), Text = "", TextSize = 14, Font = BODY, TextColor3 = C(200, 200, 215), TextXAlignment = Enum.TextXAlignment.Left, Parent = left })

	-- прогресс горы
	local mp = panel({ Name = "MountainPanel", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(440, 112), Position = UDim2.new(0.5, 0, 0, 8), Parent = root })
	hud.mTitle = text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 4), Text = "🏔 Гора №1", TextSize = 22, Parent = mp })
	local function mbar(y, c1, c2)
		local b = new("Frame", { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, y), BackgroundColor3 = C(20, 20, 28), Parent = mp }, { corner(7) })
		local f = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(255, 255, 255), Parent = b }, { corner(7), grad(c1, c2) })
		local t = text({ Size = UDim2.fromScale(1, 1), TextSize = 14, Font = BODY, ZIndex = 3, Text = "", Parent = b })
		return f, t
	end
	hud.mLeftFill, hud.mLeftText = mbar(34, C(175, 160, 140), C(110, 100, 90))
	hud.mMoveFill, hud.mMoveText = mbar(58, C(120, 235, 140), C(40, 150, 80))
	hud.heartFill, hud.heartText = mbar(82, C(255, 110, 140), C(190, 30, 70))

	-- комбо
	hud.combo = text({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(220, 60), Position = UDim2.new(0.5, 150, 0.5, -40), Text = "", TextSize = 40, TextColor3 = C(255, 220, 120), Parent = root })
	hud.comboScale = new("UIScale", { Parent = hud.combo })

	-- предупреждение
	hud.full = text({ AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(620, 40), Position = UDim2.new(0.5, 0, 0.74, 0), Text = "РЮКЗАК ПОЛОН! Неси в ПЕРЕРАБОТЧИК (столб света) →", TextSize = 26, TextColor3 = C(255, 100, 90), Visible = false, Parent = root })

	-- баннер
	hud.banner = text({ AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0.8, 0, 0, 46), Position = UDim2.new(0.5, 0, 0, -80), Text = "", TextScaled = true, Parent = root }, { new("UITextSizeConstraint", { MaxTextSize = 34 }) })

	-- обучение
	hud.hint = panel({ AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(560, 54), Position = UDim2.new(0.5, 0, 1, -18), Parent = root }, C(70, 60, 30), C(40, 34, 18))
	hud.hintText = text({ Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), TextSize = 19, TextWrapped = true, Text = "", Parent = hud.hint })
end

----------------------------------------------------------------------
-- Кнопки справа
----------------------------------------------------------------------
local sideButtons = {}
local function buildSide()
	local col = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(84, 580), Position = UDim2.new(1, -10, 0.5, 20), BackgroundTransparency = 1, Parent = root }, {
		new("UIListLayout", { Padding = UDim.new(0, 5), HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center }),
	})
	local defs = {
		{ "Shop", "🛒", "Магазин", C(255, 205, 70), C(230, 130, 20) },
		{ "Rebirth", "🔁", "Рождение", C(195, 140, 255), C(120, 60, 220) },
		{ "Collection", "📖", "Находки", C(120, 210, 255), C(40, 120, 220) },
		{ "Quests", "📜", "Задания", C(255, 225, 150), C(200, 140, 50) },
		{ "Gift", "🎁", "Подарок", C(255, 130, 160), C(210, 50, 90) },
		{ "Scanner", "📡", "Сканер [E]", C(130, 255, 200), C(30, 160, 120) },
		{ "Detector", "🔎", "Искатель [Q]", C(255, 235, 140), C(220, 160, 30) },
		{ "Build", "🏗", "Стройка [C]", C(255, 170, 90), C(200, 90, 30) },
	}
	for _, d in ipairs(defs) do
		local b = button({ Size = UDim2.fromOffset(76, 63), Text = "", Parent = col }, d[4], d[5])
		text({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 3), Text = d[2], TextSize = 28, Parent = b })
		local cap = text({ Size = UDim2.new(1, -4, 0, 18), Position = UDim2.new(0, 2, 1, -22), Text = d[3], TextScaled = true, Font = BODY, Parent = b }, { new("UITextSizeConstraint", { MaxTextSize = 13 }) })
		sideButtons[d[1]] = { button = b, caption = cap, label = d[3] }
	end
end

----------------------------------------------------------------------
-- Окна
----------------------------------------------------------------------
local function window(name, w, h, title, c1, c2)
	local f = panel({ Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(w, h), Position = UDim2.fromScale(0.5, 0.52), Visible = false, Radius = 18, Parent = root }, c1, c2)
	f.ZIndex = 10
	text({ Size = UDim2.new(1, -60, 0, 44), Position = UDim2.fromOffset(20, 6), Text = title, TextSize = 30, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
	local close = button({ Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, -50, 0, 8), Text = "✕", TextSize = 22, Parent = f }, C(255, 95, 85), C(190, 40, 40))
	close.MouseButton1Click:Connect(function()
		Sound.Play("Click")
		f.Visible = false
	end)
	windows[name] = f
	return f
end

local function toggle(name)
	Sound.Play("Click")
	local f = windows[name]
	local open = not f.Visible
	for _, w in pairs(windows) do w.Visible = false end
	if open then
		f.Visible = true
		pop(f, 0.7)
		if UI.OnOpen then UI.OnOpen(name) end
	end
end
UI.Toggle = toggle
UI.Window = window
function UI.CloseWindows()
	for _, w in pairs(windows) do w.Visible = false end
end

-- Магазин
local shopTab = "Tool"
local shopList
local TABS = {
	{ "Tool", "⛏ Инструменты" }, { "Bag", "🎒 Вместимость" }, { "Magnet", "🧲 Магнит" }, { "Speed", "👟 Скорость" }, { "Helper", "🐹 Помощники" },
	{ "Robot", "🤖 Роботы" }, { "Detector", "🔎 Приборы" }, { "Belt", "🏭 Конвейер" }, { "Robux", "💎 Донат" },
}
-- витрина доната: монеты в паках (с сервера) и настоящие цены Roblox
local robuxPreview, robuxPrice = {}, {}
local function fetchRobux()
	if remotes and remotes.Robux then
		local ok, res = pcall(function() return remotes.Robux:InvokeServer("preview") end)
		if ok and type(res) == "table" then robuxPreview = res end
	end
	local function price(id, infoType)
		if id == 0 or robuxPrice[id] then return end
		local ok, info = pcall(function() return MarketplaceService:GetProductInfoAsync(id, infoType) end)
		if ok and type(info) == "table" and info.PriceInRobux then robuxPrice[id] = info.PriceInRobux end
	end
	for _, p in ipairs(Config.PassInfo) do price(Config.GamePasses[p.Key] or 0, Enum.InfoType.GamePass) end
	for _, d in ipairs(Config.Products) do price(d.Id, Enum.InfoType.Product) end
end
local function robotList()
	local out = {}
	for t in string.gmatch(player:GetAttribute("Robots") or "", "%d+") do
		local n = tonumber(t)
		if n and Config.Robots[n] then table.insert(out, n) end
	end
	return out
end
UI.RobotList = robotList
local tabButtons = {}

local function shopRows()
	local rows = {}
	if shopTab == "Tool" then
		for i, t in ipairs(Config.Tools) do
			table.insert(rows, { i = i, n = #Config.Tools, name = t.Name, price = t.Price,
				stats = string.format("Воронка %.0f · сила %.2f · руды %s · %d уд/с%s", t.DigRadius, t.Power, fmt(t.NodeDamage), math.floor(1 / t.Cooldown + 0.5), t.Direct and " · сам собирает" or ""),
				desc = t.Desc, owned = i <= attr("ToolTier"), next = i == attr("ToolTier") + 1 })
		end
	elseif shopTab == "Bag" then
		for i, b in ipairs(Config.Bags) do
			table.insert(rows, { i = i, n = #Config.Bags, name = (BAG_ICON[b.Kind] or "") .. " " .. b.Name, price = b.Price,
				stats = "Вместимость: " .. fmt(b.Capacity) .. " камней", desc = b.Kind == "pack" and "Носится на спине" or "Едет за тобой и наполняется камнями",
				owned = i <= attr("BagTier"), next = i == attr("BagTier") + 1 })
		end
	elseif shopTab == "Magnet" then
		for i, m in ipairs(Config.Magnet) do
			table.insert(rows, { i = i, n = #Config.Magnet, name = "Магнит ур. " .. i, price = m.Price,
				stats = "Радиус автоподбора: " .. m.Radius .. " studs", desc = "Камни сами летят в рюкзак, когда ты рядом",
				owned = i <= attr("MagnetLevel"), next = i == attr("MagnetLevel") + 1 })
		end
	elseif shopTab == "Speed" then
		local sl = attr("SpeedLevel")
		for i = 1, Config.Speed.MaxLevel do
			if i >= sl - 1 and i <= sl + 3 then
				table.insert(rows, { i = i, n = Config.Speed.MaxLevel, name = "Ботинки ур. " .. i, price = Config.SpeedPrice(i - 1),
					stats = "Скорость: " .. (Config.Speed.Base + i * Config.Speed.PerLevel), desc = "Быстрее бегать к переработчику",
					owned = i <= sl, next = i == sl + 1 })
			end
		end
	elseif shopTab == "Helper" then
		for i, h in ipairs(Config.Helpers) do
			table.insert(rows, { i = i, n = #Config.Helpers, name = h.Name, price = h.Price,
				stats = string.format("Носит %d камней за %.1f с · радиус %d", h.Carry, h.Interval, h.Range), desc = "Летает по склону и приносит тебе камни",
				owned = i <= attr("HelperTier"), next = i == attr("HelperTier") + 1 })
		end
	elseif shopTab == "Robot" then
		local list = robotList()
		local have, weakest = {}, math.huge
		for _, t in ipairs(list) do
			have[t] = (have[t] or 0) + 1
			weakest = math.min(weakest, t)
		end
		local slots = player:GetAttribute("RobotSlots") or Config.RobotSlots
		local full = #list >= slots
		for i, r in ipairs(Config.Robots) do
			local can = not full or i > weakest
			table.insert(rows, { i = i, n = #Config.Robots, name = r.Icon .. " " .. r.Name .. ((have[i] or 0) > 0 and ("  ×" .. have[i]) or ""), price = r.Price,
				stats = string.format("Воронка %.1f · %.1f уд/с · кузов %s · руды %s", r.DigRadius, 1 / r.Interval, fmt(r.Carry), fmt(r.NodeDamage)),
				desc = (full and can) and ("⇄ Заменит самого слабого робота. " .. r.Desc) or r.Desc,
				owned = false, next = can, arg = i, label = (full and can) and ("⇄ $ " .. fmt(r.Price)) or nil,
				lockText = full and "Флот полон" or nil })
		end
		table.insert(rows, 1, { info = string.format("🤖 Роботов: %d / %d. Сами копают гору и несут камни в твою ВОРОНКУ (стройка — C). Без воронки камни летят тебе в рюкзак.", #list, slots) })
	elseif shopTab == "Detector" then
		-- сканер недр (E)
		local sl = math.max(attr("ScannerLevel"), 1)
		table.insert(rows, { info = "📡 СКАНЕР НЕДР (E) — показывает руды внутри горы. Старый щуп почти ничего не видит: улучши, чтобы знать, что и где копать." })
		for i, d in ipairs(Config.Scanner) do
			local feats = {}
			table.insert(feats, "радиус " .. d.Radius)
			table.insert(feats, "до " .. d.Max .. " меток")
			table.insert(feats, "раз в " .. d.Cooldown .. " с")
			if d.Names then table.insert(feats, "названия") end
			if d.Highlight then table.insert(feats, "подсветка") end
			if d.Heart then table.insert(feats, "Сердце и находки") end
			if d.Value then table.insert(feats, "цена") end
			table.insert(rows, { i = i, n = #Config.Scanner, name = "📡 " .. d.Name, price = d.Price, cat = "Scanner",
				stats = table.concat(feats, " · "), desc = d.Desc, owned = i <= sl, next = i == sl + 1 })
		end
		-- камнеискатель (Q)
		local lvl = math.max(attr("DetectorLevel"), 1)
		table.insert(rows, { info = "🔎 КАМНЕИСКАТЕЛЬ (Q). В каждой горе спрятан ТОТ САМЫЙ КАМЕШЕК и куча подделок. Найди, откопай и отнеси в ЗАЛ СЛАВЫ: огромная награда и гора сдвинется на 25%!" })
		for i, d in ipairs(Config.Detector) do
			table.insert(rows, { i = i, n = #Config.Detector, name = "🔎 " .. d.Name, price = d.Price, cat = "Detector",
				stats = "Дальность сигнала: " .. d.Range .. " studs" .. (d.Arrow and " · стрелка" or "") .. (d.Filter and " · фильтр подделок" or ""),
				desc = d.Desc, owned = i <= lvl, next = i == lvl + 1 })
		end
	elseif shopTab == "Robux" then
		table.insert(rows, { info = "💎 Поддержи игру и получи бонусы! Пропуски — навсегда, паки — сколько угодно раз. Паки монет растут вместе с твоим прогрессом." })
		for _, p in ipairs(Config.PassInfo) do
			local id = Config.GamePasses[p.Key] or 0
			table.insert(rows, { robux = { kind = "pass", key = p.Key }, name = p.Icon .. " " .. p.Name, desc = p.Desc,
				stats = "Пропуск навсегда", rprice = robuxPrice[id] or p.Price, ready = id ~= 0, owned = player:GetAttribute("Pass_" .. p.Key) == true })
		end
		local boostLeft = attr("BoostUntil") - os.time()
		for _, d in ipairs(Config.Products) do
			local stats
			if d.Kind == "coins" then
				stats = robuxPreview[d.Key] and ("+" .. fmt(robuxPreview[d.Key]) .. " 🪙 прямо сейчас") or "Монеты"
			elseif d.Kind == "boost" then
				stats = boostLeft > 0 and ("⚡ активно ещё " .. math.ceil(boostLeft / 60) .. " мин") or ("x2 на " .. d.Minutes .. " мин")
			elseif d.Kind == "nuke" then
				stats = "Воронка радиусом " .. d.Radius
			elseif d.Kind == "pebble" then
				stats = "Камешек сейчас: " .. ((workspace:GetAttribute("PebbleState") == "hidden") and "спрятан 👀" or "не в горе (дадим монетами)")
			else
				stats = "Можно покупать много раз"
			end
			table.insert(rows, { robux = { kind = "product", key = d.Key }, name = d.Icon .. " " .. d.Name .. (d.Best and "  ⭐ ВЫГОДНО" or ""), desc = d.Desc,
				stats = stats, rprice = robuxPrice[d.Id] or d.Price, ready = d.Id ~= 0 })
		end
	elseif shopTab == "Belt" then
		local bl = attr("BeltSpeed")
		for i = 1, Config.Belt.MaxSpeedLevel do
			if i >= bl - 1 and i <= bl + 3 then
				table.insert(rows, { i = i, n = Config.Belt.MaxSpeedLevel, name = "🏭 Мотор ленты ур. " .. i, price = Config.BeltSpeedPrice(i - 1), cat = "BeltSpeed",
					stats = "Скорость ленты: " .. Config.BeltSpeed(i) .. " studs/с (сейчас " .. Config.BeltSpeed(bl) .. ")", desc = "Все твои конвейеры везут камни быстрее",
					owned = i <= bl, next = i == bl + 1 })
			end
		end
		local lines = {}
		for _, d in ipairs(Config.Belt.Pieces) do table.insert(lines, d.Icon .. " " .. d.Name .. " $" .. fmt(d.Price)) end
		table.insert(rows, 1, { info = "🏗 Детали ставятся в режиме СТРОЙКА (кнопка C): " .. table.concat(lines, " · ") .. ". Снос возвращает 100%.", action = "Открыть стройку" })
	end
	return rows
end

local function rebuildShop()
	if not shopList then return end
	for _, ch in ipairs(shopList:GetChildren()) do
		if ch:IsA("Frame") then ch:Destroy() end
	end
	for k, b in pairs(tabButtons) do
		b.BackgroundTransparency = (k == shopTab) and 0 or 0.6
	end
	local coins = attr("Coins")
	for idx, r in ipairs(shopRows()) do
		if r.info then
			local row = new("Frame", { Size = UDim2.new(1, -10, 0, r.action and 92 or 64), BackgroundColor3 = C(48, 66, 60), LayoutOrder = idx, Parent = shopList }, { corner(12), stroke(C(120, 220, 170), 1) })
			text({ Size = UDim2.new(1, -24, 0, 56), Position = UDim2.fromOffset(12, 4), Text = r.info, TextSize = 14, Font = BODY, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
			if r.action then
				local b = button({ Size = UDim2.fromOffset(190, 28), Position = UDim2.new(0, 12, 1, -34), Text = r.action, TextSize = 16, Parent = row }, C(255, 170, 90), C(200, 90, 30))
				b.MouseButton1Click:Connect(function()
					for _, w in pairs(windows) do w.Visible = false end
					if UI.OnAction then UI.OnAction(r.action) end
				end)
			end
			continue
		end
		if r.robux then
			local row = new("Frame", { Size = UDim2.new(1, -10, 0, 78), BackgroundColor3 = C(64, 52, 92), LayoutOrder = idx, Parent = shopList }, { corner(12), stroke(r.owned and C(120, 230, 120) or GOLD, 2), grad(C(255, 255, 255), C(200, 190, 230), 90) })
			text({ Size = UDim2.new(1, -170, 0, 26), Position = UDim2.fromOffset(14, 6), Text = r.name, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
			text({ Size = UDim2.new(1, -170, 0, 18), Position = UDim2.fromOffset(14, 32), Text = r.stats, TextSize = 13, Font = BODY, TextColor3 = C(255, 225, 140), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
			text({ Size = UDim2.new(1, -170, 0, 18), Position = UDim2.fromOffset(14, 52), Text = r.desc or "", TextSize = 12, Font = BODY, TextColor3 = C(210, 200, 235), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, TextStrokeTransparency = 1, Parent = row })
			if r.owned then
				text({ Size = UDim2.fromOffset(130, 40), Position = UDim2.new(1, -142, 0.5, -20), Text = "✔ ЕСТЬ", TextSize = 20, TextColor3 = C(120, 230, 120), Parent = row })
			else
				local b = button({ Size = UDim2.fromOffset(136, 46), Position = UDim2.new(1, -146, 0.5, -23), Text = r.ready and ("R$ " .. fmt(r.rprice)) or ("Скоро · R$ " .. fmt(r.rprice)), TextSize = r.ready and 21 or 15, Parent = row },
					r.ready and C(120, 235, 110) or C(130, 125, 150), r.ready and C(30, 150, 60) or C(80, 76, 100))
				b.MouseButton1Click:Connect(function()
					Sound.Play("Click")
					local ok, msg = false, "Нет связи с сервером"
					if remotes.Robux then ok, msg = remotes.Robux:InvokeServer("prompt", r.robux.kind, r.robux.key) end
					if not ok then UI.Popup(msg, C(255, 200, 140), 22) end
				end)
			end
			continue
		end
		local row = new("Frame", { Size = UDim2.new(1, -10, 0, 78), BackgroundColor3 = r.next and C(58, 62, 84) or C(40, 42, 56), LayoutOrder = idx, Parent = shopList }, { corner(12), stroke(r.next and GOLD or C(20, 20, 28), r.next and 2 or 1) })
		local badge = tierBadge(row, r.i, r.n, 48)
		badge.Position = UDim2.fromOffset(10, 15)
		text({ Size = UDim2.new(1, -210, 0, 26), Position = UDim2.fromOffset(70, 6), Text = r.name, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		text({ Size = UDim2.new(1, -210, 0, 18), Position = UDim2.fromOffset(70, 32), Text = r.stats, TextSize = 13, Font = BODY, TextColor3 = C(170, 230, 170), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
		text({ Size = UDim2.new(1, -210, 0, 18), Position = UDim2.fromOffset(70, 52), Text = r.desc or "", TextSize = 12, Font = BODY, TextColor3 = C(170, 170, 190), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, TextStrokeTransparency = 1, Parent = row })
		if r.owned then
			text({ Size = UDim2.fromOffset(120, 40), Position = UDim2.new(1, -132, 0.5, -20), Text = "✔ ЕСТЬ", TextSize = 20, TextColor3 = C(120, 230, 120), Parent = row })
		elseif r.next then
			local can = coins >= r.price
			local b = button({ Size = UDim2.fromOffset(128, 46), Position = UDim2.new(1, -138, 0.5, -23), Text = r.label or ("$ " .. fmt(r.price)), TextSize = 20, Parent = row },
				can and C(120, 235, 110) or C(120, 120, 130), can and C(40, 160, 60) or C(70, 70, 80))
			b.MouseButton1Click:Connect(function()
				local ok, msg = remotes.Buy:InvokeServer(r.cat or shopTab, r.arg)
				if ok then
					Sound.Play("Sell", 1.3)
					UI.Popup("✔ " .. msg, C(140, 255, 140))
				else
					Sound.Play("Click", 0.7)
					UI.Popup(msg, C(255, 120, 110))
				end
			end)
		else
			text({ Size = UDim2.fromOffset(120, 40), Position = UDim2.new(1, -132, 0.5, -20), Text = r.lockText or ("🔒 $ " .. fmt(r.price)), TextSize = 17, TextColor3 = C(150, 150, 165), Parent = row })
		end
	end
end
UI.RebuildShop = rebuildShop
function UI.OpenShopTab(tab)
	shopTab = tab
	if not windows.Shop.Visible then toggle("Shop") end
	rebuildShop()
end

local function buildShop()
	local f = window("Shop", 780, 480, "🛒 МАГАЗИН ГОРНЯКА")
	local tabs = new("Frame", { Size = UDim2.fromOffset(170, 410), Position = UDim2.fromOffset(14, 56), BackgroundTransparency = 1, Parent = f }, {
		new("UIListLayout", { Padding = UDim.new(0, 6) }),
	})
	for i, t in ipairs(TABS) do
		local b = button({ Size = UDim2.new(1, 0, 0, 38), Text = t[2], TextSize = 16, LayoutOrder = i, Parent = tabs }, C(90, 95, 130), C(55, 58, 85))
		b.MouseButton1Click:Connect(function()
			Sound.Play("Click")
			shopTab = t[1]
			rebuildShop()
			if shopTab == "Robux" then
				task.spawn(function()
					fetchRobux()
					if shopTab == "Robux" then rebuildShop() end
				end)
			end
		end)
		if t[1] == "Robux" then
			local g = b:FindFirstChildOfClass("UIGradient")
			if g then g.Color = ColorSequence.new(C(255, 220, 90), C(220, 120, 30)) end
		end
		tabButtons[t[1]] = b
	end
	shopList = new("ScrollingFrame", { Size = UDim2.new(1, -206, 1, -72), Position = UDim2.fromOffset(194, 60), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = f }, {
		new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

-- Перерождение
local rbText
local function buildRebirth()
	local f = window("Rebirth", 470, 300, "🔁 ПЕРЕРОЖДЕНИЕ", C(70, 45, 110), C(35, 22, 60))
	rbText = text({ Size = UDim2.new(1, -40, 0, 150), Position = UDim2.fromOffset(20, 56), Text = "", TextSize = 18, Font = BODY, TextWrapped = true, Parent = f })
	local go = button({ AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(260, 56), Position = UDim2.new(0.5, 0, 1, -18), Text = "ПЕРЕРОДИТЬСЯ", TextSize = 24, Parent = f }, C(200, 140, 255), C(120, 60, 220))
	go.MouseButton1Click:Connect(function()
		local ok, msg = remotes.Rebirth:InvokeServer()
		UI.Popup(msg, ok and C(210, 160, 255) or C(255, 120, 110))
		if ok then f.Visible = false end
	end)
end

-- Коллекция
local collectionCards = {}
local collectionTitle
local function buildCollection()
	local f = window("Collection", 600, 400, "📖 НАХОДКИ ИЗ НЕДР", C(30, 60, 90), C(18, 32, 52))
	collectionTitle = text({ Size = UDim2.new(1, -40, 0, 22), Position = UDim2.fromOffset(20, 50), Text = "", TextSize = 16, Font = BODY, TextColor3 = C(190, 220, 255), TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
	local grid = new("Frame", { Size = UDim2.new(1, -40, 1, -96), Position = UDim2.fromOffset(20, 80), BackgroundTransparency = 1, Parent = f }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(128, 140), CellPadding = UDim2.fromOffset(12, 12) }),
	})
	for _, a in ipairs(Config.Artifacts) do
		local card = new("Frame", { BackgroundColor3 = C(40, 55, 75), Parent = grid }, { corner(14), stroke(C(15, 20, 30), 2) })
		local icon = text({ Size = UDim2.new(1, 0, 0, 80), Position = UDim2.fromOffset(0, 8), Text = a.Icon, TextSize = 54, Parent = card })
		local name = text({ Size = UDim2.new(1, -10, 0, 40), Position = UDim2.new(0, 5, 1, -46), Text = a.Name, TextSize = 14, Font = BODY, TextWrapped = true, Parent = card })
		collectionCards[a.Id] = { card = card, icon = icon, name = name, def = a }
	end
end

local function refreshCollection()
	local have = {}
	local n = 0
	for id in string.gmatch(player:GetAttribute("Collection") or "", "[^,]+") do have[id] = true n += 1 end
	for id, c in pairs(collectionCards) do
		local got = have[id]
		c.icon.TextTransparency = got and 0 or 0.85
		c.name.Text = got and c.def.Name or "???"
		c.card.BackgroundColor3 = got and C(60, 95, 70) or C(40, 55, 75)
	end
	if collectionTitle then
		collectionTitle.Text = string.format("Собрано %d / %d. Полный набор: +%d%% к монетам навсегда. Ищи их в глубине горы (сканер — E).", n, #Config.Artifacts, Config.CollectionBonus * 100)
	end
end

----------------------------------------------------------------------
-- Всплывашки
----------------------------------------------------------------------
function UI.Popup(msg, color, size, y)
	local t = text({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(500, 40), Position = UDim2.new(0.5, math.random(-40, 40), y or 0.6, 0), Text = msg, TextSize = size or 28, TextColor3 = color or C(255, 255, 255), ZIndex = 20, Parent = root })
	pop(t, 0.4)
	TweenService:Create(t, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Position = t.Position - UDim2.fromOffset(0, 80), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(t, 1.3)
end

local gainAcc, gainLabel, gainT = 0, nil, 0
function UI.Gain(stones)
	gainAcc += stones
	gainT = os.clock()
	if not gainLabel then
		gainLabel = text({ Size = UDim2.fromOffset(160, 30), Position = UDim2.new(0, 330, 0, 92), Text = "", TextSize = 24, TextColor3 = C(235, 225, 200), TextXAlignment = Enum.TextXAlignment.Left, Parent = root })
	end
	gainLabel.Text = "+" .. fmt(gainAcc) .. " 🪨"
	gainLabel.TextTransparency = 0
	gainLabel.TextStrokeTransparency = 0.35
	pop(gainLabel, 0.85)
	local bar = hud.bagBar
	local sc = bar:FindFirstChild("PopScale") or new("UIScale", { Name = "PopScale", Parent = bar })
	sc.Scale = 1.06
	TweenService:Create(sc, TweenInfo.new(0.2), { Scale = 1 }):Play()
end

function UI.Coins(amount)
	local t = text({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(400, 60), Position = UDim2.fromScale(0.5, 0.45), Text = "+" .. fmt(amount) .. " $", TextSize = 52, TextColor3 = GOLD, ZIndex = 20, Parent = root })
	pop(t, 0.3)
	TweenService:Create(t, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(170, 36), TextSize = 20, TextTransparency = 0.6 }):Play()
	Debris:AddItem(t, 1.15)
	task.delay(1.05, function()
		local sc = hud.coins:FindFirstChild("PopScale") or new("UIScale", { Name = "PopScale", Parent = hud.coins })
		sc.Scale = 1.25
		TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
end

local bannerToken = 0
function UI.Banner(msg, color)
	bannerToken += 1
	local my = bannerToken
	local b = hud.banner
	b.Text = msg
	b.TextColor3 = color or C(255, 255, 255)
	b.Position = UDim2.new(0.5, 0, 0, -80)
	TweenService:Create(b, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 128) }):Play()
	Sound.Play("Whoosh", 1)
	task.delay(5.5, function()
		if my == bannerToken then
			TweenService:Create(b, TweenInfo.new(0.35), { Position = UDim2.new(0.5, 0, 0, -80) }):Play()
		end
	end)
end

function UI.Combo(n)
	if n < 3 then return end
	local c = hud.combo
	c.Text = "КОМБО ×" .. n
	local heat = math.clamp(n / Config.Combo.Max, 0, 1)
	c.TextColor3 = C(255, 240, 160):Lerp(C(255, 70, 40), heat)
	c.TextTransparency = 0
	c.TextStrokeTransparency = 0.3
	hud.comboScale.Scale = 1.25 + heat * 0.3
	TweenService:Create(hud.comboScale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 + heat * 0.25 }):Play()
	hud.comboT = os.clock()
end

function UI.Crit()
	local t = text({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(500, 90), Position = UDim2.fromScale(0.5, 0.4), Text = "РАСКОЛ!", TextSize = 80, TextColor3 = C(255, 200, 60), ZIndex = 20, Parent = root })
	t.Rotation = math.random(-8, 8)
	pop(t, 2)
	TweenService:Create(t, TweenInfo.new(0.9), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(t, 1)
end

function UI.Artifact(id, reward, isNew)
	local def
	for _, a in ipairs(Config.Artifacts) do if a.Id == id then def = a end end
	if not def then return end
	local f = panel({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(380, 220), Position = UDim2.fromScale(0.5, 0.45), Radius = 20, Parent = root }, C(80, 65, 30), C(40, 30, 12))
	f.ZIndex = 30
	text({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 10), Text = isNew and "НОВАЯ НАХОДКА!" or "Уже есть в коллекции", TextSize = 26, TextColor3 = GOLD, Parent = f })
	text({ Size = UDim2.new(1, 0, 0, 90), Position = UDim2.fromOffset(0, 44), Text = def.Icon, TextSize = 72, Parent = f })
	text({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 136), Text = def.Name, TextSize = 24, Parent = f })
	text({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 172), Text = "+" .. fmt(reward) .. " $", TextSize = 24, TextColor3 = GOLD, Parent = f })
	pop(f, 0.3)
	Sound.Play("Crystal", 1.2)
	task.delay(3.2, function()
		TweenService:Create(f, TweenInfo.new(0.3), { Position = UDim2.fromScale(0.5, -0.3) }):Play()
		Debris:AddItem(f, 0.4)
	end)
	refreshCollection()
end

function UI.Podium(top, n, biomeName)
	local bg = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(0, 0, 0), BackgroundTransparency = 1, ZIndex = 40, Parent = root })
	TweenService:Create(bg, TweenInfo.new(0.6), { BackgroundTransparency = 0.45 }):Play()
	local title = text({ AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(800, 70), Position = UDim2.new(0.5, 0, 0.12, 0), Text = "🏔 ГОРА №" .. n .. " ПЕРЕЕХАЛА!", TextSize = 60, TextColor3 = GOLD, ZIndex = 41, Parent = bg })
	pop(title, 0.2)
	text({ AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(800, 30), Position = UDim2.new(0.5, 0, 0.12, 74), Text = biomeName .. " теперь стоит на новом месте. Лучшие носильщики:", TextSize = 22, Font = BODY, ZIndex = 41, Parent = bg })
	local order = { { 2, -230, 150 }, { 1, 0, 200 }, { 3, 230, 110 } }
	local cols = { C(220, 220, 235), GOLD, C(215, 140, 80) }
	for _, o in ipairs(order) do
		local e = top[o[1]]
		local h = o[3]
		local block = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(190, h), Position = UDim2.new(0.5, o[2], 0.86, 0), BackgroundColor3 = C(255, 255, 255), ZIndex = 41, Parent = bg }, { corner(12), grad(cols[o[1]], cols[o[1]]:Lerp(C(0, 0, 0), 0.4)) })
		text({ Size = UDim2.new(1, 0, 0, 60), Position = UDim2.fromOffset(0, 6), Text = tostring(o[1]), TextSize = 52, ZIndex = 42, Parent = block })
		if e then
			new("ImageLabel", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(110, 110), Position = UDim2.new(0.5, 0, 0, -44), BackgroundTransparency = 1, Image = "rbxthumb://type=AvatarHeadShot&id=" .. e[3] .. "&w=150&h=150", ZIndex = 42, Parent = block })
			text({ AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(220, 26), Position = UDim2.new(0.5, 0, 0, -16), Text = e[1], TextSize = 22, ZIndex = 42, Parent = block })
			text({ AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(220, 20), Position = UDim2.new(0.5, 0, 0, 4), Text = fmt(e[2]) .. " камней", TextSize = 16, Font = BODY, TextColor3 = C(220, 220, 220), ZIndex = 42, Parent = block })
		end
		block.Size = UDim2.fromOffset(190, 0)
		TweenService:Create(block, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(190, h) }):Play()
	end
	task.delay(9, function()
		TweenService:Create(bg, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		for _, d in ipairs(bg:GetDescendants()) do
			if d:IsA("GuiObject") then d.Visible = false end
		end
		Debris:AddItem(bg, 0.6)
	end)
end

-- lockText: «🔒 Кирка» — руда слишком твёрдая для текущего инструмента
function UI.NodeHP(model, ratio, lockText)
	if not model or not model.Parent or not model.PrimaryPart then return end
	local bb = model:FindFirstChild("HPBar")
	if not bb then
		bb = new("BillboardGui", { Name = "HPBar", Size = UDim2.fromOffset(130, 38), StudsOffset = Vector3.new(0, 4.6, 0), AlwaysOnTop = true, Adornee = model.PrimaryPart, Parent = model })
		local back = new("Frame", { Name = "Back", Size = UDim2.new(1, -20, 0, 14), Position = UDim2.new(0.5, 0, 1, 0), AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = C(20, 20, 25), Parent = bb }, { corner(6), stroke(C(0, 0, 0), 1) })
		new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(255, 255, 255), Parent = back }, { corner(6), grad(C(255, 230, 120), C(230, 140, 30)) })
		new("TextLabel", { Name = "Lock", Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = C(255, 200, 130), TextStrokeTransparency = 0.3, Text = "", Visible = false, Parent = bb })
	end
	local fill = bb:FindFirstChild("Fill", true)
	if fill then TweenService:Create(fill, TweenInfo.new(0.15), { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) }):Play() end
	local lock = bb:FindFirstChild("Lock")
	if lock then
		lock.Visible = lockText ~= nil
		if lockText then
			lock.Text = lockText
			UI.Kit.pop(lock, 1.25)
		end
	end
	bb:SetAttribute("T", os.clock())
	task.delay(2.5, function()
		if bb.Parent and os.clock() - (bb:GetAttribute("T") or 0) >= 2.4 then bb:Destroy() end
	end)
end

----------------------------------------------------------------------
-- Обновление
----------------------------------------------------------------------
local displayed = 0
local hintStep = 1
local hintShown = 0
UI.Flags = { dug = false, scanned = false, detector = false }
local HINTS = {
	{ "⛏ Зажми ЛКМ (или палец) на горе — копай!", function() return UI.Flags.dug end },
	{ "🪨 Камни вылетают из воронки. Подойди — магнит сам их соберёт", function() return attr("TotalStones") > 0 end },
	{ "⚙ Неси камни в ПЕРЕРАБОТЧИК (столб света) — из них строится новая гора", function() return attr("Coins") > 0 end },
	{ "🛒 Открой МАГАЗИН и купи Чайную ложку", function() return attr("ToolTier") >= 2 end },
	{ "📡 Нажми E — сканер покажет руды и находки внутри горы", function() return UI.Flags.scanned end },
	{ "📡 Сканер пока слабый. Магазин → 🔎 Приборы → ЭХОЛОТ: начнёт называть руды", function() return attr("ScannerLevel") >= 2 end, 30 },
	{ "✨ Бей по светящимся ТРЕЩИНАМ на склоне — это РАСКОЛ (огромная воронка)", function() return attr("BestCombo") >= 10 or attr("Coins") > 3000 end, 40 },
	{ "🔎 В горе спрятан ТОТ САМЫЙ КАМЕШЕК! Нажми Q — Камнеискатель пищит тем чаще, чем ближе", function() return UI.Flags.detector or attr("PebblesFound") > 0 end, 45 },
	{ "🏗 Нажми C — СТРОЙКА: поставь воронку у горы и ленту до переработчика. Камни поедут сами!", function() return attr("PieceCount") > 0 end, 50 },
	{ "🤖 В магазине есть РОБОТЫ — они копают сами и носят камни в твою воронку", function() return (player:GetAttribute("Robots") or "") ~= "" end, 40 },
}

local function refresh()
	local tool = Config.Tools[math.max(attr("ToolTier"), 1)]
	local bag = Config.Bags[math.max(attr("BagTier"), 1)]
	local mag = Config.Magnet[math.max(attr("MagnetLevel"), 1)]
	local mult = player:GetAttribute("Multiplier") or 1
	local boost = attr("BoostUntil") > os.time() and "   ⚡x2" or ""
	local vip = player:GetAttribute("Pass_VIP") and "   👑" or ""
	hud.mult.Text = string.format("🔁 %d   ✖ монеты x%.1f   🏔 %d", attr("Rebirths"), mult, attr("Mountains")) .. boost .. vip
	hud.info.Text = "⛏ " .. tool.Name .. "   🧲 " .. mag.Radius
	hud.bagIcon.Text = BAG_ICON[bag.Kind] or "🎒"
	local cap = player:GetAttribute("Capacity") or bag.Capacity
	local count = attr("BagCount")
	local ratio = math.clamp(count / math.max(cap, 1), 0, 1)
	TweenService:Create(hud.bagFill, TweenInfo.new(0.18), { Size = UDim2.fromScale(math.max(ratio, 0.02), 1) }):Play()
	local col = ratio < 0.6 and C(130, 230, 120) or (ratio < 0.9 and C(255, 210, 80) or C(255, 90, 80))
	hud.bagGrad.Color = ColorSequence.new(col, col:Lerp(C(0, 0, 0), 0.35))
	hud.bagText.Text = fmt(count) .. " / " .. fmt(cap)
	hud.full.Visible = ratio >= 1
	local cost = Config.RebirthCost(attr("Rebirths"))
	if rbText then
		rbText.Text = "Сбрасывает монеты, инструменты, вместимость, магнит, скорость, помощников, роботов и мотор ленты. Конвейеры, приборы (сканер и Камнеискатель) и рекорды остаются.\n\nНавсегда: +" .. math.floor(Config.Rebirth.BonusPer * 100) .. "% к монетам за каждое перерождение.\n\nЦена: $" .. fmt(cost) .. "   (у тебя $" .. fmt(attr("Coins")) .. ")"
	end
	if windows.Shop and windows.Shop.Visible then rebuildShop() end
end
UI.Refresh = refresh

local function refreshMountain()
	local n = workspace:GetAttribute("MountainNumber") or 1
	hud.mTitle.Text = "🏔 Гора №" .. n .. " · " .. (workspace:GetAttribute("Biome") or "")
	local left = workspace:GetAttribute("MountainLeft") or 1
	local move = workspace:GetAttribute("MoveProgress") or 0
	TweenService:Create(hud.mLeftFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(math.clamp(left, 0.01, 1), 1) }):Play()
	hud.mLeftText.Text = "Гора: осталось " .. math.floor(left * 100 + 0.5) .. "%"
	TweenService:Create(hud.mMoveFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(math.clamp(move, 0.01, 1), 1) }):Play()
	hud.mMoveText.Text = "Перенесено на новое место: " .. math.floor(move * 100) .. "%"
	local phase = workspace:GetAttribute("Phase")
	if phase == "Growing" then
		hud.heartFill.Size = UDim2.fromScale(0.01, 1)
		hud.heartText.Text = "Гора растёт..."
	elseif workspace:GetAttribute("HeartShield") then
		hud.heartFill.Size = UDim2.fromScale(1, 1)
		hud.heartFill.BackgroundTransparency = 0.6
		hud.heartText.Text = "🛡 Сердце горы под щитом — перенеси гору на 100%"
	else
		local hp = workspace:GetAttribute("HeartHP") or 0
		local mx = math.max(workspace:GetAttribute("HeartMaxHP") or 1, 1)
		hud.heartFill.BackgroundTransparency = 0
		TweenService:Create(hud.heartFill, TweenInfo.new(0.2), { Size = UDim2.fromScale(math.clamp(hp / mx, 0.01, 1), 1) }):Play()
		hud.heartText.Text = "❤ СЕРДЦЕ УЯЗВИМО: " .. fmt(hp) .. " / " .. fmt(mx)
	end
end

function UI.Init(sound, rem)
	Sound, remotes = sound, rem
	gui = new("ScreenGui", { Name = "MountainUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false, Parent = player:WaitForChild("PlayerGui") })
	root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui })
	local scale = new("UIScale", { Parent = root })
	local function rescale()
		local v = camera.ViewportSize
		scale.Scale = math.clamp(math.min(v.Y / 820, v.X / 1280), 0.55, 1.15)
		root.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	buildHUD()
	buildSide()
	buildShop()
	buildRebirth()
	buildCollection()

	sideButtons.Shop.button.MouseButton1Click:Connect(function() toggle("Shop") rebuildShop() end)
	sideButtons.Rebirth.button.MouseButton1Click:Connect(function() toggle("Rebirth") end)
	sideButtons.Collection.button.MouseButton1Click:Connect(function() toggle("Collection") refreshCollection() end)
	sideButtons.Gift.button.MouseButton1Click:Connect(function()
		local ok, v = remotes.Gift:InvokeServer()
		if ok then
			Sound.Play("Sell", 1.4)
			UI.Coins(v)
		else
			UI.Popup("Подарок через " .. math.floor(v / 60) .. " мин " .. (v % 60) .. " с", C(255, 180, 200))
		end
	end)
	UI.ScannerButton = sideButtons.Scanner
	UI.SideButtons = sideButtons
	UI.Root = root
	UI.HUD = hud

	for _, n in ipairs({ "Coins", "Capacity", "BagCount", "BagTier", "ToolTier", "MagnetLevel", "SpeedLevel", "HelperTier", "Rebirths", "Multiplier", "Mountains", "Robots", "DetectorLevel", "ScannerLevel", "BeltSpeed", "BoostUntil", "RobotSlots" }) do
		player:GetAttributeChangedSignal(n):Connect(refresh)
	end
	for key in pairs(Config.GamePasses) do
		player:GetAttributeChangedSignal("Pass_" .. key):Connect(refresh)
	end
	player:GetAttributeChangedSignal("Collection"):Connect(refreshCollection)
	for _, n in ipairs({ "MountainNumber", "Biome", "MountainLeft", "MoveProgress", "HeartHP", "HeartShield", "Phase" }) do
		workspace:GetAttributeChangedSignal(n):Connect(refreshMountain)
	end
	refresh()
	refreshMountain()
	refreshCollection()

	RunService.RenderStepped:Connect(function(dt)
		local target = attr("Coins")
		displayed += (target - displayed) * math.min(dt * 8, 1)
		if math.abs(target - displayed) < 1 then displayed = target end
		hud.coins.Text = fmt(displayed)
		local now = os.clock()
		if hud.full.Visible then
			local a = (math.sin(now * 8) + 1) / 2
			hud.full.TextTransparency = a * 0.5
			hud.bagStroke.Color = C(255, 60 + a * 90, 60)
			hud.bagStroke.Thickness = 2 + a * 2
		else
			hud.bagStroke.Color = C(10, 10, 15)
			hud.bagStroke.Thickness = 2
		end
		if hud.comboT and now - hud.comboT > 1.3 then
			hud.combo.TextTransparency = math.min(hud.combo.TextTransparency + dt * 3, 1)
			hud.combo.TextStrokeTransparency = hud.combo.TextTransparency
		end
		if gainLabel and now - gainT > 0.9 then
			gainAcc = 0
			gainLabel.TextTransparency = math.min(gainLabel.TextTransparency + dt * 3, 1)
			gainLabel.TextStrokeTransparency = gainLabel.TextTransparency
		end
		-- подарок
		local giftAt = attr("GiftAt")
		local left = giftAt - os.time()
		local g = sideButtons.Gift
		if left <= 0 then
			g.caption.Text = "ЗАБРАТЬ!"
			g.button.Rotation = math.sin(now * 6) * 6
		else
			g.caption.Text = string.format("%d:%02d", math.floor(left / 60), left % 60)
			g.button.Rotation = 0
		end
		-- обучение (подсказка с таймаутом уступает следующей)
		while HINTS[hintStep] and (HINTS[hintStep][2]() or (HINTS[hintStep][3] and hintShown > 0 and now - hintShown > HINTS[hintStep][3])) do
			hintStep += 1
			hintShown = 0
		end
		if player:GetAttribute("CarryingPebble") then
			hud.hint.Visible = true
			hud.hintText.Text = "🌟 Неси ТОТ САМЫЙ КАМЕШЕК в ЗАЛ СЛАВЫ — иди за золотой стрелкой!"
		elseif UI.BuildActive then
			hud.hint.Visible = false
		elseif HINTS[hintStep] then
			if hintShown == 0 then hintShown = now end
			hud.hint.Visible = true
			hud.hintText.Text = HINTS[hintStep][1]
		else
			hud.hint.Visible = false
		end
	end)
end

return UI
