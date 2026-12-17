-- Ambient: живой мир. Краны поворачиваются, шестерни крутятся, по конвейеру едут камни,
-- фонари загораются ночью, Сердце пульсирует, трещины мерцают, погода под биом.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Amb = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local cranes, gears, blinks, nightLights = {}, {}, {}, {}
local function scan()
	local world = workspace:FindFirstChild("World")
	if not world then return false end
	table.clear(cranes)
	table.clear(gears)
	table.clear(blinks)
	table.clear(nightLights)
	for _, d in ipairs(world:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("Rotate") and d.PrimaryPart then
			table.insert(cranes, { model = d, pivot = d:GetPivot(), phase = math.random() * 6 })
		elseif d:IsA("BasePart") then
			if d:GetAttribute("SpinGear") then table.insert(gears, { part = d, base = d.CFrame, dir = d:GetAttribute("SpinGear") }) end
			if d:GetAttribute("Blink") then table.insert(blinks, d) end
			if d:GetAttribute("NightLight") then table.insert(nightLights, d) end
		end
	end
	Amb.Night = nil
	return #cranes > 0
end

-- камни на конвейере
local belt
local rocks = {}
local pending = 0
function Amb.ConveyorBurst(stones)
	pending = math.min(pending + math.clamp(math.ceil(math.log10(stones + 1) * 4), 2, 14), 30)
end

local function spawnRock()
	if not belt or #rocks > 40 then return end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = true
	local s = 0.8 + math.random() * 1.2
	p.Size = Vector3.new(s, s * 0.8, s)
	p.Material = Enum.Material.Slate
	p.Color = Color3.fromRGB(125, 120, 112):Lerp(Color3.fromRGB(90, 85, 80), math.random())
	p.Parent = workspace
	table.insert(rocks, { part = p, u = 0, x = (math.random() - 0.5) * 3.5, rot = math.random() * 6 })
end

-- погода
local weatherPart = Instance.new("Part")
weatherPart.Anchored = true
weatherPart.CanCollide = false
weatherPart.CanQuery = false
weatherPart.CanTouch = false
weatherPart.Transparency = 1
weatherPart.Size = Vector3.new(90, 1, 90)
weatherPart.Parent = workspace
local weather = Instance.new("ParticleEmitter")
weather.Parent = weatherPart
weather.Rate = 0

local WEATHER = {
	snow = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.new(1, 1, 1)), Rate = 140, Size = NumberSequence.new(0.35), Speed = NumberRange.new(6, 9), Lifetime = NumberRange.new(5, 7), Acc = Vector3.new(2, 0, 1), Light = 0.3, Dir = Enum.NormalId.Bottom },
	embers = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 140, 40)), Rate = 50, Size = NumberSequence.new(0.3), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(4, 6), Acc = Vector3.new(1, 3, 0), Light = 1, Dir = Enum.NormalId.Bottom },
	dust = { Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(230, 200, 160)), Rate = 12, Size = NumberSequence.new(6), Speed = NumberRange.new(4, 6), Lifetime = NumberRange.new(5, 7), Acc = Vector3.new(6, 0, 2), Light = 0, Dir = Enum.NormalId.Bottom, Alpha = 0.85 },
	sparkle = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(210, 170, 255), Color3.fromRGB(150, 220, 255)), Rate = 40, Size = NumberSequence.new(0.4), Speed = NumberRange.new(0.5, 1.5), Lifetime = NumberRange.new(4, 6), Acc = Vector3.new(0, -0.5, 0), Light = 1, Dir = Enum.NormalId.Bottom },
	sprinkles = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 150)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(120, 220, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 230, 90)) }), Rate = 60, Size = NumberSequence.new(0.3), Speed = NumberRange.new(5, 8), Lifetime = NumberRange.new(5, 7), Acc = Vector3.new(0, -2, 0), Light = 0.6, Dir = Enum.NormalId.Bottom },
	pollen = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 250, 200)), Rate = 15, Size = NumberSequence.new(0.2), Speed = NumberRange.new(0.3, 1), Lifetime = NumberRange.new(5, 8), Acc = Vector3.new(0.5, 0.2, 0.3), Light = 0.5, Dir = Enum.NormalId.Bottom },
}

local function applyWeather()
	local w = WEATHER[workspace:GetAttribute("Weather") or "pollen"] or WEATHER.pollen
	weather.Texture = w.Texture
	weather.Color = w.Color
	weather.Rate = w.Rate
	weather.Size = w.Size
	weather.Speed = w.Speed
	weather.Lifetime = w.Lifetime
	weather.Acceleration = w.Acc
	weather.LightEmission = w.Light
	weather.EmissionDirection = w.Dir
	weather.Transparency = NumberSequence.new(w.Alpha or 0.1)
	weather.SpreadAngle = Vector2.new(20, 20)
end
workspace:GetAttributeChangedSignal("Weather"):Connect(applyWeather)
applyWeather()

task.spawn(function()
	for _ = 1, 60 do
		if scan() then break end
		task.wait(1)
	end
	belt = workspace:WaitForChild("ConveyorBelt", 60)
end)

local spawnAcc = 0
RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	-- краны
	for _, c in ipairs(cranes) do
		local ang = math.sin(now * 0.07 + c.phase) * 1.1
		local p = c.pivot
		c.model:PivotTo(CFrame.new(p.Position) * CFrame.Angles(0, ang, 0) * p.Rotation)
	end
	for _, g in ipairs(gears) do
		g.part.CFrame = g.base * CFrame.Angles(now * 3 * g.dir, 0, 0)
	end
	for _, b in ipairs(blinks) do
		b.Transparency = (math.floor(now * 1.5) % 2 == 0) and 0 or 0.8
	end
	-- ночные фонари
	local night = Lighting.ClockTime > 18 or Lighting.ClockTime < 6.3
	if night ~= Amb.Night then
		Amb.Night = night
		for _, l in ipairs(nightLights) do
			local pl = l:FindFirstChildOfClass("PointLight")
			if pl then pl.Enabled = night end
			l.Material = night and Enum.Material.Neon or Enum.Material.Glass
		end
	end
	-- конвейер
	if belt then
		spawnAcc += dt
		local interval = pending > 0 and 0.12 or 1.4
		if spawnAcc >= interval then
			spawnAcc = 0
			if pending > 0 then pending -= 1 end
			spawnRock()
		end
		local a = (belt.CFrame * CFrame.new(0, 0.9, belt.Size.Z / 2)).Position
		local b = (belt.CFrame * CFrame.new(0, 0.9, -belt.Size.Z / 2)).Position
		local right = belt.CFrame.RightVector
		for i = #rocks, 1, -1 do
			local r = rocks[i]
			r.u += dt * 9 / belt.Size.Z
			if r.u >= 1 then
				r.part:Destroy()
				table.remove(rocks, i)
			else
				r.part.CFrame = CFrame.new(a:Lerp(b, r.u) + right * r.x) * CFrame.Angles(0, r.rot, 0)
			end
		end
	end
	-- Сердце
	local heart = workspace:FindFirstChild("Heart")
	if heart then
		local core = heart:FindFirstChild("Core")
		if core then
			local hpRatio = (workspace:GetAttribute("HeartHP") or 1) / math.max(workspace:GetAttribute("HeartMaxHP") or 1, 1)
			local speed = 2 + (1 - hpRatio) * 6
			local beat = math.abs(math.sin(now * speed)) ^ 6
			local light = core:FindFirstChildOfClass("PointLight")
			if light then light.Brightness = 2 + beat * 4 end
			core.Size = Vector3.one * (4.5 + beat * 0.8)
		end
	end
	-- трещины
	local wp = workspace:FindFirstChild("WeakPoints")
	if wp then
		local a = 0.15 + (math.sin(now * 6) + 1) * 0.2
		for _, m in ipairs(wp:GetChildren()) do
			for _, p in ipairs(m:GetChildren()) do
				if p.Name == "Crack" then p.Transparency = a end
			end
		end
	end
	-- погода следует за камерой
	weatherPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 30, 0))
	-- маяк ярче, когда рюкзак полон
	local beacon = workspace:FindFirstChild("Beacon")
	if beacon then
		local full = (player:GetAttribute("BagCount") or 0) >= (player:GetAttribute("Capacity") or 1)
		beacon.Transparency = full and (0.55 + math.sin(now * 5) * 0.15) or 0.88
	end
end)

-- табличка стройки
task.spawn(function()
	local sign = workspace:WaitForChild("SiteSign", 60)
	local label = sign and sign:FindFirstChildWhichIsA("BillboardGui", true)
	local text = label and label:FindFirstChild("Text")
	while text do
		local p = workspace:GetAttribute("MoveProgress") or 0
		local shield = workspace:GetAttribute("HeartShield")
		text.Text = "🏗 НОВОЕ МЕСТО ДЛЯ ГОРЫ\nперенесено " .. math.floor(p * 100) .. "%" .. (shield == false and " — СЕРДЦЕ УЯЗВИМО!" or "")
		task.wait(1)
	end
end)

return Amb
