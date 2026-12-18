-- Sound: 2D и 3D звуки с вариацией высоты тона.
-- Все звуки идут через группу «SFX» с компрессором: много ударов подряд не складываются в грохот.
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Sound = {}
local VOL = { Hit = 0.3, Break = 0.4, Collect = 0.25, Sell = 0.6, Click = 0.5, Whoosh = 0.5, Crystal = 0.4, Boom = 0.6, Rumble = 0.7, Dig = 0.5 }

-- общая группа: громкость эффектов + компрессор, который гасит пики
local sfx = Instance.new("SoundGroup")
sfx.Name = "SFX"
sfx.Volume = 0.85
sfx.Parent = SoundService
local comp = Instance.new("CompressorSoundEffect")
comp.Threshold = -20
comp.Ratio = 4
comp.Attack = 0.005
comp.Release = 0.18
comp.GainMakeup = 2
comp.Parent = sfx
Sound.Group = sfx

local function make(id, volume, pitch, parent)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.SoundGroup = sfx
	s.Parent = parent
	return s
end

function Sound.Play(name, pitch, volume)
	local id = Config.Sounds[name]
	if not id or id == "" then return end
	local s = make(id, (volume or 1) * (VOL[name] or 0.5), pitch or (0.92 + math.random() * 0.16), SoundService)
	s:Play()
	Debris:AddItem(s, 4)
end

local function at(pos, range)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	Debris:AddItem(a, 5)
	return a, range or 160
end

function Sound.At(name, pos, pitch, volume, range)
	local id = Config.Sounds[name]
	if not id or id == "" then return end
	local a, r = at(pos, range)
	local s = make(id, (volume or 1) * (VOL[name] or 0.5), pitch or (0.9 + math.random() * 0.2), a)
	s.RollOffMaxDistance = r
	s.RollOffMinDistance = 8
	s:Play()
end

----------------------------------------------------------------------
-- Копание: мягкий «хруст земли» вместо металлического удара.
-- Два слоя одного глухого звука приземления: низкий «тумп» (ком земли) и короткий высокий «шорох» (осыпь),
-- оба приглушены эквалайзером (срезаны верха). Высота тона зависит от твёрдости породы.
-- Свой звук из Creator Store можно вписать в Config.Sounds.Dig — тогда играет он.
----------------------------------------------------------------------
local lastMine, lastOther = 0, 0

local function muffle(s, high, mid, low)
	local eq = Instance.new("EqualizerSoundEffect")
	eq.HighGain = high
	eq.MidGain = mid
	eq.LowGain = low
	eq.Parent = s
end

-- opts: mine (свой удар), size (радиус воронки), scale (множитель громкости)
function Sound.Dig(pos, matName, opts)
	opts = opts or {}
	local now = os.clock()
	-- не чаще ~13 раз в секунду для своих и ~8 для чужих: у отбойника не будет «пулемёта»
	if opts.mine then
		if now - lastMine < 0.075 then return end
		lastMine = now
	else
		if now - lastOther < 0.12 then return end
		lastOther = now
	end
	local mat = matName and Config.Materials[matName]
	local hard = mat and mat.Hardness or 1.2
	local size = opts.size or 3
	local vol = (opts.mine and 1 or 0.55) * (opts.scale or 1) * VOL.Dig
	-- большие воронки ниже и чуть громче, но не оглушают
	local big = math.clamp((size - 3) / 12, 0, 1)
	local a, r = at(pos, 90 + size * 6)

	local custom = Config.Sounds.Dig
	if custom and custom ~= "" then
		local s = make(custom, vol * (0.8 + big * 0.4), (0.92 + math.random() * 0.16) * (1 - big * 0.25), a)
		s.RollOffMaxDistance, s.RollOffMinDistance = r, 10
		s:Play()
		return
	end

	local base = Config.Sounds.Break
	-- 1) «тумп»: мягкая порода — глубже, твёрдая — суше и выше
	local pitch = math.clamp(0.52 + hard * 0.1, 0.55, 0.95) * (1 - big * 0.2) * (0.94 + math.random() * 0.12)
	local thud = make(base, vol * (0.75 + big * 0.35), pitch, a)
	thud.RollOffMaxDistance, thud.RollOffMinDistance = r, 10
	muffle(thud, -16, -3, 2)
	thud:Play()
	-- 2) «шорох» осыпающихся камешков: короткий, тихий, чуть позже удара
	local crumble = make(base, vol * 0.32, math.clamp(1.35 + hard * 0.12, 1.4, 1.9) * (0.92 + math.random() * 0.16), a)
	crumble.RollOffMaxDistance, crumble.RollOffMinDistance = r * 0.7, 6
	muffle(crumble, -9, 0, -12)
	task.delay(0.03 + math.random() * 0.03, function()
		if crumble.Parent then crumble:Play() end
	end)
	-- 3) по очень твёрдой породе — едва слышный каменный «тик»
	if hard >= 2.5 then
		local tick = make(Config.Sounds.Hit, vol * 0.12, 2.3 + math.random() * 0.3, a)
		tick.RollOffMaxDistance, tick.RollOffMinDistance = r * 0.6, 6
		muffle(tick, -10, -4, -10)
		tick:Play()
	end
end

return Sound
