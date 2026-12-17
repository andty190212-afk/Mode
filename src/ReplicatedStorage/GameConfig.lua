-- GameConfig: весь баланс и контент игры «Перетащи гору». Меняй цифры здесь.
local M = Enum.Material
local C = Color3.fromRGB
local Config = {}

----------------------------------------------------------------------
-- ИНСТРУМЕНТЫ
-- DigRadius  — радиус воронки (studs) | Power — сколько «вычерпывает» за удар (0..2)
-- NodeDamage — урон по рудам/Сердцу   | Cooldown, Range
-- Style      — анимация и эффект: punch / chop / rapid / slam / throw / beam / gravity / blackhole
-- Delay      — задержка удара (бросок динамита, схлопывание чёрной дыры)
-- Direct     — камни сразу летят в рюкзак (без подбора)
----------------------------------------------------------------------
Config.Tools = {
	{ Name = "Голые руки",            Price = 0,         DigRadius = 2.0, Power = 0.35, NodeDamage = 1,    Cooldown = 0.42, Range = 11,  Style = "punch",     Shake = 0.04,
		Desc = "Каждый великий переезд начинается с одного камешка." },
	{ Name = "Чайная ложка",          Price = 60,        DigRadius = 2.3, Power = 0.50, NodeDamage = 2,    Cooldown = 0.38, Range = 11,  Style = "chop",      Shake = 0.05,
		Desc = "Звенит, как в кафе. Гора пока не впечатлена." },
	{ Name = "Лопата",                Price = 350,       DigRadius = 2.8, Power = 0.65, NodeDamage = 4,    Cooldown = 0.40, Range = 12,  Style = "chop",      Shake = 0.07,
		Desc = "Классика. Копает честно." },
	{ Name = "Кирка",                 Price = 1800,      DigRadius = 3.0, Power = 1.00, NodeDamage = 9,    Cooldown = 0.38, Range = 13,  Style = "chop",      Shake = 0.10,
		Desc = "Высекает искры из гранита. Руды её любят." },
	{ Name = "Отбойный молоток",      Price = 9000,      DigRadius = 3.2, Power = 0.75, NodeDamage = 7,    Cooldown = 0.13, Range = 13,  Style = "rapid",     Shake = 0.10,
		Desc = "ТРТРТРТРТРТ. Соседи недовольны." },
	{ Name = "Мини-экскаватор",       Price = 50000,     DigRadius = 5.0, Power = 1.00, NodeDamage = 22,   Cooldown = 0.42, Range = 18,  Style = "slam",      Shake = 0.25,
		Desc = "Да, ты держишь экскаватор в руке. Не задавай вопросов." },
	{ Name = "Бульдозер",             Price = 280000,    DigRadius = 7.0, Power = 1.00, NodeDamage = 45,   Cooldown = 0.48, Range = 20,  Style = "slam",      Shake = 0.35,
		Desc = "Сносит склон за раз. Карманный." },
	{ Name = "Ящик динамита",         Price = 1600000,   DigRadius = 10,  Power = 1.20, NodeDamage = 130,  Cooldown = 0.90, Range = 45,  Style = "throw",     Shake = 0.80, Delay = 0.55,
		Desc = "Бросай. Отходи. Наслаждайся." },
	{ Name = "Горный лазер",          Price = 10000000,  DigRadius = 5.5, Power = 1.60, NodeDamage = 160,  Cooldown = 0.12, Range = 75,  Style = "beam",      Shake = 0.12,
		Desc = "Режет гору как масло. Не смотри в луч." },
	{ Name = "Грави-пушка",           Price = 70000000,  DigRadius = 13,  Power = 1.30, NodeDamage = 450,  Cooldown = 0.70, Range = 85,  Style = "gravity",   Shake = 0.60, Direct = true,
		Desc = "Камни сами летят к тебе. Физика в отпуске." },
	{ Name = "Карманная чёрная дыра", Price = 600000000, DigRadius = 21,  Power = 2.00, NodeDamage = 2500, Cooldown = 1.20, Range = 130, Style = "blackhole", Shake = 1.30, Delay = 0.9, Direct = true,
		Desc = "Гора? Какая гора?" },
}

----------------------------------------------------------------------
-- ВМЕСТИМОСТЬ: 1–3 носятся на спине, 4+ едут/летят за игроком
----------------------------------------------------------------------
Config.Bags = {
	{ Name = "Карманы",              Price = 0,         Capacity = 12,      Kind = "pack",   Size = Vector3.new(1.3, 1.4, 0.6), Color = C(70, 95, 150) },
	{ Name = "Холщовый мешок",       Price = 120,       Capacity = 45,      Kind = "pack",   Size = Vector3.new(1.7, 2.0, 0.9), Color = C(175, 145, 95) },
	{ Name = "Туристический рюкзак", Price = 800,       Capacity = 160,     Kind = "pack",   Size = Vector3.new(2.0, 2.5, 1.1), Color = C(205, 75, 55) },
	{ Name = "Садовая тачка",        Price = 4500,      Capacity = 650,     Kind = "barrow" },
	{ Name = "Вагонетка",            Price = 28000,     Capacity = 2600,    Kind = "minecart" },
	{ Name = "Самосвал",             Price = 170000,    Capacity = 13000,   Kind = "truck" },
	{ Name = "Карьерный гигант",     Price = 1300000,   Capacity = 75000,   Kind = "megatruck" },
	{ Name = "Грузовой дирижабль",   Price = 11000000,  Capacity = 520000,  Kind = "airship" },
	{ Name = "Карманное измерение",  Price = 100000000, Capacity = 4500000, Kind = "portal" },
}

-- Магнит: радиус автоподбора камней вокруг игрока
Config.Magnet = {
	{ Radius = 7,  Price = 0 },
	{ Radius = 10, Price = 250 },
	{ Radius = 13, Price = 1800 },
	{ Radius = 17, Price = 10000 },
	{ Radius = 22, Price = 60000 },
	{ Radius = 28, Price = 350000 },
	{ Radius = 36, Price = 2500000 },
	{ Radius = 46, Price = 18000000 },
}

-- Скорость (ботинки)
Config.Speed = { Base = 16, PerLevel = 2, MaxLevel = 20, BasePrice = 90, Growth = 1.75, FullBagSlowdown = 0.15 }

-- Помощники: летают за камнями и приносят их тебе
Config.Helpers = {
	{ Name = "Гном Гоша",       Kind = "gnome",  Price = 600,      Carry = 2,  Interval = 1.6, Range = 26,  Color = C(220, 60, 60) },
	{ Name = "Крот-трудяга",    Kind = "mole",   Price = 6000,     Carry = 4,  Interval = 1.3, Range = 34,  Color = C(95, 75, 65) },
	{ Name = "Бобр-прораб",     Kind = "beaver", Price = 45000,    Carry = 8,  Interval = 1.1, Range = 44,  Color = C(150, 95, 50) },
	{ Name = "Робо-голем",      Kind = "robot",  Price = 380000,   Carry = 15, Interval = 0.9, Range = 60,  Color = C(150, 165, 180) },
	{ Name = "Дракон-самосвал", Kind = "dragon", Price = 4500000,  Carry = 30, Interval = 0.8, Range = 80,  Color = C(60, 190, 90) },
	{ Name = "НЛО-пылесос",     Kind = "ufo",    Price = 55000000, Carry = 60, Interval = 0.6, Range = 110, Color = C(190, 200, 215) },
}

Config.Rebirth = { BaseCost = 1000000, Growth = 3, BonusPer = 0.5 }

Config.Combo = { Window = 1.3, Max = 40, BonusPerHit = 0.025 } -- до x2 силы на 40 ударах подряд

----------------------------------------------------------------------
-- ГОРА И ПЕРЕЕЗД
----------------------------------------------------------------------
Config.Mountain = {
	Center = Vector3.new(0, 0, 0),
	BaseRadius = 78, RadiusGrowth = 6, MaxRadius = 108,
	HeightRatio = 1.0,
	StonesPerVoxel = 4,     -- 1 воксель (4x4x4) = 4 камня
	MoveGoal = 0.55,        -- сколько объёма горы нужно перенести, чтобы снять щит с Сердца
	SiteCenter = Vector3.new(0, 0, 340), -- стройка новой горы
	ProcessorPos = Vector3.new(0, 0, 135),
	SpawnPos = Vector3.new(38, 0, 150),
	WeakPointEvery = 10, MaxWeakPoints = 5,
	NodeBase = 70, NodePerMountain = 12,
	CompletionReward = 3000,
}

Config.Heart = { BaseHP = 1200, PerPlayer = 0.6, Growth = 1.6, PulseEvery = 9, PulseRadius = 34 }

-- Свойства материалов Terrain: Hardness делит силу удара, Value — монет за камень
Config.Materials = {
	Grass = { Hardness = 0.7, Value = 1 },  LeafyGrass = { Hardness = 0.7, Value = 1 },
	Ground = { Hardness = 0.8, Value = 1 }, Mud = { Hardness = 0.7, Value = 1 },
	Sand = { Hardness = 0.6, Value = 1 },   Snow = { Hardness = 0.6, Value = 1 },
	Rock = { Hardness = 1.5, Value = 2 },   Sandstone = { Hardness = 1.3, Value = 2 },
	Slate = { Hardness = 1.9, Value = 3 },  Limestone = { Hardness = 1.7, Value = 3 },
	Glacier = { Hardness = 2.0, Value = 3 }, Ice = { Hardness = 2.0, Value = 3 },
	Salt = { Hardness = 2.3, Value = 4 },   Cobblestone = { Hardness = 2.0, Value = 3 },
	Basalt = { Hardness = 3.0, Value = 6 }, Asphalt = { Hardness = 4.0, Value = 8 },
	CrackedLava = { Hardness = 5.0, Value = 12 },
}

----------------------------------------------------------------------
-- РУДЫ (жилы внутри горы). Shape: crystal / nugget / chunk / fossil / candy
----------------------------------------------------------------------
Config.Ores = {
	["Уголь"]           = { HP = 6,   Gems = 3, Value = 15,    Color = C(35, 35, 40),    Material = M.Slate,         Shape = "chunk" },
	["Железо"]          = { HP = 14,  Gems = 3, Value = 45,    Color = C(190, 125, 95),  Material = M.CorrodedMetal, Shape = "chunk" },
	["Золото"]          = { HP = 26,  Gems = 4, Value = 160,   Color = C(255, 200, 40),  Material = M.Foil,          Shape = "nugget", Sparkle = true },
	["Изумруд"]         = { HP = 55,  Gems = 4, Value = 550,   Color = C(40, 220, 120),  Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Алмаз"]           = { HP = 110, Gems = 5, Value = 2200,  Color = C(165, 235, 255), Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Звёздный камень"] = { HP = 320, Gems = 6, Value = 14000, Color = C(190, 90, 255),  Material = M.Neon,          Shape = "crystal", Glow = true, Announce = true },
	["Сапфир"]          = { HP = 60,  Gems = 4, Value = 650,   Color = C(50, 110, 255),  Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Лёд вечности"]    = { HP = 140, Gems = 5, Value = 2600,  Color = C(200, 245, 255), Material = M.Ice,           Shape = "crystal", Glow = true, Announce = true },
	["Обсидиан"]        = { HP = 40,  Gems = 4, Value = 300,   Color = C(30, 20, 45),    Material = M.Glass,         Shape = "crystal" },
	["Рубин"]           = { HP = 70,  Gems = 4, Value = 800,   Color = C(230, 30, 60),   Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Огненный опал"]   = { HP = 260, Gems = 6, Value = 12000, Color = C(255, 120, 30),  Material = M.Neon,          Shape = "crystal", Glow = true, Announce = true },
	["Окаменелость"]    = { HP = 45,  Gems = 4, Value = 700,   Color = C(235, 225, 200), Material = M.Limestone,     Shape = "fossil", Announce = true },
	["Аметист"]         = { HP = 65,  Gems = 4, Value = 700,   Color = C(160, 80, 230),  Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Карамель"]        = { HP = 20,  Gems = 4, Value = 120,   Color = C(230, 150, 50),  Material = M.Glass,         Shape = "candy" },
	["Мармелад"]        = { HP = 50,  Gems = 4, Value = 600,   Color = C(255, 70, 140),  Material = M.Glass,         Shape = "candy", Glow = true, Announce = true },
	["Золотая обёртка"] = { HP = 200, Gems = 6, Value = 9000,  Color = C(255, 215, 60),  Material = M.Foil,          Shape = "nugget", Sparkle = true, Announce = true },
	["Метеорит"]        = { HP = 600, Gems = 8, Value = 25000, Color = C(150, 70, 255),  Material = M.CrackedLava,   Shape = "chunk", Glow = true, Announce = true },
}

----------------------------------------------------------------------
-- БИОМЫ: каждая следующая гора — новый мир
-- Layers: материал по «глубине к ядру» (0 — край, 1 — ядро)
----------------------------------------------------------------------
Config.Biomes = {
	{
		Name = "Зелёный холм", Surface = M.Grass, Peak = M.Snow, SnowLine = 0.78, Sub = M.Ground,
		Layers = { { 0, M.Rock }, { 0.35, M.Slate }, { 0.62, M.Basalt }, { 0.84, M.CrackedLava } },
		Colors = { Grass = C(96, 140, 62), Ground = C(112, 84, 60), Rock = C(124, 120, 112), Slate = C(92, 96, 104), Basalt = C(52, 52, 58), CrackedLava = C(255, 110, 40), Snow = C(235, 242, 250) },
		Ores = { { "Уголь", 40, 0 }, { "Железо", 28, 0.2 }, { "Золото", 15, 0.35 }, { "Изумруд", 8, 0.5 }, { "Алмаз", 4, 0.65 }, { "Звёздный камень", 1, 0.8 } },
		Atmosphere = { Color = C(199, 212, 228), Decay = C(106, 118, 132), Density = 0.30, Haze = 1.6 },
		Tint = C(255, 248, 240), Weather = "pollen", Heart = C(255, 80, 110),
	},
	{
		Name = "Снежный пик", Surface = M.Snow, Peak = M.Snow, SnowLine = 0, Sub = M.Glacier,
		Layers = { { 0, M.Rock }, { 0.3, M.Ice }, { 0.55, M.Slate }, { 0.8, M.Basalt } },
		Colors = { Snow = C(240, 246, 255), Glacier = C(170, 215, 235), Rock = C(130, 135, 145), Ice = C(150, 200, 235), Slate = C(85, 92, 108), Basalt = C(45, 48, 60) },
		Ores = { { "Уголь", 30, 0 }, { "Железо", 25, 0.2 }, { "Сапфир", 14, 0.4 }, { "Алмаз", 6, 0.6 }, { "Лёд вечности", 3, 0.75 } },
		Atmosphere = { Color = C(215, 228, 245), Decay = C(140, 160, 190), Density = 0.38, Haze = 2.2 },
		Tint = C(235, 245, 255), Weather = "snow", Heart = C(120, 220, 255),
	},
	{
		Name = "Вулкан", Surface = M.Slate, Peak = M.Basalt, SnowLine = 0.7, Sub = M.Basalt,
		Layers = { { 0, M.Basalt }, { 0.3, M.Asphalt }, { 0.55, M.Basalt }, { 0.7, M.CrackedLava } },
		Colors = { Slate = C(70, 64, 62), Basalt = C(40, 36, 38), Asphalt = C(25, 20, 30), CrackedLava = C(255, 90, 20) },
		Ores = { { "Уголь", 30, 0 }, { "Обсидиан", 26, 0.15 }, { "Рубин", 14, 0.4 }, { "Золото", 12, 0.3 }, { "Огненный опал", 3, 0.7 } },
		Atmosphere = { Color = C(200, 150, 130), Decay = C(120, 60, 40), Density = 0.42, Haze = 2.6 },
		Tint = C(255, 225, 205), Weather = "embers", Heart = C(255, 140, 30),
	},
	{
		Name = "Пустынная меса", Surface = M.Sand, Peak = M.Sandstone, SnowLine = 2, Sub = M.Sandstone,
		Stripes = { M.Sandstone, M.Limestone, M.Sandstone, M.Salt, M.Sandstone, M.Mud },
		Layers = { { 0, M.Sandstone }, { 0.7, M.Basalt } },
		Colors = { Sand = C(225, 190, 135), Sandstone = C(205, 120, 70), Limestone = C(235, 210, 170), Salt = C(240, 225, 215), Mud = C(150, 85, 55), Basalt = C(80, 50, 40) },
		Ores = { { "Уголь", 20, 0 }, { "Золото", 25, 0.1 }, { "Окаменелость", 18, 0.2 }, { "Рубин", 8, 0.5 }, { "Алмаз", 4, 0.65 } },
		Atmosphere = { Color = C(235, 210, 170), Decay = C(180, 130, 90), Density = 0.36, Haze = 2.4 },
		Tint = C(255, 240, 220), Weather = "dust", Heart = C(255, 200, 80),
	},
	{
		Name = "Кристальная гора", Surface = M.Salt, Peak = M.Glacier, SnowLine = 0.7, Sub = M.Limestone,
		Layers = { { 0, M.Limestone }, { 0.3, M.Salt }, { 0.55, M.Glacier }, { 0.8, M.Basalt } },
		Colors = { Salt = C(225, 215, 240), Limestone = C(200, 190, 220), Glacier = C(170, 140, 255), Basalt = C(60, 40, 90) },
		Ores = { { "Аметист", 30, 0 }, { "Сапфир", 22, 0.2 }, { "Изумруд", 16, 0.35 }, { "Алмаз", 10, 0.5 }, { "Звёздный камень", 3, 0.7 } },
		Atmosphere = { Color = C(215, 200, 245), Decay = C(140, 110, 190), Density = 0.34, Haze = 2.0 },
		Tint = C(245, 235, 255), Weather = "sparkle", Heart = C(200, 120, 255),
	},
	{
		Name = "Шоколадная гора", Surface = M.Snow, Peak = M.Snow, SnowLine = 0, Sub = M.Mud,
		Layers = { { 0, M.Mud }, { 0.35, M.Ground }, { 0.6, M.Sandstone }, { 0.82, M.CrackedLava } },
		Colors = { Snow = C(255, 235, 215), Mud = C(105, 60, 35), Ground = C(75, 40, 25), Sandstone = C(200, 130, 60), CrackedLava = C(255, 160, 60) },
		Ores = { { "Карамель", 40, 0 }, { "Мармелад", 20, 0.3 }, { "Золотая обёртка", 5, 0.6 } },
		Atmosphere = { Color = C(240, 215, 200), Decay = C(170, 110, 90), Density = 0.30, Haze = 1.8 },
		Tint = C(255, 240, 230), Weather = "sprinkles", Heart = C(255, 120, 200),
	},
}

----------------------------------------------------------------------
-- КОЛЛЕКЦИЯ НАХОДОК (редкие артефакты, по 3 на гору)
----------------------------------------------------------------------
Config.Artifacts = {
	{ Id = "sock",   Name = "Потерянный носок",      Icon = "🧦", Color = C(240, 90, 90) },
	{ Id = "phone",  Name = "Древний телефон",       Icon = "📟", Color = C(80, 80, 90) },
	{ Id = "chest",  Name = "Сундук гнома",          Icon = "🧰", Color = C(150, 95, 45) },
	{ Id = "bone",   Name = "Кость динозавра",       Icon = "🦴", Color = C(240, 230, 210) },
	{ Id = "moon",   Name = "Кусок Луны",            Icon = "🌙", Color = C(220, 220, 200) },
	{ Id = "egg",    Name = "Яйцо дракона",          Icon = "🥚", Color = C(80, 200, 120) },
	{ Id = "duck",   Name = "Резиновая уточка",      Icon = "🦆", Color = C(255, 220, 40) },
	{ Id = "crown",  Name = "Корона горного короля", Icon = "👑", Color = C(255, 200, 50) },
}
Config.ArtifactReward = 5000         -- монет за находку (×номер горы)
Config.CollectionBonus = 0.25        -- +25% к монетам навсегда за полный набор

Config.Gift = { Interval = 900 }     -- подарок каждые 15 минут
Config.Events = { Interval = 120, DoubleCoinsTime = 60 }
Config.DayLengthSeconds = 840
Config.Loot = { Max = 260, Lifetime = 70 }

-- Game Pass ID (0 = выключено)
Config.GamePasses = { DoubleCoins = 0, DoubleBag = 0, AutoSell = 0 }

-- Звуки: встроенные в клиент Roblox. Замени на свои rbxassetid:// из Creator Store.
Config.Sounds = {
	Hit = "rbxasset://sounds/collide.wav",
	Break = "rbxasset://sounds/action_jump_land.mp3",
	Collect = "rbxasset://sounds/electronicpingshort.wav",
	Sell = "rbxasset://sounds/electronicpingshort.wav",
	Click = "rbxasset://sounds/clickfast.wav",
	Whoosh = "rbxasset://sounds/swoosh.wav",
	Crystal = "rbxasset://sounds/glassbreak.wav",
	Boom = "rbxasset://sounds/Rocket shot.wav",
	Rumble = "rbxasset://sounds/HalloweenThunder.wav",
}

function Config.SpeedPrice(level)
	return math.floor(Config.Speed.BasePrice * Config.Speed.Growth ^ level)
end

function Config.RebirthCost(r)
	return math.floor(Config.Rebirth.BaseCost * Config.Rebirth.Growth ^ r)
end

function Config.BiomeFor(n)
	return Config.Biomes[((n - 1) % #Config.Biomes) + 1]
end

function Config.Format(n)
	n = math.floor(n or 0)
	local a = math.abs(n)
	for _, s in ipairs({ { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if a >= s[1] then
			local v = n / s[1]
			return (v >= 100 and string.format("%d", v) or string.format("%.1f", v)) .. s[2]
		end
	end
	return tostring(n)
end

return Config
