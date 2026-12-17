-- Общие моки Lune для тестов: воксели Terrain, Raycast, GetPartBoundsInRadius, заглушки сервисов.
-- Запуск из корня репозитория: lune run tools/test/integ.luau src
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local task = require("@lune/task")
local process = require("@lune/process")
local Instance, Vector3, CFrame, Color3, Enum, Region3 = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum, roblox.Region3
local SRC = process.args[1]

local game = Instance.new("DataModel")
local ws = game:GetService("Workspace")
local T = Instance.new("Terrain")
T.Parent = ws
local RS = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
Instance.new("Atmosphere").Parent = Lighting
Instance.new("ColorCorrectionEffect").Parent = Lighting

-- ===== voxel store =====
local V = {}
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local count = 0
local function setv(x, y, z, m, o)
	local k = key(x, y, z)
	if o <= 0 or m == Enum.Material.Air then
		if V[k] then count -= 1 end
		V[k] = nil
	else
		if not V[k] then count += 1 end
		V[k] = { m, o }
	end
end
local function getv(x, y, z) return V[key(x, y, z)] end
local function regionIdx(region)
	local minC = region.CFrame.Position - region.Size / 2
	return math.floor(minC.X / 4 + 0.5), math.floor(minC.Y / 4 + 0.5), math.floor(minC.Z / 4 + 0.5), region.Size / 4
end
roblox.implementMethod("Terrain", "ReadVoxels", function(_, region, res)
	assert(res == 4)
	local x0, y0, z0, size = regionIdx(region)
	local mats, occs = { Size = size }, { Size = size }
	for x = 1, size.X do
		mats[x], occs[x] = {}, {}
		for y = 1, size.Y do
			mats[x][y], occs[x][y] = {}, {}
			for z = 1, size.Z do
				local v = getv(x0 + x - 1, y0 + y - 1, z0 + z - 1)
				mats[x][y][z] = v and v[1] or Enum.Material.Air
				occs[x][y][z] = v and v[2] or 0
			end
		end
	end
	return mats, occs
end)
roblox.implementMethod("Terrain", "WriteVoxels", function(_, region, res, mats, occs)
	local x0, y0, z0, size = regionIdx(region)
	assert(#mats == size.X and #mats[1] == size.Y and #mats[1][1] == size.Z, "WriteVoxels size mismatch " .. tostring(size) .. " vs " .. #mats .. "," .. #mats[1] .. "," .. #mats[1][1])
	for x = 1, size.X do for y = 1, size.Y do for z = 1, size.Z do
		local m, o = mats[x][y][z], occs[x][y][z]
		assert(typeof(m) == "EnumItem", "bad material " .. tostring(m))
		assert(type(o) == "number" and o >= 0 and o <= 1, "bad occ " .. tostring(o))
		setv(x0 + x - 1, y0 + y - 1, z0 + z - 1, m, o)
	end end end
end)
local function fillBox(minP, maxP, mat, pred)
	local x0, x1 = math.floor(minP.X / 4), math.ceil(maxP.X / 4) - 1
	local y0, y1 = math.floor(minP.Y / 4), math.ceil(maxP.Y / 4) - 1
	local z0, z1 = math.floor(minP.Z / 4), math.ceil(maxP.Z / 4) - 1
	if (x1 - x0) * (y1 - y0) * (z1 - z0) > 150000 then return end -- огромная земля мира: пропускаем
	for x = x0, x1 do for y = y0, y1 do for z = z0, z1 do
		local c = Vector3.new(x + 0.5, y + 0.5, z + 0.5) * 4
		if not pred or pred(c) then setv(x, y, z, mat, 1) end
	end end end
end
roblox.implementMethod("Terrain", "FillBlock", function(_, cf, size, mat)
	local r = Vector3.new(math.max(size.X, size.Z), size.Y, math.max(size.X, size.Z)) / 2
	fillBox(cf.Position - r, cf.Position + r, mat)
end)
roblox.implementMethod("Terrain", "FillBall", function(_, c, r, mat)
	fillBox(c - Vector3.one * r, c + Vector3.one * r, mat, function(p) return (p - c).Magnitude <= r end)
end)
roblox.implementMethod("Terrain", "FillRegion", function(_, region, res, mat)
	local x0, y0, z0, size = regionIdx(region)
	for x = 0, size.X - 1 do for y = 0, size.Y - 1 do for z = 0, size.Z - 1 do setv(x0 + x, y0 + y, z0 + z, mat, 1) end end end
end)
local matColors = {}
roblox.implementMethod("Terrain", "SetMaterialColor", function(_, m, c) matColors[m.Name] = c end)
roblox.implementMethod("Terrain", "GetMaterialColor", function(_, m) return matColors[m.Name] or Color3.new(0.5, 0.5, 0.5) end)

-- ===== instance helpers =====
local hooks = {}
roblox.implementMethod("Instance", "WaitForChild", function(self, n, t) if hooks.WaitForChild then return hooks.WaitForChild(self, n, t) end return self:FindFirstChild(n) end)
roblox.implementMethod("Model", "GetPivot", function(self) return self.PrimaryPart and self.PrimaryPart.CFrame or CFrame.new() end)
roblox.implementMethod("Model", "PivotTo", function(self, target)
	local pp = self.PrimaryPart
	local delta = target * pp.CFrame:Inverse()
	for _, d in self:GetDescendants() do
		if d:IsA("BasePart") then d.CFrame = delta * d.CFrame end
	end
end)
for _, cls in { "Part", "WedgePart", "BasePart" } do
	local ok, e = pcall(function()
		roblox.implementProperty(cls, "Position", function(self) return self.CFrame.Position end, function(self, v) self.CFrame = CFrame.new(v) * self.CFrame.Rotation end)
	end)
	if not ok then print("implementProperty", cls, e) end
end
for _, n in { "SetNetworkOwner" } do
	roblox.implementMethod("BasePart", n, function() end)
end

-- ===== workspace queries =====
local OverlapParams = { new = function() return { FilterDescendantsInstances = {} } end }
local RaycastParams = { new = function() return { FilterDescendantsInstances = {} } end }
roblox.implementMethod("Workspace", "GetPartBoundsInRadius", function(_, c, r, params)
	local out = {}
	for _, root in params.FilterDescendantsInstances do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and (d.CFrame.Position - c).Magnitude <= r + d.Size.Magnitude / 2 then table.insert(out, d) end
		end
	end
	return out
end)
roblox.implementMethod("Workspace", "Raycast", function(_, origin, dir)
	local len = dir.Magnitude
	local u = dir.Unit
	for t = 0, len, 1 do
		local p = origin + u * t
		local v = getv(math.floor(p.X / 4), math.floor(p.Y / 4), math.floor(p.Z / 4))
		if v and v[2] > 0.5 then return { Position = p, Normal = -u, Instance = T, Material = v[1] } end
	end
	return nil
end)

-- ===== stubs =====
local function signal() return { Connect = function() return { Disconnect = function() end } end } end
local stubPlayers = { GetPlayers = function() return {} end, PlayerAdded = signal(), PlayerRemoving = signal() }
local stubService = setmetatable({}, { __index = function() return function() end end })
local TweenService = { Create = function() return { Play = function() end, Completed = signal() } end }
local gameProxy = setmetatable({}, { __index = function(_, k)
	if k == "GetService" then
		return function(_, name)
			if name == "Players" then return stubPlayers end
			if name == "TweenService" then return TweenService end
			if name == "PhysicsService" or name == "DataStoreService" or name == "MarketplaceService" then return stubService end
			return game:GetService(name)
		end
	end
	if k == "BindToClose" then return function() end end
	return game[k]
end })
local RandomMock = { new = function(seed)
	local s = seed or os.clock() * 1000
	local function rnd() s = (s * 1103515245 + 12345) % 2147483648 return s / 2147483648 end
	return {
		NextNumber = function(_, a, b) a = a or 0 b = b or 1 return a + (b - a) * rnd() end,
		NextInteger = function(_, a, b) return math.floor(a + (b - a + 1) * rnd()) end,
	}
end }

local modules = {}
local env
local function loadModule(path, name)
	if modules[path] then return modules[path] end
	local src = fs.readFile(path)
	local fn = luau.load(luau.compile(src), { debugName = name or path, environment = env })
	local ok, res = pcall(fn)
	if not ok then error("module " .. path .. " failed: " .. tostring(res)) end
	modules[path] = res
	return res
end
local MAP = {
	GameConfig = SRC .. "/ReplicatedStorage/GameConfig.lua",
	ModelBuilder = SRC .. "/ReplicatedStorage/ModelBuilder.lua",
	Mountain = SRC .. "/ServerScriptService/Modules/Mountain.lua",
	Loot = SRC .. "/ServerScriptService/Modules/Loot.lua",
	World = SRC .. "/ServerScriptService/Modules/World.lua",
	Events = SRC .. "/ServerScriptService/Modules/Events.lua",
}
-- fake ModuleScript instances so WaitForChild works
for n in MAP do
	local m = Instance.new("ModuleScript")
	m.Name = n
	m.Parent = RS
end
env = setmetatable({
	game = gameProxy, workspace = ws, Instance = Instance, Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum,
	Region3 = Region3, OverlapParams = OverlapParams, RaycastParams = RaycastParams, Random = RandomMock,
	ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, NumberSequence = roblox.NumberSequence,
	NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange, Vector2 = roblox.Vector2,
	UDim2 = roblox.UDim2, UDim = roblox.UDim, TweenInfo = { new = function() return {} end }, PhysicalProperties = roblox.PhysicalProperties,
	task = task, typeof = typeof, warn = function(...) print("WARN", ...) end,
	require = function(x)
		local n = typeof(x) == "Instance" and x.Name or x
		return loadModule(MAP[n], n)
	end,
}, { __index = _G })

return { env = env, load = loadModule, MAP = MAP, T = T, ws = ws, count = function() return count end, V = V, getv = getv, Lighting = Lighting, game = game, RandomMock = RandomMock, OverlapParams = OverlapParams, RaycastParams = RaycastParams, hooks = hooks }
