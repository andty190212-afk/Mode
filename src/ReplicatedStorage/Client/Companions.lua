-- Companions: питомцы-носильщики и транспорт, которые следуют за игроками (рисуются на клиенте).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MB = require(ReplicatedStorage:WaitForChild("ModelBuilder"))

local Comp = {}
local FX -- задаётся из Init
local entries = {} -- [player] = { pet = {...}, veh = {...} }

local folder = Instance.new("Folder")
folder.Name = "Companions"
folder.Parent = workspace

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }

function Comp.Init(fx)
	FX = fx
end

local function groundY(pos)
	local r = workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), rayParams)
	return r and r.Position.Y or pos.Y - 3
end

local function makePet(tier)
	local h = Config.Helpers[tier]
	local model, _, parts = MB.Build(MB.PetSpecs(h.Kind, h.Color), true, "Pet", true)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(150, 26)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.MaxDistance = 70
	bb.LightInfluence = 0
	bb.Adornee = model.PrimaryPart
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.3
	t.Text = h.Name
	t.Parent = bb
	bb.Parent = model
	model.Parent = folder
	return { model = model, parts = parts, tier = tier, cf = nil, state = "idle", carry = {} }
end

local function makeVehicle(tier)
	local cfg = Config.Bags[tier]
	local specs, dist = MB.VehicleSpecs(cfg.Kind)
	if not specs then return nil end
	local model, _, parts = MB.Build(specs, true, "Vehicle", true)
	model.Parent = folder
	local piles = {}
	for _, e in ipairs(parts) do
		if e.pile then table.insert(piles, e) end
	end
	return { model = model, parts = parts, tier = tier, kind = cfg.Kind, dist = dist or 5, pos = nil, wheel = 0, piles = piles, bounce = 0 }
end

-- Точка, куда «влетают» камни для игрока
function Comp.BagPos(plr)
	local e = entries[plr]
	if e and e.veh and e.veh.pos then
		local pile = e.veh.piles[1]
		if pile then return pile.part.Position end
		return e.veh.pos + Vector3.new(0, 2, 0)
	end
	local char = plr.Character
	if not char then return nil end
	local pack = char:FindFirstChild("PackVisual")
	if pack and pack.PrimaryPart then return pack.PrimaryPart.Position + Vector3.new(0, 1, 0) end
	local root = char:FindFirstChild("HumanoidRootPart")
	return root and root.Position + Vector3.new(0, 1.5, 0)
end

function Comp.PetPos(plr)
	local e = entries[plr]
	return e and e.pet and e.pet.cf and e.pet.cf.Position
end

function Comp.Bounce(plr)
	local e = entries[plr]
	if e and e.veh then e.veh.bounce = 1 end
end

-- Питомец летит за камнями и приносит их
function Comp.Fetch(plr, targets)
	local e = entries[plr]
	if not e or not e.pet or not e.pet.cf then
		for _, t in ipairs(targets) do
			FX.FlyTo(t[1], function() return Comp.BagPos(plr) end, t[2], t[3], t[4])
		end
		return
	end
	local sum = Vector3.zero
	for _, t in ipairs(targets) do sum += t[1] end
	local pet = e.pet
	pet.state = "out"
	pet.target = sum / #targets + Vector3.new(0, 2, 0)
	pet.t0 = os.clock()
	pet.from = pet.cf.Position
	pet.carry = targets
end

local function updatePet(plr, pet, hrp, dt, now)
	local home = (hrp.CFrame * CFrame.new(3.8, 2.6 + math.sin(now * 3 + plr.UserId) * 0.4, 2.8)).Position
	if not pet.cf then pet.cf = CFrame.new(home) end
	local pos
	if pet.state == "out" then
		local u = math.clamp((now - pet.t0) / 0.28, 0, 1)
		pos = pet.from:Lerp(pet.target, u * u * (3 - 2 * u))
		if u >= 1 then
			pet.state = "back"
			pet.t0 = now
			FX.Sparks(pet.target, Color3.fromRGB(255, 240, 180), 6, 6)
		end
	elseif pet.state == "back" then
		local u = math.clamp((now - pet.t0) / 0.27, 0, 1)
		pos = pet.target:Lerp(home, u * u * (3 - 2 * u))
		if u >= 1 then
			pet.state = "idle"
			for _, t in ipairs(pet.carry) do
				FX.FlyTo(pos, function() return Comp.BagPos(plr) end, t[2], t[3], t[4], nil, 0.3)
			end
			pet.carry = {}
		end
	else
		pos = pet.cf.Position:Lerp(home, math.min(dt * 7, 1))
	end
	local look = hrp.CFrame.LookVector
	if pet.state ~= "idle" then
		local d = (pet.target - pos)
		if pet.state == "back" then d = home - pos end
		if d.Magnitude > 0.5 then look = d.Unit end
	end
	look = Vector3.new(look.X, 0, look.Z)
	if look.Magnitude < 0.01 then look = Vector3.new(0, 0, -1) end
	pet.cf = CFrame.lookAt(pos, pos + look.Unit)
	MB.Place(pet.parts, pet.cf, { time = now })
	pet.model.PrimaryPart.CFrame = pet.cf
end

local function updateVehicle(plr, veh, hrp, dt, now)
	local hp = hrp.Position
	if not veh.pos then veh.pos = hp - hrp.CFrame.LookVector * veh.dist end
	local flat = Vector3.new(veh.pos.X - hp.X, 0, veh.pos.Z - hp.Z)
	if flat.Magnitude < 0.01 then flat = -hrp.CFrame.LookVector * Vector3.new(1, 0, 1) end
	local newXZ = Vector3.new(hp.X, 0, hp.Z) + flat.Unit * veh.dist
	local moved = (Vector3.new(veh.pos.X, 0, veh.pos.Z) - newXZ).Magnitude
	veh.wheel += moved / 0.9
	local floating = veh.kind == "airship" or veh.kind == "portal"
	local y = floating and (hp.Y - 3 + math.sin(now * 1.5) * 0.6) or groundY(newXZ + Vector3.new(0, hp.Y, 0))
	veh.bounce = math.max(veh.bounce - dt * 3, 0)
	y += math.sin(veh.bounce * math.pi * 3) * veh.bounce * 0.8
	veh.pos = Vector3.new(newXZ.X, veh.pos.Y + (y - veh.pos.Y) * math.min(dt * 12, 1), newXZ.Z)
	local face = Vector3.new(hp.X, 0, hp.Z) - newXZ
	if face.Magnitude < 0.01 then face = hrp.CFrame.LookVector * Vector3.new(1, 0, 1) end
	local base = CFrame.lookAt(veh.pos, veh.pos + face.Unit)
	MB.Place(veh.parts, base, { wheel = -veh.wheel, time = now })
	veh.model.PrimaryPart.CFrame = base
	-- наполнение кузова
	local cap = plr:GetAttribute("Capacity") or 1
	local ratio = math.clamp((plr:GetAttribute("BagCount") or 0) / cap, 0, 1)
	local show = math.ceil(ratio * #veh.piles)
	for i, e in ipairs(veh.piles) do
		e.part.Transparency = (i <= show) and 0 or 1
	end
end

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	for _, plr in ipairs(Players:GetPlayers()) do
		local e = entries[plr]
		if not e then
			e = {}
			entries[plr] = e
		end
		local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		local helper = plr:GetAttribute("HelperTier") or 0
		local bagTier = plr:GetAttribute("BagTier") or 1
		-- питомец
		if e.pet and (e.pet.tier ~= helper or not hrp) then
			e.pet.model:Destroy()
			e.pet = nil
		end
		if not e.pet and helper > 0 and hrp then e.pet = makePet(helper) end
		if e.pet and hrp then updatePet(plr, e.pet, hrp, dt, now) end
		-- транспорт
		if e.veh and (e.veh.tier ~= bagTier or not hrp) then
			e.veh.model:Destroy()
			e.veh = nil
		end
		if not e.veh and hrp and Config.Bags[bagTier] and Config.Bags[bagTier].Kind ~= "pack" then
			e.veh = makeVehicle(bagTier)
		end
		if e.veh and hrp then updateVehicle(plr, e.veh, hrp, dt, now) end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	local e = entries[plr]
	if e then
		if e.pet then e.pet.model:Destroy() end
		if e.veh then e.veh.model:Destroy() end
		entries[plr] = nil
	end
end)

return Comp
