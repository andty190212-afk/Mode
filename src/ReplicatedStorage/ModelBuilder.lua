-- ModelBuilder: процедурные модели из примитивов (без загрузки ассетов).
-- Инструменты, рюкзаки, транспорт, питомцы, рудные жилы, артефакты, Сердце горы.
local MB = {}

local C = Color3.fromRGB
local Mat = Enum.Material
local RY = CFrame.Angles(0, 0, math.pi / 2)  -- цилиндр вдоль Y
local RZ = CFrame.Angles(0, math.pi / 2, 0)  -- цилиндр вдоль Z
local CF = CFrame.new

-- Спецификация детали: { shape, size, cf, color, material, extra... }
local function spec(shape, size, cf, color, mat, extra)
	local s = extra or {}
	s.shape, s.size, s.cf, s.color, s.mat = shape, size, cf or CFrame.identity, color, mat or Mat.SmoothPlastic
	return s
end
local function B(size, cf, color, mat, ex) return spec("Block", size, cf, color, mat, ex) end
local function S(d, cf, color, mat, ex) return spec("Ball", Vector3.one * d, cf, color, mat, ex) end
local function E(size, cf, color, mat, ex) return spec("Ellipsoid", size, cf, color, mat, ex) end
local function CYy(len, d, cf, color, mat, ex) return spec("Cylinder", Vector3.new(len, d, d), (cf or CFrame.identity) * RY, color, mat, ex) end
local function CYz(len, d, cf, color, mat, ex) return spec("Cylinder", Vector3.new(len, d, d), (cf or CFrame.identity) * RZ, color, mat, ex) end
local function CYx(len, d, cf, color, mat, ex) return spec("Cylinder", Vector3.new(len, d, d), cf or CFrame.identity, color, mat, ex) end
MB.B, MB.S, MB.E, MB.CYy, MB.CYz, MB.CYx = B, S, E, CYy, CYz, CYx

local function makePart(s)
	local p = Instance.new("Part")
	if s.shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	elseif s.shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	elseif s.shape == "Ellipsoid" then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	p.Size = s.size
	p.Color = s.color or Color3.new(1, 1, 1)
	p.Material = s.mat
	p.Transparency = s.alpha or 0
	p.Reflectance = s.refl or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = s.shadow ~= false
	p.Name = s.name or "Part"
	if s.light then
		local l = Instance.new("PointLight")
		l.Color = s.light.color or p.Color
		l.Range = s.light.range or 8
		l.Brightness = s.light.brightness or 1.5
		l.Shadows = false
		l.Parent = p
	end
	if s.sparkle then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(s.sparkle)
		pe.LightEmission = 1
		pe.Rate = s.sparkleRate or 3
		pe.Lifetime = NumberRange.new(0.5, 1.1)
		pe.Speed = NumberRange.new(0.5, 1.5)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.6), NumberSequenceKeypoint.new(1, 0) })
		pe.Parent = p
	end
	if s.spin then p:SetAttribute("Spin", s.spin) end
	if s.pile then p:SetAttribute("Pile", s.pile) end
	return p
end

-- Собирает модель. anchored=true — для мира/клиентских моделей; иначе части привариваются к root.
function MB.Build(specs, anchored, name, ghost)
	local model = Instance.new("Model")
	model.Name = name or "Built"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Anchored = anchored and true or false
	root.Massless = true
	root.Parent = model
	model.PrimaryPart = root
	local parts = {}
	for _, s in ipairs(specs) do
		local p = makePart(s)
		p.Anchored = anchored and true or false
		p.CFrame = s.cf
		if ghost then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
		if not anchored then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			local w = Instance.new("Weld")
			w.Part0 = root
			w.Part1 = p
			w.C0 = s.cf
			w.Parent = p
		end
		p.Parent = model
		table.insert(parts, { part = p, offset = s.cf, spin = s.spin, pile = s.pile, flap = s.flap })
	end
	return model, root, parts
end

-- Расставляет детали якорной модели относительно base (для клиентских моделей каждый кадр)
function MB.Place(parts, base, t)
	for _, e in ipairs(parts) do
		local cf = base * e.offset
		if e.spin == "X" then
			cf = cf * CFrame.Angles(t.wheel or 0, 0, 0)
		elseif e.spin == "Y" then
			cf = cf * CFrame.Angles(0, (t.time or 0) * 3, 0)
		elseif e.spin == "Ring" then
			cf = cf * CFrame.Angles((t.time or 0) * 4, 0, 0)
		end
		if e.flap then
			cf = base * CFrame.new(e.offset.Position) * CFrame.Angles(0, 0, math.sin((t.time or 0) * 9) * 0.5 * e.flap) * e.offset.Rotation
		end
		e.part.CFrame = cf
	end
end

function MB.Scale(specs, k)
	for _, s in ipairs(specs) do
		s.size *= k
		s.cf = CFrame.new(s.cf.Position * k) * s.cf.Rotation
	end
	return specs
end

----------------------------------------------------------------------
-- ИНСТРУМЕНТЫ (в системе кисти: рукоять вдоль -Y, вперёд = -Z)
----------------------------------------------------------------------
local WOOD = C(120, 80, 45)
local function handle(len, d, color)
	return CYy(len, d, CF(0, -len / 2 + 0.45, 0), color or WOOD, Mat.Wood)
end

local TOOLS = {
	[2] = function() -- ложка
		return {
			handle(1.8, 0.14, C(215, 215, 225)),
			E(Vector3.new(0.7, 0.95, 0.22), CF(0, -1.6, 0), C(225, 225, 235), Mat.Metal, { refl = 0.3 }),
		}
	end,
	[3] = function() -- лопата
		return {
			handle(3.4, 0.22),
			B(Vector3.new(0.75, 0.18, 0.18), CF(0, 0.5, 0), C(40, 40, 40)),
			CYy(0.35, 0.3, CF(0, -2.7, 0), C(90, 95, 100), Mat.Metal),
			B(Vector3.new(1.15, 1.35, 0.1), CF(0, -3.45, 0), C(120, 125, 130), Mat.Metal, { refl = 0.1 }),
		}
	end,
	[4] = function() -- кирка
		return {
			handle(3.2, 0.24),
			B(Vector3.new(0.42, 0.5, 1.5), CF(0, -2.85, 0), C(80, 85, 95), Mat.DiamondPlate),
			B(Vector3.new(0.3, 0.32, 1.0), CF(0, -2.72, -1.05) * CFrame.Angles(math.rad(-18), 0, 0), C(150, 155, 165), Mat.Metal),
			B(Vector3.new(0.3, 0.32, 1.0), CF(0, -2.72, 1.05) * CFrame.Angles(math.rad(18), 0, 0), C(150, 155, 165), Mat.Metal),
			B(Vector3.new(0.32, 0.45, 0.32), CF(0, -2.45, 0), C(60, 40, 30), Mat.Fabric),
		}
	end,
	[5] = function() -- отбойный молоток
		return {
			B(Vector3.new(1.5, 0.22, 0.22), CF(0, 0.25, 0), C(30, 30, 30)),
			CYy(0.6, 0.18, CF(0, 0, 0), C(30, 30, 30)),
			CYy(1.9, 0.85, CF(0, -1.0, 0), C(250, 190, 30), Mat.SmoothPlastic),
			CYy(0.25, 0.9, CF(0, -0.55, 0), C(30, 30, 30)),
			CYy(0.25, 0.9, CF(0, -1.5, 0), C(30, 30, 30)),
			CYy(0.5, 0.5, CF(0, -2.15, 0), C(100, 100, 110), Mat.Metal),
			CYy(1.3, 0.18, CF(0, -2.95, 0), C(170, 175, 185), Mat.Metal),
		}
	end,
	[6] = function() -- мини-экскаватор
		local Y = C(255, 175, 0)
		return {
			CYy(0.7, 0.2, CF(0, -0.1, 0), C(40, 40, 40)),
			B(Vector3.new(1.4, 0.9, 1.6), CF(0, -0.9, 0), Y),
			B(Vector3.new(0.8, 0.7, 0.75), CF(0, -0.95, 0.35) * CF(0, 0.75, 0), C(60, 70, 80), Mat.Glass, { alpha = 0.2 }),
			B(Vector3.new(0.35, 0.5, 1.9), CF(0.78, -1.45, 0), C(35, 35, 35)),
			B(Vector3.new(0.35, 0.5, 1.9), CF(-0.78, -1.45, 0), C(35, 35, 35)),
			B(Vector3.new(0.25, 0.25, 1.9), CF(0, -1.2, -1.4) * CFrame.Angles(math.rad(25), 0, 0), Y),
			B(Vector3.new(0.95, 0.65, 0.5), CF(0, -1.75, -2.25), C(70, 70, 75), Mat.Metal),
		}
	end,
	[7] = function() -- бульдозер
		local Y = C(255, 200, 0)
		return {
			CYy(0.7, 0.2, CF(0, -0.1, 0), C(40, 40, 40)),
			B(Vector3.new(1.6, 1.0, 2.0), CF(0, -1.1, 0), Y),
			B(Vector3.new(1.0, 0.8, 0.9), CF(0, -0.35, 0.4), C(60, 70, 80), Mat.Glass, { alpha = 0.2 }),
			B(Vector3.new(0.42, 0.75, 2.3), CF(0.98, -1.55, 0), C(35, 35, 35)),
			B(Vector3.new(0.42, 0.75, 2.3), CF(-0.98, -1.55, 0), C(35, 35, 35)),
			B(Vector3.new(2.7, 1.15, 0.22), CF(0, -1.65, -1.45), C(140, 140, 150), Mat.DiamondPlate),
			CYy(0.6, 0.18, CF(0.45, -0.3, -0.5), C(40, 40, 40)),
		}
	end,
	[8] = function() -- динамит
		local R = C(200, 35, 35)
		return {
			CYy(1.6, 0.38, CF(-0.38, -1.0, 0), R),
			CYy(1.6, 0.38, CF(0, -1.0, 0), R),
			CYy(1.6, 0.38, CF(0.38, -1.0, 0), R),
			B(Vector3.new(1.2, 0.22, 0.42), CF(0, -0.75, 0), C(30, 30, 30)),
			CYy(0.6, 0.06, CF(0, -0.05, 0), C(200, 180, 140), Mat.Fabric, { name = "Fuse", sparkle = C(255, 200, 80), sparkleRate = 25 }),
		}
	end,
	[9] = function() -- лазер
		return {
			B(Vector3.new(0.35, 0.9, 0.45), CF(0, -0.25, 0.25), C(40, 40, 50)),
			B(Vector3.new(0.6, 2.0, 0.75), CF(0, -1.1, 0), C(235, 235, 245), Mat.SmoothPlastic),
			B(Vector3.new(0.12, 0.9, 0.55), CF(0.36, -1.0, 0), C(40, 40, 50)),
			B(Vector3.new(0.12, 0.9, 0.55), CF(-0.36, -1.0, 0), C(40, 40, 50)),
			B(Vector3.new(0.1, 1.3, 0.14), CF(0.31, -1.2, -0.25), C(255, 40, 80), Mat.Neon),
			CYy(1.2, 0.32, CF(0, -2.6, 0), C(120, 125, 135), Mat.Metal),
			CYy(0.22, 0.44, CF(0, -3.2, 0), C(255, 40, 80), Mat.Neon, { name = "Muzzle", light = { color = C(255, 40, 80), range = 8 } }),
		}
	end,
	[10] = function() -- грави-пушка
		local blue = C(80, 170, 255)
		local t = {
			B(Vector3.new(0.35, 0.9, 0.45), CF(0, -0.25, 0.3), C(40, 40, 50)),
			B(Vector3.new(0.8, 1.8, 0.9), CF(0, -1.1, 0), C(45, 45, 55), Mat.Metal),
			B(Vector3.new(0.84, 0.2, 0.94), CF(0, -0.6, 0), C(255, 140, 0)),
			S(0.65, CF(0, -2.15, 0), blue, Mat.Neon, { name = "Muzzle", light = { color = blue, range = 10, brightness = 2 } }),
		}
		for i = 0, 2 do
			local a = i * math.pi * 2 / 3
			table.insert(t, B(Vector3.new(0.12, 1.0, 0.12), CF(math.cos(a) * 0.4, -2.55, math.sin(a) * 0.4) * CFrame.Angles(math.sin(a) * 0.35, 0, -math.cos(a) * 0.35), C(170, 175, 185), Mat.Metal))
		end
		return t
	end,
	[11] = function() -- чёрная дыра
		return {
			S(1.7, CF(0, -1.6, -0.6), C(5, 0, 10), Mat.Neon, { name = "Muzzle", light = { color = C(170, 80, 255), range = 12, brightness = 3 } }),
			CYx(0.06, 3.6, CF(0, -1.6, -0.6) * CFrame.Angles(0, 0, math.rad(80)) * CFrame.Angles(math.rad(15), 0, 0), C(255, 140, 60), Mat.Neon, { alpha = 0.35, spin = "Ring" }),
			CYx(0.05, 2.6, CF(0, -1.6, -0.6) * CFrame.Angles(0, 0, math.rad(80)) * CFrame.Angles(math.rad(15), 0, 0), C(180, 90, 255), Mat.Neon, { alpha = 0.1, spin = "Ring" }),
		}
	end,
}

function MB.ToolSpecs(tier)
	local f = TOOLS[tier]
	return f and f() or nil
end

----------------------------------------------------------------------
-- РЮКЗАКИ (на спине, root на задней поверхности торса, назад = +Z)
----------------------------------------------------------------------
function MB.PackSpecs(cfg, torsoDepth)
	local s = cfg.Size
	local dark = cfg.Color:Lerp(Color3.new(0, 0, 0), 0.35)
	local t = {
		E(Vector3.new(s.X, s.Y, s.Z * 1.2), CF(0, 0, s.Z / 2), cfg.Color, Mat.Fabric),
		B(Vector3.new(s.X * 0.92, s.Y * 0.85, s.Z * 0.9), CF(0, -0.05, s.Z / 2), cfg.Color, Mat.Fabric),
		E(Vector3.new(s.X * 1.02, 0.45, s.Z * 1.15), CF(0, s.Y * 0.42, s.Z / 2), dark, Mat.Fabric),
		B(Vector3.new(s.X * 0.65, s.Y * 0.32, 0.3), CF(0, -s.Y * 0.18, s.Z + 0.05), dark, Mat.Fabric),
		B(Vector3.new(0.22, s.Y * 0.95, 0.12), CF(s.X * 0.3, 0, -torsoDepth - 0.04), dark, Mat.Fabric),
		B(Vector3.new(0.22, s.Y * 0.95, 0.12), CF(-s.X * 0.3, 0, -torsoDepth - 0.04), dark, Mat.Fabric),
		B(Vector3.new(0.3, 0.12, 0.08), CF(s.X * 0.22, -s.Y * 0.1, s.Z + 0.22), C(220, 200, 120), Mat.Metal),
	}
	-- куча камней сверху (показывается по мере заполнения)
	local rng = Random.new(7)
	for i = 1, 8 do
		local d = s.X * rng:NextNumber(0.22, 0.34)
		table.insert(t, S(d, CF(rng:NextNumber(-0.3, 0.3) * s.X, s.Y * 0.45 + (i > 4 and d * 0.6 or 0), s.Z / 2 + rng:NextNumber(-0.2, 0.2) * s.Z), C(130, 125, 115):Lerp(C(90, 85, 80), rng:NextNumber()), Mat.Slate, { pile = i }))
	end
	return t
end

----------------------------------------------------------------------
-- ТРАНСПОРТ (клиентский, едет за игроком; основание на земле, вперёд = -Z)
----------------------------------------------------------------------
local function pile(t, n, center, spread, d, h)
	local rng = Random.new(11)
	for i = 1, n do
		local layer = math.floor((i - 1) / (n / 3))
		table.insert(t, S(d * rng:NextNumber(0.75, 1.25), CF(center + Vector3.new(rng:NextNumber(-spread.X, spread.X), layer * h, rng:NextNumber(-spread.Z, spread.Z))), C(130, 124, 114):Lerp(C(85, 80, 75), rng:NextNumber()), Mat.Slate, { pile = i }))
	end
end

local VEHICLES = {
	barrow = function()
		local G = C(40, 150, 75)
		local t = {
			B(Vector3.new(2.2, 0.15, 2.6), CF(0, 1.25, 0), G, Mat.Metal),
			B(Vector3.new(0.15, 0.9, 2.6), CF(1.1, 1.7, 0) * CFrame.Angles(0, 0, math.rad(-12)), G, Mat.Metal),
			B(Vector3.new(0.15, 0.9, 2.6), CF(-1.1, 1.7, 0) * CFrame.Angles(0, 0, math.rad(12)), G, Mat.Metal),
			B(Vector3.new(2.3, 0.9, 0.15), CF(0, 1.7, 1.35) * CFrame.Angles(math.rad(20), 0, 0), G, Mat.Metal),
			B(Vector3.new(2.3, 0.9, 0.15), CF(0, 1.7, -1.3) * CFrame.Angles(math.rad(-10), 0, 0), G, Mat.Metal),
			CYx(0.28, 1.2, CF(0, 0.6, 1.8), C(30, 30, 30), Mat.SmoothPlastic, { spin = "X" }),
			CYx(0.3, 0.45, CF(0, 0.6, 1.8), C(200, 200, 200), Mat.Metal, { spin = "X" }),
			B(Vector3.new(0.15, 0.15, 2.4), CF(0.8, 1.35, -2.1), WOOD, Mat.Wood),
			B(Vector3.new(0.15, 0.15, 2.4), CF(-0.8, 1.35, -2.1), WOOD, Mat.Wood),
			B(Vector3.new(0.14, 0.9, 0.14), CF(0.8, 0.6, -0.8), C(60, 60, 60), Mat.Metal),
			B(Vector3.new(0.14, 0.9, 0.14), CF(-0.8, 0.6, -0.8), C(60, 60, 60), Mat.Metal),
		}
		pile(t, 9, Vector3.new(0, 1.6, 0), Vector3.new(0.6, 0, 0.7), 0.7, 0.35)
		return t, 4.5
	end,
	minecart = function()
		local R = C(120, 85, 60)
		local t = {
			B(Vector3.new(2.6, 0.2, 3.2), CF(0, 1.0, 0), R, Mat.CorrodedMetal),
			B(Vector3.new(0.2, 1.4, 3.2), CF(1.3, 1.7, 0), R, Mat.CorrodedMetal),
			B(Vector3.new(0.2, 1.4, 3.2), CF(-1.3, 1.7, 0), R, Mat.CorrodedMetal),
			B(Vector3.new(2.8, 1.4, 0.2), CF(0, 1.7, 1.6), R, Mat.CorrodedMetal),
			B(Vector3.new(2.8, 1.4, 0.2), CF(0, 1.7, -1.6), R, Mat.CorrodedMetal),
			B(Vector3.new(2.9, 0.18, 3.4), CF(0, 2.45, 0), C(60, 60, 65), Mat.Metal, { alpha = 0 }),
			B(Vector3.new(0.15, 0.15, 1.8), CF(0, 0.9, -2.5), C(50, 50, 50), Mat.Metal),
		}
		t[6].size = Vector3.new(2.9, 0.15, 0.15) -- обод спереди
		t[6].cf = CF(0, 2.45, -1.65)
		for _, x in ipairs({ -1.2, 1.2 }) do
			for _, z in ipairs({ -1.1, 1.1 }) do
				table.insert(t, CYx(0.3, 0.95, CF(x, 0.48, z), C(50, 50, 55), Mat.Metal, { spin = "X" }))
			end
		end
		pile(t, 12, Vector3.new(0, 1.6, 0), Vector3.new(0.8, 0, 1.0), 0.85, 0.4)
		return t, 5
	end,
	truck = function()
		local R = C(200, 50, 40)
		local Y = C(240, 180, 0)
		local t = {
			B(Vector3.new(3.4, 0.6, 8), CF(0, 1.7, 0), C(40, 40, 45), Mat.Metal),
			B(Vector3.new(3.4, 2.6, 2.4), CF(0, 3.2, -2.7), R, Mat.SmoothPlastic),
			B(Vector3.new(3.0, 1.0, 0.1), CF(0, 3.8, -3.91), C(80, 110, 140), Mat.Glass, { alpha = 0.3 }),
			S(0.45, CF(1.2, 2.4, -3.9), C(255, 250, 220), Mat.Neon),
			S(0.45, CF(-1.2, 2.4, -3.9), C(255, 250, 220), Mat.Neon),
			B(Vector3.new(3.6, 0.3, 5), CF(0, 2.2, 1.3), Y, Mat.Metal),
			B(Vector3.new(0.25, 1.8, 5), CF(1.8, 3.1, 1.3), Y, Mat.Metal),
			B(Vector3.new(0.25, 1.8, 5), CF(-1.8, 3.1, 1.3), Y, Mat.Metal),
			B(Vector3.new(3.6, 1.8, 0.25), CF(0, 3.1, 3.8), Y, Mat.Metal),
			B(Vector3.new(3.6, 2.2, 0.25), CF(0, 3.3, -1.2), Y, Mat.Metal),
		}
		for _, x in ipairs({ -1.85, 1.85 }) do
			for _, z in ipairs({ -2.6, 1.0, 2.7 }) do
				table.insert(t, CYx(0.7, 2.0, CF(x, 1.0, z), C(25, 25, 25), Mat.SmoothPlastic, { spin = "X" }))
				table.insert(t, CYx(0.72, 0.9, CF(x, 1.0, z), C(190, 190, 200), Mat.Metal, { spin = "X" }))
			end
		end
		pile(t, 14, Vector3.new(0, 2.8, 1.3), Vector3.new(1.2, 0, 1.8), 1.1, 0.5)
		return t, 7.5
	end,
	airship = function()
		local t = {
			E(Vector3.new(5, 5, 14), CF(0, 15, 0), C(200, 200, 210), Mat.Fabric),
			E(Vector3.new(5.1, 1.0, 13), CF(0, 15, 0), C(220, 60, 50), Mat.Fabric),
			B(Vector3.new(0.2, 3.2, 2.6), CF(0, 17, 6.2), C(220, 60, 50), Mat.SmoothPlastic),
			B(Vector3.new(3.2, 0.2, 2.6), CF(0, 15, 6.2), C(220, 60, 50), Mat.SmoothPlastic),
			B(Vector3.new(2.6, 1.4, 4.4), CF(0, 11, 0), C(110, 80, 55), Mat.WoodPlanks),
			B(Vector3.new(0.15, 2.4, 0.15), CF(1.1, 12.8, -1.8), C(60, 60, 60)),
			B(Vector3.new(0.15, 2.4, 0.15), CF(-1.1, 12.8, 1.8), C(60, 60, 60)),
			B(Vector3.new(3.2, 0.25, 0.4), CF(0, 15, 7.4), C(60, 60, 60), Mat.Metal, { spin = "Y" }),
		}
		pile(t, 9, Vector3.new(0, 11.8, 0), Vector3.new(0.8, 0, 1.5), 0.8, 0.35)
		return t, 6
	end,
	portal = function()
		local P = C(150, 70, 255)
		local t = {
			E(Vector3.new(5.4, 5.4, 0.15), CF(0, 4.5, 0), C(40, 10, 80), Mat.Neon, { alpha = 0.35 }),
		}
		for i = 0, 15 do
			local a = i / 16 * math.pi * 2
			table.insert(t, B(Vector3.new(0.6, 1.1, 0.5), CF(math.cos(a) * 3, 4.5 + math.sin(a) * 3, 0) * CFrame.Angles(0, 0, a), P, Mat.Neon))
		end
		pile(t, 6, Vector3.new(0, 4.3, 0.2), Vector3.new(1.2, 0, 0.1), 0.7, 0.6)
		return t, 5
	end,
}
VEHICLES.megatruck = function()
	local t = VEHICLES.truck()
	for _, s in ipairs(t) do
		if s.color == C(200, 50, 40) or s.color == C(240, 180, 0) then s.color = C(255, 160, 0) end
	end
	return MB.Scale(t, 1.7), 12
end

function MB.VehicleSpecs(kind)
	local f = VEHICLES[kind]
	if not f then return nil end
	return f()
end

----------------------------------------------------------------------
-- ПИТОМЦЫ-НОСИЛЬЩИКИ (центр в точке парения, вперёд = -Z)
----------------------------------------------------------------------
local function eyes(t, y, z, x, d)
	table.insert(t, S(d, CF(x, y, z), C(255, 255, 255)))
	table.insert(t, S(d, CF(-x, y, z), C(255, 255, 255)))
	table.insert(t, S(d * 0.55, CF(x, y, z - d * 0.35), C(20, 20, 20)))
	table.insert(t, S(d * 0.55, CF(-x, y, z - d * 0.35), C(20, 20, 20)))
end

local PETS = {
	gnome = function(col)
		local skin = C(255, 205, 170)
		local t = {
			E(Vector3.new(1.4, 1.5, 1.3), CF(0, -0.2, 0), C(60, 90, 170), Mat.Fabric),
			S(1.05, CF(0, 0.9, 0), skin),
			E(Vector3.new(0.95, 0.9, 0.5), CF(0, 0.55, -0.35), C(245, 245, 245), Mat.Fabric),
			S(0.32, CF(0, 0.85, -0.55), C(240, 150, 140)),
			CYy(0.3, 1.15, CF(0, 1.35, 0), col, Mat.Fabric),
			CYy(0.4, 0.85, CF(0, 1.65, 0.05), col, Mat.Fabric),
			CYy(0.4, 0.55, CF(0, 2.0, 0.12), col, Mat.Fabric),
			S(0.32, CF(0, 2.3, 0.2), col, Mat.Fabric),
		}
		eyes(t, 1.05, -0.43, 0.2, 0.2)
		return t
	end,
	mole = function(col)
		local t = {
			E(Vector3.new(1.8, 1.4, 2.0), CF(0, 0, 0), col, Mat.Fabric),
			S(0.45, CF(0, 0.05, -1.05), C(255, 140, 160)),
			B(Vector3.new(0.5, 0.1, 0.45), CF(0.8, -0.5, -0.6), C(240, 220, 200)),
			B(Vector3.new(0.5, 0.1, 0.45), CF(-0.8, -0.5, -0.6), C(240, 220, 200)),
			E(Vector3.new(1.2, 0.55, 1.2), CF(0, 0.65, -0.1), C(255, 200, 0), Mat.SmoothPlastic),
			S(0.28, CF(0, 0.75, -0.65), C(255, 250, 200), Mat.Neon, { light = { range = 10, color = C(255, 240, 200) } }),
		}
		eyes(t, 0.3, -0.85, 0.28, 0.18)
		return t
	end,
	beaver = function(col)
		local t = {
			E(Vector3.new(1.6, 1.5, 1.8), CF(0, -0.1, 0.2), col, Mat.Fabric),
			S(1.2, CF(0, 0.75, -0.55), col, Mat.Fabric),
			B(Vector3.new(0.38, 0.32, 0.1), CF(0, 0.42, -1.15), C(255, 255, 240)),
			S(0.3, CF(0, 0.7, -1.15), C(40, 25, 20)),
			E(Vector3.new(1.0, 0.25, 1.5), CF(0, -0.55, 1.35), C(70, 50, 40), Mat.Fabric),
			E(Vector3.new(1.05, 0.5, 1.05), CF(0, 1.3, -0.55), C(255, 150, 0), Mat.SmoothPlastic),
		}
		eyes(t, 0.95, -1.05, 0.25, 0.2)
		return t
	end,
	robot = function(col)
		local cyan = C(80, 230, 255)
		local t = {
			B(Vector3.new(1.6, 1.5, 1.2), CF(0, -0.2, 0), col, Mat.DiamondPlate),
			B(Vector3.new(1.15, 0.9, 1.0), CF(0, 1.0, 0), col, Mat.Metal),
			B(Vector3.new(0.28, 0.14, 0.05), CF(0.25, 1.05, -0.51), cyan, Mat.Neon),
			B(Vector3.new(0.28, 0.14, 0.05), CF(-0.25, 1.05, -0.51), cyan, Mat.Neon),
			CYy(0.6, 0.08, CF(0, 1.75, 0), C(60, 60, 60)),
			S(0.25, CF(0, 2.1, 0), C(255, 60, 60), Mat.Neon),
			B(Vector3.new(0.3, 1.1, 0.3), CF(0.98, -0.2, 0), C(90, 95, 105), Mat.Metal),
			B(Vector3.new(0.3, 1.1, 0.3), CF(-0.98, -0.2, 0), C(90, 95, 105), Mat.Metal),
			CYy(0.3, 0.6, CF(0, -1.1, 0), cyan, Mat.Neon, { light = { range = 8, color = cyan } }),
		}
		return t
	end,
	dragon = function(col)
		local t = {
			E(Vector3.new(1.8, 1.5, 2.4), CF(0, 0, 0.1), col, Mat.SmoothPlastic),
			E(Vector3.new(1.3, 1.1, 1.8), CF(0, -0.2, 0), C(255, 220, 120), Mat.SmoothPlastic),
			E(Vector3.new(1.1, 0.95, 1.4), CF(0, 0.85, -1.3), col, Mat.SmoothPlastic),
			B(Vector3.new(0.15, 0.5, 0.15), CF(0.3, 1.4, -1.1) * CFrame.Angles(math.rad(-25), 0, 0), C(255, 240, 210)),
			B(Vector3.new(0.15, 0.5, 0.15), CF(-0.3, 1.4, -1.1) * CFrame.Angles(math.rad(-25), 0, 0), C(255, 240, 210)),
			E(Vector3.new(0.5, 0.5, 1.8), CF(0, -0.1, 1.7), col, Mat.SmoothPlastic),
			B(Vector3.new(2.2, 0.08, 1.3), CF(1.6, 0.6, 0.1), col:Lerp(C(0, 0, 0), 0.25), Mat.SmoothPlastic, { flap = 1 }),
			B(Vector3.new(2.2, 0.08, 1.3), CF(-1.6, 0.6, 0.1), col:Lerp(C(0, 0, 0), 0.25), Mat.SmoothPlastic, { flap = -1 }),
		}
		eyes(t, 1.0, -1.85, 0.28, 0.22)
		return t
	end,
	ufo = function(col)
		local t = {
			E(Vector3.new(3.4, 0.75, 3.4), CF(0, 0, 0), col, Mat.Metal, { refl = 0.2 }),
			E(Vector3.new(1.7, 1.3, 1.7), CF(0, 0.45, 0), C(170, 230, 255), Mat.Glass, { alpha = 0.45 }),
			S(0.75, CF(0, 0.4, 0), C(110, 230, 110)),
			S(0.2, CF(0.15, 0.5, -0.33), C(10, 10, 10)),
			S(0.2, CF(-0.15, 0.5, -0.33), C(10, 10, 10)),
		}
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			table.insert(t, S(0.28, CF(math.cos(a) * 1.5, -0.08, math.sin(a) * 1.5), Color3.fromHSV(i / 8, 0.7, 1), Mat.Neon))
		end
		return t
	end,
}

function MB.PetSpecs(kind, color)
	local f = PETS[kind]
	return f and f(color) or PETS.gnome(color)
end

----------------------------------------------------------------------
-- РУДНЫЕ ЖИЛЫ, АРТЕФАКТЫ, СЕРДЦЕ (якорные, в мире)
----------------------------------------------------------------------
function MB.OreSpecs(ore, rng)
	local t = {}
	local col = ore.Color
	local glowSpec = ore.Glow and { color = col, range = 12, brightness = 2 } or nil
	if ore.Shape == "crystal" then
		table.insert(t, B(Vector3.new(2.4, 1.2, 2.4), CF(0, -0.4, 0) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), C(90, 88, 92), Mat.Slate))
		for i = 1, 6 do
			local h = rng:NextNumber(2.2, 4.2) * (i == 1 and 1.3 or 1)
			local tilt = CFrame.Angles(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0, 6.28), rng:NextNumber(-0.6, 0.6))
			local w = rng:NextNumber(0.6, 1.0)
			table.insert(t, B(Vector3.new(w, h, w), tilt * CF(0, h / 2 - 0.2, 0) * CFrame.Angles(0, math.rad(45), 0), col, ore.Material,
				{ alpha = ore.Material == Mat.Glass and 0.12 or 0, refl = 0.15, light = (i == 1) and glowSpec or nil, sparkle = (i == 1) and col or nil }))
		end
	elseif ore.Shape == "nugget" then
		table.insert(t, B(Vector3.new(2.6, 2.0, 2.4), CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), 0), C(110, 105, 100), Mat.Slate))
		for i = 1, 6 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 1), rng:NextNumber(-1, 1)).Unit
			table.insert(t, S(rng:NextNumber(0.6, 1.1), CF(dir * 1.25), col, ore.Material, { refl = 0.2, sparkle = (i == 1 and ore.Sparkle) and col or nil, light = (i == 1) and glowSpec or nil }))
		end
	elseif ore.Shape == "fossil" then
		table.insert(t, B(Vector3.new(3.2, 1.4, 2.6), CF(0, -0.3, 0), C(200, 160, 110), Mat.Sandstone))
		table.insert(t, CYz(3.0, 0.35, CF(0, 0.5, 0), col, Mat.Limestone))
		for i = -2, 2 do
			table.insert(t, CYx(1.6, 0.16, CF(0, 0.55, i * 0.55) * CFrame.Angles(0, 0, 0), col, Mat.Limestone))
		end
		table.insert(t, B(Vector3.new(0.8, 0.6, 0.9), CF(0, 0.6, -1.8), col, Mat.Limestone))
	elseif ore.Shape == "candy" then
		table.insert(t, E(Vector3.new(2.6, 1.6, 2.6), CF(0, -0.2, 0), C(95, 55, 30), Mat.SmoothPlastic))
		for i = 1, 6 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.1, 1), rng:NextNumber(-1, 1)).Unit
			local c = (i % 2 == 0) and col or Color3.fromHSV(rng:NextNumber(), 0.6, 1)
			table.insert(t, S(rng:NextNumber(0.6, 1.0), CF(dir * 1.2), c, Mat.Glass, { alpha = 0.1, light = (i == 1) and glowSpec or nil }))
		end
	else -- chunk
		for i = 1, 4 do
			local s = Vector3.new(rng:NextNumber(1.3, 2.2), rng:NextNumber(1.1, 2.0), rng:NextNumber(1.3, 2.2))
			table.insert(t, B(s, CF(rng:NextNumber(-0.6, 0.6), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.6, 0.6)) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6)), col:Lerp(C(0, 0, 0), rng:NextNumber(0, 0.25)), ore.Material, { light = (i == 1) and glowSpec or nil }))
		end
	end
	return t
end

local ARTIFACTS = {
	sock = function(c) return { B(Vector3.new(0.7, 1.6, 0.5), CF(0, 0.4, 0), c, Mat.Fabric), B(Vector3.new(0.7, 0.5, 1.1), CF(0, -0.3, -0.3), c, Mat.Fabric), B(Vector3.new(0.72, 0.3, 0.52), CF(0, 1.1, 0), C(255, 255, 255), Mat.Fabric) } end,
	phone = function(c) return { B(Vector3.new(1.0, 1.8, 0.4), CF(), c), B(Vector3.new(0.8, 0.7, 0.05), CF(0, 0.4, -0.21), C(120, 255, 120), Mat.Neon), CYy(0.8, 0.12, CF(0.35, 1.2, 0), C(30, 30, 30)) } end,
	chest = function(c) return { B(Vector3.new(2, 1.2, 1.3), CF(), c, Mat.WoodPlanks), E(Vector3.new(2, 0.8, 1.3), CF(0, 0.6, 0), c, Mat.WoodPlanks), B(Vector3.new(2.05, 0.2, 1.35), CF(0, 0.3, 0), C(255, 200, 50), Mat.Foil), B(Vector3.new(0.3, 0.4, 0.1), CF(0, 0.3, -0.7), C(255, 200, 50), Mat.Foil) } end,
	bone = function(c) return { CYx(2.4, 0.45, CF(), c, Mat.Limestone), S(0.75, CF(1.25, 0.2, 0), c, Mat.Limestone), S(0.75, CF(1.25, -0.2, 0), c, Mat.Limestone), S(0.75, CF(-1.25, 0.2, 0), c, Mat.Limestone), S(0.75, CF(-1.25, -0.2, 0), c, Mat.Limestone) } end,
	moon = function(c) return { S(2.0, CF(), c, Mat.Slate), S(0.6, CF(0.6, 0.5, -0.6), c:Lerp(C(0, 0, 0), 0.3), Mat.Slate), S(0.5, CF(-0.5, -0.3, -0.75), c:Lerp(C(0, 0, 0), 0.3), Mat.Slate) } end,
	egg = function(c) return { E(Vector3.new(1.4, 1.9, 1.4), CF(), c), S(0.35, CF(0.4, 0.3, -0.5), C(255, 240, 120), Mat.Neon), S(0.3, CF(-0.3, -0.3, -0.55), C(255, 240, 120), Mat.Neon) } end,
	duck = function(c) return { E(Vector3.new(1.4, 1.1, 1.8), CF(), c), S(0.9, CF(0, 0.8, -0.55), c), B(Vector3.new(0.5, 0.18, 0.45), CF(0, 0.7, -1.05), C(255, 130, 0)), S(0.15, CF(0.25, 0.95, -0.9), C(0, 0, 0)), S(0.15, CF(-0.25, 0.95, -0.9), C(0, 0, 0)) } end,
	crown = function(c)
		local t = { CYy(0.6, 1.8, CF(), c, Mat.Foil) }
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			table.insert(t, B(Vector3.new(0.3, 0.7, 0.3), CF(math.cos(a) * 0.8, 0.55, math.sin(a) * 0.8), c, Mat.Foil))
			table.insert(t, S(0.25, CF(math.cos(a) * 0.9, 0.1, math.sin(a) * 0.9), Color3.fromHSV(i / 5, 0.8, 1), Mat.Neon))
		end
		return t
	end,
}

function MB.ArtifactSpecs(def)
	local t = ARTIFACTS[def.Id] and ARTIFACTS[def.Id](def.Color) or { S(1.5, CF(), def.Color) }
	-- мягкое свечение, чтобы находку было видно в стене
	t[1].light = { color = C(255, 240, 180), range = 10, brightness = 1.5 }
	t[1].sparkle = C(255, 240, 180)
	return t
end

function MB.HeartSpecs(color)
	local t = {
		S(4.5, CF(), color, Mat.Neon, { name = "Core", light = { color = color, range = 40, brightness = 3 } }),
	}
	local rng = Random.new(3)
	for i = 1, 10 do
		local h = rng:NextNumber(7, 11)
		local rot = CFrame.Angles(rng:NextNumber(-1.2, 1.2), rng:NextNumber(0, 6.28), rng:NextNumber(-1.2, 1.2))
		table.insert(t, B(Vector3.new(1.5, h, 1.5), rot * CF(0, h / 2, 0) * CFrame.Angles(0, math.rad(45), 0), color, Mat.Glass, { alpha = 0.15, refl = 0.2, name = "Crystal" }))
	end
	table.insert(t, S(24, CF(), color, Mat.ForceField, { name = "Shield", alpha = 0, shadow = false }))
	return t
end

return MB
