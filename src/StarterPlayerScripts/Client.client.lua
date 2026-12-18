-- Client: ввод, прицел, удары, сканер, реакция на события сервера.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local ClientMods = ReplicatedStorage:WaitForChild("Client")
local Sound = require(ClientMods:WaitForChild("Sound"))
local FX = require(ClientMods:WaitForChild("FX"))
local Anim = require(ClientMods:WaitForChild("Anim"))
local Comp = require(ClientMods:WaitForChild("Companions"))
local Ambient = require(ClientMods:WaitForChild("Ambient"))
local UI = require(ClientMods:WaitForChild("UI"))
local Belts = require(ClientMods:WaitForChild("Belts"))
local Build = require(ClientMods:WaitForChild("Build"))
local RobotsC = require(ClientMods:WaitForChild("Robots"))
local Detector = require(ClientMods:WaitForChild("Detector"))
local AdminPanel = require(ClientMods:WaitForChild("AdminPanel"))
local Content = require(ClientMods:WaitForChild("Content"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local R = {}
for _, n in ipairs({ "Dig", "Notify", "FX", "Swing", "Collected", "PetFetch", "Sold", "Buy", "Rebirth", "Gift", "Build", "Conveyor", "Robot", "Robux", "Admin" }) do
	R[n] = remotes:WaitForChild(n)
end

UI.Init(Sound, { Buy = R.Buy, Rebirth = R.Rebirth, Gift = R.Gift, Robux = R.Robux })
Comp.Init(FX)
FX.GetBagPos = Comp.BagPos
Belts.Init({ FX = FX, Sound = Sound, UI = UI, Ambient = Ambient }, R.Conveyor)
Build.Init({ UI = UI, Sound = Sound, FX = FX, Belts = Belts }, R.Build)
RobotsC.Init({ FX = FX, Sound = Sound }, R.Robot)
Detector.Init({ UI = UI, Sound = Sound, FX = FX })
AdminPanel.Init({ UI = UI, Sound = Sound }, R.Admin)
Content.Init({ UI = UI, FX = FX, Sound = Sound })
UI.SideButtons.Build.button.MouseButton1Click:Connect(function() Build.Toggle() end)
UI.OnAction = function(action)
	if action == "Открыть стройку" then Build.Toggle(true) end
end

local fmt = Config.Format
local C = Color3.fromRGB
local function attr(n) return player:GetAttribute(n) or 0 end
local function tool() return Config.Tools[math.max(attr("ToolTier"), 1)] end

----------------------------------------------------------------------
-- Прицел
----------------------------------------------------------------------
local indicator = Instance.new("Part")
indicator.Name = "DigIndicator"
indicator.Shape = Enum.PartType.Cylinder
indicator.Anchored = true
indicator.CanCollide = false
indicator.CanQuery = false
indicator.CanTouch = false
indicator.CastShadow = false
indicator.Material = Enum.Material.Neon
indicator.Transparency = 0.75
indicator.Parent = FX.Folder
local dot = indicator:Clone()
dot.Transparency = 0.2
dot.Parent = FX.Folder

local highlight = Instance.new("Highlight")
highlight.FillTransparency = 0.75
highlight.OutlineTransparency = 0
highlight.DepthMode = Enum.HighlightDepthMode.Occluded
highlight.Enabled = false
highlight.Parent = FX.Folder

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local target -- { inst, pos, normal, kind, model }
local touchPos

local function screenRay()
	if touchPos then return camera:ScreenPointToRay(touchPos.X, touchPos.Y) end
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		local v = camera.ViewportSize
		return camera:ViewportPointToRay(v.X / 2, v.Y / 2)
	end
	local m = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(m.X, m.Y)
end

local function inDigZone(p)
	local r = workspace:GetAttribute("MountainRadius") or 80
	return p.Y > 0.5 and (p.X * p.X + p.Z * p.Z) <= (r + 10) ^ 2
end

local function updateTarget()
	local list = { workspace.Terrain }
	for _, n in ipairs({ "Ores", "WeakPoints", "Heart" }) do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(list, f) end
	end
	rayParams.FilterDescendantsInstances = list
	local ray = screenRay()
	local res = workspace:Raycast(ray.Origin, ray.Direction * 500, rayParams)
	target = nil
	if not res or workspace:GetAttribute("Phase") ~= "Mining" then return end
	local inst = res.Instance
	local kind, model
	local wp, ores, heart = workspace:FindFirstChild("WeakPoints"), workspace:FindFirstChild("Ores"), workspace:FindFirstChild("Heart")
	if inst == workspace.Terrain then
		if not inDigZone(res.Position) then return end
		kind = "terrain"
	elseif wp and inst:IsDescendantOf(wp) then
		kind, model = "weak", inst:FindFirstAncestorOfClass("Model")
	elseif ores and inst:IsDescendantOf(ores) then
		kind = "node"
		model = inst
		while model and model.Parent ~= ores do model = model.Parent end
	elseif heart and inst:IsDescendantOf(heart) then
		kind, model = "heart", heart
	end
	if not kind then return end
	local mat = (kind == "terrain" and res.Material) and res.Material.Name or nil
	target = { inst = inst, pos = res.Position, normal = res.Normal, kind = kind, model = model, mat = mat }
end

local function inRange(t)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return hrp and (hrp.Position - t.pos).Magnitude <= tool().Range + 4
end

----------------------------------------------------------------------
-- Удар
----------------------------------------------------------------------
local holding = false
local lastSwing = 0
local STRIKE = { punch = 0.09, chop = 0.19, rapid = 0, slam = 0.24, throw = 0.24, beam = 0, gravity = 0.05, blackhole = 0.2 }

local function muzzlePos(char)
	local m = char and char:FindFirstChild("MineTool")
	local mz = m and m:FindFirstChild("Muzzle")
	if mz then return mz.Position end
	local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm"))
	return hand and hand.Position or (char and char:GetPivot().Position) or Vector3.zero
end

local function aimAngle(char, pos)
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return 1.57 end
	local d = (pos - (hrp.Position + Vector3.new(0, 1.5, 0)))
	if d.Magnitude < 0.1 then return 1.57 end
	return math.clamp(math.pi / 2 + math.asin(math.clamp(d.Unit.Y, -1, 1)), 0.3, 3)
end

-- Визуал инструмента (свой и чужой)
local function toolVisual(char, t, pos, isLocal)
	local style = t.Style
	if style == "beam" then
		local from = muzzlePos(char)
		FX.Beam(from, pos, C(255, 40, 80), 0.45, 0.12)
		FX.Sparks(pos, C(255, 120, 90), 6, 8)
	elseif style == "gravity" then
		local from = muzzlePos(char)
		FX.Beam(from, pos, C(80, 170, 255), 1.1, 0.3)
		FX.Sphere(pos, t.DigRadius, C(80, 170, 255), 0.6)
	elseif style == "throw" then
		FX.Throw(muzzlePos(char), pos, t.Delay or 0.5)
	elseif style == "blackhole" then
		FX.BlackHole(pos, t.DigRadius * 0.6, (t.Delay or 0.9) + 0.15)
	end
	if style == "chop" or style == "slam" or style == "throw" or style == "punch" then
		if isLocal then Sound.Play("Whoosh", 1.1 + math.random() * 0.3, 0.5) end
	end
end

local function trySwing()
	local t = tool()
	local now = os.clock()
	if now - lastSwing < t.Cooldown then return end
	if not target then return end
	local char = player.Character
	if not char then return end
	if not inRange(target) then
		if now - (UI.LastFar or 0) > 1.2 then
			UI.LastFar = now
			UI.Popup("Подойди ближе!", C(255, 200, 120), 22, 0.66)
		end
		return
	end
	lastSwing = now
	local tg = target
	local aim = aimAngle(char, tg.pos)
	Anim.Play(char, t.Style, aim)
	toolVisual(char, t, tg.pos, true)
	UI.Flags.dug = true
	task.delay(STRIKE[t.Style] or 0, function()
		R.Dig:FireServer(tg.inst, tg.pos)
		if tg.kind == "terrain" or tg.kind == "weak" then
			-- мгновенный отклик до ответа сервера
			FX.Dust(tg.pos, C(170, 160, 145), 3, 0.6)
		end
		if t.Style ~= "throw" and t.Style ~= "blackhole" then
			FX.Shake(t.Shake * 0.5)
			if tg.kind == "terrain" or tg.kind == "weak" then
				-- один мягкий звук копания на удар (сервер больше не дублирует его)
				Sound.Dig(tg.pos, tg.mat, { mine = true, size = t.DigRadius, scale = t.Style == "rapid" and 0.7 or 1 })
			else
				Sound.At("Hit", tg.pos, 0.95 + math.random() * 0.25, 0.6)
			end
		end
	end)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and Build.Active then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		holding = true
	elseif input.UserInputType == Enum.UserInputType.Touch then
		holding = true
		touchPos = input.Position
	elseif input.KeyCode == Enum.KeyCode.C then
		Build.Toggle()
	elseif input.KeyCode == Enum.KeyCode.Q then
		Detector.Toggle()
	elseif input.KeyCode == Enum.KeyCode.P then
		AdminPanel.Toggle()
	elseif input.KeyCode == Enum.KeyCode.E then
		UI.Scan()
	elseif input.KeyCode == Enum.KeyCode.B then
		UI.Toggle("Shop")
		UI.RebuildShop()
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch and holding then touchPos = input.Position end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		holding = false
		touchPos = nil
	end
end)

local INDICATOR_COLORS = { terrain = C(255, 255, 255), weak = C(255, 200, 60), node = C(120, 230, 255), heart = C(255, 90, 130) }

RunService.RenderStepped:Connect(function(dt)
	if Build.Active then
		target = nil
		holding = false
	else
		updateTarget()
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	-- индикатор воронки
	if target then
		local t = tool()
		local ok = inRange(target)
		local col = ok and INDICATOR_COLORS[target.kind] or C(255, 80, 70)
		local r = (target.kind == "terrain" or target.kind == "weak") and t.DigRadius * 2 or 3
		local cf = CFrame.lookAt(target.pos + target.normal * 0.15, target.pos + target.normal * 2) * CFrame.Angles(0, math.pi / 2, 0)
		indicator.CFrame = cf
		indicator.Size = Vector3.new(0.12, r, r)
		indicator.Color = col
		indicator.Transparency = 0.72 + math.sin(os.clock() * 6) * 0.08
		dot.CFrame = cf
		dot.Size = Vector3.new(0.14, 0.5, 0.5)
		dot.Color = col
		indicator.Parent = FX.Folder
		dot.Parent = FX.Folder
		if target.model then
			highlight.Adornee = target.model
			highlight.FillColor = col
			highlight.OutlineColor = col
			highlight.Enabled = true
		else
			highlight.Enabled = false
		end
	else
		indicator.Parent = nil
		dot.Parent = nil
		highlight.Enabled = false
	end
	-- удары и поворот к цели
	if holding and target and hum and hrp then
		trySwing()
		if inRange(target) then
			hum.AutoRotate = false
			local look = Vector3.new(target.pos.X, hrp.Position.Y, target.pos.Z)
			if (look - hrp.Position).Magnitude > 0.5 then
				hrp.CFrame = hrp.CFrame:Lerp(CFrame.lookAt(hrp.Position, look), math.min(dt * 14, 1))
			end
			Anim.Hold(char, aimAngle(char, target.pos))
		end
	elseif hum and not hum.AutoRotate then
		hum.AutoRotate = true
	end
end)

----------------------------------------------------------------------
-- Сканер недр
----------------------------------------------------------------------
local scanReady = 0
local function scanLevel()
	return Config.Scanner[math.clamp(player:GetAttribute("ScannerLevel") or 1, 1, #Config.Scanner)]
end
function UI.Scan()
	local now = os.clock()
	if now < scanReady then
		UI.Popup("📡 Сканер перезаряжается…", C(170, 220, 210), 20, 0.62)
		return
	end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local L = scanLevel()
	local R = L.Radius
	scanReady = now + L.Cooldown
	UI.Flags.scanned = true
	FX.Sphere(hrp.Position, R, C(120, 255, 210), 0.6 + R / 80)
	Sound.Play("Collect", 0.6, 2)
	local myTier = player:GetAttribute("ToolTier") or 1
	local found = {}
	local ores = workspace:FindFirstChild("Ores")
	if ores then
		for _, m in ipairs(ores:GetChildren()) do
			if m.PrimaryPart and (L.Artifacts or not m:GetAttribute("Artifact")) then
				local d = (m:GetPivot().Position - hrp.Position).Magnitude
				if d < R then table.insert(found, { m, d }) end
			end
		end
	end
	local heart = workspace:FindFirstChild("Heart")
	if heart and L.Heart then table.insert(found, { heart, (heart:GetPivot().Position - hrp.Position).Magnitude }) end
	table.sort(found, function(a, b) return a[2] < b[2] end)
	if #found == 0 then
		UI.Popup("📡 " .. L.Name .. ": рядом пусто (радиус " .. R .. ")", C(170, 220, 210), 20, 0.62)
	end
	for i, e in ipairs(found) do
		if i > L.Max then break end
		local m = e[1]
		local name, icon, col
		if m == heart then
			name, icon, col = "Сердце горы", "❤", C(255, 90, 130)
		elseif m:GetAttribute("Artifact") then
			name, icon, col = "Находка", "🎁", C(255, 230, 150)
		elseif m:GetAttribute("Critter") then
			name, icon, col = "Золотой жук", "🪲", C(255, 210, 60)
		elseif m:GetAttribute("Chest") and L.Names then
			local cd = Config.Chests[m:GetAttribute("Chest")]
			name, icon, col = cd and cd.Name or "Сундук", "🧰", cd and cd.Body or C(200, 150, 80)
			local need = m:GetAttribute("MinTier") or 1
			if L.Lock and need > myTier then
				icon = "🔒"
				name ..= " · нужен " .. Config.Tools[need].Name
			end
			if L.Value and cd then name ..= " · клад ×" .. cd.Mult end
		elseif not L.Names then
			name, icon, col = "что-то есть", "❓", C(220, 230, 225)
		else
			local oreName = m:GetAttribute("Ore") or "?"
			local o = Config.Ores[oreName]
			name, icon, col = oreName, "💎", o and o.Color or C(255, 255, 255)
			if L.Lock and o and (o.MinTier or 1) > myTier then
				icon = "🔒"
				name ..= " · нужен " .. Config.Tools[o.MinTier].Name
			end
			if L.Value and o then name ..= " · $" .. Config.Format(o.Value * o.Gems) end
		end
		task.delay(e[2] / R * 0.9, function()
			if not m.Parent then return end
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(L.Names and 170 or 90, 46)
			bb.AlwaysOnTop = true
			bb.LightInfluence = 0
			bb.Adornee = m.PrimaryPart
			bb.Parent = m
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Font = Enum.Font.FredokaOne
			t.TextScaled = true
			t.TextColor3 = col
			t.TextStrokeTransparency = 0.2
			t.Text = icon .. "\n" .. name .. " · " .. math.floor(e[2]) .. "м"
			t.Parent = bb
			Debris:AddItem(bb, 7)
			if i <= (L.Highlight or 0) then
				local h = Instance.new("Highlight")
				h.FillColor = col
				h.OutlineColor = col
				h.FillTransparency = 0.45
				h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				h.Adornee = m
				h.Parent = m
				Debris:AddItem(h, 7)
			end
		end)
	end
end
UI.ScannerButton.button.MouseButton1Click:Connect(UI.Scan)
RunService.Heartbeat:Connect(function()
	local left = scanReady - os.clock()
	UI.ScannerButton.caption.Text = left > 0 and string.format("%.0f с", left) or "Сканер [E]"
end)

----------------------------------------------------------------------
-- Стрелка к переработчику, когда рюкзак полон
----------------------------------------------------------------------
local arrow = Instance.new("Model")
arrow.Name = "GuideArrow"
local shaft = Instance.new("Part")
shaft.Size = Vector3.new(0.6, 0.3, 2.4)
local head = Instance.new("Part")
head.Size = Vector3.new(1.4, 0.3, 1.4)
for _, p in ipairs({ shaft, head }) do
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = C(255, 210, 70)
	p.Parent = arrow
end
RunService.RenderStepped:Connect(function()
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local zone = workspace:FindFirstChild("DropZone")
	local full = attr("BagCount") >= (player:GetAttribute("Capacity") or 1)
	if hrp and zone and full and not player:GetAttribute("CarryingPebble") and (zone.Position - hrp.Position).Magnitude > 16 then
		local pos = hrp.Position + Vector3.new(0, 4.6 + math.sin(os.clock() * 5) * 0.3, 0)
		local to = Vector3.new(zone.Position.X, pos.Y, zone.Position.Z)
		local cf = CFrame.lookAt(pos, to)
		shaft.CFrame = cf * CFrame.new(0, 0, 0.4)
		head.CFrame = cf * CFrame.new(0, 0, -1.3) * CFrame.Angles(0, math.rad(45), 0)
		arrow.Parent = FX.Folder
	else
		arrow.Parent = nil
	end
end)

----------------------------------------------------------------------
-- События сервера
----------------------------------------------------------------------
local function modelColor(m)
	if not m then return C(255, 255, 255) end
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") and p.Transparency < 1 and p.Name ~= "Root" then return p.Color end
	end
	return C(255, 255, 255)
end

local function jiggle(m)
	if not m or not m.Parent then return end
	local saved = {}
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			saved[p] = p.CFrame
			p.CFrame = p.CFrame * CFrame.new((math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.3)
		end
	end
	task.delay(0.06, function()
		for p, cf in pairs(saved) do
			if p.Parent then p.CFrame = cf end
		end
	end)
end

R.Swing.OnClientEvent:Connect(function(userId, tier, pos)
	if userId == player.UserId then return end
	local plr = Players:GetPlayerByUserId(userId)
	local char = plr and plr.Character
	if not char or not FX.Near(pos, 220) then return end
	local t = Config.Tools[tier]
	Anim.Play(char, t.Style, aimAngle(char, pos))
	toolVisual(char, t, pos, false)
end)

local function myHrp() return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end

local handlers = {}
handlers.dig = function(pos, radius, color, userId, tier, stones, mat)
	if not FX.Near(pos) then return end
	local t = Config.Tools[tier]
	local mine = userId == player.UserId
	FX.Dust(pos, color, math.floor(4 + radius * 1.6), math.max(radius / 3.2, 0.6))
	FX.Debris(pos, color, math.clamp(math.floor(2 + radius * 0.8), 2, 10), math.clamp(radius * 0.22, 0.35, 2), math.clamp(radius / 5, 0.6, 1.6))
	if radius >= 5 then FX.Ring(pos, radius * 1.2, color:Lerp(C(255, 255, 255), 0.4), 0.45, 0.3) end
	if t.Style == "throw" then
		FX.Explosion(pos, radius)
	elseif t.Style == "blackhole" then
		FX.Sphere(pos, radius, C(170, 80, 255), 0.5, Enum.Material.Neon)
	end
	if not mine then
		Sound.Dig(pos, mat, { size = radius })
	end
	if mine then
		FX.Shake(t.Shake)
		if radius >= 10 then FX.FovPunch(5) end
		-- свой удар уже прозвучал в момент касания; здесь — только бросок/чёрная дыра и осыпь больших воронок
		if t.Style == "throw" or t.Style == "blackhole" or radius >= 8 then
			Sound.Dig(pos, mat, { mine = true, size = radius })
		end
	else
		local hrp = myHrp()
		if hrp and radius >= 8 then
			FX.Shake(math.clamp(radius / 12 - (hrp.Position - pos).Magnitude / 60, 0, 0.6))
		end
	end
end
handlers.crit = function(pos, radius, color, userId)
	FX.Dust(pos, color, 30, radius / 2.5)
	FX.Debris(pos, color, 12, 1.4, 1.5)
	FX.Ring(pos, radius * 1.6, C(255, 210, 70), 0.6, 0.6)
	FX.Sparks(pos, C(255, 210, 70), 40, 20)
	Sound.At("Boom", pos, 1.2, 1)
	if userId == player.UserId then
		UI.Crit()
		FX.Shake(1.1)
		FX.FovPunch(6)
	end
end
handlers.nodehit = function(model, pos, ratio, userId)
	local col = modelColor(model)
	FX.Sparks(pos, col, 10, 12)
	jiggle(model)
	Sound.At("Crystal", pos, 1.5 + math.random() * 0.4, 0.4)
	if userId == player.UserId then
		UI.NodeHP(model, ratio)
		FX.Shake(0.15)
	end
end
-- слишком твёрдо: искры отскакивают, металлический звон, руда не трескается
handlers.nodeclang = function(model, pos, userId)
	FX.Sparks(pos, C(255, 250, 235), 14, 22)
	FX.Ring(pos, 3, C(255, 255, 255), 0.25, 0.15)
	Sound.At("Hit", pos, 2.1 + math.random() * 0.2, 0.7)
	Sound.At("Crystal", pos, 2.6, 0.35)
	if userId == player.UserId then
		FX.Shake(0.25)
		local ore = model and model.Parent and model:GetAttribute("Ore")
		local def = ore and Config.Ores[ore]
		local minT = model and model.Parent and model:GetAttribute("MinTier") or (def and def.MinTier) or 1
		local need = Config.Tools[minT]
		if need then UI.NodeHP(model, (model:GetAttribute("HP") or 1) / (model:GetAttribute("MaxHP") or 1), "🔒 " .. need.Name) end
	end
end
handlers.nodebreak = function(model, pos, userId)
	local col = modelColor(model)
	FX.Shatter(model, 1)
	FX.Sparks(pos, col, 40, 18)
	FX.Ring(pos, 8, col, 0.5, 0.3)
	Sound.At("Crystal", pos, 1, 1)
	if userId == player.UserId then FX.Shake(0.4) end
end
handlers.shield = function(pos)
	local heart = workspace:FindFirstChild("Heart")
	local c = heart and heart:GetPivot().Position or pos
	FX.Sphere(c, 14, C(120, 220, 255), 0.5)
	Sound.At("Click", pos, 0.5, 1)
end
handlers.shieldDown = function(pos)
	FX.Flash(C(255, 150, 180), 0.5, 1)
	FX.Sphere(pos, 40, C(255, 120, 160), 1.4, Enum.Material.Neon)
	Sound.Play("Boom", 0.7, 1)
	FX.Shake(1)
end
handlers.heartHit = function(pos, ratio, userId)
	FX.Sparks(pos, C(255, 110, 150), 18, 14)
	FX.Ring(pos, 6, C(255, 110, 150), 0.3, 0.25)
	Sound.At("Crystal", pos, 0.6 + ratio * 0.5, 0.9)
	if userId == player.UserId then FX.Shake(0.25) end
end
handlers.heartPulse = function(pos, radius)
	FX.Sphere(pos, radius, C(255, 90, 130), 0.9)
	Sound.At("Rumble", pos, 1.4, 0.8, 200)
	local hrp = myHrp()
	if hrp then
		local d = hrp.Position - pos
		if d.Magnitude < radius then
			local away = Vector3.new(d.X, 0, d.Z)
			away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
			hrp.AssemblyLinearVelocity = away * 75 + Vector3.new(0, 45, 0)
			FX.Shake(1.2)
			FX.Flash(C(255, 120, 160), 0.3, 0.4)
		end
	end
end
handlers.heartBreak = function(pos)
	FX.Flash(C(255, 255, 255), 0.95, 1.8)
	FX.Explosion(pos, 30)
	FX.Sphere(pos, 80, C(255, 120, 170), 1.8, Enum.Material.Neon)
	FX.Shake(3)
	FX.FovPunch(14)
	Sound.Play("Boom", 0.6, 1.5)
	Sound.Play("Rumble", 0.8, 1.5)
end
local collapseCount = 0
handlers.collapse = function(y, r)
	collapseCount += 1
	local top = (r or 80) * 1.3
	local rr = (r or 80) * math.clamp(1 - y / top, 0.15, 1)
	for _ = 1, 9 do
		local a = math.random() * math.pi * 2
		local d = math.random() * rr
		FX.Dust(Vector3.new(math.cos(a) * d, y, math.sin(a) * d), C(150, 140, 125), 8, 5)
	end
	if collapseCount % 3 == 1 then Sound.Play("Rumble", 0.7 + math.random() * 0.2, 1) end
	local hrp = myHrp()
	FX.Shake(hrp and math.clamp(1.2 - hrp.Position.Magnitude / 300, 0.2, 1.2) or 0.5)
end
handlers.siteDone = function(center)
	FX.Fireworks(center, 28)
	FX.Swirl(center + Vector3.new(0, 40, 0), C(255, 230, 120))
	Sound.Play("Sell", 0.8, 1.5)
end
handlers.siteSink = function(center)
	for _ = 1, 12 do
		local a = math.random() * math.pi * 2
		FX.Dust(center + Vector3.new(math.cos(a) * 40, 10, math.sin(a) * 40), C(150, 140, 125), 8, 5)
	end
end
handlers.growStep = function(t, center)
	local r = workspace:GetAttribute("MountainRadius") or 80
	for _ = 1, 8 do
		local a = math.random() * math.pi * 2
		FX.Dust(center + Vector3.new(math.cos(a) * r, 3, math.sin(a) * r), C(140, 125, 105), 6, 4)
	end
	FX.Shake(0.35)
	if t <= 0.15 then Sound.Play("Rumble", 0.6, 1) end
end
handlers.podium = function(top, n, biome) UI.Podium(top, n, biome) end
handlers.meteor = function(from, to, time) FX.Meteor(from, to, time) end
handlers.explosion = function(pos, radius) FX.Explosion(pos, radius) end
handlers.quake = function(_, dur)
	Sound.Play("Rumble", 0.7, 1)
	for i = 0, dur * 10 do
		task.delay(i * 0.1, function() FX.Shake(0.15) end)
	end
end
handlers.rebirth = function(userId)
	local plr = Players:GetPlayerByUserId(userId)
	local hrp = plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if hrp then FX.Swirl(hrp.Position, C(200, 140, 255)) end
	if userId == player.UserId then FX.Flash(C(200, 140, 255), 0.6, 1) end
end

for k, f in pairs(Content.Handlers) do handlers[k] = f end
R.FX.OnClientEvent:Connect(function(kind, ...)
	local h = handlers[kind]
	local ok, err
	if h then
		ok, err = pcall(h, ...)
	else
		ok, err = pcall(Detector.FX, kind, ...)
	end
	if not ok then warn("[FX]", kind, err) end
end)

-- камни летят в рюкзак
local streak, streakT = 0, 0
R.Collected.OnClientEvent:Connect(function(userId, list)
	local plr = Players:GetPlayerByUserId(userId)
	if not plr then return end
	local mine = plr == player
	for _, it in ipairs(list) do
		if mine or FX.Near(it[1], 120) then
			FX.FlyTo(it[1], function() return Comp.BagPos(plr) end, it[2], it[3], it[4], mine and function()
				if os.clock() - streakT > 0.6 then streak = 0 end
				streak += 1
				streakT = os.clock()
				Sound.Play("Collect", 1 + math.min(streak, 24) * 0.035, it[4] and 1.6 or 0.8)
			end or nil)
		end
	end
end)

R.PetFetch.OnClientEvent:Connect(function(userId, targets)
	local plr = Players:GetPlayerByUserId(userId)
	if plr then Comp.Fetch(plr, targets) end
end)

R.Sold.OnClientEvent:Connect(function(userId, stones, coins)
	local plr = Players:GetPlayerByUserId(userId)
	if not plr then return end
	Ambient.ConveyorBurst(stones)
	local zone = workspace:FindFirstChild("DropZone")
	local hopper = zone and (zone.Position + Vector3.new(0, 12, 18)) or Vector3.new(0, 12, 150)
	local from = Comp.BagPos(plr)
	if from and FX.Near(from, 150) then
		local n = math.clamp(math.ceil(math.log10(stones + 1) * 3), 2, plr == player and 14 or 6)
		for i = 1, n do
			task.delay(i * 0.04, function()
				FX.FlyTo(from + Vector3.new(math.random() - 0.5, math.random(), math.random() - 0.5), function() return hopper end, C(130, 124, 114), 0.9, false, nil, 0.5)
			end)
		end
	end
	Comp.Bounce(plr)
	if plr == player then
		UI.Coins(coins)
		Sound.Play("Sell", 1)
		task.delay(0.15, function() Sound.Play("Sell", 1.25) end)
	end
end)

R.Notify.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "full" then
		UI.Popup("🎒 Рюкзак полон!", C(255, 110, 100), 30)
		FX.Shake(0.2)
	elseif kind == "ore" then
		local o = Config.Ores[a]
		UI.Popup("💎 " .. a .. "  ≈ $" .. fmt(b), o and o.Color or C(255, 255, 255), 30, 0.55)
	elseif kind == "artifact" then
		UI.Artifact(a, b, c)
	elseif kind == "tooHard" then
		local need = Config.Tools[b or 1]
		UI.Popup("🔒 Слишком твёрдо! Нужен: " .. (need and need.Name or "инструмент сильнее"), C(255, 190, 120), 24, 0.5)
	elseif kind == "shield" then
		UI.Popup("🛡 Сердце под щитом! Перенесено " .. math.floor((a or 0) * 100) .. "%", C(140, 220, 255), 24)
	elseif kind == "reward" then
		UI.Coins(a)
	elseif kind == "announce" then
		UI.Banner(a, b)
	elseif kind == "announceLocal" then
		UI.Banner(a, C(255, 220, 150))
	elseif Content.Notify(kind, a, b, c) then
		return
	else
		local ok, err = pcall(Detector.Notify, kind, a, b, c)
		if not ok then warn("[Notify]", kind, err) end
	end
end)

-- «+N камней» по изменению рюкзака, комбо
local lastBag = attr("BagCount")
player:GetAttributeChangedSignal("BagCount"):Connect(function()
	local v = attr("BagCount")
	if v > lastBag then UI.Gain(v - lastBag) end
	lastBag = v
end)
player:GetAttributeChangedSignal("Combo"):Connect(function() UI.Combo(attr("Combo")) end)

print("[MoveTheMountain] Клиент готов. ЛКМ — копать, E — сканер, Q — камнеискатель, C — стройка, F — подобрать, B — магазин.")
