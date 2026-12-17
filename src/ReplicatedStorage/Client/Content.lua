-- Content: задания дня (окно 📜), сундуки (анимация открытия), звездопад, «Сила горы», Золотой жук.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Content = { Handlers = {} }
local player = Players.LocalPlayer
local C = Color3.fromRGB
local UI, FX, Sound, K
local fxFolder

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do p[k] = v end
	return p
end

local function near(pos, d)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return not hrp or (hrp.Position - pos).Magnitude < (d or 260)
end

----------------------------------------------------------------------
-- Задания дня
----------------------------------------------------------------------
local QC = Config.Quests
local DIFF = { { "ЛЁГКОЕ", C(130, 230, 130) }, { "СРЕДНЕЕ", C(255, 210, 90) }, { "СЛОЖНОЕ", C(255, 120, 110) } }
local qWin, qCards, qTimer, qBonus = nil, {}, nil, nil

local function poolDef(key)
	for _, d in ipairs(QC.Pool) do
		if d.Key == key then return d end
	end
	return nil
end

local function parseQuests()
	local list = {}
	for entry in string.gmatch(player:GetAttribute("Quests") or "", "[^;]+") do
		local k, g, p, d = string.match(entry, "^(%a+),(%d+),(%d+),(%d)$")
		if k then table.insert(list, { key = k, goal = tonumber(g), progress = tonumber(p), done = d == "1" }) end
	end
	return list
end

-- та же «база прогресса», что и на сервере (PD.ProgressBase)
local function progressBase()
	local n = math.max(workspace:GetAttribute("MountainNumber") or 1, 1)
	local base = Config.CompletionRewardFor(n)
	local nxt = Config.Tools[(player:GetAttribute("ToolTier") or 1) + 1]
	if nxt then base = math.max(base, nxt.Price) end
	return base
end

local function buildQuests()
	qWin = UI.Window("Quests", 560, 420, "📜 ЗАДАНИЯ ДНЯ", C(70, 55, 30), C(38, 30, 16))
	qTimer = K.text({ Size = UDim2.new(1, -40, 0, 20), Position = UDim2.fromOffset(20, 52), Text = "", TextSize = 15, Font = K.BODY, TextColor3 = C(240, 220, 170), TextXAlignment = Enum.TextXAlignment.Left, Parent = qWin })
	for i = 1, 3 do
		local card = K.new("Frame", { Size = UDim2.new(1, -40, 0, 86), Position = UDim2.fromOffset(20, 80 + (i - 1) * 96), BackgroundColor3 = C(60, 50, 34), Parent = qWin }, { K.corner(14), K.stroke(C(20, 15, 8), 2) })
		local icon = K.text({ Size = UDim2.fromOffset(60, 60), Position = UDim2.fromOffset(10, 13), Text = "?", TextSize = 40, Parent = card })
		local diff = K.text({ Size = UDim2.fromOffset(120, 16), Position = UDim2.fromOffset(80, 8), Text = DIFF[i][1], TextSize = 13, TextColor3 = DIFF[i][2], TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		local label = K.text({ Size = UDim2.new(1, -230, 0, 24), Position = UDim2.fromOffset(80, 24), Text = "", TextSize = 18, Font = K.BODY, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Parent = card })
		local bar = K.new("Frame", { Size = UDim2.new(1, -230, 0, 18), Position = UDim2.fromOffset(80, 56), BackgroundColor3 = C(22, 18, 12), Parent = card }, { K.corner(7) })
		local fill = K.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C(255, 255, 255), Parent = bar }, { K.corner(7), K.grad(C(255, 220, 110), C(220, 140, 30)) })
		local ptext = K.text({ Size = UDim2.fromScale(1, 1), Text = "", TextSize = 13, Font = K.BODY, ZIndex = 3, Parent = bar })
		local reward = K.text({ AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(130, 40), Position = UDim2.new(1, -12, 0.5, 0), Text = "", TextSize = 22, TextColor3 = K.GOLD, TextXAlignment = Enum.TextXAlignment.Right, Parent = card })
		qCards[i] = { card = card, icon = icon, diff = diff, label = label, fill = fill, ptext = ptext, reward = reward }
	end
	qBonus = K.text({ Size = UDim2.new(1, -40, 0, 36), Position = UDim2.new(0, 20, 1, -46), Text = "", TextSize = 18, TextColor3 = C(200, 255, 170), TextWrapped = true, Parent = qWin })
end

local function refreshQuests()
	local list = parseQuests()
	local base = progressBase()
	local done = 0
	for i, c in ipairs(qCards) do
		local q = list[i]
		local d = q and poolDef(q.key)
		if q and d then
			c.icon.Text = q.done and "✅" or d.Icon
			c.label.Text = string.format(d.Text, Config.Format(q.goal))
			c.fill.Size = UDim2.fromScale(math.clamp(q.progress / math.max(q.goal, 1), 0, 1), 1)
			c.ptext.Text = q.done and "ВЫПОЛНЕНО" or (Config.Format(q.progress) .. " / " .. Config.Format(q.goal))
			c.reward.Text = q.done and "✔" or ("+$" .. Config.Format(math.floor(base * QC.Reward[i])))
			c.card.BackgroundColor3 = q.done and C(48, 78, 44) or C(60, 50, 34)
			if q.done then done += 1 end
		else
			c.icon.Text = "⏳"
			c.label.Text = "Загрузка…"
			c.ptext.Text = ""
			c.reward.Text = ""
		end
	end
	if player:GetAttribute("QuestBonus") == 1 then
		qBonus.Text = "🏆 Все задания выполнены! Новые — завтра."
	else
		qBonus.Text = "Выполни все три: бонус +$" .. Config.Format(math.floor(base * QC.AllBonus))
	end
	local sb = UI.SideButtons and UI.SideButtons.Quests
	if sb then sb.caption.Text = "Задания " .. done .. "/3" end
end

----------------------------------------------------------------------
-- Сундук: крышка откидывается, из него бьёт свет и сыплются монеты
----------------------------------------------------------------------
Content.Handlers.chestOpen = function(pos, tier, userId)
	if not near(pos) then return end
	local def = Config.Chests[tier] or Config.Chests[1]
	local base = CFrame.new(pos) * CFrame.Angles(0, math.random() * 6.28, 0)
	local m = Instance.new("Model")
	m.Name = "ChestOpenFX"
	part({ Size = Vector3.new(3.4, 1.8, 2.3), CFrame = base * CFrame.new(0, 0.9, 0), Color = def.Body, Material = def.Material, Parent = m })
	local hinge = base * CFrame.new(0, 1.8, 1.15)
	local lid = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 2.3, 2.3), CFrame = base * CFrame.new(0, 1.8, 0), Color = def.Body, Material = def.Material, Parent = m })
	local lidOffset = hinge:ToObjectSpace(lid.CFrame)
	local glow = part({ Size = Vector3.new(3, 0.2, 1.9), CFrame = base * CFrame.new(0, 1.75, 0), Color = C(255, 230, 140), Material = Enum.Material.Neon, Parent = m })
	local beam = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 2.2, 2.2), CFrame = base * CFrame.new(0, 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = C(255, 225, 130), Material = Enum.Material.Neon, Transparency = 0.35, Parent = m })
	local light = Instance.new("PointLight")
	light.Color = C(255, 220, 140)
	light.Range = 22
	light.Brightness = 4
	light.Parent = glow
	m.Parent = fxFolder
	-- крышка открывается рывком
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local u = math.clamp((os.clock() - t0) / 0.35, 0, 1)
		local e = 1 - (1 - u) ^ 3
		lid.CFrame = hinge * CFrame.Angles(-e * 1.9, 0, 0) * lidOffset
		if u >= 1 then conn:Disconnect() end
	end)
	TweenService:Create(beam, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Size = Vector3.new(26, 2.2, 2.2), CFrame = base * CFrame.new(0, 15, 0) * CFrame.Angles(0, 0, math.pi / 2) }):Play()
	task.delay(1.6, function()
		for _, p in ipairs(m:GetChildren()) do
			if p:IsA("BasePart") then TweenService:Create(p, TweenInfo.new(0.6), { Transparency = 1 }):Play() end
		end
	end)
	Debris:AddItem(m, 2.4)
	-- монеты фонтаном
	for i = 1, 10 + tier * 5 do
		task.delay(i * 0.03, function()
			local coin = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 1, 1), Color = C(255, 210, 60), Material = Enum.Material.Foil,
				CFrame = base * CFrame.new(0, 2, 0), Anchored = false, CanCollide = true, Parent = fxFolder })
			pcall(function() coin.CollisionGroup = "Loot" end)
			local a = math.random() * math.pi * 2
			coin.AssemblyLinearVelocity = Vector3.new(math.cos(a) * 9, 30 + math.random() * 14, math.sin(a) * 9)
			coin.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 30
			Debris:AddItem(coin, 2.2)
		end)
	end
	FX.Sparks(pos + Vector3.new(0, 2, 0), C(255, 225, 120), 30 + tier * 10, 22)
	FX.Ring(pos, 6 + tier * 2, def.Body, 0.5, 0.4)
	Sound.At("Crystal", pos, 0.8, 1)
	Sound.At("Sell", pos, 1.1, 1)
	if userId == player.UserId then
		FX.Flash(C(255, 230, 150), 0.25 + tier * 0.08, 0.6)
		FX.Shake(0.4 + tier * 0.15)
	end
end

----------------------------------------------------------------------
-- Звездопад
----------------------------------------------------------------------
Content.Handlers.star = function(from, to, time)
	if not near(to, 420) then return end
	local star = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3, CFrame = CFrame.new(from), Color = C(210, 230, 255), Material = Enum.Material.Neon, Parent = fxFolder })
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.2, 0)
	a0.Parent = star
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.2, 0)
	a1.Parent = star
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Lifetime = 0.5
	tr.LightEmission = 1
	tr.Color = ColorSequence.new(C(255, 255, 255), C(120, 160, 255))
	tr.Transparency = NumberSequence.new(0, 1)
	tr.Parent = star
	local l = Instance.new("PointLight")
	l.Range = 30
	l.Brightness = 4
	l.Color = C(170, 200, 255)
	l.Parent = star
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local u = math.clamp((os.clock() - t0) / time, 0, 1)
		star.CFrame = CFrame.new(from:Lerp(to, u * u))
		if u >= 1 then
			conn:Disconnect()
			star:Destroy()
		end
	end)
	Sound.At("Click", to, 2.2, 0.6, 300)
end
Content.Handlers.starHit = function(pos)
	if not near(pos) then return end
	FX.Sphere(pos, 9, C(170, 200, 255), 0.5, Enum.Material.Neon)
	FX.Ring(pos, 10, C(200, 220, 255), 0.5, 0.4)
	FX.Sparks(pos, C(220, 235, 255), 30, 26)
	Sound.At("Boom", pos, 1.5, 0.7)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp and (hrp.Position - pos).Magnitude < 50 then FX.Shake(0.4) end
end

----------------------------------------------------------------------
-- «Сила горы»: плашка с таймером под панелью горы
----------------------------------------------------------------------
local rushLabel
local function refreshRush()
	local on = workspace:GetAttribute("PowerRush") == true
	rushLabel.Visible = on
	if on then K.pop(rushLabel, 0.6) end
end
Content.Handlers.powerRush = function(on)
	if on then
		FX.Flash(C(140, 220, 255), 0.35, 0.7)
		Sound.Play("Boom", 1.4, 0.6)
	end
end

----------------------------------------------------------------------
-- Золотой жук: сервер двигает невидимую «тушку», здесь рисуем жука и лапки
----------------------------------------------------------------------
local beetles = {}
local function buildBeetle(model)
	local hit = model.PrimaryPart or model:FindFirstChild("Hitbox")
	if not hit or beetles[model] then return end
	local gold, dark = C(255, 200, 50), C(40, 30, 15)
	local parts = {}
	local function add(name, props, offset)
		local p = part(props)
		p.Name = name
		p.Parent = model
		table.insert(parts, { p = p, off = offset })
		return p
	end
	add("Shell", { Shape = Enum.PartType.Ball, Size = Vector3.new(3.6, 2.2, 4.6), Color = gold, Material = Enum.Material.Foil }, CFrame.new(0, 0.3, 0.2))
	add("Stripe", { Size = Vector3.new(0.15, 1.9, 4.2), Color = C(150, 95, 20), Material = Enum.Material.Metal }, CFrame.new(0, 0.55, 0.2))
	add("Head", { Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.4, 1.6), Color = dark, Material = Enum.Material.SmoothPlastic }, CFrame.new(0, 0.05, -2.3))
	for _, x in ipairs({ -0.45, 0.45 }) do
		add("Eye", { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.45, Color = C(255, 255, 255), Material = Enum.Material.Neon }, CFrame.new(x, 0.35, -2.9))
		add("Antenna", { Size = Vector3.new(0.12, 0.12, 1.8), Color = dark }, CFrame.new(x, 0.75, -3.3) * CFrame.Angles(0.6, x, 0))
	end
	local legs = {}
	for i, z in ipairs({ -1.2, 0, 1.2 }) do
		for _, side in ipairs({ -1, 1 }) do
			local leg = add("Leg", { Size = Vector3.new(1.9, 0.22, 0.22), Color = dark }, CFrame.new(side * 1.9, -0.55, z) * CFrame.Angles(0, 0, side * 0.5))
			table.insert(legs, { e = parts[#parts], side = side, phase = (i + (side > 0 and 1 or 0)) % 2 * math.pi, z = z })
			leg.Name = "Leg"
		end
	end
	local light = Instance.new("PointLight")
	light.Color = C(255, 210, 90)
	light.Range = 16
	light.Brightness = 2.5
	light.Parent = parts[1].p
	local sp = Instance.new("ParticleEmitter")
	sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sp.Color = ColorSequence.new(C(255, 235, 150))
	sp.LightEmission = 1
	sp.Rate = 10
	sp.Lifetime = NumberRange.new(0.5, 1)
	sp.Speed = NumberRange.new(0.5, 2)
	sp.SpreadAngle = Vector2.new(180, 180)
	sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.4), NumberSequenceKeypoint.new(1, 0) })
	sp.Parent = parts[1].p
	beetles[model] = { hit = hit, parts = parts, legs = legs, cf = hit.CFrame, last = hit.CFrame.Position, walk = 0 }
end

local function updateBeetles(dt)
	for model, b in pairs(beetles) do
		if not model.Parent or not b.hit.Parent then
			beetles[model] = nil
		else
			local target = b.hit.CFrame
			b.cf = b.cf:Lerp(target, math.min(dt * 12, 1))
			local speed = (b.hit.CFrame.Position - b.last).Magnitude / math.max(dt, 1e-3)
			b.last = b.hit.CFrame.Position
			b.walk += dt * (6 + math.min(speed, 30) * 1.4)
			local bob = math.abs(math.sin(b.walk)) * 0.12 * math.min(speed / 6, 1)
			local root = b.cf * CFrame.new(0, -0.6 + bob, 0)
			for _, e in ipairs(b.parts) do
				e.p.CFrame = root * e.off
			end
			for _, l in ipairs(b.legs) do
				local swing = math.sin(b.walk * 2 + l.phase) * 0.45 * math.min(speed / 4 + 0.2, 1)
				l.e.p.CFrame = root * CFrame.new(l.side * 1.9, -0.55, l.z) * CFrame.Angles(0, swing, l.side * 0.5)
			end
		end
	end
end

local function watchOres(folder)
	local function check(m)
		if m:IsA("Model") and m:GetAttribute("Critter") then
			task.defer(function() buildBeetle(m) end)
		end
	end
	for _, m in ipairs(folder:GetChildren()) do check(m) end
	folder.ChildAdded:Connect(check)
end

Content.Handlers.beetleBreak = function(pos, userId)
	FX.Sparks(pos, C(255, 215, 80), 60, 24)
	FX.Ring(pos, 10, C(255, 215, 80), 0.5, 0.4)
	FX.Sphere(pos, 7, C(255, 220, 110), 0.4, Enum.Material.Neon)
	Sound.At("Crystal", pos, 1.3, 1)
	Sound.At("Sell", pos, 1.4, 1)
	if userId == player.UserId then
		FX.Flash(C(255, 220, 120), 0.4, 0.6)
		FX.Shake(0.6)
	end
end
Content.Handlers.beetleBurrow = function(pos)
	FX.Dust(pos, C(150, 130, 100), 16, 2.5)
	FX.Ring(pos, 5, C(180, 160, 120), 0.4, 0.2)
end

----------------------------------------------------------------------
-- Уведомления (возвращает true, если обработано)
----------------------------------------------------------------------
function Content.Notify(kind, a, b)
	if kind == "quest" then
		UI.Banner("📜 Задание выполнено: " .. tostring(a), C(200, 255, 160))
		UI.Coins(b or 0)
		Sound.Play("Sell", 1.5)
		return true
	elseif kind == "questAll" then
		UI.Banner("🏆 Все задания дня выполнены! Бонус +$" .. Config.Format(a or 0), C(255, 220, 90))
		UI.Coins(a or 0)
		FX.Flash(C(255, 230, 150), 0.4, 0.8)
		return true
	elseif kind == "chest" then
		UI.Popup("🧰 " .. tostring(a) .. "!", C(255, 220, 120), 30, 0.55)
		UI.Coins(b or 0)
		return true
	elseif kind == "beetle" then
		UI.Popup("🪲 Золотой жук пойман!", C(255, 215, 70), 32, 0.55)
		UI.Coins(b or 0)
		return true
	end
	return false
end

function Content.Init(deps)
	UI, FX, Sound = deps.UI, deps.FX, deps.Sound
	K = UI.Kit
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "ContentFX"
	fxFolder.Parent = workspace

	buildQuests()
	local sb = UI.SideButtons and UI.SideButtons.Quests
	if sb then
		sb.button.MouseButton1Click:Connect(function()
			UI.Toggle("Quests")
			refreshQuests()
		end)
	end
	for _, n in ipairs({ "Quests", "QuestBonus", "ToolTier" }) do
		player:GetAttributeChangedSignal(n):Connect(refreshQuests)
	end
	workspace:GetAttributeChangedSignal("MountainNumber"):Connect(refreshQuests)
	refreshQuests()

	rushLabel = K.text({ Name = "PowerRush", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(420, 34), Position = UDim2.new(0.5, 0, 0, 124), Text = "⚡ СИЛА ГОРЫ: удары ×2 и шире!", TextSize = 24,
		TextColor3 = C(150, 230, 255), Visible = false, Parent = UI.Root })
	workspace:GetAttributeChangedSignal("PowerRush"):Connect(refreshRush)
	refreshRush()

	task.spawn(function()
		local ores = workspace:WaitForChild("Ores", 30)
		if ores then watchOres(ores) end
	end)

	RunService.RenderStepped:Connect(function(dt)
		updateBeetles(dt)
		if rushLabel.Visible then
			rushLabel.TextTransparency = (math.sin(os.clock() * 6) + 1) * 0.15
		end
		if qWin.Visible then
			local left = 86400 - os.time() % 86400
			qTimer.Text = string.format("Новые задания через %d:%02d:%02d", left // 3600, left % 3600 // 60, left % 60)
		end
	end)
end

return Content
