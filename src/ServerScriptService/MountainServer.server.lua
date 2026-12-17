-- MountainServer: генерация горы, добыча, рюкзак, продажа, магазин, перерождения,
-- события, смена дня и ночи, сохранения.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

----------------------------------------------------------------------
-- Remotes
----------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage

local function newRemote(class, name)
	local r = Instance.new(class)
	r.Name = name
	r.Parent = remotes
	return r
end

local MineRE = newRemote("RemoteEvent", "Mine")
local NotifyRE = newRemote("RemoteEvent", "Notify")
local BrokenRE = newRemote("RemoteEvent", "ChunkBroken")
local BuyRF = newRemote("RemoteFunction", "Buy")
local RebirthRF = newRemote("RemoteFunction", "Rebirth")

----------------------------------------------------------------------
-- Данные игроков
----------------------------------------------------------------------
local store
pcall(function()
	store = DataStoreService:GetDataStore("MoveTheMountain_v1")
end)

local DEFAULT = {
	Coins = 0, ToolTier = 1, BagTier = 1, SpeedLevel = 0, HelperTier = 0,
	Rebirths = 0, TotalStones = 0, BagCount = 0, BagValue = 0, Mountains = 0,
}

local states = {} -- [player] = table
local passCache = {} -- [player] = {DoubleCoins=bool,...}
local lastHit = {}
local lastSell = {}

local function syncAttributes(player)
	local s = states[player]
	if not s then return end
	for k, v in pairs(s) do
		player:SetAttribute(k, v)
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls["Монеты"].Value = s.Coins
		ls["Перерождения"].Value = s.Rebirths
		ls["Камней"].Value = s.TotalStones
	end
end

local function hasPass(player, key)
	local c = passCache[player]
	return c and c[key] == true
end

local function capacity(player)
	local s = states[player]
	local cap = Config.Bags[s.BagTier].Capacity
	if hasPass(player, "DoubleBag") then cap *= 2 end
	return cap
end

local function coinMultiplier(player)
	local s = states[player]
	local m = 1 + s.Rebirths * Config.Rebirth.BonusPer
	m *= (workspace:GetAttribute("EventMultiplier") or 1)
	if hasPass(player, "DoubleCoins") then m *= 2 end
	return m
end

local function notify(player, kind, ...)
	NotifyRE:FireClient(player, kind, ...)
end

local function announce(text, color)
	NotifyRE:FireAllClients("announce", text, color or Color3.fromRGB(255, 220, 80))
end

----------------------------------------------------------------------
-- Визуал персонажа: инструмент в руке, рюкзак на спине, скорость
----------------------------------------------------------------------
local function weldTo(part, parentPart, c0)
	local w = Instance.new("Weld")
	w.Part0 = parentPart
	w.Part1 = part
	w.C0 = c0
	w.Parent = part
	return w
end

local function makeVisualPart(name, size, color, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function updateToolVisual(player)
	local char = player.Character
	if not char then return end
	local old = char:FindFirstChild("MineTool")
	if old then old:Destroy() end
	local tool = Config.Tools[states[player].ToolTier]
	local v = tool.Visual
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	if not v or not hand then return end

	local model = Instance.new("Model")
	model.Name = "MineTool"
	local handle = makeVisualPart("Handle", Vector3.new(0.3, v.Len, 0.3), v.Handle, Enum.Material.Wood, model)
	local handOffset = (hand.Name == "RightHand") and -0.15 or -1
	weldTo(handle, hand, CFrame.new(0, handOffset, -0.2) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, v.Len / 2 - 0.4, 0))
	local head = makeVisualPart("Head", v.HeadSize, v.Head, v.HeadMat, model)
	if v.Ball then head.Shape = Enum.PartType.Ball end
	weldTo(head, handle, CFrame.new(0, v.Len / 2 + v.HeadSize.Y / 2, 0))
	if v.HeadMat == Enum.Material.Neon then
		local light = Instance.new("PointLight")
		light.Color = v.Head
		light.Range = 8
		light.Brightness = 1.5
		light.Parent = head
	end
	model.Parent = char
end

local function updateBagVisual(player)
	local char = player.Character
	if not char then return end
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not torso then return end
	local s = states[player]
	local bagCfg = Config.Bags[s.BagTier]
	local bag = char:FindFirstChild("BagVisual")
	if not bag or bag:GetAttribute("Tier") ~= s.BagTier then
		if bag then bag:Destroy() end
		bag = Instance.new("Model")
		bag.Name = "BagVisual"
		bag:SetAttribute("Tier", s.BagTier)
		local body = makeVisualPart("Body", bagCfg.Size, bagCfg.Color, Enum.Material.Fabric, bag)
		weldTo(body, torso, CFrame.new(0, 0, torso.Size.Z / 2 + bagCfg.Size.Z / 2))
		local fill = makeVisualPart("Fill", Vector3.new(bagCfg.Size.X * 0.85, 0.2, bagCfg.Size.Z * 0.85), Color3.fromRGB(125, 120, 112), Enum.Material.Pebble, bag)
		weldTo(fill, body, CFrame.new(0, bagCfg.Size.Y / 2, 0))
		bag.Parent = char
	end
	-- Камни «вылезают» из рюкзака по мере заполнения
	local ratio = math.clamp(s.BagCount / capacity(player), 0, 1)
	local body = bag:FindFirstChild("Body")
	local fill = bag:FindFirstChild("Fill")
	if body and fill then
		local h = 0.2 + ratio * bagCfg.Size.Y * 0.9
		fill.Size = Vector3.new(bagCfg.Size.X * 0.85, h, bagCfg.Size.Z * 0.85)
		local w = fill:FindFirstChildOfClass("Weld")
		if w then w.C0 = CFrame.new(0, bagCfg.Size.Y / 2 + h / 2 - 0.3, 0) end
		fill.Color = ratio >= 1 and Color3.fromRGB(200, 70, 60) or Color3.fromRGB(125, 120, 112)
	end
end

local function updateSpeed(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local s = states[player]
	local base = Config.Speed.Base + s.SpeedLevel * Config.Speed.PerLevel
	local ratio = math.clamp(s.BagCount / capacity(player), 0, 1)
	hum.WalkSpeed = base * (1 - Config.Speed.FullBagSlowdown * ratio)
end

local function refreshPlayer(player)
	if not states[player] then return end
	player:SetAttribute("Capacity", capacity(player))
	syncAttributes(player)
	updateBagVisual(player)
	updateSpeed(player)
end

----------------------------------------------------------------------
-- Рюкзак
----------------------------------------------------------------------
local function addToBag(player, stones, value)
	local s = states[player]
	local space = capacity(player) - s.BagCount
	if space <= 0 then return 0, 0 end
	local take = math.min(space, stones)
	local takeValue = value * (take / stones)
	s.BagCount += take
	s.BagValue += takeValue
	s.TotalStones += take
	return take, takeValue
end

local function sell(player)
	local s = states[player]
	if not s or s.BagCount <= 0 then return end
	local coins = math.floor(s.BagValue * coinMultiplier(player))
	local count = s.BagCount
	s.Coins += coins
	s.BagCount = 0
	s.BagValue = 0
	refreshPlayer(player)
	notify(player, "sold", coins, count)
end

----------------------------------------------------------------------
-- ГОРА
----------------------------------------------------------------------
local mountainFolder = Instance.new("Folder")
mountainFolder.Name = "Mountain"
mountainFolder.Parent = workspace

local totalChunks, chunksLeft = 0, 0
local generating = false
local mountainNumber = 0
local glowBudget = 0

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
overlap.FilterDescendantsInstances = { mountainFolder }

local function jitterColor(c, amount)
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(v * (1 + (math.random() - 0.5) * amount), 0, 1))
end

local function decorateOre(p, ore)
	if ore.Sparkle then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(ore.Color)
		pe.LightEmission = 1
		pe.Rate = 2
		pe.Lifetime = NumberRange.new(0.6, 1.2)
		pe.Speed = NumberRange.new(0.5, 1)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0) })
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Parent = p
	end
	if ore.Glow and glowBudget < 40 then
		glowBudget += 1
		local l = Instance.new("PointLight")
		l.Color = ore.Color
		l.Range = 10
		l.Brightness = 2
		l.Shadows = false
		l.Parent = p
	end
end

local function setChunk(p, layer, ore)
	p.Material = ore and ore.Material or layer.Material
	p.Color = jitterColor(ore and ore.Color or layer.Color, 0.12)
	if ore and ore.Material == Enum.Material.Glass then p.Transparency = 0.15 end
	p:SetAttribute("HP", layer.HP)
	p:SetAttribute("MaxHP", layer.HP)
	p:SetAttribute("Stones", layer.Stones)
	p:SetAttribute("Value", layer.Value * (ore and ore.Mult or 1))
	p:SetAttribute("Layer", layer.Name)
	p:SetAttribute("Ore", ore and ore.Name or nil)
	if ore then decorateOre(p, ore) end
end

local function makeChunk(cf, size)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = true
	return p
end

local function pickOre(depth)
	for i = #Config.Ores, 1, -1 do
		local ore = Config.Ores[i]
		if depth >= ore.MinDepth and math.random() < ore.Chance then
			return ore
		end
	end
	return nil
end

local function generateMountain()
	generating = true
	mountainNumber += 1
	glowBudget = 0
	mountainFolder:ClearAllChildren()
	local M = Config.Mountain
	local CELL = M.CellSize
	local R0 = math.min(M.BaseRadius + (mountainNumber - 1) * M.GrowthPerMountain, M.MaxRadius)
	local H = M.Height + math.floor((R0 - M.BaseRadius) * 1.2)
	local seed = math.random() * 1000

	local function radiusAt(y, x, z)
		local yr = y / H
		local n = math.noise(x * 0.17 + seed, y * 0.17, z * 0.17 - seed) * 0.25
		return R0 * (1 - yr) ^ 0.9 * (1 + n) + 0.5
	end
	local function inside(x, y, z)
		if y < 0 or y >= H then return false end
		return math.sqrt(x * x + z * z) <= radiusAt(y, x, z)
	end

	local L = Config.Layers
	local count = 0
	totalChunks, chunksLeft = 0, 0
	workspace:SetAttribute("MountainNumber", mountainNumber)
	for y = 0, H - 1 do
		for x = -R0 - 2, R0 + 2 do
			for z = -R0 - 2, R0 + 2 do
				if inside(x, y, z) then
					local r = radiusAt(y, x, z)
					local d = math.sqrt(x * x + z * z)
					local depth = math.clamp((r - d) / (R0 * 0.55), 0, 1)
					local surface = (r - d) < 1.2 or not inside(x, y + 1, z)
					local layer
					if surface then
						layer = (y / H > 0.68) and L.Snow or L.Grass
					elseif depth < 0.12 then layer = L.Ground
					elseif depth < 0.30 then layer = L.Rock
					elseif depth < 0.55 then layer = L.Granite
					elseif depth < 0.80 then layer = L.Basalt
					else layer = L.Core end
					local ore = (not surface) and pickOre(depth) or nil
					local pos = M.Center + Vector3.new(x * CELL, y * CELL + CELL / 2, z * CELL)
					local p = makeChunk(CFrame.new(pos), Vector3.one * CELL)
					setChunk(p, layer, ore)
					p.Parent = mountainFolder
					totalChunks += 1
					count += 1
					if count % 300 == 0 then task.wait() end
				end
			end
		end
	end
	chunksLeft = totalChunks
	workspace:SetAttribute("MountainLeft", 1)
	generating = false
end

local function onMountainCleared()
	if generating then return end
	generating = true
	announce("🏔 ГОРА №" .. mountainNumber .. " СРЫТА! Всем бонус! Новая гора растёт...", Color3.fromRGB(120, 255, 140))
	for _, plr in ipairs(Players:GetPlayers()) do
		local s = states[plr]
		if s then
			local bonus = math.floor(Config.Mountain.CompletionBonus * mountainNumber * coinMultiplier(plr))
			s.Coins += bonus
			s.Mountains += 1
			refreshPlayer(plr)
			notify(plr, "sold", bonus, 0)
		end
	end
	task.wait(4)
	task.spawn(generateMountain)
end

local function breakChunk(chunk, byPlayer)
	BrokenRE:FireAllClients(chunk.Position, chunk.Color, chunk:GetAttribute("Ore"), byPlayer and byPlayer.UserId or 0, chunk.Size.X)
	chunk:Destroy()
	chunksLeft -= 1
	workspace:SetAttribute("MountainLeft", math.max(chunksLeft, 0) / math.max(totalChunks, 1))
	if not generating and chunksLeft / math.max(totalChunks, 1) <= Config.Mountain.RegenAt then
		task.spawn(onMountainCleared)
	end
end

----------------------------------------------------------------------
-- Добыча
----------------------------------------------------------------------
MineRE.OnServerEvent:Connect(function(player, chunk)
	local s = states[player]
	if not s or generating then return end
	if typeof(chunk) ~= "Instance" or not chunk:IsA("BasePart") or chunk.Parent ~= mountainFolder then return end
	local tool = Config.Tools[s.ToolTier]
	local now = os.clock()
	if now - (lastHit[player] or 0) < tool.Cooldown * 0.8 then return end
	lastHit[player] = now

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	if (hrp.Position - chunk.Position).Magnitude > tool.Range + Config.Mountain.CellSize * 1.5 then return end

	if s.BagCount >= capacity(player) then
		if hasPass(player, "AutoSell") then
			sell(player)
		else
			notify(player, "full")
			return
		end
	end

	local targets
	if tool.Radius > 0 then
		targets = workspace:GetPartBoundsInRadius(chunk.Position, tool.Radius, overlap)
	else
		targets = { chunk }
	end

	local gotStones, gotValue, found = 0, 0, nil
	for _, c in ipairs(targets) do
		if c.Parent == mountainFolder then
			local hp = (c:GetAttribute("HP") or 1) - tool.Damage
			if hp <= 0 then
				local stones = c:GetAttribute("Stones") or 1
				local value = stones * (c:GetAttribute("Value") or 1)
				local t, v = addToBag(player, stones, value)
				gotStones += t
				gotValue += v
				local ore = c:GetAttribute("Ore")
				if ore then
					found = ore
					for _, o in ipairs(Config.Ores) do
						if o.Name == ore and o.Announce then
							announce("💎 " .. player.DisplayName .. " нашёл(ла) " .. ore .. "!", o.Color)
						end
					end
				end
				breakChunk(c, player)
				if s.BagCount >= capacity(player) then break end
			else
				c:SetAttribute("HP", hp)
			end
		end
	end

	if gotStones > 0 then
		notify(player, "gain", gotStones, gotValue, found)
		refreshPlayer(player)
	end
end)

----------------------------------------------------------------------
-- Зона сдачи (переработчик)
----------------------------------------------------------------------
local function setupDropZone()
	local zone = workspace:WaitForChild(Config.DropZoneName)
	zone.Touched:Connect(function(hit)
		local char = hit:FindFirstAncestorOfClass("Model")
		local player = char and Players:GetPlayerFromCharacter(char)
		if not player then return end
		local now = os.clock()
		if now - (lastSell[player] or 0) < 0.8 then return end
		lastSell[player] = now
		sell(player)
	end)
	-- Подстраховка: если игрок просто стоит в зоне — тоже сдаём
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in ipairs(Players:GetPlayers()) do
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local rel = zone.CFrame:PointToObjectSpace(hrp.Position)
					if math.abs(rel.X) <= zone.Size.X / 2 + 1 and math.abs(rel.Z) <= zone.Size.Z / 2 + 1 and rel.Y < 8 and rel.Y > -2 then
						if os.clock() - (lastSell[player] or 0) >= 0.8 then
							lastSell[player] = os.clock()
							sell(player)
						end
					end
				end
			end
		end
	end)

	-- Красота: столб искр, свет, надпись
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 140, 40))
	pe.LightEmission = 1
	pe.Rate = 25
	pe.Lifetime = NumberRange.new(1.5, 2.5)
	pe.Speed = NumberRange.new(4, 8)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(15, 15)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	pe.Parent = zone
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 90)
	light.Range = 24
	light.Brightness = 2
	light.Parent = zone

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(320, 80)
	bb.StudsOffset = Vector3.new(0, 10, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 250
	bb.Parent = zone
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "⬇ ПЕРЕРАБОТЧИК ⬇\nсдавай камни сюда"
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 225, 120)
	t.TextStrokeTransparency = 0.2
	t.Parent = bb
end

----------------------------------------------------------------------
-- Магазин
----------------------------------------------------------------------
BuyRF.OnServerInvoke = function(player, category)
	local s = states[player]
	if not s then return false, "Нет данных" end
	local price, apply
	if category == "Tool" then
		local nxt = Config.Tools[s.ToolTier + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.ToolTier += 1; updateToolVisual(player) end
	elseif category == "Bag" then
		local nxt = Config.Bags[s.BagTier + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.BagTier += 1 end
	elseif category == "Speed" then
		if s.SpeedLevel >= Config.Speed.MaxLevel then return false, "Максимум!" end
		price = Config.SpeedPrice(s.SpeedLevel)
		apply = function() s.SpeedLevel += 1 end
	elseif category == "Helper" then
		local nxt = Config.Helpers[s.HelperTier + 1]
		if not nxt then return false, "Максимум!" end
		price = nxt.Price
		apply = function() s.HelperTier += 1 end
	else
		return false, "?"
	end
	if s.Coins < price then return false, "Не хватает монет" end
	s.Coins -= price
	apply()
	refreshPlayer(player)
	return true, "Куплено!"
end

RebirthRF.OnServerInvoke = function(player)
	local s = states[player]
	if not s then return false, "Нет данных" end
	local cost = Config.RebirthCost(s.Rebirths)
	if s.Coins < cost then return false, "Нужно " .. Config.Format(cost) .. " монет" end
	s.Rebirths += 1
	s.Coins = 0
	s.ToolTier = 1
	s.BagTier = 1
	s.SpeedLevel = 0
	s.HelperTier = 0
	s.BagCount = 0
	s.BagValue = 0
	updateToolVisual(player)
	refreshPlayer(player)
	announce("🔁 " .. player.DisplayName .. " переродился(лась)! Перерождений: " .. s.Rebirths, Color3.fromRGB(200, 140, 255))
	return true, "Перерождение!"
end

----------------------------------------------------------------------
-- Вход / выход
----------------------------------------------------------------------
local function loadData(player)
	local data
	if store then
		local ok, res = pcall(function()
			return store:GetAsync("p_" .. player.UserId)
		end)
		if ok then data = res end
	end
	local s = table.clone(DEFAULT)
	if type(data) == "table" then
		for k, v in pairs(data) do
			if DEFAULT[k] ~= nil and type(v) == "number" then s[k] = v end
		end
	end
	s.ToolTier = math.clamp(s.ToolTier, 1, #Config.Tools)
	s.BagTier = math.clamp(s.BagTier, 1, #Config.Bags)
	s.HelperTier = math.clamp(s.HelperTier, 0, #Config.Helpers)
	return s
end

local function saveData(player)
	local s = states[player]
	if not s or not store then return end
	pcall(function()
		store:SetAsync("p_" .. player.UserId, s)
	end)
end

local function checkPasses(player)
	local cache = {}
	for key, id in pairs(Config.GamePasses) do
		if id and id ~= 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
			end)
			cache[key] = ok and owns or false
		end
	end
	passCache[player] = cache
end

Players.PlayerAdded:Connect(function(player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	for _, n in ipairs({ "Монеты", "Перерождения", "Камней" }) do
		local v = Instance.new("NumberValue")
		v.Name = n
		v.Parent = ls
	end
	ls.Parent = player

	states[player] = loadData(player)
	checkPasses(player)
	player:SetAttribute("Capacity", capacity(player))
	syncAttributes(player)

	local function onChar(char)
		char:WaitForChild("Humanoid")
		char:WaitForChild("HumanoidRootPart")
		task.wait(0.2)
		updateToolVisual(player)
		refreshPlayer(player)
	end
	player.CharacterAdded:Connect(onChar)
	if player.Character then task.spawn(onChar, player.Character) end
end)

Players.PlayerRemoving:Connect(function(player)
	saveData(player)
	states[player] = nil
	passCache[player] = nil
	lastHit[player] = nil
	lastSell[player] = nil
end)

game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do saveData(p) end
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, _, purchased)
	if purchased then checkPasses(player); refreshPlayer(player) end
end)

-- Автосохранение
task.spawn(function()
	while true do
		task.wait(90)
		for _, p in ipairs(Players:GetPlayers()) do saveData(p) end
	end
end)

----------------------------------------------------------------------
-- Носильщики (авто-сбор)
----------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(1)
		for player, s in pairs(states) do
			if s.HelperTier > 0 then
				local h = Config.Helpers[s.HelperTier]
				local before = s.BagCount
				addToBag(player, h.PerSec, h.PerSec * h.StoneValue)
				if s.BagCount ~= before then refreshPlayer(player) end
				if s.BagCount >= capacity(player) and hasPass(player, "AutoSell") then sell(player) end
			end
		end
	end
end)

----------------------------------------------------------------------
-- События на горе
----------------------------------------------------------------------
local function randomChunks(n)
	local all = mountainFolder:GetChildren()
	local out = {}
	for _ = 1, math.min(n, #all) do
		local c = all[math.random(1, #all)]
		if c and not c:GetAttribute("Ore") then table.insert(out, c) end
	end
	return out
end

local function spawnBoulder(pos, size, props)
	local b = makeChunk(CFrame.new(pos), Vector3.one * size)
	b.Shape = Enum.PartType.Ball
	b.Anchored = false
	b.Material = props.Material
	b.Color = jitterColor(props.Color, 0.1)
	b:SetAttribute("HP", props.HP)
	b:SetAttribute("MaxHP", props.HP)
	b:SetAttribute("Stones", props.Stones)
	b:SetAttribute("Value", props.Value)
	b:SetAttribute("Layer", props.Name)
	b:SetAttribute("Ore", props.Ore)
	b.Parent = mountainFolder
	totalChunks += 1
	chunksLeft += 1
	task.delay(6, function()
		if b.Parent then b.Anchored = true end
	end)
	return b
end

local EVENTS = {
	function() -- Золотая жила
		announce("✨ ЗОЛОТАЯ ЖИЛА! Часть горы превратилась в золото!", Color3.fromRGB(255, 210, 60))
		local gold
		for _, o in ipairs(Config.Ores) do if o.Name == "Золото" then gold = o end end
		for _, c in ipairs(randomChunks(40)) do
			local hp = c:GetAttribute("MaxHP") or 5
			c.Material = gold.Material
			c.Color = jitterColor(gold.Color, 0.1)
			c:SetAttribute("Ore", gold.Name)
			c:SetAttribute("Value", (c:GetAttribute("Value") or 1) * gold.Mult)
			c:SetAttribute("HP", hp)
			decorateOre(c, gold)
		end
	end,
	function() -- Камнепад
		announce("⚠ КАМНЕПАД! Ловите валуны — они ценные!", Color3.fromRGB(255, 140, 80))
		local R = Config.Mountain.BaseRadius * Config.Mountain.CellSize
		for _ = 1, 18 do
			local a = math.random() * math.pi * 2
			local d = R * (0.4 + math.random() * 0.6)
			spawnBoulder(Vector3.new(math.cos(a) * d, 110 + math.random() * 30, math.sin(a) * d), 4 + math.random() * 4,
				{ Name = "Валун", Material = Enum.Material.Rock, Color = Color3.fromRGB(130, 125, 118), HP = 12, Stones = 6, Value = 4 })
			task.wait(0.25)
		end
	end,
	function() -- Двойные монеты
		announce("💰 ДВОЙНЫЕ МОНЕТЫ на " .. Config.Events.DoubleCoinsTime .. " секунд!", Color3.fromRGB(120, 255, 120))
		workspace:SetAttribute("EventMultiplier", 2)
		task.delay(Config.Events.DoubleCoinsTime, function()
			workspace:SetAttribute("EventMultiplier", 1)
			announce("Двойные монеты закончились", Color3.fromRGB(200, 200, 200))
		end)
	end,
	function() -- Метеорит
		announce("☄ МЕТЕОРИТ падает у подножия! Кто первый разобьёт — богач!", Color3.fromRGB(190, 120, 255))
		local a = math.random() * math.pi * 2
		local d = (Config.Mountain.BaseRadius + 6) * Config.Mountain.CellSize
		local m = spawnBoulder(Vector3.new(math.cos(a) * d, 160, math.sin(a) * d), 9,
			{ Name = "Метеорит", Material = Enum.Material.CrackedLava, Color = Color3.fromRGB(160, 70, 255), HP = 400, Stones = 60, Value = 60, Ore = "Метеорит" })
		local fire = Instance.new("Fire")
		fire.Color = Color3.fromRGB(190, 110, 255)
		fire.SecondaryColor = Color3.fromRGB(80, 20, 160)
		fire.Size = 12
		fire.Parent = m
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(190, 110, 255)
		l.Range = 30
		l.Brightness = 3
		l.Parent = m
	end,
}

task.spawn(function()
	while true do
		task.wait(Config.Events.Interval)
		if not generating then
			local ok, err = pcall(EVENTS[math.random(1, #EVENTS)])
			if not ok then warn("Event error:", err) end
		end
	end
end)

----------------------------------------------------------------------
-- Смена дня и ночи
----------------------------------------------------------------------
task.spawn(function()
	local step = 0.1
	while true do
		task.wait(step)
		Lighting.ClockTime = (Lighting.ClockTime + 24 * step / Config.DayLengthSeconds) % 24
	end
end)

----------------------------------------------------------------------
-- Декор: деревья, валуны, тропа
----------------------------------------------------------------------
local function buildDecor()
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = workspace
	local rng = Random.new(42)
	local zone = workspace:FindFirstChild(Config.DropZoneName)
	local zonePos = zone and zone.Position or Vector3.new(0, 0, 150)
	local mountainR = (Config.Mountain.MaxRadius + 3) * Config.Mountain.CellSize

	-- тропа от горы к переработчику
	local dir = Vector3.new(zonePos.X, 0, zonePos.Z)
	local len = dir.Magnitude
	if len > 1 then
		local path = Instance.new("Part")
		path.Anchored = true
		path.Size = Vector3.new(14, 0.2, len)
		path.CFrame = CFrame.lookAt(dir / 2 + Vector3.new(0, 0.1, 0), dir + Vector3.new(0, 0.1, 0))
		path.Material = Enum.Material.Pebble
		path.Color = Color3.fromRGB(150, 135, 110)
		path.CanQuery = false
		path.Parent = folder
	end

	for _ = 1, 70 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(mountainR + 10, 330)
		local pos = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if (pos - Vector3.new(zonePos.X, 0, zonePos.Z)).Magnitude > 35 then
			local h = rng:NextNumber(10, 22)
			local trunk = Instance.new("Part")
			trunk.Anchored = true
			trunk.Size = Vector3.new(1.6, h, 1.6)
			trunk.CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0))
			trunk.Material = Enum.Material.Wood
			trunk.Color = Color3.fromRGB(95, 66, 42)
			trunk.Parent = folder
			for i = 1, 3 do
				local leaf = Instance.new("Part")
				leaf.Anchored = true
				leaf.Shape = Enum.PartType.Ball
				local s = rng:NextNumber(6, 10) - i
				leaf.Size = Vector3.one * s
				leaf.CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-1.5, 1.5), h - 1 + i * 2.2, rng:NextNumber(-1.5, 1.5)))
				leaf.Material = Enum.Material.LeafyGrass
				leaf.Color = Color3.fromHSV(rng:NextNumber(0.24, 0.32), 0.6, rng:NextNumber(0.45, 0.65))
				leaf.CanCollide = false
				leaf.Parent = folder
			end
		end
	end
	for _ = 1, 40 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(mountainR, 300)
		local s = rng:NextNumber(2, 6)
		local rock = Instance.new("Part")
		rock.Anchored = true
		rock.Size = Vector3.new(s * rng:NextNumber(0.8, 1.5), s * 0.7, s)
		rock.CFrame = CFrame.new(math.cos(a) * d, s * 0.25, math.sin(a) * d) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3))
		rock.Material = Enum.Material.Slate
		rock.Color = Color3.fromRGB(110, 108, 104)
		rock.Parent = folder
	end
end

----------------------------------------------------------------------
-- Старт
----------------------------------------------------------------------
workspace:SetAttribute("EventMultiplier", 1)
task.spawn(setupDropZone)
task.spawn(buildDecor)
generateMountain()
print("[MoveTheMountain] Гора готова: " .. totalChunks .. " блоков")
