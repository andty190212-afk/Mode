-- Сборка place-файла из src/: lune run tools/build.luau  (запускать из корня репозитория)
-- Мир (рельеф, гора, переработчик, стройка) генерируется сервером при старте — в файле только
-- освещение, точка спавна и скрипты.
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

local function make(class, props, parent)
	local p = Instance.new(class)
	for k, v in props do p[k] = v end
	p.Parent = parent
	return p
end

local function try(f)
	local ok, err = pcall(f)
	if not ok then print("  (пропущено) " .. tostring(err)) end
end

----------------------------------------------------------------------
-- Освещение: Future + атмосфера + пост-обработка
----------------------------------------------------------------------
lighting.Technology = Enum.Technology.Future
lighting.ClockTime = 14.5
lighting.GeographicLatitude = 35
lighting.Brightness = 3
lighting.Ambient = Color3.fromRGB(70, 70, 85)
lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 140)
lighting.EnvironmentDiffuseScale = 1
lighting.EnvironmentSpecularScale = 1
lighting.GlobalShadows = true
lighting.ShadowSoftness = 0.2
lighting.ExposureCompensation = 0.1

make("Atmosphere", { Density = 0.3, Offset = 0.25, Color = Color3.fromRGB(199, 212, 228), Decay = Color3.fromRGB(106, 118, 132), Glare = 0.45, Haze = 1.6 }, lighting)
make("Sky", { SunAngularSize = 14, MoonAngularSize = 9, StarCount = 3000, CelestialBodiesShown = true }, lighting)
make("BloomEffect", { Intensity = 0.55, Size = 30, Threshold = 1.5 }, lighting)
make("SunRaysEffect", { Intensity = 0.11, Spread = 0.55 }, lighting)
make("ColorCorrectionEffect", { Brightness = 0.02, Contrast = 0.12, Saturation = 0.15, TintColor = Color3.fromRGB(255, 248, 240) }, lighting)
make("DepthOfFieldEffect", { Enabled = false, FarIntensity = 0.12, FocusDistance = 80, InFocusRadius = 120, NearIntensity = 0 }, lighting)

----------------------------------------------------------------------
-- Workspace: рельеф (трава-декорации), спавн
----------------------------------------------------------------------
try(function() workspace.StreamingEnabled = false end)
local terrain = make("Terrain", { Name = "Terrain" }, workspace)
try(function() terrain.Decoration = true end)
try(function() terrain.WaterColor = Color3.fromRGB(40, 110, 130) end)
try(function() terrain.WaterReflectance = 0.6 end)
try(function() terrain.WaterTransparency = 0.7 end)
try(function() terrain.WaterWaveSize = 0.12 end)

-- Config.Mountain.SpawnPos = (38, 0, 150)
make("SpawnLocation", {
	Name = "Spawn", Anchored = true, Size = Vector3.new(14, 1, 14), CFrame = CFrame.new(38, 0.5, 150),
	Material = Enum.Material.Slate, Color = Color3.fromRGB(96, 96, 106), Duration = 0, Neutral = true,
	TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
}, workspace)

----------------------------------------------------------------------
-- Скрипты
----------------------------------------------------------------------
local function src(path) return fs.readFile("src/" .. path) end
local function module(name, path, parent) return make("ModuleScript", { Name = name, Source = src(path) }, parent) end

module("GameConfig", "ReplicatedStorage/GameConfig.lua", rs)
module("ModelBuilder", "ReplicatedStorage/ModelBuilder.lua", rs)
local client = make("Folder", { Name = "Client" }, rs)
for _, n in { "Sound", "FX", "Anim", "Companions", "Ambient", "UI", "Belts", "Build", "Robots", "Detector", "AdminPanel", "Content" } do
	module(n, "ReplicatedStorage/Client/" .. n .. ".lua", client)
end

local mods = make("Folder", { Name = "Modules" }, sss)
for _, n in { "PlayerData", "Mountain", "Loot", "World", "Events", "Conveyor", "Robots", "Pebbles", "Monetization", "Admin", "Quests", "Chests" } do
	module(n, "ServerScriptService/Modules/" .. n .. ".lua", mods)
end
make("Script", { Name = "Main", Source = src("ServerScriptService/Main.server.lua") }, sss)

local sps = starterPlayer:FindFirstChildOfClass("StarterPlayerScripts") or Instance.new("StarterPlayerScripts")
sps.Parent = starterPlayer
make("LocalScript", { Name = "Client", Source = src("StarterPlayerScripts/Client.client.lua") }, sps)

starterPlayer.CharacterWalkSpeed = 16
try(function() starterPlayer.CameraMaxZoomDistance = 220 end)

fs.writeFile("MoveTheMountain.rbxl", roblox.serializePlace(game))
fs.writeFile("MoveTheMountain.rbxlx", roblox.serializePlace(game, true))
print("OK: MoveTheMountain.rbxl / .rbxlx")
