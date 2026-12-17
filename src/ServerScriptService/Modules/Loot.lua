-- Loot: физические камни и самоцветы. Вылетают из воронки, катятся по склону,
-- притягиваются магнитом или их приносят питомцы.
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Loot = {}
local PD, CollectedRE, PetFetchRE, onFull

local folder = Instance.new("Folder")
folder.Name = "Loot"
folder.Parent = workspace
Loot.Folder = folder

pcall(function()
	PhysicsService:RegisterCollisionGroup("Loot")
	PhysicsService:RegisterCollisionGroup("Players")
	PhysicsService:CollisionGroupSetCollidable("Loot", "Players", false)
end)

local params = OverlapParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { folder }

local T = workspace.Terrain

function Loot.Init(pd, collectedRE, petFetchRE, fullCallback)
	PD, CollectedRE, PetFetchRE, onFull = pd, collectedRE, petFetchRE, fullCallback
end

function Loot.SetCharacterGroup(char)
	local function set(p)
		if p:IsA("BasePart") then p.CollisionGroup = "Players" end
	end
	for _, d in ipairs(char:GetDescendants()) do set(d) end
	char.DescendantAdded:Connect(set)
end

local function stoneLook(matName)
	local mat = Enum.Material.Slate
	local col = Color3.fromRGB(125, 120, 112)
	if matName then
		pcall(function()
			local tm = Enum.Material[matName]
			col = T:GetMaterialColor(tm)
			mat = (matName == "Grass" or matName == "LeafyGrass") and Enum.Material.Ground or tm
		end)
	end
	return col, mat
end
Loot.StoneLook = stoneLook

local function makePiece(pos, size, stones, value, color, material, gem)
	local p = Instance.new("Part")
	p.Name = gem and "Gem" or "Stone"
	if gem then
		p.Size = Vector3.new(0.6, 1.0, 0.6) * size
		p.Material = (material == Enum.Material.Neon or material == Enum.Material.Foil) and material or Enum.Material.Glass
		p.Transparency = p.Material == Enum.Material.Glass and 0.1 or 0
		p.Reflectance = 0.2
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(color)
		pe.LightEmission = 1
		pe.Rate = 3
		pe.Lifetime = NumberRange.new(0.4, 0.8)
		pe.Speed = NumberRange.new(0.5, 1)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
		pe.Parent = p
	else
		p.Size = Vector3.new(size * (0.8 + math.random() * 0.4), size * (0.65 + math.random() * 0.3), size * (0.8 + math.random() * 0.4))
		p.Material = material
	end
	p.Color = color
	p.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
	p.CollisionGroup = "Loot"
	p.CustomPhysicalProperties = PhysicalProperties.new(2.4, 0.5, 0.15)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("Stones", stones)
	p:SetAttribute("Value", value)
	p:SetAttribute("Born", os.clock())
	if gem then p:SetAttribute("Gem", gem) end
	p.Parent = folder
	pcall(function() p:SetNetworkOwner(nil) end)
	return p
end

-- Камни из воронки. push — направление выброса (обычно к игроку)
function Loot.Spawn(origin, push, stones, value, matName, opts)
	opts = opts or {}
	if stones <= 0 then return true end
	if #folder:GetChildren() >= Config.Loot.Max then return false end
	local color, material = stoneLook(matName)
	if opts.color then color = opts.color end
	if opts.material then material = opts.material end
	local pieces = opts.pieces or math.clamp(math.ceil(stones / 8), 1, 3)
	for _ = 1, pieces do
		local st = stones / pieces
		local size = opts.size or math.clamp(0.55 + st ^ 0.42 * 0.32, 0.55, 3.4)
		local p = makePiece(origin + Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5) * 1.5, size, st, value / pieces, color, material, opts.gem)
		local v = (push or Vector3.zero) * (8 + math.random() * 8) + Vector3.new((math.random() - 0.5) * 14, 14 + math.random() * 12, (math.random() - 0.5) * 14)
		if opts.velocity then v = opts.velocity end
		p.AssemblyLinearVelocity = v
		p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 20
	end
	return true
end

-- Мгновенно в рюкзак (грави-пушка, чёрная дыра). Если места нет — камни падают на землю.
function Loot.Direct(player, origin, stones, value, matName, gem)
	local taken = PD.AddToBag(player, stones, value)
	if taken > 0 then
		local color = stoneLook(matName)
		local list = {}
		for i = 1, math.clamp(math.ceil(taken / 10), 1, 7) do
			list[i] = { origin + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 6, color, 0.8 + math.random() * 0.8, gem ~= nil }
		end
		CollectedRE:FireAllClients(player.UserId, list)
	end
	if taken < stones then
		Loot.Spawn(origin, Vector3.zero, stones - taken, value * (1 - taken / stones), matName, { gem = gem })
		if onFull then onFull(player) end
	end
end

local function take(player, p)
	local stones = p:GetAttribute("Stones") or 1
	local value = p:GetAttribute("Value") or 1
	local got = PD.AddToBag(player, stones, value)
	if got <= 0 then return false end
	if got < stones then
		p:SetAttribute("Stones", stones - got)
		p:SetAttribute("Value", value * (1 - got / stones))
		return true, false
	end
	return true, true
end

-- Магнит
task.spawn(function()
	while true do
		task.wait(0.1)
		if PD then
			for player, s in pairs(PD.States) do
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if hrp and PD.Space(player) > 0 then
					local radius = Config.Magnet[s.MagnetLevel].Radius
					local list, n = {}, 0
					for _, p in ipairs(workspace:GetPartBoundsInRadius(hrp.Position, radius, params)) do
						if n >= 14 then break end
						if p.Parent == folder and not p:GetAttribute("Claimed") then
							local ok, gone = take(player, p)
							if ok then
								n += 1
								list[n] = { p.Position, p.Color, p.Size.X, p:GetAttribute("Gem") ~= nil }
								if gone then p:Destroy() end
							end
							if PD.Space(player) <= 0 then
								if onFull then onFull(player) end
								break
							end
						end
					end
					if n > 0 then CollectedRE:FireAllClients(player.UserId, list) end
				end
			end
		end
	end
end)

-- Питомцы-носильщики
local nextFetch = {}
task.spawn(function()
	while true do
		task.wait(0.2)
		if PD then
			local now = os.clock()
			for player, s in pairs(PD.States) do
				if s.HelperTier > 0 and now >= (nextFetch[player] or 0) then
					local h = Config.Helpers[s.HelperTier]
					nextFetch[player] = now + h.Interval
					local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					local space = PD.Space(player)
					if hrp and space > 0 then
						local picks, targets = {}, {}
						for _, p in ipairs(workspace:GetPartBoundsInRadius(hrp.Position, h.Range, params)) do
							if #picks >= h.Carry then break end
							if p.Parent == folder and not p:GetAttribute("Claimed") then
								p:SetAttribute("Claimed", player.UserId)
								table.insert(picks, p)
								table.insert(targets, { p.Position, p.Color, p.Size.X, p:GetAttribute("Gem") ~= nil })
							end
						end
						if #picks > 0 then
							PetFetchRE:FireAllClients(player.UserId, targets)
							task.delay(0.55, function()
								for _, p in ipairs(picks) do
									if p.Parent == folder then
										if PD.States[player] then
											local ok, gone = take(player, p)
											if ok and gone then p:Destroy() else p:SetAttribute("Claimed", nil) end
										else
											p:SetAttribute("Claimed", nil)
										end
									end
								end
							end)
						end
					end
				end
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p) nextFetch[p] = nil end)

-- Уборка старых камней
task.spawn(function()
	while true do
		task.wait(3)
		local now = os.clock()
		for _, p in ipairs(folder:GetChildren()) do
			local born = p:GetAttribute("Born") or now
			if now - born > Config.Loot.Lifetime or p.CFrame.Y < -40 then p:Destroy() end
		end
	end
end)

function Loot.Clear()
	folder:ClearAllChildren()
end

return Loot
