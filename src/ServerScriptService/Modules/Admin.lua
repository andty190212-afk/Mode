-- Admin: серверная часть админ-панели. Права проверяются ТОЛЬКО здесь:
-- клиент лишь показывает кнопку, если у игрока атрибут IsAdmin.
-- Админы: владелец места (или владелец/заместитель группы), UserId из Config.Admins и все в Studio.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Admin = {}
local deps -- { PD, Robots, Mountain, Events, Pebbles, Monetization, Conveyor, checkShield, finale, notify, announce, FX }
local cache = {}

function Admin.IsAdmin(player)
	if cache[player] ~= nil then return cache[player] end
	local ok = false
	if RunService:IsStudio() then ok = true end
	for _, id in ipairs(Config.Admins or {}) do
		if id == player.UserId then ok = true end
	end
	if not ok then
		-- владелец места: сам игрок или высокий ранг в группе-владельце
		local got, ctype, cid = pcall(function() return game.CreatorType, game.CreatorId end)
		if got and ctype == Enum.CreatorType.User and cid == player.UserId then ok = true end
		if got and not ok and ctype == Enum.CreatorType.Group and cid ~= 0 then
			local s, rank = pcall(function() return player:GetRankInGroup(cid) end)
			if s and rank >= (Config.AdminGroupRank or 254) then ok = true end
		end
	end
	cache[player] = ok
	return ok
end

-- «me», UserId или начало ника
local function findTarget(admin, target)
	if target == nil or target == "" or target == "me" then return admin end
	local id = tonumber(target)
	if id then return Players:GetPlayerByUserId(id) end
	local low = string.lower(tostring(target))
	for _, p in ipairs(Players:GetPlayers()) do
		if string.sub(string.lower(p.Name), 1, #low) == low or string.sub(string.lower(p.DisplayName), 1, #low) == low then return p end
	end
	return nil
end

local function num(v, lo, hi, def)
	local n = tonumber(v)
	if not n or n ~= n then return def end
	return math.clamp(n, lo, hi)
end

local function teleport(player, pos)
	local char = player.Character
	if char and char.PrimaryPart then char:PivotTo(CFrame.new(pos + Vector3.new(0, 4, 0))) end
end

local ACTIONS = {}

ACTIONS.coins = function(admin, t, amount)
	amount = num(amount, -1e18, 1e18, 0)
	deps.PD.AddCoins(t, amount)
	return "Монеты " .. (amount >= 0 and "+" or "") .. Config.Format(amount) .. " → " .. t.DisplayName
end

ACTIONS.maxTools = function(admin, t)
	local s = deps.PD.Get(t)
	s.ToolTier = #Config.Tools
	deps.PD.UpdateTool(t)
	deps.PD.Refresh(t)
	return "Лучший инструмент → " .. t.DisplayName
end

ACTIONS.nextTool = function(admin, t)
	local s = deps.PD.Get(t)
	s.ToolTier = math.min(s.ToolTier + 1, #Config.Tools)
	deps.PD.UpdateTool(t)
	deps.PD.Refresh(t)
	return "Инструмент: " .. Config.Tools[s.ToolTier].Name
end

ACTIONS.maxAll = function(admin, t)
	local s = deps.PD.Get(t)
	s.ToolTier, s.BagTier, s.MagnetLevel = #Config.Tools, #Config.Bags, #Config.Magnet
	s.SpeedLevel, s.HelperTier = Config.Speed.MaxLevel, #Config.Helpers
	s.DetectorLevel, s.ScannerLevel, s.BeltSpeed = #Config.Detector, #Config.Scanner, Config.Belt.MaxSpeedLevel
	deps.PD.UpdateTool(t)
	deps.PD.Refresh(t)
	deps.Conveyor.RefreshPaths(t)
	return "Всё улучшено до максимума → " .. t.DisplayName
end

ACTIONS.robot = function(admin, t, tier)
	tier = math.floor(num(tier, 1, #Config.Robots, 1))
	local ok, msg = deps.Robots.CanBuy(t, tier)
	if not ok then return msg end
	deps.Robots.Add(t, tier)
	return "Робот " .. Config.Robots[tier].Name .. " → " .. t.DisplayName
end

ACTIONS.clearRobots = function(admin, t)
	deps.PD.Get(t).Robots = ""
	t:SetAttribute("Robots", "")
	deps.Robots.Rebuild(t)
	return "Роботы убраны"
end

ACTIONS.rebirths = function(admin, t, n)
	local s = deps.PD.Get(t)
	s.Rebirths = math.floor(num(n, 0, 1000, s.Rebirths + 1))
	deps.PD.Refresh(t)
	return "Перерождений: " .. s.Rebirths
end

ACTIONS.event = function(admin, t, key)
	if deps.Mountain.Phase ~= "Mining" then return "Сейчас нет горы (финал)" end
	if key == "random" then
		task.spawn(deps.Events.RunRandom)
		return "Случайное событие запущено"
	end
	return deps.Events.Run(key) and ("Событие запущено: " .. tostring(key)) or "Нет такого события"
end

ACTIONS.dropShield = function()
	local M = deps.Mountain
	if M.Phase ~= "Mining" then return "Сейчас нет горы" end
	M.Delivered = math.max(M.Delivered, M.MoveGoalStones())
	deps.checkShield()
	return "Щит снят — бей Сердце"
end

ACTIONS.finishMountain = function()
	local M = deps.Mountain
	if M.Phase ~= "Mining" then return "Сейчас нет горы" end
	M.Delivered = math.max(M.Delivered, M.MoveGoalStones())
	deps.checkShield()
	M.HeartHP = 0
	task.spawn(deps.finale)
	return "Гора сдвинута — финал!"
end

ACTIONS.questsDone = function(admin, t)
	deps.Quests.Complete(t)
	return "Задания дня выполнены: " .. t.DisplayName
end
ACTIONS.questsNew = function(admin, t)
	deps.Quests.Reroll(t)
	return "Новые задания: " .. t.DisplayName
end
-- сундук прямо перед админом (на земле), уровень 1..4
ACTIONS.chest = function(admin, t, tier)
	if deps.Mountain.Phase ~= "Mining" then return "Сейчас нет горы" end
	local hrp = admin.Character and admin.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return "Нет персонажа" end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local front = hrp.Position + hrp.CFrame.LookVector * 7
	local res = workspace:Raycast(front + Vector3.new(0, 12, 0), Vector3.new(0, -60, 0), params)
	if not res then return "Нет земли перед тобой" end
	local _, def = deps.Chests.PlaceSurface(res.Position, res.Normal, tonumber(tier))
	return "Сундук: " .. def.Name
end

ACTIONS.showPebble = function(admin)
	local hidden, pickups = deps.Pebbles.Debug()
	for _, h in ipairs(hidden) do
		if h.real then
			deps.FX:FireClient(admin, "pebbleHint", h.pos, 60)
			return "Камешек отмечен (спрятан)"
		end
	end
	for p, info in pairs(pickups) do
		if info.real and p.Parent then
			deps.FX:FireClient(admin, "pebbleHint", p.Position, 60)
			return "Камешек отмечен (лежит на земле)"
		end
	end
	return "Камешка сейчас нет (несут или уже сдан)"
end

ACTIONS.tpPebble = function(admin)
	local hidden = deps.Pebbles.Debug()
	for _, h in ipairs(hidden) do
		if h.real then
			teleport(admin, h.pos + Vector3.new(0, 6, 0))
			return "Телепорт к камешку"
		end
	end
	return "Камешек не спрятан"
end

ACTIONS.tpHall = function(admin) teleport(admin, Config.Pebble.HallPos + Vector3.new(0, 0, 12)) return "Зал славы" end
ACTIONS.tpMountain = function(admin) teleport(admin, Config.Mountain.ProcessorPos + Vector3.new(0, 0, -30)) return "К горе" end
ACTIONS.tpTo = function(admin, t)
	local hrp = t.Character and t.Character:FindFirstChild("HumanoidRootPart")
	if not hrp or t == admin then return "Нельзя" end
	teleport(admin, hrp.Position + Vector3.new(3, 0, 0))
	return "Телепорт к " .. t.DisplayName
end
ACTIONS.bring = function(admin, t)
	local hrp = admin.Character and admin.Character:FindFirstChild("HumanoidRootPart")
	if not hrp or t == admin then return "Нельзя" end
	teleport(t, hrp.Position + Vector3.new(3, 0, 0))
	return t.DisplayName .. " перенесён к тебе"
end

ACTIONS.pass = function(admin, t, key)
	if Config.GamePasses[key] == nil then return "Нет такого пропуска" end
	local on = not deps.PD.HasPass(t, key)
	deps.PD.SetPass(t, key, on)
	if key == "VIP" then deps.Pebbles.UpdateTitle(t) end
	return "Пропуск " .. key .. (on and " ВКЛ" or " ВЫКЛ") .. " (до перезахода)"
end

ACTIONS.product = function(admin, t, key)
	local def = Config.ProductByKey(key)
	if not def then return "Нет такого товара" end
	deps.Monetization.Grant(t, def)
	return "Выдано: " .. def.Name .. " → " .. t.DisplayName
end

ACTIONS.announce = function(admin, t, text)
	text = string.sub(tostring(text or ""), 1, 140)
	if text == "" then return "Пустой текст" end
	deps.announce("📢 " .. text, Color3.fromRGB(255, 235, 150))
	return "Объявлено"
end

ACTIONS.resetPlayer = function(admin, t)
	deps.Conveyor.RemovePlayer(t)
	deps.PD.Reset(t)
	deps.Robots.Rebuild(t)
	deps.Pebbles.UpdateTitle(t)
	deps.PD.Save(t)
	deps.notify(t, "announceLocal", "🛠 Администратор сбросил твой прогресс")
	return "Прогресс " .. t.DisplayName .. " сброшен"
end

ACTIONS.kick = function(admin, t)
	if t == admin then return "Себя кикать нельзя" end
	t:Kick("Тебя отключил администратор")
	return "Кикнут"
end

ACTIONS.save = function(admin, t)
	return deps.PD.Save(t) and "Сохранено ✔" or "Не сохранилось (DataStore недоступен?)"
end

-- для обновления панели: игроки и события
local function info()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local s = deps.PD.Get(p)
		table.insert(list, { id = p.UserId, name = p.DisplayName, coins = s and s.Coins or 0, tool = s and s.ToolTier or 1 })
	end
	return { players = list, events = deps.Events.List(), store = deps.PD.StoreReady, mountain = deps.Mountain.Number, phase = deps.Mountain.Phase }
end

function Admin.Handle(player, action, target, arg)
	if not Admin.IsAdmin(player) then
		warn("[Админ] отказ: " .. player.Name .. " пытался " .. tostring(action))
		return false, "Нет прав"
	end
	if action == "info" then return true, info() end
	local f = ACTIONS[action]
	if not f then return false, "Неизвестная команда" end
	local t = findTarget(player, target)
	if not t or not deps.PD.Get(t) then return false, "Игрок не найден" end
	local ok, res = pcall(f, player, t, arg)
	if not ok then
		warn("[Админ] " .. tostring(action) .. ": " .. tostring(res))
		return false, "Ошибка: " .. tostring(res)
	end
	print("[Админ] " .. player.Name .. " → " .. action .. " " .. t.Name .. " " .. tostring(arg) .. " : " .. tostring(res))
	return true, res
end

function Admin.Init(d)
	deps = d
	local function mark(p)
		task.spawn(function()
			if Admin.IsAdmin(p) then p:SetAttribute("IsAdmin", true) end
		end)
	end
	Players.PlayerAdded:Connect(mark)
	for _, p in ipairs(Players:GetPlayers()) do mark(p) end
	Players.PlayerRemoving:Connect(function(p) cache[p] = nil end)
end

return Admin
