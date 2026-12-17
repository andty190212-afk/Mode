-- Chests: сундуки внутри горы (и «клад» на склоне во время события).
-- Сундук — узел в папке Ores: бьётся как руда, но открыть можно только инструментом не слабее MinTier.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Chests = {}
local deps -- { PD, Mountain, Pebbles, Quests, FX, notify, announce }
local C = Color3.fromRGB

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do p[k] = v end
	p.Parent = parent
	return p
end

-- модель сундука: корпус, крышка-полуцилиндр, оковка, замок, свечение
local function build(tier, cf, surface)
	local def = Config.Chests[tier]
	local m = Instance.new("Model")
	m.Name = "Chest"
	local base = part({ Name = "Base", Size = Vector3.new(3.4, 1.8, 2.3), CFrame = cf * CFrame.new(0, 0.9, 0), Color = def.Body, Material = def.Material, CanQuery = true }, m)
	part({ Name = "Lid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 2.3, 2.3), CFrame = cf * CFrame.new(0, 1.8, 0), Color = def.Body:Lerp(C(255, 255, 255), 0.08), Material = def.Material, CanQuery = true }, m)
	for _, x in ipairs({ -1.1, 1.1 }) do
		part({ Name = "Band", Size = Vector3.new(0.3, 1.86, 2.36), CFrame = cf * CFrame.new(x, 0.9, 0), Color = def.Trim, Material = Enum.Material.Metal, CanQuery = true }, m)
		part({ Name = "LidBand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2.36, 2.36), CFrame = cf * CFrame.new(x, 1.8, 0), Color = def.Trim, Material = Enum.Material.Metal, CanQuery = true }, m)
	end
	part({ Name = "Lock", Size = Vector3.new(0.6, 0.7, 0.25), CFrame = cf * CFrame.new(0, 1.5, -1.2), Color = C(255, 225, 120), Material = Enum.Material.Neon, CanQuery = true }, m)
	local glow = Instance.new("PointLight")
	glow.Color = def.Body:Lerp(C(255, 230, 150), 0.5)
	glow.Range = surface and 16 or 9
	glow.Brightness = surface and 2.2 or 1.2
	glow.Shadows = false
	glow.Parent = base
	local sp = Instance.new("ParticleEmitter")
	sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sp.Color = ColorSequence.new(C(255, 240, 170))
	sp.LightEmission = 1
	sp.Rate = surface and 8 or 3
	sp.Lifetime = NumberRange.new(0.6, 1.2)
	sp.Speed = NumberRange.new(0.5, 1.5)
	sp.SpreadAngle = Vector2.new(180, 180)
	sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.45), NumberSequenceKeypoint.new(1, 0) })
	sp.Parent = base
	if surface then
		-- луч-маяк, чтобы клад было видно издалека
		part({ Name = "Beacon", Shape = Enum.PartType.Cylinder, Size = Vector3.new(60, 1.4, 1.4), CFrame = cf * CFrame.new(0, 31, 0) * CFrame.Angles(0, 0, math.pi / 2),
			Color = C(255, 220, 110), Material = Enum.Material.Neon, Transparency = 0.55, CastShadow = false, CanQuery = false }, m)
	end
	m.PrimaryPart = base
	local n = math.max(deps.Mountain.Number, 1)
	local hp = math.floor(def.HP * (1 + (n - 1) * 0.6))
	m:SetAttribute("Chest", tier)
	m:SetAttribute("MinTier", def.MinTier)
	m:SetAttribute("HP", hp)
	m:SetAttribute("MaxHP", hp)
	m.Parent = deps.Mountain.Folders.Ores
	return m
end

local function pickTier(maxTier)
	local total = 0
	for i, d in ipairs(Config.Chests) do
		if i <= maxTier then total += d.Weight end
	end
	local r = math.random() * total
	for i, d in ipairs(Config.Chests) do
		if i <= maxTier then
			r -= d.Weight
			if r <= 0 then return i end
		end
	end
	return 1
end

-- после роста горы: закопать сундуки
function Chests.Setup()
	local M = deps.Mountain
	local n = math.max(M.Number, 1)
	local cc = Config.ChestsPerMountain
	local count = math.min(cc.Base + cc.Per * (n - 1), cc.Max)
	local R = M.R or Config.Mountain.BaseRadius
	local placed = 0
	for _ = 1, count do
		local p = deps.Pebbles.HidePoint(3 + math.random() * 9, R)
		if p then
			build(pickTier(#Config.Chests), CFrame.new(p - Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, math.random() * 6.28, 0), false)
			placed += 1
		end
	end
	return placed
end

-- событие «Клад»: сундук прямо на склоне, с маяком
function Chests.PlaceSurface(pos, normal, tier)
	tier = tier and math.clamp(math.floor(tier), 1, #Config.Chests) or pickTier(3)
	local up = normal or Vector3.new(0, 1, 0)
	local cf = CFrame.new(pos + up * 0.2) * CFrame.Angles(0, math.random() * 6.28, 0)
	local m = build(tier, cf, true)
	return m, Config.Chests[tier]
end

-- сундук разбит (вызывается из damageNode; модель уже удалена)
function Chests.Open(player, tier, pos)
	tier = math.clamp(tonumber(tier) or 1, 1, #Config.Chests)
	local def = Config.Chests[tier]
	local reward = math.floor(deps.PD.ProgressBase(player) * def.Mult)
	deps.PD.AddCoins(player, reward)
	local s = deps.PD.Get(player)
	if s then
		s.ChestsOpened += 1
		player:SetAttribute("ChestsOpened", s.ChestsOpened)
	end
	deps.FX:FireAllClients("chestOpen", pos, tier, player.UserId)
	deps.notify(player, "chest", def.Name, reward)
	if tier >= 3 then
		deps.announce("🧰 " .. player.DisplayName .. " открыл(а) " .. def.Name .. "!", def.Body)
	end
	if deps.Quests then deps.Quests.Add(player, "chests", 1) end
end

function Chests.Init(d)
	deps = d
end

return Chests
