-- Robots (клиент): модели роботов-копателей и их скелетная анимация.
-- Сервер двигает невидимый корень (workspace.Robots) и шлёт события swing/hit/dump/happy.
-- Здесь каждый робот — набор суставов (родитель, смещение, поза), детали ставятся BulkMoveTo.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MB = require(ReplicatedStorage:WaitForChild("ModelBuilder"))

local Robots = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local C = Color3.fromRGB
local Mat = Enum.Material
local CF = CFrame.new
local ANG = CFrame.Angles
local B, S, E, CYx, CYy, CYz = MB.B, MB.S, MB.E, MB.CYx, MB.CYy, MB.CYz
local FX, Sound

local vis = Instance.new("Folder")
vis.Name = "RobotVisuals"
vis.Parent = workspace

local list = {} -- src part -> robot

local function lerp(a, b, t) return a + (b - a) * t end
local function ease(t) t = math.clamp(t, 0, 1) return t * t * (3 - 2 * t) end
local function easeIn(t) t = math.clamp(t, 0, 1) return t * t * t end
local function easeOut(t) t = math.clamp(t, 0, 1) return 1 - (1 - t) ^ 3 end
local function rx(a) return ANG(a, 0, 0) end
local function ry(a) return ANG(0, a, 0) end
local function rz(a) return ANG(0, 0, a) end
local function j(name) return { j = name } end
local function jx(name, ex) ex = ex or {} ex.j = name return ex end

-- позы клипа «удар»: значение от покоя к замаху, удару и обратно
local function strikeCurve(r, now, impactHold)
	if not r.digT0 then return nil end
	local u = now - r.digT0
	local W = r.digW
	local hold = impactHold or 0.12
	if u < W then return "wind", ease(u / W) end
	if u < W + 0.1 then return "strike", easeIn((u - W) / 0.1) end
	if u < W + 0.1 + hold then return "impact", (u - W - 0.1) / hold end
	if u < W + 0.1 + hold + 0.45 then return "recover", ease((u - W - 0.1 - hold) / 0.45) end
	r.digT0 = nil
	return nil
end

----------------------------------------------------------------------
-- КРОХА-БОТ: двуногий, кирка, ящик на спине
----------------------------------------------------------------------
local MINI = {}
function MINI.build()
	local body, dark, metal, eye = C(255, 184, 48), C(52, 56, 66), C(170, 175, 185), C(90, 230, 255)
	local joints = {
		{ "pelvis", nil, CF(0, 1.42, 0) },
		{ "torso", "pelvis", CF(0, 0.12, 0) },
		{ "head", "torso", CF(0, 1.28, 0) },
		{ "eyes", "head", CF(0, 0.66, -0.58) },
		{ "antenna", "head", CF(0.32, 1.1, 0.15) },
		{ "armR", "torso", CF(0.98, 1.0, 0) },
		{ "foreR", "armR", CF(0, -0.72, 0) },
		{ "tool", "foreR", CF(0, -0.62, 0) },
		{ "armL", "torso", CF(-0.98, 1.0, 0) },
		{ "foreL", "armL", CF(0, -0.72, 0) },
		{ "legR", "pelvis", CF(0.42, -0.1, 0) },
		{ "shinR", "legR", CF(0, -0.6, 0) },
		{ "legL", "pelvis", CF(-0.42, -0.1, 0) },
		{ "shinL", "legL", CF(0, -0.6, 0) },
		{ "bin", "torso", CF(0, 0.22, 1.45) },
	}
	local t = {
		B(Vector3.new(1.3, 0.36, 0.9), CF(0, 0, 0), dark, Mat.Metal, j("pelvis")),
		B(Vector3.new(1.6, 1.25, 1.15), CF(0, 0.62, 0), body, Mat.SmoothPlastic, j("torso")),
		B(Vector3.new(1.05, 0.62, 0.06), CF(0, 0.66, -0.6), C(40, 44, 52), Mat.Metal, j("torso")),
		B(Vector3.new(0.72, 0.1, 0.07), CF(0, 0.45, -0.62), eye, Mat.Neon, jx("torso", { shadow = false })),
		S(0.15, CF(-0.28, 0.78, -0.63), C(255, 80, 70), Mat.Neon, j("torso")),
		S(0.15, CF(0, 0.78, -0.63), C(120, 255, 120), Mat.Neon, j("torso")),
		S(0.15, CF(0.28, 0.78, -0.63), C(255, 220, 60), Mat.Neon, j("torso")),
		B(Vector3.new(1.62, 0.12, 1.17), CF(0, 1.2, 0), dark, Mat.Metal, j("torso")),
		B(Vector3.new(0.9, 0.9, 0.18), CF(0, 0.62, 0.62), dark, Mat.Metal, j("torso")),
		CYy(0.26, 0.48, CF(0, 0.08, 0), dark, Mat.Metal, j("head")),
		B(Vector3.new(1.35, 1.0, 1.1), CF(0, 0.64, 0), body, Mat.SmoothPlastic, j("head")),
		B(Vector3.new(1.12, 0.64, 0.06), CF(0, 0.64, -0.56), C(22, 25, 32), Mat.Glass, j("head")),
		CYx(0.2, 0.48, CF(0.73, 0.64, 0), dark, Mat.Metal, j("head")),
		CYx(0.2, 0.48, CF(-0.73, 0.64, 0), dark, Mat.Metal, j("head")),
		B(Vector3.new(1.37, 0.1, 1.12), CF(0, 1.1, 0), dark, Mat.Metal, j("head")),
		S(0.26, CF(0.24, 0, 0), eye, Mat.Neon, jx("eyes", { shadow = false })),
		S(0.26, CF(-0.24, 0, 0), eye, Mat.Neon, jx("eyes", { shadow = false })),
		CYy(0.75, 0.08, CF(0, 0.37, 0), metal, Mat.Metal, j("antenna")),
		S(0.24, CF(0, 0.78, 0), C(255, 70, 60), Mat.Neon, jx("antenna", { name = "Bulb", light = { color = C(255, 90, 70), range = 5, brightness = 1 } })),
		-- руки
		S(0.5, CF(0, 0, 0), dark, Mat.Metal, j("armR")),
		B(Vector3.new(0.34, 0.62, 0.34), CF(0, -0.36, 0), body, Mat.SmoothPlastic, j("armR")),
		S(0.36, CF(0, 0, 0), dark, Mat.Metal, j("foreR")),
		B(Vector3.new(0.32, 0.52, 0.32), CF(0, -0.3, 0), body, Mat.SmoothPlastic, j("foreR")),
		S(0.42, CF(0, -0.62, 0), dark, Mat.Metal, j("foreR")),
		S(0.5, CF(0, 0, 0), dark, Mat.Metal, j("armL")),
		B(Vector3.new(0.34, 0.62, 0.34), CF(0, -0.36, 0), body, Mat.SmoothPlastic, j("armL")),
		S(0.36, CF(0, 0, 0), dark, Mat.Metal, j("foreL")),
		B(Vector3.new(0.32, 0.52, 0.32), CF(0, -0.3, 0), body, Mat.SmoothPlastic, j("foreL")),
		S(0.42, CF(0, -0.62, 0), dark, Mat.Metal, j("foreL")),
		-- кирка (рукоять продолжает руку)
		CYy(1.55, 0.14, CF(0, -0.55, 0), C(150, 100, 60), Mat.Wood, j("tool")),
		B(Vector3.new(0.24, 0.26, 1.15), CF(0, -1.32, 0), metal, Mat.Metal, j("tool")),
		B(Vector3.new(0.17, 0.17, 0.45), CF(0, -1.32, -0.75), C(200, 205, 215), Mat.Metal, j("tool")),
		B(Vector3.new(0.17, 0.17, 0.45), CF(0, -1.32, 0.75), C(200, 205, 215), Mat.Metal, j("tool")),
		-- ноги
		B(Vector3.new(0.42, 0.56, 0.42), CF(0, -0.3, 0), dark, Mat.Metal, j("legR")),
		S(0.36, CF(0, 0, 0), metal, Mat.Metal, j("shinR")),
		B(Vector3.new(0.46, 0.5, 0.48), CF(0, -0.3, 0), body, Mat.SmoothPlastic, j("shinR")),
		B(Vector3.new(0.58, 0.22, 0.8), CF(0, -0.6, -0.1), dark, Mat.Metal, j("shinR")),
		B(Vector3.new(0.42, 0.56, 0.42), CF(0, -0.3, 0), dark, Mat.Metal, j("legL")),
		S(0.36, CF(0, 0, 0), metal, Mat.Metal, j("shinL")),
		B(Vector3.new(0.46, 0.5, 0.48), CF(0, -0.3, 0), body, Mat.SmoothPlastic, j("shinL")),
		B(Vector3.new(0.58, 0.22, 0.8), CF(0, -0.6, -0.1), dark, Mat.Metal, j("shinL")),
		-- ящик на спине (шарнир у нижнего заднего края)
		B(Vector3.new(1.2, 0.08, 0.8), CF(0, 0.04, -0.4), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(1.2, 0.8, 0.08), CF(0, 0.42, -0.8), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(1.2, 0.8, 0.08), CF(0, 0.42, 0), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(0.08, 0.8, 0.8), CF(0.6, 0.42, -0.4), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(0.08, 0.8, 0.8), CF(-0.6, 0.42, -0.4), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(1.24, 0.1, 0.1), CF(0, 0.84, 0), body, Mat.SmoothPlastic, j("bin")),
		E(Vector3.new(1.05, 0.5, 0.7), CF(0, 0.6, -0.4), C(130, 124, 114), Mat.Slate, jx("bin", { name = "Pile" })),
	}
	return { joints = joints, specs = t, tag = "head", tagOffset = Vector3.new(0, 2.6, 0), bin = "bin", binLocal = CF(0, 0.6, -0.4), pileSize = Vector3.new(1.05, 0.5, 0.7), pileY = { 0.2, 0.62 }, stride = 1.3, dumpTurn = true }
end

function MINI.animate(r, now, pose)
	local mv = r.move
	local ph = r.gait
	local idleT = now + r.seed
	-- базовая поза: кирка на плече
	local bob = -math.abs(math.sin(ph)) * 0.09 * mv + math.sin(idleT * 2.2) * 0.025 * (1 - mv)
	local lean = 0.12 * mv
	local legR, legL = math.sin(ph) * 0.6 * mv, -math.sin(ph) * 0.6 * mv
	local shinR = -math.max(0, math.cos(ph)) * 0.95 * mv
	local shinL = -math.max(0, -math.cos(ph)) * 0.95 * mv
	local armR, foreR = 0.45 + math.sin(ph) * 0.1 * mv, 2.35
	local armL, foreL = -math.sin(ph) * 0.55 * mv + math.sin(idleT * 1.7) * 0.04, 0.25 + 0.3 * mv
	local headY = math.sin(idleT * 0.6) * 0.45 * (1 - mv) + r.lookYaw
	local headX = math.sin(idleT * 0.9) * 0.08
	local twist = -math.sin(ph) * 0.12 * mv
	local tilt, crouch = 0, 0
	-- удар киркой
	local phase, p = strikeCurve(r, now)
	if phase then
		local aImpact = r.aimA or 1.25
		local aWind, fWind = 3.55, 0.55
		if phase == "wind" then
			armR, foreR = lerp(armR, aWind, p), lerp(foreR, fWind, p)
			armL, foreL = lerp(armL, aWind - 0.25, p), lerp(foreL, 0.6, p)
			lean = lerp(lean, -0.22, p)
			crouch = 0.05 * p
			headX = lerp(headX, -0.25, p)
		elseif phase == "strike" then
			armR, foreR = lerp(aWind, aImpact, p), lerp(fWind, 0, p)
			armL, foreL = lerp(aWind - 0.25, aImpact - 0.15, p), lerp(0.6, 0.15, p)
			lean = lerp(-0.22, 0.38, p)
			crouch = lerp(0.05, 0.22, p)
			headX = lerp(-0.25, 0.3, p)
		elseif phase == "impact" then
			armR, foreR = aImpact + math.sin(p * 30) * 0.04 * (1 - p), 0
			armL, foreL = aImpact - 0.15, 0.15
			lean, crouch, headX = 0.38, 0.22, 0.3
		else
			armR, foreR = lerp(aImpact, armR, p), lerp(0, foreR, p)
			armL, foreL = lerp(aImpact - 0.15, armL, p), lerp(0.15, foreL, p)
			lean, crouch, headX = lerp(0.38, lean, p), lerp(0.22, 0, p), lerp(0.3, headX, p)
		end
		legR, legL = lerp(legR, 0.35, math.min(crouch * 4, 1)), lerp(legL, -0.15, math.min(crouch * 4, 1))
		shinR, shinL = -crouch * 2.2, -crouch * 1.4
	end
	-- высыпание: развернулся спиной к воронке, присел, ящик опрокинулся
	local binA = 0
	if r.dumpT0 then
		local u = now - r.dumpT0
		local k = u < 0.35 and ease(u / 0.35) or (u < 0.95 and 1 or 1 - ease((u - 0.95) / 0.35))
		if u > 1.3 then r.dumpT0 = nil end
		binA = 2.0 * k
		crouch = math.max(crouch, 0.25 * k)
		lean = lerp(lean, 0.45, k)
		armL, armR = lerp(armL, -0.5, k), lerp(armR, 0.3, k)
		shinR, shinL = -0.55 * k, -0.55 * k
		legR, legL = 0.3 * k, 0.3 * k
		headX = lerp(headX, 0.35, k)
	end
	-- радость
	local jump, spin = 0, 0
	if r.happyT0 then
		local u = now - r.happyT0
		if u > 1.2 then r.happyT0 = nil end
		local k = math.clamp(u / 0.7, 0, 1)
		jump = math.sin(k * math.pi) * 1.1
		spin = ease(k) * math.pi * 2
		armL, foreL = lerp(armL, 2.9, math.sin(math.min(u / 1.2, 1) * math.pi)), 0.2
		headX = -0.3 * math.sin(k * math.pi)
	end
	pose.pelvis = CF(0, bob - crouch + jump, 0) * ry(spin) * rx(-lean * 0.3)
	pose.torso = rx(-lean) * ry(twist)
	pose.head = ry(math.clamp(headY, -1.1, 1.1)) * rx(headX)
	pose.eyes = CF(0, 0, r.blink and 0.14 or 0)
	pose.antenna = rx(math.sin(idleT * 7) * 0.12 + lean * 0.6 + jump * 0.4) * rz(math.cos(idleT * 5.3) * 0.1 + spin * 0.05)
	pose.armR, pose.foreR = rx(armR), rx(foreR)
	pose.armL, pose.foreL = rx(armL) * rz(-0.08), rx(foreL)
	pose.tool = CFrame.identity
	pose.legR, pose.shinR = rx(legR + lean * 0.4), rx(shinR)
	pose.legL, pose.shinL = rx(legL + lean * 0.4), rx(shinL)
	pose.bin = rx(binA)
end

function MINI.aim(r, hitLocal)
	local shoulderY = 1.42 + 0.12 + 1.0
	local dz = math.max(-hitLocal.Z, 0.5)
	local beta = math.atan2(shoulderY - hitLocal.Y, dz)
	r.aimA = math.clamp(math.pi / 2 - beta, 0.7, 2.3)
end

----------------------------------------------------------------------
-- БУР-БОТ: колёса, стрела с буром, кузов
----------------------------------------------------------------------
local DRILL = {}
function DRILL.build()
	local body, dark, metal, eye = C(238, 110, 40), C(48, 52, 60), C(170, 175, 185), C(120, 240, 255)
	local joints = {
		{ "chassis", nil, CF(0, 0.95, 0) },
		{ "wFR", "chassis", CF(1.35, -0.3, -1.05) },
		{ "wFL", "chassis", CF(-1.35, -0.3, -1.05) },
		{ "wBR", "chassis", CF(1.35, -0.3, 1.05) },
		{ "wBL", "chassis", CF(-1.35, -0.3, 1.05) },
		{ "cab", "chassis", CF(0, 0.4, -0.25) },
		{ "eyes", "cab", CF(0, 0.7, -0.88) },
		{ "boom", "chassis", CF(0, 0.25, -1.55) },
		{ "drill", "boom", CF(0, 0, -1.7) },
		{ "bin", "chassis", CF(0, 0.4, 1.62) },
	}
	local t = {
		B(Vector3.new(2.3, 0.75, 3.2), CF(0, 0, 0), body, Mat.SmoothPlastic, j("chassis")),
		B(Vector3.new(2.4, 0.3, 3.3), CF(0, -0.4, 0), dark, Mat.Metal, j("chassis")),
		B(Vector3.new(2.5, 0.35, 0.3), CF(0, -0.1, -1.7), C(255, 200, 40), Mat.Metal, j("chassis")),
		B(Vector3.new(0.12, 0.25, 2.4), CF(1.16, 0.12, 0), C(30, 30, 34), Mat.Metal, j("chassis")),
		B(Vector3.new(0.12, 0.25, 2.4), CF(-1.16, 0.12, 0), C(30, 30, 34), Mat.Metal, j("chassis")),
		B(Vector3.new(1.9, 1.25, 1.8), CF(0, 0.62, 0), body, Mat.SmoothPlastic, j("cab")),
		B(Vector3.new(1.55, 0.8, 0.06), CF(0, 0.68, -0.91), C(22, 25, 32), Mat.Glass, j("cab")),
		B(Vector3.new(1.95, 0.12, 1.85), CF(0, 1.27, 0), dark, Mat.Metal, j("cab")),
		S(0.32, CF(0.62, 1.48, 0.55), C(255, 150, 40), Mat.Neon, jx("cab", { name = "Beacon", light = { color = C(255, 150, 40), range = 7, brightness = 1 } })),
		CYy(0.6, 0.12, CF(-0.6, 1.6, 0.5), metal, Mat.Metal, j("cab")),
		S(0.3, CF(0.32, 0, 0), eye, Mat.Neon, jx("eyes", { shadow = false })),
		S(0.3, CF(-0.32, 0, 0), eye, Mat.Neon, jx("eyes", { shadow = false })),
		-- стрела и бур
		CYx(1.1, 0.6, CF(0, 0, 0), dark, Mat.Metal, j("boom")),
		B(Vector3.new(0.55, 0.55, 1.6), CF(0, 0, -0.8), dark, Mat.Metal, j("boom")),
		CYz(1.1, 0.26, CF(0, -0.4, -0.55), metal, Mat.Metal, j("boom")),
		CYz(0.6, 0.95, CF(0, 0, -0.15), body, Mat.SmoothPlastic, j("drill")),
		CYz(0.5, 0.78, CF(0, 0, -0.68), metal, Mat.Metal, j("drill")),
		CYz(0.5, 0.58, CF(0, 0, -1.12), metal, Mat.Metal, j("drill")),
		CYz(0.45, 0.38, CF(0, 0, -1.55), metal, Mat.Metal, j("drill")),
		S(0.24, CF(0, 0, -1.8), C(210, 215, 225), Mat.Metal, j("drill")),
		-- кузов (шарнир сзади снизу)
		B(Vector3.new(2.0, 0.1, 0.95), CF(0, 0.05, -0.48), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(2.0, 0.85, 0.1), CF(0, 0.45, -0.95), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(2.0, 0.85, 0.1), CF(0, 0.45, 0), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(0.1, 0.85, 0.95), CF(1.0, 0.45, -0.48), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(0.1, 0.85, 0.95), CF(-1.0, 0.45, -0.48), C(90, 94, 104), Mat.Metal, j("bin")),
		E(Vector3.new(1.8, 0.6, 0.85), CF(0, 0.6, -0.48), C(130, 124, 114), Mat.Slate, jx("bin", { name = "Pile" })),
	}
	-- спиральные канавки бура
	for k = 0, 9 do
		local a = k * 1.05
		local rr = 0.4 - k * 0.03
		table.insert(t, B(Vector3.new(0.14, 0.14, 0.32), CF(math.cos(a) * rr, math.sin(a) * rr, -0.5 - k * 0.13) * rz(a), C(255, 200, 40), Mat.Metal, j("drill")))
	end
	-- колёса
	for _, w in ipairs({ "wFR", "wFL", "wBR", "wBL" }) do
		table.insert(t, CYx(0.62, 1.3, CF(0, 0, 0), C(30, 30, 34), Mat.Fabric, j(w)))
		table.insert(t, CYx(0.64, 0.62, CF(0, 0, 0), metal, Mat.Metal, j(w)))
		table.insert(t, B(Vector3.new(0.66, 0.18, 1.0), CF(0, 0, 0), C(255, 200, 40), Mat.Metal, j(w)))
	end
	return { joints = joints, specs = t, tag = "cab", tagOffset = Vector3.new(0, 2.6, 0), bin = "bin", binLocal = CF(0, 0.6, -0.48), pileSize = Vector3.new(1.8, 0.6, 0.85), pileY = { 0.2, 0.62 }, stride = 1.0, dumpTurn = true }
end

function DRILL.animate(r, now, pose)
	local mv = r.move
	local idleT = now + r.seed
	local wheel = -r.dist / 0.65
	local bob = math.sin(idleT * 3) * 0.02 + math.sin(r.dist * 3) * 0.03 * mv
	local pitch = 0.04 * mv
	local boom = -0.25 + math.sin(idleT * 0.8) * 0.05
	local spinRate = 2 + 4 * mv
	local push = 0
	local cabYaw = math.sin(idleT * 0.5) * 0.25 * (1 - mv) + r.lookYaw * 0.6
	local phase, p = strikeCurve(r, now, 0.35)
	if phase then
		local aim = r.aimA or 0
		if phase == "wind" then
			boom = lerp(boom, 0.45, p)
			pitch = lerp(pitch, -0.08, p)
			spinRate = lerp(spinRate, 26, p)
			push = -0.25 * p
		elseif phase == "strike" then
			boom = lerp(0.45, aim, p)
			pitch = lerp(-0.08, 0.1, p)
			spinRate = 30
			push = lerp(-0.25, 0.45, p)
		elseif phase == "impact" then
			boom = aim + math.sin(now * 55) * 0.03
			pitch = 0.1 + math.sin(now * 47) * 0.02
			spinRate = 34
			push = 0.45
		else
			boom = lerp(aim, boom, p)
			pitch = lerp(0.1, pitch, p)
			spinRate = lerp(26, spinRate, p)
			push = lerp(0.45, 0, p)
		end
		cabYaw = 0
	end
	r.spin = (r.spin or 0) + spinRate * r.dt
	local binA = 0
	if r.dumpT0 then
		local u = now - r.dumpT0
		local k = u < 0.35 and ease(u / 0.35) or (u < 0.95 and 1 or 1 - ease((u - 0.95) / 0.35))
		if u > 1.3 then r.dumpT0 = nil end
		binA = 1.15 * k
		pitch = lerp(pitch, -0.06, k)
	end
	local jump = 0
	if r.happyT0 then
		local u = now - r.happyT0
		if u > 1.2 then r.happyT0 = nil end
		jump = math.abs(math.sin(u * 9)) * 0.35 * (1 - u / 1.2)
		boom = lerp(boom, 0.8, math.sin(math.min(u / 1.2, 1) * math.pi))
		r.spin += r.dt * 30
	end
	pose.chassis = CF(0, bob + jump, -push) * rx(pitch)
	for _, w in ipairs({ "wFR", "wFL", "wBR", "wBL" }) do pose[w] = rx(wheel) end
	pose.cab = ry(math.clamp(cabYaw, -0.6, 0.6))
	pose.eyes = CF(0, 0, r.blink and 0.14 or 0)
	pose.boom = rx(boom)
	pose.drill = rz(r.spin)
	pose.bin = rx(binA)
end

function DRILL.aim(r, hitLocal)
	local py = 0.95 + 0.25
	local dz = math.max(-hitLocal.Z - 1.55, 0.5)
	r.aimA = math.clamp(math.atan2(hitLocal.Y - py, dz), -0.7, 0.8)
end

----------------------------------------------------------------------
-- ЭКСКАВАТОР-БОТ: гусеницы, башня, стрела, рукоять, ковш
----------------------------------------------------------------------
local EXC = {}
local TRACK_L, TRACK_R = 4.8, 0.66
local LOOP = 2 * TRACK_L + 2 * math.pi * TRACK_R
local function trackPoint(s)
	s = s % LOOP
	local h = TRACK_L / 2
	if s < TRACK_L then return Vector3.new(0, -TRACK_R, -h + s) end
	s -= TRACK_L
	local arc = math.pi * TRACK_R
	if s < arc then
		local a = -math.pi / 2 + s / TRACK_R
		return Vector3.new(0, TRACK_R * math.sin(a), h + TRACK_R * math.cos(a))
	end
	s -= arc
	if s < TRACK_L then return Vector3.new(0, TRACK_R, h - s) end
	s -= TRACK_L
	local a = math.pi / 2 + s / TRACK_R
	return Vector3.new(0, TRACK_R * math.sin(a), -h + TRACK_R * math.cos(a))
end

function EXC.build()
	local yellow, dark, metal, eye = C(250, 196, 40), C(46, 48, 54), C(170, 175, 185), C(120, 240, 255)
	local joints = {
		{ "body", nil, CF(0, 0.72, 0) },
		{ "turret", "body", CF(0, 0.95, 0.2) },
		{ "eyes", "turret", CF(-0.75, 1.72, -1.78) },
		{ "boom", "turret", CF(0.55, 0.95, -1.25) },
		{ "stick", "boom", CF(0, 0, -4.4) },
		{ "bucket", "stick", CF(0, 0, -3.2) },
	}
	local t = {
		-- ходовая
		B(Vector3.new(1.1, 1.28, TRACK_L), CF(1.75, 0, 0), C(36, 36, 40), Mat.Fabric, j("body")),
		B(Vector3.new(1.1, 1.28, TRACK_L), CF(-1.75, 0, 0), C(36, 36, 40), Mat.Fabric, j("body")),
		CYx(1.1, 1.3, CF(1.75, 0, TRACK_L / 2), C(36, 36, 40), Mat.Fabric, j("body")),
		CYx(1.1, 1.3, CF(1.75, 0, -TRACK_L / 2), C(36, 36, 40), Mat.Fabric, j("body")),
		CYx(1.1, 1.3, CF(-1.75, 0, TRACK_L / 2), C(36, 36, 40), Mat.Fabric, j("body")),
		CYx(1.1, 1.3, CF(-1.75, 0, -TRACK_L / 2), C(36, 36, 40), Mat.Fabric, j("body")),
		B(Vector3.new(2.6, 0.7, 3.6), CF(0, 0.1, 0), dark, Mat.Metal, j("body")),
		-- башня
		CYy(0.35, 2.7, CF(0, 0, 0), dark, Mat.Metal, j("turret")),
		B(Vector3.new(3.3, 0.5, 4.3), CF(0, 0.38, 0.3), yellow, Mat.SmoothPlastic, j("turret")),
		B(Vector3.new(1.55, 1.95, 1.65), CF(-0.75, 1.6, -0.92), yellow, Mat.SmoothPlastic, j("turret")),
		B(Vector3.new(1.35, 1.0, 0.06), CF(-0.75, 1.72, -1.76), C(30, 45, 60), Mat.Glass, j("turret")),
		B(Vector3.new(1.6, 0.12, 1.7), CF(-0.75, 2.6, -0.92), dark, Mat.Metal, j("turret")),
		B(Vector3.new(1.5, 1.3, 2.4), CF(0.8, 1.25, 0.65), yellow, Mat.SmoothPlastic, j("turret")),
		B(Vector3.new(1.3, 0.1, 1.6), CF(0.8, 1.92, 0.75), dark, Mat.Metal, j("turret")),
		B(Vector3.new(3.3, 1.25, 0.95), CF(0, 1.05, 2.35), dark, Mat.Metal, j("turret")),
		B(Vector3.new(3.32, 0.18, 0.4), CF(0, 1.3, 2.84), C(255, 200, 40), Mat.Metal, j("turret")),
		CYy(1.1, 0.26, CF(1.25, 2.4, 1.2), metal, Mat.Metal, jx("turret", { name = "Exhaust" })),
		S(0.36, CF(-0.75, 2.85, -0.5), C(255, 150, 40), Mat.Neon, jx("turret", { name = "Beacon", light = { color = C(255, 150, 40), range = 9, brightness = 1.2 } })),
		S(0.32, CF(0.3, 0, 0), eye, Mat.Neon, jx("eyes", { shadow = false })),
		S(0.32, CF(-0.3, 0, 0), eye, Mat.Neon, jx("eyes", { shadow = false })),
		-- стрела
		CYx(0.9, 0.7, CF(0, 0, 0), dark, Mat.Metal, j("boom")),
		B(Vector3.new(0.62, 0.75, 4.4), CF(0, 0, -2.2), yellow, Mat.SmoothPlastic, j("boom")),
		B(Vector3.new(0.66, 0.12, 4.0), CF(0, 0.42, -2.2), dark, Mat.Metal, j("boom")),
		CYz(2.6, 0.34, CF(0, -0.62, -1.5), metal, Mat.Metal, j("boom")),
		CYz(1.6, 0.2, CF(0, -0.62, -3.3), C(220, 225, 235), Mat.Metal, j("boom")),
		CYx(0.8, 0.5, CF(0, 0, -4.4), dark, Mat.Metal, j("boom")),
		-- рукоять
		B(Vector3.new(0.52, 0.58, 3.2), CF(0, 0, -1.6), yellow, Mat.SmoothPlastic, j("stick")),
		CYz(1.6, 0.26, CF(0, 0.45, -1.2), metal, Mat.Metal, j("stick")),
		CYx(0.7, 0.42, CF(0, 0, -3.2), dark, Mat.Metal, j("stick")),
		-- ковш (открывается вниз-вперёд)
		B(Vector3.new(1.55, 0.14, 1.35), CF(0, -0.05, -0.62), dark, Mat.Metal, j("bucket")),
		B(Vector3.new(1.55, 1.05, 0.14), CF(0, -0.55, 0.02), dark, Mat.Metal, j("bucket")),
		B(Vector3.new(0.14, 1.05, 1.35), CF(0.76, -0.55, -0.62), dark, Mat.Metal, j("bucket")),
		B(Vector3.new(0.14, 1.05, 1.35), CF(-0.76, -0.55, -0.62), dark, Mat.Metal, j("bucket")),
		E(Vector3.new(1.35, 0.7, 1.15), CF(0, -0.45, -0.6), C(130, 124, 114), Mat.Slate, jx("bucket", { name = "Pile" })),
	}
	for k = -2, 2 do
		table.insert(t, B(Vector3.new(0.16, 0.38, 0.2), CF(k * 0.34, -1.12, -1.28), metal, Mat.Metal, j("bucket")))
	end
	-- катки
	for _, x in ipairs({ 1.75, -1.75 }) do
		for z = -1.5, 1.5, 1 do
			table.insert(t, CYx(1.14, 0.55, CF(x, -0.25, z), metal, Mat.Metal, j("body")))
		end
	end
	local rig = { joints = joints, specs = t, tag = "turret", tagOffset = Vector3.new(0, 4.6, 0), bin = "bucket", binLocal = CF(0, -0.45, -0.6), pileSize = Vector3.new(1.35, 0.7, 1.15), pileY = { -0.75, -0.42 }, stride = 1.0, dumpTurn = false }
	-- траки (звенья, бегущие по петле)
	rig.cleats = {}
	for side = -1, 1, 2 do
		for k = 0, 13 do
			table.insert(t, B(Vector3.new(1.16, 0.12, 0.34), CF(), C(80, 82, 90), Mat.Metal, jx("body", { name = "Cleat" })))
			table.insert(rig.cleats, { index = #t, x = side * 1.75, s = k * LOOP / 14 })
		end
	end
	return rig
end

function EXC.animate(r, now, pose)
	local mv = r.move
	local idleT = now + r.seed
	local bob = math.sin(idleT * 2) * 0.02 + math.sin(r.dist * 2.5) * 0.04 * mv
	local pitch = math.sin(r.dist * 1.3) * 0.02 * mv
	local yaw = math.sin(idleT * 0.35) * 0.3 * (1 - mv) + r.lookYaw * 0.4
	local boom, stick, bucket = 0.55 + math.sin(idleT * 0.7) * 0.03, -1.5, -0.6 + math.sin(idleT * 1.1) * 0.08
	local u = r.digT0 and (now - r.digT0) or nil
	if u then
		local W = r.digW
		local aim = r.aimA or 0
		local A = { 0.55, -1.5, -0.6 }
		local WIND = { 0.95, -0.35, 0.7 }
		local HIT = { 0.22 + aim, -1.0, 0.45 }
		local SCOOP = { 0.45 + aim * 0.5, -1.75, -1.5 }
		local function mix(a, b, k) return lerp(a[1], b[1], k), lerp(a[2], b[2], k), lerp(a[3], b[3], k) end
		if u < W then
			boom, stick, bucket = mix(A, WIND, ease(u / W))
		elseif u < W + 0.3 then
			boom, stick, bucket = mix(WIND, HIT, easeIn((u - W) / 0.3))
		elseif u < W + 0.85 then
			boom, stick, bucket = mix(HIT, SCOOP, ease((u - W - 0.3) / 0.55))
		elseif u < W + 1.4 then
			boom, stick, bucket = mix(SCOOP, A, ease((u - W - 0.85) / 0.55))
		else
			r.digT0 = nil
		end
		yaw = 0
		if u >= W + 0.25 and u < W + 0.4 then bob -= 0.08 end
	end
	if r.dumpT0 then
		local d = now - r.dumpT0
		local A = { 0.55, -1.5, -0.6 }
		local OVER = { 0.85, -0.85, -1.4 }
		local OPEN = { 0.85, -0.85, 1.1 }
		local function mix(a, b, k) return lerp(a[1], b[1], k), lerp(a[2], b[2], k), lerp(a[3], b[3], k) end
		if d < 0.4 then
			boom, stick, bucket = mix(A, OVER, ease(d / 0.4))
		elseif d < 0.8 then
			boom, stick, bucket = mix(OVER, OPEN, ease((d - 0.4) / 0.4))
		elseif d < 1.3 then
			boom, stick, bucket = mix(OPEN, A, ease((d - 0.8) / 0.5))
		else
			r.dumpT0 = nil
		end
		yaw = 0
	end
	if r.happyT0 then
		local d = now - r.happyT0
		if d > 1.4 then r.happyT0 = nil end
		local k = math.sin(math.min(d / 1.4, 1) * math.pi)
		boom = lerp(boom, 1.1, k)
		bucket = lerp(bucket, math.sin(d * 14) * 0.8, k)
		yaw = math.sin(d * 9) * 0.35 * k
	end
	pose.body = CF(0, bob, 0) * rx(pitch)
	pose.turret = ry(yaw)
	pose.eyes = CF(0, 0, r.blink and 0.14 or 0)
	pose.boom, pose.stick, pose.bucket = rx(boom), rx(stick), rx(bucket)
end

function EXC.aim(r, hitLocal)
	r.aimA = math.clamp((hitLocal.Y - 1.2) / 9, -0.25, 0.45)
end

----------------------------------------------------------------------
-- МЕГА-ШАГОХОД: четыре ноги, молот, контейнер
----------------------------------------------------------------------
local WALK = {}
local LEGS = { { "FR", 1, -1, 0 }, { "FL", -1, -1, math.pi }, { "BR", 1, 1, math.pi }, { "BL", -1, 1, 0 } }
function WALK.build()
	local hull, dark, metal, eye = C(70, 110, 160), C(40, 44, 52), C(170, 175, 185), C(255, 70, 60)
	local joints = { { "hull", nil, CF(0, 7.35, 0) } }
	for _, L in ipairs(LEGS) do
		local n, sx, sz = L[1], L[2], L[3]
		table.insert(joints, { "hip" .. n, "hull", CF(sx * 2.5, -0.6, sz * 2.3) * rz(sx * 0.5) })
		table.insert(joints, { "knee" .. n, "hip" .. n, CF(0, -3.2, 0) * rz(-sx * 1.0) })
	end
	table.insert(joints, { "head", "hull", CF(0, 0.5, -3.2) })
	table.insert(joints, { "shoulder", "hull", CF(0, 1.4, -2.6) })
	table.insert(joints, { "elbow", "shoulder", CF(0, 0, -4.0) })
	table.insert(joints, { "bin", "hull", CF(0, 1.3, 3.05) })
	local t = {
		B(Vector3.new(5.0, 2.4, 6.2), CF(0, 0, 0), hull, Mat.SmoothPlastic, j("hull")),
		B(Vector3.new(5.2, 0.4, 6.4), CF(0, -1.2, 0), dark, Mat.Metal, j("hull")),
		B(Vector3.new(4.2, 0.3, 5.0), CF(0, 1.25, -0.2), dark, Mat.Metal, j("hull")),
		B(Vector3.new(5.06, 0.3, 0.6), CF(0, 0.3, -2.9), C(255, 200, 40), Mat.Metal, j("hull")),
		CYy(1.8, 0.45, CF(-1.9, 2.1, 1.6), metal, Mat.Metal, jx("hull", { name = "Exhaust" })),
		CYy(1.8, 0.45, CF(1.9, 2.1, 1.6), metal, Mat.Metal, j("hull")),
		-- голова-сенсор
		B(Vector3.new(2.4, 1.5, 1.6), CF(0, 0, -0.5), hull, Mat.SmoothPlastic, j("head")),
		CYz(0.3, 1.1, CF(0, 0, -1.33), C(20, 22, 28), Mat.Metal, j("head")),
		CYz(0.32, 0.7, CF(0, 0, -1.4), eye, Mat.Neon, jx("head", { name = "Eye", shadow = false, light = { color = eye, range = 12, brightness = 1.6 } })),
		B(Vector3.new(2.5, 0.2, 1.7), CF(0, 0.85, -0.5), dark, Mat.Metal, j("head")),
		-- плечо и молот
		CYx(2.2, 1.4, CF(0, 0, 0), dark, Mat.Metal, j("shoulder")),
		B(Vector3.new(1.1, 1.1, 4.0), CF(0, 0, -2.0), hull, Mat.SmoothPlastic, j("shoulder")),
		CYz(3.0, 0.45, CF(0, -0.75, -1.8), metal, Mat.Metal, j("shoulder")),
		CYx(1.6, 1.1, CF(0, 0, 0), dark, Mat.Metal, j("elbow")),
		B(Vector3.new(0.9, 0.9, 3.6), CF(0, 0, -1.8), dark, Mat.Metal, j("elbow")),
		B(Vector3.new(2.0, 3.0, 2.0), CF(0, 0, -3.9), C(110, 115, 125), Mat.Metal, j("elbow")),
		B(Vector3.new(2.06, 0.35, 2.06), CF(0, 0.7, -3.9), C(255, 140, 30), Mat.Neon, jx("elbow", { shadow = false })),
		B(Vector3.new(2.06, 0.35, 2.06), CF(0, -0.7, -3.9), C(255, 140, 30), Mat.Neon, jx("elbow", { shadow = false })),
		B(Vector3.new(2.2, 0.3, 2.2), CF(0, -1.55, -3.9), C(80, 84, 92), Mat.Metal, j("elbow")),
		-- контейнер (шарнир сзади снизу)
		B(Vector3.new(4.2, 0.2, 3.6), CF(0, 0.1, -1.8), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(4.2, 2.0, 0.2), CF(0, 1.0, -3.6), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(4.2, 2.0, 0.2), CF(0, 1.0, 0), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(0.2, 2.0, 3.6), CF(2.1, 1.0, -1.8), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(0.2, 2.0, 3.6), CF(-2.1, 1.0, -1.8), C(90, 94, 104), Mat.Metal, j("bin")),
		B(Vector3.new(4.3, 0.25, 0.25), CF(0, 2.0, 0), C(255, 200, 40), Mat.Metal, j("bin")),
		E(Vector3.new(3.8, 1.6, 3.2), CF(0, 1.4, -1.8), C(130, 124, 114), Mat.Slate, jx("bin", { name = "Pile" })),
	}
	for _, L in ipairs(LEGS) do
		local n = L[1]
		table.insert(t, S(1.5, CF(0, 0, 0), dark, Mat.Metal, j("hip" .. n)))
		table.insert(t, B(Vector3.new(0.95, 3.2, 0.95), CF(0, -1.6, 0), hull, Mat.SmoothPlastic, j("hip" .. n)))
		table.insert(t, CYy(2.4, 0.35, CF(0.55, -1.6, 0), metal, Mat.Metal, j("hip" .. n)))
		table.insert(t, S(1.15, CF(0, 0, 0), metal, Mat.Metal, j("knee" .. n)))
		table.insert(t, B(Vector3.new(0.8, 4.0, 0.8), CF(0, -2.0, 0), dark, Mat.Metal, j("knee" .. n)))
		table.insert(t, B(Vector3.new(0.86, 0.3, 0.86), CF(0, -2.6, 0), C(255, 200, 40), Mat.Metal, j("knee" .. n)))
		table.insert(t, CYy(0.5, 1.7, CF(0, -4.15, 0), C(60, 64, 72), Mat.Metal, jx("knee" .. n, { name = "Foot" .. n })))
	end
	return { joints = joints, specs = t, tag = "hull", tagOffset = Vector3.new(0, 5.5, 0), bin = "bin", binLocal = CF(0, 1.4, -1.8), pileSize = Vector3.new(3.8, 1.6, 3.2), pileY = { 0.5, 1.4 }, stride = 3.2, dumpTurn = true }
end

function WALK.animate(r, now, pose)
	local mv = r.move
	local idleT = now + r.seed
	local ph = r.gait
	local bob = math.sin(idleT * 1.5) * 0.06 * (1 - mv) - math.abs(math.cos(ph)) * 0.25 * mv
	local pitch, roll = 0, math.sin(ph) * 0.03 * mv
	local headYaw = math.sin(idleT * 0.45) * 0.5 * (1 - mv) + r.lookYaw * 0.5
	local shoulder, elbow = -0.35 + math.sin(idleT * 0.9) * 0.04, -0.75
	local dip = 0
	local phase, p = strikeCurve(r, now, 0.25)
	if phase then
		local aim = r.aimA or -0.6
		if phase == "wind" then
			shoulder, elbow = lerp(shoulder, 1.35, p), lerp(elbow, 0.55, p)
			pitch = lerp(0, -0.1, p)
			dip = -0.25 * p
		elseif phase == "strike" then
			shoulder, elbow = lerp(1.35, aim, p), lerp(0.55, -0.15, p)
			pitch = lerp(-0.1, 0.12, p)
			dip = lerp(-0.25, 0.7, p)
		elseif phase == "impact" then
			shoulder, elbow = aim + math.sin(p * 25) * 0.05 * (1 - p), -0.15
			pitch, dip = 0.12, 0.7 - p * 0.2
		else
			shoulder, elbow = lerp(aim, shoulder, p), lerp(-0.15, elbow, p)
			pitch, dip = lerp(0.12, 0, p), lerp(0.5, 0, p)
		end
		headYaw = 0
	end
	local binA = 0
	if r.dumpT0 then
		local u = now - r.dumpT0
		local k = u < 0.45 and ease(u / 0.45) or (u < 1.05 and 1 or 1 - ease((u - 1.05) / 0.4))
		if u > 1.45 then r.dumpT0 = nil end
		binA = 0.95 * k
		pitch = lerp(pitch, -0.12, k)
		dip = math.max(dip, 0.6 * k)
	end
	local hop = 0
	if r.happyT0 then
		local u = now - r.happyT0
		if u > 1.5 then r.happyT0 = nil end
		local k = math.sin(math.min(u / 1.5, 1) * math.pi)
		shoulder = lerp(shoulder, 1.6 + math.sin(u * 10) * 0.2, k)
		hop = math.abs(math.sin(u * 6)) * 0.5 * k
		headYaw = math.sin(u * 12) * 0.4 * k
	end
	pose.hull = CF(0, bob - dip + hop, 0) * rx(pitch) * rz(roll)
	for _, L in ipairs(LEGS) do
		local n, sx, off = L[1], L[2], L[4]
		local lp = ph + off
		local swing = math.sin(lp) * 0.32 * mv
		local lift = math.max(0, math.cos(lp)) * 0.32 * mv
		local kneel = dip * 0.22
		pose["hip" .. n] = rx(swing - pitch) * rz(sx * (lift + kneel))
		pose["knee" .. n] = rz(-sx * (lift * 1.3 + kneel * 1.6))
	end
	pose.head = ry(math.clamp(headYaw, -0.8, 0.8)) * rx(r.blink and 0.15 or 0)
	pose.shoulder, pose.elbow = rx(shoulder), rx(elbow)
	pose.bin = rx(binA)
end

function WALK.aim(r, hitLocal)
	local sy, sz = 7.35 + 1.4, -2.6
	local dz = math.max(sz - hitLocal.Z, 1)
	local beta = math.atan2(sy - hitLocal.Y, dz)
	r.aimA = math.clamp(-beta + 0.15, -1.25, 0.25)
end

local KINDS = { mini = MINI, drill = DRILL, excavator = EXC, walker = WALK }

----------------------------------------------------------------------
-- Сборка робота
----------------------------------------------------------------------
local function buildTag(r, adornee)
	local def = r.def
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(170, 44)
	bb.StudsOffset = r.rig.tagOffset
	bb.MaxDistance = 75
	bb.LightInfluence = 0
	bb.Adornee = adornee
	bb.Parent = r.model
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0, 24)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = r.owner == player.UserId and C(255, 230, 140) or C(230, 230, 240)
	t.TextStrokeTransparency = 0.25
	t.Text = def.Icon .. " " .. def.Name .. (r.owner == player.UserId and "" or (" · " .. (r.src:GetAttribute("OwnerName") or "")))
	t.Parent = bb
	local back = Instance.new("Frame")
	back.Size = UDim2.new(0.7, 0, 0, 9)
	back.Position = UDim2.new(0.15, 0, 0, 29)
	back.BackgroundColor3 = C(20, 20, 26)
	back.BorderSizePixel = 0
	back.Parent = bb
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 4)
	cr.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = C(255, 200, 70)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local cr2 = cr:Clone()
	cr2.Parent = fill
	r.tagFill = fill
	-- эмоция
	local emote = Instance.new("TextLabel")
	emote.Size = UDim2.fromOffset(40, 40)
	emote.Position = UDim2.new(0.5, -20, 0, -40)
	emote.BackgroundTransparency = 1
	emote.Font = Enum.Font.FredokaOne
	emote.TextScaled = true
	emote.TextColor3 = C(255, 230, 90)
	emote.TextStrokeTransparency = 0.2
	emote.Text = ""
	emote.Parent = bb
	bb.ClipsDescendants = false
	r.emote = emote
end

local function addRobot(src)
	if not src:IsA("BasePart") then return end
	local tier = src:GetAttribute("Tier") or 1
	local def = Config.Robots[tier] or Config.Robots[1]
	local K = KINDS[def.Kind] or MINI
	local rig = K.build()
	local model, _, parts = MB.Build(rig.specs, true, "Robot_" .. def.Kind)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	local jointIndex = {}
	for idx, jd in ipairs(rig.joints) do jointIndex[jd[1]] = idx end
	local plist, offs, jnames = {}, {}, {}
	local pile, pileIdx
	for idx, e in ipairs(parts) do
		plist[idx] = e.part
		offs[idx] = rig.specs[idx].cf
		jnames[idx] = rig.specs[idx].j or rig.joints[1][1]
		if e.part.Name == "Pile" then pile, pileIdx = e.part, idx end
	end
	local r = {
		src = src, tier = tier, def = def, K = K, rig = rig, model = model,
		parts = plist, offs = offs, jnames = jnames, world = {}, pose = {},
		owner = src:GetAttribute("Owner") or 0,
		pos = src.CFrame.Position, yaw = 0, turn = 0, move = 0, gait = 0, dist = 0, dt = 0,
		lookYaw = 0, seed = math.random() * 100, blink = false, nextBlink = os.clock() + 2 + math.random() * 3,
		carry = 0, pile = pile, pileIdx = pileIdx,
	}
	local look = src.CFrame.LookVector
	r.yaw = math.atan2(-look.X, -look.Z)
	for _, p in ipairs(model:GetDescendants()) do
		if p.Name == "Beacon" then r.beacon = p end
		if p.Name == "Exhaust" then r.exhaust = p end
	end
	if r.exhaust then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(C(90, 90, 95))
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 2.2) })
		pe.Lifetime = NumberRange.new(1, 1.8)
		pe.Speed = NumberRange.new(2, 4)
		pe.SpreadAngle = Vector2.new(12, 12)
		pe.Acceleration = Vector3.new(0, 2, 0)
		pe.Rate = 2
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Parent = r.exhaust
		r.smoke = pe
	end
	model.Parent = vis
	local tagJ = rig.tag
	local adornee
	for idx, n in ipairs(jnames) do
		if n == tagJ then adornee = plist[idx] break end
	end
	buildTag(r, adornee or plist[1])
	r.jointIndex = jointIndex
	if rig.cleats then
		r.cleatMap = {}
		for _, c in ipairs(rig.cleats) do r.cleatMap[c.index] = c end
	end
	list[src] = r
	src:GetAttributeChangedSignal("Carry"):Connect(function()
		local v = src:GetAttribute("Carry") or 0
		if v > r.carry + 0.001 and r.lastHit and FX and FX.Near(r.lastHit, 140) then
			local hit = r.lastHit
			for k = 1, math.clamp(math.floor(1 + r.tier * 0.8), 2, 4) do
				task.delay(k * 0.05, function()
					FX.FlyTo(hit + Vector3.new(math.random() - 0.5, 0.5, math.random() - 0.5), function() return Robots.BinPos(r) end, r.color or C(130, 124, 114), 0.5 + r.tier * 0.15, false, nil, 0.35)
				end)
			end
		end
		r.carry = v
	end)
	-- появление
	if FX and FX.Near(r.pos, 200) then
		FX.Swirl(r.pos + Vector3.new(0, 2, 0), C(120, 240, 255))
		FX.Dust(r.pos, C(200, 190, 170), 8, 1.5)
	end
end

local function removeRobot(src)
	local r = list[src]
	if not r then return end
	list[src] = nil
	if FX and FX.Near(r.pos, 200) then FX.Dust(r.pos + Vector3.new(0, 1, 0), C(200, 190, 170), 10, 1.6) end
	r.model:Destroy()
end

function Robots.BinPos(r)
	local w = r.world[r.rig.bin]
	if not w then return r.pos + Vector3.new(0, 2, 0) end
	return (w * r.rig.binLocal).Position
end

----------------------------------------------------------------------
-- Кадр
----------------------------------------------------------------------
local moveParts, moveCFs = {}, {}

local function solve(r, rootCF)
	local W = r.world
	for _, jd in ipairs(r.rig.joints) do
		local parent = jd[2] and W[jd[2]] or rootCF
		local p = r.pose[jd[1]]
		W[jd[1]] = p and (parent * jd[3] * p) or (parent * jd[3])
	end
	-- куча камней в кузове
	if r.pileIdx then
		local k = math.clamp(r.carry, 0, 1)
		local py = r.rig.pileY
		local base = r.rig.specs[r.pileIdx].cf
		r.offs[r.pileIdx] = CF(base.X, lerp(py[1], py[2], k), base.Z)
		local want = k > 0.02 and 0 or 1
		if r.pile.Transparency ~= want then r.pile.Transparency = want end
	end
	local cleatMap = r.cleatMap
	for idx, part in ipairs(r.parts) do
		local jw = W[r.jnames[idx]] or rootCF
		local cf
		local c = cleatMap and cleatMap[idx]
		if c then
			local s = c.s + r.dist
			local a = trackPoint(s)
			local b = trackPoint(s + 0.05)
			local tz, ty = b.Z - a.Z, b.Y - a.Y
			cf = jw * CF(c.x, a.Y, a.Z) * rx(math.atan2(-ty, tz))
		else
			cf = jw * r.offs[idx]
		end
		table.insert(moveParts, part)
		table.insert(moveCFs, cf)
	end
end

local function angleDiff(a, b)
	local d = (b - a) % (math.pi * 2)
	if d > math.pi then d -= math.pi * 2 end
	return d
end

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local now = os.clock()
	local cam = camera.CFrame.Position
	table.clear(moveParts)
	table.clear(moveCFs)
	for src, r in pairs(list) do
		if not src.Parent then
			removeRobot(src)
		else
			local target = src.CFrame
			local tp = target.Position
			local far = (tp - cam).Magnitude > 320
			local prev = r.pos
			r.pos = prev:Lerp(tp, 1 - math.exp(-dt * 9))
			local moved = Vector3.new(r.pos.X - prev.X, 0, r.pos.Z - prev.Z).Magnitude
			r.dt = dt
			local speed = moved / dt
			local mvT = math.clamp(speed / (r.def.Speed * 0.6), 0, 1)
			r.move = lerp(r.move, mvT, 1 - math.exp(-dt * 8))
			r.dist += moved
			r.gait += moved / r.rig.stride * math.pi
			local look = target.LookVector
			local wantYaw = math.atan2(-look.X, -look.Z)
			local state = src:GetAttribute("State")
			local wantTurn = (r.rig.dumpTurn and r.dumpT0) and math.pi or 0
			r.turn = lerp(r.turn, wantTurn, 1 - math.exp(-dt * 6))
			r.yaw += angleDiff(r.yaw, wantYaw) * (1 - math.exp(-dt * 7))
			-- моргание и взгляд
			if now > r.nextBlink then
				r.blink = true
				if now > r.nextBlink + 0.12 then
					r.blink = false
					r.nextBlink = now + 2 + math.random() * 3.5
				end
			end
			if state == "idle" and math.random() < dt * 0.3 then r.lookTarget = (math.random() - 0.5) * 1.6 end
			if state ~= "idle" then r.lookTarget = 0 end
			r.lookYaw = lerp(r.lookYaw, r.lookTarget or 0, 1 - math.exp(-dt * 3))
			if r.beacon then
				local working = state == "dig" or state == "dump"
				r.beacon.Transparency = working and ((math.sin(now * 10) > 0) and 0 or 0.7) or 0.4
			end
			if r.smoke then r.smoke.Rate = (state == "walk" or r.digT0) and 10 or 2 end
			if r.tagFill then r.tagFill.Size = UDim2.fromScale(math.clamp(r.carry, 0, 1), 1) end
			if r.emote and r.emoteUntil and now > r.emoteUntil then
				r.emote.Text = ""
				r.emoteUntil = nil
			end
			if not far then
				local prevGait = r.lastGait or r.gait
				r.K.animate(r, now, r.pose)
				-- тяжёлые шаги шагохода
				if r.def.Kind == "walker" and r.move > 0.3 then
					if math.floor(prevGait / math.pi) ~= math.floor(r.gait / math.pi) then
						local d = (r.pos - cam).Magnitude
						if d < 160 then
							Sound.At("Step", r.pos, 0.55 + math.random() * 0.1, 1.2, 160)
							FX.Dust(r.pos + Vector3.new(math.random(-3, 3), 0.3, math.random(-3, 3)), C(150, 140, 125), 4, 1.6)
							local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
							if hrp and (hrp.Position - r.pos).Magnitude < 40 then FX.Shake(0.12) end
						end
					end
				end
				r.lastGait = r.gait
				local root = CF(r.pos) * ry(r.yaw + r.turn)
				solve(r, root)
			end
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

----------------------------------------------------------------------
-- События сервера
----------------------------------------------------------------------
local handlers = {}
handlers.swing = function(src, windup, hitPos)
	local r = list[src]
	if not r then return end
	r.digT0 = os.clock()
	r.digW = windup
	r.lastHit = hitPos
	local root = CF(r.pos) * ry(r.yaw)
	r.K.aim(r, root:PointToObjectSpace(hitPos))
	if FX.Near(hitPos, 120) and r.tier >= 2 then
		task.delay(windup * 0.6, function() Sound.At("Whoosh", hitPos, 0.7 - r.tier * 0.08, 0.5 + r.tier * 0.1) end)
	end
end
handlers.hit = function(src, hitPos, radius, color, stones, mat)
	local r = list[src]
	if r then
		r.lastHit = hitPos
		r.color = color
	end
	if not FX.Near(hitPos, 220) then return end
	local kind = r and r.def.Kind or "mini"
	FX.Dust(hitPos, color, math.floor(4 + radius * 1.6), math.max(radius / 3, 0.6))
	FX.Debris(hitPos, color, math.clamp(math.floor(2 + radius), 2, 10), math.clamp(radius * 0.22, 0.35, 2), math.clamp(radius / 5, 0.6, 1.6))
	if kind == "drill" then
		FX.Sparks(hitPos, C(255, 180, 70), 14, 14)
		Sound.Dig(hitPos, mat, { size = radius, scale = 0.8 })
	elseif kind == "mini" then
		FX.Sparks(hitPos, C(255, 230, 160), 4, 8)
		Sound.Dig(hitPos, mat, { size = radius, scale = 0.7 })
	elseif kind == "excavator" then
		FX.Ring(hitPos, radius * 1.3, color:Lerp(C(255, 255, 255), 0.4), 0.45, 0.3)
		Sound.Dig(hitPos, mat, { size = radius })
	else
		FX.Ring(hitPos, radius * 1.6, C(255, 200, 120), 0.5, 0.5)
		FX.Explosion(hitPos, radius * 0.6)
		Sound.Dig(hitPos, mat, { size = radius })
		Sound.At("Boom", hitPos, 1.1, 0.45, 220)
	end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp and (kind == "walker" or kind == "excavator") then
		local d = (hrp.Position - hitPos).Magnitude
		FX.Shake(math.clamp((kind == "walker" and 1.0 or 0.4) - d / 90, 0, 1))
	end
end
handlers.dump = function(src, hopperTop, color)
	local r = list[src]
	if not r then return end
	r.dumpT0 = os.clock()
	if not FX.Near(hopperTop, 160) then return end
	local delay = r.def.Kind == "excavator" and 0.55 or 0.45
	task.delay(delay, function()
		local from = Robots.BinPos(r)
		local n = 3 + r.tier * 2
		for k = 1, n do
			task.delay(k * 0.04, function()
				FX.FlyTo(from + Vector3.new(math.random() - 0.5, math.random() * 0.5, math.random() - 0.5), function() return hopperTop end, color or C(130, 124, 114), 0.6 + r.tier * 0.2, false, nil, 0.4)
			end)
		end
		Sound.At("Sell", hopperTop, 0.7, 0.5, 90)
		task.delay(0.45, function() FX.Dust(hopperTop, color or C(150, 140, 125), 6, 1.2) end)
	end)
end
handlers.happy = function(src)
	local r = list[src]
	if not r then return end
	r.happyT0 = os.clock()
	if r.emote then
		r.emote.Text = ({ "!", "♪", "★", "♥" })[math.random(4)]
		r.emoteUntil = os.clock() + 1.4
	end
	if FX.Near(r.pos, 140) then
		FX.Sparks(r.pos + Vector3.new(0, 3, 0), C(255, 230, 120), 16, 10)
		Sound.At("Crystal", r.pos, 1.6, 0.5)
	end
end

function Robots.Init(deps, remote)
	FX, Sound = deps.FX, deps.Sound
	local folder = workspace:WaitForChild("Robots")
	folder.ChildAdded:Connect(addRobot)
	folder.ChildRemoved:Connect(removeRobot)
	for _, src in ipairs(folder:GetChildren()) do addRobot(src) end
	remote.OnClientEvent:Connect(function(kind, ...)
		local h = handlers[kind]
		if h then
			local ok, err = pcall(h, ...)
			if not ok then warn("[Robots]", kind, err) end
		end
	end)
end

function Robots.Count() local n = 0 for _ in pairs(list) do n += 1 end return n end

return Robots
