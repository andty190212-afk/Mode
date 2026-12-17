-- Events: случайные события на горе каждые ~2 минуты.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Events = {}
local Mountain, Loot, FX, announce, placeOre

function Events.Init(deps)
	Mountain, Loot, FX, announce, placeOre = deps.Mountain, deps.Loot, deps.FX, deps.announce, deps.placeOre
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
	{ W = 3, F = function() -- золотая жила
		local ore = bestOre()
		announce("✨ ЖИЛА! На склонах проступила руда: " .. ore .. "!", Color3.fromRGB(255, 215, 70))
		for _ = 1, 12 do
			local p, n = surfacePoint()
			if p then placeOre(ore, p - n * 1.2) end
		end
	end },
	{ W = 3, F = function() -- камнепад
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
	{ W = 2, F = function() -- двойные монеты
		announce("💰 ДВОЙНЫЕ МОНЕТЫ на " .. Config.Events.DoubleCoinsTime .. " секунд!", Color3.fromRGB(120, 255, 120))
		workspace:SetAttribute("EventMultiplier", 2)
		task.delay(Config.Events.DoubleCoinsTime, function()
			workspace:SetAttribute("EventMultiplier", 1)
			announce("Двойные монеты закончились", Color3.fromRGB(210, 210, 210))
		end)
	end },
	{ W = 2, F = function() -- метеорит
		local p, n = surfacePoint()
		if not p then return end
		announce("☄ МЕТЕОРИТ! Падает прямо на гору!", Color3.fromRGB(200, 130, 255))
		local from = p + Vector3.new(220, 260, -120)
		FX:FireAllClients("meteor", from, p, 2.6)
		task.wait(2.6)
		Mountain.Dig(p, 9, 3)
		Loot.Spawn(p + n * 3, n, 120, 400, Mountain.Biome.Surface.Name, { pieces = 6 })
		placeOre("Метеорит", p - n * 1.5)
		FX:FireAllClients("explosion", p, 14)
	end },
	{ W = 2, F = function() -- землетрясение
		announce("🌋 ЗЕМЛЕТРЯСЕНИЕ! Гора трескается — бей по трещинам!", Color3.fromRGB(255, 120, 90))
		FX:FireAllClients("quake", Config.Mountain.Center, 4)
		for _ = 1, 5 do Mountain.SpawnWeakPoint() end
		for _ = 1, 14 do
			local p = surfacePoint()
			if p then Loot.Spawn(p + Vector3.new(0, 3, 0), Vector3.zero, 6, 20, Mountain.Biome.Sub.Name, { pieces = 1 }) end
		end
	end },
	{ W = 1, F = function() -- дождь самоцветов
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
}

function Events.RunRandom()
	local total = 0
	for _, e in ipairs(LIST) do total += e.W end
	local r = math.random() * total
	for _, e in ipairs(LIST) do
		r -= e.W
		if r <= 0 then
			local ok, err = pcall(e.F)
			if not ok then warn("[Events]", err) end
			return
		end
	end
end

return Events
