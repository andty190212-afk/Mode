-- Quests: задания дня. 3 штуки (лёгкое/среднее/сложное) из пула, новые в полночь UTC.
-- Строка s.Quests: "ключ,цель,прогресс,выполнено;…" — сохраняется и уходит клиенту атрибутом Quests.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Quests = {}
local deps -- { PD, notify, announce }
local QC = Config.Quests
local parsed = {} -- player -> { {key, goal, progress, done}, ... }
local dirty = {}

local function today() return math.floor(os.time() / 86400) end

local function poolDef(key)
	for _, d in ipairs(QC.Pool) do
		if d.Key == key then return d end
	end
	return nil
end

-- красиво округлить цель: 1234 → 1200
local function nice(n)
	if n < 20 then return math.max(1, math.floor(n + 0.5)) end
	local p = 10 ^ math.floor(math.log10(n) - 1)
	return math.floor(n / p + 0.5) * p
end

local function encode(list)
	local out = {}
	for _, q in ipairs(list) do
		table.insert(out, q.key .. "," .. q.goal .. "," .. math.floor(q.progress) .. "," .. (q.done and 1 or 0))
	end
	return table.concat(out, ";")
end

local function decode(str)
	local list = {}
	for entry in string.gmatch(str or "", "[^;]+") do
		local k, g, p, d = string.match(entry, "^(%a+),(%d+),(%d+),(%d)$")
		if k and poolDef(k) then
			table.insert(list, { key = k, goal = tonumber(g), progress = tonumber(p), done = d == "1" })
		end
	end
	return list
end

local function generate(player, s)
	local pool = table.clone(QC.Pool)
	local rng = Random.new(player.UserId * 7919 + today())
	local list = {}
	for i = 1, 3 do
		local idx = rng:NextInteger(1, #pool)
		local d = table.remove(pool, idx)
		local goal = d.Goal[i]
		if d.Scale then goal = nice(goal * (1 + 0.5 * (s.ToolTier - 1))) end
		table.insert(list, { key = d.Key, goal = goal, progress = 0, done = false })
	end
	s.QuestDay = today()
	s.QuestBonus = 0
	s.Quests = encode(list)
	return list
end

local function ensure(player)
	local s = deps.PD.Get(player)
	if not s then return nil end
	if s.QuestDay ~= today() or not parsed[player] then
		local list = (s.QuestDay == today()) and decode(s.Quests) or {}
		if #list ~= 3 then list = generate(player, s) end
		parsed[player] = list
		player:SetAttribute("Quests", s.Quests)
		player:SetAttribute("QuestBonus", s.QuestBonus)
	end
	return parsed[player], s
end

function Quests.Reward(player, i)
	return math.floor(deps.PD.ProgressBase(player) * QC.Reward[i])
end

-- прогресс по ключу (stones, sells, ores, fakes, belt, weak, chests, heart, events)
function Quests.Add(player, key, amount)
	local list, s = ensure(player)
	if not list then return end
	for i, q in ipairs(list) do
		if q.key == key and not q.done then
			q.progress = math.min(q.progress + (amount or 1), q.goal)
			dirty[player] = true
			if q.progress >= q.goal then
				q.done = true
				local reward = Quests.Reward(player, i)
				deps.PD.AddCoins(player, reward)
				local d = poolDef(q.key)
				deps.notify(player, "quest", d.Icon .. " " .. string.format(d.Text, Config.Format(q.goal)), reward)
			end
		end
	end
	if s.QuestBonus == 0 and list[1].done and list[2].done and list[3].done then
		s.QuestBonus = 1
		local bonus = math.floor(deps.PD.ProgressBase(player) * QC.AllBonus)
		deps.PD.AddCoins(player, bonus)
		deps.notify(player, "questAll", bonus)
		deps.announce("📜 " .. player.DisplayName .. " выполнил(а) все задания дня!", Color3.fromRGB(180, 255, 160))
		dirty[player] = true
	end
end

-- для админ-панели: выполнить все / новые задания
function Quests.Complete(player)
	local list = ensure(player)
	if not list then return end
	for _, q in ipairs(list) do
		if not q.done then Quests.Add(player, q.key, q.goal) end
	end
end

function Quests.Reroll(player)
	local s = deps.PD.Get(player)
	if not s then return end
	parsed[player] = generate(player, s)
	player:SetAttribute("Quests", s.Quests)
	player:SetAttribute("QuestBonus", s.QuestBonus)
end

function Quests.Init(d)
	deps = d
	Players.PlayerRemoving:Connect(function(p)
		parsed[p], dirty[p] = nil, nil
	end)
	-- запись прогресса в данные/атрибут не чаще 2 раз в секунду + смена дня
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(0.5)
			tick += 1
			for p in pairs(dirty) do
				dirty[p] = nil
				local s = deps.PD.Get(p)
				if s and parsed[p] then
					s.Quests = encode(parsed[p])
					p:SetAttribute("Quests", s.Quests)
					p:SetAttribute("QuestBonus", s.QuestBonus)
				end
			end
			if tick % 20 == 0 then
				for _, p in ipairs(Players:GetPlayers()) do ensure(p) end
			end
		end
	end)
end

Quests.Ensure = ensure
return Quests
