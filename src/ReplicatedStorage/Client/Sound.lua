-- Sound: 2D и 3D звуки с вариацией высоты тона
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Sound = {}
local VOL = { Hit = 0.45, Break = 0.5, Collect = 0.25, Sell = 0.6, Click = 0.5, Whoosh = 0.5, Crystal = 0.45, Boom = 0.7, Rumble = 0.8 }

local holder = Instance.new("Part")
holder.Anchored = true
holder.CanCollide = false
holder.CanQuery = false
holder.CanTouch = false
holder.Transparency = 1
holder.Size = Vector3.one
holder.Name = "SoundHolder"
holder.Parent = workspace

function Sound.Play(name, pitch, volume)
	local id = Config.Sounds[name]
	if not id then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (volume or 1) * (VOL[name] or 0.5)
	s.PlaybackSpeed = pitch or (0.92 + math.random() * 0.16)
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 4)
end

function Sound.At(name, pos, pitch, volume, range)
	local id = Config.Sounds[name]
	if not id then return end
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (volume or 1) * (VOL[name] or 0.5)
	s.PlaybackSpeed = pitch or (0.9 + math.random() * 0.2)
	s.RollOffMaxDistance = range or 160
	s.RollOffMinDistance = 8
	s.Parent = a
	s:Play()
	Debris:AddItem(a, 5)
end

return Sound
