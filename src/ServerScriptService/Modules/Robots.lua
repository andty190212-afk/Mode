-- Robots: роботы-копатели игроков. Сервер ведёт логику (куда идти, когда бить, сколько несут),
-- клиенты рисуют модель и анимацию по невидимому «корню» робота и событиям Robot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local MC = Config.Mountain
local Robots = {}
local folder = Instance.new("Folder")
folder.Name = "Robots"
folder.Parent = workspace
Robots.Folder = folder

local byOwner = {} -- player -> { robot, ... }
local deps         -- { PD, Mountain, Loot, Conveyor, damageNode, remote }
local nextId = 0

local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }

local function groundY(pos)
	local res = workspace:Raycast(pos + Vector3.new(0, 3.5, 0), Vector3.new(0, -60, 0), terrainParams)
	return res and res.Position.Y or 0
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

function Robots.ParseList(str)
	local out = {}
	for t in string.gmatch(str or "", "%d+") do
		local n = tonumber(t)
		if n and Config.Robots[n] then table.insert(out, n) end
		if #out >= Config.RobotSlots + 2 then break end -- больше 5 не бывает даже с пропусками
	end
	return out
end

----------------------------------------------------------------------
-- Создание / удаление
----------------------------------------------------------------------
local function spawnRobot(player, tier, pos)
	nextId += 1
	local def = Config.Robots[tier]
	local root = Instance.new("Part")
	root.Name = "Robot"
	root.Size = Vector3.new(2, 2, 2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(pos)
	root:SetAttribute("Owner", player.UserId)
	root:SetAttribute("OwnerName", player.DisplayName)
	root:SetAttribute("Tier", tier)
	root:SetAttribute("State", "idle")
	root:SetAttribute("Carry", 0)
	root:SetAttribute("Id", nextId)
	root.Parent = folder
	return {
		id = nextId, owner = player, tier = tier, def = def, part = root,
		pos = pos, face = Vector3.new(0, 0, -1), state = "idle", busyUntil = 0,
		carry = 0, carryValue = 0, carryColor = Color3.fromRGB(130, 124, 114), spot = nil,
		offset = (math.random() - 0.5) * 2,
	}
end

function Robots.RemovePlayer(player)
	for _, r in ipairs(byOwner[player] or {}) do r.part:Destroy() end
	byOwner[player] = nil
end

function Robots.Rebuild(player)
	local s = deps.PD.Get(player)
	if not s then return end
	Robots.RemovePlayer(player)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local base = hrp and hrp.Position or MC.SpawnPos
	local list = {}
	for n, tier in ipairs(Robots.ParseList(s.Robots)) do
		local a = n * 2.1
		local p = base + Vector3.new(math.cos(a) * 6, 0, math.sin(a) * 6)
		table.insert(list, spawnRobot(player, tier, Vector3.new(p.X, groundY(p + Vector3.new(0, 20, 0)), p.Z)))
	end
	byOwner[player] = list
end

-- покупка: свободный слот или замена самого слабого
function Robots.CanBuy(player, tier)
	local s = deps.PD.Get(player)
	local list = Robots.ParseList(s.Robots)
	local slots = deps.PD.RobotSlots(player)
	if #list < slots then return true, nil end
	local weakest, wi = math.huge, nil
	for i, t in ipairs(list) do
		if t < weakest then weakest, wi = t, i end
	end
	if tier <= weakest then return false, "Все " .. slots .. " места заняты роботами не слабее" end
	return true, wi
end

function Robots.Add(player, tier)
	local s = deps.PD.Get(player)
	local ok, replaceIdx = Robots.CanBuy(player, tier)
	if not ok then return false end
	local list = Robots.ParseList(s.Robots)
	if replaceIdx then list[replaceIdx] = tier else table.insert(list, tier) end
	table.sort(list, function(a, b) return a > b end)
	s.Robots = table.concat(list, ",")
	player:SetAttribute("Robots", s.Robots)
	Robots.Rebuild(player)
	return true
end

----------------------------------------------------------------------
-- Поиск места для копания
----------------------------------------------------------------------
local function anchorPos(r)
	local k, center = deps.Conveyor.NearestHopper(r.owner, r.pos)
	if k then return center end
	local hrp = r.owner.Character and r.owner.Character:FindFirstChild("HumanoidRootPart")
	return hrp and hrp.Position or r.pos
end

local function pickSpot(r)
	local M = deps.Mountain
	local R = M.R or MC.BaseRadius
	local a = anchorPos(r)
	local base = math.atan2(a.Z - MC.Center.Z, a.X - MC.Center.X)
	for attempt = 1, 10 do
		local spread = attempt <= 5 and 0.7 or 3.1
		local ang = base + r.offset * 0.35 + (math.random() - 0.5) * spread
		local y = 1.5 + math.random() * r.def.Reach * 0.6
		local dir = Vector3.new(-math.cos(ang), 0, -math.sin(ang))
		local origin = MC.Center + Vector3.new(math.cos(ang) * (R + 30), y, math.sin(ang) * (R + 30))
		local res = workspace:Raycast(origin, dir * (R + 30), terrainParams)
		if res and M.InDigZone(res.Position) then
			local stand = res.Position - dir * (r.def.Reach * 0.8)
			return { stand = Vector3.new(stand.X, groundY(Vector3.new(stand.X, res.Position.Y, stand.Z)), stand.Z), dir = dir, y = res.Position.Y }
		end
	end
	return nil
end

-- проверка забоя перед ударом: где сейчас поверхность
local function faceAhead(r)
	local spot = r.spot
	local from = Vector3.new(r.pos.X, spot.y, r.pos.Z)
	local res = workspace:Raycast(from, spot.dir * (r.def.Reach + 8), terrainParams)
	return res
end

----------------------------------------------------------------------
-- Тик
----------------------------------------------------------------------
local function setState(r, st)
	if r.state ~= st then
		r.state = st
		r.part:SetAttribute("State", st)
	end
end

local function moveToward(r, goal, dt)
	local d = flat(goal - r.pos)
	local dist = d.Magnitude
	local step = r.def.Speed * dt
	if dist <= math.max(step, 0.3) then
		r.pos = Vector3.new(goal.X, groundY(Vector3.new(goal.X, r.pos.Y, goal.Z)), goal.Z)
		return true
	end
	local u = d.Unit
	local np = r.pos + u * step
	r.pos = Vector3.new(np.X, groundY(Vector3.new(np.X, r.pos.Y, np.Z)), np.Z)
	r.face = u
	return false
end

local function strike(r)
	local res = faceAhead(r)
	if not res then
		-- забой ушёл вглубь: шагнуть вперёд или выбрать новое место
		local inward = r.pos + r.spot.dir * 3
		local R = deps.Mountain.R or MC.BaseRadius
		if flat(inward - MC.Center).Magnitude < R * 0.32 then
			r.spot = nil
		else
			r.spot.stand = inward
			setState(r, "walk")
		end
		return
	end
	local dist = (res.Position - Vector3.new(r.pos.X, r.spot.y, r.pos.Z)).Magnitude
	if dist > r.def.Reach then
		r.spot.stand = res.Position - r.spot.dir * (r.def.Reach * 0.8)
		setState(r, "walk")
		return
	end
	local hit = res.Position + r.spot.dir * (r.def.DigRadius * 0.3)
	r.face = r.spot.dir
	setState(r, "dig")
	r.busyUntil = os.clock() + r.def.Interval
	deps.remote:FireAllClients("swing", r.part, r.def.Windup, hit)
	task.delay(r.def.Windup, function()
		if not r.part.Parent or deps.Mountain.Phase ~= "Mining" then return end
		local M = deps.Mountain
		M.LastDigFound = 0
		local stones, value, mat = M.Dig(hit, r.def.DigRadius, r.def.Power, r.owner)
		local color = deps.Loot.StoneLook(mat)
		deps.remote:FireAllClients("hit", r.part, hit, r.def.DigRadius, color, stones, mat)
		local happy = (M.LastDigFound or 0) > 0
		for _, m in ipairs(M.NodesInRadius(hit, r.def.DigRadius + 1)) do
			if deps.damageNode(r.owner, m, r.def.NodeDamage, hit, r.def.ToolTier, true) then happy = true end
		end
		if stones > 0 then
			value *= deps.PD.WorldValue()
			local k = deps.Conveyor.NearestHopper(r.owner, r.pos)
			if k then
				r.carry += stones
				r.carryValue += value
				r.carryColor = color
				r.part:SetAttribute("Carry", math.clamp(math.floor(r.carry / r.def.Carry * 20) / 20, 0, 1))
			else
				deps.Loot.Direct(r.owner, hit + Vector3.new(0, 1.5, 0), stones, value, mat)
			end
		end
		if happy then deps.remote:FireAllClients("happy", r.part) end
	end)
end

local function tickRobot(r, dt, now)
	local M = deps.Mountain
	if not r.owner.Parent then return end
	if now < r.busyUntil then return end
	local hrp = r.owner.Character and r.owner.Character:FindFirstChild("HumanoidRootPart")
	-- нет копания: ходит за хозяином
	if M.Phase ~= "Mining" then
		r.spot = nil
		if hrp then
			local behind = hrp.Position + Vector3.new(math.cos(r.id * 2.1) * 7, 0, math.sin(r.id * 2.1) * 7)
			if flat(behind - r.pos).Magnitude > 2 then
				setState(r, "walk")
				moveToward(r, behind, dt)
			else
				setState(r, "idle")
			end
		else
			setState(r, "idle")
		end
		return
	end
	-- полный кузов: к воронке
	if r.carry >= r.def.Carry then
		local k, center = deps.Conveyor.NearestHopper(r.owner, r.pos)
		if not k then
			deps.Loot.Direct(r.owner, r.pos + Vector3.new(0, 2, 0), r.carry, r.carryValue, nil)
			r.carry, r.carryValue = 0, 0
			r.part:SetAttribute("Carry", 0)
			return
		end
		local toR = flat(r.pos - center)
		local stand = center + (toR.Magnitude > 0.1 and toR.Unit or Vector3.xAxis) * (3.2 + r.def.Reach * 0.25)
		if not moveToward(r, stand, dt) then
			setState(r, "walk")
			return
		end
		r.face = flat(center - r.pos).Magnitude > 0.1 and flat(center - r.pos).Unit or r.face
		setState(r, "dump")
		r.busyUntil = now + 1.3
		deps.remote:FireAllClients("dump", r.part, center + Vector3.new(0, 3.4, 0), r.carryColor)
		local stones, value, color = r.carry, r.carryValue, r.carryColor
		r.carry, r.carryValue = 0, 0
		task.delay(0.8, function()
			deps.Conveyor.AddToHopper(k, stones, value, color)
			r.part:SetAttribute("Carry", 0)
		end)
		return
	end
	-- найти забой
	if not r.spot then
		r.spot = pickSpot(r)
		if not r.spot then
			setState(r, "idle")
			r.busyUntil = now + 1
			return
		end
	end
	if flat(r.spot.stand - r.pos).Magnitude > 0.6 then
		setState(r, "walk")
		moveToward(r, r.spot.stand, dt)
		return
	end
	strike(r)
end

function Robots.Init(d)
	deps = d
	task.spawn(function()
		local dt = 0.1
		while true do
			task.wait(dt)
			local now = os.clock()
			for _, list in pairs(byOwner) do
				for _, r in ipairs(list) do
					local ok, err = pcall(tickRobot, r, dt, now)
					if not ok then warn("[Robot]", err) end
					if r.part.Parent then
						local cf = CFrame.lookAt(r.pos, r.pos + r.face)
						if (r.part.CFrame.Position - cf.Position).Magnitude > 0.02 or r.part.CFrame.LookVector:Dot(cf.LookVector) < 0.999 then
							r.part.CFrame = cf
						end
					end
				end
			end
		end
	end)
end

function Robots.CountFor(player)
	return #(byOwner[player] or {})
end

return Robots
