-- World: статичный мир вокруг горы. Рельеф, озеро, лес, фонари, переработчик,
-- конвейер к стройке новой горы, краны, освещение под биом.
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local T = workspace.Terrain
local MC = Config.Mountain
local C = Color3.fromRGB
local World = {}

local deco = Instance.new("Folder")
deco.Name = "World"
deco.Parent = workspace

local function part(props)
	local p = Instance.new(props.Class or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Class" and k ~= "Parent" then p[k] = v end
	end
	p.Parent = props.Parent or deco
	return p
end

local function carveLake(center, r, depth)
	local VOX = 4
	local region = Region3.new(center - Vector3.new(r + 12, depth + 8, r + 12), center + Vector3.new(r + 12, 4, r + 12)):ExpandToGrid(VOX)
	local mats, occs = T:ReadVoxels(region, VOX)
	local size = mats.Size
	local minC = region.CFrame.Position - region.Size / 2
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				local vp = minC + Vector3.new(x - 0.5, y - 0.5, z - 0.5) * VOX
				local rel = vp - center
				if rel.Y < 0 then
					local n = math.noise(vp.X * 0.05, vp.Z * 0.05) * 0.25
					local e = (rel.X * rel.X + rel.Z * rel.Z) / (r * r) * (1 + n) + (rel.Y / depth) ^ 2
					if e < 1 then
						mats[x][y][z] = Enum.Material.Water
						occs[x][y][z] = 1
					elseif e < 1.4 and occs[x][y][z] > 0 then
						mats[x][y][z] = Enum.Material.Sand
					end
				end
			end
		end
	end
	T:WriteVoxels(region, VOX, mats, occs)
end

local function tree(pos, rng)
	local h = rng:NextNumber(12, 22)
	if rng:NextNumber() < 0.45 then
		-- ель ярусами
		part({ Size = Vector3.new(h, 1.4, 1.4), Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Wood, Color = C(85, 60, 40) })
		local green = Color3.fromHSV(rng:NextNumber(0.3, 0.36), 0.55, rng:NextNumber(0.28, 0.4))
		for i = 0, 3 do
			local d = (9 - i * 2) * (h / 18)
			part({ Size = Vector3.new(h * 0.18, d, d), Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(pos + Vector3.new(0, h * 0.35 + i * h * 0.17, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.LeafyGrass, Color = green, CanCollide = false })
		end
	else
		part({ Size = Vector3.new(h * 0.7, 1.6, 1.6), Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(pos + Vector3.new(0, h * 0.35, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Wood, Color = C(95, 66, 42) })
		local green = Color3.fromHSV(rng:NextNumber(0.22, 0.3), 0.6, rng:NextNumber(0.42, 0.62))
		for i = 1, 5 do
			local s = rng:NextNumber(6, 10)
			part({ Shape = Enum.PartType.Ball, Size = Vector3.one * s, CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-2.5, 2.5), h * 0.7 + rng:NextNumber(-1, 3), rng:NextNumber(-2.5, 2.5))), Material = Enum.Material.LeafyGrass, Color = green:Lerp(C(255, 255, 255), rng:NextNumber(0, 0.08)), CanCollide = false })
		end
	end
end

local function lampPost(pos)
	part({ Size = Vector3.new(0.6, 11, 0.6), CFrame = CFrame.new(pos + Vector3.new(0, 5.5, 0)), Material = Enum.Material.Metal, Color = C(40, 40, 45) })
	part({ Size = Vector3.new(2.2, 0.3, 0.4), CFrame = CFrame.new(pos + Vector3.new(0.8, 11, 0)), Material = Enum.Material.Metal, Color = C(40, 40, 45) })
	local bulb = part({ Size = Vector3.new(0.9, 0.9, 0.9), Shape = Enum.PartType.Ball, CFrame = CFrame.new(pos + Vector3.new(1.6, 10.5, 0)), Material = Enum.Material.Neon, Color = C(255, 215, 150), CanCollide = false })
	local l = Instance.new("PointLight")
	l.Color = C(255, 200, 140)
	l.Range = 22
	l.Brightness = 1.4
	l.Shadows = true
	l.Parent = bulb
	bulb:SetAttribute("NightLight", true)
end

local function path(a, b, width)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	T:FillBlock(CFrame.lookAt(Vector3.new(mid.X, -1.1, mid.Z), Vector3.new(b.X, -1.1, b.Z)), Vector3.new(width, 2.2, len), Enum.Material.Cobblestone)
end

local function billboard(parentPart, text, color, offset, size, maxDist)
	local bb = Instance.new("BillboardGui")
	bb.Size = size or UDim2.fromOffset(340, 90)
	bb.StudsOffset = offset or Vector3.new(0, 10, 0)
	bb.MaxDistance = maxDist or 300
	bb.LightInfluence = 0
	bb.Parent = parentPart
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.15
	t.Parent = bb
	return bb
end

local function crane(base, faceTo)
	local Y = C(250, 190, 30)
	part({ Size = Vector3.new(8, 2, 8), CFrame = CFrame.new(base + Vector3.new(0, 1, 0)), Material = Enum.Material.Concrete, Color = C(150, 150, 150) })
	local mastH = 78
	for _, o in ipairs({ Vector3.new(1.2, 0, 1.2), Vector3.new(-1.2, 0, 1.2), Vector3.new(1.2, 0, -1.2), Vector3.new(-1.2, 0, -1.2) }) do
		part({ Size = Vector3.new(0.5, mastH, 0.5), CFrame = CFrame.new(base + o + Vector3.new(0, mastH / 2 + 2, 0)), Material = Enum.Material.Metal, Color = Y })
	end
	for y = 6, mastH, 6 do
		part({ Size = Vector3.new(2.9, 0.3, 0.3), CFrame = CFrame.new(base + Vector3.new(0, y, 1.2)) * CFrame.Angles(0, 0, math.rad(40)), Material = Enum.Material.Metal, Color = Y })
		part({ Size = Vector3.new(0.3, 0.3, 2.9), CFrame = CFrame.new(base + Vector3.new(1.2, y + 3, 0)) * CFrame.Angles(math.rad(40), 0, 0), Material = Enum.Material.Metal, Color = Y })
	end
	local top = Instance.new("Model")
	top.Name = "CraneTop"
	local topY = mastH + 3
	local dir = (Vector3.new(faceTo.X, 0, faceTo.Z) - Vector3.new(base.X, 0, base.Z)).Unit
	local frame = CFrame.lookAt(base + Vector3.new(0, topY, 0), base + Vector3.new(0, topY, 0) + dir)
	local pivot = part({ Size = Vector3.new(3.6, 3, 3.6), CFrame = frame, Material = Enum.Material.Metal, Color = Y, Parent = top })
	part({ Size = Vector3.new(2.4, 2.4, 52), CFrame = frame * CFrame.new(0, 1.5, -27), Material = Enum.Material.DiamondPlate, Color = Y, Parent = top })
	part({ Size = Vector3.new(2.4, 2.4, 14), CFrame = frame * CFrame.new(0, 1.5, 8), Material = Enum.Material.DiamondPlate, Color = Y, Parent = top })
	part({ Size = Vector3.new(4, 4, 4), CFrame = frame * CFrame.new(0, 0, 13), Material = Enum.Material.Concrete, Color = C(140, 140, 140), Parent = top })
	part({ Size = Vector3.new(3, 3, 3), CFrame = frame * CFrame.new(0, 3, 1), Material = Enum.Material.Glass, Color = C(90, 120, 150), Transparency = 0.3, Parent = top })
	part({ Size = Vector3.new(0.15, 30, 0.15), CFrame = frame * CFrame.new(0, -15, -40), Material = Enum.Material.Metal, Color = C(30, 30, 30), Parent = top })
	part({ Size = Vector3.new(1.6, 1.6, 1.6), CFrame = frame * CFrame.new(0, -30.5, -40), Material = Enum.Material.Metal, Color = C(255, 80, 40), Parent = top })
	local blink = part({ Size = Vector3.new(0.8, 0.8, 0.8), Shape = Enum.PartType.Ball, CFrame = frame * CFrame.new(0, 3.2, -52), Material = Enum.Material.Neon, Color = C(255, 40, 40), Parent = top })
	blink:SetAttribute("Blink", true)
	top.PrimaryPart = pivot
	top:SetAttribute("Rotate", true)
	top.Parent = deco
end

function World.Build()
	pcall(function() T.Decoration = true end)
	pcall(function()
		local clouds = T:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
		clouds.Cover = 0.55
		clouds.Density = 0.55
		clouds.Color = C(255, 255, 255)
		clouds.Parent = T
	end)
	T.WaterColor = C(40, 110, 130)
	T.WaterTransparency = 0.6
	T.WaterReflectance = 0.6
	T.WaterWaveSize = 0.12
	T.WaterWaveSpeed = 8

	-- земля и холмы на горизонте
	T:FillBlock(CFrame.new(0, -6, 0), Vector3.new(1400, 12, 1400), Enum.Material.Grass)
	T:FillBlock(CFrame.new(0, -24, 0), Vector3.new(1400, 24, 1400), Enum.Material.Rock)
	local rng = Random.new(2024)
	for _ = 1, 34 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(430, 620)
		local r = rng:NextNumber(55, 110)
		T:FillBall(Vector3.new(math.cos(a) * d, -r * 0.55, math.sin(a) * d), r, Enum.Material.Grass)
		if rng:NextNumber() < 0.4 then
			T:FillBall(Vector3.new(math.cos(a) * d, -r * 0.3, math.sin(a) * d), r * 0.45, Enum.Material.Rock)
		end
	end
	carveLake(Vector3.new(-240, 0, 170), 50, 16)
	carveLake(Vector3.new(230, 0, -180), 36, 12)

	-- тропы
	path(MC.SpawnPos, MC.ProcessorPos + Vector3.new(0, 0, 0), 12)
	path(MC.ProcessorPos, MC.ProcessorPos + Vector3.new(0, 0, -60), 14)
	path(MC.SpawnPos, MC.SiteCenter + Vector3.new(60, 0, -60), 10)
	local hallPos = Config.Pebble.HallPos
	path(MC.ProcessorPos + Vector3.new(-16, 0, 0), hallPos, 8)

	-- фонари вдоль троп
	for i = 0, 4 do
		local p = MC.SpawnPos:Lerp(MC.SiteCenter + Vector3.new(60, 0, -60), i / 4)
		lampPost(p + Vector3.new(8, 0, 0))
	end
	lampPost(MC.ProcessorPos + Vector3.new(-14, 0, -18))
	lampPost(MC.ProcessorPos + Vector3.new(14, 0, -18))
	lampPost((MC.ProcessorPos + Vector3.new(-16, 0, 0)):Lerp(hallPos, 0.45) + Vector3.new(0, 0, -6))
	lampPost(hallPos + Vector3.new(16, 0, 14))
	lampPost(hallPos + Vector3.new(-16, 0, 14))

	-- лес и валуны (не на горе и не на дорогах)
	local function free(p)
		if (p - MC.Center).Magnitude < MC.MaxRadius + 18 then return false end
		if (p - MC.SiteCenter).Magnitude < MC.MaxRadius * 0.72 + 22 then return false end
		if math.abs(p.X) < 26 and p.Z > 100 and p.Z < 280 then return false end
		if (p - MC.SpawnPos).Magnitude < 30 then return false end
		if (p - hallPos).Magnitude < 42 then return false end
		if (p - Vector3.new(-240, 0, 170)).Magnitude < 62 or (p - Vector3.new(230, 0, -180)).Magnitude < 46 then return false end
		return true
	end
	local trees = 0
	while trees < 110 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(120, 420)
		local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if free(p) then
			tree(p, rng)
			trees += 1
		end
	end
	for _ = 1, 60 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(110, 420)
		local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if free(p) then
			local s = rng:NextNumber(2, 7)
			part({ Size = Vector3.new(s * rng:NextNumber(0.9, 1.6), s * 0.75, s), CFrame = CFrame.new(p + Vector3.new(0, s * 0.2, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3)), Material = Enum.Material.Slate, Color = C(108, 106, 102) })
		end
	end

	-- ПЕРЕРАБОТЧИК
	local P = MC.ProcessorPos
	local zone = part({ Name = Config.DropZoneName or "DropZone", Size = Vector3.new(22, 1, 22), CFrame = CFrame.new(P + Vector3.new(0, 0.5, 0)), Material = Enum.Material.DiamondPlate, Color = C(255, 190, 60) })
	zone.Parent = workspace
	for _, o in ipairs({ { Vector3.new(11.5, 0.7, 0), Vector3.new(1, 1.4, 24) }, { Vector3.new(-11.5, 0.7, 0), Vector3.new(1, 1.4, 24) }, { Vector3.new(0, 0.7, -11.5), Vector3.new(24, 1.4, 1) } }) do
		part({ Size = o[2], CFrame = CFrame.new(P + o[1]), Material = Enum.Material.Neon, Color = C(255, 160, 40), CanCollide = false })
	end
	local pillar = part({ Name = "Beacon", Shape = Enum.PartType.Cylinder, Size = Vector3.new(160, 10, 10), CFrame = CFrame.new(P + Vector3.new(0, 80, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Neon, Color = C(255, 200, 90), Transparency = 0.88, CanCollide = false, CanQuery = false, CastShadow = false })
	pillar.Parent = workspace

	local body = part({ Size = Vector3.new(18, 9, 12), CFrame = CFrame.new(P + Vector3.new(0, 4.5, 18)), Material = Enum.Material.CorrodedMetal, Color = C(120, 110, 100) })
	part({ Size = Vector3.new(18.4, 1.2, 12.4), CFrame = CFrame.new(P + Vector3.new(0, 8.4, 18)), Material = Enum.Material.SmoothPlastic, Color = C(245, 190, 20) })
	for i = -3, 3 do
		part({ Size = Vector3.new(1.4, 1.25, 0.2), CFrame = CFrame.new(P + Vector3.new(i * 2.6, 8.4, 11.9)) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.SmoothPlastic, Color = C(30, 30, 30) })
	end
	-- воронка
	for _, side in ipairs({ { Vector3.new(0, 11, 12.8), CFrame.Angles(math.rad(-35), 0, 0), Vector3.new(16, 0.6, 7) }, { Vector3.new(0, 11, 23.2), CFrame.Angles(math.rad(35), 0, 0), Vector3.new(16, 0.6, 7) },
		{ Vector3.new(-7.8, 11, 18), CFrame.Angles(0, 0, math.rad(35)), Vector3.new(7, 0.6, 12) }, { Vector3.new(7.8, 11, 18), CFrame.Angles(0, 0, math.rad(-35)), Vector3.new(7, 0.6, 12) } }) do
		part({ Size = side[3], CFrame = CFrame.new(P + side[1]) * side[2], Material = Enum.Material.Metal, Color = C(90, 92, 98) })
	end
	for _, x in ipairs({ -2.6, 2.6 }) do
		local g = part({ Name = "Gear", Shape = Enum.PartType.Cylinder, Size = Vector3.new(12, 4, 4), CFrame = CFrame.new(P + Vector3.new(0, 9.6, 18 + x)), Material = Enum.Material.DiamondPlate, Color = C(60, 60, 66) })
		g:SetAttribute("SpinGear", x > 0 and 1 or -1)
	end
	local chimney = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(12, 2.6, 2.6), CFrame = CFrame.new(P + Vector3.new(7, 14, 22)) * CFrame.Angles(0, 0, math.pi / 2), Material = Enum.Material.Brick, Color = C(140, 70, 55) })
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(C(200, 200, 200), C(120, 120, 120))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 9) })
	smoke.Lifetime = NumberRange.new(4, 6)
	smoke.Rate = 4
	smoke.Speed = NumberRange.new(4, 6)
	smoke.EmissionDirection = Enum.NormalId.Right
	smoke.SpreadAngle = Vector2.new(10, 10)
	smoke.Acceleration = Vector3.new(2, 0.5, 0)
	smoke.Parent = chimney
	smoke.Name = "Smoke"

	local sign = part({ Size = Vector3.new(16, 3.4, 0.4), CFrame = CFrame.new(P + Vector3.new(0, 6, 11.7)), Material = Enum.Material.SmoothPlastic, Color = C(30, 30, 36) })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 30
	sg.Parent = sign
	local st = Instance.new("TextLabel")
	st.Size = UDim2.fromScale(1, 1)
	st.BackgroundTransparency = 1
	st.Font = Enum.Font.FredokaOne
	st.TextScaled = true
	st.Text = "⚙ ПЕРЕРАБОТЧИК ⚙"
	st.TextColor3 = C(255, 210, 80)
	st.Parent = sg
	billboard(zone, "⬇ СДАВАЙ КАМНИ СЮДА ⬇", C(255, 225, 120), Vector3.new(0, 7, 0), UDim2.fromOffset(300, 60), 160)

	-- КОНВЕЙЕР к стройке
	local a = P + Vector3.new(0, 7.5, 24)
	local b = MC.SiteCenter + Vector3.new(0, 4, -MC.MaxRadius * 0.72 - 6)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local belt = part({ Name = "ConveyorBelt", Size = Vector3.new(6, 0.5, len), CFrame = CFrame.lookAt(mid, b), Material = Enum.Material.Fabric, Color = C(35, 35, 38) })
	belt.Parent = workspace
	for _, x in ipairs({ -3.4, 3.4 }) do
		part({ Size = Vector3.new(0.6, 1.4, len), CFrame = CFrame.lookAt(mid, b) * CFrame.new(x, 0.45, 0), Material = Enum.Material.Metal, Color = C(250, 190, 30) })
	end
	for t = 0, len, 12 do
		local p = a:Lerp(b, t / len)
		part({ Size = Vector3.new(0.8, p.Y, 0.8), CFrame = CFrame.new(p.X - 3, p.Y / 2, p.Z), Material = Enum.Material.Metal, Color = C(70, 70, 75) })
		part({ Size = Vector3.new(0.8, p.Y, 0.8), CFrame = CFrame.new(p.X + 3, p.Y / 2, p.Z), Material = Enum.Material.Metal, Color = C(70, 70, 75) })
	end

	-- СТРОЙКА: ограждение, краны, табличка
	local SR = MC.MaxRadius * 0.72 + 8
	for i = 0, 35 do
		local ang = i / 36 * math.pi * 2
		local p = MC.SiteCenter + Vector3.new(math.cos(ang) * SR, 0, math.sin(ang) * SR)
		if (p - b).Magnitude > 14 then
			part({ Size = Vector3.new(0.6, 4, 0.6), CFrame = CFrame.new(p + Vector3.new(0, 2, 0)), Material = Enum.Material.Metal, Color = C(80, 80, 80) })
			local nxt = MC.SiteCenter + Vector3.new(math.cos(ang + math.pi * 2 / 36) * SR, 0, math.sin(ang + math.pi * 2 / 36) * SR)
			local m2 = (p + nxt) / 2
			part({ Size = Vector3.new(0.3, 0.8, (nxt - p).Magnitude), CFrame = CFrame.lookAt(m2 + Vector3.new(0, 2.8, 0), nxt + Vector3.new(0, 2.8, 0)), Material = Enum.Material.SmoothPlastic, Color = (i % 2 == 0) and C(230, 50, 40) or C(245, 245, 245), CanCollide = false })
		end
	end
	crane(MC.SiteCenter + Vector3.new(-SR - 12, 0, 10), MC.SiteCenter)
	crane(MC.SiteCenter + Vector3.new(SR + 12, 0, -20), MC.SiteCenter)
	local post = part({ Name = "SiteSign", Size = Vector3.new(1, 12, 1), CFrame = CFrame.new(b + Vector3.new(12, 2, -6)), Material = Enum.Material.Wood, Color = C(110, 75, 45) })
	post.Parent = workspace
	billboard(post, "🏗 НОВОЕ МЕСТО ДЛЯ ГОРЫ", C(255, 230, 140), Vector3.new(0, 9, 0), UDim2.fromOffset(380, 100), 500)

	-- табличка у спавна
	local spawnSign = part({ Size = Vector3.new(0.8, 9, 0.8), CFrame = CFrame.new(MC.SpawnPos + Vector3.new(-9, 4.5, -6)), Material = Enum.Material.Wood, Color = C(110, 75, 45) })
	billboard(spawnSign, "🏔 ПЕРЕНЕСИ ГОРУ\nпо одному камешку", C(255, 255, 255), Vector3.new(0, 7, 0), UDim2.fromOffset(320, 100), 120)
end

-- Освещение под биом (плавно)
function World.ApplyBiome(biome)
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		TweenService:Create(atm, TweenInfo.new(6), {
			Color = biome.Atmosphere.Color, Decay = biome.Atmosphere.Decay,
			Density = biome.Atmosphere.Density, Haze = biome.Atmosphere.Haze,
		}):Play()
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then TweenService:Create(cc, TweenInfo.new(6), { TintColor = biome.Tint }):Play() end
	workspace:SetAttribute("Weather", biome.Weather)
end

return World
