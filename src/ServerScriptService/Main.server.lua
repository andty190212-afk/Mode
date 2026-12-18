-- Main: точка входа сервера. Связывает гору, камни, игроков, магазин, события и финал.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local Modules = ServerScriptService:WaitForChild("Modules")
local PD = require(Modules:WaitForChild("PlayerData"))
local Mountain = require(Modules:WaitForChild("Mountain"))
local Loot = require(Modules:WaitForChild("Loot"))
local World = require(Modules:WaitForChild("World"))
local Events = require(Modules:WaitForChild("Events"))
local Conveyor = require(Modules:WaitForChild("Conveyor"))
local Robots = require(Modules:WaitForChild("Robots"))
local Pebbles = require(Modules:WaitForChild("Pebbles"))
local Monetization = require(Modules:WaitForChild("Monetization"))
local Admin = require(Modules:WaitForChild("Admin"))
local Quests = require(Modules:WaitForChild("Quests"))
local Chests = require(Modules:WaitForChild("Chests"))
local MC = Config.Mountain

----------------------------------------------------------------------
-- Remotes
----------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function R(class, name)
	local r = Instance.new(class)
	r.Name = name
	r.Parent = remotes
	return r
end
local DigRE = R("RemoteEvent", "Dig")
local NotifyRE = R("RemoteEvent", "Notify")
local FXRE = R("RemoteEvent", "FX")
local SwingRE = R("RemoteEvent", "Swing")
local CollectedRE = R("RemoteEvent", "Collected")
local PetFetchRE = R("RemoteEvent", "PetFetch")
local SoldRE = R("RemoteEvent", "Sold")
local BuyRF = R("RemoteFunction", "Buy")
local RebirthRF = R("RemoteFunction", "Rebirth")
local GiftRF = R("RemoteFunction", "Gift")
local BuildRF = R("RemoteFunction", "Build")
local ConveyorRE = R("RemoteEvent", "Conveyor")
local RobotRE = R("RemoteEvent", "Robot")
local RobuxRF = R("RemoteFunction", "Robux")
local AdminRF = R("RemoteFunction", "Admin")
remotes.Parent = ReplicatedStorage

local function notify(player, kind, ...) NotifyRE:FireClient(player, kind, ...) end
local function announce(text, color) NotifyRE:FireAllClients("announce", text, color or Color3.fromRGB(255, 220, 80)) end

----------------------------------------------------------------------
-- Продажа
----------------------------------------------------------------------
local contrib = {}
local attrDirty = false

local function checkShield()
	if Mountain.Shield and Mountain.Phase == "Mining" and Mountain.MoveProgress() >= 1 then
		Mountain.SetShield(false)
		announce("❤ ЩИТ СЕРДЦА ПАЛ! Гора перенесена — пробейтесь к ядру и разбейте Сердце!", Color3.fromRGB(255, 90, 120))
		FXRE:FireAllClients("shieldDown", Mountain.HeartPos)
	end
end

-- камни дошли до переработчика (руками, автопродажей или по конвейеру)
local function deliver(player, stones, value, mult)
	local coins = math.floor(value * PD.Multiplier(player) * (mult or 1))
	PD.AddCoins(player, coins)
	if Mountain.Phase == "Mining" then
		Mountain.Delivered += stones
		contrib[player] = (contrib[player] or 0) + stones
		checkShield()
	end
	attrDirty = true
	return coins
end

local function sell(player, remote)
	local s = PD.Get(player)
	if not s or s.BagCount <= 0 then return end
	local stones, value = PD.EmptyBag(player)
	local coins = deliver(player, stones, value, 1)
	SoldRE:FireAllClients(player.UserId, stones, coins, remote == true)
	Quests.Add(player, "sells", 1)
end

local function conveyorDeliver(player, stones, value, mult)
	local coins = deliver(player, stones, value, mult)
	ConveyorRE:FireAllClients("sold", player.UserId, stones, coins)
	Quests.Add(player, "belt", stones)
end

local lastFull = {}
local function onFull(player)
	if PD.HasPass(player, "AutoSell") then
		sell(player, true)
		return
	end
	if os.clock() - (lastFull[player] or 0) > 2.5 then
		lastFull[player] = os.clock()
		notify(player, "full")
	end
end

Loot.Init(PD, CollectedRE, PetFetchRE, onFull)

----------------------------------------------------------------------
-- Руды, артефакты, Сердце
----------------------------------------------------------------------
-- tier: уровень инструмента (у роботов — эквивалент). Твёрдую руду слабым не расколоть.
local clangT = {}
local function nodeName(model)
	local chest = model:GetAttribute("Chest")
	if chest then return Config.Chests[chest] and Config.Chests[chest].Name or "Сундук" end
	return model:GetAttribute("Ore") or model:GetAttribute("Name") or "?"
end
local function damageNode(player, model, dmg, hitPos, tier, silent)
	if not model.Parent then return false end
	local oreName = model:GetAttribute("Ore")
	local need = model:GetAttribute("MinTier") or (oreName and Config.Ores[oreName] and Config.Ores[oreName].MinTier) or 1
	if (tier or 1) < need then
		if silent then return false end -- роботы и задевание по площади: молча
		FXRE:FireAllClients("nodeclang", model, hitPos or model:GetPivot().Position, player.UserId)
		if os.clock() - (clangT[player] or 0) > 1.2 then
			clangT[player] = os.clock()
			notify(player, "tooHard", nodeName(model), need)
		end
		return false
	end
	-- жука ловят только прямым ударом (не роботы и не задевание по площади)
	if silent and model:GetAttribute("Critter") then return false end
	local maxHp = model:GetAttribute("MaxHP") or 1
	local hp = (model:GetAttribute("HP") or 1) - dmg
	local pos = model:GetPivot().Position
	if hp > 0 then
		model:SetAttribute("HP", hp)
		FXRE:FireAllClients("nodehit", model, hitPos or pos, hp / maxHp, player.UserId)
		return false
	end
	local chest = model:GetAttribute("Chest")
	local critter = model:GetAttribute("Critter")
	if chest then
		model:Destroy()
		Chests.Open(player, chest, pos)
		return true
	elseif critter then
		model:Destroy()
		FXRE:FireAllClients("beetleBreak", pos, player.UserId)
		-- 60% сразу, 40% — золотые самородки, которые высыпаются из жука
		local reward = math.floor(PD.ProgressBase(player) * 0.35)
		PD.AddCoins(player, math.floor(reward * 0.6))
		local gold = Config.Ores["Золото"]
		local each = reward * 0.4 / 6
		for _ = 1, 6 do
			if not Loot.Spawn(pos, Vector3.new(0, 1, 0), 1, each, nil, { gem = "Золото", color = gold.Color, material = gold.Material, pieces = 1, size = 1 }) then
				Loot.Direct(player, pos, 1, each, nil, "Золото")
			end
		end
		notify(player, "beetle", reward)
		announce("🪲 " .. player.DisplayName .. " поймал(а) Золотого жука! +" .. Config.Format(reward) .. " 🪙", Color3.fromRGB(255, 210, 60))
		return true
	end
	FXRE:FireAllClients("nodebreak", model, pos, player.UserId)
	local ore = model:GetAttribute("Ore")
	local art = model:GetAttribute("Artifact")
	local artName = model:GetAttribute("Name")
	model:Destroy()
	local wv = PD.WorldValue()
	if ore then
		Quests.Add(player, "ores", 1)
		local def = Config.Ores[ore]
		for _ = 1, def.Gems do
			local ok = Loot.Spawn(pos, Vector3.zero, 1, def.Value * wv, nil, { gem = ore, color = def.Color, material = def.Material, pieces = 1, size = 1 })
			if not ok then Loot.Direct(player, pos, 1, def.Value * wv, nil, ore) end
		end
		notify(player, "ore", ore, def.Gems * def.Value * wv)
		if def.Announce then announce("💎 " .. player.DisplayName .. " нашёл(ла) " .. ore .. "!", def.Color) end
	elseif art then
		local s = PD.Get(player)
		local have = string.find("," .. s.Collection .. ",", "," .. art .. ",", 1, true) ~= nil
		local reward = Config.ArtifactReward * Mountain.Number * PD.Multiplier(player)
		if not have then
			s.Collection = (s.Collection == "") and art or (s.Collection .. "," .. art)
		else
			reward *= 0.3
		end
		PD.AddCoins(player, reward)
		player:SetAttribute("Collection", s.Collection)
		notify(player, "artifact", art, math.floor(reward), not have)
		announce("🎁 " .. player.DisplayName .. " откопал(а): " .. tostring(artName) .. "!", Color3.fromRGB(255, 230, 150))
		if not have and PD.CollectionCount(s) >= #Config.Artifacts then
			announce("🏆 " .. player.DisplayName .. " собрал(а) ВСЮ коллекцию находок! +25% к монетам навсегда!", Color3.fromRGB(255, 200, 60))
			PD.Refresh(player)
		end
	end
	return true
end

local finale -- forward

local function hitHeart(player, dmg, pos)
	if Mountain.Shield then
		FXRE:FireAllClients("shield", pos)
		notify(player, "shield", Mountain.MoveProgress())
		return
	end
	Mountain.HeartHP = math.max(Mountain.HeartHP - dmg, 0)
	contrib[player] = (contrib[player] or 0) + dmg * 0.1
	Quests.Add(player, "heart", dmg)
	FXRE:FireAllClients("heartHit", pos, Mountain.HeartHP / Mountain.HeartMaxHP, player.UserId)
	attrDirty = true
	if Mountain.HeartHP <= 0 then task.spawn(finale) end
end

----------------------------------------------------------------------
-- Копание
----------------------------------------------------------------------
local lastDig, combo, comboT = {}, {}, {}
local eventCredit = {} -- player -> номер события, за которое уже засчитано участие

DigRE.OnServerEvent:Connect(function(player, target, hitPos)
	local s = PD.Get(player)
	if not s or Mountain.Phase ~= "Mining" then return end
	if typeof(hitPos) ~= "Vector3" or typeof(target) ~= "Instance" then return end
	local tool = Config.Tools[s.ToolTier]
	local now = os.clock()
	if now - (lastDig[player] or 0) < tool.Cooldown * 0.8 then return end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp or (hrp.Position - hitPos).Magnitude > tool.Range + 8 then return end

	local kind, obj
	if target == workspace.Terrain then
		if not Mountain.InDigZone(hitPos) then return end
		kind = "terrain"
	elseif target:IsDescendantOf(Mountain.Folders.WeakPoints) then
		kind, obj = "weak", target:FindFirstAncestorOfClass("Model")
	elseif target:IsDescendantOf(Mountain.Folders.Ores) then
		obj = target
		while obj and obj.Parent ~= Mountain.Folders.Ores do obj = obj.Parent end
		kind = "node"
	elseif Mountain.Heart and target:IsDescendantOf(Mountain.Heart) then
		kind = "heart"
	else
		return
	end
	if obj and (obj:GetPivot().Position - hitPos).Magnitude > 16 then return end
	lastDig[player] = now

	-- комбо
	if now - (comboT[player] or 0) <= Config.Combo.Window then combo[player] = (combo[player] or 0) + 1 else combo[player] = 1 end
	comboT[player] = now
	local c = combo[player]
	if c > s.BestCombo then s.BestCombo = c end
	player:SetAttribute("Combo", c)
	local mult = 1 + math.min(c, Config.Combo.Max) * Config.Combo.BonusPerHit

	SwingRE:FireAllClients(player.UserId, s.ToolTier, hitPos)
	if Events.Active() and eventCredit[player] ~= Events.Id then
		eventCredit[player] = Events.Id
		Quests.Add(player, "events", 1)
	end

	local function apply()
		if Mountain.Phase ~= "Mining" or not PD.Get(player) then return end
		if kind == "terrain" or kind == "weak" then
			local radius, power = tool.DigRadius, tool.Power * mult
			if workspace:GetAttribute("PowerRush") then
				radius *= 1.35
				power *= 2
			end
			local crit = false
			if kind == "weak" and obj and obj.Parent then
				radius += 6
				power = power * 2.5 + 1
				obj:Destroy()
				crit = true
				notify(player, "crit")
				Quests.Add(player, "weak", 1)
			end
			local stones, value, mat = Mountain.Dig(hitPos, radius, power, player)
			local col = Loot.StoneLook(mat)
			FXRE:FireAllClients(crit and "crit" or "dig", hitPos, radius, col, player.UserId, s.ToolTier, stones, mat)
			if stones > 0 then
				value *= PD.WorldValue()
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				local push = root and (root.Position - hitPos) * Vector3.new(1, 0, 1) or Vector3.zero
				push = push.Magnitude > 0.1 and push.Unit or Vector3.zero
				if crit then stones *= 1.5 value *= 1.5 end
				Quests.Add(player, "stones", stones)
				if tool.Direct then
					Loot.Direct(player, hitPos, stones, value, mat)
				elseif not Loot.Spawn(hitPos + push * 1.5 + Vector3.new(0, 1, 0), push, stones, value, mat) then
					Loot.Direct(player, hitPos, stones, value, mat)
				end
			end
			if radius >= 5 then
				for _, m in ipairs(Mountain.NodesInRadius(hitPos, radius)) do
					damageNode(player, m, tool.NodeDamage * mult * 0.5, nil, s.ToolTier, true)
				end
			end
			attrDirty = true
		elseif kind == "node" then
			damageNode(player, obj, tool.NodeDamage * mult, hitPos, s.ToolTier)
		elseif kind == "heart" then
			hitHeart(player, tool.NodeDamage * mult, hitPos)
		end
	end
	if tool.Delay then task.delay(tool.Delay, apply) else apply() end
end)

----------------------------------------------------------------------
-- Финал: Сердце разбито → гора обрушается, на стройке вырастает новая
----------------------------------------------------------------------
finale = function()
	if Mountain.Phase ~= "Mining" then return end
	Mountain.Phase = "Finale"
	Mountain.UpdateAttributes()
	local n = Mountain.Number
	Pebbles.Clear()
	FXRE:FireAllClients("heartBreak", Mountain.HeartPos)
	if Mountain.Heart then Mountain.Heart:Destroy() Mountain.Heart = nil end
	announce("💥 СЕРДЦЕ РАЗБИТО! ГОРА №" .. n .. " ПЕРЕЕХАЛА!", Color3.fromRGB(255, 120, 160))

	local ranking = {}
	for p, v in pairs(contrib) do
		if p.Parent then table.insert(ranking, { p, v }) end
	end
	table.sort(ranking, function(a, b) return a[2] > b[2] end)
	local top = {}
	for i = 1, math.min(3, #ranking) do
		top[i] = { ranking[i][1].DisplayName, math.floor(ranking[i][2]), ranking[i][1].UserId }
	end
	local totalContrib = 0
	for _, e in ipairs(ranking) do totalContrib += e[2] end
	for _, plr in ipairs(Players:GetPlayers()) do
		local s = PD.Get(plr)
		if s then
			local share = totalContrib > 0 and (contrib[plr] or 0) / totalContrib or 0
			local base = Config.CompletionRewardFor(n)
			local reward = math.floor(base * (0.3 + 0.7 * share) * PD.Multiplier(plr))
			PD.AddCoins(plr, reward)
			s.Mountains += 1
			plr:SetAttribute("Mountains", s.Mountains)
			notify(plr, "reward", reward)
		end
	end
	FXRE:FireAllClients("podium", top, n, Mountain.Biome.Name)

	task.wait(1.5)
	Mountain.FinishSite()
	FXRE:FireAllClients("siteDone", MC.SiteCenter)
	Mountain.Collapse(function(y, r) FXRE:FireAllClients("collapse", y, r) end)
	task.wait(7)
	FXRE:FireAllClients("siteSink", MC.SiteCenter)
	Mountain.ClearSite(5)
	contrib = {}
	Loot.Clear()
	local nextBiome = Config.BiomeFor(n + 1)
	World.ApplyBiome(nextBiome)
	announce("🏔 Растёт гора №" .. (n + 1) .. ": " .. nextBiome.Name .. "!", Color3.fromRGB(140, 255, 160))
	Conveyor.ClearZone(Mountain.RadiusFor(n + 1))
	Mountain.Generate(function(t) FXRE:FireAllClients("growStep", t, MC.Center) end)
	Pebbles.Setup()
	Chests.Setup()
	attrDirty = true
end

----------------------------------------------------------------------
-- Магазин, перерождение, подарок
----------------------------------------------------------------------
BuyRF.OnServerInvoke = function(player, category, arg)
	local s = PD.Get(player)
	if not s then return false, "Нет данных" end
	local price, apply
	if category == "Tool" then
		local nxt = Config.Tools[s.ToolTier + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.ToolTier += 1; PD.UpdateTool(player) end
	elseif category == "Bag" then
		local nxt = Config.Bags[s.BagTier + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.BagTier += 1 end
	elseif category == "Magnet" then
		local nxt = Config.Magnet[s.MagnetLevel + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.MagnetLevel += 1 end
	elseif category == "Speed" then
		if s.SpeedLevel >= Config.Speed.MaxLevel then return false, "Максимум!" end
		price = Config.SpeedPrice(s.SpeedLevel)
		apply = function() s.SpeedLevel += 1 end
	elseif category == "Helper" then
		local nxt = Config.Helpers[s.HelperTier + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.HelperTier += 1 end
	elseif category == "Robot" then
		local tier = tonumber(arg)
		local def = tier and Config.Robots[tier]
		if not def then return false, "?" end
		local ok, msg = Robots.CanBuy(player, tier)
		if not ok then return false, msg end
		price = def.Price
		apply = function() Robots.Add(player, tier) end
	elseif category == "Detector" then
		local nxt = Config.Detector[s.DetectorLevel + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.DetectorLevel += 1 end
	elseif category == "Scanner" then
		local nxt = Config.Scanner[s.ScannerLevel + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.ScannerLevel += 1 end
	elseif category == "BeltSpeed" then
		if s.BeltSpeed >= Config.Belt.MaxSpeedLevel then return false, "Максимум!" end
		price = Config.BeltSpeedPrice(s.BeltSpeed)
		apply = function() s.BeltSpeed += 1 end
	else
		return false, "?"
	end
	if s.Coins < price then return false, "Не хватает " .. Config.Format(price - s.Coins) .. " 🪙" end
	s.Coins -= price
	apply()
	PD.Refresh(player)
	if category == "BeltSpeed" then Conveyor.RefreshPaths(player) end
	return true, "Куплено!"
end

BuildRF.OnServerInvoke = function(player, action, kind, i, j, dir)
	local ok, res, msg = pcall(Conveyor.Handle, player, action, kind, i, j, dir)
	if not ok then
		warn("[Build]", res)
		return false, "Ошибка"
	end
	return res, msg
end

RebirthRF.OnServerInvoke = function(player)
	local s = PD.Get(player)
	if not s then return false, "Нет данных" end
	local cost = Config.RebirthCost(s.Rebirths)
	if s.Coins < cost then return false, "Нужно " .. Config.Format(cost) .. " 🪙" end
	s.Rebirths += 1
	s.Coins, s.ToolTier, s.BagTier, s.MagnetLevel, s.SpeedLevel, s.HelperTier, s.BagCount, s.BagValue = 0, 1, 1, 1, 0, 0, 0, 0
	-- роботы и скорость ленты сбрасываются; сами конвейеры, искатель, сканер и рекорды остаются
	s.Robots, s.BeltSpeed = "", 0
	Robots.Rebuild(player)
	Conveyor.RefreshPaths(player)
	PD.UpdateTool(player)
	PD.Refresh(player)
	announce("🔁 " .. player.DisplayName .. " переродился(лась)! Перерождений: " .. s.Rebirths, Color3.fromRGB(200, 150, 255))
	FXRE:FireAllClients("rebirth", player.UserId)
	return true, "Перерождение!"
end

GiftRF.OnServerInvoke = function(player)
	local s = PD.Get(player)
	if not s then return false, 0 end
	local now = os.time()
	if now < s.GiftAt then return false, s.GiftAt - now end
	local amount = math.floor((150 + Config.Tools[s.ToolTier].Price * 0.3 + Config.Bags[s.BagTier].Price * 0.1) * PD.Multiplier(player))
	s.GiftAt = now + Config.Gift.Interval
	PD.AddCoins(player, amount)
	player:SetAttribute("GiftAt", s.GiftAt)
	return true, amount
end

----------------------------------------------------------------------
-- Циклы
----------------------------------------------------------------------
-- зона переработчика
task.spawn(function()
	local zone = workspace:WaitForChild("DropZone")
	local lastSell = {}
	while true do
		task.wait(0.25)
		for _, player in ipairs(Players:GetPlayers()) do
			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if hrp then
				local rel = zone.CFrame:PointToObjectSpace(hrp.Position)
				if math.abs(rel.X) <= zone.Size.X / 2 + 1 and math.abs(rel.Z) <= zone.Size.Z / 2 + 1 and rel.Y < 9 and rel.Y > -2 then
					if os.clock() - (lastSell[player] or 0) > 0.6 then
						lastSell[player] = os.clock()
						sell(player, false)
					end
				end
			end
		end
	end
end)

-- атрибуты горы и рост стройки
task.spawn(function()
	while true do
		task.wait(0.5)
		if attrDirty then
			attrDirty = false
			Mountain.UpdateAttributes()
		end
	end
end)
task.spawn(function()
	while true do
		task.wait(2)
		if Mountain.Phase == "Mining" then
			local ok, err = pcall(Mountain.UpdateSite)
			if not ok then warn("[Site]", err) end
		end
	end
end)

-- слабые места
task.spawn(function()
	while true do
		task.wait(MC.WeakPointEvery)
		pcall(Mountain.SpawnWeakPoint)
	end
end)

-- пульс Сердца (отбрасывает тех, кто рядом)
task.spawn(function()
	while true do
		task.wait(Config.Heart.PulseEvery)
		if Mountain.Phase == "Mining" and not Mountain.Shield and Mountain.Heart then
			FXRE:FireAllClients("heartPulse", Mountain.HeartPos, Config.Heart.PulseRadius)
		end
	end
end)

-- конвейеры, роботы, камешек
Conveyor.Init({ PD = PD, Mountain = Mountain, deliver = conveyorDeliver, remote = ConveyorRE, notify = notify })
Robots.Init({ PD = PD, Mountain = Mountain, Loot = Loot, Conveyor = Conveyor, damageNode = damageNode, remote = RobotRE })
Pebbles.Init({
	PD = PD, Mountain = Mountain, FX = FXRE, notify = notify, announce = announce,
	onFake = function(player) Quests.Add(player, "fakes", 1) end,
	onDelivered = function(player)
		if Mountain.Phase ~= "Mining" then return end
		local boost = Mountain.MoveGoalStones() * Config.Pebble.ProgressBoost
		Mountain.Delivered += boost
		contrib[player] = (contrib[player] or 0) + boost * 0.5
		checkShield()
		attrDirty = true
	end,
})
Mountain.OnDig = Pebbles.OnDig

-- донат
Monetization.Init({
	PD = PD, Robots = Robots, Mountain = Mountain, Loot = Loot, Events = Events, Pebbles = Pebbles,
	damageNode = damageNode, updateTitle = Pebbles.UpdateTitle, notify = notify, announce = announce, FX = FXRE,
})
RobuxRF.OnServerInvoke = function(player, action, kind, key)
	if action == "prompt" and type(kind) == "string" and type(key) == "string" then
		return Monetization.Prompt(player, kind, key)
	elseif action == "preview" then
		return Monetization.Preview(player)
	end
	return false, "?"
end

-- задания дня и сундуки
Quests.Init({ PD = PD, notify = notify, announce = announce })
Chests.Init({ PD = PD, Mountain = Mountain, Pebbles = Pebbles, Quests = Quests, FX = FXRE, notify = notify, announce = announce })

PD.Init(function(player, char)
	Loot.SetCharacterGroup(char)
	Pebbles.OnCharacter(player, char)
end, function(player)
	Conveyor.Restore(player)
	Robots.Rebuild(player)
	Quests.Ensure(player)
end, function(player)
	Pebbles.RemovePlayer(player)
	Conveyor.RemovePlayer(player)
	Robots.RemovePlayer(player)
end)

-- админ-панель
Admin.Init({
	PD = PD, Robots = Robots, Mountain = Mountain, Events = Events, Pebbles = Pebbles, Monetization = Monetization, Conveyor = Conveyor,
	Quests = Quests, Chests = Chests, checkShield = checkShield, finale = function() finale() end, notify = notify, announce = announce, FX = FXRE,
})
AdminRF.OnServerInvoke = function(player, action, target, arg)
	if type(action) ~= "string" then return false, "?" end
	return Admin.Handle(player, action, target, arg)
end

-- события
Events.Init({ Mountain = Mountain, Loot = Loot, FX = FXRE, announce = announce, placeOre = Mountain.PlaceOre, Chests = Chests })
task.spawn(function()
	while true do
		task.wait(Config.Events.Interval)
		if Mountain.Phase == "Mining" then Events.RunRandom() end
	end
end)

-- день и ночь (ночь идёт быстрее)
task.spawn(function()
	local step = 0.1
	while true do
		task.wait(step)
		local t = Lighting.ClockTime
		local rate = (t > 19.5 or t < 5.5) and 2.2 or 1
		Lighting.ClockTime = (t + 24 * step / Config.DayLengthSeconds * rate) % 24
	end
end)

Players.PlayerRemoving:Connect(function(p)
	lastDig[p], combo[p], comboT[p], lastFull[p] = nil, nil, nil, nil
	clangT[p], eventCredit[p] = nil, nil
end)

----------------------------------------------------------------------
-- Старт
----------------------------------------------------------------------
workspace:SetAttribute("EventMultiplier", 1)
World.Build()
Pebbles.BuildHall()
Pebbles.RefreshBoards()
World.ApplyBiome(Config.BiomeFor(1))
Mountain.Generate(function(t) FXRE:FireAllClients("growStep", t, MC.Center) end)
Pebbles.Setup()
Chests.Setup()
attrDirty = true
print("[MoveTheMountain] Гора готова. Вокселей:", math.floor(Mountain.TotalVoxels))
