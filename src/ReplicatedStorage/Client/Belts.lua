-- Belts: клиентская отрисовка конвейеров. Сервер хранит невидимые клетки (workspace.Conveyors)
-- и присылает пути; здесь — модели лент, поворотов, ускорителей, дробилок и воронок,
-- бегущие планки ленты, вращающиеся валы и камни, которые едут по пути до переработчика.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Belts = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local C = Color3.fromRGB
local M = Enum.Material
local BC = Config.Belt
local CELL = BC.Cell
local MC = Config.Mountain
local DIRS = { [0] = Vector3.new(0, 0, 1), [1] = Vector3.new(1, 0, 0), [2] = Vector3.new(0, 0, -1), [3] = Vector3.new(-1, 0, 0) }
local DIRIJ = { [0] = { 0, 1 }, [1] = { 1, 0 }, [2] = { 0, -1 }, [3] = { -1, 0 } }
local TOP = 0.55 -- высота полотна ленты

local FX, Sound, UI, Ambient
local vis = Instance.new("Folder")
vis.Name = "BeltVisuals"
vis.Parent = workspace

local pieces = {} -- key -> { src, kind, dir, owner, i, j, model, parts, slats, rollers, ... }
local paths = {}  -- hopperKey -> { version, owner, cells, times, total, ok, dead }
local items = {}

local function key(i, j) return i .. "," .. j end
local function center(i, j) return Vector3.new(i * CELL, 0, j * CELL) end
local function yawCF(i, j, dir) return CFrame.new(center(i, j)) * CFrame.Angles(0, dir * math.pi / 2, 0) end
Belts.Key, Belts.Center = key, center

----------------------------------------------------------------------
-- Детали
----------------------------------------------------------------------
local function mk(parent, shape, size, cf, color, mat, extra)
	local p = Instance.new("Part")
	if shape == "Ball" then p.Shape = Enum.PartType.Ball elseif shape == "Cyl" then p.Shape = Enum.PartType.Cylinder end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra then
		for k, v in pairs(extra) do p[k] = v end
	end
	p.Parent = parent
	return p
end

local RAIL = C(255, 196, 40)
local FRAME = C(70, 74, 82)
local RUBBER = C(34, 35, 38)

-- открытые стороны клетки: выход и входы от соседей того же хозяина
local function openSides(pc)
	local open = { [pc.dir] = true }
	for d = 0, 3 do
		local v = DIRIJ[d]
		local nb = pieces[key(pc.i + v[1], pc.j + v[2])]
		if nb and nb.owner == pc.owner then
			local out = DIRIJ[nb.dir]
			if nb.i + out[1] == pc.i and nb.j + out[2] == pc.j then open[d] = true end
		end
	end
	return open
end

local function chevron(model, base, y, color, z, glow)
	for s = -1, 1, 2 do
		mk(model, "Block", Vector3.new(0.24, 0.07, 1.25), base * CFrame.new(s * 0.45, y, (z or 0) + 0.05) * CFrame.Angles(0, -s * math.pi / 4, 0), color, M.Neon, { CastShadow = false, Transparency = glow or 0 })
	end
end

local function beltBody(pc, model, base, open, booster)
	mk(model, "Block", Vector3.new(3.9, 0.45, 3.9), base * CFrame.new(0, 0.225, 0), FRAME, M.DiamondPlate)
	mk(model, "Block", Vector3.new(3.2, 0.1, 3.98), base * CFrame.new(0, 0.5, 0), RUBBER, M.Fabric)
	-- бортики (в мировых осях)
	local c = center(pc.i, pc.j)
	for d = 0, 3 do
		if not open[d] then
			local v = DIRS[d]
			local sz = v.X ~= 0 and Vector3.new(0.32, 0.42, 4) or Vector3.new(4, 0.42, 0.32)
			mk(model, "Block", sz, CFrame.new(c + v * 1.84 + Vector3.new(0, 0.72, 0)), booster and C(60, 210, 255) or RAIL, M.Metal)
			mk(model, "Block", sz * Vector3.new(1, 0.25, 1) + (v.X ~= 0 and Vector3.new(0.02, 0, 0) or Vector3.new(0, 0, 0.02)), CFrame.new(c + v * 1.84 + Vector3.new(0, 0.95, 0)), C(30, 30, 34), M.Metal)
		end
	end
	-- ролики по краям полотна
	for _, z in ipairs({ -1.75, 1.75 }) do
		mk(model, "Cyl", Vector3.new(3.3, 0.36, 0.36), base * CFrame.new(0, 0.42, z), C(150, 155, 165), M.Metal)
	end
	if booster then
		chevron(model, base, 0.58, C(80, 230, 255), -0.8)
		chevron(model, base, 0.58, C(80, 230, 255), 0.7)
		for s = -1, 1, 2 do
			local m = mk(model, "Block", Vector3.new(0.5, 0.6, 1.6), base * CFrame.new(s * 2.2, 0.4, 0), C(40, 60, 80), M.Metal)
			mk(model, "Block", Vector3.new(0.1, 0.2, 1.3), m.CFrame * CFrame.new(s * 0.26, 0.05, 0), C(80, 230, 255), M.Neon, { CastShadow = false })
		end
	else
		chevron(model, base, 0.58, C(255, 235, 140), 0, 0.15)
	end
	-- бегущие планки
	pc.slats = {}
	for k = 0, 1 do
		local s = mk(model, "Block", Vector3.new(3.1, 0.06, 0.22), base * CFrame.new(0, 0.57, -1 + k * 2), C(58, 60, 66), M.Metal, { CastShadow = false })
		table.insert(pc.slats, { part = s, phase = k * 2 })
	end
end

local function hopperBody(pc, model, base)
	for _, x in ipairs({ -1.75, 1.75 }) do
		for _, z in ipairs({ -1.75, 1.75 }) do
			mk(model, "Block", Vector3.new(0.4, 2.6, 0.4), base * CFrame.new(x, 1.3, z), FRAME, M.Metal)
		end
	end
	mk(model, "Block", Vector3.new(2.4, 0.9, 2.4), base * CFrame.new(0, 1.35, 0), C(90, 94, 104), M.Metal)
	for k = 0, 3 do
		local r = CFrame.Angles(0, k * math.pi / 2, 0)
		mk(model, "Block", Vector3.new(3.7, 0.22, 2.4), base * r * CFrame.new(0, 2.6, 1.32) * CFrame.Angles(-0.87, 0, 0), C(232, 120, 40), M.Metal)
		mk(model, "Block", Vector3.new(4.3, 0.32, 0.32), base * r * CFrame.new(0, 3.5, 2.12), RAIL, M.Metal)
	end
	-- жёлоб на выход
	mk(model, "Block", Vector3.new(1.6, 0.5, 2.1), base * CFrame.new(0, 0.6, 1.0), C(90, 94, 104), M.Metal)
	mk(model, "Block", Vector3.new(1.2, 0.1, 2.1), base * CFrame.new(0, 0.86, 1.0), RUBBER, M.Fabric)
	chevron(model, base, 0.9, C(255, 235, 140), 1.2, 0.2)
	pc.pile = mk(model, "Ball", Vector3.new(2.6, 2.6, 2.6), base * CFrame.new(0, 1.8, 0), C(130, 124, 114), M.Slate)
	pc.pile.Transparency = 1
	-- кольцо, где высыпается рюкзак (только своё)
	if pc.owner == player.UserId then
		pc.ring = mk(model, "Cyl", Vector3.new(0.08, BC.DumpRadius * 2, BC.DumpRadius * 2), CFrame.new(center(pc.i, pc.j) + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.pi / 2), C(255, 215, 90), M.Neon, { Transparency = 0.85, CastShadow = false })
	end
	-- подпись
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(210, 52)
	bb.StudsOffset = Vector3.new(0, 4.6, 0)
	bb.MaxDistance = 90
	bb.LightInfluence = 0
	bb.Adornee = pc.pile
	bb.Parent = model
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextStrokeTransparency = 0.25
	t.TextColor3 = C(255, 230, 150)
	t.Parent = bb
	pc.label = t
end

local function crusherBody(pc, model, base, open)
	beltBody(pc, model, base, open, false)
	for s = -1, 1, 2 do
		mk(model, "Block", Vector3.new(0.5, 2.3, 3.7), base * CFrame.new(s * 1.85, 1.65, 0), C(60, 64, 72), M.Metal)
		mk(model, "Block", Vector3.new(0.12, 0.5, 3.0), base * CFrame.new(s * 2.12, 2.1, 0), C(255, 140, 30), M.Neon, { CastShadow = false })
	end
	for k = -2, 1 do
		mk(model, "Block", Vector3.new(4.2, 0.4, 0.95), base * CFrame.new(0, 2.95, k * 0.95 + 0.475), (k % 2 == 0) and C(255, 200, 40) or C(30, 30, 32), M.Metal)
	end
	local lamp = mk(model, "Ball", Vector3.new(0.55, 0.55, 0.55), base * CFrame.new(1.4, 3.3, -1.2), C(255, 120, 30), M.Neon, { CastShadow = false })
	local l = Instance.new("PointLight")
	l.Color = C(255, 140, 50)
	l.Range = 9
	l.Brightness = 1
	l.Shadows = false
	l.Parent = lamp
	pc.lamp = lamp
	pc.rollers = {}
	for r = -1, 1, 2 do
		local c0 = CFrame.new(0, 1.35, r * 0.55)
		local entry = { c0 = c0, sign = r, parts = {} }
		table.insert(entry.parts, { part = mk(model, "Cyl", Vector3.new(3.1, 0.95, 0.95), base * c0, C(120, 124, 132), M.Metal), off = CFrame.identity })
		for k = 0, 5 do
			local a = k * math.pi / 3
			local off = CFrame.Angles(a, 0, 0) * CFrame.new(0, 0.52, 0)
			for x = -1, 1 do
				table.insert(entry.parts, { part = mk(model, "Block", Vector3.new(0.35, 0.3, 0.3), base * c0 * CFrame.new(x * 1.0, 0, 0) * off, C(200, 205, 215), M.Metal), off = CFrame.new(x * 1.0, 0, 0) * off })
			end
		end
		table.insert(pc.rollers, entry)
	end
end

local function buildPiece(pc)
	if pc.model then pc.model:Destroy() end
	local model = Instance.new("Model")
	model.Name = pc.kind
	pc.slats, pc.rollers, pc.pile, pc.ring, pc.label, pc.lamp, pc.dead = nil, nil, nil, nil, nil, nil, nil
	local base = yawCF(pc.i, pc.j, pc.dir)
	if pc.kind == "hopper" then
		hopperBody(pc, model, base)
	elseif pc.kind == "crusher" then
		crusherBody(pc, model, base, openSides(pc))
	else
		beltBody(pc, model, base, openSides(pc), pc.kind == "booster")
	end
	pc.base = base
	model.Parent = vis
	pc.model = model
	Belts.UpdateHopper(pc)
end

-- деталь ещё в мире? (при выходе игрока сервер сносит всю ленту разом)
local function alive(inst)
	local ok, parent = pcall(function() return inst.Parent end)
	return ok and parent ~= nil
end

local function rebuildAround(i, j)
	for d = -1, 3 do
		local v = d < 0 and { 0, 0 } or DIRIJ[d]
		local pc = pieces[key(i + v[1], j + v[2])]
		if pc and alive(pc.src) then buildPiece(pc) end
	end
end

-- призрак для режима стройки
function Belts.BuildVisual(kind, dir)
	local pc = { kind = kind, dir = dir, i = 0, j = 0, owner = -1 }
	local model = Instance.new("Model")
	model.Name = "Ghost"
	local base = CFrame.Angles(0, dir * math.pi / 2, 0)
	local open = { [dir] = true, [(dir + 2) % 4] = true }
	if kind == "hopper" then
		hopperBody(pc, model, base)
		if pc.label then pc.label.Parent.Parent = nil end
	elseif kind == "crusher" then
		crusherBody(pc, model, base, open)
	else
		beltBody(pc, model, base, open, kind == "booster")
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Transparency = math.max(p.Transparency, 0.35)
			p.CastShadow = false
		end
	end
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	return model
end

----------------------------------------------------------------------
-- Воронки: наполнение, тупики, подписи
----------------------------------------------------------------------
local function ownerName(uid)
	local plr = Players:GetPlayerByUserId(uid)
	return plr and plr.DisplayName or "?"
end

function Belts.UpdateHopper(pc)
	if pc.kind ~= "hopper" or not pc.model then return end
	local fill = pc.src:GetAttribute("Fill") or 0
	local blocked = pc.src:GetAttribute("Blocked")
	if pc.pile then
		if fill > 0 then
			local h = 0.5 + 1.3 * math.clamp(math.log10(fill + 1) / 4, 0, 1)
			pc.pile.Size = Vector3.new(2.7, h, 2.7)
			pc.pile.CFrame = pc.base * CFrame.new(0, 2.0 + h * 0.3, 0)
			pc.pile.Transparency = 0
			local p = paths[pc.key]
			if p and p.color then pc.pile.Color = p.color end
		else
			pc.pile.Transparency = 1
		end
	end
	if pc.label then
		local mine = pc.owner == player.UserId
		if blocked then
			pc.label.Text = "⚠ Лента не доходит до переработчика!"
			pc.label.TextColor3 = C(255, 110, 90)
		elseif fill > 0 then
			pc.label.Text = "🕳 " .. (mine and "Моя воронка" or ownerName(pc.owner)) .. " · 🪨 " .. Config.Format(fill)
			pc.label.TextColor3 = C(255, 230, 150)
		else
			pc.label.Text = mine and "🕳 Встань рядом — рюкзак высыпется" or ("🕳 " .. ownerName(pc.owner))
			pc.label.TextColor3 = C(230, 230, 240)
		end
	end
	-- тупик (только для своего)
	if pc.deadMarker then pc.deadMarker:Destroy() pc.deadMarker = nil end
	local dk = pc.src:GetAttribute("Dead")
	if blocked and pc.owner == player.UserId and type(dk) == "string" and dk ~= "" then
		local di, dj = string.match(tostring(dk), "^(-?%d+),(-?%d+)$")
		local dp = di and pieces[key(tonumber(di), tonumber(dj))]
		if dp then
			local v = DIRIJ[dp.dir]
			local ni, nj = dp.i + v[1], dp.j + v[2]
			local m = Instance.new("Model")
			m.Name = "DeadEnd"
			local base = yawCF(ni, nj, dp.dir)
			local plate = mk(m, "Block", Vector3.new(3.6, 0.1, 3.6), base * CFrame.new(0, 0.08, 0), C(255, 70, 60), M.Neon, { Transparency = 0.55, CastShadow = false })
			chevron(m, base, 0.2, C(255, 90, 70), 0)
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(200, 40)
			bb.StudsOffset = Vector3.new(0, 3, 0)
			bb.AlwaysOnTop = true
			bb.MaxDistance = 140
			bb.Adornee = plate
			bb.Parent = m
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Font = Enum.Font.FredokaOne
			t.TextScaled = true
			t.TextColor3 = C(255, 120, 100)
			t.TextStrokeTransparency = 0.2
			t.Text = "➕ Продолжи ленту сюда"
			t.Parent = bb
			m.Parent = vis
			pc.deadMarker = m
			pc.deadPlate = plate
		end
	end
end

----------------------------------------------------------------------
-- Учёт клеток
----------------------------------------------------------------------
local function addSrc(src)
	if not src:IsA("BasePart") then return end
	local i, j = src:GetAttribute("I"), src:GetAttribute("J")
	if not i or not j then return end
	local k = key(i, j)
	local pc = { src = src, kind = src:GetAttribute("Kind") or "belt", dir = src:GetAttribute("Dir") or 0, owner = src:GetAttribute("Owner") or 0, i = i, j = j, key = k }
	pieces[k] = pc
	rebuildAround(i, j)
	src:GetAttributeChangedSignal("Dir"):Connect(function()
		if pieces[k] ~= pc then return end
		pc.dir = src:GetAttribute("Dir") or 0
		rebuildAround(i, j)
	end)
	for _, a in ipairs({ "Fill", "Blocked", "Dead" }) do
		src:GetAttributeChangedSignal(a):Connect(function()
			if pieces[k] == pc then Belts.UpdateHopper(pc) end
		end)
	end
	if Belts.OnChanged then Belts.OnChanged() end
end

local function removeSrc(src)
	for k, pc in pairs(pieces) do
		if pc.src == src then
			if pc.model then pc.model:Destroy() end
			if pc.deadMarker then pc.deadMarker:Destroy() end
			pieces[k] = nil
			rebuildAround(pc.i, pc.j)
			break
		end
	end
	if Belts.OnChanged then Belts.OnChanged() end
end

function Belts.Pieces() return pieces end

function Belts.CountMine(kind)
	local n = 0
	for _, pc in pairs(pieces) do
		if pc.owner == player.UserId and pc.kind == kind then n += 1 end
	end
	return n
end

----------------------------------------------------------------------
-- Пути и камни на ленте
----------------------------------------------------------------------
local function cellY(pc) return (pc and pc.kind == "hopper") and 0.9 or TOP end

local function onPath(hk, version, ownerId, flat, times, ok, dead)
	if version < 0 then
		paths[hk] = nil
		for i = #items, 1, -1 do
			if items[i].hk == hk then
				items[i].part:Destroy()
				table.remove(items, i)
			end
		end
		return
	end
	local cells, total = {}, 0
	for n = 1, #flat, 2 do table.insert(cells, { flat[n], flat[n + 1] }) end
	for _, t in ipairs(times) do total += t end
	local prev = paths[hk]
	paths[hk] = { version = version, owner = ownerId, cells = cells, times = times, total = total, ok = ok, dead = dead, color = prev and prev.color }
	-- геометрия пути: точки входа/выхода каждой клетки
	local p = paths[hk]
	p.seg = {}
	for n, c in ipairs(cells) do
		local cc = center(c[1], c[2])
		local pc = pieces[key(c[1], c[2])]
		local y = cellY(pc)
		local enter, exit
		if n == 1 then
			enter = cc + Vector3.new(0, 2.6, 0)
		else
			local pr = cells[n - 1]
			enter = (cc + center(pr[1], pr[2])) / 2 + Vector3.new(0, y, 0)
		end
		if n < #cells then
			local nx = cells[n + 1]
			exit = (cc + center(nx[1], nx[2])) / 2 + Vector3.new(0, TOP, 0)
		else
			local d = pc and DIRS[pc.dir] or Vector3.zero
			exit = cc + d * (CELL / 2) + Vector3.new(0, TOP, 0)
		end
		p.seg[n] = { enter = enter, mid = cc + Vector3.new(0, y, 0), exit = exit, t = times[n] or 0.5, crusher = pc and pc.kind == "crusher" }
	end
	local last = cells[#cells]
	local lpc = last and pieces[key(last[1], last[2])]
	if last and lpc then
		local d = DIRS[lpc.dir]
		p.drop = center(last[1], last[2]) + d * (CELL * 1.6) + Vector3.new(0, 1.2, 0)
	end
end

local function onItem(hk, version, ownerId, take, color)
	local p = paths[hk]
	if not p or not p.seg or #p.seg == 0 then return end
	p.color = color
	local first = p.seg[1].enter
	if (camera.CFrame.Position - first).Magnitude > 260 or #items > 300 then return end
	local s = math.clamp(0.65 + math.log10(take + 1) * 0.28, 0.65, 1.7)
	local part = Instance.new("Part")
	part.Size = Vector3.new(s, s * 0.8, s * 0.9)
	part.Color = color
	part.Material = M.Slate
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(first)
	part.Parent = vis
	table.insert(items, { part = part, hk = hk, t0 = os.clock(), size = s, spin = math.random() * 6, crushed = {}, color = color, mine = ownerId == player.UserId })
end

local function bez(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

----------------------------------------------------------------------
-- Кадр
----------------------------------------------------------------------
local moveParts, moveCFs = {}, {}
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local cam = camera.CFrame.Position
	table.clear(moveParts)
	table.clear(moveCFs)
	-- планки и валы
	local budget = 600
	for _, pc in pairs(pieces) do
		if pc.model and budget > 0 then
			local c = center(pc.i, pc.j)
			if (c - cam).Magnitude < 150 then
				local owner = Players:GetPlayerByUserId(pc.owner)
				local speed = Config.BeltSpeed(owner and owner:GetAttribute("BeltSpeed") or 0) * (pc.kind == "booster" and 2 or 1)
				if pc.slats then
					for _, s in ipairs(pc.slats) do
						local z = ((now * speed + s.phase) % 4) - 2
						table.insert(moveParts, s.part)
						table.insert(moveCFs, pc.base * CFrame.new(0, 0.57, z))
						budget -= 1
					end
				end
				if pc.rollers then
					local a = now * 7
					for _, r in ipairs(pc.rollers) do
						local rc = pc.base * r.c0 * CFrame.Angles(a * r.sign, 0, 0)
						for _, e in ipairs(r.parts) do
							table.insert(moveParts, e.part)
							table.insert(moveCFs, rc * e.off)
							budget -= 1
						end
					end
					if pc.lamp then
						local hot = pc.hotUntil and now < pc.hotUntil
						pc.lamp.Transparency = hot and (math.sin(now * 30) > 0 and 0 or 0.6) or 0.3
					end
				end
				if pc.ring then pc.ring.Transparency = 0.82 + math.sin(now * 3) * 0.06 end
				if pc.deadPlate then pc.deadPlate.Transparency = 0.4 + math.sin(now * 6) * 0.25 end
			end
		end
	end
	-- камни на ленте
	for n = #items, 1, -1 do
		local it = items[n]
		local p = paths[it.hk]
		local dt = now - it.t0
		local done = false
		if not p or not p.seg then
			done = true
		else
			local acc, cf = 0, nil
			for k, sg in ipairs(p.seg) do
				if dt < acc + sg.t then
					local u = (dt - acc) / sg.t
					local pos = bez(sg.enter, sg.mid, sg.exit, u) + Vector3.new(0, it.size * 0.4, 0)
					cf = CFrame.new(pos) * CFrame.Angles(0, it.spin + dt * 0.6, 0)
					if sg.crusher and u > 0.45 and not it.crushed[k] then
						it.crushed[k] = true
						it.part.Color = it.part.Color:Lerp(C(255, 215, 110), 0.45)
						it.part.Size *= 0.85
						it.size *= 0.85
						local pc = pieces[key(p.cells[k][1], p.cells[k][2])]
						if pc then pc.hotUntil = now + 0.5 end
						if FX and (pos - cam).Magnitude < 110 then
							FX.Sparks(pos + Vector3.new(0, 0.8, 0), C(255, 190, 80), 6, 9)
						end
					end
					break
				end
				acc += sg.t
			end
			if not cf then
				-- падение в приёмник переработчика
				local u = (dt - acc) / 0.45
				local last = p.seg[#p.seg]
				if u >= 1 or not p.drop then
					done = true
				else
					local from = last.exit + Vector3.new(0, it.size * 0.4, 0)
					local mid = (from + p.drop) / 2 + Vector3.new(0, 1.2, 0)
					cf = CFrame.new(bez(from, mid, p.drop, u)) * CFrame.Angles(u * 3, it.spin, u * 2)
					it.part.Transparency = math.max(0, u - 0.6) / 0.4
				end
			end
			if cf then
				table.insert(moveParts, it.part)
				table.insert(moveCFs, cf)
			end
		end
		if done then
			it.part:Destroy()
			table.remove(items, n)
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

----------------------------------------------------------------------
-- Продажа по ленте и высыпание рюкзака
----------------------------------------------------------------------
local soldCoins, soldStones, soldTimer = 0, 0, nil
local burstStones, burstTimer = 0, nil

local function onSold(ownerId, stones, coins)
	burstStones += stones
	if not burstTimer then
		burstTimer = task.delay(0.7, function()
			burstTimer = nil
			if Ambient then Ambient.ConveyorBurst(burstStones) end
			burstStones = 0
		end)
	end
	if ownerId ~= player.UserId then return end
	soldCoins += coins
	soldStones += stones
	if not soldTimer then
		soldTimer = task.delay(0.8, function()
			soldTimer = nil
			if UI and soldCoins > 0 then
				UI.Coins(soldCoins)
				if Sound then Sound.Play("Sell", 1.15, 0.6) end
			end
			soldCoins, soldStones = 0, 0
		end)
	end
end

local function onDump(hk, userId, stones)
	local pc = pieces[hk]
	local plr = Players:GetPlayerByUserId(userId)
	if not pc or not plr then return end
	local to = center(pc.i, pc.j) + Vector3.new(0, 3.2, 0)
	local from = FX and FX.GetBagPos(plr)
	if not from or not FX.Near(to, 160) then return end
	local n = math.clamp(math.ceil(math.log10(stones + 1) * 3), 2, plr == player and 14 or 6)
	for k = 1, n do
		task.delay(k * 0.04, function()
			FX.FlyTo(from + Vector3.new(math.random() - 0.5, math.random(), math.random() - 0.5), function() return to end, C(130, 124, 114), 0.9, false, nil, 0.45)
		end)
	end
	if plr == player then
		if Sound then
			Sound.Play("Sell", 0.85, 0.7)
			Sound.Play("Collect", 0.7, 0.8)
		end
		if UI then UI.Popup("🕳 Рюкзак высыпан в воронку: " .. Config.Format(stones) .. " 🪨", C(255, 215, 130), 24, 0.66) end
	end
	task.delay(0.5, function()
		if FX then FX.Dust(to, C(150, 140, 125), 6, 1.2) end
	end)
end

function Belts.Init(deps, remote)
	FX, Sound, UI, Ambient = deps.FX, deps.Sound, deps.UI, deps.Ambient
	local folder = workspace:WaitForChild("Conveyors")
	folder.ChildAdded:Connect(addSrc)
	folder.ChildRemoved:Connect(removeSrc)
	for _, src in ipairs(folder:GetChildren()) do addSrc(src) end
	remote.OnClientEvent:Connect(function(kind, ...)
		local ok, err
		if kind == "path" then
			ok, err = pcall(onPath, ...)
		elseif kind == "item" then
			ok, err = pcall(onItem, ...)
		elseif kind == "sold" then
			ok, err = pcall(onSold, ...)
		elseif kind == "dump" then
			ok, err = pcall(onDump, ...)
		else
			ok = true
		end
		if not ok then warn("[Belts]", kind, err) end
	end)
end

return Belts
