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
	CoinPerStone = 3,       -- множитель цены камня (баланс: камень = ценность породы × 3)
	-- сколько объёма горы перенести, чтобы снять щит с Сердца: 30% на первой, +3% за каждую, максимум 45%
	MoveGoalBase = 0.30, MoveGoalStep = 0.03, MoveGoalMax = 0.45,
	SiteCenter = Vector3.new(0, 0, 340), -- стройка новой горы
	ProcessorPos = Vector3.new(0, 0, 135),
	SpawnPos = Vector3.new(38, 0, 150),
	WeakPointEvery = 10, MaxWeakPoints = 5,
	NodeBase = 70, NodePerMountain = 12,
	-- награда за сдвинутую гору: 25k × 2.5^(n−1); каждому 30% просто за участие + 70% по доле вклада
	CompletionReward = 25000, CompletionGrowth = 2.5,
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
-- MinTier: минимальный инструмент (номер в Config.Tools). Слабее — «дзынь», руда не ломается.
Config.Ores = {
	["Уголь"]           = { MinTier = 1, HP = 6,   Gems = 3, Value = 15,    Color = C(35, 35, 40),    Material = M.Slate,         Shape = "chunk" },
	["Железо"]          = { MinTier = 1, HP = 14,  Gems = 3, Value = 45,    Color = C(190, 125, 95),  Material = M.CorrodedMetal, Shape = "chunk" },
	["Золото"]          = { MinTier = 2, HP = 26,  Gems = 4, Value = 160,   Color = C(255, 200, 40),  Material = M.Foil,          Shape = "nugget", Sparkle = true },
	["Изумруд"]         = { MinTier = 3, HP = 55,  Gems = 4, Value = 550,   Color = C(40, 220, 120),  Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Алмаз"]           = { MinTier = 4, HP = 110, Gems = 5, Value = 2200,  Color = C(165, 235, 255), Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Звёздный камень"] = { MinTier = 6, HP = 320, Gems = 6, Value = 14000, Color = C(190, 90, 255),  Material = M.Neon,          Shape = "crystal", Glow = true, Announce = true },
	["Сапфир"]          = { MinTier = 3, HP = 60,  Gems = 4, Value = 650,   Color = C(50, 110, 255),  Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Лёд вечности"]    = { MinTier = 4, HP = 140, Gems = 5, Value = 2600,  Color = C(200, 245, 255), Material = M.Ice,           Shape = "crystal", Glow = true, Announce = true },
	["Обсидиан"]        = { MinTier = 3, HP = 40,  Gems = 4, Value = 300,   Color = C(30, 20, 45),    Material = M.Glass,         Shape = "crystal" },
	["Рубин"]           = { MinTier = 3, HP = 70,  Gems = 4, Value = 800,   Color = C(230, 30, 60),   Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Огненный опал"]   = { MinTier = 6, HP = 260, Gems = 6, Value = 12000, Color = C(255, 120, 30),  Material = M.Neon,          Shape = "crystal", Glow = true, Announce = true },
	["Окаменелость"]    = { MinTier = 3, HP = 45,  Gems = 4, Value = 700,   Color = C(235, 225, 200), Material = M.Limestone,     Shape = "fossil", Announce = true },
	["Аметист"]         = { MinTier = 3, HP = 65,  Gems = 4, Value = 700,   Color = C(160, 80, 230),  Material = M.Glass,         Shape = "crystal", Glow = true, Announce = true },
	["Карамель"]        = { MinTier = 1, HP = 20,  Gems = 4, Value = 120,   Color = C(230, 150, 50),  Material = M.Glass,         Shape = "candy" },
	["Мармелад"]        = { MinTier = 3, HP = 50,  Gems = 4, Value = 600,   Color = C(255, 70, 140),  Material = M.Glass,         Shape = "candy", Glow = true, Announce = true },
	["Золотая обёртка"] = { MinTier = 5, HP = 200, Gems = 6, Value = 9000,  Color = C(255, 215, 60),  Material = M.Foil,          Shape = "nugget", Sparkle = true, Announce = true },
	["Метеорит"]        = { MinTier = 6, HP = 600, Gems = 8, Value = 9000,  Color = C(150, 70, 255),  Material = M.CrackedLava,   Shape = "chunk", Glow = true, Announce = true },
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
Config.Events = { Interval = 120, DoubleCoinsTime = 60, PowerRushTime = 60, BeetleTime = 45 }

----------------------------------------------------------------------
-- ЗАДАНИЯ ДНЯ: 3 штуки (лёгкое, среднее, сложное), обновляются в полночь по UTC.
-- Goal — цель для лёгкого/среднего/сложного; Scale = true — цель растёт с инструментом.
-- Награда = Reward[i] × «база прогресса» (как у паков монет), за все три — ещё AllBonus.
----------------------------------------------------------------------
Config.Quests = {
	Reward = { 0.25, 0.5, 1.0 },
	AllBonus = 0.6,
	Pool = {
		{ Key = "stones", Icon = "🪨", Text = "Добудь %s камней", Goal = { 400, 2000, 8000 }, Scale = true },
		{ Key = "sells", Icon = "⚙", Text = "Сдай рюкзак в переработчик %s раз", Goal = { 5, 12, 25 } },
		{ Key = "ores", Icon = "💎", Text = "Расколи %s руд", Goal = { 3, 8, 16 } },
		{ Key = "fakes", Icon = "🐸", Text = "Откопай %s поддельных камешков", Goal = { 1, 3, 6 } },
		{ Key = "belt", Icon = "🏭", Text = "Довези конвейером %s камней", Goal = { 300, 1500, 6000 }, Scale = true },
		{ Key = "weak", Icon = "✨", Text = "Расколи %s трещин на склоне", Goal = { 2, 5, 10 } },
		{ Key = "chests", Icon = "🧰", Text = "Открой %s сундук(а)", Goal = { 1, 2, 4 } },
		{ Key = "heart", Icon = "❤", Text = "Нанеси Сердцу горы %s урона", Goal = { 80, 300, 1000 }, Scale = true },
		{ Key = "events", Icon = "🎉", Text = "Поучаствуй в %s событиях (жук, клад, звездопад…)", Goal = { 1, 2, 4 } },
	},
}

----------------------------------------------------------------------
-- СУНДУКИ: закопаны в горе. Открыть можно инструментом не слабее MinTier.
-- Награда = Mult × «база прогресса» того, кто открыл. HP растёт с номером горы.
----------------------------------------------------------------------
Config.Chests = {
	{ Name = "Деревянный сундук", MinTier = 2, HP = 30,   Mult = 0.12, Weight = 50, Body = C(150, 100, 55),  Trim = C(90, 90, 100),   Material = M.WoodPlanks },
	{ Name = "Железный сундук",   MinTier = 4, HP = 120,  Mult = 0.3,  Weight = 30, Body = C(120, 125, 135), Trim = C(60, 60, 70),    Material = M.DiamondPlate },
	{ Name = "Золотой сундук",    MinTier = 6, HP = 420,  Mult = 0.7,  Weight = 15, Body = C(255, 200, 60),  Trim = C(180, 110, 30),  Material = M.Foil },
	{ Name = "Алмазный сундук",   MinTier = 8, HP = 1600, Mult = 1.8,  Weight = 5,  Body = C(150, 230, 255), Trim = C(60, 120, 200),  Material = M.Glass },
}
Config.ChestsPerMountain = { Base = 4, Per = 1, Max = 10 }
Config.DayLengthSeconds = 840
Config.Loot = { Max = 260, Lifetime = 70 }

----------------------------------------------------------------------
-- ДОНАТ (Robux). Id = 0 — товар ещё не создан: в магазине будет кнопка «Скоро».
-- Как включить: Creator Dashboard → твой опыт → Monetization →
--   Passes — создай пропуск, скопируй его ID в Config.GamePasses;
--   Developer Products — создай продукт, скопируй ID в Config.Products[...].Id.
-- Price — рекомендуемая цена для витрины; если ID указан, игра покажет настоящую цену из Roblox.
----------------------------------------------------------------------
Config.GamePasses = { DoubleCoins = 0, DoubleBag = 0, AutoSell = 0, VIP = 0, RobotSlot = 0 }
Config.PassInfo = {
	{ Key = "DoubleCoins", Icon = "💰", Name = "x2 Монеты навсегда", Price = 299, Desc = "Каждая сдача, руда и награда — вдвое больше" },
	{ Key = "VIP", Icon = "👑", Name = "VIP-горняк", Price = 399, Desc = "+25% монет, +1 место для робота, золотой титул над головой" },
	{ Key = "DoubleBag", Icon = "🎒", Name = "x2 Вместимость", Price = 149, Desc = "Любой рюкзак и тележка вмещают вдвое больше" },
	{ Key = "AutoSell", Icon = "🚀", Name = "Автосдача", Price = 199, Desc = "Полный рюкзак сам улетает в переработчик — не нужно бегать" },
	{ Key = "RobotSlot", Icon = "🤖", Name = "+1 место для робота", Price = 249, Desc = "Флот роботов 4 вместо 3 (с VIP — 5)" },
}
Config.VIPBonus = 0.25

-- АДМИНЫ: владелец места (или ранг ≥ AdminGroupRank в группе-владельце) — всегда. Добавь UserId помощников сюда.
-- В Studio админ-панель доступна всем (для тестов). Открыть: клавиша P или кнопка 🛠.
Config.Admins = {}
Config.AdminGroupRank = 254

-- Developer Products (покупаются много раз). Coins — монеты = Mult × «база прогресса»
-- (база = награда за текущую гору или цена следующего инструмента — что больше), так пак полезен на любом этапе.
Config.Products = {
	{ Key = "CoinsS", Id = 0, Kind = "coins", Mult = 0.4, Icon = "🪙", Name = "Горсть монет", Price = 25, Desc = "Немного монет на ближайшую покупку" },
	{ Key = "CoinsM", Id = 0, Kind = "coins", Mult = 1.5, Icon = "💰", Name = "Мешок монет", Price = 79, Desc = "Хватит на следующий инструмент", Best = true },
	{ Key = "CoinsL", Id = 0, Kind = "coins", Mult = 5, Icon = "🏦", Name = "Сундук монет", Price = 199, Desc = "Огромная куча — прыжок через несколько покупок" },
	{ Key = "Boost", Id = 0, Kind = "boost", Minutes = 30, Icon = "⚡", Name = "x2 монеты на 30 минут", Price = 49, Desc = "Складывается: купил дважды — час. Таймер идёт и в оффлайне" },
	{ Key = "Robot", Id = 0, Kind = "robot", Tier = 2, Icon = "🔩", Name = "Бур-бот в подарок", Price = 99, Desc = "Сразу в твой флот (если флот уже полон сильными — отдадим монетами)" },
	{ Key = "Nuke", Id = 0, Kind = "nuke", Radius = 15, Icon = "💥", Name = "Мега-динамит", Price = 35, Desc = "Взрывает огромную воронку в горе. Камни летят всем вокруг!" },
	{ Key = "PebbleHint", Id = 0, Kind = "pebble", Seconds = 45, Icon = "📍", Name = "Метка камешка", Price = 49, Desc = "45 секунд видишь, где спрятан ТОТ САМЫЙ камешек" },
}
function Config.ProductByKey(key)
	for _, p in ipairs(Config.Products) do
		if p.Key == key then return p end
	end
	return nil
end

-- Звуки: встроенные в клиент Roblox. Замени на свои rbxassetid:// из Creator Store.
-- Dig — звук копания. Пусто = мягкий «хруст земли», собранный из встроенного звука (Sound.Dig).
-- Хочешь другой: Creator Store → Audio → поиск «dig dirt» / «shovel», скопируй ID → Dig = "rbxassetid://ID".
Config.Sounds = {
	Dig = "",
	Hit = "rbxasset://sounds/collide.wav",
	Break = "rbxasset://sounds/action_jump_land.mp3",
	Collect = "rbxasset://sounds/electronicpingshort.wav",
	Sell = "rbxasset://sounds/electronicpingshort.wav",
	Click = "rbxasset://sounds/clickfast.wav",
	Whoosh = "rbxasset://sounds/swoosh.wav",
	Crystal = "rbxasset://sounds/glassbreak.wav",
	Boom = "rbxasset://sounds/Rocket shot.wav",
	Rumble = "rbxasset://sounds/HalloweenThunder.wav",
	Beep = "rbxasset://sounds/electronicpingshort.wav",
	Step = "rbxasset://sounds/action_footsteps_plastic.mp3",
	Jump = "rbxasset://sounds/action_jump.mp3",
	Splash = "rbxasset://sounds/impact_water.mp3",
}

----------------------------------------------------------------------
-- ТОТ САМЫЙ КАМЕШЕК: настоящий + подделки внутри каждой горы
----------------------------------------------------------------------
Config.Pebble = {
	FakesBase = 10, FakesPerMountain = 3, FakesMax = 28,
	DepthBase = 7, DepthPerMountain = 3, DepthMax = 30,
	RewardBase = 15000, RewardGrowth = 2.4, -- 15k × 2.4^(n−1) × множитель игрока
	FakeReward = 120, FakeGrowth = 1.8,      -- утешительный приз за подделку
	ProgressBoost = 0.25,   -- доставка двигает гору на 25% цели переноса
	CarrySlow = 0.72,       -- скорость с камешком над головой
	PedestalRadius = 9,
	HallPos = Vector3.new(-56, 0, 168),
}
Config.Detector = {
	{ Name = "Камнеискатель I", Price = 0, Range = 22, Desc = "Старенький. Пищит, только если камешек совсем рядом" },
	{ Name = "Камнеискатель II", Price = 5000, Range = 50, Desc = "Ловит сигнал вдвое дальше" },
	{ Name = "Камнеискатель III", Price = 75000, Range = 90, Arrow = true, Desc = "Стрелка показывает, куда копать" },
	{ Name = "Камнеискатель IV", Price = 1500000, Range = 140, Arrow = true, Filter = true, Desc = "Отличает подделки: настоящий сигнал — красный" },
}

-- СКАНЕР НЕДР (E): в начале почти бесполезен, улучшается в магазине (вкладка «Приборы»)
-- Max — сколько находок отметит, Names — пишет название руды, Lock — показывает, хватит ли инструмента,
-- Highlight — сколько ближайших подсветит сквозь камень, Heart/Artifacts — видит Сердце и находки, Value — цену
Config.Scanner = {
	{ Name = "Ржавый щуп", Price = 0, Radius = 22, Cooldown = 20, Max = 3,
		Desc = "Тыкает в гору и говорит «там что-то есть». Что именно — загадка" },
	{ Name = "Эхолот", Price = 2500, Radius = 40, Cooldown = 14, Max = 8, Names = true, Lock = true,
		Desc = "Называет руды и подсказывает, хватит ли твоего инструмента" },
	{ Name = "Георадар", Price = 45000, Radius = 65, Cooldown = 10, Max = 18, Names = true, Lock = true, Highlight = 6, Heart = true, Artifacts = true,
		Desc = "Подсвечивает руды сквозь камень, видит находки и Сердце горы" },
	{ Name = "Квантовый томограф", Price = 900000, Radius = 100, Cooldown = 6, Max = 40, Names = true, Lock = true, Highlight = 15, Heart = true, Artifacts = true, Value = true,
		Desc = "Видит всё насквозь и сразу говорит, сколько это стоит" },
}

----------------------------------------------------------------------
-- КОНВЕЙЕРЫ: игрок сам строит линию от воронки до переработчика
----------------------------------------------------------------------
Config.Belt = {
	Cell = 4,
	BuildRadius = 300,
	MountainGap = 12,       -- не ближе R + 12 к центру горы
	Pieces = {
		{ Kind = "belt",    Name = "Лента",            Icon = "➡", Price = 150,   Max = 90, Desc = "Везёт камни туда, куда смотрит стрелка" },
		{ Kind = "hopper",  Name = "Приёмная воронка", Icon = "🕳", Price = 2500,  Max = 3,  Desc = "Встань рядом — рюкзак высыпется сюда. Роботы тоже несут сюда" },
		{ Kind = "booster", Name = "Ускоритель",       Icon = "⏩", Price = 4000,  Max = 12, Desc = "Камни едут вдвое быстрее" },
		{ Kind = "crusher", Name = "Дробилка",         Icon = "⚙", Price = 60000, Max = 4,  Desc = "+25% к цене камней, которые через неё проехали" },
	},
	BaseSpeed = 6, SpeedPerLevel = 2, MaxSpeedLevel = 10,
	SpeedBasePrice = 900, SpeedGrowth = 1.9,
	CrusherBonus = 0.25, MaxCrushers = 4,
	DumpRadius = 7,
	EmitInterval = 0.45,
}
function Config.BeltSpeed(level) return Config.Belt.BaseSpeed + (level or 0) * Config.Belt.SpeedPerLevel end
function Config.BeltSpeedPrice(level) return math.floor(Config.Belt.SpeedBasePrice * Config.Belt.SpeedGrowth ^ level) end
function Config.PieceDef(kind)
	for _, d in ipairs(Config.Belt.Pieces) do
		if d.Kind == kind then return d end
	end
	return nil
end

----------------------------------------------------------------------
-- РОБОТЫ-КОПАТЕЛИ (до 3 на игрока)
----------------------------------------------------------------------
Config.Robots = {
	{ Name = "Кроха-бот", Kind = "mini", ToolTier = 3, Icon = "🤖", Price = 3000, DigRadius = 2.6, Power = 0.7, Interval = 1.25, Windup = 0.42, Carry = 20, Speed = 9, Reach = 4.2, NodeDamage = 3,
		Desc = "Маленький, но упорный. Машет киркой" },
	{ Name = "Бур-бот", Kind = "drill", ToolTier = 5, Icon = "🔩", Price = 45000, DigRadius = 3.4, Power = 0.95, Interval = 0.85, Windup = 0.3, Carry = 90, Speed = 11, Reach = 5, NodeDamage = 10,
		Desc = "Вгрызается буром, искры во все стороны" },
	{ Name = "Экскаватор-бот", Kind = "excavator", ToolTier = 7, Icon = "🚜", Price = 700000, DigRadius = 5.5, Power = 1.1, Interval = 1.9, Windup = 0.8, Carry = 700, Speed = 10, Reach = 9, NodeDamage = 40,
		Desc = "Гусеницы, стрела и ковш. Черпает по-взрослому" },
	{ Name = "Мега-шагоход", Kind = "walker", ToolTier = 9, Icon = "🦿", Price = 15000000, DigRadius = 9, Power = 1.45, Interval = 2.5, Windup = 1.0, Carry = 6000, Speed = 13, Reach = 12, NodeDamage = 220,
		Desc = "Четыре ноги и молот. Земля дрожит" },
}
Config.RobotSlots = 3 -- +1 за пропуск «+1 место», +1 за VIP

function Config.SpeedPrice(level)
	return math.floor(Config.Speed.BasePrice * Config.Speed.Growth ^ level)
end

function Config.MoveGoalFor(n)
	local m = Config.Mountain
	return math.min(m.MoveGoalBase + m.MoveGoalStep * math.max((n or 1) - 1, 0), m.MoveGoalMax)
end

function Config.CompletionRewardFor(n)
	return Config.Mountain.CompletionReward * Config.Mountain.CompletionGrowth ^ math.max((n or 1) - 1, 0)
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
