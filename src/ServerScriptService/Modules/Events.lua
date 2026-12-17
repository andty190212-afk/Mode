-- Events: случайные события на горе каждые ~2 минуты.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local RunService = game:GetService("RunService")

local Events = {}
local Mountain, Loot, FX, announce, placeOre, Chests
local EC = Config.Events

-- для задания «поучаствуй в событии»: номер текущего события и до какого момента оно идёт
Events.Id = 0
Events.Until = 0
function Events.Active() return os.clock() < Events.Until end

function Events.Init(deps)
	Mountain, Loot, FX, announce, placeOre = deps.Mountain, deps.Loot, deps.FX, deps.announce, deps.placeOre
	Chests = deps.Chests
end

local function surfacePoint()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local R = Mountain.R
	for _ = 1, 10 do
		local ang = math.random() * math.pi * 2
		local rr = math.random() * R * 0.8
		local origin = Config.Mountain.Center + Vector3.new(math.cos(ang) * rr, Mountain.H * 1.6, math.sin(ang) * rr)
		local res = workspace:Raycast(origin, Vector3.new(0, -Mountain.H * 2, 0), params)
		if res and Mountain.InDigZone(res.Position) then return res.Position, res.Normal end
	end
	return nil
end
Events.SurfacePoint = surfacePoint

local function bestOre()
	local ores = Mountain.Biome.Ores
	return ores[math.min(#ores, 3)][1]
end

local LIST = {
	{ Key = "vein", Name = "✨ Золотая жила", W = 3, F = function()
		local ore = bestOre()
		announce("✨ ЖИЛА! На склонах проступила руда: " .. ore .. "!", Color3.fromRGB(255, 215, 70))
		for _ = 1, 12 do
			local p, n = surfacePoint()
			if p then placeOre(ore, p - n * 1.2) end
		end
	end },
	{ Key = "rockfall", Name = "⚠ Камнепад", W = 3, F = function()
		announce("⚠ КАМНЕПАД! Валуны катятся со склонов — лови!", Color3.fromRGB(255, 150, 80))
		FX:FireAllClients("quake", Config.Mountain.Center, 1.5)
		local mv = Config.Materials[Mountain.Biome.Layers[1][2].Name]
		for _ = 1, 22 do
			local p = surfacePoint()
			if p then
				Loot.Spawn(p + Vector3.new(0, 12, 0), Vector3.zero, 14, 14 * (mv and mv.Value or 2) * 2, Mountain.Biome.Layers[1][2].Name,
					{ pieces = 1, size = 2.6 + math.random() * 1.2 })
			end
			task.wait(0.15)
		end
	end },
	{ Key = "double", Name = "💰 Двойные монеты", W = 2, F = function()
		announce("💰 ДВОЙНЫЕ МОНЕТЫ на " .. Config.Events.DoubleCoinsTime .. " секунд!", Color3.fromRGB(120, 255, 120))
		workspace:SetAttribute("EventMultiplier", 2)
		task.delay(Config.Events.DoubleCoinsTime, function()
			workspace:SetAttribute("EventMultiplier", 1)
			announce("Двойные монеты закончились", Color3.fromRGB(210, 210, 210))
		end)
	end },
	{ Key = "meteor", Name = "☄ Метеорит", W = 2, F = function()
		local p, n = surfacePoint()
		if not p then return end
		local need = Config.Tools[Config.Ores["Метеорит"].MinTier or 1]
		announce("☄ МЕТЕОРИТ! Обломки — всем, а ядро расколет только " .. (need and need.Name or "сильный инструмент") .. " и мощнее", Color3.fromRGB(200, 130, 255))
		local from = p + Vector3.new(220, 260, -120)
		FX:FireAllClients("meteor", from, p, 2.6)
		task.wait(2.6)
		Mountain.Dig(p, 9, 3)
		Loot.Spawn(p + n * 3, n, 120, 400, Mountain.Biome.Surface.Name, { pieces = 6 })
		placeOre("Метеорит", p - n * 1.5)
		FX:FireAllClients("explosion", p, 14)
	end },
	{ Key = "quake", Name = "🌋 Землетрясение", W = 2, F = function()
		announce("🌋 ЗЕМЛЕТРЯСЕНИЕ! Гора трескается — бей по трещинам!", Color3.fromRGB(255, 120, 90))
		FX:FireAllClients("quake", Config.Mountain.Center, 4)
		for _ = 1, 5 do Mountain.SpawnWeakPoint() end
		for _ = 1, 14 do
			local p = surfacePoint()
			if p then Loot.Spawn(p + Vector3.new(0, 3, 0), Vector3.zero, 6, 20, Mountain.Biome.Sub.Name, { pieces = 1 }) end
		end
	end },
	{ Key = "gemrain", Name = "💎 Дождь самоцветов", W = 1, F = function()
		local oreName = Mountain.Biome.Ores[math.min(#Mountain.Biome.Ores, 4)][1]
		local ore = Config.Ores[oreName]
		announce("💎 ДОЖДЬ САМОЦВЕТОВ: с неба сыплется " .. oreName .. "!", ore.Color)
		for _ = 1, 30 do
			local ang = math.random() * math.pi * 2
			local rr = math.random() * (Mountain.R + 30)
			local pos = Config.Mountain.Center + Vector3.new(math.cos(ang) * rr, Mountain.H + 40, math.sin(ang) * rr)
			Loot.Spawn(pos, Vector3.zero, 1, ore.Value * 0.25, nil, { gem = oreName, color = ore.Color, material = ore.Material, pieces = 1, size = 1, velocity = Vector3.new(0, -20, 0) })
			task.wait(0.1)
		end
	end },
	{ Key = "starfall", Name = "🌠 Звездопад", W = 2, Dur = 20, F = function()
		announce("🌠 ЗВЕЗДОПАД! Звёзды падают на гору — беги к местам падения!", Color3.fromRGB(170, 200, 255))
		local ores = Mountain.Biome.Ores
		for i = 1, 7 do
			local p, n = surfacePoint()
			if p then
				local from = p + Vector3.new(math.random(-160, 160), 230, math.random(-160, 160))
				FX:FireAllClients("star", from, p, 1.4)
				task.delay(1.4, function()
					if Mountain.Phase ~= "Mining" then return end
					Mountain.Dig(p, 4.5, 2)
					FX:FireAllClients("starHit", p)
					local mv = Config.Materials[Mountain.Biome.Surface.Name]
					Loot.Spawn(p + n * 2, n, 30, 30 * (mv and mv.Value or 2) * 3, Mountain.Biome.Surface.Name, { pieces = 3 })
					if i % 2 == 1 then placeOre(ores[math.min(#ores, 2 + i % 3)][1], p - n * 1.2) end
				end)
			end
			task.wait(0.9 + math.random() * 0.6)
		end
	end },
	{ Key = "powerrush", Name = "⚡ Сила горы", W = 2, Dur = EC.PowerRushTime, F = function()
		announce("⚡ СИЛА ГОРЫ! " .. EC.PowerRushTime .. " секунд: каждый удар выбивает вдвое больше и шире!", Color3.fromRGB(120, 230, 255))
		workspace:SetAttribute("PowerRush", true)
		FX:FireAllClients("powerRush", true)
		Events.RushToken = (Events.RushToken or 0) + 1
		local token = Events.RushToken
		task.delay(EC.PowerRushTime, function()
			if Events.RushToken ~= token then return end -- запустили заново: продлеваем
			workspace:SetAttribute("PowerRush", false)
			FX:FireAllClients("powerRush", false)
			announce("Сила горы иссякла", Color3.fromRGB(210, 210, 210))
		end)
	end },
	{ Key = "treasure", Name = "🧰 Клад", W = 2, Dur = 60, F = function()
		if not Chests then return end
		local p, n = surfacePoint()
		if not p then return end
		local _, def = Chests.PlaceSurface(p, n)
		FX:FireAllClients("explosion", p, 6)
		announce("🧰 КЛАД! На склоне появился " .. def.Name .. " — ищи золотой луч!", def.Body)
	end },
	{ Key = "beetle", Name = "🪲 Золотой жук", W = 2, Dur = EC.BeetleTime, F = function()
		Events.SpawnBeetle()
	end },
}

----------------------------------------------------------------------
-- Золотой жук: бегает по склону, убегает от ударов. Сервер двигает невидимую «тушку»,
-- клиент рисует жука и анимирует лапки (плавно, без рывков сети).
----------------------------------------------------------------------
local function groundAt(x, z, fromY)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local res = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -fromY - 50, 0), params)
	return res and res.Position, res and res.Normal
end

function Events.SpawnBeetle()
	local p = surfacePoint()
	if not p then return nil end
	local n = math.max(Mountain.Number, 1)
	local m = Instance.new("Model")
	m.Name = "GoldBeetle"
	local box = Instance.new("Part")
	box.Name = "Hitbox"
	box.Size = Vector3.new(4.2, 2.6, 5.4)
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanTouch = false
	box.CanQuery = true
	box.CFrame = CFrame.new(p + Vector3.new(0, 1.3, 0))
	box.Parent = m
	m.PrimaryPart = box
	local hp = math.floor(40 * (1 + (n - 1) * 0.6))
	m:SetAttribute("Critter", "beetle")
	m:SetAttribute("HP", hp)
	m:SetAttribute("MaxHP", hp)
	m:SetAttribute("MinTier", 1)
	m.Parent = Mountain.Folders.Ores
	announce("🪲 ЗОЛОТОЙ ЖУК выполз на склон! Догони и расколи — он полон золота!", Color3.fromRGB(255, 210, 60))

	local target = p
	local speed = 9
	local lastHp = hp
	local fleeUntil = 0
	local dieAt = os.clock() + EC.BeetleTime
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		if not m.Parent or Mountain.Phase ~= "Mining" then
			conn:Disconnect()
			if m.Parent then m:Destroy() end
			return
		end
		if os.clock() > dieAt then
			conn:Disconnect()
			FX:FireAllClients("beetleBurrow", box.CFrame.Position)
			m:Destroy()
			announce("🪲 Жук закопался и сбежал…", Color3.fromRGB(210, 210, 210))
			return
		end
		local cur = m:GetAttribute("HP") or lastHp
		if cur < lastHp then
			fleeUntil = os.clock() + 1.6 -- ударили — удирает быстрее
			lastHp = cur
			local away = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
			if away.Magnitude < 0.05 then away = Vector3.xAxis end
			target = box.CFrame.Position + away.Unit * 22
		end
		local pos = box.CFrame.Position
		local flat = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
		if flat.Magnitude < 2 or not Mountain.InDigZone(target) then
			local np = surfacePoint()
			if np then target = np end
			return
		end
		local spd = os.clock() < fleeUntil and speed * 2.2 or speed
		local step = flat.Unit * math.min(spd * dt, flat.Magnitude)
		local nx, nz = pos.X + step.X, pos.Z + step.Z
		local g, gn = groundAt(nx, nz, Mountain.H * 1.6 + 20)
		if not g then
			target = pos
			return
		end
		local up = gn or Vector3.yAxis
		local fwd = (step - up * step:Dot(up))
		fwd = fwd.Magnitude > 0.01 and fwd.Unit or Vector3.zAxis
		box.CFrame = CFrame.lookAt(g + up * 1.3, g + up * 1.3 + fwd, up)
	end)
	return m
end

-- для админ-панели
function Events.List()
	local out = {}
	for _, e in ipairs(LIST) do table.insert(out, { Key = e.Key, Name = e.Name }) end
	return out
end

local function mark(e)
	Events.Id += 1
	Events.Until = os.clock() + (e.Dur or 40)
end

function Events.Run(key)
	for _, e in ipairs(LIST) do
		if e.Key == key then
			mark(e)
			task.spawn(function()
				local ok, err = pcall(e.F)
				if not ok then warn("[Events]", err) end
			end)
			return true
		end
	end
	return false
end

function Events.RunRandom()
	local total = 0
	for _, e in ipairs(LIST) do total += e.W end
	local r = math.random() * total
	for _, e in ipairs(LIST) do
		r -= e.W
		if r <= 0 then
			mark(e)
			local ok, err = pcall(e.F)
			if not ok then warn("[Events]", err) end
			return
		end
	end
end

return Events
