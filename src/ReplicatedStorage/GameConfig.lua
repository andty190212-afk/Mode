-- GameConfig: все цифры баланса в одном месте. Меняй здесь — игра подстроится.
local Config = {}

----------------------------------------------------------------------
-- ИНСТРУМЕНТЫ (от голых рук до абсурда)
-- Damage  — урон по блоку за удар
-- Cooldown — секунд между ударами
-- Range   — дальность удара (studs)
-- Radius  — радиус площадного урона (0 = только один блок)
-- Shake   — сила тряски камеры
----------------------------------------------------------------------
Config.Tools = {
	{ Name = "Голые руки",          Price = 0,           Damage = 1,     Cooldown = 0.45, Range = 12,  Radius = 0,  Shake = 0.05,
		Visual = nil },
	{ Name = "Чайная ложка",        Price = 60,          Damage = 2,     Cooldown = 0.40, Range = 12,  Radius = 0,  Shake = 0.06,
		Visual = { Handle = Color3.fromRGB(200, 200, 210), Head = Color3.fromRGB(220, 220, 230), HeadMat = Enum.Material.Metal, HeadSize = Vector3.new(0.6, 0.15, 0.8), Len = 1.6 } },
	{ Name = "Лопата",              Price = 300,         Damage = 4,     Cooldown = 0.40, Range = 13,  Radius = 0,  Shake = 0.08,
		Visual = { Handle = Color3.fromRGB(120, 80, 45), Head = Color3.fromRGB(110, 115, 120), HeadMat = Enum.Material.Metal, HeadSize = Vector3.new(1.2, 0.2, 1.4), Len = 3.5 } },
	{ Name = "Кирка",               Price = 1500,        Damage = 9,     Cooldown = 0.38, Range = 14,  Radius = 0,  Shake = 0.12,
		Visual = { Handle = Color3.fromRGB(110, 70, 40), Head = Color3.fromRGB(90, 95, 105), HeadMat = Enum.Material.DiamondPlate, HeadSize = Vector3.new(3, 0.4, 0.4), Len = 3.5 } },
	{ Name = "Отбойный молоток",    Price = 8000,        Damage = 14,    Cooldown = 0.18, Range = 14,  Radius = 0,  Shake = 0.18,
		Visual = { Handle = Color3.fromRGB(40, 40, 45), Head = Color3.fromRGB(255, 190, 30), HeadMat = Enum.Material.SmoothPlastic, HeadSize = Vector3.new(1, 1.6, 1), Len = 3 } },
	{ Name = "Мини-экскаватор",     Price = 45000,       Damage = 30,    Cooldown = 0.40, Range = 18,  Radius = 6,  Shake = 0.30,
		Visual = { Handle = Color3.fromRGB(60, 60, 60), Head = Color3.fromRGB(255, 170, 0), HeadMat = Enum.Material.Metal, HeadSize = Vector3.new(2.4, 1.6, 2), Len = 3 } },
	{ Name = "Бульдозер",           Price = 250000,      Damage = 70,    Cooldown = 0.45, Range = 20,  Radius = 8,  Shake = 0.40,
		Visual = { Handle = Color3.fromRGB(60, 60, 60), Head = Color3.fromRGB(255, 200, 0), HeadMat = Enum.Material.DiamondPlate, HeadSize = Vector3.new(4, 2, 1), Len = 3 } },
	{ Name = "Ящик динамита",       Price = 1500000,     Damage = 180,   Cooldown = 0.60, Range = 30,  Radius = 11, Shake = 0.80,
		Visual = { Handle = Color3.fromRGB(150, 30, 30), Head = Color3.fromRGB(200, 40, 40), HeadMat = Enum.Material.SmoothPlastic, HeadSize = Vector3.new(1, 2.2, 1), Len = 1 } },
	{ Name = "Горный лазер",        Price = 9000000,     Damage = 500,   Cooldown = 0.25, Range = 60,  Radius = 9,  Shake = 0.35,
		Visual = { Handle = Color3.fromRGB(230, 230, 240), Head = Color3.fromRGB(255, 40, 80), HeadMat = Enum.Material.Neon, HeadSize = Vector3.new(0.7, 0.7, 3), Len = 2 } },
	{ Name = "Грави-пушка",         Price = 60000000,    Damage = 1500,  Cooldown = 0.50, Range = 80,  Radius = 14, Shake = 0.70,
		Visual = { Handle = Color3.fromRGB(30, 30, 40), Head = Color3.fromRGB(80, 160, 255), HeadMat = Enum.Material.Neon, HeadSize = Vector3.new(1.6, 1.6, 3), Len = 2 } },
	{ Name = "Карманная чёрная дыра", Price = 500000000, Damage = 9999,  Cooldown = 0.80, Range = 110, Radius = 22, Shake = 1.20,
		Visual = { Handle = Color3.fromRGB(20, 0, 30), Head = Color3.fromRGB(10, 0, 20), HeadMat = Enum.Material.Neon, HeadSize = Vector3.new(2.2, 2.2, 2.2), Len = 1, Ball = true } },
}

----------------------------------------------------------------------
-- ВМЕСТИМОСТЬ (рюкзаки → транспорт → абсурд)
----------------------------------------------------------------------
Config.Bags = {
	{ Name = "Карманы",             Price = 0,          Capacity = 10,       Size = Vector3.new(1.2, 1.2, 0.5), Color = Color3.fromRGB(70, 90, 140) },
	{ Name = "Холщовый мешок",      Price = 100,        Capacity = 40,       Size = Vector3.new(1.6, 1.8, 0.8), Color = Color3.fromRGB(170, 140, 90) },
	{ Name = "Туристический рюкзак", Price = 700,       Capacity = 150,      Size = Vector3.new(2, 2.4, 1),     Color = Color3.fromRGB(200, 70, 50) },
	{ Name = "Садовая тачка",       Price = 4000,       Capacity = 600,      Size = Vector3.new(2.4, 2.6, 1.3), Color = Color3.fromRGB(40, 140, 70) },
	{ Name = "Вагонетка",           Price = 25000,      Capacity = 2500,     Size = Vector3.new(2.8, 3, 1.6),   Color = Color3.fromRGB(110, 110, 120) },
	{ Name = "Самосвал",            Price = 150000,     Capacity = 12000,    Size = Vector3.new(3.4, 3.4, 2),   Color = Color3.fromRGB(240, 180, 0) },
	{ Name = "Карьерный гигант",    Price = 1200000,    Capacity = 70000,    Size = Vector3.new(4, 4, 2.4),     Color = Color3.fromRGB(255, 120, 0) },
	{ Name = "Грузовой дирижабль",  Price = 10000000,   Capacity = 500000,   Size = Vector3.new(4.6, 4.6, 2.8), Color = Color3.fromRGB(180, 180, 200) },
	{ Name = "Карманное измерение", Price = 90000000,   Capacity = 4000000,  Size = Vector3.new(5, 5, 3),       Color = Color3.fromRGB(130, 60, 255) },
}

----------------------------------------------------------------------
-- СКОРОСТЬ (ботинки)
----------------------------------------------------------------------
Config.Speed = {
	Base = 16, PerLevel = 2, MaxLevel = 20, BasePrice = 80, Growth = 1.75,
	FullBagSlowdown = 0.15, -- полный рюкзак тормозит на 15% (game feel: «тяжело!»)
}

----------------------------------------------------------------------
-- АВТО-СБОР: носильщики-помощники (кладут камни в рюкзак сами)
----------------------------------------------------------------------
Config.Helpers = {
	{ Name = "Гном Гоша",        Price = 500,        PerSec = 1,    StoneValue = 1, Color = Color3.fromRGB(220, 60, 60) },
	{ Name = "Крот-трудяга",     Price = 5000,       PerSec = 5,    StoneValue = 2, Color = Color3.fromRGB(90, 70, 60) },
	{ Name = "Бобр-прораб",      Price = 40000,      PerSec = 20,   StoneValue = 3, Color = Color3.fromRGB(150, 95, 50) },
	{ Name = "Робо-голем",       Price = 350000,     PerSec = 90,   StoneValue = 5, Color = Color3.fromRGB(120, 200, 255) },
	{ Name = "Дракон-самосвал",  Price = 4000000,    PerSec = 500,  StoneValue = 8, Color = Color3.fromRGB(60, 200, 90) },
	{ Name = "НЛО-пылесос",      Price = 50000000,   PerSec = 3000, StoneValue = 12, Color = Color3.fromRGB(200, 255, 120) },
}

----------------------------------------------------------------------
-- ПЕРЕРОЖДЕНИЕ
----------------------------------------------------------------------
Config.Rebirth = { BaseCost = 1000000, Growth = 3, BonusPer = 0.5 } -- +50% к монетам за каждое

----------------------------------------------------------------------
-- ГОРА
----------------------------------------------------------------------
Config.Mountain = {
	Center = Vector3.new(0, 0, 0),
	CellSize = 6,       -- размер блока (studs)
	BaseRadius = 11,    -- радиус основания в блоках
	Height = 17,        -- высота в блоках
	GrowthPerMountain = 1, -- каждая следующая гора чуть больше
	MaxRadius = 13,     -- потолок роста (~4.5k блоков — ок для телефонов)
	RegenAt = 0.08,     -- когда осталось <8% — гора считается срытой
	CompletionBonus = 2000,
}

-- Слои породы (сверху вниз / снаружи внутрь)
Config.Layers = {
	Grass   = { Name = "Дёрн",    Material = Enum.Material.Grass,       Color = Color3.fromRGB(98, 142, 64),  HP = 2,   Stones = 1,  Value = 1 },
	Snow    = { Name = "Снег",    Material = Enum.Material.Snow,        Color = Color3.fromRGB(236, 242, 248), HP = 2,  Stones = 1,  Value = 1 },
	Ground  = { Name = "Земля",   Material = Enum.Material.Ground,      Color = Color3.fromRGB(118, 88, 62),  HP = 4,   Stones = 1,  Value = 2 },
	Rock    = { Name = "Скала",   Material = Enum.Material.Rock,        Color = Color3.fromRGB(122, 120, 114), HP = 10, Stones = 2,  Value = 2 },
	Granite = { Name = "Гранит",  Material = Enum.Material.Granite,     Color = Color3.fromRGB(156, 132, 122), HP = 26, Stones = 3,  Value = 4 },
	Basalt  = { Name = "Базальт", Material = Enum.Material.Basalt,      Color = Color3.fromRGB(58, 58, 64),   HP = 60,  Stones = 5,  Value = 7 },
	Core    = { Name = "Ядро",    Material = Enum.Material.CrackedLava, Color = Color3.fromRGB(255, 112, 40), HP = 160, Stones = 8,  Value = 14 },
}

-- Руды: Chance — шанс замены блока, MinDepth — с какой глубины (0 — поверхность, 1 — ядро)
Config.Ores = {
	{ Name = "Уголь",          Chance = 0.050,  Mult = 3,    MinDepth = 0.10, Material = Enum.Material.Slate,  Color = Color3.fromRGB(32, 32, 36) },
	{ Name = "Железо",         Chance = 0.035,  Mult = 6,    MinDepth = 0.25, Material = Enum.Material.CorrodedMetal, Color = Color3.fromRGB(190, 130, 100) },
	{ Name = "Золото",         Chance = 0.015,  Mult = 20,   MinDepth = 0.40, Material = Enum.Material.Foil,   Color = Color3.fromRGB(255, 200, 40),  Sparkle = true },
	{ Name = "Изумруд",        Chance = 0.007,  Mult = 60,   MinDepth = 0.50, Material = Enum.Material.Glass,  Color = Color3.fromRGB(40, 220, 120),  Sparkle = true, Glow = true, Announce = true },
	{ Name = "Алмаз",          Chance = 0.003,  Mult = 200,  MinDepth = 0.60, Material = Enum.Material.Glass,  Color = Color3.fromRGB(160, 235, 255), Sparkle = true, Glow = true, Announce = true },
	{ Name = "Звёздный камень", Chance = 0.0007, Mult = 1000, MinDepth = 0.75, Material = Enum.Material.Neon,  Color = Color3.fromRGB(190, 90, 255),  Sparkle = true, Glow = true, Announce = true },
}

----------------------------------------------------------------------
-- СОБЫТИЯ
----------------------------------------------------------------------
Config.Events = {
	Interval = 150,      -- секунд между событиями
	DoubleCoinsTime = 60,
}

Config.DayLengthSeconds = 720 -- полные сутки = 12 минут

-- Game Pass ID (0 = выключено). Вставь свои ID после создания пассов.
Config.GamePasses = {
	DoubleCoins = 0,
	DoubleBag = 0,
	AutoSell = 0,
}

Config.DropZoneName = "DropZone"

function Config.SpeedPrice(level: number): number
	return math.floor(Config.Speed.BasePrice * Config.Speed.Growth ^ level)
end

function Config.RebirthCost(rebirths: number): number
	return math.floor(Config.Rebirth.BaseCost * Config.Rebirth.Growth ^ rebirths)
end

function Config.Format(n: number): string
	n = math.floor(n or 0)
	local abs = math.abs(n)
	local suffixes = { { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
	for _, s in ipairs(suffixes) do
		if abs >= s[1] then
			local v = n / s[1]
			return (v >= 100 and string.format("%d", v) or string.format("%.1f", v)) .. s[2]
		end
	end
	return tostring(n)
end

return Config
