-- Сборка place-файла: lune run tools/build.luau
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local Instance = roblox.Instance
local Vector3, CFrame, Color3, Enum = roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum

local game = Instance.new("DataModel")
local workspace = game:GetService("Workspace")
local lighting = game:GetService("Lighting")
local rs = game:GetService("ReplicatedStorage")
local sss = game:GetService("ServerScriptService")
local starterPlayer = game:GetService("StarterPlayer")

local function part(class, props, parent)
	local p = Instance.new(class)
	for k, v in props do p[k] = v end
	p.Parent = parent
	return p
end

-- Lighting: Future + атмосфера + пост-обработка
lighting.Technology = Enum.Technology.Future
lighting.ClockTime = 14.5
lighting.GeographicLatitude = 35
lighting.Brightness = 3
lighting.Ambient = Color3.fromRGB(70, 70, 85)
lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 140)
lighting.EnvironmentDiffuseScale = 1
lighting.EnvironmentSpecularScale = 1
lighting.GlobalShadows = true
lighting.ShadowSoftness = 0.25
lighting.ExposureCompensation = 0.1

part("Atmosphere", { Density = 0.32, Offset = 0.25, Color = Color3.fromRGB(199, 210, 225), Decay = Color3.fromRGB(106, 112, 125), Glare = 0.4, Haze = 1.6 }, lighting)
part("Sky", { SunAngularSize = 14, MoonAngularSize = 9, StarCount = 3000 }, lighting)
part("BloomEffect", { Intensity = 0.6, Size = 28, Threshold = 1.6 }, lighting)
part("SunRaysEffect", { Intensity = 0.12, Spread = 0.6 }, lighting)
part("ColorCorrectionEffect", { Brightness = 0.02, Contrast = 0.12, Saturation = 0.15, TintColor = Color3.fromRGB(255, 248, 240) }, lighting)
part("DepthOfFieldEffect", { Enabled = false, FarIntensity = 0.15, FocusDistance = 60, InFocusRadius = 80, NearIntensity = 0 }, lighting)

-- Мир
part("Part", {
	Name = "Ground", Anchored = true, Size = Vector3.new(800, 4, 800), CFrame = CFrame.new(0, -2, 0),
	Material = Enum.Material.Grass, Color = Color3.fromRGB(92, 134, 60),
	TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
}, workspace)

part("Part", {
	Name = "DropZone", Anchored = true, Size = Vector3.new(24, 1, 24), CFrame = CFrame.new(0, 0.5, 140),
	Material = Enum.Material.DiamondPlate, Color = Color3.fromRGB(255, 190, 60),
	TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
}, workspace)
-- неоновая окантовка переработчика
for i, off in { Vector3.new(12.5, 0, 0), Vector3.new(-12.5, 0, 0), Vector3.new(0, 0, 12.5), Vector3.new(0, 0, -12.5) } do
	local horizontal = i > 2
	part("Part", {
		Name = "ZoneRim", Anchored = true, CanCollide = false,
		Size = horizontal and Vector3.new(26, 1.4, 1) or Vector3.new(1, 1.4, 26),
		CFrame = CFrame.new(Vector3.new(0, 0.7, 140) + off),
		Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 160, 40),
	}, workspace)
end
-- воронка-дробилка позади зоны
part("Part", { Name = "Crusher", Anchored = true, Size = Vector3.new(16, 14, 8), CFrame = CFrame.new(0, 7, 158), Material = Enum.Material.CorrodedMetal, Color = Color3.fromRGB(120, 110, 100) }, workspace)
part("Part", { Name = "CrusherStripe", Anchored = true, Size = Vector3.new(16.2, 2, 8.2), CFrame = CFrame.new(0, 11, 158), Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(240, 190, 20) }, workspace)

part("SpawnLocation", {
	Name = "Spawn", Anchored = true, Size = Vector3.new(12, 1, 12), CFrame = CFrame.new(0, 0.5, 115),
	Material = Enum.Material.Slate, Color = Color3.fromRGB(90, 90, 100), Duration = 0, Neutral = true,
	TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
}, workspace)

-- Скрипты
local function src(path) return fs.readFile(path) end
part("ModuleScript", { Name = "GameConfig", Source = src("src/ReplicatedStorage/GameConfig.lua") }, rs)
part("Script", { Name = "MountainServer", Source = src("src/ServerScriptService/MountainServer.server.lua") }, sss)
local sps = starterPlayer:FindFirstChildOfClass("StarterPlayerScripts") or Instance.new("StarterPlayerScripts")
sps.Parent = starterPlayer
part("LocalScript", { Name = "MountainClient", Source = src("src/StarterPlayerScripts/MountainClient.client.lua") }, sps)

starterPlayer.CharacterWalkSpeed = 16

fs.writeFile("MoveTheMountain.rbxl", roblox.serializePlace(game))
fs.writeFile("MoveTheMountain.rbxlx", roblox.serializePlace(game, true))
print("OK: MoveTheMountain.rbxl / .rbxlx")
