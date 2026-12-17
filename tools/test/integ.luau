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
}
for cls, evs in EVENTS do
	for _, ev in evs do
		roblox.implementProperty(cls, ev, function(self) return instSignal(self, ev) end)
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
}
local DataStoreService = { GetDataStore = function() return { GetAsync = function() return nil end, SetAsync = noop, UpdateAsync = noop } end }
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
					return setmetatable({ IsClient = function() return side == "client" end, IsServer = function() return side == "server" end }, { __index = RunService })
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
}
-- дерево ModuleScript'ов как в place
for _, c in RS:GetChildren() do if c:IsA("ModuleScript") then c:Destroy() end end
local function ms(name, parent) local m = Instance.new("ModuleScript") m.Name = name m.Parent = parent return m end
ms("GameConfig", RS) ms("ModelBuilder", RS)
local cf = Instance.new("Folder") cf.Name = "Client" cf.Parent = RS
for _, n in { "Sound", "FX", "Anim", "Companions", "Ambient", "UI" } do ms(n, cf) end
local mf = Instance.new("Folder") mf.Name = "Modules" mf.Parent = SSS
for _, n in { "PlayerData", "Mountain", "Loot", "World", "Events" } do ms(n, mf) end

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
			assert(FILES[n], "unknown module " .. tostring(n))
			local fn = luau.load(luau.compile(fs.readFile(SRC .. "/" .. FILES[n])), { debugName = side .. ":" .. n, environment = env })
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
		for k, w in attrWatch do
			local v = w.inst:GetAttribute(w.name)
			if v ~= w.last then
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

local digCount = 0
RS.Remotes.Dig.OnServerEvent:Connect(function() digCount += 1 end)
print("== dig with hands")
aimAt(surface)
press(Enum.UserInputType.MouseButton1)
step(4)
release(Enum.UserInputType.MouseButton1)
step(1)
local s = PD.Get(LP)
print("   digs received:", digCount)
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
		if alive and (k:find(":MouseButton1Click$") or k:find(":Activated$")) then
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
local ore = ws.Ores:GetChildren()[1]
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

print("== weather / night")
for _, w in { "snow", "embers", "dust", "sparkle", "sprinkles", "pollen", "none" } do
	ws:SetAttribute("Weather", w)
	step(0.3)
end
Lighting.ClockTime = 22
step(1)
Lighting.ClockTime = 12
step(0.5)

print("== shield down + heart + finale")
MountainS.Delivered = MountainS.TotalVoxels * ConfigS.Mountain.StonesPerVoxel * ConfigS.Mountain.MoveGoal + 10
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
step(2)

print("== rebirth / gift")
s.Coins = 1e18
local rr = RS.Remotes.Rebirth
print("   rebirth:", rr:InvokeServer())
print("   gift:", RS.Remotes.Gift:InvokeServer())
step(1)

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
