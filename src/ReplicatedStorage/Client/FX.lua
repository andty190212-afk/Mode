-- FX: пыль, осколки, искры, взрывы, лучи, полёт камней в рюкзак, тряска камеры, вспышки.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local FX = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local folder = Instance.new("Folder")
folder.Name = "ClientFX"
folder.Parent = workspace
FX.Folder = folder

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local gui = Instance.new("ScreenGui")
gui.Name = "FXGui"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")
local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = Color3.new(1, 1, 1)
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = gui

local function anchorPart(pos, size)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size or Vector3.one
	p.CFrame = typeof(pos) == "CFrame" and pos or CFrame.new(pos)
	p.Parent = folder
	return p
end
FX.AnchorPart = anchorPart

local function near(pos, dist)
	return (camera.CFrame.Position - pos).Magnitude < (dist or 260)
end
FX.Near = near

----------------------------------------------------------------------
-- Тряска камеры
----------------------------------------------------------------------
local trauma = 0
function FX.Shake(amount)
	trauma = math.min(trauma + amount, 3)
end
RunService:BindToRenderStep("MountainShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if trauma <= 0.001 then trauma = 0 return end
	local t = os.clock() * 28
	local k = trauma * trauma * 0.012
	camera.CFrame = camera.CFrame * CFrame.Angles(math.noise(t, 1) * k, math.noise(t, 2) * k, math.noise(t, 3) * k * 0.6)
		+ Vector3.new(math.noise(t, 4), math.noise(t, 5), math.noise(t, 6)) * trauma * 0.25
	trauma = math.max(trauma - dt * 2.2, 0)
end)

function FX.Flash(color, strength, time)
	flash.BackgroundColor3 = color or Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1 - (strength or 0.6)
	TweenService:Create(flash, TweenInfo.new(time or 0.5), { BackgroundTransparency = 1 }):Play()
end

function FX.FovPunch(amount)
	local base = 70
	camera.FieldOfView = base + amount
	TweenService:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = base }):Play()
end

----------------------------------------------------------------------
-- Частицы
----------------------------------------------------------------------
local function emitter(parent, props)
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	for k, v in pairs(props) do pe[k] = v end
	pe.Parent = parent
	return pe
end

function FX.Dust(pos, color, amount, scale)
	if not near(pos) then return end
	scale = scale or 1
	local a = anchorPart(pos)
	local pe = emitter(a, {
		Texture = SMOKE,
		Color = ColorSequence.new(color:Lerp(Color3.fromRGB(205, 195, 178), 0.45)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.6, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2 * scale), NumberSequenceKeypoint.new(1, 4.5 * scale) }),
		Lifetime = NumberRange.new(0.7, 1.6),
		Speed = NumberRange.new(4 * scale, 10 * scale),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 4,
		Acceleration = Vector3.new(0, 2, 0),
		RotSpeed = NumberRange.new(-60, 60),
		Rotation = NumberRange.new(0, 360),
		LightInfluence = 1,
	})
	pe:Emit(amount)
	Debris:AddItem(a, 2.5)
end

function FX.Sparks(pos, color, amount, speed)
	if not near(pos) then return end
	local a = anchorPart(pos)
	local pe = emitter(a, {
		Texture = SPARK,
		Color = ColorSequence.new(color),
		LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.3, 0.7),
		Speed = NumberRange.new(speed or 10, (speed or 10) * 2),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Acceleration = Vector3.new(0, -25, 0),
	})
	pe:Emit(amount)
	Debris:AddItem(a, 1.5)
end

function FX.Fire(pos, color, amount, size)
	local a = anchorPart(pos)
	local pe = emitter(a, {
		Texture = FIRE,
		Color = ColorSequence.new(color or Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 70, 20)),
		LightEmission = 0.9,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size or 4), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.4, 0.9),
		Speed = NumberRange.new(8, 22),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 5,
	})
	pe:Emit(amount)
	Debris:AddItem(a, 1.5)
end

----------------------------------------------------------------------
-- Осколки (физические, клиентские)
----------------------------------------------------------------------
local debrisCount = 0
local MAX_DEBRIS = 80
function FX.Debris(pos, color, count, size, power, material)
	if not near(pos, 200) then return end
	for _ = 1, count do
		if debrisCount >= MAX_DEBRIS then return end
		debrisCount += 1
		local d = Instance.new("Part")
		local s = size * (0.6 + math.random() * 0.7)
		d.Size = Vector3.new(s, s * (0.5 + math.random() * 0.4), s * (0.7 + math.random() * 0.5))
		d.Color = color:Lerp(Color3.new(0, 0, 0), math.random() * 0.2)
		d.Material = material or Enum.Material.Slate
		d.CFrame = CFrame.new(pos + Vector3.new(math.random() - 0.5, math.random() * 0.5, math.random() - 0.5) * 2) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		d.CanQuery = false
		d.CanTouch = false
		pcall(function() d.CollisionGroup = "Loot" end)
		d.Parent = folder
		local p = power or 1
		d.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 34 * p, (14 + math.random() * 22) * p, (math.random() - 0.5) * 34 * p)
		d.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 30
		task.delay(1.2 + math.random() * 0.6, function()
			TweenService:Create(d, TweenInfo.new(0.35), { Size = d.Size * 0.1, Transparency = 1 }):Play()
			task.delay(0.4, function()
				debrisCount -= 1
				d:Destroy()
			end)
		end)
	end
end

-- Разлёт модели (руда раскололась)
function FX.Shatter(model, power)
	if not model or not model.Parent then return end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 1 and debrisCount < MAX_DEBRIS then
			debrisCount += 1
			local c = p:Clone()
			for _, ch in ipairs(c:GetChildren()) do
				if not ch:IsA("SpecialMesh") then ch:Destroy() end
			end
			c.Anchored = false
			c.CanCollide = true
			c.CanQuery = false
			pcall(function() c.CollisionGroup = "Loot" end)
			c.Size = c.Size * 0.7
			c.Parent = folder
			local away = (p.Position - model:GetPivot().Position)
			away = away.Magnitude > 0.01 and away.Unit or Vector3.yAxis
			c.AssemblyLinearVelocity = (away * 25 + Vector3.new(0, 25, 0)) * (power or 1)
			c.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 25
			task.delay(1.4, function()
				TweenService:Create(c, TweenInfo.new(0.4), { Size = c.Size * 0.05, Transparency = 1 }):Play()
				task.delay(0.45, function()
					debrisCount -= 1
					c:Destroy()
				end)
			end)
		end
	end
end

----------------------------------------------------------------------
-- Кольца, взрывы, лучи
----------------------------------------------------------------------
function FX.Ring(pos, radius, color, time, thickness)
	if not near(pos, 400) then return end
	local r = anchorPart(CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(thickness or 0.4, 1, 1))
	r.Shape = Enum.PartType.Cylinder
	r.Material = Enum.Material.Neon
	r.Color = color
	r.Transparency = 0.2
	TweenService:Create(r, TweenInfo.new(time or 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(thickness or 0.4, radius * 2, radius * 2), Transparency = 1 }):Play()
	Debris:AddItem(r, (time or 0.6) + 0.1)
end

function FX.Sphere(pos, radius, color, time, material)
	local s = anchorPart(pos, Vector3.one)
	s.Shape = Enum.PartType.Ball
	s.Material = material or Enum.Material.ForceField
	s.Color = color
	s.Transparency = 0
	TweenService:Create(s, TweenInfo.new(time or 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 2, Transparency = 1 }):Play()
	Debris:AddItem(s, (time or 0.8) + 0.1)
end

function FX.Explosion(pos, radius)
	local e = Instance.new("Explosion")
	e.Position = pos
	e.BlastRadius = 0
	e.BlastPressure = 0
	e.DestroyJointRadiusPercent = 0
	e.ExplosionType = Enum.ExplosionType.NoCraters
	e.Parent = workspace
	FX.Fire(pos, nil, 30, radius * 0.6)
	FX.Dust(pos, Color3.fromRGB(120, 110, 100), 25, radius / 5)
	FX.Ring(pos, radius * 1.6, Color3.fromRGB(255, 200, 120), 0.5, 0.6)
	local dist = (camera.CFrame.Position - pos).Magnitude
	FX.Shake(math.clamp(radius / 6 - dist / 80, 0, 1.6))
end

function FX.Beam(fromPos, toPos, color, width, time)
	local len = (toPos - fromPos).Magnitude
	if len < 0.1 then return end
	local b = anchorPart(CFrame.lookAt((fromPos + toPos) / 2, toPos) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(len, width, width))
	b.Shape = Enum.PartType.Cylinder
	b.Material = Enum.Material.Neon
	b.Color = color
	b.Transparency = 0
	local core = b:Clone()
	core.Color = Color3.new(1, 1, 1)
	core.Size = Vector3.new(len, width * 0.4, width * 0.4)
	core.Parent = folder
	TweenService:Create(b, TweenInfo.new(time or 0.15), { Transparency = 1, Size = Vector3.new(len, width * 0.2, width * 0.2) }):Play()
	TweenService:Create(core, TweenInfo.new(time or 0.15), { Transparency = 1 }):Play()
	Debris:AddItem(b, (time or 0.15) + 0.05)
	Debris:AddItem(core, (time or 0.15) + 0.05)
end

function FX.BlackHole(pos, radius, time)
	local orb = anchorPart(pos, Vector3.one * 0.5)
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = Color3.new(0, 0, 0)
	orb.Transparency = 0
	local disk = anchorPart(CFrame.new(pos) * CFrame.Angles(math.rad(70), 0, math.rad(90)), Vector3.new(0.1, 1, 1))
	disk.Shape = Enum.PartType.Cylinder
	disk.Material = Enum.Material.Neon
	disk.Color = Color3.fromRGB(255, 140, 60)
	disk.Transparency = 0.3
	local pe = emitter(orb, {
		Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(190, 110, 255)), LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.5, 0.8), Speed = NumberRange.new(-radius * 2, -radius * 1.5),
		SpreadAngle = Vector2.new(180, 180), Rate = 120,
	})
	pe.EmissionDirection = Enum.NormalId.Top
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 80, 255)
	light.Range = radius * 2
	light.Brightness = 4
	light.Parent = orb
	TweenService:Create(orb, TweenInfo.new(time * 0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 0.5 }):Play()
	TweenService:Create(disk, TweenInfo.new(time * 0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.new(0.1, radius * 1.4, radius * 1.4) }):Play()
	local spin = RunService.RenderStepped:Connect(function(dt)
		disk.CFrame = disk.CFrame * CFrame.Angles(dt * 8, 0, 0)
	end)
	task.delay(time, function()
		spin:Disconnect()
		TweenService:Create(orb, TweenInfo.new(0.2), { Size = Vector3.one * 0.1 }):Play()
		TweenService:Create(disk, TweenInfo.new(0.2), { Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 1 }):Play()
		FX.Flash(Color3.fromRGB(150, 80, 255), 0.25, 0.4)
		Debris:AddItem(orb, 0.3)
		Debris:AddItem(disk, 0.3)
	end)
	FX.Shake(0.8)
end

-- Брошенный предмет по дуге (динамит)
function FX.Throw(fromPos, toPos, time, color)
	local stick = anchorPart(fromPos, Vector3.new(0.4, 1.4, 0.4))
	stick.Transparency = 0
	stick.Color = color or Color3.fromRGB(200, 35, 35)
	stick.Material = Enum.Material.SmoothPlastic
	local sp = Instance.new("Sparkles")
	sp.SparkleColor = Color3.fromRGB(255, 200, 80)
	sp.Parent = stick
	local t0 = os.clock()
	local mid = (fromPos + toPos) / 2 + Vector3.new(0, (toPos - fromPos).Magnitude * 0.35 + 4, 0)
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local u = math.clamp((os.clock() - t0) / time, 0, 1)
		local p = fromPos * ((1 - u) ^ 2) + mid * (2 * (1 - u) * u) + toPos * (u * u)
		stick.CFrame = CFrame.new(p) * CFrame.Angles(u * 12, u * 7, 0)
		if u >= 1 then
			conn:Disconnect()
			stick:Destroy()
		end
	end)
end

function FX.Meteor(from, to, time)
	local m = anchorPart(from, Vector3.one * 8)
	m.Shape = Enum.PartType.Ball
	m.Transparency = 0
	m.Material = Enum.Material.CrackedLava
	m.Color = Color3.fromRGB(160, 70, 255)
	local fire = Instance.new("Fire")
	fire.Size = 25
	fire.Heat = 25
	fire.Color = Color3.fromRGB(200, 120, 255)
	fire.SecondaryColor = Color3.fromRGB(90, 20, 180)
	fire.Parent = m
	local l = Instance.new("PointLight")
	l.Range = 60
	l.Brightness = 5
	l.Color = Color3.fromRGB(190, 110, 255)
	l.Parent = m
	local trail = emitter(m, {
		Texture = SMOKE, Rate = 60, Color = ColorSequence.new(Color3.fromRGB(90, 70, 120)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 14) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1.5, 2.5), Speed = NumberRange.new(0, 2),
	})
	trail.Rate = 60
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local u = math.clamp((os.clock() - t0) / time, 0, 1)
		m.CFrame = CFrame.new(from:Lerp(to, u * u))
		if u >= 1 then
			conn:Disconnect()
			m:Destroy()
			FX.Explosion(to, 16)
			FX.Flash(Color3.fromRGB(220, 180, 255), 0.4, 0.6)
		end
	end)
end

function FX.Fireworks(center, count)
	for i = 1, count do
		task.delay(i * 0.18, function()
			local pos = center + Vector3.new(math.random(-60, 60), 70 + math.random(0, 50), math.random(-60, 60))
			local col = Color3.fromHSV(math.random(), 0.8, 1)
			local a = anchorPart(pos)
			local pe = emitter(a, {
				Texture = SPARK, Color = ColorSequence.new(col), LightEmission = 1,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 0) }),
				Lifetime = NumberRange.new(1.2, 2), Speed = NumberRange.new(30, 45),
				SpreadAngle = Vector2.new(180, 180), Drag = 2, Acceleration = Vector3.new(0, -12, 0),
			})
			pe:Emit(80)
			local l = Instance.new("PointLight")
			l.Color = col
			l.Range = 50
			l.Brightness = 3
			l.Parent = a
			TweenService:Create(l, TweenInfo.new(1.2), { Brightness = 0 }):Play()
			Debris:AddItem(a, 2.5)
		end)
	end
end

----------------------------------------------------------------------
-- Полёт камней в рюкзак (по дуге, пачкой за кадр)
----------------------------------------------------------------------
local flying = {}
FX.GetBagPos = function(plr)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root and root.Position + Vector3.new(0, 1, 0)
end

function FX.FlyTo(fromPos, targetFn, color, size, gem, onArrive, duration)
	if #flying > 90 then
		if onArrive then onArrive() end
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.one * math.clamp(size or 0.8, 0.4, 2)
	p.Color = color
	p.Material = gem and Enum.Material.Neon or Enum.Material.Slate
	p.CFrame = CFrame.new(fromPos)
	p.Parent = folder
	local to = targetFn() or fromPos
	local up = math.clamp((to - fromPos).Magnitude * 0.35, 3, 18)
	table.insert(flying, {
		part = p, base = p.Size, from = fromPos, target = targetFn, up = up, t0 = os.clock(),
		dur = duration or (0.35 + math.random() * 0.2), done = onArrive, spin = Vector3.new(math.random(), math.random(), math.random()) * 12,
	})
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for i = #flying, 1, -1 do
		local f = flying[i]
		local u = math.clamp((now - f.t0) / f.dur, 0, 1)
		local to = f.target() or f.from
		local mid = (f.from + to) / 2 + Vector3.new(0, f.up, 0)
		local e = u * u * (3 - 2 * u)
		local pos = f.from * ((1 - e) ^ 2) + mid * (2 * (1 - e) * e) + to * (e * e)
		f.part.CFrame = CFrame.new(pos) * CFrame.Angles(f.spin.X * u, f.spin.Y * u, f.spin.Z * u)
		f.part.Transparency = u > 0.85 and (u - 0.85) / 0.15 or 0
		f.part.Size = f.base * (1 - u * 0.6)
		if u >= 1 then
			f.part:Destroy()
			table.remove(flying, i)
			if f.done then task.spawn(f.done) end
		end
	end
end)

function FX.Swirl(pos, color)
	local a = anchorPart(pos)
	local pe = emitter(a, {
		Texture = SPARK, Color = ColorSequence.new(color), LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(1, 1.6), Speed = NumberRange.new(6, 12),
		SpreadAngle = Vector2.new(180, 30), Acceleration = Vector3.new(0, 10, 0),
	})
	pe:Emit(60)
	Debris:AddItem(a, 2)
end

return FX
