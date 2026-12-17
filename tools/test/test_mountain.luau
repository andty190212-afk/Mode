-- Генерация 3 гор, копание всеми тирами, стройка, обрушение, события.
-- Запуск из корня репозитория: lune run tools/test/test_mountain.luau src
local process = require("@lune/process")
local H = require("./harness")
local MAP = H.MAP
local Config = H.load(MAP.GameConfig)
local World = H.load(MAP.World)
local t0 = os.clock()
World.Build()
World.ApplyBiome(Config.BiomeFor(1))
print(("World built in %.2fs, voxels=%d, world children=%d"):format(os.clock() - t0, H.count(), #H.ws.World:GetChildren()))
local Mountain = H.load(MAP.Mountain)
for n = 1, 3 do
	t0 = os.clock()
	Mountain.Generate(function(t) end)
	local ores = H.ws.Ores:GetChildren()
	local arts, kinds = 0, {}
	for _, m in ores do
		if m:GetAttribute("Artifact") then arts += 1 else kinds[m:GetAttribute("Ore")] = (kinds[m:GetAttribute("Ore")] or 0) + 1 end
	end
	local ks = {}
	for k, v in kinds do table.insert(ks, k .. "=" .. v) end
	print(("Mountain #%d %s: R=%d H=%.0f totalVox=%.0f ores=%d arts=%d props=%d heartHP=%d gen %.2fs"):format(
		n, Mountain.Biome.Name, Mountain.R, Mountain.H, Mountain.TotalVoxels, #ores, arts, #H.ws.MountainProps:GetChildren(), Mountain.HeartMaxHP, os.clock() - t0))
	print("   ", table.concat(ks, " "))
	-- materials histogram
	local hist = {}
	for _, v in H.V do hist[v[1].Name] = (hist[v[1].Name] or 0) + 1 end
	local hs = {}
	for k, v in hist do table.insert(hs, k .. "=" .. v) end
	print("    mats:", table.concat(hs, " "))
	-- dig tests: hands on surface point
	local top = Mountain.HeightFn(10, 10)
	local p = Vector3 and nil
	local roblox = require("@lune/roblox")
	local pos = roblox.Vector3.new(10, top, 10)
	for _, tier in { 1, 4, 6, 8, 11 } do
		local tool = Config.Tools[tier]
		local stones, value, mat = Mountain.Dig(pos, tool.DigRadius, tool.Power)
		print(("    dig tier %d (%s): stones=%.2f value=%.2f mat=%s"):format(tier, tool.Name, stones, value, tostring(mat)))
	end
	local before = H.count()
	for i = 1, 3 do assert(Mountain.SpawnWeakPoint(), "weak point failed") end
	print("    weak points:", #H.ws.WeakPoints:GetChildren())
	local nodes = Mountain.NodesInRadius(Mountain.HeartPos, 60)
	print("    nodes near heart:", #nodes)
	Mountain.Delivered = Mountain.TotalVoxels * Config.Mountain.StonesPerVoxel * 0.3
	Mountain.UpdateSite(true)
	print(("    site at 30%%: voxels %d -> %d, progress %.2f"):format(before, H.count(), Mountain.MoveProgress()))
	Mountain.FinishSite()
	Mountain.Collapse(function() end)
	Mountain.ClearSite(3)
	print("    after collapse+clear voxels:", H.count(), "ores:", #H.ws.Ores:GetChildren())
end
-- Loot
local Loot = H.load(MAP.Loot)
Loot.Init({ States = {}, AddToBag = function() return 0 end, Space = function() return 0 end }, { FireAllClients = function() end }, { FireAllClients = function() end })
local roblox = require("@lune/roblox")
print("loot spawn:", Loot.Spawn(roblox.Vector3.new(0, 10, 0), roblox.Vector3.new(1, 0, 0), 20, 40, "Rock"), #H.ws.Loot:GetChildren())
print("loot gem:", Loot.Spawn(roblox.Vector3.new(0, 10, 0), roblox.Vector3.zero, 1, 500, nil, { gem = "Алмаз", color = roblox.Color3.new(1, 1, 1), material = roblox.Enum.Material.Glass, pieces = 1, size = 1 }))
-- Events
local Events = H.load(MAP.Events)
Mountain.Generate()
Events.Init({ Mountain = Mountain, Loot = Loot, FX = { FireAllClients = function() end }, announce = function(t) print("    ANNOUNCE", t) end, placeOre = Mountain.PlaceOre })
for i = 1, 12 do Events.RunRandom() end
print("ores after events:", #H.ws.Ores:GetChildren(), "loot:", #H.ws.Loot:GetChildren())
print("ALL OK")
process.exit(0)
