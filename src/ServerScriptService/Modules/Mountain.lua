-- Mountain: воксельная гора (Terrain), копание, руды, артефакты, туннели, Сердце горы,
-- слабые места, стройка новой горы и финальное обрушение.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MB = require(ReplicatedStorage:WaitForChild("ModelBuilder"))

local T = workspace.Terrain
local AIR = Enum.Material.Air
local WATER = Enum.Material.Water
local MC = Config.Mountain
local VOX = 4

local Mountain = {
	Number = 0,
	Phase = "Growing",
	TotalVoxels = 1,
	MinedVoxels = 0,
	Delivered = 0,
	HeartHP = 0,
	HeartMaxHP = 1,
	Shield = true,
}

local folders = {}
for _, n in ipairs({ "Ores", "WeakPoints", "MountainProps" }) do
	local f = Instance.new("Folder")
	f.Name = n
	f.Parent = workspace
	folders[n] = f
end
Mountain.Folders = folders

local nodeParams = OverlapParams.new()
nodeParams.FilterType = Enum.RaycastFilterType.Include
nodeParams.FilterDescendantsInstances = { folders.Ores }

----------------------------------------------------------------------
-- Форма
----------------------------------------------------------------------
local function makeHeightFn(R, H, seed)
	local p2 = Vector2.new(math.cos(seed * 7) * R * 0.38, math.sin(seed * 7) * R * 0.38)
	return function(x, z)
		local d = math.sqrt(x * x + z * z) / R
		if d >= 1 then return 0 end
		local base = (1 - d) ^ 1.3
		local n1 = math.noise(x * 0.017 + seed, z * 0.017 - seed, 0.31)
		local n2 = math.noise(x * 0.06 - seed, z * 0.06 + seed, 0.77)
		local ridge = 1 - math.abs(math.noise(x * 0.028 + seed * 1.7, z * 0.028, 1.9)) * 2
		local d2 = (Vector2.new(x, z) - p2).Magnitude / (R * 0.42)
		local peak2 = d2 < 1 and (1 - d2) ^ 2 * 0.32 or 0
		local h = H * (base * (0.9 + 0.45 * n1) + peak2 * (1 - d)) + n2 * 5 * (1 - d) + ridge * 3.5 * (1 - d)
		local edge = math.clamp((1 - d) / 0.1, 0, 1)
		return math.clamp(h * edge, 0, H * 1.25)
	end
end

local function materialAt(biome, x, y, z, h, H, R, core)
	local depth = h - y
	if depth < 3.5 then
		if y > H * biome.SnowLine then return biome.Peak end
		return biome.Surface
	end
	if depth < 9 then return biome.Sub end
	local c = 1 - (Vector3.new(x, y, z) - core).Magnitude / (R * 0.8)
	c += math.noise(x * 0.05, y * 0.05, z * 0.05) * 0.14
	if biome.Stripes and c < 0.7 then
		local i = math.floor((y + math.noise(x * 0.02, z * 0.02, 3.3) * 7) / 6) % #biome.Stripes + 1
		return biome.Stripes[i]
	end
	local mat = biome.Layers[1][2]
	for _, L in ipairs(biome.Layers) do
		if c >= L[1] then mat = L[2] end
	end
	return mat
end

local function segDist(p, a, b)
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function new3(nx, ny)
	local t = table.create(nx)
	for x = 1, nx do
		local tx = table.create(ny)
		for y = 1, ny do tx[y] = {} end
		t[x] = tx
	end
	return t
end

-- Пишет гору-heightmap в регион. opts: scale, final, rubble, chamber, tunnels
local function writeHeightmap(center, R, H, heightFn, biome, opts)
	local ext = math.ceil((R + 8) / VOX) * VOX
	local top = math.ceil((H * 1.3 + 8) / VOX) * VOX
	local region = Region3.new(center + Vector3.new(-ext, 0, -ext), center + Vector3.new(ext, top, ext)):ExpandToGrid(VOX)
	local size = region.Size / VOX
	local nx, ny, nz = size.X, size.Y, size.Z
	local minC = region.CFrame.Position - region.Size / 2
	local mats, occs = new3(nx, ny), new3(nx, ny)
	local scale = opts.scale or 1
	local core = Vector3.new(0, H * 0.2, 0)
	local total = 0
	local rubble = { Enum.Material.Rock, Enum.Material.Ground, Enum.Material.Slate }
	for ix = 1, nx do
		local mx, ox = mats[ix], occs[ix]
		local x = minC.X + (ix - 0.5) * VOX - center.X
		for iz = 1, nz do
			local z = minC.Z + (iz - 0.5) * VOX - center.Z
			local h = heightFn(x, z) * scale
			for iy = 1, ny do
				local y = minC.Y + (iy - 0.5) * VOX - center.Y
				local occ = 0
				if h > 0 then occ = math.clamp((h - (y - VOX / 2)) / VOX, 0, 1) end
				local m = AIR
				if occ > 0 then
					local p = center + Vector3.new(x, y, z)
					if opts.chamber then
						local dc = (p - opts.chamber).Magnitude
						if dc < 12 then occ = 0 elseif dc < 16 then m = Enum.Material.CrackedLava end
					end
					if occ > 0 and opts.tunnels then
						for _, seg in ipairs(opts.tunnels) do
							if segDist(p, seg[1], seg[2]) < 4.6 then occ = 0 break end
						end
					end
					if occ > 0 and m == AIR then
						if opts.rubble then
							m = rubble[(math.floor(math.noise(x * 0.11, y * 0.11, z * 0.11) * 3 + 3) % 3) + 1]
							if h - y < 3.5 and opts.rubbleTop then m = opts.rubbleTop end
						else
							m = materialAt(biome, x, y, z, h, H * scale, R, core)
						end
					end
					if occ <= 0 then m = AIR occ = 0 end
				end
				mx[iy][iz] = m
				ox[iy][iz] = occ
				total += occ
			end
		end
		if ix % 12 == 0 then task.wait() end
	end
	T:WriteVoxels(region, VOX, mats, occs)
	return total
end

local function clearRegion(center, R, H)
	local ext = math.ceil((R + 10) / VOX) * VOX
	local top = math.ceil((H * 1.3 + 12) / VOX) * VOX
	local region = Region3.new(center + Vector3.new(-ext, 0, -ext), center + Vector3.new(ext, top, ext)):ExpandToGrid(VOX)
	T:FillRegion(region, VOX, AIR)
end

----------------------------------------------------------------------
-- Генерация горы + содержимое
----------------------------------------------------------------------
local glowCount = 0
local function placeNode(def, name, pos, rng, isArtifact)
	local specs = isArtifact and MB.ArtifactSpecs(def) or MB.OreSpecs(def, rng)
	if not isArtifact and def.Glow then
		if glowCount >= 36 then
			for _, s in ipairs(specs) do s.light = nil end
		else
			glowCount += 1
		end
	end
	local model = MB.Build(specs, true, isArtifact and "Artifact" or "OreNode")
	model:PivotTo(CFrame.new(pos) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6.28), rng:NextNumber(-0.4, 0.4)))
	local hp
	if isArtifact then
		hp = 25 * Mountain.Number
		model:SetAttribute("Artifact", def.Id)
		model:SetAttribute("Name", def.Name)
	else
		hp = def.HP * (1 + (Mountain.Number - 1) * 0.6)
		model:SetAttribute("Ore", name)
	end
	model:SetAttribute("HP", hp)
	model:SetAttribute("MaxHP", hp)
	model.Parent = folders.Ores
	return model
end

local function pickOre(biome, coreness, rng)
	local total = 0
	for _, o in ipairs(biome.Ores) do
		if coreness >= o[3] then total += o[2] end
	end
	local r = rng:NextNumber() * total
	for _, o in ipairs(biome.Ores) do
		if coreness >= o[3] then
			r -= o[2]
			if r <= 0 then return o[1] end
		end
	end
	return biome.Ores[1][1]
end

local function buildTunnelProps(a, b)
	local dir = (b - a).Unit
	local len = (b - a).Magnitude
	local right = dir:Cross(Vector3.yAxis).Unit
	local wood = Color3.fromRGB(110, 75, 45)
	local i = 0
	for t = 3, len - 2, 7 do
		i += 1
		local p = a + dir * t
		local base = CFrame.lookAt(Vector3.new(p.X, 0, p.Z), Vector3.new(p.X, 0, p.Z) + dir)
		local function prop(size, cf, color, mat)
			local part = Instance.new("Part")
			part.Anchored = true
			part.Size = size
			part.CFrame = base * cf
			part.Color = color
			part.Material = mat
			part.Parent = folders.MountainProps
			return part
		end
		prop(Vector3.new(0.7, 7.5, 0.7), CFrame.new(3.4, 3.75, 0), wood, Enum.Material.Wood)
		prop(Vector3.new(0.7, 7.5, 0.7), CFrame.new(-3.4, 3.75, 0), wood, Enum.Material.Wood)
		prop(Vector3.new(7.6, 0.7, 0.8), CFrame.new(0, 7.6, 0), wood, Enum.Material.Wood)
		prop(Vector3.new(0.25, 0.25, 7), CFrame.new(1, 0.4, -3.5), Color3.fromRGB(90, 90, 95), Enum.Material.Metal)
		prop(Vector3.new(0.25, 0.25, 7), CFrame.new(-1, 0.4, -3.5), Color3.fromRGB(90, 90, 95), Enum.Material.Metal)
		if i % 2 == 1 then
			local lamp = prop(Vector3.new(0.6, 0.8, 0.6), CFrame.new(0, 6.8, 0), Color3.fromRGB(255, 190, 90), Enum.Material.Neon)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 180, 90)
			l.Range = 16
			l.Brightness = 1.6
			l.Shadows = true
			l.Parent = lamp
		end
	end
	return right
end

function Mountain.RadiusFor(n)
	return math.min(MC.BaseRadius + (n - 1) * MC.RadiusGrowth, MC.MaxRadius)
end

function Mountain.Generate(onProgress)
	Mountain.Phase = "Growing"
	Mountain.Number += 1
	local n = Mountain.Number
	local biome = Config.BiomeFor(n)
	Mountain.Biome = biome
	local R = Mountain.RadiusFor(n)
	local H = R * MC.HeightRatio
	Mountain.R, Mountain.H = R, H
	local rng = Random.new()
	local seed = rng:NextNumber(0, 100)
	local heightFn = makeHeightFn(R, H, seed)
	Mountain.HeightFn = heightFn
	Mountain.HeartPos = MC.Center + Vector3.new(0, H * 0.2, 0)

	for name, col in pairs(biome.Colors) do
		pcall(function() T:SetMaterialColor(Enum.Material[name], col) end)
	end
	folders.Ores:ClearAllChildren()
	folders.WeakPoints:ClearAllChildren()
	folders.MountainProps:ClearAllChildren()
	if Mountain.Heart then Mountain.Heart:Destroy() Mountain.Heart = nil end
	glowCount = 0

	workspace:SetAttribute("MountainNumber", n)
	workspace:SetAttribute("Biome", biome.Name)
	workspace:SetAttribute("MountainRadius", R)
	workspace:SetAttribute("Phase", "Growing")

	-- туннели старых шахт
	local tunnels = {}
	for k = 1, 2 do
		local ang = seed + k * math.pi * (0.8 + rng:NextNumber() * 0.4)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local re = R * 0.95
		while re > 20 and heightFn(dir.X * re, dir.Z * re) < 16 do re -= 2 end
		local a = dir * (re + 8) + Vector3.new(0, 4.5, 0)
		local b = dir * math.max(re - 40, 22) + Vector3.new(0, 4.5, 0)
		table.insert(tunnels, { MC.Center + a, MC.Center + b })
	end

	-- гора вырастает из земли
	local steps = 8
	for i = 1, steps do
		local s = 1 - (1 - i / steps) ^ 2
		local final = i == steps
		local total = writeHeightmap(MC.Center, R, H, heightFn, biome, {
			scale = s,
			chamber = final and Mountain.HeartPos or nil,
			tunnels = final and tunnels or nil,
		})
		if final then Mountain.TotalVoxels = total end
		if onProgress then onProgress(i / steps) end
		task.wait(0.25)
	end
	Mountain.MinedVoxels = 0
	Mountain.Delivered = 0

	for _, seg in ipairs(tunnels) do buildTunnelProps(seg[1], seg[2]) end

	-- рудные жилы
	local count = MC.NodeBase + (n - 1) * MC.NodePerMountain
	local placed, tries = 0, 0
	local core = Mountain.HeartPos
	while placed < count and tries < count * 8 do
		tries += 1
		local ang = rng:NextNumber(0, math.pi * 2)
		local rr = R * math.sqrt(rng:NextNumber()) * 0.85
		local x, z = math.cos(ang) * rr, math.sin(ang) * rr
		local h = heightFn(x, z)
		if h > 14 then
			local y = rng:NextNumber(4, h - 6)
			local pos = MC.Center + Vector3.new(x, y, z)
			if (pos - core).Magnitude > 18 then
				local c = 1 - (pos - core).Magnitude / (R * 0.8)
				local name = pickOre(biome, c, rng)
				placeNode(Config.Ores[name], name, pos, rng, false)
				placed += 1
			end
		end
		if tries % 40 == 0 then task.wait() end
	end
	-- богатые жилы в конце туннелей
	for _, seg in ipairs(tunnels) do
		local d = (seg[2] - seg[1]).Unit
		local side = d:Cross(Vector3.yAxis).Unit
		local ores = biome.Ores
		placeNode(Config.Ores[ores[math.min(3, #ores)][1]], ores[math.min(3, #ores)][1], seg[2] + d * 4 + side * 2, rng, false)
		placeNode(Config.Ores[ores[math.min(4, #ores)][1]], ores[math.min(4, #ores)][1], seg[2] + d * 3 - side * 3 + Vector3.new(0, 3, 0), rng, false)
	end
	-- артефакты коллекции
	for _ = 1, 3 do
		local def = Config.Artifacts[rng:NextInteger(1, #Config.Artifacts)]
		for _ = 1, 30 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local rr = R * rng:NextNumber(0.2, 0.75)
			local x, z = math.cos(ang) * rr, math.sin(ang) * rr
			local h = heightFn(x, z)
			if h > 16 then
				placeNode(def, def.Name, MC.Center + Vector3.new(x, rng:NextNumber(5, h - 8), z), rng, true)
				break
			end
		end
	end

	-- Сердце горы
	local heart = MB.Build(MB.HeartSpecs(biome.Heart), true, "Heart")
	heart:PivotTo(CFrame.new(Mountain.HeartPos))
	heart.Parent = workspace
	Mountain.Heart = heart
	local players = math.max(#Players:GetPlayers(), 1)
	Mountain.HeartMaxHP = math.floor(Config.Heart.BaseHP * (1 + (players - 1) * Config.Heart.PerPlayer) * Config.Heart.Growth ^ (n - 1))
	Mountain.HeartHP = Mountain.HeartMaxHP
	Mountain.SetShield(true)

	-- стройка новой горы — пустая
	Mountain.SiteR, Mountain.SiteH = R * 0.72, H * 0.72
	Mountain.SiteFn = makeHeightFn(Mountain.SiteR, Mountain.SiteH, seed + 13)
	Mountain.SiteBuilt = 0
	clearRegion(MC.SiteCenter, MC.MaxRadius * 0.72, MC.MaxRadius * 0.72)

	Mountain.Phase = "Mining"
	Mountain.UpdateAttributes()
end

function Mountain.SetShield(on)
	Mountain.Shield = on
	local h = Mountain.Heart
	if h then
		local s = h:FindFirstChild("Shield")
		if s then
			s.Transparency = on and 0 or 1
			s.CanQuery = on
			s.CanCollide = false
		end
	end
	workspace:SetAttribute("HeartShield", on)
end

function Mountain.UpdateAttributes()
	workspace:SetAttribute("MountainLeft", math.clamp(1 - Mountain.MinedVoxels / math.max(Mountain.TotalVoxels, 1), 0, 1))
	workspace:SetAttribute("MoveProgress", Mountain.MoveProgress())
	workspace:SetAttribute("HeartHP", Mountain.HeartHP)
	workspace:SetAttribute("HeartMaxHP", Mountain.HeartMaxHP)
	workspace:SetAttribute("Phase", Mountain.Phase)
end

-- сколько камней нужно перенести на стройку, чтобы снять щит
function Mountain.MoveGoalStones()
	return math.max(Mountain.TotalVoxels * MC.StonesPerVoxel * Config.MoveGoalFor(Mountain.Number), 1)
end

function Mountain.MoveProgress()
	return math.clamp(Mountain.Delivered / Mountain.MoveGoalStones(), 0, 1)
end

----------------------------------------------------------------------
-- Копание
----------------------------------------------------------------------
function Mountain.InDigZone(p)
	local d = p - MC.Center
	local R = Mountain.R or MC.BaseRadius
	return d.Y > 0.5 and (d.X * d.X + d.Z * d.Z) <= (R + 10) ^ 2
end

-- Возвращает: камни, ценность (до множителей), доминирующий материал
-- who: игрок, чей удар (или робот которого) копает; нужен для находок камешков
function Mountain.Dig(center, radius, power, who)
	if Mountain.Phase ~= "Mining" then return 0, 0, nil end
	local r = radius + 2
	local region = Region3.new(center - Vector3.one * (r + 2), center + Vector3.one * (r + 2)):ExpandToGrid(VOX)
	local mats, occs = T:ReadVoxels(region, VOX)
	local size = mats.Size
	local minC = region.CFrame.Position - region.Size / 2
	local removed = {}
	local total = 0
	local R2 = ((Mountain.R or MC.BaseRadius) + 10) ^ 2
	for x = 1, size.X do
		local mx, ox = mats[x], occs[x]
		for y = 1, size.Y do
			local my, oy = mx[y], ox[y]
			for z = 1, size.Z do
				local m = my[z]
				if m ~= AIR and m ~= WATER then
					local vp = minC + Vector3.new(x - 0.5, y - 0.5, z - 0.5) * VOX
					local rel = vp - MC.Center
					if rel.Y > 0 and rel.X * rel.X + rel.Z * rel.Z <= R2 then
						local fall = math.clamp((r - (vp - center).Magnitude) / (radius * 0.5 + 2), 0, 1)
						if fall > 0 then
							local info = Config.Materials[m.Name]
							local hard = info and info.Hardness or 1.5
							local o = oy[z]
							local take = math.min(o, power * fall / hard)
							if take > 0 then
								o -= take
								if o < 0.04 then
									take += o
									o = 0
									my[z] = AIR
								end
								oy[z] = o
								removed[m.Name] = (removed[m.Name] or 0) + take
								total += take
							end
						end
					end
				end
			end
		end
	end
	if total <= 0 then return 0, 0, nil end
	T:WriteVoxels(region, VOX, mats, occs)
	Mountain.MinedVoxels += total
	local value, best, bestAmt = 0, nil, 0
	for name, amt in pairs(removed) do
		local info = Config.Materials[name]
		value += amt * (info and info.Value or 1)
		if amt > bestAmt then best, bestAmt = name, amt end
	end
	local spv = MC.StonesPerVoxel
	if Mountain.OnDig then
		local ok, err = pcall(Mountain.OnDig, center, radius, who)
		if not ok then warn("[OnDig]", err) end
	end
	return total * spv, value * spv * (MC.CoinPerStone or 1), best
end

function Mountain.NodesInRadius(center, radius)
	local seen, out = {}, {}
	for _, p in ipairs(workspace:GetPartBoundsInRadius(center, radius, nodeParams)) do
		local m = p:FindFirstAncestorOfClass("Model")
		if m and m.Parent == folders.Ores and not seen[m] then
			seen[m] = true
			table.insert(out, m)
		end
	end
	return out
end

----------------------------------------------------------------------
-- Слабые места (трещины)
----------------------------------------------------------------------
function Mountain.SpawnWeakPoint()
	if Mountain.Phase ~= "Mining" then return end
	if #folders.WeakPoints:GetChildren() >= MC.MaxWeakPoints then return end
	local R, H = Mountain.R, Mountain.H
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { T }
	for _ = 1, 6 do
		local ang = math.random() * math.pi * 2
		local y = 6 + math.random() * H * 0.6
		local origin = MC.Center + Vector3.new(math.cos(ang) * (R + 40), y, math.sin(ang) * (R + 40))
		local target = MC.Center + Vector3.new(0, y * 0.8, 0)
		local res = workspace:Raycast(origin, (target - origin), params)
		if res and Mountain.InDigZone(res.Position) then
			local model = Instance.new("Model")
			model.Name = "WeakPoint"
			local base = CFrame.lookAt(res.Position, res.Position + res.Normal)
			local hit = Instance.new("Part")
			hit.Name = "Hit"
			hit.Shape = Enum.PartType.Ball
			hit.Size = Vector3.one * 5
			hit.Transparency = 1
			hit.Anchored = true
			hit.CanCollide = false
			hit.CFrame = base
			hit.Parent = model
			model.PrimaryPart = hit
			local col = Color3.fromRGB(255, 200, 70)
			local p = Vector3.zero
			for i = 1, 6 do
				local ang2 = math.rad(math.random(-70, 70)) + (i % 2 == 0 and math.pi or 0)
				local len = 1 + math.random() * 1.6
				local d = Vector3.new(math.cos(ang2), math.sin(ang2), 0)
				local seg = Instance.new("Part")
				seg.Anchored = true
				seg.CanCollide = false
				seg.Material = Enum.Material.Neon
				seg.Color = col
				seg.Size = Vector3.new(len, 0.22, 0.3)
				seg.CFrame = base * CFrame.new(p + d * len / 2) * CFrame.Angles(0, 0, ang2)
				seg.Name = "Crack"
				seg.Parent = model
				p += d * len * 0.8
				if p.Magnitude > 3 then p = Vector3.zero end
			end
			local pe = Instance.new("ParticleEmitter")
			pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			pe.Color = ColorSequence.new(col)
			pe.LightEmission = 1
			pe.Rate = 12
			pe.Lifetime = NumberRange.new(0.4, 0.9)
			pe.Speed = NumberRange.new(2, 5)
			pe.SpreadAngle = Vector2.new(60, 60)
			pe.EmissionDirection = Enum.NormalId.Back
			pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
			pe.Parent = hit
			local l = Instance.new("PointLight")
			l.Color = col
			l.Range = 12
			l.Brightness = 2
			l.Parent = hit
			model:SetAttribute("WeakPoint", true)
			model.Parent = folders.WeakPoints
			task.delay(40, function() if model.Parent then model:Destroy() end end)
			return model
		end
	end
end

----------------------------------------------------------------------
-- Стройка новой горы
----------------------------------------------------------------------
function Mountain.UpdateSite(force)
	if not Mountain.SiteFn then return end
	local f = Mountain.MoveProgress()
	if not force and f - (Mountain.SiteBuilt or 0) < 0.015 then return end
	Mountain.SiteBuilt = f
	writeHeightmap(MC.SiteCenter, Mountain.SiteR, Mountain.SiteH, Mountain.SiteFn, Mountain.Biome, {
		scale = math.max(f, 0.02) ^ 0.7, rubble = true, rubbleTop = Enum.Material.Ground,
	})
end

function Mountain.FinishSite()
	writeHeightmap(MC.SiteCenter, Mountain.SiteR, Mountain.SiteH, Mountain.SiteFn, Mountain.Biome, { scale = 1 })
end

function Mountain.ClearSite(steps, onStep)
	steps = steps or 1
	local R, H = MC.MaxRadius * 0.72, MC.MaxRadius * 0.72
	for i = 1, steps - 1 do
		writeHeightmap(MC.SiteCenter, Mountain.SiteR, Mountain.SiteH, Mountain.SiteFn, Mountain.Biome, { scale = 1 - i / steps })
		if onStep then onStep(i / steps) end
		task.wait(0.2)
	end
	clearRegion(MC.SiteCenter, R, H)
end

----------------------------------------------------------------------
-- Обрушение горы сверху вниз
----------------------------------------------------------------------
function Mountain.Collapse(onLevel)
	local R, H = Mountain.R, Mountain.H
	local ext = math.ceil((R + 10) / VOX) * VOX
	local top = math.ceil((H * 1.3 + 12) / VOX) * VOX
	local steps = 14
	for i = 1, steps do
		local y = top * (1 - i / steps)
		local region = Region3.new(MC.Center + Vector3.new(-ext, y, -ext), MC.Center + Vector3.new(ext, top, ext)):ExpandToGrid(VOX)
		T:FillRegion(region, VOX, AIR)
		for _, m in ipairs(folders.Ores:GetChildren()) do
			if m:GetPivot().Position.Y > y then m:Destroy() end
		end
		for _, p in ipairs(folders.MountainProps:GetChildren()) do
			if p:IsA("BasePart") and p.CFrame.Y > y then p:Destroy() end
		end
		if onLevel then onLevel(y, R) end
		task.wait(0.28)
	end
	folders.Ores:ClearAllChildren()
	folders.WeakPoints:ClearAllChildren()
	folders.MountainProps:ClearAllChildren()
	clearRegion(MC.Center, R, H)
end

function Mountain.PlaceOre(name, pos)
	local def = Config.Ores[name]
	if not def or Mountain.Phase ~= "Mining" then return nil end
	return placeNode(def, name, pos, Random.new(), false)
end

return Mountain
