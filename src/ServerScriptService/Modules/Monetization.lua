-- Monetization: Developer Products (ProcessReceipt), пропуски, буст x2.
-- Каждая покупка выдаётся ровно один раз: номер чека пишется в сохранение игрока ДО ответа Roblox «выдано».
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Monetization = {}
local deps -- { PD, Robots, Mountain, Loot, Events, Pebbles, damageNode, updateTitle, notify, announce, FX }

local MAX_RECEIPTS = 40

local function hasReceipt(s, id)
	return string.find("," .. s.Receipts .. ",", "," .. id .. ",", 1, true) ~= nil
end

local function addReceipt(s, id)
	local list = {}
	for r in string.gmatch(s.Receipts, "[^,]+") do table.insert(list, r) end
	table.insert(list, id)
	while #list > MAX_RECEIPTS do table.remove(list, 1) end
	s.Receipts = table.concat(list, ",")
end

-- «база прогресса» для паков монет: награда за текущую гору или следующий инструмент — что больше
function Monetization.CoinBase(player)
	return deps.PD.ProgressBase(player)
end

function Monetization.CoinPack(player, def)
	return math.floor(Monetization.CoinBase(player) * def.Mult)
end

-- точка на склоне со стороны игрока
local function slopePointToward(pos)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local c = Config.Mountain.Center
	local flat = Vector3.new(pos.X - c.X, 0, pos.Z - c.Z)
	local dir = flat.Magnitude > 1 and flat.Unit or Vector3.new(0, 0, 1)
	local R = deps.Mountain.R or Config.Mountain.BaseRadius
	for _, h in ipairs({ 0.25, 0.15, 0.4, 0.05 }) do
		local origin = c + dir * (R + 40) + Vector3.new(0, (deps.Mountain.H or 60) * h, 0)
		local res = workspace:Raycast(origin, -dir * (R + 40), params)
		if res and deps.Mountain.InDigZone(res.Position) then return res.Position, res.Normal end
	end
	return deps.Events and deps.Events.SurfacePoint()
end

-- выдача товара; возвращает true, если выдано
local GRANT = {}

GRANT.coins = function(player, def)
	local amount = Monetization.CoinPack(player, def)
	deps.PD.AddCoins(player, amount)
	deps.notify(player, "reward", amount)
	deps.notify(player, "announceLocal", def.Icon .. " " .. def.Name .. ": +" .. Config.Format(amount) .. " 🪙  Спасибо за поддержку!")
	return true
end

GRANT.boost = function(player, def)
	local s = deps.PD.Get(player)
	s.BoostUntil = math.max(s.BoostUntil or 0, os.time()) + def.Minutes * 60
	deps.PD.Refresh(player)
	deps.notify(player, "announceLocal", "⚡ x2 монеты! Действует ещё " .. math.ceil((s.BoostUntil - os.time()) / 60) .. " мин")
	return true
end

GRANT.robot = function(player, def)
	local rdef = Config.Robots[def.Tier]
	if deps.Robots.CanBuy(player, def.Tier) then
		deps.Robots.Add(player, def.Tier)
		deps.notify(player, "announceLocal", rdef.Icon .. " " .. rdef.Name .. " уже копает для тебя!")
	else
		deps.PD.AddCoins(player, rdef.Price)
		deps.notify(player, "reward", rdef.Price)
		deps.notify(player, "announceLocal", "🤖 Флот полон сильными роботами — вместо Бур-бота +" .. Config.Format(rdef.Price) .. " 🪙")
	end
	return true
end

GRANT.nuke = function(player, def)
	local M = deps.Mountain
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local p, n
	if M.Phase == "Mining" then p, n = slopePointToward(hrp and hrp.Position or Config.Mountain.SpawnPos) end
	if not p then
		-- горы сейчас нет (финал/рост) — монетами, чтобы покупка не сгорела
		local amount = Monetization.CoinPack(player, { Mult = 0.6 })
		deps.PD.AddCoins(player, amount)
		deps.notify(player, "reward", amount)
		deps.notify(player, "announceLocal", "💥 Гора ещё растёт — вместо взрыва +" .. Config.Format(amount) .. " 🪙")
		return true
	end
	n = n or Vector3.new(0, 1, 0)
	deps.announce("💥 " .. player.DisplayName .. " подорвал(а) гору МЕГА-ДИНАМИТОМ! Собирайте камни!", Color3.fromRGB(255, 160, 70))
	deps.FX:FireAllClients("meteor", p + Vector3.new(0, 140, 0), p, 1.2)
	task.delay(1.2, function()
		if M.Phase ~= "Mining" then return end
		local stones, value, mat = M.Dig(p, def.Radius, 3, player)
		value *= deps.PD.WorldValue()
		deps.FX:FireAllClients("explosion", p, def.Radius + 6)
		-- половина — покупателю сразу, половина разлетается по склону для всех
		if stones > 0 then
			deps.Loot.Direct(player, p, stones * 0.5, value * 0.5, mat)
			local left = stones * 0.5
			for _ = 1, 8 do
				local dir = (n + Vector3.new(math.random() - 0.5, 0.3, math.random() - 0.5)).Unit
				if not deps.Loot.Spawn(p + n * 3, dir * 2, left / 8, value * 0.5 / 8, mat, { pieces = 3 }) then
					deps.Loot.Direct(player, p, left / 8, value * 0.5 / 8, mat)
				end
			end
		end
		for _, m in ipairs(M.NodesInRadius(p, def.Radius)) do
			deps.damageNode(player, m, 999999, p, #Config.Tools, true)
		end
	end)
	return true
end

GRANT.pebble = function(player, def)
	local hidden = deps.Pebbles.Debug()
	local target
	for _, h in ipairs(hidden) do
		if h.real then target = h.pos end
	end
	if not target then
		local _, pickups = deps.Pebbles.Debug()
		for p, info in pairs(pickups) do
			if info.real and p.Parent then target = p.Position end
		end
	end
	if not target then
		local amount = Monetization.CoinPack(player, { Mult = 0.6 })
		deps.PD.AddCoins(player, amount)
		deps.notify(player, "reward", amount)
		deps.notify(player, "announceLocal", "📍 Камешек сейчас не спрятан — вместо метки +" .. Config.Format(amount) .. " 🪙")
		return true
	end
	deps.FX:FireClient(player, "pebbleHint", target, def.Seconds)
	deps.notify(player, "announceLocal", "📍 Камешек отмечен золотым лучом на " .. def.Seconds .. " секунд. Беги!")
	return true
end

local function productById(id)
	for _, p in ipairs(Config.Products) do
		if p.Id ~= 0 and p.Id == id then return p end
	end
	return nil
end

-- общая выдача: и для настоящих покупок, и для админ-панели (receiptId = nil)
function Monetization.Grant(player, def)
	local f = GRANT[def.Kind]
	if not f then return false end
	local ok, res = pcall(f, player, def)
	if not ok then warn("[Донат] выдача " .. def.Key .. ": " .. tostring(res)) end
	return ok and res
end

local function processReceipt(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local s = deps.PD.Get(player)
	-- данные ещё грузятся или не загрузились — Roblox повторит позже
	if not s or deps.PD.LoadFailed(player) then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local rid = tostring(info.PurchaseId)
	if hasReceipt(s, rid) then return Enum.ProductPurchaseDecision.PurchaseGranted end
	local def = productById(info.ProductId)
	if not def then
		warn("[Донат] неизвестный продукт " .. tostring(info.ProductId) .. " — добавь его ID в Config.Products")
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not Monetization.Grant(player, def) then return Enum.ProductPurchaseDecision.NotProcessedYet end
	addReceipt(s, rid)
	s.RobuxSpent += info.CurrencySpent or 0
	if deps.PD.Save(player) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	-- не записалось: чек остаётся в памяти (повтор в этой сессии не выдаст дважды), Roblox спросит ещё раз
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- клиент просит купить: проверяем, что товар настроен, и показываем окно Roblox
function Monetization.Prompt(player, kind, key)
	if kind == "pass" then
		local id = Config.GamePasses[key]
		if not id or id == 0 then return false, "Скоро! Этот пропуск ещё не создан" end
		if deps.PD.HasPass(player, key) then return false, "Уже куплено ✔" end
		MarketplaceService:PromptGamePassPurchase(player, id)
		return true, ""
	elseif kind == "product" then
		local def = Config.ProductByKey(key)
		if not def then return false, "?" end
		if def.Id == 0 then return false, "Скоро! Этот товар ещё не создан" end
		MarketplaceService:PromptProductPurchase(player, def.Id)
		return true, ""
	end
	return false, "?"
end

-- сколько монет даст каждый пак именно этому игроку (для витрины)
function Monetization.Preview(player)
	local out = {}
	for _, def in ipairs(Config.Products) do
		if def.Kind == "coins" then out[def.Key] = Monetization.CoinPack(player, def) end
	end
	return out
end

function Monetization.Init(d)
	deps = d
	MarketplaceService.ProcessReceipt = processReceipt
	deps.PD.OnPassBought = function(player, key)
		local info
		for _, p in ipairs(Config.PassInfo) do
			if p.Key == key then info = p end
		end
		if key == "VIP" then deps.updateTitle(player) end
		deps.announce("🎉 " .. player.DisplayName .. " купил(а) «" .. (info and info.Name or key) .. "»! Спасибо за поддержку игры!", Color3.fromRGB(255, 215, 90))
	end
	-- буст закончился → обновить множитель у клиента
	task.spawn(function()
		local was = {}
		while true do
			task.wait(5)
			for _, p in ipairs(Players:GetPlayers()) do
				local on = deps.PD.BoostActive(p)
				if was[p] ~= nil and was[p] ~= on then
					deps.PD.Refresh(p)
					if not on then deps.notify(p, "announceLocal", "⚡ Буст x2 закончился") end
				end
				was[p] = on
			end
			for p in pairs(was) do
				if not p.Parent then was[p] = nil end
			end
		end
	end)
end

return Monetization
