-- Pebbles: «Тот самый камешек». В каждой горе спрятан один настоящий камешек и пачка подделок.
-- Камнеискатель (сервер считает «тепло» для каждого игрока, координаты клиенту не уходят),
-- откапывание, подбор, переноска к пьедесталу, Зал славы с рекордами.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local PC = Config.Pebble
local MC = Config.Mountain
local C = Color3.fromRGB
local Pebbles = {}
local deps -- { PD, Mountain, FX(remote), notify, announce, onDelivered }

local folder = Instance.new("Folder")
folder.Name = "Pebbles"
folder.Parent = workspace

local hidden = {}  -- { pos, real }
local pickups = {} -- part -> { real }
local carrier, carried
Pebbles.StartTime = os.clock()

local countStore, timeStore
pcall(function() countStore = DataStoreService:GetOrderedDataStore("MTM_PebblesFound") end)
pcall(function() timeStore = DataStoreService:GetOrderedDataStore("MTM_PebbleTime") end)
local session = {} -- userId -> { name, count, best }
local nameCache = {}

local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }

local FAKES = { "frog", "confetti", "coins", "smoke", "duck" }

local function setState(state, who)
	workspace:SetAttribute("PebbleState", state)
	workspace:SetAttribute("PebbleCarrier", who or "")
end

----------------------------------------------------------------------
-- Зал славы
----------------------------------------------------------------------
local hall = {}
local function part(props, parent)
	local p = Instance.new(props.Class or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Class" then p[k] = v end
	end
	p.Parent = parent
	return p
end

local function boardGui(board, title, color)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 24
	sg.Parent = board
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0.18, 0)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = title
	t.Parent = sg
	local rows = {}
	for i = 1, 8 do
		local r = Instance.new("TextLabel")
		r.Size = UDim2.new(0.92, 0, 0.09, 0)
		r.Position = UDim2.new(0.04, 0, 0.2 + (i - 1) * 0.1, 0)
		r.BackgroundTransparency = i % 2 == 0 and 1 or 0.85
		r.BackgroundColor3 = C(255, 255, 255)
		r.Font = Enum.Font.GothamBold
		r.TextScaled = true
		r.TextXAlignment = Enum.TextXAlignment.Left
		r.TextColor3 = i == 1 and C(255, 215, 80) or (i == 2 and C(220, 225, 235) or (i == 3 and C(230, 160, 100) or C(235, 235, 245)))
		r.Text = ""
		r.Parent = sg
		rows[i] = r
	end
	return rows
end

function Pebbles.BuildHall()
	local P = PC.HallPos
	local m = Instance.new("Model")
	m.Name = "HallOfFame"
	-- площадь
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 40, 40), CFrame = CFrame.new(P + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Cobblestone, Color = C(150, 145, 140) }, m)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.1, 30, 30), CFrame = CFrame.new(P + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Marble, Color = C(225, 220, 210) }, m)
	-- пьедестал
	part({ Size = Vector3.new(7, 1.2, 7), CFrame = CFrame.new(P + Vector3.new(0, 1.2, 0)), Material = Enum.Material.Marble, Color = C(235, 232, 225) }, m)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(4.6, 4, 4), CFrame = CFrame.new(P + Vector3.new(0, 4, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Marble, Color = C(240, 238, 232) }, m)
	local top = part({ Name = "PedestalTop", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 5.4, 5.4), CFrame = CFrame.new(P + Vector3.new(0, 6.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Foil, Color = C(255, 205, 80) }, m)
	local glow = part({ Name = "PedestalGlow", Shape = Enum.PartType.Ball, Size = Vector3.new(2.4, 2.4, 2.4), CFrame = CFrame.new(P + Vector3.new(0, 7.8, 0)), Material = Enum.Material.Neon, Color = C(255, 230, 140), Transparency = 0.55, CanCollide = false, CastShadow = false }, m)
	local light = Instance.new("PointLight")
	light.Color = C(255, 220, 130)
	light.Range = 18
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = glow
	-- кольцо витрин: доставленные камешки этого сервера
	hall.slots = {}
	for i = 1, 12 do
		local a = (i / 12) * math.pi * 2
		local base = P + Vector3.new(math.cos(a) * 11, 0, math.sin(a) * 11)
		part({ Size = Vector3.new(1.6, 2.4, 1.6), CFrame = CFrame.new(base + Vector3.new(0, 1.5, 0)), Material = Enum.Material.Marble, Color = C(215, 210, 200) }, m)
		local gem = part({ Name = "Slot", Shape = Enum.PartType.Ball, Size = Vector3.new(1.1, 1.1, 1.1), CFrame = CFrame.new(base + Vector3.new(0, 3.3, 0)), Material = Enum.Material.Glass, Color = C(120, 120, 130), Transparency = 0.6, CanCollide = false }, m)
		hall.slots[i] = gem
	end
	-- табло
	local function board(offset, rot, title, color)
		local frame = part({ Size = Vector3.new(15, 13, 0.6), CFrame = CFrame.new(P + offset) * rot, Material = Enum.Material.Wood, Color = C(90, 60, 40) }, m)
		local b = part({ Size = Vector3.new(14, 12, 0.2), CFrame = frame.CFrame * CFrame.new(0, 0, -0.4), Material = Enum.Material.SmoothPlastic, Color = C(28, 30, 40) }, m)
		for _, x in ipairs({ -6.5, 6.5 }) do
			part({ Size = Vector3.new(0.8, 8, 0.8), CFrame = frame.CFrame * CFrame.new(x, -9.5, 0), Material = Enum.Material.Wood, Color = C(80, 52, 34) }, m)
		end
		return boardGui(b, title, color)
	end
	-- табло смотрят на центр площади
	hall.countRows = board(Vector3.new(-13, 13.5, -11), CFrame.Angles(0, math.rad(-130) + math.pi, 0), "🏆 БОЛЬШЕ ВСЕХ КАМЕШКОВ", C(255, 215, 80))
	hall.timeRows = board(Vector3.new(13, 13.5, -11), CFrame.Angles(0, math.rad(130) + math.pi, 0), "⚡ БЫСТРЕЕ ВСЕХ", C(140, 220, 255))
	-- вывеска
	local sign = part({ Size = Vector3.new(22, 4, 0.6), CFrame = CFrame.new(P + Vector3.new(0, 18, -14)) * CFrame.Angles(0, math.pi, 0), Material = Enum.Material.Wood, Color = C(110, 70, 40) }, m)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 24
	sg.Parent = sign
	local st = Instance.new("TextLabel")
	st.Size = UDim2.fromScale(1, 1)
	st.BackgroundTransparency = 1
	st.Font = Enum.Font.FredokaOne
	st.TextScaled = true
	st.TextColor3 = C(255, 225, 120)
	st.Text = "✨ ЗАЛ СЛАВЫ · ТОТ САМЫЙ КАМЕШЕК ✨"
	st.Parent = sg
	-- подсказка над пьедесталом
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(320, 70)
	bb.StudsOffset = Vector3.new(0, 7, 0)
	bb.MaxDistance = 220
	bb.LightInfluence = 0
	bb.Parent = top
	local bt = Instance.new("TextLabel")
	bt.Name = "Text"
	bt.Size = UDim2.fromScale(1, 1)
	bt.BackgroundTransparency = 1
	bt.Font = Enum.Font.FredokaOne
	bt.TextScaled = true
	bt.TextColor3 = C(255, 235, 150)
	bt.TextStrokeTransparency = 0.2
	bt.Text = "🔎 Найди ТОТ САМЫЙ КАМЕШЕК\nи принеси сюда"
	bt.Parent = bb
	hall.label = bt
	hall.top = top
	m.Parent = workspace:FindFirstChild("World") or workspace
	hall.model = m
	hall.filled = 0
end

local function fmtTime(sec)
	sec = math.floor(sec)
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function nameOf(userId)
	if nameCache[userId] then return nameCache[userId] end
	local plr = Players:GetPlayerByUserId(userId)
	if plr then nameCache[userId] = plr.DisplayName return plr.DisplayName end
	local ok, n = pcall(function() return Players:GetNameFromUserIdAsync(userId) end)
	if ok and n then nameCache[userId] = n return n end
	return "Игрок"
end

local function sortedFromStore(store, ascending)
	if not store then return nil end
	local ok, res = pcall(function()
		local pages = store:GetSortedAsync(ascending, 8)
		return pages:GetCurrentPage()
	end)
	if not ok or type(res) ~= "table" then return nil end
	local out = {}
	for _, e in ipairs(res) do
		local id = tonumber(string.match(tostring(e.key), "%d+"))
		if id then table.insert(out, { id = id, value = e.value }) end
	end
	return out
end

function Pebbles.RefreshBoards()
	if not hall.countRows then return end
	local counts = sortedFromStore(countStore, false)
	local times = sortedFromStore(timeStore, true)
	if not counts then
		counts = {}
		for id, e in pairs(session) do table.insert(counts, { id = id, value = e.count }) end
		table.sort(counts, function(a, b) return a.value > b.value end)
	end
	if not times then
		times = {}
		for id, e in pairs(session) do
			if e.best and e.best > 0 then table.insert(times, { id = id, value = e.best }) end
		end
		table.sort(times, function(a, b) return a.value < b.value end)
	end
	for i = 1, 8 do
		local c, t = counts[i], times[i]
		hall.countRows[i].Text = c and string.format("  %d. %s — %d 💎", i, nameOf(c.id), c.value) or ""
		hall.timeRows[i].Text = t and string.format("  %d. %s — %s", i, nameOf(t.id), fmtTime(t.value)) or ""
	end
end

----------------------------------------------------------------------
-- Титул над головой
----------------------------------------------------------------------
function Pebbles.UpdateTitle(player)
	local s = deps.PD.Get(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not s or not head then return end
	local bb = head:FindFirstChild("PebbleTitle")
	local vip = deps.PD.HasPass(player, "VIP")
	if s.PebblesFound <= 0 and not vip then
		if bb then bb:Destroy() end
		return
	end
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "PebbleTitle"
		bb.Size = UDim2.fromOffset(220, 46)
		bb.StudsOffset = Vector3.new(0, 2.3, 0)
		bb.MaxDistance = 70
		bb.LightInfluence = 0
		bb.Parent = head
		local t = Instance.new("TextLabel")
		t.Name = "Text"
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = C(255, 220, 110)
		t.TextStrokeTransparency = 0.2
		t.Parent = bb
	end
	local lines = {}
	if vip then table.insert(lines, "👑 VIP-ГОРНЯК") end
	if s.PebblesFound > 0 then
		local best = s.BestPebbleTime > 0 and (" · ⚡" .. fmtTime(s.BestPebbleTime)) or ""
		table.insert(lines, "💎 Нашёл камешков: " .. s.PebblesFound .. best)
	end
	bb.Size = UDim2.fromOffset(220, 26 * #lines)
	bb.Text.Text = table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- Размещение в горе
----------------------------------------------------------------------
local function solidAt(p)
	local region = Region3.new(p - Vector3.new(2, 2, 2), p + Vector3.new(2, 2, 2)):ExpandToGrid(4)
	local ok, mats, occs = pcall(function() return workspace.Terrain:ReadVoxels(region, 4) end)
	if not ok then return false end
	local o = occs[1] and occs[1][1] and occs[1][1][1]
	local m = mats[1] and mats[1][1] and mats[1][1][1]
	return o and o > 0.5 and m ~= Enum.Material.Air and m ~= Enum.Material.Water
end

local function hidePoint(depth, R)
	local M = deps.Mountain
	for _ = 1, 40 do
		local a = math.random() * math.pi * 2
		local rr = R * (0.18 + math.random() * 0.6)
		local x, z = math.cos(a) * rr, math.sin(a) * rr
		local top = workspace:Raycast(MC.Center + Vector3.new(x, 400, z), Vector3.new(0, -500, 0), terrainParams)
		if top then
			local p = Vector3.new(top.Position.X, top.Position.Y - depth, top.Position.Z)
			if p.Y > 3 and (p - M.HeartPos).Magnitude > 20 and solidAt(p) then return p end
		end
	end
	return nil
end

-- общий поиск места внутри горы (сундуки тоже прячутся так)
function Pebbles.HidePoint(depth, R) return hidePoint(depth, R) end

function Pebbles.Clear()
	hidden = {}
	for p in pairs(pickups) do p:Destroy() end
	pickups = {}
	folder:ClearAllChildren()
	if carried then carried:Destroy() carried = nil end
	if carrier then
		carrier:SetAttribute("CarryingPebble", nil)
		deps.PD.UpdateSpeed(carrier)
		carrier = nil
	end
end

function Pebbles.Setup()
	Pebbles.Clear()
	local M = deps.Mountain
	local n = M.Number
	local R = M.R or MC.BaseRadius
	local depth = math.min(PC.DepthBase + (n - 1) * PC.DepthPerMountain, PC.DepthMax)
	local real = hidePoint(depth + math.random() * 4, R)
	if real then table.insert(hidden, { pos = real, real = true }) end
	local fakes = math.min(PC.FakesBase + (n - 1) * PC.FakesPerMountain, PC.FakesMax)
	for _ = 1, fakes do
		local p = hidePoint(2.5 + math.random() * (depth + 4), R)
		if p then table.insert(hidden, { pos = p, real = false }) end
	end
	Pebbles.StartTime = os.clock()
	setState(real and "hidden" or "none")
	if hall.label then hall.label.Text = "🔎 Найди ТОТ САМЫЙ КАМЕШЕК\nи принеси сюда" end
end

function Pebbles.Debug() return hidden, pickups end

----------------------------------------------------------------------
-- Откапывание
----------------------------------------------------------------------
local function beaconFor(parent, height)
	local b = Instance.new("Part")
	b.Name = "Beacon"
	b.Shape = Enum.PartType.Cylinder
	b.Size = Vector3.new(height, 1.2, 1.2)
	b.Material = Enum.Material.Neon
	b.Color = C(255, 235, 150)
	b.Transparency = 0.6
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	b.CastShadow = false
	b.Massless = true
	return b
end

local function makePebble(pos, isReal)
	local p = Instance.new("Part")
	p.Name = "ShinyPebble"
	p.Size = Vector3.new(1.7, 1.25, 1.45)
	p.Anchored = true
	p.CanCollide = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = C(255, 236, 190)
	p.Reflectance = 0.25
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, math.random() * 6, 0.3)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(C(255, 240, 170))
	pe.LightEmission = 1
	pe.Rate = 6
	pe.Lifetime = NumberRange.new(0.6, 1.2)
	pe.Speed = NumberRange.new(0.6, 1.6)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.5), NumberSequenceKeypoint.new(1, 0) })
	pe.Parent = p
	local l = Instance.new("PointLight")
	l.Color = C(255, 230, 150)
	l.Range = 10
	l.Brightness = 1.6
	l.Shadows = false
	l.Parent = p
	local beam = beaconFor(p, 46)
	beam.Anchored = true
	beam.CFrame = CFrame.new(pos + Vector3.new(0, 23.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Parent = p
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Подобрать"
	prompt.ObjectText = "Блестящий камешек"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = p
	p.Parent = folder
	pickups[p] = { real = isReal }
	prompt.Triggered:Connect(function(plr) Pebbles.Pickup(plr, p) end)
	return p
end

-- хук Mountain.OnDig
function Pebbles.OnDig(center, radius, who)
	local found = 0
	for i = #hidden, 1, -1 do
		local h = hidden[i]
		if (h.pos - center).Magnitude <= radius + 1.6 then
			table.remove(hidden, i)
			found += 1
			local rest = h.pos
			local res = workspace:Raycast(h.pos + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), terrainParams)
			if res then rest = res.Position + Vector3.new(0, 0.6, 0) end
			makePebble(rest, h.real)
			if h.real then setState("out") end
			deps.FX:FireAllClients("pebbleUp", rest)
			if who and who.Parent then
				deps.notify(who, "pebbleUp")
			end
		end
	end
	deps.Mountain.LastDigFound = found
	return found
end

----------------------------------------------------------------------
-- Подбор, переноска, доставка
----------------------------------------------------------------------
local function attachCarried(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head then return false end
	local p = Instance.new("Part")
	p.Name = "CarriedPebble"
	p.Size = Vector3.new(1.9, 1.4, 1.6)
	p.Material = Enum.Material.Neon
	p.Color = C(255, 225, 130)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	local l = Instance.new("PointLight")
	l.Color = C(255, 225, 130)
	l.Range = 16
	l.Brightness = 2
	l.Shadows = false
	l.Parent = p
	p.CFrame = head.CFrame * CFrame.new(0, 3.2, 0)
	local w = Instance.new("Weld")
	w.Part0 = head
	w.Part1 = p
	w.C0 = CFrame.new(0, 3.2, 0)
	w.Parent = p
	local beam = beaconFor(p, 60)
	beam.CFrame = p.CFrame * CFrame.new(0, 30.7, 0) * CFrame.Angles(0, 0, math.pi / 2)
	local bw = Instance.new("Weld")
	bw.Part0 = p
	bw.Part1 = beam
	bw.C0 = CFrame.new(0, 30.7, 0) * CFrame.Angles(0, 0, math.pi / 2)
	bw.Parent = beam
	beam.Parent = p
	p.Parent = player.Character
	carried = p
	return true
end

function Pebbles.Pickup(player, p)
	local info = pickups[p]
	if not info or not p.Parent then return end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp or (hrp.Position - p.Position).Magnitude > 16 then return end
	local s = deps.PD.Get(player)
	if not s then return end
	local pos = p.Position
	local n = deps.Mountain.Number
	if not info.real then
		pickups[p] = nil
		p:Destroy()
		local kind = FAKES[math.random(#FAKES)]
		local reward = math.floor(PC.FakeReward * PC.FakeGrowth ^ (n - 1)) * (kind == "coins" and 3 or 1)
		deps.PD.AddCoins(player, reward * deps.PD.Multiplier(player))
		deps.FX:FireAllClients("pebbleFake", pos, kind, player.UserId)
		deps.notify(player, "pebbleFake", kind, math.floor(reward * deps.PD.Multiplier(player)))
		if deps.onFake then deps.onFake(player) end
		return
	end
	if carrier then return end
	pickups[p] = nil
	p:Destroy()
	carrier = player
	player:SetAttribute("CarryingPebble", true)
	deps.PD.UpdateSpeed(player)
	attachCarried(player)
	setState("carried", player.DisplayName)
	deps.FX:FireAllClients("pebbleReal", player.UserId, pos)
	deps.announce("🌟 " .. player.DisplayName .. " НАШЁЛ ТОТ САМЫЙ КАМЕШЕК! Неси его в Зал славы!", C(255, 225, 110))
	if hall.label then hall.label.Text = "🌟 " .. player.DisplayName .. " несёт камешек!" end
end

local function dropCarried(pos)
	if carried then carried:Destroy() carried = nil end
	if carrier then
		carrier:SetAttribute("CarryingPebble", nil)
		deps.PD.UpdateSpeed(carrier)
	end
	carrier = nil
	if pos then
		local res = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -40, 0), terrainParams)
		makePebble(res and (res.Position + Vector3.new(0, 0.6, 0)) or pos, true)
		setState("out")
		deps.announce("💨 Камешек упал! Кто подберёт первым?", C(255, 200, 120))
		if hall.label then hall.label.Text = "🔎 Камешек упал на землю!\nПодбери и принеси сюда" end
	end
end

local function deliver(player)
	local s = deps.PD.Get(player)
	if carried then carried:Destroy() carried = nil end
	carrier = nil
	player:SetAttribute("CarryingPebble", nil)
	deps.PD.UpdateSpeed(player)
	setState("delivered", player.DisplayName)
	local n = deps.Mountain.Number
	local elapsed = math.max(1, math.floor(os.clock() - Pebbles.StartTime))
	local reward = math.floor(PC.RewardBase * PC.RewardGrowth ^ (n - 1) * deps.PD.Multiplier(player))
	deps.PD.AddCoins(player, reward)
	s.PebblesFound += 1
	local record = s.BestPebbleTime <= 0 or elapsed < s.BestPebbleTime
	if record then s.BestPebbleTime = elapsed end
	player:SetAttribute("PebblesFound", s.PebblesFound)
	player:SetAttribute("BestPebbleTime", s.BestPebbleTime)
	session[player.UserId] = { count = s.PebblesFound, best = s.BestPebbleTime }
	nameCache[player.UserId] = player.DisplayName
	local id = player.UserId
	task.spawn(function()
		if countStore then pcall(function() countStore:SetAsync("u" .. id, s.PebblesFound) end) end
		if timeStore and record then pcall(function() timeStore:SetAsync("u" .. id, s.BestPebbleTime) end) end
		Pebbles.RefreshBoards()
	end)
	Pebbles.UpdateTitle(player)
	-- витрина
	hall.filled = (hall.filled or 0) % 12 + 1
	local slot = hall.slots and hall.slots[hall.filled]
	if slot then
		slot.Material = Enum.Material.Neon
		slot.Color = C(255, 220, 110)
		slot.Transparency = 0
	end
	if hall.label then hall.label.Text = "✔ Камешек горы №" .. n .. " найден!\n" .. player.DisplayName .. " · " .. fmtTime(elapsed) end
	deps.FX:FireAllClients("pebbleDeliver", player.UserId, PC.HallPos + Vector3.new(0, 7.8, 0))
	deps.announce("🏆 " .. player.DisplayName .. " ПРИНЁС ТОТ САМЫЙ КАМЕШЕК за " .. fmtTime(elapsed) .. "! Гора сдвинулась!", C(255, 210, 80))
	deps.notify(player, "pebbleDeliver", reward, elapsed, record)
	deps.onDelivered(player)
end

function Pebbles.RemovePlayer(player)
	if carrier == player then
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		dropCarried(hrp and hrp.Position or PC.HallPos + Vector3.new(0, 1, 8))
	end
	session[player.UserId] = nil
end

function Pebbles.OnCharacter(player, char)
	Pebbles.UpdateTitle(player)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Died:Connect(function()
			if carrier == player then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				dropCarried(hrp and hrp.Position)
			end
		end)
	end
end

----------------------------------------------------------------------
-- Камнеискатель и переноска
----------------------------------------------------------------------
local function setAttr(plr, k, v)
	if plr:GetAttribute(k) ~= v then plr:SetAttribute(k, v) end
end

function Pebbles.Init(d)
	deps = d
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, plr in ipairs(Players:GetPlayers()) do
				local s = deps.PD.Get(plr)
				local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if s and hrp then
					local lvl = Config.Detector[s.DetectorLevel] or Config.Detector[1]
					local best, bd = nil, math.huge
					for _, h in ipairs(hidden) do
						local dd = (h.pos - hrp.Position).Magnitude
						if dd < bd then best, bd = h, dd end
					end
					local heat = best and math.clamp(1 - bd / lvl.Range, 0, 1) or 0
					setAttr(plr, "DetHeat", math.floor(heat * 40 + 0.5) / 40)
					if lvl.Arrow and best and heat > 0 then
						local f = Vector3.new(best.pos.X - hrp.Position.X, 0, best.pos.Z - hrp.Position.Z)
						local a = math.floor(math.deg(math.atan2(f.X, f.Z)) / 5 + 0.5) * 5
						setAttr(plr, "DetAngle", a)
						setAttr(plr, "DetDown", math.floor(math.clamp(hrp.Position.Y - best.pos.Y, -99, 99)))
					else
						setAttr(plr, "DetAngle", nil)
					end
					setAttr(plr, "DetReal", (lvl.Filter and best and heat > 0) and (best.real and "real" or "fake") or nil)
				end
			end
			-- доставка
			if carrier then
				local hrp = carrier.Character and carrier.Character:FindFirstChild("HumanoidRootPart")
				if not carrier.Parent then
					carrier = nil
				elseif hrp and Vector3.new(hrp.Position.X - PC.HallPos.X, 0, hrp.Position.Z - PC.HallPos.Z).Magnitude <= PC.PedestalRadius then
					deliver(carrier)
				elseif not hrp or not carried or not carried.Parent then
					-- персонаж пересоздан (сброс), камешек потерян — вернуть на землю
					dropCarried(hrp and hrp.Position or PC.HallPos + Vector3.new(0, 1, 8))
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(120)
			Pebbles.RefreshBoards()
		end
	end)
end

return Pebbles
