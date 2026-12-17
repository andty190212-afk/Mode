-- MountainClient: управление добычей, интерфейс, эффекты (пыль, осколки, тряска), питомцы.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local MineRE = remotes:WaitForChild("Mine")
local NotifyRE = remotes:WaitForChild("Notify")
local BrokenRE = remotes:WaitForChild("ChunkBroken")
local BuyRF = remotes:WaitForChild("Buy")
local RebirthRF = remotes:WaitForChild("Rebirth")
local mountainFolder = workspace:WaitForChild("Mountain")

local FONT = Enum.Font.FredokaOne
local fmt = Config.Format

local function attr(name)
	return player:GetAttribute(name) or 0
end

----------------------------------------------------------------------
-- Звуки (встроенные в клиент Roblox; замени на свои asset id из Toolbox)
----------------------------------------------------------------------
local function makeSound(id, vol)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.Parent = SoundService
	return s
end
local SND = {
	hit = makeSound("rbxasset://sounds/collide.wav", 0.5),
	sell = makeSound("rbxasset://sounds/electronicpingshort.wav", 0.6),
	click = makeSound("rbxasset://sounds/clickfast.wav", 0.5),
	whoosh = makeSound("rbxasset://sounds/swoosh.wav", 0.5),
}
local function play(name, pitch)
	local s = SND[name]
	if not s then return end
	local c = s:Clone()
	c.PlaybackSpeed = pitch or (0.9 + math.random() * 0.2)
	c.Parent = SoundService
	c:Play()
	Debris:AddItem(c, 3)
end

----------------------------------------------------------------------
-- UI helpers
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MountainUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
	c.Parent = p
end
local function stroke(p, color, th)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(20, 20, 30)
	s.Thickness = th or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
	return s
end
local function gradient(p, a, b)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = 90
	g.Parent = p
end
local function label(parent, text, size, pos, textSize, color)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos or UDim2.new()
	t.Font = FONT
	t.Text = text
	t.TextSize = textSize or 20
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	t.Parent = parent
	return t
end
local function button(parent, text, size, pos, c1, c2)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.new()
	b.Font = FONT
	b.Text = text
	b.TextSize = 20
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextStrokeTransparency = 0.5
	b.AutoButtonColor = true
	b.BackgroundColor3 = Color3.new(1, 1, 1)
	corner(b, 10)
	stroke(b, Color3.fromRGB(20, 20, 30), 2)
	gradient(b, c1, c2)
	b.Parent = parent
	-- «пружинка» при наведении
	local scale = Instance.new("UIScale")
	scale.Parent = b
	b.MouseEnter:Connect(function() TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.06 }):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play() end)
	return b
end

----------------------------------------------------------------------
-- HUD (левый верх)
----------------------------------------------------------------------
local hud = Instance.new("Frame")
hud.Size = UDim2.fromOffset(290, 150)
hud.Position = UDim2.new(0, 12, 0, 60)
hud.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
hud.BackgroundTransparency = 0.25
corner(hud, 14)
stroke(hud, Color3.fromRGB(255, 200, 80), 2)
hud.Parent = gui

local coinsLabel = label(hud, "🪙 0", UDim2.new(1, -20, 0, 40), UDim2.fromOffset(10, 4), 34, Color3.fromRGB(255, 215, 80))
coinsLabel.TextXAlignment = Enum.TextXAlignment.Left
local multLabel = label(hud, "x1", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 42), 16, Color3.fromRGB(200, 170, 255))
multLabel.TextXAlignment = Enum.TextXAlignment.Left
local toolLabel = label(hud, "", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 62), 16, Color3.fromRGB(220, 220, 220))
toolLabel.TextXAlignment = Enum.TextXAlignment.Left

local bagBack = Instance.new("Frame")
bagBack.Size = UDim2.new(1, -20, 0, 30)
bagBack.Position = UDim2.fromOffset(10, 90)
bagBack.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
corner(bagBack, 8)
local bagStroke = stroke(bagBack, Color3.fromRGB(15, 15, 20), 2)
bagBack.Parent = hud
local bagFill = Instance.new("Frame")
bagFill.Size = UDim2.fromScale(0, 1)
bagFill.BackgroundColor3 = Color3.new(1, 1, 1)
corner(bagFill, 8)
gradient(bagFill, Color3.fromRGB(120, 220, 120), Color3.fromRGB(60, 160, 70))
bagFill.Parent = bagBack
local bagText = label(bagBack, "🎒 0 / 10", UDim2.fromScale(1, 1), nil, 18)
bagText.ZIndex = 3
local bagName = label(hud, "", UDim2.new(1, -20, 0, 18), UDim2.fromOffset(10, 124), 14, Color3.fromRGB(190, 190, 200))
bagName.TextXAlignment = Enum.TextXAlignment.Left

-- Прогресс горы (центр верх)
local mBack = Instance.new("Frame")
mBack.AnchorPoint = Vector2.new(0.5, 0)
mBack.Size = UDim2.fromOffset(360, 26)
mBack.Position = UDim2.new(0.5, 0, 0, 10)
mBack.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
corner(mBack, 13)
stroke(mBack, Color3.fromRGB(15, 15, 20), 2)
mBack.Parent = gui
local mFill = Instance.new("Frame")
mFill.Size = UDim2.fromScale(1, 1)
mFill.BackgroundColor3 = Color3.new(1, 1, 1)
corner(mFill, 13)
gradient(mFill, Color3.fromRGB(150, 140, 125), Color3.fromRGB(95, 90, 80))
mFill.Parent = mBack
local mText = label(mBack, "Гора №1", UDim2.fromScale(1, 1), nil, 16)
mText.ZIndex = 3

-- Предупреждение «РЮКЗАК ПОЛОН»
local fullLabel = label(gui, "🎒 РЮКЗАК ПОЛОН! Неси в переработчик!", UDim2.fromOffset(500, 40), UDim2.new(0.5, -250, 0.72, 0), 28, Color3.fromRGB(255, 90, 80))
fullLabel.Visible = false

-- Баннер событий
local banner = label(gui, "", UDim2.new(0.8, 0, 0, 50), UDim2.new(0.1, 0, 0, -60), 30)
banner.TextScaled = true
local bannerToken = 0
local function showBanner(text, color)
	bannerToken += 1
	local my = bannerToken
	banner.Text = text
	banner.TextColor3 = color or Color3.new(1, 1, 1)
	banner.Position = UDim2.new(0.1, 0, 0, -60)
	TweenService:Create(banner, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.1, 0, 0, 44) }):Play()
	play("whoosh", 1)
	task.delay(5, function()
		if my == bannerToken then
			TweenService:Create(banner, TweenInfo.new(0.3), { Position = UDim2.new(0.1, 0, 0, -60) }):Play()
		end
	end)
end

-- Всплывающие числа «+N»
local function popup(text, color)
	local t = label(gui, text, UDim2.fromOffset(300, 36), UDim2.new(0.5, -150 + math.random(-60, 60), 0.62, 0), 30, color)
	local sc = Instance.new("UIScale")
	sc.Scale = 0.4
	sc.Parent = t
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(t, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { Position = t.Position - UDim2.fromOffset(0, 90), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(t, 1.2)
end

----------------------------------------------------------------------
-- Магазин и перерождение
----------------------------------------------------------------------
local shopBtn = button(gui, "🛒 МАГАЗИН", UDim2.fromOffset(150, 50), UDim2.new(1, -165, 0.5, -60), Color3.fromRGB(255, 200, 60), Color3.fromRGB(230, 130, 20))
local rebirthBtn = button(gui, "🔁 ПЕРЕРОЖДЕНИЕ", UDim2.fromOffset(150, 50), UDim2.new(1, -165, 0.5, 0), Color3.fromRGB(190, 130, 255), Color3.fromRGB(120, 60, 220))
rebirthBtn.TextSize = 16

local shop = Instance.new("Frame")
shop.AnchorPoint = Vector2.new(0.5, 0.5)
shop.Size = UDim2.fromOffset(640, 400)
shop.Position = UDim2.fromScale(0.5, 0.5)
shop.BackgroundColor3 = Color3.fromRGB(30, 30, 42)
shop.Visible = false
corner(shop, 18)
stroke(shop, Color3.fromRGB(255, 200, 80), 3)
shop.Parent = gui
local shopScale = Instance.new("UISizeConstraint")
shopScale.MaxSize = Vector2.new(640, 400)
shopScale.Parent = shop
local shopAspect = Instance.new("UIScale")
shopAspect.Parent = shop
label(shop, "МАГАЗИН ГОРНЯКА", UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 6), 30, Color3.fromRGB(255, 215, 80))
local closeBtn = button(shop, "✕", UDim2.fromOffset(40, 40), UDim2.new(1, -50, 0, 8), Color3.fromRGB(255, 90, 80), Color3.fromRGB(190, 40, 40))

local cards = {}
local categories = {
	{ Key = "Tool",   Title = "⛏ Инструмент" },
	{ Key = "Bag",    Title = "🎒 Вместимость" },
	{ Key = "Speed",  Title = "👟 Скорость" },
	{ Key = "Helper", Title = "🐹 Авто-сбор" },
}
for i, cat in ipairs(categories) do
	local card = Instance.new("Frame")
	card.Size = UDim2.new(0.25, -14, 1, -70)
	card.Position = UDim2.new((i - 1) * 0.25, 9, 0, 58)
	card.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
	corner(card, 14)
	stroke(card, Color3.fromRGB(20, 20, 30), 2)
	card.Parent = shop
	label(card, cat.Title, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 6), 18, Color3.fromRGB(255, 230, 150))
	local cur = label(card, "", UDim2.new(1, -10, 0, 70), UDim2.fromOffset(5, 40), 15)
	cur.TextWrapped = true
	local nxt = label(card, "", UDim2.new(1, -10, 0, 110), UDim2.fromOffset(5, 112), 15, Color3.fromRGB(150, 255, 150))
	nxt.TextWrapped = true
	local buy = button(card, "КУПИТЬ", UDim2.new(1, -16, 0, 44), UDim2.new(0, 8, 1, -52), Color3.fromRGB(110, 230, 110), Color3.fromRGB(40, 160, 60))
	buy.MouseButton1Click:Connect(function()
		play("click")
		local ok, msg = BuyRF:InvokeServer(cat.Key)
		if ok then
			play("sell", 1.3)
			popup("✔ " .. msg, Color3.fromRGB(140, 255, 140))
		else
			popup(msg, Color3.fromRGB(255, 120, 110))
		end
	end)
	cards[cat.Key] = { cur = cur, nxt = nxt, buy = buy }
end

local rebirthFrame = Instance.new("Frame")
rebirthFrame.AnchorPoint = Vector2.new(0.5, 0.5)
rebirthFrame.Size = UDim2.fromOffset(420, 250)
rebirthFrame.Position = UDim2.fromScale(0.5, 0.5)
rebirthFrame.BackgroundColor3 = Color3.fromRGB(35, 25, 55)
rebirthFrame.Visible = false
corner(rebirthFrame, 18)
stroke(rebirthFrame, Color3.fromRGB(190, 130, 255), 3)
rebirthFrame.Parent = gui
label(rebirthFrame, "ПЕРЕРОЖДЕНИЕ", UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 6), 30, Color3.fromRGB(210, 160, 255))
local rbText = label(rebirthFrame, "", UDim2.new(1, -30, 0, 110), UDim2.fromOffset(15, 52), 18)
rbText.TextWrapped = true
local rbGo = button(rebirthFrame, "ПЕРЕРОДИТЬСЯ", UDim2.new(0.6, 0, 0, 48), UDim2.new(0.2, 0, 1, -62), Color3.fromRGB(190, 130, 255), Color3.fromRGB(120, 60, 220))
local rbClose = button(rebirthFrame, "✕", UDim2.fromOffset(40, 40), UDim2.new(1, -50, 0, 8), Color3.fromRGB(255, 90, 80), Color3.fromRGB(190, 40, 40))

local function openPanel(frame)
	play("click")
	local open = not frame.Visible
	shop.Visible = false
	rebirthFrame.Visible = false
	if open then
		frame.Visible = true
		local sc = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", frame)
		sc.Scale = 0.6
		TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end
shopBtn.MouseButton1Click:Connect(function() openPanel(shop) end)
rebirthBtn.MouseButton1Click:Connect(function() openPanel(rebirthFrame) end)
closeBtn.MouseButton1Click:Connect(function() shop.Visible = false end)
rbClose.MouseButton1Click:Connect(function() rebirthFrame.Visible = false end)
rbGo.MouseButton1Click:Connect(function()
	local ok, msg = RebirthRF:InvokeServer()
	popup(msg, ok and Color3.fromRGB(210, 160, 255) or Color3.fromRGB(255, 120, 110))
	if ok then rebirthFrame.Visible = false end
end)

----------------------------------------------------------------------
-- Обновление UI
----------------------------------------------------------------------
local function capacity()
	local c = player:GetAttribute("Capacity")
	return c or Config.Bags[math.max(attr("BagTier"), 1)].Capacity
end

local displayedCoins = 0
local function refreshUI()
	local toolTier = math.max(attr("ToolTier"), 1)
	local bagTier = math.max(attr("BagTier"), 1)
	local tool = Config.Tools[toolTier]
	local bag = Config.Bags[bagTier]
	local rebirths = attr("Rebirths")
	local mult = (1 + rebirths * Config.Rebirth.BonusPer) * (workspace:GetAttribute("EventMultiplier") or 1)
	multLabel.Text = string.format("🔁 %d   ✖ монеты x%.1f", rebirths, mult)
	toolLabel.Text = "⛏ " .. tool.Name .. "  (урон " .. fmt(tool.Damage) .. ")"
	bagName.Text = bag.Name

	local count = attr("BagCount")
	local cap = capacity()
	local ratio = math.clamp(count / cap, 0, 1)
	TweenService:Create(bagFill, TweenInfo.new(0.2), { Size = UDim2.fromScale(ratio, 1) }):Play()
	bagText.Text = "🎒 " .. fmt(count) .. " / " .. fmt(cap)
	fullLabel.Visible = ratio >= 1

	-- карточки магазина
	local nt = Config.Tools[toolTier + 1]
	cards.Tool.cur.Text = "Сейчас: " .. tool.Name .. "\nурон " .. fmt(tool.Damage) .. (tool.Radius > 0 and (", площадь " .. tool.Radius) or "")
	cards.Tool.nxt.Text = nt and ("Далее: " .. nt.Name .. "\nурон " .. fmt(nt.Damage) .. (nt.Radius > 0 and (", площадь " .. nt.Radius) or "") .. "\n🪙 " .. fmt(nt.Price)) or "МАКСИМУМ!"
	local nb = Config.Bags[bagTier + 1]
	cards.Bag.cur.Text = "Сейчас: " .. bag.Name .. "\n" .. fmt(bag.Capacity) .. " камней"
	cards.Bag.nxt.Text = nb and ("Далее: " .. nb.Name .. "\n" .. fmt(nb.Capacity) .. " камней\n🪙 " .. fmt(nb.Price)) or "МАКСИМУМ!"
	local sl = attr("SpeedLevel")
	cards.Speed.cur.Text = "Уровень " .. sl .. "\nскорость " .. (Config.Speed.Base + sl * Config.Speed.PerLevel)
	cards.Speed.nxt.Text = sl < Config.Speed.MaxLevel and ("Далее: +" .. Config.Speed.PerLevel .. "\n🪙 " .. fmt(Config.SpeedPrice(sl))) or "МАКСИМУМ!"
	local ht = attr("HelperTier")
	local h = Config.Helpers[ht]
	local nh = Config.Helpers[ht + 1]
	cards.Helper.cur.Text = h and ("Сейчас: " .. h.Name .. "\n" .. fmt(h.PerSec) .. " камн./сек") or "Нет помощника\n(носильщики кладут камни в рюкзак сами)"
	cards.Helper.nxt.Text = nh and ("Далее: " .. nh.Name .. "\n" .. fmt(nh.PerSec) .. " камн./сек\n🪙 " .. fmt(nh.Price)) or "МАКСИМУМ!"

	local cost = Config.RebirthCost(rebirths)
	rbText.Text = "Сбрасывает монеты, инструменты, рюкзак, скорость и помощников.\nДаёт +" .. math.floor(Config.Rebirth.BonusPer * 100) .. "% к монетам НАВСЕГДА.\n\nЦена: 🪙 " .. fmt(cost) .. "\nСейчас: 🪙 " .. fmt(attr("Coins"))
end

for _, n in ipairs({ "Coins", "Capacity", "BagCount", "BagTier", "ToolTier", "SpeedLevel", "HelperTier", "Rebirths" }) do
	player:GetAttributeChangedSignal(n):Connect(refreshUI)
end
workspace:GetAttributeChangedSignal("EventMultiplier"):Connect(refreshUI)

local function refreshMountain()
	local left = workspace:GetAttribute("MountainLeft") or 1
	local num = workspace:GetAttribute("MountainNumber") or 1
	TweenService:Create(mFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(math.clamp(left, 0, 1), 1) }):Play()
	mText.Text = string.format("🏔 Гора №%d — осталось %d%%", num, math.floor(left * 100 + 0.5))
end
workspace:GetAttributeChangedSignal("MountainLeft"):Connect(refreshMountain)
workspace:GetAttributeChangedSignal("MountainNumber"):Connect(refreshMountain)
refreshMountain()
refreshUI()

-- плавный счётчик монет + мигание рюкзака
RunService.RenderStepped:Connect(function(dt)
	local target = attr("Coins")
	displayedCoins += (target - displayedCoins) * math.min(dt * 10, 1)
	if math.abs(target - displayedCoins) < 1 then displayedCoins = target end
	coinsLabel.Text = "🪙 " .. fmt(displayedCoins)
	if fullLabel.Visible then
		local a = (math.sin(os.clock() * 8) + 1) / 2
		fullLabel.TextTransparency = a * 0.6
		bagStroke.Color = Color3.fromRGB(255, 60 + a * 80, 60)
	else
		bagStroke.Color = Color3.fromRGB(15, 15, 20)
	end
end)

----------------------------------------------------------------------
-- Тряска камеры
----------------------------------------------------------------------
local shake = 0
local function addShake(v)
	shake = math.min(shake + v, 2.5)
end
RunService.RenderStepped:Connect(function(dt)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if shake > 0.001 then
		hum.CameraOffset = Vector3.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, (math.random() - 0.5) * shake)
		shake *= math.exp(-dt * 12)
	else
		shake = 0
		hum.CameraOffset = Vector3.zero
	end
end)

----------------------------------------------------------------------
-- VFX: пыль и осколки
----------------------------------------------------------------------
local fxFolder = Instance.new("Folder")
fxFolder.Name = "LocalFX"
fxFolder.Parent = workspace
local activeDebris = 0
local MAX_DEBRIS = 70

local function dustBurst(pos, color, amount, sparkle)
	local a = Instance.new("Part")
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = Vector3.one
	a.CFrame = CFrame.new(pos)
	a.Parent = fxFolder
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(200, 190, 170), 0.5))
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	pe.Lifetime = NumberRange.new(0.6, 1.2)
	pe.Speed = NumberRange.new(3, 8)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 4
	pe.Rate = 0
	pe.Parent = a
	pe:Emit(amount)
	if sparkle then
		local sp = pe:Clone()
		sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sp.Color = ColorSequence.new(color)
		sp.LightEmission = 1
		sp.Transparency = NumberSequence.new(0)
		sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
		sp.Speed = NumberRange.new(8, 16)
		sp.Parent = a
		sp:Emit(30)
	end
	Debris:AddItem(a, 2)
end

local function spawnDebris(pos, color, size, n)
	for _ = 1, n do
		if activeDebris >= MAX_DEBRIS then return end
		activeDebris += 1
		local d = Instance.new("Part")
		local s = size * (0.15 + math.random() * 0.2)
		d.Size = Vector3.new(s, s * 0.8, s * 1.1)
		d.Color = color
		d.Material = Enum.Material.Slate
		d.CFrame = CFrame.new(pos + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * size) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		d.CanQuery = false
		d.CanTouch = false
		d.CollisionGroup = "Default"
		d.Parent = fxFolder
		d.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 30, 15 + math.random() * 20, (math.random() - 0.5) * 30)
		d.AssemblyAngularVelocity = Vector3.new(math.random() * 10, math.random() * 10, math.random() * 10)
		task.delay(1.4, function()
			TweenService:Create(d, TweenInfo.new(0.4), { Transparency = 1, Size = d.Size * 0.3 }):Play()
		end)
		task.delay(1.85, function()
			activeDebris -= 1
			d:Destroy()
		end)
	end
end

BrokenRE.OnClientEvent:Connect(function(pos, color, ore, byUserId, size)
	if (camera.CFrame.Position - pos).Magnitude > 220 then return end
	dustBurst(pos, color, ore and 10 or 6, ore ~= nil)
	spawnDebris(pos, color, size or 5, ore and 5 or 3)
	if byUserId == player.UserId then
		local tool = Config.Tools[math.max(attr("ToolTier"), 1)]
		addShake(tool.Shake * 0.6)
		play("hit", 0.6 + math.random() * 0.2)
	end
end)

----------------------------------------------------------------------
-- Добыча: удержание ЛКМ / пальца
----------------------------------------------------------------------
local holding = false
local touchPos = nil
local lastSwing = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { mountainFolder }
local lastFarWarn = 0

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		holding = true
	elseif input.UserInputType == Enum.UserInputType.Touch then
		holding = true
		touchPos = input.Position
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch and holding then
		touchPos = input.Position
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		holding = false
	end
end)

local function squash(part)
	if part:GetAttribute("_squash") then return end
	part:SetAttribute("_squash", true)
	local orig = part.Size
	local t = TweenService:Create(part, TweenInfo.new(0.06), { Size = orig * 0.9 })
	t:Play()
	t.Completed:Connect(function()
		if part.Parent then
			local back = TweenService:Create(part, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = orig })
			back:Play()
			back.Completed:Connect(function() part:SetAttribute("_squash", nil) end)
		end
	end)
end

local function swingTool()
	local char = player.Character
	local model = char and char:FindFirstChild("MineTool")
	local handle = model and model:FindFirstChild("Handle")
	local weld = handle and handle:FindFirstChildOfClass("Weld")
	if not weld then return end
	local c0 = weld.C0
	local t = TweenService:Create(weld, TweenInfo.new(0.07), { C0 = c0 * CFrame.Angles(math.rad(-50), 0, 0) })
	t:Play()
	t.Completed:Connect(function()
		TweenService:Create(weld, TweenInfo.new(0.12), { C0 = c0 }):Play()
	end)
end

local function trySwing()
	local tool = Config.Tools[math.max(attr("ToolTier"), 1)]
	local now = os.clock()
	if now - lastSwing < tool.Cooldown then return end
	local ray
	if touchPos then
		ray = camera:ScreenPointToRay(touchPos.X, touchPos.Y)
	else
		local m = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(m.X, m.Y)
	end
	local result = workspace:Raycast(ray.Origin, ray.Direction * 400, rayParams)
	if not result then return end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	if (hrp.Position - result.Instance.Position).Magnitude > tool.Range + Config.Mountain.CellSize then
		if now - lastFarWarn > 1.5 then
			lastFarWarn = now
			popup("Подойди ближе!", Color3.fromRGB(255, 200, 120))
		end
		return
	end
	if attr("BagCount") >= capacity() then
		fullLabel.Visible = true
	end
	lastSwing = now
	MineRE:FireServer(result.Instance)
	-- мгновенный отклик на клиенте (не ждём сервер)
	swingTool()
	squash(result.Instance)
	dustBurst(result.Position, result.Instance.Color, 3 + math.floor(tool.Damage ^ 0.3), false)
	addShake(tool.Shake * 0.4)
	play("hit", 1 + math.random() * 0.3)
end

RunService.Heartbeat:Connect(function()
	if holding then trySwing() else touchPos = nil end
end)

----------------------------------------------------------------------
-- Уведомления от сервера
----------------------------------------------------------------------
NotifyRE.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "gain" then
		local text = "+" .. fmt(a) .. " 🪨"
		if c then
			text = "💎 " .. c .. "! +" .. fmt(a)
			popup(text, Color3.fromRGB(150, 230, 255))
			play("sell", 1.6)
		else
			popup(text, Color3.fromRGB(230, 220, 200))
		end
	elseif kind == "full" then
		fullLabel.Visible = true
		addShake(0.15)
	elseif kind == "sold" then
		popup("+" .. fmt(a) .. " 🪙", Color3.fromRGB(255, 215, 80))
		play("sell", 1)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then dustBurst(root.Position, Color3.fromRGB(255, 215, 80), 1, true) end
	elseif kind == "announce" then
		showBanner(a, b)
	end
end)

----------------------------------------------------------------------
-- Носильщики-питомцы (рисуются на клиенте для всех игроков — без нагрузки на сервер)
----------------------------------------------------------------------
local pets = {}
local function makePet(tier)
	local h = Config.Helpers[tier]
	local m = Instance.new("Model")
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * (1.6 + tier * 0.35)
	body.Color = h.Color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Parent = m
	for _, side in ipairs({ -1, 1 }) do
		local eye = body:Clone()
		eye.Name = "Eye"
		eye.Size = Vector3.one * body.Size.X * 0.28
		eye.Color = Color3.new(1, 1, 1)
		eye:SetAttribute("Offset", Vector3.new(side * body.Size.X * 0.2, body.Size.X * 0.15, -body.Size.X * 0.42))
		eye.Parent = m
		local pupil = eye:Clone()
		pupil.Name = "Eye"
		pupil.Size = eye.Size * 0.5
		pupil.Color = Color3.new(0, 0, 0)
		pupil:SetAttribute("Offset", eye:GetAttribute("Offset") + Vector3.new(0, 0, -eye.Size.X * 0.35))
		pupil.Parent = m
	end
	local rock = body:Clone()
	rock.Name = "Rock"
	rock.Shape = Enum.PartType.Block
	rock.Size = Vector3.one * body.Size.X * 0.55
	rock.Color = Color3.fromRGB(125, 120, 112)
	rock.Material = Enum.Material.Slate
	rock:SetAttribute("Offset", Vector3.new(0, body.Size.X * 0.75, 0))
	rock.Parent = m
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(140, 24)
	bb.StudsOffset = Vector3.new(0, body.Size.X + 1.2, 0)
	bb.MaxDistance = 60
	bb.Parent = body
	local t = label(bb, h.Name, UDim2.fromScale(1, 1), nil, 14)
	t.TextScaled = true
	m.Parent = fxFolder
	return m
end

RunService.RenderStepped:Connect(function(dt)
	for _, plr in ipairs(Players:GetPlayers()) do
		local tier = plr:GetAttribute("HelperTier") or 0
		local entry = pets[plr]
		if entry and (entry.tier ~= tier) then
			entry.model:Destroy()
			pets[plr] = nil
			entry = nil
		end
		local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if tier > 0 and hrp then
			if not entry then
				entry = { tier = tier, model = makePet(tier), cf = hrp.CFrame }
				pets[plr] = entry
			end
			local bob = math.sin(os.clock() * 4 + plr.UserId) * 0.4
			local goal = hrp.CFrame * CFrame.new(3.5, 1 + bob, 3)
			entry.cf = entry.cf:Lerp(goal, math.min(dt * 6, 1))
			local look = CFrame.lookAt(entry.cf.Position, entry.cf.Position + hrp.CFrame.LookVector)
			for _, p in ipairs(entry.model:GetChildren()) do
				local off = p:GetAttribute("Offset") or Vector3.zero
				p.CFrame = look * CFrame.new(off)
			end
		elseif entry then
			entry.model:Destroy()
			pets[plr] = nil
		end
	end
end)
Players.PlayerRemoving:Connect(function(plr)
	if pets[plr] then pets[plr].model:Destroy(); pets[plr] = nil end
end)

print("[MoveTheMountain] Клиент запущен. Зажми ЛКМ/палец на горе, чтобы копать!")
