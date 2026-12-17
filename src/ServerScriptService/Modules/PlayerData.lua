-- PlayerData: состояние, сохранения, экономика, рюкзак, внешний вид (инструмент в руке, рюкзак на спине).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MB = require(ReplicatedStorage:WaitForChild("ModelBuilder"))

local PD = {}
local states = {}
local passes = {}
PD.States = states

local STORE_NAME = "MoveTheMountain_v2"
local store
local storeOk = pcall(function() store = DataStoreService:GetDataStore(STORE_NAME) end)
if not storeOk or not store then
	warn("[Сохранения] DataStore недоступен — прогресс НЕ сохраняется. В Studio: Game Settings → Security → "
		.. "Enable Studio Access to API Services (место должно быть опубликовано). На сервере Roblox работает само.")
end
PD.StoreReady = store ~= nil
local loadFailed = {} -- player -> true: загрузка не удалась, НЕ перезаписываем сохранение пустыми данными
local saving = {}     -- player -> true: идёт запись

local DEFAULT = {
	Coins = 0, ToolTier = 1, BagTier = 1, MagnetLevel = 1, SpeedLevel = 0, HelperTier = 0,
	Rebirths = 0, TotalStones = 0, BagCount = 0, BagValue = 0, Mountains = 0,
	Collection = "", GiftAt = 0, BestCombo = 0,
	Robots = "", DetectorLevel = 1, ScannerLevel = 1, BeltSpeed = 0, Layout = "", PebblesFound = 0, BestPebbleTime = 0,
	BoostUntil = 0, Receipts = "", RobuxSpent = 0,
	QuestDay = 0, Quests = "", QuestBonus = 0, ChestsOpened = 0,
}
local SAVED_STRINGS = { Collection = true, Robots = true, Layout = true, Receipts = true, Quests = true }
local NOT_REPLICATED = { Layout = true, Receipts = true }

function PD.Get(player) return states[player] end

function PD.HasPass(player, key)
	local c = passes[player]
	return c and c[key] == true
end

-- выдать/снять пропуск в текущей сессии (покупка в игре или админ-панель)
function PD.SetPass(player, key, on)
	passes[player] = passes[player] or {}
	passes[player][key] = on and true or nil
	player:SetAttribute("Pass_" .. key, on and true or nil)
	PD.Refresh(player)
end

function PD.RobotSlots(player)
	local n = Config.RobotSlots
	if PD.HasPass(player, "RobotSlot") then n += 1 end
	if PD.HasPass(player, "VIP") then n += 1 end
	return n
end

function PD.BoostActive(player)
	local s = states[player]
	return s ~= nil and (s.BoostUntil or 0) > os.time()
end

function PD.Capacity(player)
	local s = states[player]
	local cap = Config.Bags[s.BagTier].Capacity
	if PD.HasPass(player, "DoubleBag") then cap *= 2 end
	return cap
end

function PD.CollectionCount(s)
	local n = 0
	for _ in string.gmatch(s.Collection, "[^,]+") do n += 1 end
	return n
end

function PD.Multiplier(player)
	local s = states[player]
	local m = 1 + s.Rebirths * Config.Rebirth.BonusPer
	if PD.CollectionCount(s) >= #Config.Artifacts then m += Config.CollectionBonus end
	if PD.HasPass(player, "VIP") then m += Config.VIPBonus end
	m *= (workspace:GetAttribute("EventMultiplier") or 1)
	if PD.HasPass(player, "DoubleCoins") then m *= 2 end
	if (s.BoostUntil or 0) > os.time() then m *= 2 end
	return m
end

-- «база прогресса»: награда за текущую гору или цена следующего инструмента — что больше.
-- От неё считаются паки монет, сундуки и задания дня — так они полезны на любом этапе.
function PD.ProgressBase(player)
	local s = states[player]
	local n = math.max(workspace:GetAttribute("MountainNumber") or 1, 1)
	local base = Config.CompletionRewardFor(n)
	local nxt = s and Config.Tools[s.ToolTier + 1]
	if nxt then base = math.max(base, nxt.Price) end
	return base
end

function PD.WorldValue()
	return 1 + ((workspace:GetAttribute("MountainNumber") or 1) - 1) * 0.5
end

----------------------------------------------------------------------
-- Внешний вид
----------------------------------------------------------------------
local function torsoOf(char)
	return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
end

function PD.UpdateTool(player)
	local char = player.Character
	if not char then return end
	local old = char:FindFirstChild("MineTool")
	if old then old:Destroy() end
	local s = states[player]
	local specs = MB.ToolSpecs(s.ToolTier)
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	if not specs or not hand then return end
	local model, root = MB.Build(specs, false, "MineTool")
	local grip = (hand.Name == "RightHand") and CFrame.new(0, -0.25, 0) or CFrame.new(0, -1, 0)
	local w = Instance.new("Weld")
	w.Name = "GripWeld"
	w.Part0 = hand
	w.Part1 = root
	w.C0 = grip * CFrame.Angles(math.rad(20), 0, 0)
	w.Parent = root
	model:SetAttribute("Tier", s.ToolTier)
	model.Parent = char
end

function PD.UpdatePack(player)
	local char = player.Character
	if not char then return end
	local torso = torsoOf(char)
	if not torso then return end
	local s = states[player]
	local cfg = Config.Bags[s.BagTier]
	local pack = char:FindFirstChild("PackVisual")
	if cfg.Kind ~= "pack" then
		if pack then pack:Destroy() end
		return
	end
	if not pack or pack:GetAttribute("Tier") ~= s.BagTier then
		if pack then pack:Destroy() end
		local model, root = MB.Build(MB.PackSpecs(cfg, torso.Size.Z / 2), false, "PackVisual")
		local w = Instance.new("Weld")
		w.Part0 = torso
		w.Part1 = root
		w.C0 = CFrame.new(0, 0.1, torso.Size.Z / 2)
		w.Parent = root
		model:SetAttribute("Tier", s.BagTier)
		model.Parent = char
		pack = model
	end
	local ratio = math.clamp(s.BagCount / PD.Capacity(player), 0, 1)
	local show = math.ceil(ratio * 8)
	for _, p in ipairs(pack:GetChildren()) do
		local i = p:GetAttribute("Pile")
		if i then p.Transparency = (i <= show) and 0 or 1 end
	end
end

function PD.UpdateSpeed(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local s = states[player]
	local base = Config.Speed.Base + s.SpeedLevel * Config.Speed.PerLevel
	local ratio = math.clamp(s.BagCount / PD.Capacity(player), 0, 1)
	local speed = base * (1 - Config.Speed.FullBagSlowdown * ratio)
	if player:GetAttribute("CarryingPebble") then speed *= Config.Pebble.CarrySlow end
	hum.WalkSpeed = speed
end

function PD.Sync(player)
	local s = states[player]
	if not s then return end
	for k, v in pairs(s) do
		if not NOT_REPLICATED[k] then player:SetAttribute(k, v) end
	end
	player:SetAttribute("Capacity", PD.Capacity(player))
	player:SetAttribute("Multiplier", PD.Multiplier(player))
	player:SetAttribute("RobotSlots", PD.RobotSlots(player))
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls["Монеты"].Value = s.Coins
		ls["Перерождения"].Value = s.Rebirths
		ls["Камней"].Value = s.TotalStones
	end
end

function PD.Refresh(player)
	if not states[player] then return end
	PD.Sync(player)
	PD.UpdatePack(player)
	PD.UpdateSpeed(player)
end

-- лёгкое обновление для частых изменений рюкзака
local dirty = {}
function PD.MarkDirty(player) dirty[player] = true end
task.spawn(function()
	while true do
		task.wait(0.15)
		for player in pairs(dirty) do
			dirty[player] = nil
			if states[player] then
				local s = states[player]
				player:SetAttribute("BagCount", s.BagCount)
				player:SetAttribute("BagValue", s.BagValue)
				player:SetAttribute("TotalStones", s.TotalStones)
				PD.UpdatePack(player)
				PD.UpdateSpeed(player)
			end
		end
	end
end)

----------------------------------------------------------------------
-- Рюкзак и деньги
----------------------------------------------------------------------
function PD.Space(player)
	local s = states[player]
	return s and (PD.Capacity(player) - s.BagCount) or 0
end

function PD.AddToBag(player, stones, value)
	local s = states[player]
	if not s or stones <= 0 then return 0 end
	local space = PD.Capacity(player) - s.BagCount
	if space <= 0 then return 0 end
	local take = math.min(space, stones)
	s.BagCount += take
	s.BagValue += value * (take / stones)
	s.TotalStones += take
	PD.MarkDirty(player)
	return take
end

function PD.AddCoins(player, amount)
	local s = states[player]
	if not s then return end
	s.Coins += math.floor(amount)
	player:SetAttribute("Coins", s.Coins)
	local ls = player:FindFirstChild("leaderstats")
	if ls then ls["Монеты"].Value = s.Coins end
end

function PD.EmptyBag(player)
	local s = states[player]
	local stones, value = s.BagCount, s.BagValue
	s.BagCount, s.BagValue = 0, 0
	PD.Refresh(player)
	return stones, value
end

----------------------------------------------------------------------
-- Загрузка / сохранение
----------------------------------------------------------------------
local function load(player)
	local data
	if store then
		local loaded = false
		for attempt = 1, 5 do
			local ok, res = pcall(function() return store:GetAsync("p_" .. player.UserId) end)
			if ok then
				data, loaded = res, true
				break
			end
			warn("[Сохранения] загрузка " .. player.Name .. " не удалась (" .. attempt .. "/5): " .. tostring(res))
			task.wait(attempt * 1.5)
		end
		if not loaded then loadFailed[player] = true end
	end
	local s = table.clone(DEFAULT)
	if type(data) == "table" then
		for k, v in pairs(data) do
			if DEFAULT[k] ~= nil and (type(v) == "number" or (SAVED_STRINGS[k] and type(v) == "string")) then s[k] = v end
		end
	end
	s.ToolTier = math.clamp(s.ToolTier, 1, #Config.Tools)
	s.BagTier = math.clamp(s.BagTier, 1, #Config.Bags)
	s.MagnetLevel = math.clamp(s.MagnetLevel, 1, #Config.Magnet)
	s.HelperTier = math.clamp(s.HelperTier, 0, #Config.Helpers)
	s.DetectorLevel = math.clamp(s.DetectorLevel, 1, #Config.Detector)
	s.ScannerLevel = math.clamp(s.ScannerLevel, 1, #Config.Scanner)
	s.BeltSpeed = math.clamp(s.BeltSpeed, 0, Config.Belt.MaxSpeedLevel)
	return s
end

-- Запись через UpdateAsync с повторами. Возвращает true, если данные точно записаны.
function PD.Save(player)
	local s = states[player]
	if not s or not store then return false end
	if loadFailed[player] then return false end -- не затираем настоящее сохранение пустым
	while saving[player] do task.wait(0.2) end
	saving[player] = true
	local snapshot = table.clone(s)
	snapshot.SavedAt = os.time()
	local key = "p_" .. player.UserId
	local done = false
	for attempt = 1, 4 do
		local ok, err = pcall(function()
			store:UpdateAsync(key, function() return snapshot end)
		end)
		if ok then
			done = true
			break
		end
		warn("[Сохранения] запись " .. player.Name .. " не удалась (" .. attempt .. "/4): " .. tostring(err))
		task.wait(attempt * 1.5)
	end
	saving[player] = nil
	return done
end

function PD.LoadFailed(player) return loadFailed[player] == true end

-- админ: полный сброс прогресса (покупки за Robux — чеки и буст — сохраняются)
function PD.Reset(player)
	local old = states[player]
	if not old then return end
	local s = table.clone(DEFAULT)
	s.Receipts, s.RobuxSpent, s.BoostUntil = old.Receipts, old.RobuxSpent, old.BoostUntil
	states[player] = s
	PD.UpdateTool(player)
	PD.Refresh(player)
end

local function checkPasses(player)
	local c = passes[player] or {}
	for key, id in pairs(Config.GamePasses) do
		if id and id ~= 0 then
			local ok, owns = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id) end)
			if ok and owns then c[key] = true end
		end
	end
	passes[player] = c
	for key in pairs(Config.GamePasses) do
		player:SetAttribute("Pass_" .. key, c[key] == true or nil)
	end
end
PD.CheckPasses = checkPasses

-- onCharacter(player, char) — после каждого спавна; onJoin(player) — после загрузки данных;
-- onLeave(player) — перед сохранением при выходе
function PD.Init(onCharacter, onJoin, onLeave)
	local function onPlayer(player)
		local ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		for _, n in ipairs({ "Монеты", "Перерождения", "Камней" }) do
			local v = Instance.new("NumberValue")
			v.Name = n
			v.Parent = ls
		end
		ls.Parent = player
		states[player] = load(player)
		if not player.Parent then
			-- вышел, пока грузились данные
			states[player], loadFailed[player] = nil, nil
			return
		end
		checkPasses(player)
		PD.Sync(player)
		if loadFailed[player] then
			task.delay(4, function()
				local ok = pcall(function()
					game:GetService("ReplicatedStorage").Remotes.Notify:FireClient(player, "announceLocal",
						"⚠ Сервер сохранений Roblox не ответил. Прогресс этого захода не запишется — перезайди позже")
				end)
				if not ok then warn("[Сохранения] не удалось предупредить игрока") end
			end)
		end
		local function onChar(char)
			char:WaitForChild("Humanoid")
			char:WaitForChild("HumanoidRootPart")
			task.wait(0.3)
			PD.UpdateTool(player)
			PD.Refresh(player)
			if onCharacter then onCharacter(player, char) end
		end
		player.CharacterAdded:Connect(onChar)
		if player.Character then task.spawn(onChar, player.Character) end
		if onJoin then task.spawn(onJoin, player) end
	end
	Players.PlayerAdded:Connect(onPlayer)
	-- в Studio игрок иногда успевает зайти раньше, чем сервер подписался на PlayerAdded
	for _, p in ipairs(Players:GetPlayers()) do
		if not states[p] then task.spawn(onPlayer, p) end
	end
	Players.PlayerRemoving:Connect(function(player)
		if onLeave and states[player] then
			local ok, err = pcall(onLeave, player)
			if not ok then warn("[onLeave]", err) end
		end
		PD.Save(player)
		states[player] = nil
		passes[player] = nil
		dirty[player] = nil
		loadFailed[player] = nil
	end)
	-- сервер закрывается: сохраняем всех параллельно (у Roblox на это ~30 секунд)
	game:BindToClose(function()
		local left = 0
		for _, p in ipairs(Players:GetPlayers()) do
			left += 1
			task.spawn(function()
				pcall(PD.Save, p)
				left -= 1
			end)
		end
		local t0 = os.clock()
		while left > 0 and os.clock() - t0 < 25 do task.wait(0.1) end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
		if not bought or not states[player] then return end
		for key, id in pairs(Config.GamePasses) do
			if id ~= 0 and id == passId then
				PD.SetPass(player, key, true)
				if PD.OnPassBought then task.spawn(PD.OnPassBought, player, key) end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for _, p in ipairs(Players:GetPlayers()) do task.spawn(PD.Save, p) end
		end
	end)
end

return PD
