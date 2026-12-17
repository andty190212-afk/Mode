-- Detector: Камнеискатель (шкала «тепла», писк, компас, фильтр подделок) и всё вокруг
-- ТОГО САМОГО КАМЕШКА: эффекты находки, подделки (лягушка, утка, конфетти, монеты, дым),
-- доставка в Зал славы, стрелка к пьедесталу.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MB = require(ReplicatedStorage:WaitForChild("ModelBuilder"))

local Detector = { Enabled = false }
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local C = Color3.fromRGB
local CF = CFrame.new
local fmt = Config.Format
local PC = Config.Pebble
local GOLD = C(255, 215, 90)

local UI, Sound, FX
local gauge = {}
local critters = {}

local function attr(n) return player:GetAttribute(n) end

----------------------------------------------------------------------
-- Шкала
----------------------------------------------------------------------
local function buildGauge()
	local K = UI.Kit
	local f = K.panel({ Name = "Detector", Size = UDim2.fromOffset(310, 104), Position = UDim2.fromOffset(12, 170), Visible = false, Parent = UI.Root }, C(70, 60, 30), C(34, 28, 12))
	gauge.frame = f
	gauge.stroke = f:FindFirstChildOfClass("UIStroke")
	gauge.title = K.text({ Size = UDim2.new(1, -90, 0, 22), Position = UDim2.fromOffset(12, 6), Text = "🔎 Камнеискатель", TextSize = 18, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
	local bar = K.new("Frame", { Size = UDim2.new(1, -96, 0, 18), Position = UDim2.fromOffset(12, 32), BackgroundColor3 = C(20, 20, 26), Parent = f }, { K.corner(6) })
	gauge.fill = K.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C(255, 255, 255), Parent = bar }, { K.corner(6) })
	gauge.grad = K.grad(C(90, 170, 255), C(60, 110, 220), 0)
	gauge.grad.Parent = gauge.fill
	for k = 1, 9 do
		K.new("Frame", { Size = UDim2.new(0, 2, 1, 0), Position = UDim2.new(k / 10, -1, 0, 0), BackgroundColor3 = C(20, 20, 26), BackgroundTransparency = 0.3, BorderSizePixel = 0, ZIndex = 3, Parent = bar })
	end
	gauge.status = K.text({ Size = UDim2.new(1, -96, 0, 20), Position = UDim2.fromOffset(12, 54), Text = "", TextSize = 16, Font = K.BODY, TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
	gauge.state = K.text({ Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 78), Text = "", TextSize = 13, Font = K.BODY, TextColor3 = C(220, 210, 180), TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.6, Parent = f })
	-- компас
	local comp = K.new("Frame", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(64, 64), Position = UDim2.new(1, -12, 0, 8), BackgroundColor3 = C(22, 22, 30), Parent = f }, { K.corner(32), K.stroke(C(255, 215, 90), 2) })
	gauge.compass = comp
	gauge.needle = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(60, 60), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Parent = comp })
	K.text({ AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(28, 28), Position = UDim2.new(0.5, 0, 0, -2), Text = "▲", TextSize = 26, TextColor3 = C(255, 90, 70), Parent = gauge.needle })
	gauge.depth = K.text({ AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(60, 16), Position = UDim2.new(0.5, 0, 1, -4), Text = "", TextSize = 12, Font = K.BODY, Parent = comp })
	gauge.lock = K.text({ Size = UDim2.fromScale(1, 1), Text = "🔒\nIII", TextSize = 13, Font = K.BODY, TextColor3 = C(170, 170, 180), Parent = comp })
	gauge.real = K.text({ AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(150, 18), Position = UDim2.new(1, -12, 0, 78), Text = "", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Parent = f })
end

local STATES = {
	hidden = "💎 Камешек спрятан где-то в горе",
	out = "✨ Камешек ОТКОПАН! Ищи столб света",
	carried = "🏃 Камешек несёт: ",
	delivered = "🏆 Найден! Новый спрячется в следующей горе",
	none = "",
}

local function heatText(h)
	if h <= 0 then return "Тишина… ищи на склонах", C(170, 180, 200) end
	if h < 0.25 then return "Холодно", C(120, 180, 255) end
	if h < 0.5 then return "Теплее…", C(255, 230, 120) end
	if h < 0.78 then return "Горячо!", C(255, 160, 60) end
	return "ОЧЕНЬ ГОРЯЧО! Копай здесь!", C(255, 80, 60)
end

local lastBeep = 0
local function updateGauge(now)
	local lvl = math.max(attr("DetectorLevel") or 1, 1)
	local def = Config.Detector[lvl] or Config.Detector[1]
	local heat = attr("DetHeat") or 0
	local sb = UI.SideButtons and UI.SideButtons.Detector
	if sb then
		sb.caption.Text = Detector.Enabled and "ВКЛ [Q]" or "Искатель [Q]"
		sb.button.Rotation = (not Detector.Enabled and heat > 0.3) and math.sin(now * 8) * 7 or 0
	end
	if not Detector.Enabled then return end
	gauge.title.Text = "🔎 " .. def.Name
	gauge.fill.Size = gauge.fill.Size:Lerp(UDim2.fromScale(math.max(heat, 0.015), 1), 0.25)
	local cold, hot = C(90, 170, 255), C(255, 70, 50)
	local col = cold:Lerp(C(255, 220, 80), math.clamp(heat * 2, 0, 1)):Lerp(hot, math.clamp(heat * 2 - 1, 0, 1))
	gauge.grad.Color = ColorSequence.new(col, col:Lerp(C(0, 0, 0), 0.3))
	local txt, tc = heatText(heat)
	gauge.status.Text = txt
	gauge.status.TextColor3 = tc
	local st = workspace:GetAttribute("PebbleState") or "none"
	gauge.state.Text = (STATES[st] or "") .. (st == "carried" and (workspace:GetAttribute("PebbleCarrier") or "") or "")
	-- компас
	local angle = attr("DetAngle")
	if def.Arrow then
		gauge.lock.Visible = false
		gauge.needle.Visible = angle ~= nil
		if angle then
			local l = camera.CFrame.LookVector
			local camA = math.deg(math.atan2(l.X, l.Z))
			gauge.needle.Rotation = camA - angle
			local down = attr("DetDown") or 0
			gauge.depth.Text = down > 1 and ("↓" .. down .. "м") or (down < -1 and ("↑" .. -down .. "м") or "")
		else
			gauge.depth.Text = ""
		end
	else
		gauge.lock.Visible = true
		gauge.needle.Visible = false
		gauge.depth.Text = ""
	end
	local real = attr("DetReal")
	if real == "real" then
		gauge.real.Text = "💎 НАСТОЯЩИЙ!"
		gauge.real.TextColor3 = C(255, 90, 70)
	elseif real == "fake" then
		gauge.real.Text = "🐸 подделка"
		gauge.real.TextColor3 = C(170, 200, 170)
	else
		gauge.real.Text = ""
	end
	-- писк
	if heat > 0 then
		local interval = 1.5 - 1.38 * (heat ^ 0.8)
		if now - lastBeep >= interval then
			lastBeep = now
			Sound.Play("Beep", 0.85 + heat * 0.9, 0.45 + heat * 0.4)
			if gauge.stroke then
				gauge.stroke.Color = col
				gauge.stroke.Thickness = 4
				TweenService:Create(gauge.stroke, TweenInfo.new(0.25), { Thickness = 2, Color = C(15, 15, 22) }):Play()
			end
		end
	end
end

function Detector.Toggle(on)
	if on == nil then on = not Detector.Enabled end
	Detector.Enabled = on
	UI.Flags.detector = true
	gauge.frame.Visible = on
	if on then
		UI.Kit.pop(gauge.frame, 0.8)
		Sound.Play("Beep", 1.3, 0.6)
	else
		Sound.Play("Click", 0.9)
	end
end

----------------------------------------------------------------------
-- Зверушки-подделки и конфетти
----------------------------------------------------------------------
local terrainRP = RaycastParams.new()
terrainRP.FilterType = Enum.RaycastFilterType.Include
terrainRP.FilterDescendantsInstances = { workspace.Terrain }
local function ground(p)
	local res = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), terrainRP)
	return res and res.Position or p
end

local function frogModel()
	local g, dg, w, k = C(90, 200, 80), C(50, 140, 50), C(255, 255, 255), C(20, 20, 20)
	local specs = {
		MB.E(Vector3.new(1.3, 0.85, 1.5), CF(0, 0.5, 0), g),
		MB.E(Vector3.new(1.0, 0.5, 0.9), CF(0, 0.42, -0.15), C(220, 240, 170)),
		MB.S(0.45, CF(0.32, 0.95, -0.45), w), MB.S(0.45, CF(-0.32, 0.95, -0.45), w),
		MB.S(0.22, CF(0.34, 0.98, -0.62), k), MB.S(0.22, CF(-0.34, 0.98, -0.62), k),
		MB.E(Vector3.new(0.5, 0.3, 0.9), CF(0.6, 0.2, 0.35), dg), MB.E(Vector3.new(0.5, 0.3, 0.9), CF(-0.6, 0.2, 0.35), dg),
		MB.E(Vector3.new(0.3, 0.25, 0.5), CF(0.45, 0.15, -0.55), dg), MB.E(Vector3.new(0.3, 0.25, 0.5), CF(-0.45, 0.15, -0.55), dg),
		MB.B(Vector3.new(0.6, 0.06, 0.1), CF(0, 0.55, -0.74), C(200, 60, 60)),
	}
	return MB.Build(specs, true, "Frog", true)
end

local function duckModel()
	local y, o, w, k = C(255, 220, 60), C(255, 140, 30), C(255, 255, 255), C(20, 20, 20)
	local specs = {
		MB.E(Vector3.new(1.3, 1.0, 1.7), CF(0, 0.6, 0.1), y),
		MB.S(0.85, CF(0, 1.35, -0.55), y),
		MB.E(Vector3.new(0.5, 0.18, 0.55), CF(0, 1.27, -1.05), o),
		MB.S(0.2, CF(0.25, 1.5, -0.85), w), MB.S(0.2, CF(-0.25, 1.5, -0.85), w),
		MB.S(0.1, CF(0.27, 1.5, -0.93), k), MB.S(0.1, CF(-0.27, 1.5, -0.93), k),
		MB.E(Vector3.new(0.25, 0.6, 1.0), CF(0.66, 0.7, 0.15), C(240, 200, 40), Enum.Material.SmoothPlastic, { name = "WingR" }),
		MB.E(Vector3.new(0.25, 0.6, 1.0), CF(-0.66, 0.7, 0.15), C(240, 200, 40), Enum.Material.SmoothPlastic, { name = "WingL" }),
		MB.E(Vector3.new(0.4, 0.12, 0.5), CF(0.3, 0.06, 0), o), MB.E(Vector3.new(0.4, 0.12, 0.5), CF(-0.3, 0.06, 0), o),
		MB.E(Vector3.new(0.5, 0.35, 0.4), CF(0, 0.85, 0.95), y),
	}
	return MB.Build(specs, true, "Duck", true)
end

local function spawnCritter(kind, pos)
	local model, _, parts = (kind == "frog" and frogModel or duckModel)()
	local dir = math.random() * math.pi * 2
	local g = ground(pos)
	model.Parent = FX.Folder
	local c = { model = model, parts = parts, kind = kind, t0 = os.clock(), pos = g, dir = dir, start = g }
	MB.Place(parts, CF(g) * CFrame.Angles(0, dir, 0), {})
	table.insert(critters, c)
	return c
end

local function confetti(pos)
	local cols = { C(255, 80, 80), C(255, 210, 60), C(90, 220, 120), C(80, 170, 255), C(220, 110, 255), C(255, 150, 200) }
	for _ = 1, 50 do
		local p = Instance.new("Part")
		p.Size = Vector3.new(0.35, 0.05, 0.2)
		p.Color = cols[math.random(#cols)]
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = CF(pos)
		p.Parent = FX.Folder
		local a = math.random() * math.pi * 2
		local v = Vector3.new(math.cos(a) * (2 + math.random() * 6), 12 + math.random() * 10, math.sin(a) * (2 + math.random() * 6))
		table.insert(critters, { kind = "confetti", part = p, pos = pos, vel = v, t0 = os.clock(), spin = Vector3.new(math.random() * 12, math.random() * 12, math.random() * 12) })
	end
end

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local now = os.clock()
	for n = #critters, 1, -1 do
		local c = critters[n]
		local u = now - c.t0
		local dead = false
		if c.kind == "confetti" then
			c.vel += Vector3.new(0, -26, 0) * dt
			c.vel *= (1 - dt * 1.6)
			c.pos += c.vel * dt
			c.part.CFrame = CF(c.pos) * CFrame.Angles(c.spin.X * u, c.spin.Y * u, c.spin.Z * u)
			c.part.Transparency = math.clamp((u - 2) / 0.6, 0, 1)
			dead = u > 2.6
		elseif c.kind == "frog" then
			-- три прыжка, потом исчезает
			local hop = 0.5
			local k = math.floor(u / hop)
			local f = (u % hop) / hop
			if k >= 4 then
				dead = true
			else
				if c.curHop ~= k then
					if c.curHop and c.fwd and c.curHop < 3 then c.pos = ground(c.pos + c.fwd * 3.2) end
					c.curHop = k
					c.dir += (math.random() - 0.5) * 1.2
					c.fwd = Vector3.new(-math.sin(c.dir), 0, -math.cos(c.dir))
					if k < 3 then Sound.At("Jump", c.pos, 1.3 + math.random() * 0.2, 0.6, 80) end
				end
				if k < 3 then
					local p = c.pos + c.fwd * (3.2 * f) + Vector3.new(0, math.sin(f * math.pi) * 2.4, 0)
					MB.Place(c.parts, CF(p) * CFrame.Angles(0, c.dir, 0) * CFrame.Angles(-math.sin(f * math.pi * 2) * 0.4, 0, 0), {})
				else
					MB.Place(c.parts, CF(c.pos - Vector3.new(0, f * 1.5, 0)) * CFrame.Angles(0, c.dir + f * 6, 0), {})
					for _, e in ipairs(c.parts) do e.part.Transparency = f end
				end
			end
		elseif c.kind == "duck" then
			-- ковыляет, потом взлетает и улетает
			local fwd = Vector3.new(-math.sin(c.dir), 0, -math.cos(c.dir))
			local wing = 0
			local p
			if u < 1.6 then
				p = c.start + fwd * (u * 2.2)
				p = ground(p)
				local waddle = math.sin(u * 14) * 0.2
				MB.Place(c.parts, CF(p + Vector3.new(0, math.abs(math.sin(u * 14)) * 0.15, 0)) * CFrame.Angles(0, c.dir, waddle), {})
			else
				local v = u - 1.6
				p = ground(c.start + fwd * 3.5) + fwd * (v * 9) + Vector3.new(0, v * v * 5 + v * 4, 0)
				wing = math.sin(u * 30) * 0.9
				MB.Place(c.parts, CF(p) * CFrame.Angles(0, c.dir, 0) * CFrame.Angles(0.3, 0, 0), {})
				for _, e in ipairs(c.parts) do
					if e.part.Name == "WingR" then e.part.CFrame = e.part.CFrame * CFrame.Angles(0, 0, wing) end
					if e.part.Name == "WingL" then e.part.CFrame = e.part.CFrame * CFrame.Angles(0, 0, -wing) end
				end
				if v > 2.5 then dead = true end
				if not c.quacked then
					c.quacked = true
					Sound.At("Jump", p, 1.7, 0.8, 90)
					FX.Dust(p, C(255, 240, 200), 4, 0.6)
				end
			end
		end
		if dead then
			if c.model then c.model:Destroy() end
			if c.part then c.part:Destroy() end
			table.remove(critters, n)
		end
	end
end)

local function bubble(pos, text, color)
	local a = FX.AnchorPart(pos + Vector3.new(0, 2, 0))
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 50)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Parent = a
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color or C(255, 255, 255)
	t.TextStrokeTransparency = 0.2
	t.Text = text
	t.Parent = bb
	TweenService:Create(bb, TweenInfo.new(1.6), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(a, 1.7)
end

----------------------------------------------------------------------
-- Эффекты камешка
----------------------------------------------------------------------
local function bigText(title, sub, color)
	local K = UI.Kit
	local holder = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(760, 140), Position = UDim2.fromScale(0.5, 0.34), BackgroundTransparency = 1, ZIndex = 30, Parent = UI.Root })
	local t = K.text({ Size = UDim2.new(1, 0, 0, 80), Text = title, TextSize = 64, TextColor3 = color or GOLD, ZIndex = 31, Parent = holder })
	local s = K.text({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 84), Text = sub or "", TextSize = 28, ZIndex = 31, Parent = holder })
	K.pop(holder, 0.2)
	task.delay(3.2, function()
		TweenService:Create(t, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(s, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		Debris:AddItem(holder, 0.6)
	end)
end

local function slowMo()
	local fov = camera.FieldOfView
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "PebbleCC"
	cc.Saturation = 0
	cc.Brightness = 0
	cc.Parent = Lighting
	TweenService:Create(cc, TweenInfo.new(0.25), { Saturation = 0.6, Brightness = 0.08, TintColor = C(255, 240, 210) }):Play()
	TweenService:Create(camera, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = math.max(fov - 18, 40) }):Play()
	task.delay(1.4, function()
		TweenService:Create(camera, TweenInfo.new(0.8, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { FieldOfView = fov }):Play()
		TweenService:Create(cc, TweenInfo.new(1.2), { Saturation = 0, Brightness = 0, TintColor = C(255, 255, 255) }):Play()
		Debris:AddItem(cc, 1.3)
	end)
end

local fxh = {}
fxh.pebbleUp = function(pos)
	if not FX.Near(pos, 400) then return end
	FX.Sphere(pos, 7, GOLD, 0.7, Enum.Material.Neon)
	FX.Sparks(pos, GOLD, 30, 16)
	FX.Ring(pos, 9, GOLD, 0.6, 0.4)
	Sound.At("Crystal", pos, 1.35, 1, 260)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp and (hrp.Position - pos).Magnitude < 40 then FX.Shake(0.25) end
end
fxh.pebbleReal = function(userId, pos)
	FX.Fireworks(pos + Vector3.new(0, 6, 0), 12)
	FX.Sphere(pos, 16, GOLD, 1.1, Enum.Material.Neon)
	Sound.Play("Crystal", 0.9, 1.2)
	task.delay(0.2, function() Sound.Play("Sell", 1.4, 0.8) end)
	if userId == player.UserId then
		FX.Flash(C(255, 230, 150), 0.65, 1.3)
		FX.Shake(0.8)
		slowMo()
		bigText("💎 ТОТ САМЫЙ КАМЕШЕК!", "Неси его в ЗАЛ СЛАВЫ — иди за золотой стрелкой", GOLD)
	end
end
fxh.pebbleFake = function(pos, kind, userId)
	local mine = userId == player.UserId
	if not FX.Near(pos, 200) then return end
	if kind == "frog" then
		spawnCritter("frog", pos)
		bubble(pos, "🐸 Ква!", C(150, 255, 140))
		Sound.At("Jump", pos, 1.4, 0.8, 90)
	elseif kind == "duck" then
		spawnCritter("duck", pos)
		bubble(pos, "🦆 Кря!", C(255, 230, 120))
	elseif kind == "confetti" then
		confetti(pos + Vector3.new(0, 0.5, 0))
		bubble(pos, "🎉 Сюрприз!", C(255, 180, 230))
		Sound.At("Boom", pos, 2.2, 0.4, 100)
	elseif kind == "coins" then
		local plr = Players:GetPlayerByUserId(userId)
		for k = 1, 10 do
			task.delay(k * 0.05, function()
				FX.FlyTo(pos + Vector3.new(math.random() - 0.5, 0.5, math.random() - 0.5), function() return plr and FX.GetBagPos(plr) or pos end, GOLD, 0.7, true, mine and function() Sound.Play("Collect", 1.5 + k * 0.04, 0.8) end or nil, 0.5)
			end)
		end
		bubble(pos, "🪙 Монетки!", GOLD)
	else
		FX.Dust(pos, C(160, 160, 170), 16, 2.2)
		bubble(pos, "💨 Пф!", C(210, 210, 220))
		Sound.At("Whoosh", pos, 0.8, 0.8, 90)
	end
end
fxh.pebbleDeliver = function(userId, pos)
	FX.Fireworks(pos + Vector3.new(0, 4, 0), 30)
	FX.Sphere(pos, 24, GOLD, 1.4, Enum.Material.Neon)
	FX.Swirl(pos, GOLD)
	if FX.Near(pos, 300) then Sound.At("Boom", pos, 1.2, 1, 300) end
	if userId == player.UserId then
		FX.Flash(C(255, 235, 170), 0.6, 1.2)
		FX.Shake(1)
		FX.FovPunch(10)
	end
end

-- покупка «Метка камешка»: золотой луч в небо и табличка с расстоянием (видит только покупатель)
fxh.pebbleHint = function(pos, seconds)
	seconds = seconds or 45
	local anchor = Instance.new("Part")
	anchor.Name = "PebbleHint"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CF(pos)
	anchor.Parent = FX.Folder
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = GOLD
	beam.Transparency = 0.35
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(220, 2.2, 2.2)
	beam.CFrame = CF(pos + Vector3.new(0, 110, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Parent = anchor
	local hl = Instance.new("Highlight")
	hl.FillColor = GOLD
	hl.OutlineColor = C(255, 255, 255)
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.FillTransparency = 0.2
	hl.Adornee = anchor
	hl.Parent = anchor
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(230, 60)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.Adornee = anchor
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = GOLD
	t.TextStrokeTransparency = 0.1
	t.Parent = bb
	Sound.Play("Collect", 0.8, 1.5)
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local left = seconds - (os.clock() - t0)
		if left <= 0 or not anchor.Parent then
			conn:Disconnect()
			anchor:Destroy()
			return
		end
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local d = hrp and math.floor((hrp.Position - pos).Magnitude) or 0
		t.Text = "📍 ТОТ САМЫЙ КАМЕШЕК\n" .. d .. " м · " .. math.ceil(left) .. " с"
		beam.Transparency = 0.35 + math.sin(os.clock() * 6) * 0.15
	end)
end

function Detector.FX(kind, ...)
	local h = fxh[kind]
	if h then
		h(...)
		return true
	end
	return false
end

function Detector.Notify(kind, a, b, c)
	if kind == "pebbleUp" then
		UI.Popup("✨ Блестящий камешек! Подойди и нажми [F]", GOLD, 26, 0.62)
		return true
	elseif kind == "pebbleFake" then
		local names = { frog = "Это была лягушка", duck = "Это была утка", confetti = "Конфетти!", coins = "Горсть монет", smoke = "Пустышка" }
		UI.Popup("Подделка… " .. (names[a] or "") .. "  +" .. fmt(b) .. " 🪙", C(200, 230, 200), 24, 0.6)
		UI.Coins(b)
		return true
	elseif kind == "pebbleDeliver" then
		local t = string.format("%d:%02d", math.floor(b / 60), b % 60)
		bigText("🏆 КАМЕШЕК ДОСТАВЛЕН!", "+" .. fmt(a) .. " 🪙 · время " .. t .. (c and " · НОВЫЙ РЕКОРД!" or "") .. " · гора сдвинулась на 25%", GOLD)
		task.delay(0.6, function() UI.Coins(a) end)
		Sound.Play("Sell", 1)
		task.delay(0.2, function() Sound.Play("Sell", 1.3) end)
		return true
	end
	return false
end

----------------------------------------------------------------------
-- Стрелка к Залу славы
----------------------------------------------------------------------
local arrow = Instance.new("Model")
arrow.Name = "HallArrow"
local shaft = Instance.new("Part")
shaft.Size = Vector3.new(0.7, 0.35, 2.8)
local head = Instance.new("Part")
head.Size = Vector3.new(1.6, 0.35, 1.6)
for _, p in ipairs({ shaft, head }) do
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = C(255, 225, 110)
	p.Parent = arrow
end

function Detector.Init(deps)
	UI, Sound, FX = deps.UI, deps.Sound, deps.FX
	buildGauge()
	UI.SideButtons.Detector.button.MouseButton1Click:Connect(function() Detector.Toggle() end)
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		updateGauge(now)
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if hrp and attr("CarryingPebble") then
			local hall = PC.HallPos
			local pos = hrp.Position + Vector3.new(0, 7.2 + math.sin(now * 5) * 0.3, 0)
			local to = Vector3.new(hall.X, pos.Y, hall.Z)
			if (to - pos).Magnitude > 2 then
				local cf = CFrame.lookAt(pos, to)
				shaft.CFrame = cf * CF(0, 0, 0.4)
				head.CFrame = cf * CF(0, 0, -1.5) * CFrame.Angles(0, math.rad(45), 0)
				arrow.Parent = FX.Folder
			end
		else
			arrow.Parent = nil
		end
	end)
end

return Detector
