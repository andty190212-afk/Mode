-- Anim: процедурные анимации рук поверх стандартной анимации (через C0 плечевых моторов).
-- Работает и для R15, и для R6, и для чужих персонажей (визуал у каждого клиента свой).
local RunService = game:GetService("RunService")

local Anim = {}
local rigs = {}   -- [character] = rig
local active = {} -- [character] = { style, t0, dur, aim }

local function ease(u) return u * u * (3 - 2 * u) end

-- ключевые кадры: { время 0..1, правая рука, левая рука, наклон корпуса, поворот корпуса }
-- руки: радианы подъёма вперёд (1.57 = горизонтально); корпус (только R15): + наклон вперёд, + поворот влево
local STYLES = {
	punch     = { dur = 0.26, keys = { { 0, 0, 0, 0, 0 }, { 0.35, 1.6, 0.2, 0.08, 0.32 }, { 0.55, 1.35, 0.1, 0.05, 0.22 }, { 1, 0, 0, 0, 0 } }, alt = true },
	chop      = { dur = 0.40, keys = { { 0, 0, 0, 0, 0 }, { 0.32, 2.8, 0.5, -0.16, 0.08 }, { 0.5, 0.65, 0.2, 0.32, -0.05 }, { 0.62, 0.8, 0.2, 0.26, 0 }, { 1, 0, 0, 0, 0 } } },
	rapid     = { dur = 0.13, keys = { { 0, 0.7, 0.7, 0.14, 0 }, { 0.5, 0.55, 0.55, 0.18, 0 }, { 1, 0.7, 0.7, 0.14, 0 } }, jitter = 0.08 },
	slam      = { dur = 0.50, keys = { { 0, 0, 0, 0, 0 }, { 0.38, 2.9, 2.9, -0.22, 0 }, { 0.55, 0.8, 0.8, 0.42, 0 }, { 0.7, 0.95, 0.95, 0.34, 0 }, { 1, 0, 0, 0, 0 } } },
	throw     = { dur = 0.55, keys = { { 0, 0, 0, 0, 0 }, { 0.42, 3.5, 0.6, -0.2, -0.3 }, { 0.6, 1.5, 0.3, 0.26, 0.25 }, { 1, 0, 0, 0, 0 } } },
	beam      = { dur = 0.30, keys = { { 0, "aim", 0.3, 0.04, 0.1 }, { 0.2, "aim+", 0.3, -0.04, 0.12 }, { 1, "aim", 0.3, 0.04, 0.1 } }, hold = true },
	gravity   = { dur = 0.45, keys = { { 0, "aim", "aim", 0.05, 0 }, { 0.25, "aim+", "aim+", -0.08, 0 }, { 1, "aim", "aim", 0.05, 0 } }, hold = true },
	blackhole = { dur = 1.10, keys = { { 0, 0, 0, 0, 0 }, { 0.3, 3.0, 3.0, -0.18, 0 }, { 0.8, 2.8, 2.8, -0.12, 0 }, { 1, 0, 0, 0, 0 } } },
}
Anim.Styles = STYLES

local function getRig(char)
	local r = rigs[char]
	if r and r.R and r.R.Parent then return r end
	local R15R = char:FindFirstChild("RightUpperArm") and char.RightUpperArm:FindFirstChild("RightShoulder")
	local R15L = char:FindFirstChild("LeftUpperArm") and char.LeftUpperArm:FindFirstChild("LeftShoulder")
	local torso = char:FindFirstChild("Torso")
	local R6R = torso and torso:FindFirstChild("Right Shoulder")
	local R6L = torso and torso:FindFirstChild("Left Shoulder")
	if R15R and R15L then
		r = { R = R15R, L = R15L, RB = R15R.C0, LB = R15L.C0, r15 = true }
		local waist = char:FindFirstChild("UpperTorso") and char.UpperTorso:FindFirstChild("Waist")
		if waist and waist:IsA("Motor6D") then r.W, r.WB = waist, waist.C0 end
	elseif R6R and R6L then
		r = { R = R6R, L = R6L, RB = R6R.C0, LB = R6L.C0, r15 = false }
	else
		return nil
	end
	rigs[char] = r
	char.AncestryChanged:Connect(function(_, parent)
		if not parent then rigs[char] = nil active[char] = nil end
	end)
	return r
end

local function apply(r, aR, aL, lean, twist)
	if r.r15 then
		r.R.C0 = r.RB * CFrame.Angles(aR, 0, 0)
		r.L.C0 = r.LB * CFrame.Angles(aL, 0, 0)
		if r.W then r.W.C0 = r.WB * CFrame.Angles(-(lean or 0), twist or 0, 0) end
	else
		r.R.C0 = r.RB * CFrame.Angles(0, 0, aR)
		r.L.C0 = r.LB * CFrame.Angles(0, 0, -aL)
	end
end

local function resolve(v, aim)
	if v == "aim" then return aim end
	if v == "aim+" then return aim + 0.18 end
	return v
end

-- aim: угол руки для прицела (1.57 = прямо вперёд)
function Anim.Play(char, styleName, aim)
	if not char then return end
	local st = STYLES[styleName]
	if not st or not getRig(char) then return end
	local a = active[char]
	local flip = false
	if st.alt and a and a.style == styleName then flip = not a.flip end
	active[char] = { style = styleName, t0 = os.clock(), dur = st.dur, aim = aim or 1.57, flip = flip, hold = st.hold and 0.35 or 0 }
end

-- держать прицельную позу (лазер, грави-пушка), пока игрок зажимает кнопку
function Anim.Hold(char, aim)
	local a = active[char]
	if a and STYLES[a.style].hold then
		a.aim = aim
		a.hold = 0.35
	end
end

RunService.RenderStepped:Connect(function(dt)
	for char, a in pairs(active) do
		local r = getRig(char)
		if not r then
			active[char] = nil
		else
			local st = STYLES[a.style]
			local u = (os.clock() - a.t0) / a.dur
			if u >= 1 and st.hold and a.hold > 0 then
				a.hold -= dt
				u = 0.99
			end
			if u >= 1 then
				apply(r, 0, 0, 0, 0)
				active[char] = nil
			else
				local keys = st.keys
				local aR, aL, lean, twist = 0, 0, 0, 0
				for i = 1, #keys - 1 do
					local k0, k1 = keys[i], keys[i + 1]
					if u >= k0[1] and u <= k1[1] then
						local e = ease((u - k0[1]) / math.max(k1[1] - k0[1], 1e-3))
						aR = resolve(k0[2], a.aim) + (resolve(k1[2], a.aim) - resolve(k0[2], a.aim)) * e
						aL = resolve(k0[3], a.aim) + (resolve(k1[3], a.aim) - resolve(k0[3], a.aim)) * e
						lean = (k0[4] or 0) + ((k1[4] or 0) - (k0[4] or 0)) * e
						twist = (k0[5] or 0) + ((k1[5] or 0) - (k0[5] or 0)) * e
						break
					end
				end
				if st.jitter then
					aR += (math.random() - 0.5) * st.jitter
					aL += (math.random() - 0.5) * st.jitter
				end
				if a.flip then aR, aL, twist = aL, aR, -twist end
				apply(r, aR, aL, lean, twist)
			end
		end
	end
end)

return Anim
