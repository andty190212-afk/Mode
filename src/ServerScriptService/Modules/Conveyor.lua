-- Conveyor: конвейеры, которые строят игроки.
-- Сетка 4×4 studs, у каждой клетки направление. Камни из приёмной воронки едут по ленте
-- к переработчику. Сервер считает путь и время в пути, клиенты рисуют камни по тому же пути.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local BC = Config.Belt
local CELL = BC.Cell
local MC = Config.Mountain
local Conveyor = {}

local folder = Instance.new("Folder")
folder.Name = "Conveyors"
folder.Parent = workspace
Conveyor.Folder = folder

-- 0: +Z, 1: +X, 2: -Z, 3: -X
local DIRS = { [0] = { 0, 1 }, [1] = { 1, 0 }, [2] = { 0, -1 }, [3] = { -1, 0 } }
local KIND_CHAR = { belt = "b", hopper = "h", booster = "s", crusher = "c" }
local CHAR_KIND = { b = "belt", h = "hopper", s = "booster", c = "crusher" }

local grid = {}    -- "i,j" -> piece
local owned = {}   -- player -> { [key] = piece }
local hoppers = {} -- key -> state
local deps         -- { PD, Mountain, deliver, remote, notify }

local function key(i, j) return i .. "," .. j end
local function cellCenter(i, j) return Vector3.new(i * CELL, 0, j * CELL) end
local function toCell(pos) return math.floor(pos.X / CELL + 0.5), math.floor(pos.Z / CELL + 0.5) end
Conveyor.Key, Conveyor.CellCenter, Conveyor.ToCell, Conveyor.DIRS = key, cellCenter, toCell, DIRS

-- клетка касается площадки переработчика (22×22)
local function inIntake(c)
	local d = c - MC.ProcessorPos
	return math.abs(d.X) < 13 and math.abs(d.Z) < 13
end
Conveyor.InIntake = inIntake

local worldParams = OverlapParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Include

-- Общие правила стройки (клиент повторяет их для предпросмотра)
function Conveyor.CheckCell(i, j, mountainR)
	local c = cellCenter(i, j)
	if grid[key(i, j)] then return false, "Клетка занята" end
	local flat = Vector3.new(c.X - MC.Center.X, 0, c.Z - MC.Center.Z).Magnitude
	if flat < mountainR + BC.MountainGap then return false, "Слишком близко к горе" end
	if flat > BC.BuildRadius then return false, "Слишком далеко" end
	local d = c - MC.ProcessorPos
	if math.abs(d.X) < 13 and d.Z > -13 and d.Z < 28 then return false, "Здесь переработчик" end
	if math.abs(c.X) < 10 and c.Z > MC.ProcessorPos.Z + 20 and c.Z < MC.SiteCenter.Z then return false, "Здесь большой конвейер" end
	if (c - MC.SiteCenter).Magnitude < MC.MaxRadius * 0.72 + 18 then return false, "Здесь стройка горы" end
	if (c - MC.SpawnPos).Magnitude < 12 then return false, "Здесь точка появления" end
	if (c - Config.Pebble.HallPos).Magnitude < 26 then return false, "Здесь Зал славы" end
	local world = workspace:FindFirstChild("World")
	if world then
		worldParams.FilterDescendantsInstances = { world }
		local hits = workspace:GetPartBoundsInBox(CFrame.new(c + Vector3.new(0, 3, 0)), Vector3.new(3.6, 5, 3.6), worldParams)
		if #hits > 0 then return false, "Мешает дерево или фонарь" end
	end
	return true
end

local function count(player, kind)
	local n = 0
	for _, p in pairs(owned[player] or {}) do
		if p.kind == kind then n += 1 end
	end
	return n
end
Conveyor.Count = count

local function saveLayout(player)
	local s = deps.PD.Get(player)
	if not s then return end
	local out = {}
	for _, p in pairs(owned[player] or {}) do
		table.insert(out, KIND_CHAR[p.kind] .. "," .. p.i .. "," .. p.j .. "," .. p.dir)
	end
	s.Layout = table.concat(out, ";")
	player:SetAttribute("PieceCount", #out)
end

----------------------------------------------------------------------
-- Пути
----------------------------------------------------------------------
local function computePath(h)
	local start = h.piece
	local cells = { start }
	local visited = { [start.key] = true }
	local cur = start
	while #cells < 240 do
		local d = DIRS[cur.dir]
		local ni, nj = cur.i + d[1], cur.j + d[2]
		if inIntake(cellCenter(ni, nj)) then return cells, true, nil end
		local k = key(ni, nj)
		local nxt = grid[k]
		if not nxt or nxt.owner ~= start.owner or nxt.kind == "hopper" or visited[k] then return cells, false, cur end
		visited[k] = true
		table.insert(cells, nxt)
		cur = nxt
	end
	return cells, false, cur
end

local function sendPath(h, toPlayer)
	local flat, times = {}, {}
	local speed = Config.BeltSpeed(deps.PD.Get(h.piece.owner) and deps.PD.Get(h.piece.owner).BeltSpeed or 0)
	local total, crushers = 0, 0
	for _, p in ipairs(h.path) do
		table.insert(flat, p.i)
		table.insert(flat, p.j)
		local t = CELL / (speed * (p.kind == "booster" and 2 or 1))
		table.insert(times, math.floor(t * 1000 + 0.5) / 1000)
		total += t
		if p.kind == "crusher" then crushers += 1 end
	end
	h.travel = total + 0.45
	h.mult = 1 + math.min(crushers, BC.MaxCrushers) * BC.CrusherBonus
	local args = { "path", h.piece.key, h.version, h.piece.owner.UserId, flat, times, h.ok, h.dead and h.dead.key or "" }
	if toPlayer then
		deps.remote:FireClient(toPlayer, table.unpack(args))
	else
		deps.remote:FireAllClients(table.unpack(args))
	end
end

local function refreshPaths(player)
	for _, h in pairs(hoppers) do
		if h.piece.owner == player then
			h.path, h.ok, h.dead = computePath(h)
			h.version += 1
			h.piece.part:SetAttribute("Blocked", not h.ok)
			h.piece.part:SetAttribute("Dead", h.dead and h.dead.key or "")
			sendPath(h)
		end
	end
end
Conveyor.RefreshPaths = refreshPaths

function Conveyor.SendPaths(player)
	for _, h in pairs(hoppers) do
		if h.path then sendPath(h, player) end
	end
end

----------------------------------------------------------------------
-- Клетки
----------------------------------------------------------------------
local function create(player, kind, i, j, dir)
	local k = key(i, j)
	local p = Instance.new("Part")
	p.Name = kind
	p.Anchored = true
	local tall = kind == "hopper" and 3.6 or (kind == "crusher" and 2.6 or 1)
	p.Size = Vector3.new(CELL, tall, CELL)
	p.CFrame = CFrame.new(cellCenter(i, j) + Vector3.new(0, tall / 2, 0))
	p.Transparency = 1
	p.CanTouch = false
	p:SetAttribute("Owner", player.UserId)
	p:SetAttribute("Kind", kind)
	p:SetAttribute("Dir", dir)
	p:SetAttribute("I", i)
	p:SetAttribute("J", j)
	p.Parent = folder
	local piece = { owner = player, kind = kind, dir = dir, i = i, j = j, key = k, part = p }
	grid[k] = piece
	owned[player] = owned[player] or {}
	owned[player][k] = piece
	if kind == "hopper" then
		hoppers[k] = { piece = piece, buffer = 0, value = 0, nextEmit = 0, version = 0, color = Color3.fromRGB(130, 124, 114) }
		p:SetAttribute("Fill", 0)
	end
	return piece
end

local function destroy(piece)
	local h = hoppers[piece.key]
	if h then
		if h.buffer > 0 and piece.owner.Parent then
			-- остаток в воронке — сразу деньгами
			deps.PD.AddCoins(piece.owner, h.value * deps.PD.Multiplier(piece.owner))
		end
		hoppers[piece.key] = nil
		deps.remote:FireAllClients("path", piece.key, -1, piece.owner.UserId, {}, {}, false, "")
	end
	grid[piece.key] = nil
	if owned[piece.owner] then owned[piece.owner][piece.key] = nil end
	piece.part:Destroy()
end

function Conveyor.Place(player, kind, i, j, dir, free)
	local def = Config.PieceDef(kind)
	local s = deps.PD.Get(player)
	if not def or not s then return false, "?" end
	if typeof(i) ~= "number" or typeof(j) ~= "number" or i ~= i or j ~= j then return false, "?" end
	i, j = math.floor(i), math.floor(j)
	dir = math.floor(tonumber(dir) or 0) % 4
	if count(player, kind) >= def.Max then return false, "Лимит: " .. def.Max .. " шт." end
	local ok, msg = Conveyor.CheckCell(i, j, deps.Mountain.R or MC.BaseRadius)
	if not ok then return false, msg end
	if not free then
		if s.Coins < def.Price then return false, "Не хватает " .. Config.Format(def.Price - s.Coins) .. " 🪙" end
		deps.PD.AddCoins(player, -def.Price)
	end
	create(player, kind, i, j, dir)
	saveLayout(player)
	refreshPaths(player)
	return true, def.Name
end

function Conveyor.Remove(player, i, j)
	local piece = grid[key(i, j)]
	if not piece or piece.owner ~= player then return false, "Это не твоя клетка" end
	local def = Config.PieceDef(piece.kind)
	destroy(piece)
	deps.PD.AddCoins(player, def.Price)
	saveLayout(player)
	refreshPaths(player)
	return true, "+" .. Config.Format(def.Price) .. " 🪙"
end

function Conveyor.Rotate(player, i, j, dir)
	local piece = grid[key(i, j)]
	if not piece or piece.owner ~= player then return false, "Это не твоя клетка" end
	piece.dir = math.floor(tonumber(dir) or 0) % 4
	piece.part:SetAttribute("Dir", piece.dir)
	saveLayout(player)
	refreshPaths(player)
	return true, ""
end

-- RemoteFunction Build
function Conveyor.Handle(player, action, kind, i, j, dir)
	if typeof(i) ~= "number" or typeof(j) ~= "number" then return false, "?" end
	if action == "place" then
		return Conveyor.Place(player, kind, i, j, dir)
	elseif action == "remove" then
		return Conveyor.Remove(player, math.floor(i), math.floor(j))
	elseif action == "rotate" then
		return Conveyor.Rotate(player, math.floor(i), math.floor(j), dir)
	end
	return false, "?"
end

----------------------------------------------------------------------
-- Воронки: приём камней
----------------------------------------------------------------------
function Conveyor.NearestHopper(player, pos)
	local best, bd = nil, math.huge
	for _, h in pairs(hoppers) do
		if h.piece.owner == player then
			local d = (h.piece.part.Position - pos).Magnitude
			if d < bd then best, bd = h, d end
		end
	end
	return best and best.piece.key, best and cellCenter(best.piece.i, best.piece.j), bd
end

function Conveyor.AddToHopper(k, stones, value, color)
	local h = hoppers[k]
	if not h or stones <= 0 then return false end
	h.buffer += stones
	h.value += value
	if color then h.color = color end
	h.piece.part:SetAttribute("Fill", math.floor(h.buffer))
	return true
end

----------------------------------------------------------------------
-- Сохранение / выход / рост горы
----------------------------------------------------------------------
function Conveyor.Restore(player)
	local s = deps.PD.Get(player)
	if not s or s.Layout == "" then return end
	local refund = 0
	for entry in string.gmatch(s.Layout, "[^;]+") do
		local c, i, j, d = string.match(entry, "^(%a),(-?%d+),(-?%d+),(%d)$")
		local kind = c and CHAR_KIND[c]
		if kind then
			local ok = Conveyor.Place(player, kind, tonumber(i), tonumber(j), tonumber(d), true)
			if not ok then refund += Config.PieceDef(kind).Price end
		end
	end
	if refund > 0 then
		deps.PD.AddCoins(player, refund)
		deps.notify(player, "announceLocal", "🏗 Часть конвейера не поместилась — возвращено " .. Config.Format(refund) .. " 🪙")
	end
	saveLayout(player)
end

function Conveyor.RemovePlayer(player)
	saveLayout(player)
	for _, piece in pairs(owned[player] or {}) do destroy(piece) end
	owned[player] = nil
end

-- гора выросла: убрать клетки, которые оказались слишком близко
function Conveyor.ClearZone(R)
	local refunds = {}
	for _, piece in pairs(grid) do
		local c = cellCenter(piece.i, piece.j)
		if Vector3.new(c.X - MC.Center.X, 0, c.Z - MC.Center.Z).Magnitude < R + BC.MountainGap then
			local plr = piece.owner
			refunds[plr] = (refunds[plr] or 0) + Config.PieceDef(piece.kind).Price
			destroy(piece)
		end
	end
	for plr, amount in pairs(refunds) do
		deps.PD.AddCoins(plr, amount)
		saveLayout(plr)
		refreshPaths(plr)
		deps.notify(plr, "announceLocal", "🏔 Гора выросла и задела твой конвейер. Возвращено " .. Config.Format(amount) .. " 🪙")
	end
end

----------------------------------------------------------------------
-- Цикл
----------------------------------------------------------------------
local function emit(h, now)
	local take = math.min(h.buffer, math.max(8, h.buffer * 0.22))
	local val = h.value * (take / h.buffer)
	h.buffer -= take
	h.value -= val
	if h.buffer < 0.01 then h.buffer, h.value = 0, 0 end
	h.nextEmit = now + BC.EmitInterval
	local owner, mult = h.piece.owner, h.mult or 1
	deps.remote:FireAllClients("item", h.piece.key, h.version, owner.UserId, take, h.color)
	task.delay(h.travel or 3, function()
		if owner.Parent then deps.deliver(owner, take, val, mult) end
	end)
end

function Conveyor.Init(d)
	deps = d
	-- выпуск камней из воронок
	task.spawn(function()
		while true do
			task.wait(0.15)
			local now = os.clock()
			for _, h in pairs(hoppers) do
				if h.buffer > 0 and now >= h.nextEmit then
					if not h.path then
						h.path, h.ok, h.dead = computePath(h)
						h.version += 1
						sendPath(h)
					end
					if h.ok then emit(h, now) end
				end
				local fill = math.floor(h.buffer)
				if h.piece.part:GetAttribute("Fill") ~= fill then h.piece.part:SetAttribute("Fill", fill) end
			end
		end
	end)
	-- игрок высыпает рюкзак в свою воронку
	task.spawn(function()
		local last = {}
		while true do
			task.wait(0.25)
			for _, player in ipairs(Players:GetPlayers()) do
				local s = deps.PD.Get(player)
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if s and hrp and s.BagCount > 0 and owned[player] and os.clock() - (last[player] or 0) > 0.6 then
					for k, h in pairs(hoppers) do
						if h.piece.owner == player then
							local c = h.piece.part.Position
							local dxz = Vector3.new(hrp.Position.X - c.X, 0, hrp.Position.Z - c.Z).Magnitude
							if dxz <= BC.DumpRadius and math.abs(hrp.Position.Y - c.Y) < 9 then
								last[player] = os.clock()
								local stones, value = deps.PD.EmptyBag(player)
								Conveyor.AddToHopper(k, stones, value, nil)
								deps.remote:FireAllClients("dump", k, player.UserId, stones)
								break
							end
						end
					end
				end
			end
		end
	end)
	-- новые игроки получают текущие пути
	Players.PlayerAdded:Connect(function(p)
		task.wait(3)
		if p.Parent then Conveyor.SendPaths(p) end
	end)
end

return Conveyor
