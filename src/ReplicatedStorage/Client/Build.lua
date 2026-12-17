-- Build: режим стройки конвейеров. Призрак детали, сетка с подсветкой разрешённых клеток,
-- протягивание ленты мышью/пальцем (направление ставится само), поворот, снос, панель деталей.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Build = { Active = false }
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local C = Color3.fromRGB
local BC = Config.Belt
local MC = Config.Mountain
local CELL = BC.Cell
local fmt = Config.Format
local DIRIJ = { [0] = { 0, 1 }, [1] = { 1, 0 }, [2] = { 0, -1 }, [3] = { -1, 0 } }

local UI, Sound, FX, Belts, remote
local kind, dir, removeMode = "belt", 0, false
local hover -- { i, j }
local ghost, ghostKey, ghostHL
local removeHL
local tiles = {}
local tilesAt
local intake
local bar, cards, msgLabel, removeBtn = nil, {}, nil, nil

local terrainRP = RaycastParams.new()
terrainRP.FilterType = Enum.RaycastFilterType.Include
terrainRP.FilterDescendantsInstances = { workspace.Terrain }

local function key(i, j) return i .. "," .. j end
local function center(i, j) return Vector3.new(i * CELL, 0, j * CELL) end

----------------------------------------------------------------------
-- Правила (как на сервере)
----------------------------------------------------------------------
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include

function Build.Check(i, j)
	local c = center(i, j)
	if Belts.Pieces()[key(i, j)] then return false, "Клетка занята" end
	local R = workspace:GetAttribute("MountainRadius") or MC.BaseRadius
	local flat = Vector3.new(c.X - MC.Center.X, 0, c.Z - MC.Center.Z).Magnitude
	if flat < R + BC.MountainGap then return false, "Слишком близко к горе" end
	if flat > BC.BuildRadius then return false, "Слишком далеко" end
	local d = c - MC.ProcessorPos
	if math.abs(d.X) < 13 and d.Z > -13 and d.Z < 28 then return false, "Здесь переработчик" end
	if math.abs(c.X) < 10 and c.Z > MC.ProcessorPos.Z + 20 and c.Z < MC.SiteCenter.Z then return false, "Здесь большой конвейер" end
	if (c - MC.SiteCenter).Magnitude < MC.MaxRadius * 0.72 + 18 then return false, "Здесь стройка горы" end
	if (c - MC.SpawnPos).Magnitude < 12 then return false, "Здесь точка появления" end
	if (c - Config.Pebble.HallPos).Magnitude < 26 then return false, "Здесь Зал славы" end
	local world = workspace:FindFirstChild("World")
	if world then
		overlap.FilterDescendantsInstances = { world }
		if #workspace:GetPartBoundsInBox(CFrame.new(c + Vector3.new(0, 3, 0)), Vector3.new(3.6, 5, 3.6), overlap) > 0 then
			return false, "Мешает дерево или фонарь"
		end
	end
	return true, ""
end

local function mine(i, j)
	local pc = Belts.Pieces()[key(i, j)]
	return pc and pc.owner == player.UserId and pc or nil
end

----------------------------------------------------------------------
-- Очередь запросов к серверу
----------------------------------------------------------------------
local queue, working = {}, false
local lastErr = 0

local function showMsg(text, color)
	if msgLabel then
		msgLabel.Text = text
		msgLabel.TextColor3 = color or C(255, 120, 110)
		msgLabel.TextTransparency = 0
		msgLabel:SetAttribute("T", os.clock())
	end
end

local function pump()
	if working then return end
	working = true
	task.spawn(function()
		while #queue > 0 do
			local a = table.remove(queue, 1)
			local ok, res, msg = pcall(function() return remote:InvokeServer(a.action, a.kind, a.i, a.j, a.dir) end)
			if ok and res then
				local pos = center(a.i, a.j)
				if a.action == "place" then
					Sound.At("Click", pos, 1.1 + math.random() * 0.15, 0.9)
					FX.Dust(pos + Vector3.new(0, 0.6, 0), C(200, 190, 170), 4, 0.7)
				elseif a.action == "remove" then
					Sound.At("Click", pos, 0.75, 0.9)
					FX.Debris(pos + Vector3.new(0, 0.8, 0), C(120, 124, 132), 4, 0.5, 0.8)
					showMsg("Снесено: " .. tostring(msg), C(140, 255, 150))
				elseif a.action == "rotate" then
					Sound.At("Click", pos, 1.4, 0.6)
				end
			elseif not a.quiet then
				local text = ok and tostring(msg or "Нельзя") or "Нет связи"
				showMsg("✖ " .. text)
				if os.clock() - lastErr > 0.8 then
					lastErr = os.clock()
					Sound.Play("Click", 0.6, 0.8)
				end
			end
		end
		working = false
	end)
end

local function enqueue(action, k, i, j, d, quiet)
	if #queue > 40 then return end
	table.insert(queue, { action = action, kind = k, i = i, j = j, dir = d, quiet = quiet })
	pump()
end

----------------------------------------------------------------------
-- Призрак, сетка, подсветки
----------------------------------------------------------------------
-- подсветка: Adornee не обнуляем (выключаем Enabled), чтобы не мигала старая цель
local function setHL(h, target)
	if target then
		if h.Adornee ~= target then h.Adornee = target end
		h.Enabled = true
	else
		h.Enabled = false
	end
end

local function clearGhost()
	if ghost then ghost:Destroy() ghost = nil end
	ghostKey = nil
end

local function ensureGhost()
	local gk = kind .. ":" .. dir
	if ghost and ghostKey == gk then return end
	clearGhost()
	ghost = Belts.BuildVisual(kind, dir)
	ghostKey = gk
	ghost.Parent = FX.Folder
	setHL(ghostHL, ghost)
end

local function makeTiles()
	if #tiles > 0 then return end
	for _ = 1, 49 do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(3.7, 0.06, 3.7)
		p.Transparency = 1
		p.Parent = FX.Folder
		table.insert(tiles, p)
	end
end

local function updateTiles(force)
	if not hover then
		for _, t in ipairs(tiles) do t.Transparency = 1 end
		tilesAt = nil
		return
	end
	local k = key(hover[1], hover[2])
	if tilesAt == k and not force then return end
	tilesAt = k
	local n = 0
	for di = -3, 3 do
		for dj = -3, 3 do
			n += 1
			local t = tiles[n]
			local i, j = hover[1] + di, hover[2] + dj
			local c = center(i, j)
			local res = workspace:Raycast(c + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), terrainRP)
			local y = res and res.Position.Y or 0
			t.CFrame = CFrame.new(c.X, y + 0.08, c.Z)
			local ok = Build.Check(i, j)
			local fade = (math.abs(di) + math.abs(dj)) / 6
			if mine(i, j) then
				t.Transparency = 1
			elseif ok then
				t.Color = C(120, 255, 150)
				t.Transparency = 0.72 + fade * 0.22
			else
				t.Color = C(255, 90, 80)
				t.Transparency = 0.84 + fade * 0.14
			end
		end
	end
end

local function makeIntake()
	if intake then return end
	local m = Instance.new("Model")
	m.Name = "IntakeMarker"
	local P = MC.ProcessorPos
	local function bar3(cf, size)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = C(120, 255, 150)
		p.Size = size
		p.CFrame = cf
		p.Transparency = 0.3
		p.Parent = m
		return p
	end
	bar3(CFrame.new(P + Vector3.new(0, 0.25, -13)), Vector3.new(26, 0.3, 0.6))
	bar3(CFrame.new(P + Vector3.new(-13, 0.25, 0)), Vector3.new(0.6, 0.3, 26))
	bar3(CFrame.new(P + Vector3.new(13, 0.25, 0)), Vector3.new(0.6, 0.3, 26))
	local post = bar3(CFrame.new(P + Vector3.new(0, 0.3, -15)), Vector3.new(1, 0.1, 1))
	post.Transparency = 1
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(300, 60)
	bb.StudsOffset = Vector3.new(0, 8, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = post
	bb.Parent = m
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = C(140, 255, 160)
	t.TextStrokeTransparency = 0.2
	t.Text = "⬇ Лента должна прийти сюда\n(к переработчику)"
	t.Parent = bb
	m.Parent = FX.Folder
	intake = m
end

----------------------------------------------------------------------
-- Ввод
----------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local pointer

local function pointerRay()
	if pointer then return camera:ViewportPointToRay(pointer.X, pointer.Y) end
	local m = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(m.X, m.Y)
end

local function updateHover()
	local list = { workspace.Terrain }
	local cf = workspace:FindFirstChild("Conveyors")
	if cf then table.insert(list, cf) end
	rayParams.FilterDescendantsInstances = list
	local ray = pointerRay()
	local res = workspace:Raycast(ray.Origin, ray.Direction * 600, rayParams)
	local hit = res and res.Position
	if not hit and ray.Direction.Y < -0.02 then
		-- промах по рельефу (край карты, вода): берём плоскость земли y = 0
		local t = -ray.Origin.Y / ray.Direction.Y
		if t > 0 and t < 600 then hit = ray.Origin + ray.Direction * t end
	end
	if hit then
		hover = { math.floor(hit.X / CELL + 0.5), math.floor(hit.Z / CELL + 0.5) }
	else
		hover = nil
	end
end

local dragging, last = false, nil

local function placeAt(i, j, d, quiet)
	enqueue("place", kind, i, j, d, quiet)
	if kind == "hopper" then
		-- после воронки сразу тянем ленту
		Build.Select("belt")
	end
end

local function stepTo(i, j)
	-- шаг на соседнюю клетку во время протягивания
	if removeMode then
		if mine(i, j) then enqueue("remove", nil, i, j, 0, true) end
		last = { i, j }
		return
	end
	if last then
		local di, dj = i - last[1], j - last[2]
		local d
		for k = 0, 3 do
			if DIRIJ[k][1] == di and DIRIJ[k][2] == dj then d = k end
		end
		if d then
			local pc = mine(last[1], last[2])
			if (pc and pc.dir ~= d) or (last.placed and last.dir ~= d) then
				enqueue("rotate", nil, last[1], last[2], d, true)
			end
			dir = d
		end
	end
	local placed = false
	if not mine(i, j) and Build.Check(i, j) then
		placeAt(i, j, dir, false)
		placed = true
	end
	last = { i, j, placed = placed, dir = dir }
end

local function beginAction()
	if not hover then return end
	local i, j = hover[1], hover[2]
	dragging = true
	if removeMode then
		if mine(i, j) then
			enqueue("remove", nil, i, j, 0, false)
		else
			showMsg("Здесь нечего сносить")
		end
		last = { i, j }
		return
	end
	if mine(i, j) then
		last = { i, j, placed = false }
		return
	end
	local ok, why = Build.Check(i, j)
	if not ok then
		showMsg("✖ " .. why)
		last = nil
		return
	end
	local wasHopper = kind == "hopper"
	placeAt(i, j, dir, false)
	last = { i, j, placed = true, dir = dir }
	if wasHopper then last.hopper = true end
end

local function dragTo()
	if not dragging or not hover or not last then return end
	local steps = 0
	while (last[1] ~= hover[1] or last[2] ~= hover[2]) and steps < 12 do
		steps += 1
		local di, dj = hover[1] - last[1], hover[2] - last[2]
		local ni, nj
		if math.abs(di) >= math.abs(dj) then
			ni, nj = last[1] + (di > 0 and 1 or -1), last[2]
		else
			ni, nj = last[1], last[2] + (dj > 0 and 1 or -1)
		end
		stepTo(ni, nj)
	end
end

function Build.Rotate()
	if hover and not removeMode then
		local pc = mine(hover[1], hover[2])
		if pc then
			enqueue("rotate", nil, pc.i, pc.j, (pc.dir + 1) % 4, false)
			return
		end
	end
	dir = (dir + 1) % 4
	Sound.Play("Click", 1.3, 0.6)
end

function Build.Select(k)
	kind = k
	removeMode = false
	Build.RefreshBar()
end

function Build.ToggleRemove()
	removeMode = not removeMode
	Sound.Play("Click", removeMode and 0.8 or 1.2)
	Build.RefreshBar()
end

----------------------------------------------------------------------
-- Панель
----------------------------------------------------------------------
function Build.RefreshBar()
	if not bar then return end
	local coins = player:GetAttribute("Coins") or 0
	for _, c in pairs(cards) do
		local def = c.def
		local n = Belts.CountMine(def.Kind)
		c.count.Text = n .. " / " .. def.Max
		c.price.TextColor3 = coins >= def.Price and C(255, 215, 90) or C(255, 120, 110)
		local sel = not removeMode and kind == def.Kind
		c.button.BackgroundTransparency = sel and 0 or 0.45
		c.stroke.Color = sel and C(255, 225, 120) or C(15, 15, 22)
		c.stroke.Thickness = sel and 3 or 2
	end
	if removeBtn then removeBtn.BackgroundTransparency = removeMode and 0 or 0.45 end
end

local function buildBar()
	local K = UI.Kit
	bar = K.panel({ Name = "BuildBar", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(720, 150), Position = UDim2.new(0.5, 0, 1, -12), Visible = false, Parent = UI.Root }, C(70, 52, 30), C(36, 26, 14))
	K.text({ Size = UDim2.fromOffset(200, 28), Position = UDim2.fromOffset(14, 4), Text = "🏗 СТРОЙКА", TextSize = 24, TextColor3 = K.GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = bar })
	K.text({ Size = UDim2.new(1, -230, 0, 28), Position = UDim2.fromOffset(200, 4), Text = "ЛКМ — ставить (тяни — линия) · R — повернуть · X — снос · C — выйти", TextSize = 13, Font = K.BODY, TextColor3 = C(235, 220, 190), TextXAlignment = Enum.TextXAlignment.Right, Parent = bar })
	msgLabel = K.text({ AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(700, 30), Position = UDim2.new(0.5, 0, 0, -6), Text = "", TextSize = 22, TextColor3 = C(255, 120, 110), Parent = bar })
	local row = K.new("Frame", { Size = UDim2.new(1, -24, 0, 102), Position = UDim2.fromOffset(12, 38), BackgroundTransparency = 1, Parent = bar }, {
		K.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center }),
	})
	for idx, def in ipairs(BC.Pieces) do
		local b = K.button({ Size = UDim2.fromOffset(122, 100), Text = "", LayoutOrder = idx, Parent = row }, C(120, 110, 90), C(70, 60, 45))
		K.text({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 2), Text = def.Icon, TextSize = 28, Parent = b })
		K.text({ Size = UDim2.new(1, -6, 0, 18), Position = UDim2.fromOffset(3, 36), Text = def.Name, TextScaled = true, Font = K.BODY, Parent = b }, { K.new("UITextSizeConstraint", { MaxTextSize = 14 }) })
		local price = K.text({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 55), Text = "$ " .. fmt(def.Price), TextSize = 17, Parent = b })
		local count = K.text({ Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 77), Text = "", TextSize = 13, Font = K.BODY, TextColor3 = C(210, 210, 220), Parent = b })
		K.text({ Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(5, 4), Text = tostring(idx), TextSize = 14, Font = K.BODY, TextColor3 = C(255, 235, 180), Parent = b })
		b.MouseButton1Click:Connect(function()
			Sound.Play("Click")
			Build.Select(def.Kind)
			showMsg(def.Icon .. " " .. def.Name .. ": " .. def.Desc, C(255, 235, 180))
		end)
		cards[def.Kind] = { button = b, price = price, count = count, def = def, stroke = b:FindFirstChildOfClass("UIStroke") }
	end
	local side = K.new("Frame", { Size = UDim2.fromOffset(190, 100), LayoutOrder = 10, BackgroundTransparency = 1, Parent = row }, {
		K.new("UIGridLayout", { CellSize = UDim2.fromOffset(92, 46), CellPadding = UDim2.fromOffset(6, 8) }),
	})
	local rot = K.button({ Text = "⟳ R", TextSize = 20, Parent = side }, C(120, 200, 255), C(40, 110, 200))
	rot.MouseButton1Click:Connect(Build.Rotate)
	removeBtn = K.button({ Text = "🗑 X", TextSize = 20, Parent = side }, C(255, 120, 110), C(190, 50, 40))
	removeBtn.MouseButton1Click:Connect(Build.ToggleRemove)
	local up = K.button({ Text = "🏭 Мотор", TextSize = 16, Parent = side }, C(255, 205, 70), C(230, 130, 20))
	up.MouseButton1Click:Connect(function()
		Build.Toggle(false)
		UI.OpenShopTab("Belt")
	end)
	local exit = K.button({ Text = "✕ C", TextSize = 20, Parent = side }, C(150, 150, 160), C(80, 80, 92))
	exit.MouseButton1Click:Connect(function() Build.Toggle(false) end)
end

----------------------------------------------------------------------
-- Вкл/выкл
----------------------------------------------------------------------
function Build.Toggle(on)
	if on == nil then on = not Build.Active end
	if on == Build.Active then return end
	Build.Active = on
	UI.BuildActive = on
	Sound.Play("Click", on and 1.2 or 0.9)
	if on then
		UI.CloseWindows()
		bar.Visible = true
		UI.Kit.pop(bar, 0.8)
		makeTiles()
		makeIntake()
		Build.RefreshBar()
		showMsg("Поставь 🕳 воронку у горы, потом протяни ленту к переработчику", C(255, 235, 180))
	else
		bar.Visible = false
		clearGhost()
		for _, t in ipairs(tiles) do t.Transparency = 1 end
		tilesAt = nil
		if intake then intake:Destroy() intake = nil end
		setHL(ghostHL, nil)
		setHL(removeHL, nil)
		dragging, last = false, nil
	end
	local sb = UI.SideButtons and UI.SideButtons.Build
	if sb then sb.caption.Text = on and "Выйти [C]" or "Стройка [C]" end
end

function Build.Init(deps, buildRF)
	UI, Sound, FX, Belts = deps.UI, deps.Sound, deps.FX, deps.Belts
	remote = buildRF
	ghostHL = Instance.new("Highlight")
	ghostHL.FillTransparency = 0.55
	ghostHL.OutlineTransparency = 0.1
	ghostHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	ghostHL.Enabled = false
	ghostHL.Parent = FX.Folder
	removeHL = Instance.new("Highlight")
	removeHL.FillColor = C(255, 60, 50)
	removeHL.OutlineColor = C(255, 60, 50)
	removeHL.FillTransparency = 0.45
	removeHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	removeHL.Enabled = false
	removeHL.Parent = FX.Folder
	buildBar()
	Belts.OnChanged = function()
		if Build.Active then
			Build.RefreshBar()
			updateTiles(true)
		end
	end
	player:GetAttributeChangedSignal("Coins"):Connect(function()
		if Build.Active then Build.RefreshBar() end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not Build.Active or processed then return end
		if input.KeyCode == Enum.KeyCode.R then
			Build.Rotate()
		elseif input.KeyCode == Enum.KeyCode.X then
			Build.ToggleRemove()
		else
			-- 1–4: выбор детали (сравнение, а не ключ таблицы — так надёжнее с EnumItem)
			for idx, kc in ipairs({ Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }) do
				if input.KeyCode == kc and BC.Pieces[idx] then Build.Select(BC.Pieces[idx].Kind) end
			end
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if input.UserInputType == Enum.UserInputType.Touch then pointer = input.Position end
			updateHover()
			beginAction()
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not Build.Active then return end
		if input.UserInputType == Enum.UserInputType.Touch and dragging then
			pointer = input.Position
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
			last = nil
			pointer = nil
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not Build.Active then return end
		updateHover()
		dragTo()
		updateTiles(false)
		if msgLabel then
			local t = msgLabel:GetAttribute("T") or 0
			if os.clock() - t > 2.5 then msgLabel.TextTransparency = math.min(msgLabel.TextTransparency + 0.05, 1) end
		end
		if not hover then
			if ghost then ghost.Parent = nil end
			setHL(removeHL, nil)
			return
		end
		local i, j = hover[1], hover[2]
		if removeMode then
			if ghost then ghost.Parent = nil end
			local pc = mine(i, j)
			setHL(removeHL, pc and pc.model or nil)
			return
		end
		setHL(removeHL, nil)
		ensureGhost()
		ghost.Parent = FX.Folder
		local c = center(i, j)
		local res = workspace:Raycast(c + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), terrainRP)
		local y = res and math.max(res.Position.Y, 0) or 0
		local bob = math.sin(os.clock() * 5) * 0.08
		ghost:PivotTo(CFrame.new(c.X, y + 0.05 + bob, c.Z))
		local own = mine(i, j)
		local ok = own == nil and Build.Check(i, j)
		local col = own and C(120, 200, 255) or (ok and C(120, 255, 150) or C(255, 90, 80))
		ghostHL.FillColor = col
		ghostHL.OutlineColor = col
	end)
end

return Build
