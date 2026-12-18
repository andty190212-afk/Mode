-- Запуск из корня репозитория: lune run tools/test/integ.luau src
-- Интеграционный прогон: сервер (Main + модули) и клиент (Client + модули) в одном DataModel Lune.
-- Ловит ошибки API (неверные свойства/методы), ошибки в обработчиках событий, твинах и т.д.
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local task = require("@lune/task")
local process = require("@lune/process")
local H = require("./harness")
local Instance, Vector3, CFrame, Color3, Enum, Vector2 = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum, roblox.Vector2
local SRC = process.args[1]
local game, ws = H.game, H.ws
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Lighting = game:GetService("Lighting")
local realPlayers = game:GetService("Players")
Lighting.ClockTime = 14.5

-- Lune 0.10.4: CFrame.lookAt зеркалит ось Z — подменяем корректной версией
local RawCFrame = CFrame
local function lookAt(pos, target, up)
	up = up or Vector3.new(0, 1, 0)
	local d = target - pos
	if d.Magnitude < 1e-6 then return RawCFrame.new(pos) end
	local look = d.Unit
	local right = look:Cross(up)
	if right.Magnitude < 1e-4 then right = look:Cross(Vector3.new(1, 0, 0)) end
	right = right.Unit
	local up2 = right:Cross(look).Unit
	return RawCFrame.fromMatrix(pos, right, up2, -look)
end
CFrame = setmetatable({ lookAt = lookAt, new = function(...)
	if select("#", ...) == 2 and typeof((select(2, ...))) == "Vector3" then return lookAt(...) end
	return RawCFrame.new(...)
end }, { __index = RawCFrame })
local ERRORS = {}
local function TB(e)
	local ok, tb = pcall(debug.traceback)
	return tostring(e) .. "\n" .. (ok and tostring(tb) or "")
end
local function report(where, e)
	table.insert(ERRORS, where .. ": " .. tostring(e))
	print("!! ERROR [" .. where .. "] " .. tostring(e))
end

----------------------------------------------------------------------
-- ids / signals
----------------------------------------------------------------------
local nextId = 0
local function uid(inst)
	local id = inst:GetAttribute("__id")
	if not id then
		nextId += 1
		id = nextId
		inst:SetAttribute("__id", id)
	end
	return id
end

local function Signal(name)
	local s = { handlers = {}, name = name }
	function s:Connect(f)
		assert(type(f) == "function", "Connect expects function in " .. name)
		local h = { f = f, on = true }
		table.insert(self.handlers, h)
		local c = { Connected = true }
		function c.Disconnect() h.on = false c.Connected = false end
		return c
	end
	function s:Once(f)
		local c
		c = self:Connect(function(...) c.Disconnect() f(...) end)
		return c
	end
	function s:Wait()
		local th = coroutine.running()
		self:Once(function(...) task.spawn(th, ...) end)
		return coroutine.yield()
	end
	function s:Fire(...)
		for _, h in ipairs(table.clone(self.handlers)) do
			if h.on then
				task.spawn(function(...)
					local ok, e = xpcall(h.f, TB, ...)
					if not ok then report(self.name, e) end
				end, ...)
			end
		end
	end
	return s
end

local isig = {}
local isigInst = {}
local attrWatch = {}
local function instSignal(inst, name)
	local k = uid(inst) .. ":" .. name
	if not isig[k] then isig[k] = Signal(inst.Name .. "." .. name) isigInst[k] = inst end
	return isig[k]
end
local EVENTS = {
	GuiButton = { "MouseButton1Click", "MouseButton1Down", "MouseButton1Up", "Activated", "MouseButton2Click" },
	GuiObject = { "MouseEnter", "MouseLeave", "InputBegan", "InputEnded", "InputChanged" },
	Instance = { "AncestryChanged", "Changed", "ChildAdded", "ChildRemoved", "Destroying", "DescendantAdded", "DescendantRemoving", "AttributeChanged" },
	RemoteEvent = { "OnClientEvent", "OnServerEvent" },
	Player = { "CharacterAdded", "CharacterRemoving", "CharacterAppearanceLoaded" },
	Humanoid = { "Died", "Running", "StateChanged", "HealthChanged", "Jumping" },
	BasePart = { "Touched", "TouchEnded" },
	Sound = { "Ended", "Loaded" },
	ProximityPrompt = { "Triggered", "TriggerEnded", "PromptShown", "PromptHidden", "PromptButtonHoldBegan", "PromptButtonHoldEnded" },
}
-- Lune не шлёт ChildAdded/ChildRemoved сам: папки, на которые подписались, опрашиваем каждый кадр
-- (userdata одного Instance в Lune каждый раз новый — сравниваем по uid)
local childWatch = {}
for cls, evs in EVENTS do
	for _, ev in evs do
		roblox.implementProperty(cls, ev, function(self)
			if ev == "ChildAdded" or ev == "ChildRemoved" then
				local k = uid(self)
				if not childWatch[k] then
					local known = {}
					for _, c in self:GetChildren() do known[uid(c)] = c end
					childWatch[k] = { inst = self, known = known }
				end
			end
			return instSignal(self, ev)
		end)
	end
end
local function pollChildren()
	for k, w in childWatch do
		local ok, kids = pcall(function() return w.inst.Parent and w.inst:GetChildren() end)
		if not ok or not kids then
			childWatch[k] = nil
			continue
		end
		local now = {}
		for _, c in kids do
			local id = uid(c)
			now[id] = c
			if not w.known[id] then instSignal(w.inst, "ChildAdded"):Fire(c) end
		end
		for id, c in w.known do
			if not now[id] then instSignal(w.inst, "ChildRemoved"):Fire(c) end
		end
		w.known = now
	end
end
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function(self, name)
	local k = uid(self) .. ":attr:" .. name
	if not attrWatch[k] then attrWatch[k] = { inst = self, name = name, last = self:GetAttribute(name) } end
	return instSignal(self, "attr:" .. name)
end)
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(self, name) return instSignal(self, "prop:" .. name) end)
H.hooks.WaitForChild = (function(self, n, timeout)
	local t0 = os.clock()
	local c = self:FindFirstChild(n)
	while not c do
		if os.clock() - t0 > (timeout or 5) then
			report("WaitForChild", "infinite yield: " .. self:GetFullName() .. "." .. n)
			return nil
		end
		task.wait(0.05)
		c = self:FindFirstChild(n)
	end
	return c
end)

-- remote functions
local callbacks = {}
for _, cb in { "OnServerInvoke", "OnClientInvoke" } do
	roblox.implementProperty("RemoteFunction", cb, function(self) return callbacks[uid(self) .. cb] end, function(self, f) callbacks[uid(self) .. cb] = f end)
end

----------------------------------------------------------------------
-- players / character
----------------------------------------------------------------------
local LP = Instance.new("Player")
LP.Name = "Tester"
pcall(function() LP.DisplayName = "Tester" end)
LP.UserId = 1001
LP.Parent = realPlayers
local pgui = Instance.new("PlayerGui")
pgui.Parent = LP
local joined = false
local PlayersStub = {
	LocalPlayer = LP,
	PlayerAdded = Signal("PlayerAdded"),
	PlayerRemoving = Signal("PlayerRemoving"),
	GetPlayers = function() return joined and { LP } or {} end,
	GetPlayerByUserId = function(_, id) return (joined and id == LP.UserId) and LP or nil end,
	GetUserThumbnailAsync = function() return "rbxthumb://x", true end,
	GetNameFromUserIdAsync = function(_, id) return "User" .. tostring(id) end,
}

-- remote methods
roblox.implementMethod("RemoteEvent", "FireServer", function(self, ...) instSignal(self, "OnServerEvent"):Fire(LP, ...) end)
roblox.implementMethod("RemoteEvent", "FireClient", function(self, plr, ...)
	assert(typeof(plr) == "Instance", "FireClient needs player")
	if plr == LP then instSignal(self, "OnClientEvent"):Fire(...) end
end)
roblox.implementMethod("RemoteEvent", "FireAllClients", function(self, ...) instSignal(self, "OnClientEvent"):Fire(...) end)
roblox.implementMethod("RemoteFunction", "InvokeServer", function(self, ...)
	local f = callbacks[uid(self) .. "OnServerInvoke"]
	assert(f, "no OnServerInvoke for " .. self.Name)
	return f(LP, ...)
end)

-- misc methods
local function noop() end
roblox.implementMethod("Sound", "Play", noop)
roblox.implementMethod("Sound", "Stop", noop)
roblox.implementMethod("Sound", "Pause", noop)
roblox.implementMethod("Sound", "Resume", noop)
roblox.implementMethod("ParticleEmitter", "Emit", function(_, n) assert(type(n) == "number", "Emit(n)") end)
roblox.implementMethod("ParticleEmitter", "Clear", noop)
roblox.implementMethod("BasePart", "GetPivot", function(self) return self.CFrame end)
roblox.implementMethod("BasePart", "PivotTo", function(self, cf) self.CFrame = cf pcall(function() self.Position = cf.Position end) end)
roblox.implementMethod("BasePart", "ApplyImpulse", noop)
roblox.implementMethod("BasePart", "ApplyAngularImpulse", noop)
roblox.implementMethod("BasePart", "GetMass", function(self) return self.Size.X * self.Size.Y * self.Size.Z * 0.7 end)
roblox.implementMethod("BasePart", "CanSetNetworkOwner", function() return true end)
roblox.implementMethod("Model", "GetBoundingBox", function(self) return self:GetPivot(), Vector3.new(4, 4, 4) end)
roblox.implementMethod("Model", "GetExtentsSize", function() return Vector3.new(4, 4, 4) end)
roblox.implementMethod("Model", "ScaleTo", noop)
roblox.implementMethod("Model", "GetScale", function() return 1 end)
roblox.implementMethod("Humanoid", "ChangeState", noop)
roblox.implementMethod("Humanoid", "GetState", function() return Enum.HumanoidStateType.Running end)
roblox.implementMethod("Humanoid", "MoveTo", noop)
roblox.implementMethod("Humanoid", "Move", noop)
roblox.implementMethod("Player", "GetMouse", function() return { Hit = CFrame.new(), Target = nil } end)
roblox.implementMethod("Workspace", "GetServerTimeNow", function() return os.time() end)
local bulkMoves = 0
roblox.implementMethod("Workspace", "BulkMoveTo", function(_, parts, cfs, mode)
	assert(type(parts) == "table" and type(cfs) == "table" and #parts == #cfs, "BulkMoveTo: parts/cframes mismatch")
	assert(mode == nil or typeof(mode) == "EnumItem", "BulkMoveTo: bad mode")
	for i, p in parts do
		assert(typeof(cfs[i]) == "CFrame", "BulkMoveTo: not a CFrame")
		p.CFrame = cfs[i]
	end
	bulkMoves += #parts
end)
roblox.implementMethod("Workspace", "GetPartBoundsInBox", function(_, cf, size, params)
	assert(typeof(cf) == "CFrame" and typeof(size) == "Vector3", "GetPartBoundsInBox args")
	local out = {}
	local c = cf.Position
	for _, root in (params and params.FilterDescendantsInstances or {}) do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				local p, h = d.CFrame.Position, d.Size / 2
				if math.abs(p.X - c.X) <= size.X / 2 + h.X and math.abs(p.Y - c.Y) <= size.Y / 2 + h.Y and math.abs(p.Z - c.Z) <= size.Z / 2 + h.Z then
					table.insert(out, d)
				end
			end
		end
	end
	return out
end)
local camLook
roblox.implementMethod("Camera", "ViewportPointToRay", function(self) return { Origin = self.CFrame.Position, Direction = self.CFrame.LookVector } end)
roblox.implementMethod("Camera", "ScreenPointToRay", function(self) return { Origin = self.CFrame.Position, Direction = self.CFrame.LookVector } end)
roblox.implementMethod("Camera", "WorldToViewportPoint", function() return Vector3.new(640, 360, 10), true end)
roblox.implementMethod("Camera", "WorldToScreenPoint", function() return Vector3.new(640, 360, 10), true end)

-- Position presets (Lune не знает значения по умолчанию у вычисляемых свойств)
local function preset(i)
	if i:IsA("BasePart") then pcall(function() i.Position = i.CFrame.Position end) end
	if i:IsA("GuiBase2d") then
		pcall(function() i.AbsoluteSize = Vector2.new(100, 40) end)
		pcall(function() i.AbsolutePosition = Vector2.new(0, 0) end)
	end
	if i:IsA("TextLabel") or i:IsA("TextButton") or i:IsA("TextBox") then pcall(function() i.TextBounds = Vector2.new(80, 20) end) end
	if i:IsA("Camera") then pcall(function() i.ViewportSize = Vector2.new(1280, 720) end) end
	return i
end
local InstanceW = {
	new = function(cls, parent)
		local i = preset(Instance.new(cls))
		if parent then i.Parent = parent end
		return i
	end,
}
local function syncPositions(root)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then pcall(function() d.Position = d.CFrame.Position end) end
	end
end

local cam = preset(Instance.new("Camera"))
cam.Parent = ws
ws.CurrentCamera = cam

----------------------------------------------------------------------
-- services
----------------------------------------------------------------------
local RunService = {
	RenderStepped = Signal("RenderStepped"), Heartbeat = Signal("Heartbeat"), Stepped = Signal("Stepped"),
	PreRender = Signal("PreRender"), PostSimulation = Signal("PostSimulation"), PreSimulation = Signal("PreSimulation"),
	bound = {},
	IsStudio = function() return false end,
}
function RunService:BindToRenderStep(name, prio, fn) assert(type(fn) == "function") self.bound[name] = fn end
function RunService:UnbindFromRenderStep(name) self.bound[name] = nil end

local UIS = {
	InputBegan = Signal("InputBegan"), InputChanged = Signal("InputChanged"), InputEnded = Signal("InputEnded"),
	TouchStarted = Signal("TouchStarted"), TouchEnded = Signal("TouchEnded"), LastInputTypeChanged = Signal("LastInputTypeChanged"),
	MouseBehavior = Enum.MouseBehavior.Default, TouchEnabled = false, KeyboardEnabled = true, MouseEnabled = true, GamepadEnabled = false,
	MouseIconEnabled = true,
	GetMouseLocation = function() return Vector2.new(640, 360) end,
	GetLastInputType = function() return Enum.UserInputType.MouseButton1 end,
	IsKeyDown = function() return false end,
}

local TweenService = {
	Create = function(_, inst, info, props)
		assert(typeof(inst) == "Instance", "Tween target must be instance")
		assert(type(info) == "table" and info.Time, "bad TweenInfo")
		local tw = { Completed = Signal("Tween.Completed"), PlaybackState = Enum.PlaybackState.Begin }
		function tw:Play()
			task.delay(info.Time, function()
				for k, v in props do
					local ok, e = pcall(function() inst[k] = v end)
					if not ok and inst.Parent ~= nil then report("Tween " .. inst.ClassName .. "." .. k, e) end
				end
				tw.PlaybackState = Enum.PlaybackState.Completed
				tw.Completed:Fire(Enum.PlaybackState.Completed)
			end)
			-- проверка имён свойств сразу
			for k in props do
				local ok, e = pcall(function() return inst[k] end)
				if not ok and not tostring(e):find("missing default") and not tostring(e):find("destroyed") then report("Tween prop " .. inst.ClassName .. "." .. k, e) end
			end
		end
		function tw:Cancel() end
		function tw:Pause() end
		function tw:Destroy() end
		return tw
	end,
	GetValue = function(_, a) return a end,
}
local TweenInfo = { new = function(t) return { Time = t or 1 } end }
local Debris = { AddItem = function(_, inst, t) task.delay(t or 10, function() pcall(function() inst:Destroy() end) end) end }
local MarketplaceService = {
	PromptGamePassPurchaseFinished = Signal("PGPF"), PromptProductPurchaseFinished = Signal("PPPF"),
	UserOwnsGamePassAsync = function() return false end, PromptGamePassPurchase = noop, PromptProductPurchase = noop,
	GetProductInfoAsync = function(_, id) assert(type(id) == "number" and id ~= 0, "GetProductInfoAsync id") return { PriceInRobux = 77, Name = "x" } end,
}
local ordered = {}
local saved = {}
local DataStoreService = {
	GetDataStore = function(_, name)
		-- память вместо DataStore: проверяем, что сохраняются только числа/строки и что загрузка читает то же
		saved[name] = saved[name] or {}
		local data = saved[name]
		local function check(v)
			assert(type(v) == "table", "DataStore: сохраняется не таблица")
			for k, x in v do
				assert(type(k) == "string", "DataStore: ключ не строка")
				assert(type(x) == "number" or type(x) == "string" or type(x) == "boolean", "DataStore: " .. k .. " = " .. type(x))
				assert(x == x, "DataStore: NaN в " .. k)
			end
		end
		return {
			GetAsync = function(_, k) return data[k] and table.clone(data[k]) end,
			SetAsync = function(_, k, v) check(v) data[k] = table.clone(v) end,
			UpdateAsync = function(_, k, fn)
				local nv = fn(data[k] and table.clone(data[k]))
				if nv ~= nil then check(nv) data[k] = table.clone(nv) end
				return nv
			end,
		}
	end,
	GetOrderedDataStore = function(_, name)
		ordered[name] = ordered[name] or {}
		local data = ordered[name]
		return {
			SetAsync = function(_, k, v) assert(type(k) == "string" and type(v) == "number", "ordered SetAsync") data[k] = v end,
			GetSortedAsync = function(_, asc, n)
				local list = {}
				for k, v in data do table.insert(list, { key = k, value = v }) end
				table.sort(list, function(a, b) if asc then return a.value < b.value end return a.value > b.value end)
				while #list > n do table.remove(list) end
				return { GetCurrentPage = function() return list end, IsFinished = true }
			end,
		}
	end,
}
local PhysicsService = setmetatable({}, { __index = function() return noop end })
local StarterGui = { SetCoreGuiEnabled = noop, SetCore = noop, GetCore = noop }
local ContentProvider = { PreloadAsync = noop }
local GuiService = { GetGuiInset = function() return Vector2.new(0, 36), Vector2.zero end, MenuOpened = Signal("MenuOpened") }

local function makeGame(side)
	return setmetatable({}, { __index = function(_, k)
		if k == "GetService" or k == "FindService" then
			return function(_, name)
				if name == "Players" then return PlayersStub end
				if name == "RunService" then
					return setmetatable({ IsClient = function() return side == "client" end, IsServer = function() return side == "server" end, IsStudio = function() return true end }, { __index = RunService })
				end
				if name == "UserInputService" then return UIS end
				if name == "TweenService" then return TweenService end
				if name == "Debris" then return Debris end
				if name == "MarketplaceService" then return MarketplaceService end
				if name == "DataStoreService" then return DataStoreService end
				if name == "PhysicsService" then return PhysicsService end
				if name == "StarterGui" then return StarterGui end
				if name == "ContentProvider" then return ContentProvider end
				if name == "GuiService" then return GuiService end
				return game:GetService(name)
			end
		end
		if k == "BindToClose" then return noop end
		if k == "Workspace" then return ws end
		if k == "PlaceId" or k == "GameId" or k == "JobId" then return 0 end
		if k == "CreatorId" then return 0 end
		if k == "CreatorType" then return Enum.CreatorType.User end
		return game[k]
	end })
end

----------------------------------------------------------------------
-- module loading
----------------------------------------------------------------------
local FILES = {
	GameConfig = "ReplicatedStorage/GameConfig.lua", ModelBuilder = "ReplicatedStorage/ModelBuilder.lua",
	Sound = "ReplicatedStorage/Client/Sound.lua", FX = "ReplicatedStorage/Client/FX.lua", Anim = "ReplicatedStorage/Client/Anim.lua",
	Companions = "ReplicatedStorage/Client/Companions.lua", Ambient = "ReplicatedStorage/Client/Ambient.lua", UI = "ReplicatedStorage/Client/UI.lua",
	PlayerData = "ServerScriptService/Modules/PlayerData.lua", Mountain = "ServerScriptService/Modules/Mountain.lua",
	Loot = "ServerScriptService/Modules/Loot.lua", World = "ServerScriptService/Modules/World.lua", Events = "ServerScriptService/Modules/Events.lua",
	Conveyor = "ServerScriptService/Modules/Conveyor.lua", Pebbles = "ServerScriptService/Modules/Pebbles.lua",
	Monetization = "ServerScriptService/Modules/Monetization.lua", Admin = "ServerScriptService/Modules/Admin.lua",
	Quests = "ServerScriptService/Modules/Quests.lua", Chests = "ServerScriptService/Modules/Chests.lua",
	AdminPanel = "ReplicatedStorage/Client/AdminPanel.lua",
	Content = "ReplicatedStorage/Client/Content.lua",
	Belts = "ReplicatedStorage/Client/Belts.lua", Build = "ReplicatedStorage/Client/Build.lua", Detector = "ReplicatedStorage/Client/Detector.lua",
	Robots = "ReplicatedStorage/Client/Robots.lua",
}
local SERVER_FILES = { Robots = "ServerScriptService/Modules/Robots.lua" }
-- дерево ModuleScript'ов как в place
for _, c in RS:GetChildren() do if c:IsA("ModuleScript") then c:Destroy() end end
local function ms(name, parent) local m = Instance.new("ModuleScript") m.Name = name m.Parent = parent return m end
ms("GameConfig", RS) ms("ModelBuilder", RS)
local cf = Instance.new("Folder") cf.Name = "Client" cf.Parent = RS
for _, n in { "Sound", "FX", "Anim", "Companions", "Ambient", "UI", "Belts", "Build", "Robots", "Detector", "AdminPanel", "Content" } do ms(n, cf) end
local mf = Instance.new("Folder") mf.Name = "Modules" mf.Parent = SSS
for _, n in { "PlayerData", "Mountain", "Loot", "World", "Events", "Conveyor", "Robots", "Pebbles", "Monetization", "Admin", "Quests", "Chests" } do ms(n, mf) end

local function makeEnv(side)
	local cache = {}
	local env
	local warnings = 0
	env = setmetatable({
		game = makeGame(side), workspace = ws, Instance = InstanceW, Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum,
		Region3 = roblox.Region3, OverlapParams = H.OverlapParams, RaycastParams = H.RaycastParams, Random = H.RandomMock,
		ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange, Vector2 = Vector2,
		UDim2 = roblox.UDim2, UDim = roblox.UDim, TweenInfo = TweenInfo, PhysicalProperties = roblox.PhysicalProperties,
		Rect = roblox.Rect, Font = roblox.Font, BrickColor = roblox.BrickColor, Faces = roblox.Faces,
		task = task, typeof = typeof, tick = os.clock, time = os.clock,
		warn = function(...)
			local t = {}
			for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
			report(side .. " warn", table.concat(t, " "))
		end,
		require = function(x)
			local n = typeof(x) == "Instance" and x.Name or x
			if cache[n] then return cache[n] end
			local path = (side == "server" and SERVER_FILES[n]) or FILES[n]
			assert(path, "unknown module " .. tostring(n))
			local fn = luau.load(luau.compile(fs.readFile(SRC .. "/" .. path)), { debugName = side .. ":" .. n, environment = env })
			local res = fn()
			cache[n] = res
			return res
		end,
	}, { __index = _G })
	return env
end
local serverEnv, clientEnv = makeEnv("server"), makeEnv("client")

local function runScript(env, path, name, class, parent)
	local s = Instance.new(class)
	s.Name = name
	s.Parent = parent
	env.script = s
	local fn = luau.load(luau.compile(fs.readFile(SRC .. "/" .. path)), { debugName = name, environment = env })
	local ok, e = xpcall(fn, debug.traceback)
	if not ok then report("script " .. name, e) end
end

----------------------------------------------------------------------
-- frame loop
----------------------------------------------------------------------
local frame = 0
local function step(seconds)
	local n = math.max(1, math.floor(seconds * 30))
	for _ = 1, n do
		frame += 1
		local dt = 1 / 30
		RunService.Stepped:Fire(os.clock(), dt)
		RunService.Heartbeat:Fire(dt)
		RunService.PreRender:Fire(dt)
		for name, fn in RunService.bound do
			local ok, e = xpcall(fn, TB, dt)
			if not ok then report("BindToRenderStep " .. name, e) end
		end
		RunService.RenderStepped:Fire(dt)
		pollChildren()
		for k, w in attrWatch do
			local alive, v = pcall(function() return w.inst:GetAttribute(w.name) end)
			if not alive then
				attrWatch[k] = nil
			elseif v ~= w.last then
				w.last = v
				instSignal(w.inst, "attr:" .. w.name):Fire()
			end
		end
		if frame % 10 == 0 then syncPositions(ws) end
		task.wait(dt)
	end
end

----------------------------------------------------------------------
-- RUN
----------------------------------------------------------------------
local t0 = os.clock()
print("== server start")
runScript(serverEnv, "ServerScriptService/Main.server.lua", "Main", "Script", SSS)
print(("   server ready in %.1fs"):format(os.clock() - t0))
local MountainS = serverEnv.require("Mountain")
local PD = serverEnv.require("PlayerData")
local ConfigS = serverEnv.require("GameConfig")

-- персонаж R15
local function mkPart(name, size, cf, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Position = cf.Position
	p.Parent = parent
	return p
end
local function findSpot()
	-- точка на поверхности горы на луче от спавна к центру
	for d = 140, 20, -1 do
		local x, z = 0, d
		local y = 200
		local res = ws:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0))
		if res and res.Position.Y > 6 then return res.Position end
	end
	return Vector3.new(0, 10, 70)
end
local surface = findSpot()
print("   surface spot", surface)
local standAt = Vector3.new(surface.X, 3, surface.Z + 6)
local char = Instance.new("Model")
char.Name = "Tester"
local hrp = mkPart("HumanoidRootPart", Vector3.new(2, 2, 1), CFrame.new(standAt), char)
local ut = mkPart("UpperTorso", Vector3.new(2, 1.6, 1), CFrame.new(standAt + Vector3.new(0, 0.6, 0)), char)
local lt = mkPart("LowerTorso", Vector3.new(2, 0.4, 1), CFrame.new(standAt + Vector3.new(0, -0.4, 0)), char)
local head = mkPart("Head", Vector3.new(1.2, 1.2, 1.2), CFrame.new(standAt + Vector3.new(0, 2, 0)), char)
local rua = mkPart("RightUpperArm", Vector3.new(1, 1.2, 1), CFrame.new(standAt + Vector3.new(1.5, 0.6, 0)), char)
local lua_ = mkPart("LeftUpperArm", Vector3.new(1, 1.2, 1), CFrame.new(standAt + Vector3.new(-1.5, 0.6, 0)), char)
local rh = mkPart("RightHand", Vector3.new(0.6, 0.4, 0.6), CFrame.new(standAt + Vector3.new(1.5, -0.8, 0)), char)
local lh = mkPart("LeftHand", Vector3.new(0.6, 0.4, 0.6), CFrame.new(standAt + Vector3.new(-1.5, -0.8, 0)), char)
local function motor(name, p0, p1, c0)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = p0
	m.Part1 = p1
	m.C0 = c0
	m.Parent = p1
end
motor("Root", hrp, lt, CFrame.new())
motor("Waist", lt, ut, CFrame.new(0, 0.2, 0))
motor("Neck", ut, head, CFrame.new(0, 0.8, 0))
motor("RightShoulder", ut, rua, CFrame.new(1, 0.56, 0))
motor("LeftShoulder", ut, lua_, CFrame.new(-1, 0.56, 0))
motor("RightWrist", rua, rh, CFrame.new(0, -0.5, 0))
motor("LeftWrist", lua_, lh, CFrame.new(0, -0.5, 0))
local hum = Instance.new("Humanoid")
hum.RigType = Enum.HumanoidRigType.R15
hum.Parent = char
char.PrimaryPart = hrp
char.Parent = ws
local function teleport(pos)
	local delta = pos - hrp.CFrame.Position
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + delta
			d.Position = d.CFrame.Position
		end
	end
end

print("== player join")
joined = true
PlayersStub.PlayerAdded:Fire(LP)
task.wait(0.2)
LP.Character = char
instSignal(LP, "CharacterAdded"):Fire(char)
step(1)
print("   attrs:", "ToolTier", LP:GetAttribute("ToolTier"), "Capacity", LP:GetAttribute("Capacity"), "Coins", LP:GetAttribute("Coins"))

print("== client start")
for _, n in { "GameConfig", "ModelBuilder", "Sound", "FX", "Anim", "Companions", "Ambient", "UI" } do
	local ok, e = pcall(clientEnv.require, n)
	print("   require", n, ok, ok and "" or tostring(e))
end
do
	local UI, Sound, Comp, FX = clientEnv.require("UI"), clientEnv.require("Sound"), clientEnv.require("Companions"), clientEnv.require("FX")
	local R = RS:FindFirstChild("Remotes")
	print("   remotes", R)
	local ok, e = pcall(UI.Init, Sound, { Buy = R.Buy, Rebirth = R.Rebirth, Gift = R.Gift })
	print("   UI.Init", ok, e)
	ok, e = pcall(Comp.Init, FX)
	print("   Comp.Init", ok, e)
end
runScript(clientEnv, "StarterPlayerScripts/Client.client.lua", "Client", "LocalScript", LP)
step(2)
print("   PlayerGui children:", #pgui:GetChildren())

local function aimAt(p)
	cam.CFrame = CFrame.lookAt(hrp.CFrame.Position + Vector3.new(0, 4, 6), p)

end
local function press(kind, key)
	UIS.InputBegan:Fire({ UserInputType = kind, KeyCode = key or Enum.KeyCode.Unknown, Position = Vector3.new(640, 360, 0) }, false)
end
local function release(kind)
	UIS.InputEnded:Fire({ UserInputType = kind, KeyCode = Enum.KeyCode.Unknown, Position = Vector3.new(640, 360, 0) }, false)
end

local function expect(cond, what) if not cond then report("check", what) end end
local digCount = 0
RS.Remotes.Dig.OnServerEvent:Connect(function() digCount += 1 end)
print("== dig with hands")
-- звук копания: один мягкий звук на удар, не два
local SoundC = clientEnv.require("Sound")
local digSounds = 0
do
	local orig = SoundC.Dig
	SoundC.Dig = function(...)
		digSounds += 1
		return orig(...)
	end
end
aimAt(surface)
press(Enum.UserInputType.MouseButton1)
step(4)
release(Enum.UserInputType.MouseButton1)
step(1)
local s = PD.Get(LP)
print("   digs received:", digCount, "dig sounds:", digSounds, "sfx group:", SoundC.Group and SoundC.Group:FindFirstChildOfClass("CompressorSoundEffect") ~= nil)
expect(digSounds >= 1 and digSounds <= digCount + 1, "звук копания не играет или дублируется")
if digCount == 0 then report("gameplay", "клиент не отправил ни одного удара") end
print(("   bag=%.1f value=%.1f combo=%s loot=%d"):format(s.BagCount, s.BagValue, tostring(LP:GetAttribute("Combo")), #ws.Loot:GetChildren()))

print("== sell")
local zone = ws:FindFirstChild("DropZone")
teleport(zone.CFrame.Position + Vector3.new(0, 3, 0))
step(1.5)
print(("   coins=%s bag=%.1f delivered=%.1f"):format(tostring(s.Coins), s.BagCount, MountainS.Delivered))
if MountainS.Delivered <= 0 then report("gameplay", "продажа не засчитала камни") end

print("== every tool")
s.Coins = 1e15
for tier = 1, #ConfigS.Tools do
	s.ToolTier = tier
	PD.UpdateTool(LP)
	PD.Refresh(LP)
	local sp = findSpot()
	teleport(Vector3.new(sp.X, sp.Y - 1, sp.Z + 5))
	aimAt(sp)
	press(Enum.UserInputType.MouseButton1)
	step(1.6)
	release(Enum.UserInputType.MouseButton1)
	step(0.4)
	print(("   tier %d %s: bag=%.0f loot=%d"):format(tier, ConfigS.Tools[tier].Name, s.BagCount, #ws.Loot:GetChildren()))
end

print("== keys E / B")
press(Enum.UserInputType.Keyboard, Enum.KeyCode.E)
step(2)
press(Enum.UserInputType.Keyboard, Enum.KeyCode.B)
step(0.5)

print("== click every button (x2)")
for round = 1, 2 do
	local n = 0
	for k, sig in isig do
		local inst = isigInst[k]
		local alive = inst and pcall(function() return inst.Parent end) and inst.Parent ~= nil
		-- админ-панель проверяется отдельно (её кнопки выдают монеты и всё на максимум)
		local admin = alive and (inst.Name == "AdminButton" or inst:FindFirstAncestor("AdminPanel") ~= nil)
		if alive and not admin and (k:find(":MouseButton1Click$") or k:find(":Activated$")) then
			n += 1
			sig:Fire()
			step(0.05)
		end
	end
	for k, sig in isig do
		if k:find(":MouseEnter$") or k:find(":MouseLeave$") or k:find(":MouseButton1Down$") or k:find(":MouseButton1Up$") then sig:Fire() end
	end
	step(0.5)
	print("   clicked", n, "tool", s.ToolTier, "bag", s.BagTier, "magnet", s.MagnetLevel, "speed", s.SpeedLevel, "helper", s.HelperTier, "rebirths", s.Rebirths)
end

print("== helpers / vehicles")
s.HelperTier = #ConfigS.Helpers
for b = 1, #ConfigS.Bags do
	s.BagTier = b
	PD.Refresh(LP)
	step(0.4)
end
s.ToolTier = 3
PD.UpdateTool(LP)
PD.Refresh(LP)
do
	local sp = findSpot()
	teleport(Vector3.new(sp.X, sp.Y - 1, sp.Z + 5))
	aimAt(sp)
end
press(Enum.UserInputType.MouseButton1)
step(3)
release(Enum.UserInputType.MouseButton1)
step(1)

print("== events")
local Events = serverEnv.require("Events")
for _ = 1, 8 do
	Events.RunRandom()
	step(0.6)
end
step(3)

print("== weak points / nodes")
for _ = 1, 3 do pcall(MountainS.SpawnWeakPoint) end
local wp = ws.WeakPoints:GetChildren()[1]
if wp then
	local p = wp:FindFirstChildWhichIsA("BasePart", true)
	teleport(p.CFrame.Position + (p.CFrame.Position - Vector3.new(0, p.CFrame.Y, 0)).Unit * 5 + Vector3.new(0, 2, 0))
	instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, p, p.CFrame.Position)
	step(1)
end
local ore
for _, m in ws.Ores:GetChildren() do
	if m:GetAttribute("Ore") and (ConfigS.Ores[m:GetAttribute("Ore")].MinTier or 1) <= s.ToolTier then ore = m break end
end
if ore then
	local p = ore:FindFirstChildWhichIsA("BasePart", true)
	teleport(p.CFrame.Position + Vector3.new(0, 3, 4))
	for _ = 1, 40 do
		if not ore.Parent then break end
		instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, p, p.CFrame.Position)
		step(0.6)
	end
	print("   ore broken:", ore.Parent == nil)
end

print("== meteor: spoon can't break it, mini-excavator can")
do
	local clangs, tooHard = 0, 0
	local c1 = RS.Remotes.FX.OnClientEvent:Connect(function(kind) if kind == "nodeclang" then clangs += 1 end end)
	local c2 = RS.Remotes.Notify.OnClientEvent:Connect(function(kind) if kind == "tooHard" then tooHard += 1 end end)
	local sp = findSpot()
	local met = MountainS.PlaceOre("Метеорит", sp + Vector3.new(0, 1, 0))
	local mp = met and met:FindFirstChildWhichIsA("BasePart", true)
	expect(mp ~= nil, "метеорит не создан")
	if mp then
		s.ToolTier = 2
		PD.UpdateTool(LP)
		local c0 = s.Coins
		teleport(mp.CFrame.Position + Vector3.new(0, 3, 4))
		for _ = 1, 12 do
			instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, mp, mp.CFrame.Position)
			step(0.45)
		end
		print(("   spoon: hp=%s/%s clangs=%d tooHard=%d broken=%s"):format(tostring(met:GetAttribute("HP")), tostring(met:GetAttribute("MaxHP")), clangs, tooHard, tostring(met.Parent == nil)))
		expect(met.Parent ~= nil and met:GetAttribute("HP") == met:GetAttribute("MaxHP"), "ложка поцарапала метеорит")
		expect(clangs > 0 and tooHard > 0, "нет звона/подсказки про нужный инструмент")
		s.ToolTier = ConfigS.Ores["Метеорит"].MinTier
		PD.UpdateTool(LP)
		for _ = 1, 80 do
			if not met.Parent then break end
			instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, mp, mp.CFrame.Position)
			step(0.5)
		end
		step(2)
		print(("   mini-excavator: broken=%s"):format(tostring(met.Parent == nil)))
		expect(met.Parent == nil, "мини-экскаватор не разбил метеорит")
	end
	c1:Disconnect()
	c2:Disconnect()
end

print("== content: chests, golden beetle, power rush, starfall, quests")
do
	local ChestsS = serverEnv.require("Chests")
	local QuestsS = serverEnv.require("Quests")
	local fxSeen, notes = {}, {}
	local c1 = RS.Remotes.FX.OnClientEvent:Connect(function(kind) fxSeen[kind] = (fxSeen[kind] or 0) + 1 end)
	local c2 = RS.Remotes.Notify.OnClientEvent:Connect(function(kind) notes[kind] = (notes[kind] or 0) + 1 end)
	-- сундуки закопаны в горе
	local buried = 0
	for _, m in ws.Ores:GetChildren() do
		if m:GetAttribute("Chest") then buried += 1 end
	end
	print("   buried chests:", buried)
	expect(buried >= 2, "в горе нет сундуков")
	-- деревянный сундук: ложкой нельзя, лопатой можно
	local sp = findSpot()
	local chest = ChestsS.PlaceSurface(sp, Vector3.yAxis, 1)
	local cp = chest.PrimaryPart
	step(0.4) -- в эмуляторе Position догоняет CFrame раз в 10 кадров
	s.ToolTier = 1
	PD.UpdateTool(LP)
	teleport(cp.Position + Vector3.new(0, 2, 4))
	step(0.5)
	for _ = 1, 4 do
		instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, cp, cp.Position)
		step(0.5)
	end
	print("   hands vs wooden chest: clang", fxSeen.nodeclang, "tooHard", notes.tooHard, "hp", chest:GetAttribute("HP"), "/", chest:GetAttribute("MaxHP"))
	-- подсказка «Нужен: …» ограничена раз в 1.2 с реального времени, а звон — на каждый удар
	expect(chest.Parent ~= nil and chest:GetAttribute("HP") == chest:GetAttribute("MaxHP"), "руки поцарапали деревянный сундук")
	expect((fxSeen.nodeclang or 0) > 0, "нет звона по сундуку")
	s.ToolTier = 3
	PD.UpdateTool(LP)
	local coins0, opened0 = s.Coins, s.ChestsOpened
	for _ = 1, 40 do
		if not chest.Parent then break end
		teleport(cp.Position + Vector3.new(0, 2, 4))
		instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, cp, cp.Position)
		step(0.5)
	end
	step(0.5)
	local fxChest = ws:FindFirstChild("ContentFX") and ws.ContentFX:FindFirstChild("ChestOpenFX")
	print(("   wooden chest: opened=%s coins +%d opened=%d fx=%s note=%s"):format(tostring(chest.Parent == nil), s.Coins - coins0, s.ChestsOpened - opened0, tostring(fxSeen.chestOpen), tostring(notes.chest)))
	expect(chest.Parent == nil and s.ChestsOpened == opened0 + 1, "сундук не открылся")
	expect(s.Coins - coins0 >= math.floor(PD.ProgressBase(LP) * ConfigS.Chests[1].Mult), "мало монет из сундука")
	expect((fxSeen.chestOpen or 0) > 0 and (notes.chest or 0) > 0, "нет эффекта/уведомления сундука")
	expect(fxChest ~= nil, "клиент не показал открытие сундука")

	-- золотой жук: бегает, клиент рисует лапки, ловится ударами
	local beetle = Events.SpawnBeetle()
	expect(beetle ~= nil, "жук не появился")
	if beetle then
		local p0 = beetle.PrimaryPart.Position
		step(2)
		local moved = (beetle.PrimaryPart.Position - p0).Magnitude
		local legs = 0
		for _, c in beetle:GetChildren() do if c.Name == "Leg" then legs += 1 end end
		print(("   beetle: moved %.1f studs, client legs %d"):format(moved, legs))
		expect(moved > 3, "жук стоит на месте")
		expect(legs == 6, "клиент не нарисовал жука")
		local c0 = s.Coins
		local hits = 0
		for _ = 1, 60 do
			if not beetle.Parent then break end
			local bp = beetle.PrimaryPart.Position
			teleport(bp + Vector3.new(0, 2, 3))
			instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, beetle.PrimaryPart, bp)
			hits += 1
			step(0.4)
		end
		print(("   beetle caught=%s hits=%d coins +%d"):format(tostring(beetle.Parent == nil), hits, s.Coins - c0))
		expect(beetle.Parent == nil and (notes.beetle or 0) > 0, "жука не поймать")
	end

	-- сила горы и звездопад
	Events.Run("powerrush")
	step(0.5)
	local rush = pgui:FindFirstChild("PowerRush", true)
	expect(ws:GetAttribute("PowerRush") == true and rush and rush.Visible, "Сила горы не включилась")
	Events.Run("starfall")
	Events.Run("treasure")
	step(14)
	print("   starfall stars:", fxSeen.star, "hits:", fxSeen.starHit)
	expect((fxSeen.star or 0) > 0 and (fxSeen.starHit or 0) > 0, "звездопад не случился")

	-- задания дня
	local q = LP:GetAttribute("Quests") or ""
	local n = 0
	for _ in q:gmatch("[^;]+") do n += 1 end
	print("   quests:", q)
	expect(n == 3, "нет трёх заданий дня")
	QuestsS.Reroll(LP)
	local before = s.Coins
	-- пройти задания честно, через их ключи
	for _ = 1, 3 do
		for entry in (LP:GetAttribute("Quests") or ""):gmatch("[^;]+") do
			local k, g = entry:match("^(%a+),(%d+)")
			QuestsS.Add(LP, k, tonumber(g))
		end
	end
	step(1.2)
	print(("   all quests: bonus=%s coins +%d notes quest=%s all=%s"):format(tostring(LP:GetAttribute("QuestBonus")), s.Coins - before, tostring(notes.quest), tostring(notes.questAll)))
	expect(LP:GetAttribute("QuestBonus") == 1 and (notes.questAll or 0) == 1, "бонус за все задания не выдан")
	local qwin = pgui:FindFirstChild("Quests", true)
	expect(qwin ~= nil, "нет окна заданий")
	local UIq = clientEnv.require("UI")
	local sb = UIq.SideButtons and UIq.SideButtons.Quests
	if sb then instSignal(sb.button, "MouseButton1Click"):Fire() end
	step(0.5)
	local doneTexts = 0
	if qwin then
		for _, d in qwin:GetDescendants() do
			if d:IsA("TextLabel") and d.Text == "ВЫПОЛНЕНО" then doneTexts += 1 end
		end
	end
	print("   quest window visible:", qwin and qwin.Visible, "done cards:", doneTexts, "caption:", sb and sb.caption.Text)
	expect(qwin and qwin.Visible and doneTexts == 3, "окно заданий не показывает выполнение")
	if sb then instSignal(sb.button, "MouseButton1Click"):Fire() end
	-- повторно награду не дают
	local c3 = s.Coins
	QuestsS.Add(LP, "stones", 1e6)
	expect(s.Coins == c3, "награда за задание выдана дважды")
	QuestsS.Reroll(LP)
	step(0.6)
	expect(LP:GetAttribute("QuestBonus") == 0, "новые задания не сбросили бонус")
	c1:Disconnect()
	c2:Disconnect()
end

print("== scanner: weak at start, buy upgrades")
do
	local function marks()
		local n = 0
		for _, d in ws.Ores:GetDescendants() do
			if d:IsA("BillboardGui") and d.Name ~= "HPBar" then n += 1 end
		end
		return n
	end
	expect(s.ScannerLevel == 1, "сканер не первого уровня на старте")
	s.Coins = 1e12
	for lvl = 2, #ConfigS.Scanner do
		local ok, msg = RS.Remotes.Buy:InvokeServer("Scanner")
		expect(ok and s.ScannerLevel == lvl, "сканер ур. " .. lvl .. " не купился: " .. tostring(msg))
	end
	expect(not RS.Remotes.Buy:InvokeServer("Scanner"), "сканер купился выше максимума")
	step(0.5)
	expect(LP:GetAttribute("ScannerLevel") == #ConfigS.Scanner, "уровень сканера не дошёл до клиента")
	local sp = findSpot()
	teleport(Vector3.new(sp.X, sp.Y + 2, sp.Z + 5))
	step(ConfigS.Scanner[1].Cooldown + 0.5)
	local m0 = marks()
	press(Enum.UserInputType.Keyboard, Enum.KeyCode.E)
	step(2)
	print("   scan marks (max level):", marks() - m0, "ores:", #ws.Ores:GetChildren())
	expect(marks() > m0, "сканер максимального уровня ничего не отметил")
end

print("== weather / night")
for _, w in { "snow", "embers", "dust", "sparkle", "sprinkles", "pollen", "none" } do
	ws:SetAttribute("Weather", w)
	step(0.3)
end
Lighting.ClockTime = 22
step(1)
Lighting.ClockTime = 12
step(0.5)

----------------------------------------------------------------------
-- НОВОЕ: роботы, конвейер, камешек, искатель, режим стройки
----------------------------------------------------------------------
local RobotsS = serverEnv.require("Robots")
local ConveyorS = serverEnv.require("Conveyor")
local PebblesS = serverEnv.require("Pebbles")
local BeltsC = clientEnv.require("Belts")
local BuildC = clientEnv.require("Build")
local RobotsC = clientEnv.require("Robots")
local robotEv, convEv = {}, {}
RS.Remotes.Robot.OnClientEvent:Connect(function(kind) robotEv[kind] = (robotEv[kind] or 0) + 1 end)
RS.Remotes.Conveyor.OnClientEvent:Connect(function(kind) convEv[kind] = (convEv[kind] or 0) + 1 end)

print("== robots: buy all tiers")
s.Coins = 1e12
s.ToolTier = 4
PD.UpdateTool(LP)
PD.Refresh(LP)
expect(not RS.Remotes.Buy:InvokeServer("Robot", 99), "робот с несуществующим tier купился")
for tier = 1, #ConfigS.Robots do
	local ok, msg = RS.Remotes.Buy:InvokeServer("Robot", tier)
	print("   buy robot", tier, ok, msg, "list=" .. s.Robots)
	expect(ok, "не купился робот tier " .. tier .. ": " .. tostring(msg))
end
step(1)
local nRob = #ws.Robots:GetChildren()
print("   server robots:", nRob, "client rigs:", RobotsC.Count())
expect(nRob == ConfigS.RobotSlots, "роботов на сервере " .. nRob .. " вместо " .. ConfigS.RobotSlots)
expect(RobotsC.Count() == nRob, "клиент построил " .. RobotsC.Count() .. " моделей роботов из " .. nRob)
expect(not string.find(s.Robots, "^1,") and not string.find(s.Robots, ",1,") and not string.find(s.Robots, ",1$"), "слабейший робот не заменён: " .. s.Robots)

print("== conveyor: build line hopper -> processor")
local BR = RS.Remotes.Build
local coins0 = s.Coins
expect(not BR:InvokeServer("place", "belt", 0, 0, 0), "лента поставилась внутрь горы")
expect(not BR:InvokeServer("place", "belt", 0, 34, 0), "лента поставилась на переработчик")
expect(not BR:InvokeServer("place", "rocket", -5, 22, 0), "поставилась несуществующая деталь")
expect(not BR:InvokeServer("place", "belt", 0 / 0, 22, 0), "NaN-координаты прошли")
local function place(kind, i, j, d)
	local ok, m = BR:InvokeServer("place", kind, i, j, d)
	if not ok then report("conveyor", ("place %s %d,%d: %s"):format(kind, i, j, tostring(m))) end
	return ok
end
place("hopper", -5, 24, 0)
for j = 25, 30 do place(j == 27 and "booster" or (j == 29 and "crusher" or "belt"), -5, j, 0) end
place("belt", -5, 31, 1)
place("belt", -4, 31, 1)
-- поворот и снос лишней клетки
place("belt", -7, 24, 0)
expect(BR:InvokeServer("rotate", nil, -7, 24, 2), "поворот не прошёл")
local before = s.Coins
expect(BR:InvokeServer("remove", nil, -7, 24, 0), "снос не прошёл")
expect(s.Coins - before == ConfigS.PieceDef("belt").Price, "снос вернул не 100%")
print(("   spent %.0f, layout=%s"):format(coins0 - s.Coins, s.Layout))
local hopperPart
for _, p in ws.Conveyors:GetChildren() do
	if p:GetAttribute("Kind") == "hopper" then hopperPart = p end
end
expect(hopperPart ~= nil, "воронки нет в workspace.Conveyors")
step(1)
print("   blocked:", hopperPart and hopperPart:GetAttribute("Blocked"), "client pieces:", BeltsC.CountMine("belt"), BeltsC.CountMine("hopper"), BeltsC.CountMine("crusher"), "paths ev:", convEv.path)
expect(hopperPart and hopperPart:GetAttribute("Blocked") == false, "путь воронки не дошёл до переработчика")
expect(BeltsC.CountMine("belt") == 6 and BeltsC.CountMine("hopper") == 1, "клиент не нарисовал детали")

print("== conveyor: dump bag -> belt -> coins")
s.BagCount = 60
s.BagValue = 240
PD.Refresh(LP)
local coinsBefore = s.Coins
local deliveredBefore = MountainS.Delivered
teleport(hopperPart.Position + Vector3.new(2, 2, 0))
step(1.5)
print(("   bag after dump=%.1f fill=%s dumps=%s"):format(s.BagCount, tostring(hopperPart:GetAttribute("Fill")), tostring(convEv.dump)))
-- роботы/магнит могут сразу подкинуть пару камней, поэтому проверяем сам факт высыпания
expect(s.BagCount < 20 and (convEv.dump or 0) >= 1, "рюкзак не высыпался в воронку")
teleport(standAt)
step(14)
print(("   coins +%.0f delivered +%.0f items=%s sold=%s"):format(s.Coins - coinsBefore, MountainS.Delivered - deliveredBefore, tostring(convEv.item), tostring(convEv.sold)))
expect(s.Coins > coinsBefore, "конвейер не принёс монет")
expect(MountainS.Delivered - deliveredBefore >= 59, "конвейер не довёз камни до горы-стройки")
expect((convEv.item or 0) > 0 and (convEv.sold or 0) > 0, "клиент не получил item/sold")

print("== conveyor: belt speed upgrade")
local ok, msg = RS.Remotes.Buy:InvokeServer("BeltSpeed")
print("   belt speed:", ok, msg, s.BeltSpeed)
expect(ok and s.BeltSpeed == 1, "не купилась скорость ленты")

print("== robots: dig + carry to hopper")
local vox0 = MountainS.DugVoxels or 0
local delivered1 = MountainS.Delivered
local states = {}
for _ = 1, 50 do
	step(0.5)
	for _, r in ws.Robots:GetChildren() do
		local st = r:GetAttribute("State")
		if st then states[st] = (states[st] or 0) + 1 end
	end
end
step(10) -- дать камням доехать по ленте
local sl = {}
for k, v in states do table.insert(sl, k .. "=" .. v) end
table.sort(sl)
print("   states:", table.concat(sl, " "))
print(("   events swing=%s hit=%s dump=%s happy=%s; delivered +%.0f"):format(tostring(robotEv.swing), tostring(robotEv.hit), tostring(robotEv.dump), tostring(robotEv.happy), MountainS.Delivered - delivered1))
expect((robotEv.hit or 0) > 0, "роботы не ударили ни разу")
expect((robotEv.dump or 0) > 0, "роботы ни разу не выгрузились в воронку")
expect(MountainS.Delivered > delivered1, "добыча роботов не дошла по конвейеру")

print("== robots: no hopper -> direct to bag/coins")
expect(BR:InvokeServer("remove", nil, -5, 24, 0), "не снеслась воронка")
step(12)
print("   states after hopper removed:", (function()
	local t = {}
	for _, r in ws.Robots:GetChildren() do table.insert(t, tostring(r:GetAttribute("State")) .. ":" .. tostring(r:GetAttribute("Carry"))) end
	return table.concat(t, " ")
end)())
place("hopper", -5, 24, 0)

print("== pebble: fake")
local hidden = PebblesS.Debug()
print("   hidden:", #hidden, "state", ws:GetAttribute("PebbleState"))
expect(#hidden >= 2, "почти не осталось спрятанных камешков")
local fakeH, realH
for _, h in hidden do
	if h.real then realH = h elseif not fakeH then fakeH = h end
end
if not realH then
	-- настоящий уже откопали роботы/игрок — берём его с земли
	local _, pickups = PebblesS.Debug()
	for p, info in pickups do
		if info.real then realH = { pos = p.Position, real = true, out = true } end
	end
end
expect(realH ~= nil, "настоящего камешка нет ни в горе, ни на земле")
local function pickupAt(h)
	if not h.out then
		local found = PebblesS.OnDig(h.pos, 2, LP)
		expect(found >= 1, "OnDig не откопал камешек")
	end
	step(0.5)
	local _, pickups = PebblesS.Debug()
	local best, bd
	for p, info in pickups do
		local d = (p.Position - h.pos).Magnitude
		if info.real == h.real and (not bd or d < bd) then best, bd = p, d end
	end
	expect(best ~= nil, "не появился подбираемый камешек")
	if not best then return end
	teleport(best.Position + Vector3.new(0, 2, 3))
	local prompt = best:FindFirstChildOfClass("ProximityPrompt")
	instSignal(prompt, "Triggered"):Fire(LP)
	step(1)
end
local cBefore = s.Coins
if fakeH then pickupAt(fakeH) end
print(("   fake reward +%.0f"):format(s.Coins - cBefore))
expect(s.Coins > cBefore, "подделка не дала утешительный приз")
step(3)

print("== detector Q (level 4)")
s.DetectorLevel = 4
PD.Refresh(LP)
teleport((realH and realH.pos or surface) + Vector3.new(4, 6, 0))
press(Enum.UserInputType.Keyboard, Enum.KeyCode.Q)
step(2)
print("   heat", LP:GetAttribute("DetHeat"), "angle", LP:GetAttribute("DetAngle"), "down", LP:GetAttribute("DetDown"), "real", LP:GetAttribute("DetReal"))
expect((LP:GetAttribute("DetHeat") or 0) > 0.5, "искатель не греется рядом с камешком")

print("== pebble: real -> carry -> hall")
local prog0 = MountainS.MoveProgress()
local found0 = s.PebblesFound
if realH then pickupAt(realH) end
print("   carrying:", LP:GetAttribute("CarryingPebble"), "state", ws:GetAttribute("PebbleState"), "walkspeed", hum.WalkSpeed)
expect(LP:GetAttribute("CarryingPebble") == true, "камешек не взят в руки")
step(1)
local cDel = s.Coins
teleport(ConfigS.Pebble.HallPos + Vector3.new(0, 3, 2))
step(2)
print(("   delivered: found=%d reward=+%.0f progress %.3f -> %.3f state=%s"):format(s.PebblesFound, s.Coins - cDel, prog0, MountainS.MoveProgress(), tostring(ws:GetAttribute("PebbleState"))))
expect(s.PebblesFound == found0 + 1, "камешек не засчитан в Зале славы")
expect(MountainS.MoveProgress() > prog0, "камешек не сдвинул гору")
press(Enum.UserInputType.Keyboard, Enum.KeyCode.Q)
step(1)

print("== client build mode (C / 1-4 / R / X / click)")
teleport(Vector3.new(-30, 3, 100))
if BuildC.Active then BuildC.Toggle(false) end
step(0.2)
press(Enum.UserInputType.Keyboard, Enum.KeyCode.C)
step(0.5)
expect(BuildC.Active == true, "C не включил стройку")
for _, k in { Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.One, Enum.KeyCode.R, Enum.KeyCode.R } do
	press(Enum.UserInputType.Keyboard, k)
	step(0.2)
end
local beltsBefore = ConveyorS.Count(LP, "belt")
-- свободные 3 клетки подряд (деревья в мире случайные)
local fi, fj
for j = 24, 44 do
	for i = -9, -20, -1 do
		if not fi and BuildC.Check(i, j) and BuildC.Check(i - 1, j) and BuildC.Check(i - 2, j) then fi, fj = i, j end
	end
end
expect(fi ~= nil, "не нашлось свободного места для стройки")
fi, fj = fi or -10, fj or 26
local function aimCell(i, j)
	cam.CFrame = CFrame.lookAt(Vector3.new(i * 4, 30, j * 4 + 6), Vector3.new(i * 4, 0, j * 4))
end
local buildCalls, buildRes = 0, {}
do
	local orig = RS.Remotes.Build.OnServerInvoke
	RS.Remotes.Build.OnServerInvoke = function(...)
		buildCalls += 1
		local a, b = orig(...)
		table.insert(buildRes, tostring(a) .. ":" .. tostring(b))
		return a, b
	end
end
aimCell(fi, fj)
step(0.5)
press(Enum.UserInputType.MouseButton1)
step(0.3)
aimCell(fi - 2, fj)
step(0.5)
release(Enum.UserInputType.MouseButton1)
step(1)
do
	local msgs = {}
	for _, d in pgui:GetDescendants() do
		if d:IsA("TextLabel") and d.Text:sub(1, 3) == "✖" then table.insert(msgs, d.Text) end
	end
	print("   server answers:", buildCalls, table.concat(buildRes, ","))
	print("   belts placed by mouse:", ConveyorS.Count(LP, "belt") - beltsBefore, "cell", fi, fj, "coins", s.Coins, "msg:", table.concat(msgs, " | "))
end
expect(ConveyorS.Count(LP, "belt") > beltsBefore, "клик мышью в стройке ничего не поставил")
press(Enum.UserInputType.Keyboard, Enum.KeyCode.X)
step(0.3)
aimCell(fi, fj)
press(Enum.UserInputType.MouseButton1)
step(0.5)
release(Enum.UserInputType.MouseButton1)
step(1)
press(Enum.UserInputType.Keyboard, Enum.KeyCode.X)
press(Enum.UserInputType.Keyboard, Enum.KeyCode.C)
step(0.5)
expect(BuildC.Active == false, "C не выключил стройку")
print("   bulk moves so far:", bulkMoves)

print("== rejoin: layout + robots restore")
local layout, robots = s.Layout, s.Robots
ConveyorS.RemovePlayer(LP)
RobotsS.RemovePlayer(LP)
step(0.5)
expect(#ws.Robots:GetChildren() == 0, "роботы не убраны при выходе")
ConveyorS.Restore(LP)
RobotsS.Rebuild(LP)
step(1)
local function sortedLayout(str)
	local t = string.split(str, ";")
	table.sort(t)
	return table.concat(t, ";")
end
print("   restored pieces:", #ws.Conveyors:GetChildren(), "robots:", #ws.Robots:GetChildren(), "layout same:", sortedLayout(s.Layout) == sortedLayout(layout))
expect(sortedLayout(s.Layout) == sortedLayout(layout), "раскладка конвейера изменилась после перезахода")
expect(#ws.Robots:GetChildren() == ConfigS.RobotSlots, "роботы не восстановились")
expect(s.Robots == robots, "список роботов изменился после восстановления")
teleport(standAt)
step(1)

print("== robux: products via ProcessReceipt, passes")
do
	local PR = MarketplaceService.ProcessReceipt
	expect(type(PR) == "function", "ProcessReceipt не назначен")
	local Granted = Enum.ProductPurchaseDecision.PurchaseGranted
	for i, d in ConfigS.Products do d.Id = 9000 + i end
	local hidden = PebblesS.Debug()
	local purchase = 0
	local function buy(key)
		local d = ConfigS.ProductByKey(key)
		purchase += 1
		local res = PR({ PlayerId = LP.UserId, ProductId = d.Id, PurchaseId = "p" .. purchase, CurrencySpent = d.Price })
		step(0.3)
		return res, "p" .. purchase
	end
	local c0 = s.Coins
	local res, rid = buy("CoinsM")
	local gained = s.Coins - c0
	print(("   CoinsM: %s +%.0f"):format(tostring(res), gained))
	expect(res == Granted and gained > 0, "пак монет не выдан")
	-- повтор того же чека (Roblox так делает) — второй раз не выдаём
	local c1 = s.Coins
	local again = PR({ PlayerId = LP.UserId, ProductId = ConfigS.ProductByKey("CoinsM").Id, PurchaseId = rid, CurrencySpent = 79 })
	expect(again == Granted and s.Coins == c1, "повторный чек выдал монеты дважды")
	res = buy("Boost")
	print("   Boost:", res, "until-now", s.BoostUntil - os.time(), "mult", LP:GetAttribute("Multiplier"))
	expect(res == Granted and s.BoostUntil - os.time() > 1700, "буст не выдан")
	res = buy("Robot")
	print("   Robot:", res, s.Robots)
	expect(res == Granted, "робот не выдан")
	res = buy("Nuke")
	step(2.5)
	print("   Nuke:", res, "loot", #ws.Loot:GetChildren())
	expect(res == Granted, "мега-динамит не сработал")
	res = buy("PebbleHint")
	step(0.5)
	print("   PebbleHint:", res, "marker:", ws:FindFirstChild("PebbleHint", true) ~= nil)
	expect(res == Granted, "метка камешка не выдана")
	local nErr = #ERRORS
	local unknown = PR({ PlayerId = LP.UserId, ProductId = 12345, PurchaseId = "zz", CurrencySpent = 5 })
	expect(unknown == Enum.ProductPurchaseDecision.NotProcessedYet, "неизвестный продукт засчитан")
	-- ожидаемое предупреждение о ненастроенном продукте — не ошибка теста
	if #ERRORS == nErr + 1 and ERRORS[#ERRORS]:find("неизвестный продукт", 1, true) then table.remove(ERRORS) end
	print("   receipts saved:", s.Receipts, "spent", s.RobuxSpent)
	-- пропуск VIP куплен в игре
	ConfigS.GamePasses.VIP = 4242
	local m0 = LP:GetAttribute("Multiplier")
	MarketplaceService.PromptGamePassPurchaseFinished:Fire(LP, 4242, true)
	step(0.5)
	print("   VIP:", LP:GetAttribute("Pass_VIP"), "slots", LP:GetAttribute("RobotSlots"), "mult", m0, "->", LP:GetAttribute("Multiplier"))
	expect(LP:GetAttribute("Pass_VIP") == true and LP:GetAttribute("RobotSlots") == ConfigS.RobotSlots + 1, "VIP не дал слот робота")
	expect(LP:GetAttribute("Multiplier") > m0, "VIP не дал бонус к монетам")
	-- витрина на клиенте
	local UIc = clientEnv.require("UI")
	UIc.OpenShopTab("Robux")
	step(0.5)
	print("   robux preview:", RS.Remotes.Robux:InvokeServer("preview").CoinsL)
	print("   prompt (не настроен):", RS.Remotes.Robux:InvokeServer("prompt", "pass", "DoubleBag"))
	for _, d in ConfigS.Products do d.Id = 0 end
	ConfigS.GamePasses.VIP = 0
end

print("== admin panel")
do
	expect(LP:GetAttribute("IsAdmin") == true, "в Studio игрок не стал админом")
	local AR = RS.Remotes.Admin
	local ok, inf = AR:InvokeServer("info")
	expect(ok and type(inf) == "table" and #inf.events >= 6, "admin info не вернул события")
	local c0 = s.Coins
	AR:InvokeServer("coins", "me", 1000)
	expect(s.Coins == c0 + 1000, "админ: монеты не выданы")
	local results = {}
	for _, a in { { "nextTool" }, { "maxAll" }, { "robot", 1 }, { "rebirths", 3 }, { "event", "vein" }, { "event", "random" }, { "showPebble" },
		{ "pass", "DoubleCoins" }, { "pass", "DoubleCoins" }, { "product", "CoinsS" }, { "tpHall" }, { "tpMountain" }, { "announce", "тест" },
		{ "save" }, { "tpTo" }, { "bring" }, { "kick" }, { "dropShield" } } do
		local ok2, msg = AR:InvokeServer(a[1], "me", a[2])
		table.insert(results, a[1] .. "=" .. tostring(ok2))
		if not ok2 then report("admin", a[1] .. ": " .. tostring(msg)) end
		step(0.1)
	end
	print("   " .. table.concat(results, " "))
	expect(s.ToolTier == #ConfigS.Tools and s.ScannerLevel == #ConfigS.Scanner, "админ: «всё на максимум» не сработало")
	expect(s.Rebirths == 3, "админ: перерождения не выставлены")
	expect(not AR:InvokeServer("nope", "me"), "неизвестная команда прошла")
	expect(not AR:InvokeServer("coins", "NoSuchPlayer", 5), "несуществующая цель прошла")
	-- окно на клиенте: P, все кнопки (кроме опасных)
	press(Enum.UserInputType.Keyboard, Enum.KeyCode.P)
	step(1.5)
	local panel = pgui:FindFirstChild("AdminPanel", true)
	expect(panel ~= nil and panel.Visible, "P не открыл админ-панель")
	local clicked = 0
	if panel then
		for _, b in panel:GetDescendants() do
			if b:IsA("TextButton") and not (b.Text:find("Сдвинуть") or b.Text:find("Сбросить") or b.Text:find("Кикнуть") or b.Text:find("✕")) then
				instSignal(b, "MouseButton1Click"):Fire()
				clicked += 1
				step(0.05)
			end
		end
	end
	print("   panel buttons clicked:", clicked)
	press(Enum.UserInputType.Keyboard, Enum.KeyCode.P)
	step(0.5)
	expect(panel == nil or not panel.Visible, "P не закрыл админ-панель")
end

print("== save / load roundtrip")
do
	s.Coins = 123456
	local ok = PD.Save(LP)
	local data = saved["MoveTheMountain_v2"] and saved["MoveTheMountain_v2"]["p_" .. LP.UserId]
	print("   saved:", ok, data and data.Coins, data and data.ToolTier, data and #(data.Layout or ""), data and data.Robots, data and data.ScannerLevel)
	expect(ok and data and data.Coins == 123456, "сохранение не записалось")
	expect(data and data.Layout == s.Layout and data.Robots == s.Robots, "конвейер/роботы не попали в сохранение")
	expect(data and data.ScannerLevel == s.ScannerLevel and data.DetectorLevel == s.DetectorLevel, "приборы не попали в сохранение")
end

print("== shield down + heart + finale")
MountainS.Delivered = MountainS.MoveGoalStones() + 10
s.BagCount = 5
s.BagValue = 5
teleport(zone.CFrame.Position + Vector3.new(0, 3, 0))
step(1.5)
print("   shield:", MountainS.Shield, "progress", MountainS.MoveProgress())
local heart = MountainS.Heart
local hp = heart and heart:FindFirstChildWhichIsA("BasePart", true)
if hp then
	teleport(MountainS.HeartPos + Vector3.new(0, 0, 6))
	MountainS.HeartHP = 0.01
	instSignal(RS.Remotes.Dig, "OnServerEvent"):Fire(LP, hp, MountainS.HeartPos)
	step(1)
	print("   phase:", MountainS.Phase)
end
teleport(standAt)
local tF = os.clock()
while MountainS.Phase ~= "Mining" and os.clock() - tF < 120 do step(0.5) end
print(("   finale done in %.1fs, mountain #%d %s"):format(os.clock() - tF, MountainS.Number, MountainS.Biome.Name))
if MountainS.Number ~= 2 then report("gameplay", "финал не запустил гору №2") end
do
	local chests2 = 0
	for _, m in ws.Ores:GetChildren() do
		if m:GetAttribute("Chest") then chests2 += 1 end
	end
	print("   after finale: conveyors", #ws.Conveyors:GetChildren(), "hidden pebbles", #PebblesS.Debug(), "pebble state", ws:GetAttribute("PebbleState"), "chests", chests2)
	expect(chests2 >= 2, "в новой горе нет сундуков")
end
expect(#PebblesS.Debug() == 1 + ConfigS.Pebble.FakesBase + ConfigS.Pebble.FakesPerMountain, "на горе №2 спрятано не столько камешков")
step(2)

print("== rebirth / gift")
s.Coins = 1e18
local rr = RS.Remotes.Rebirth
print("   rebirth:", rr:InvokeServer())
print("   gift:", RS.Remotes.Gift:InvokeServer())
step(1)

print("== admin reset")
do
	local ok, msg = RS.Remotes.Admin:InvokeServer("resetPlayer", "me")
	step(1)
	print("   reset:", ok, msg, "coins", s.Coins, "tool", s.ToolTier, "layout", s.Layout, "robots", #ws.Robots:GetChildren())
	expect(ok and PD.Get(LP).Coins == 0 and PD.Get(LP).ToolTier == 1 and PD.Get(LP).Layout == "", "сброс прогресса не сработал")
end

print(("== DONE in %.1fs, errors: %d"):format(os.clock() - t0, #ERRORS))
local uniq = {}
for _, e in ERRORS do
	local k = e:sub(1, 300)
	if not uniq[k] then
		uniq[k] = true
		print("---- " .. e:sub(1, 1200))
	end
end
process.exit(#ERRORS > 0 and 1 or 0)
