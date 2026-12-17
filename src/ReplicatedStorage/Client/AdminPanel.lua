-- AdminPanel: окно администратора (клавиша P или кнопка 🛠). Видно только тем, у кого атрибут IsAdmin.
-- Любое действие всё равно проверяет сервер (Admin.Handle) — подделать атрибут бесполезно.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local AdminPanel = { Open = false }
local player = Players.LocalPlayer
local C = Color3.fromRGB
local UI, Sound, remote
local K -- UI.Kit
local win, status, targetList, body, openButton
local target = "me"
local info = { players = {}, events = {} }
local confirmReset = 0

local function setStatus(msg, ok)
	if not status then return end
	status.Text = msg
	status.TextColor3 = ok and C(150, 255, 150) or C(255, 150, 130)
end

local function call(action, arg, tgt)
	local ok, res = remote:InvokeServer(action, tgt or target, arg)
	if action == "info" then return ok, res end
	setStatus(tostring(res), ok)
	if Sound then Sound.Play(ok and "Click" or "Hit", ok and 1.2 or 0.7) end
	return ok, res
end

local function section(title, order)
	local outer = K.new("Frame", { Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C(40, 44, 60), LayoutOrder = order, Parent = body }, {
		K.corner(10),
		K.new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
		K.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	K.text({ Size = UDim2.new(1, 0, 0, 22), Text = title, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 0, Parent = outer })
	local grid = K.new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = outer }, {
		K.new("UIGridLayout", { CellSize = UDim2.fromOffset(148, 34), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	return grid
end

local function btn(parent, label, fn, danger)
	local b = K.button({ Text = label, TextSize = 14, TextWrapped = true, Parent = parent },
		danger and C(255, 120, 100) or C(110, 150, 255), danger and C(170, 40, 40) or C(50, 70, 170))
	b.MouseButton1Click:Connect(fn)
	return b
end

local function refreshTargets()
	for _, ch in ipairs(targetList:GetChildren()) do
		if ch:IsA("GuiButton") then ch:Destroy() end
	end
	local list = { { id = "me", name = "🙋 Я сам" } }
	for _, p in ipairs(info.players or {}) do
		if p.id ~= player.UserId then table.insert(list, { id = tostring(p.id), name = p.name, coins = p.coins }) end
	end
	for i, p in ipairs(list) do
		local sel = target == p.id
		local b = K.button({ Size = UDim2.new(1, 0, 0, 34), Text = p.name .. (p.coins and ("\n$" .. Config.Format(p.coins)) or ""), TextSize = 13, LayoutOrder = i, Parent = targetList },
			sel and C(255, 220, 90) or C(90, 95, 130), sel and C(220, 140, 30) or C(55, 58, 85))
		b.MouseButton1Click:Connect(function()
			target = p.id
			refreshTargets()
			setStatus("Цель: " .. p.name, true)
		end)
	end
end

local function buildBody()
	for _, ch in ipairs(body:GetChildren()) do
		if ch:IsA("Frame") then ch:Destroy() end
	end
	local s = section("💰 Монеты", 1)
	for _, a in ipairs({ { "+1 тыс", 1e3 }, { "+100 тыс", 1e5 }, { "+10 млн", 1e7 }, { "+1 млрд", 1e9 }, { "+1 трлн", 1e12 } }) do
		btn(s, a[1], function() call("coins", a[2]) end)
	end
	btn(s, "Обнулить монеты", function()
		local c = 0
		for _, p in ipairs(info.players or {}) do
			if (target == "me" and p.id == player.UserId) or tostring(p.id) == target then c = p.coins end
		end
		call("coins", -c)
	end, true)

	s = section("⛏ Прогресс", 2)
	btn(s, "След. инструмент", function() call("nextTool") end)
	btn(s, "Лучший инструмент", function() call("maxTools") end)
	btn(s, "ВСЁ на максимум", function() call("maxAll") end)
	btn(s, "+1 перерождение", function() call("rebirths") end)
	for i, r in ipairs(Config.Robots) do
		btn(s, r.Icon .. " " .. r.Name, function() call("robot", i) end)
	end
	btn(s, "Убрать роботов", function() call("clearRobots") end, true)

	s = section("🌋 Гора и события", 3)
	for _, e in ipairs(info.events or {}) do
		btn(s, e.Name, function() call("event", e.Key) end)
	end
	btn(s, "🎲 Случайное", function() call("event", "random") end)
	btn(s, "🛡 Снять щит", function() call("dropShield") end)
	btn(s, "🏁 Сдвинуть гору", function() call("finishMountain") end)
	for i, c in ipairs(Config.Chests) do
		btn(s, "🧰 " .. c.Name, function() call("chest", i) end)
	end
	btn(s, "📜 Задания: выполнить", function() call("questsDone") end)
	btn(s, "📜 Задания: новые", function() call("questsNew") end)
	btn(s, "📍 Показать камешек", function() call("showPebble") end)
	btn(s, "🚀 ТП к камешку", function() call("tpPebble") end)

	s = section("💎 Донат (проверка без Robux)", 4)
	for _, p in ipairs(Config.PassInfo) do
		btn(s, p.Icon .. " " .. p.Name, function() call("pass", p.Key) end)
	end
	for _, d in ipairs(Config.Products) do
		btn(s, d.Icon .. " " .. d.Name, function() call("product", d.Key) end)
	end

	s = section("🧭 Телепорт", 5)
	btn(s, "К горе", function() call("tpMountain") end)
	btn(s, "В Зал славы", function() call("tpHall") end)
	btn(s, "К цели", function() call("tpTo") end)
	btn(s, "Цель ко мне", function() call("bring") end)

	s = section("📢 Объявление всем", 6)
	local box = K.new("TextBox", { Text = "", PlaceholderText = "Текст объявления…", ClearTextOnFocus = false, Font = K.BODY, TextSize = 14,
		TextColor3 = C(255, 255, 255), PlaceholderColor3 = C(160, 160, 180), BackgroundColor3 = C(25, 27, 38), Parent = s }, { K.corner(8) })
	btn(s, "Отправить", function()
		call("announce", box.Text)
		box.Text = ""
	end)
	-- ширина поля = 2 клетки
	box.LayoutOrder = 1

	s = section("⚠ Опасно", 7)
	btn(s, "💾 Сохранить сейчас", function() call("save") end)
	btn(s, "♻ Сбросить прогресс", function()
		if os.clock() - confirmReset > 3 then
			confirmReset = os.clock()
			setStatus("Нажми ещё раз в течение 3 секунд, чтобы СБРОСИТЬ прогресс цели", false)
			return
		end
		confirmReset = 0
		call("resetPlayer")
	end, true)
	btn(s, "👢 Кикнуть цель", function() call("kick") end, true)
end

function AdminPanel.Toggle(on)
	if not win then return end
	if on == nil then on = not win.Visible end
	if on and not player:GetAttribute("IsAdmin") then return end
	if on then UI.CloseWindows() end
	win.Visible = on
	AdminPanel.Open = on
	if on then
		K.pop(win, 0.85)
		setStatus("Загрузка…", true)
		task.spawn(function()
			local ok, res = call("info")
			if ok and type(res) == "table" then
				info = res
				refreshTargets()
				buildBody()
				setStatus(("Гора №%s · %s · сохранения: %s"):format(tostring(res.mountain), tostring(res.phase), res.store and "работают" or "ВЫКЛ (Studio API?)"), res.store)
			else
				setStatus(tostring(res), false)
			end
		end)
	end
end

local function buildWindow()
	win = K.panel({ Name = "AdminPanel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(760, 500), Visible = false, ZIndex = 5, Parent = UI.Root },
		C(45, 40, 70), C(22, 20, 36))
	K.text({ Size = UDim2.new(1, -60, 0, 40), Position = UDim2.fromOffset(16, 6), Text = "🛠 АДМИН-ПАНЕЛЬ", TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Parent = win })
	local close = K.button({ Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, -50, 0, 8), Text = "✕", TextSize = 22, Parent = win }, C(255, 120, 100), C(170, 40, 40))
	close.MouseButton1Click:Connect(function() AdminPanel.Toggle(false) end)
	K.text({ Size = UDim2.fromOffset(170, 20), Position = UDim2.fromOffset(16, 50), Text = "Цель:", TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, Parent = win })
	targetList = K.new("ScrollingFrame", { Size = UDim2.fromOffset(170, 380), Position = UDim2.fromOffset(14, 74), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = win }, {
		K.new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	body = K.new("ScrollingFrame", { Size = UDim2.new(1, -214, 1, -110), Position = UDim2.fromOffset(196, 56), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = win }, {
		K.new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	status = K.text({ Size = UDim2.new(1, -214, 0, 34), Position = UDim2.new(0, 196, 1, -44), Text = "", TextSize = 15, Font = K.BODY, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Parent = win })
end

local function buildOpenButton()
	openButton = K.button({ Name = "AdminButton", AnchorPoint = Vector2.new(0, 1), Size = UDim2.fromOffset(54, 54), Position = UDim2.new(0, 12, 1, -12), Text = "🛠", TextSize = 28,
		Visible = player:GetAttribute("IsAdmin") == true, Parent = UI.Root }, C(200, 160, 255), C(110, 60, 200))
	openButton.MouseButton1Click:Connect(function() AdminPanel.Toggle() end)
	player:GetAttributeChangedSignal("IsAdmin"):Connect(function()
		openButton.Visible = player:GetAttribute("IsAdmin") == true
	end)
end

function AdminPanel.Init(deps, adminRF)
	UI, Sound, remote = deps.UI, deps.Sound, adminRF
	K = UI.Kit
	buildWindow()
	buildOpenButton()
end

return AdminPanel
