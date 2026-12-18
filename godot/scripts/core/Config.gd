extends Node
## Весь баланс и контент игры «Перетащи гору». Меняй цифры здесь.
## Перенесено из Roblox-версии (src/ReplicatedStorage/GameConfig.lua). Единицы длины — «studs» (как в Roblox),
## персонаж ~5 единиц ростом.

const VERSION := "0.3.3"

# ----------------------------------------------------------------------
# ИНСТРУМЕНТЫ
# dig_radius — радиус воронки | power — сколько «вычерпывает» за удар | node_damage — урон по рудам/Сердцу
# style — анимация: punch / chop / rapid / slam / throw / beam / gravity / blackhole
# delay — задержка удара (бросок динамита, схлопывание дыры) | direct — камни сразу летят в рюкзак
# ----------------------------------------------------------------------
var tools := [
	{"name": "Голые руки", "price": 0, "dig_radius": 2.0, "power": 0.35, "node_damage": 1, "cooldown": 0.42, "range": 11, "style": "punch", "shake": 0.04,
		"desc": "Каждый великий переезд начинается с одного камешка."},
	{"name": "Чайная ложка", "price": 60, "dig_radius": 2.3, "power": 0.50, "node_damage": 2, "cooldown": 0.38, "range": 11, "style": "chop", "shake": 0.05,
		"desc": "Звенит, как в кафе. Гора пока не впечатлена."},
	{"name": "Лопата", "price": 350, "dig_radius": 2.8, "power": 0.65, "node_damage": 4, "cooldown": 0.40, "range": 12, "style": "chop", "shake": 0.07,
		"desc": "Классика. Копает честно."},
	{"name": "Кирка", "price": 1800, "dig_radius": 3.0, "power": 1.00, "node_damage": 9, "cooldown": 0.38, "range": 13, "style": "chop", "shake": 0.10,
		"desc": "Высекает искры из гранита. Руды её любят."},
	{"name": "Отбойный молоток", "price": 9000, "dig_radius": 3.2, "power": 0.75, "node_damage": 7, "cooldown": 0.13, "range": 13, "style": "rapid", "shake": 0.10,
		"desc": "ТРТРТРТРТРТ. Соседи недовольны."},
	{"name": "Мини-экскаватор", "price": 50000, "dig_radius": 5.0, "power": 1.00, "node_damage": 22, "cooldown": 0.42, "range": 18, "style": "slam", "shake": 0.25,
		"desc": "Да, ты держишь экскаватор в руке. Не задавай вопросов."},
	{"name": "Бульдозер", "price": 280000, "dig_radius": 7.0, "power": 1.00, "node_damage": 45, "cooldown": 0.48, "range": 20, "style": "slam", "shake": 0.35,
		"desc": "Сносит склон за раз. Карманный."},
	{"name": "Ящик динамита", "price": 1600000, "dig_radius": 10.0, "power": 1.20, "node_damage": 130, "cooldown": 0.90, "range": 45, "style": "throw", "shake": 0.80, "delay": 0.55,
		"desc": "Бросай. Отходи. Наслаждайся."},
	{"name": "Горный лазер", "price": 10000000, "dig_radius": 5.5, "power": 1.60, "node_damage": 160, "cooldown": 0.12, "range": 75, "style": "beam", "shake": 0.12,
		"desc": "Режет гору как масло. Не смотри в луч."},
	{"name": "Грави-пушка", "price": 70000000, "dig_radius": 13.0, "power": 1.30, "node_damage": 450, "cooldown": 0.70, "range": 85, "style": "gravity", "shake": 0.60, "direct": true,
		"desc": "Камни сами летят к тебе. Физика в отпуске."},
	{"name": "Карманная чёрная дыра", "price": 600000000, "dig_radius": 21.0, "power": 2.00, "node_damage": 2500, "cooldown": 1.20, "range": 130, "style": "blackhole", "shake": 1.30, "delay": 0.9, "direct": true,
		"desc": "Гора? Какая гора?"},
]

# ВМЕСТИМОСТЬ: 1–3 носятся на спине, 4+ едут за игроком
var bags := [
	{"name": "Карманы", "price": 0, "capacity": 12, "kind": "pack", "size": Vector3(1.3, 1.4, 0.6), "color": Color8(70, 95, 150)},
	{"name": "Холщовый мешок", "price": 120, "capacity": 45, "kind": "pack", "size": Vector3(1.7, 2.0, 0.9), "color": Color8(175, 145, 95)},
	{"name": "Туристический рюкзак", "price": 800, "capacity": 160, "kind": "pack", "size": Vector3(2.0, 2.5, 1.1), "color": Color8(205, 75, 55)},
	{"name": "Садовая тачка", "price": 4500, "capacity": 650, "kind": "barrow", "color": Color8(60, 140, 80)},
	{"name": "Вагонетка", "price": 28000, "capacity": 2600, "kind": "minecart", "color": Color8(110, 100, 95)},
	{"name": "Самосвал", "price": 170000, "capacity": 13000, "kind": "truck", "color": Color8(240, 180, 40)},
	{"name": "Карьерный гигант", "price": 1300000, "capacity": 75000, "kind": "megatruck", "color": Color8(230, 120, 30)},
	{"name": "Грузовой дирижабль", "price": 11000000, "capacity": 520000, "kind": "airship", "color": Color8(200, 205, 215)},
	{"name": "Карманное измерение", "price": 100000000, "capacity": 4500000, "kind": "portal", "color": Color8(150, 90, 255)},
]

# Магнит: радиус автоподбора камней
var magnet := [
	{"radius": 7, "price": 0}, {"radius": 10, "price": 250}, {"radius": 13, "price": 1800}, {"radius": 17, "price": 10000},
	{"radius": 22, "price": 60000}, {"radius": 28, "price": 350000}, {"radius": 36, "price": 2500000}, {"radius": 46, "price": 18000000},
]

# Скорость (ботинки)
var speed := {"base": 16.0, "per_level": 2.0, "max_level": 20, "base_price": 90.0, "growth": 1.75, "full_bag_slowdown": 0.15}

# Помощники-питомцы (этап позже)
var helpers := [
	{"name": "Гном Гоша", "kind": "gnome", "price": 600, "carry": 2, "interval": 1.6, "range": 26, "color": Color8(220, 60, 60)},
	{"name": "Крот-трудяга", "kind": "mole", "price": 6000, "carry": 4, "interval": 1.3, "range": 34, "color": Color8(95, 75, 65)},
	{"name": "Бобр-прораб", "kind": "beaver", "price": 45000, "carry": 8, "interval": 1.1, "range": 44, "color": Color8(150, 95, 50)},
	{"name": "Робо-голем", "kind": "robot", "price": 380000, "carry": 15, "interval": 0.9, "range": 60, "color": Color8(150, 165, 180)},
	{"name": "Дракон-самосвал", "kind": "dragon", "price": 4500000, "carry": 30, "interval": 0.8, "range": 80, "color": Color8(60, 190, 90)},
	{"name": "НЛО-пылесос", "kind": "ufo", "price": 55000000, "carry": 60, "interval": 0.6, "range": 110, "color": Color8(190, 200, 215)},
]

var rebirth := {"base_cost": 1000000.0, "growth": 3.0, "bonus_per": 0.5}
var combo := {"window": 1.3, "max": 40, "bonus_per_hit": 0.025}

# ----------------------------------------------------------------------
# ГОРА И ПЕРЕЕЗД
# ----------------------------------------------------------------------
var mountain := {
	"center": Vector3(0, 0, 0),
	"base_radius": 78.0, "radius_growth": 6.0, "max_radius": 108.0,
	"height_ratio": 1.0,
	"stones_per_voxel": 4.0,   # 1 воксель Roblox (4x4x4 = 64 куб. ед.) = 4 камня
	"coin_per_stone": 3.0,     # камень = ценность породы × 3
	"move_goal_base": 0.30, "move_goal_step": 0.03, "move_goal_max": 0.45,
	"site_center": Vector3(0, 0, 340),
	"processor_pos": Vector3(0, 0, 135),
	"spawn_pos": Vector3(38, 0, 150),
	"weak_point_every": 10.0, "max_weak_points": 5,
	"node_base": 70, "node_per_mountain": 12,
	"completion_reward": 25000.0, "completion_growth": 2.5,
}

# ----------------------------------------------------------------------
# КОНВЕЙЕРЫ: игрок сам строит линию от воронки до переработчика (режим стройки — C)
# ----------------------------------------------------------------------
var belt := {
	"cell": 4.0, "build_radius": 300.0, "mountain_gap": 12.0,
	"pieces": [
		{"kind": "belt", "name": "Лента", "price": 150, "max": 90, "desc": "Везёт камни туда, куда смотрит стрелка"},
		{"kind": "hopper", "name": "Приёмная воронка", "price": 2500, "max": 3, "desc": "Встань рядом — рюкзак высыпется сюда"},
		{"kind": "booster", "name": "Ускоритель", "price": 4000, "max": 12, "desc": "Камни едут вдвое быстрее"},
		{"kind": "crusher", "name": "Дробилка", "price": 60000, "max": 4, "desc": "+25% к цене камней, которые через неё проехали"},
	],
	"base_speed": 6.0, "speed_per_level": 2.0, "max_speed_level": 10,
	"speed_base_price": 900.0, "speed_growth": 1.9,
	"crusher_bonus": 0.25, "max_crushers": 4, "dump_radius": 7.0, "emit_interval": 0.45,
}

func belt_speed(level: int) -> float:
	return belt["base_speed"] + level * belt["speed_per_level"]

func belt_speed_price(level: int) -> int:
	return int(floor(belt["speed_base_price"] * pow(belt["speed_growth"], level)))

func piece_def(kind: String) -> Dictionary:
	for d in belt["pieces"]:
		if d["kind"] == kind:
			return d
	return {}

var heart := {"base_hp": 700.0, "growth": 1.6, "pulse_every": 9.0, "pulse_radius": 34.0}

# Материалы рельефа. id — номер в вокселях. hardness делит силу удара, value — ценность камня.
const MAT_AIR := 0
var materials := [
	{"name": "Air", "hardness": 1.0, "value": 0, "color": Color(0, 0, 0)},
	{"name": "Grass", "hardness": 0.7, "value": 1, "color": Color8(96, 140, 62)},
	{"name": "LeafyGrass", "hardness": 0.7, "value": 1, "color": Color8(80, 125, 55)},
	{"name": "Ground", "hardness": 0.8, "value": 1, "color": Color8(112, 84, 60)},
	{"name": "Mud", "hardness": 0.7, "value": 1, "color": Color8(110, 75, 50)},
	{"name": "Sand", "hardness": 0.6, "value": 1, "color": Color8(225, 190, 135)},
	{"name": "Snow", "hardness": 0.6, "value": 1, "color": Color8(235, 242, 250)},
	{"name": "Rock", "hardness": 1.5, "value": 2, "color": Color8(124, 120, 112)},
	{"name": "Sandstone", "hardness": 1.3, "value": 2, "color": Color8(205, 120, 70)},
	{"name": "Slate", "hardness": 1.9, "value": 3, "color": Color8(92, 96, 104)},
	{"name": "Limestone", "hardness": 1.7, "value": 3, "color": Color8(200, 190, 170)},
	{"name": "Glacier", "hardness": 2.0, "value": 3, "color": Color8(170, 215, 235)},
	{"name": "Ice", "hardness": 2.0, "value": 3, "color": Color8(150, 200, 235)},
	{"name": "Salt", "hardness": 2.3, "value": 4, "color": Color8(240, 225, 215)},
	{"name": "Cobblestone", "hardness": 2.0, "value": 3, "color": Color8(120, 118, 115)},
	{"name": "Basalt", "hardness": 3.0, "value": 6, "color": Color8(52, 52, 58)},
	{"name": "Asphalt", "hardness": 4.0, "value": 8, "color": Color8(30, 26, 34)},
	{"name": "CrackedLava", "hardness": 5.0, "value": 12, "color": Color8(255, 110, 40)},
]
var _mat_ids := {}

func mat_id(mat_name: String) -> int:
	return _mat_ids.get(mat_name, 7)

# Русские названия слоёв (для подсказок)
var mat_names_ru := {
	"Grass": "трава", "LeafyGrass": "трава", "Ground": "земля", "Mud": "глина", "Sand": "песок", "Snow": "снег",
	"Rock": "камень", "Sandstone": "песчаник", "Slate": "сланец", "Limestone": "известняк", "Glacier": "ледник",
	"Ice": "лёд", "Salt": "соль", "Cobblestone": "булыжник", "Basalt": "базальт", "Asphalt": "обсидиановая порода",
	"CrackedLava": "лава ядра",
}

# ----------------------------------------------------------------------
# РУДЫ. min_tier — минимальный инструмент (номер в tools, с 1). Слабее — «дзынь».
# shape: crystal / nugget / chunk / fossil / candy
# ----------------------------------------------------------------------
var ores := {
	"Уголь": {"min_tier": 1, "hp": 6, "gems": 3, "value": 15, "color": Color8(35, 35, 40), "shape": "chunk"},
	"Железо": {"min_tier": 1, "hp": 14, "gems": 3, "value": 45, "color": Color8(190, 125, 95), "shape": "chunk"},
	"Золото": {"min_tier": 2, "hp": 26, "gems": 4, "value": 160, "color": Color8(255, 200, 40), "shape": "nugget", "metal": true},
	"Изумруд": {"min_tier": 3, "hp": 55, "gems": 4, "value": 550, "color": Color8(40, 220, 120), "shape": "crystal", "glow": true},
	"Алмаз": {"min_tier": 4, "hp": 110, "gems": 5, "value": 2200, "color": Color8(165, 235, 255), "shape": "crystal", "glow": true},
	"Звёздный камень": {"min_tier": 6, "hp": 320, "gems": 6, "value": 14000, "color": Color8(190, 90, 255), "shape": "crystal", "glow": true},
	"Сапфир": {"min_tier": 3, "hp": 60, "gems": 4, "value": 650, "color": Color8(50, 110, 255), "shape": "crystal", "glow": true},
	"Лёд вечности": {"min_tier": 4, "hp": 140, "gems": 5, "value": 2600, "color": Color8(200, 245, 255), "shape": "crystal", "glow": true},
	"Обсидиан": {"min_tier": 3, "hp": 40, "gems": 4, "value": 300, "color": Color8(30, 20, 45), "shape": "crystal"},
	"Рубин": {"min_tier": 3, "hp": 70, "gems": 4, "value": 800, "color": Color8(230, 30, 60), "shape": "crystal", "glow": true},
	"Огненный опал": {"min_tier": 6, "hp": 260, "gems": 6, "value": 12000, "color": Color8(255, 120, 30), "shape": "crystal", "glow": true},
	"Окаменелость": {"min_tier": 3, "hp": 45, "gems": 4, "value": 700, "color": Color8(235, 225, 200), "shape": "fossil"},
	"Аметист": {"min_tier": 3, "hp": 65, "gems": 4, "value": 700, "color": Color8(160, 80, 230), "shape": "crystal", "glow": true},
	"Карамель": {"min_tier": 1, "hp": 20, "gems": 4, "value": 120, "color": Color8(230, 150, 50), "shape": "candy"},
	"Мармелад": {"min_tier": 3, "hp": 50, "gems": 4, "value": 600, "color": Color8(255, 70, 140), "shape": "candy", "glow": true},
	"Золотая обёртка": {"min_tier": 5, "hp": 200, "gems": 6, "value": 9000, "color": Color8(255, 215, 60), "shape": "nugget", "metal": true},
	"Метеорит": {"min_tier": 6, "hp": 600, "gems": 8, "value": 9000, "color": Color8(150, 70, 255), "shape": "chunk", "glow": true},
}

# ----------------------------------------------------------------------
# БИОМЫ: каждая следующая гора — новый мир
# layers: материал по «глубине к ядру» (0 — край, 1 — ядро)
# ----------------------------------------------------------------------
var biomes := [
	{
		"name": "Зелёный холм", "surface": "Grass", "peak": "Snow", "snow_line": 0.78, "sub": "Ground",
		"layers": [[0.0, "Rock"], [0.35, "Slate"], [0.62, "Basalt"], [0.84, "CrackedLava"]],
		"colors": {"Grass": Color8(84, 132, 50), "Ground": Color8(112, 84, 60), "Rock": Color8(124, 120, 112), "Slate": Color8(92, 96, 104), "Basalt": Color8(52, 52, 58), "CrackedLava": Color8(255, 110, 40), "Snow": Color8(235, 242, 250)},
		"ores": [["Уголь", 40, 0.0], ["Железо", 28, 0.2], ["Золото", 15, 0.35], ["Изумруд", 8, 0.5], ["Алмаз", 4, 0.65], ["Звёздный камень", 1, 0.8]],
		"sky_top": Color8(84, 140, 214), "sky_horizon": Color8(199, 220, 238), "fog": Color8(196, 214, 232), "ground": Color8(92, 140, 58),
		"sun": Color8(255, 244, 226), "weather": "pollen", "heart": Color8(255, 80, 110),
	},
	{
		"name": "Снежный пик", "surface": "Snow", "peak": "Snow", "snow_line": 0.0, "sub": "Glacier",
		"layers": [[0.0, "Rock"], [0.3, "Ice"], [0.55, "Slate"], [0.8, "Basalt"]],
		"colors": {"Snow": Color8(240, 246, 255), "Glacier": Color8(170, 215, 235), "Rock": Color8(130, 135, 145), "Ice": Color8(150, 200, 235), "Slate": Color8(85, 92, 108), "Basalt": Color8(45, 48, 60)},
		"ores": [["Уголь", 30, 0.0], ["Железо", 25, 0.2], ["Сапфир", 14, 0.4], ["Алмаз", 6, 0.6], ["Лёд вечности", 3, 0.75]],
		"sky_top": Color8(110, 150, 210), "sky_horizon": Color8(215, 228, 245), "fog": Color8(215, 228, 245), "ground": Color8(225, 235, 245),
		"sun": Color8(235, 245, 255), "weather": "snow", "heart": Color8(120, 220, 255),
	},
	{
		"name": "Вулкан", "surface": "Slate", "peak": "Basalt", "snow_line": 0.7, "sub": "Basalt",
		"layers": [[0.0, "Basalt"], [0.3, "Asphalt"], [0.55, "Basalt"], [0.7, "CrackedLava"]],
		"colors": {"Slate": Color8(70, 64, 62), "Basalt": Color8(40, 36, 38), "Asphalt": Color8(25, 20, 30), "CrackedLava": Color8(255, 90, 20)},
		"ores": [["Уголь", 30, 0.0], ["Обсидиан", 26, 0.15], ["Рубин", 14, 0.4], ["Золото", 12, 0.3], ["Огненный опал", 3, 0.7]],
		"sky_top": Color8(120, 90, 90), "sky_horizon": Color8(200, 150, 130), "fog": Color8(170, 120, 100), "ground": Color8(80, 70, 65),
		"sun": Color8(255, 220, 190), "weather": "embers", "heart": Color8(255, 140, 30),
	},
	{
		"name": "Пустынная меса", "surface": "Sand", "peak": "Sandstone", "snow_line": 2.0, "sub": "Sandstone",
		"stripes": ["Sandstone", "Limestone", "Sandstone", "Salt", "Sandstone", "Mud"],
		"layers": [[0.0, "Sandstone"], [0.7, "Basalt"]],
		"colors": {"Sand": Color8(225, 190, 135), "Sandstone": Color8(205, 120, 70), "Limestone": Color8(235, 210, 170), "Salt": Color8(240, 225, 215), "Mud": Color8(150, 85, 55), "Basalt": Color8(80, 50, 40)},
		"ores": [["Уголь", 20, 0.0], ["Золото", 25, 0.1], ["Окаменелость", 18, 0.2], ["Рубин", 8, 0.5], ["Алмаз", 4, 0.65]],
		"sky_top": Color8(110, 160, 220), "sky_horizon": Color8(235, 210, 170), "fog": Color8(235, 210, 170), "ground": Color8(215, 180, 125),
		"sun": Color8(255, 240, 215), "weather": "dust", "heart": Color8(255, 200, 80),
	},
	{
		"name": "Кристальная гора", "surface": "Salt", "peak": "Glacier", "snow_line": 0.7, "sub": "Limestone",
		"layers": [[0.0, "Limestone"], [0.3, "Salt"], [0.55, "Glacier"], [0.8, "Basalt"]],
		"colors": {"Salt": Color8(225, 215, 240), "Limestone": Color8(200, 190, 220), "Glacier": Color8(170, 140, 255), "Basalt": Color8(60, 40, 90)},
		"ores": [["Аметист", 30, 0.0], ["Сапфир", 22, 0.2], ["Изумруд", 16, 0.35], ["Алмаз", 10, 0.5], ["Звёздный камень", 3, 0.7]],
		"sky_top": Color8(120, 110, 200), "sky_horizon": Color8(215, 200, 245), "fog": Color8(215, 200, 245), "ground": Color8(190, 180, 220),
		"sun": Color8(245, 235, 255), "weather": "sparkle", "heart": Color8(200, 120, 255),
	},
	{
		"name": "Шоколадная гора", "surface": "Snow", "peak": "Snow", "snow_line": 0.0, "sub": "Mud",
		"layers": [[0.0, "Mud"], [0.35, "Ground"], [0.6, "Sandstone"], [0.82, "CrackedLava"]],
		"colors": {"Snow": Color8(255, 235, 215), "Mud": Color8(105, 60, 35), "Ground": Color8(75, 40, 25), "Sandstone": Color8(200, 130, 60), "CrackedLava": Color8(255, 160, 60)},
		"ores": [["Карамель", 40, 0.0], ["Мармелад", 20, 0.3], ["Золотая обёртка", 5, 0.6]],
		"sky_top": Color8(200, 140, 170), "sky_horizon": Color8(240, 215, 200), "fog": Color8(240, 215, 200), "ground": Color8(150, 200, 110),
		"sun": Color8(255, 240, 230), "weather": "sprinkles", "heart": Color8(255, 120, 200),
	},
]

# Коллекция находок
var artifacts := [
	{"id": "sock", "name": "Потерянный носок", "color": Color8(240, 90, 90)},
	{"id": "phone", "name": "Древний телефон", "color": Color8(80, 80, 90)},
	{"id": "chest", "name": "Сундук гнома", "color": Color8(150, 95, 45)},
	{"id": "bone", "name": "Кость динозавра", "color": Color8(240, 230, 210)},
	{"id": "moon", "name": "Кусок Луны", "color": Color8(220, 220, 200)},
	{"id": "egg", "name": "Яйцо дракона", "color": Color8(80, 200, 120)},
	{"id": "duck", "name": "Резиновая уточка", "color": Color8(255, 220, 40)},
	{"id": "crown", "name": "Корона горного короля", "color": Color8(255, 200, 50)},
]
const ARTIFACT_REWARD := 5000.0
const COLLECTION_BONUS := 0.25

var loot := {"max": 260, "lifetime": 70.0}

# ----------------------------------------------------------------------
# ТОТ САМЫЙ КАМЕШЕК
# ----------------------------------------------------------------------
var pebble := {
	"fakes_base": 10, "fakes_per_mountain": 3, "fakes_max": 28,
	"depth_base": 7.0, "depth_per_mountain": 3.0, "depth_max": 30.0,
	"reward_base": 15000.0, "reward_growth": 2.4,
	"fake_reward": 120.0, "fake_growth": 1.8,
	"progress_boost": 0.25,
	"carry_slow": 0.72,
	"pedestal_radius": 9.0,
	"hall_pos": Vector3(-56, 0, 168),
}
var detector := [
	{"name": "Камнеискатель I", "price": 0, "range": 30.0, "desc": "Старенький. Пищит, только если камешек совсем рядом"},
	{"name": "Камнеискатель II", "price": 5000, "range": 60.0, "desc": "Ловит сигнал вдвое дальше"},
	{"name": "Камнеискатель III", "price": 75000, "range": 100.0, "arrow": true, "desc": "Стрелка показывает, куда копать"},
	{"name": "Камнеискатель IV", "price": 1500000, "range": 150.0, "arrow": true, "filter": true, "desc": "Отличает подделки: настоящий сигнал — красный"},
]
var scanner := [
	{"name": "Ржавый щуп", "price": 0, "radius": 22.0, "cooldown": 20.0, "max": 3, "desc": "Тыкает в гору и говорит «там что-то есть». Что именно — загадка"},
	{"name": "Эхолот", "price": 2500, "radius": 40.0, "cooldown": 14.0, "max": 8, "names": true, "lock": true, "desc": "Называет руды и подсказывает, хватит ли твоего инструмента"},
	{"name": "Георадар", "price": 45000, "radius": 65.0, "cooldown": 10.0, "max": 18, "names": true, "lock": true, "highlight": 6, "desc": "Подсвечивает руды сквозь камень"},
	{"name": "Квантовый томограф", "price": 900000, "radius": 100.0, "cooldown": 6.0, "max": 40, "names": true, "lock": true, "highlight": 15, "value": true, "desc": "Видит всё насквозь и сразу говорит, сколько это стоит"},
]
var fake_jokes := [
	["лягушка", "Ква! Это была лягушка в каменной шубе."],
	["уточка", "Пи-пи! Резиновая уточка. Кто-то её тут спрятал."],
	["конфетти", "Бах! Конфетти. Камешек оказался хлопушкой."],
	["дым", "Пф-ф... Облачко дыма. Подделка рассыпалась."],
	["монеты", "Дзынь! Внутри подделки была горсть монет."],
]

# ----------------------------------------------------------------------
# Сундуки, задания, конвейеры, роботы — для следующих этапов (цифры из Roblox-версии)
# ----------------------------------------------------------------------
var chests := [
	{"name": "Деревянный сундук", "min_tier": 2, "hp": 30, "mult": 0.12, "weight": 50, "body": Color8(150, 100, 55), "trim": Color8(90, 90, 100)},
	{"name": "Железный сундук", "min_tier": 4, "hp": 120, "mult": 0.3, "weight": 30, "body": Color8(120, 125, 135), "trim": Color8(60, 60, 70)},
	{"name": "Золотой сундук", "min_tier": 6, "hp": 420, "mult": 0.7, "weight": 15, "body": Color8(255, 200, 60), "trim": Color8(180, 110, 30)},
	{"name": "Алмазный сундук", "min_tier": 8, "hp": 1600, "mult": 1.8, "weight": 5, "body": Color8(150, 230, 255), "trim": Color8(60, 120, 200)},
]
var robots := [
	{"name": "Кроха-бот", "kind": "mini", "tool_tier": 3, "price": 3000, "dig_radius": 2.6, "power": 0.7, "interval": 1.25, "carry": 20, "speed": 9.0, "node_damage": 3, "reach": 4.2, "windup": 0.42, "desc": "Маленький, но упорный. Машет киркой"},
	{"name": "Бур-бот", "kind": "drill", "tool_tier": 5, "price": 45000, "dig_radius": 3.4, "power": 0.95, "interval": 0.85, "carry": 90, "speed": 11.0, "node_damage": 10, "reach": 5.0, "windup": 0.3, "desc": "Вгрызается буром, искры во все стороны"},
	{"name": "Экскаватор-бот", "kind": "excavator", "tool_tier": 7, "price": 700000, "dig_radius": 5.5, "power": 1.1, "interval": 1.9, "carry": 700, "speed": 10.0, "node_damage": 40, "reach": 9.0, "windup": 0.8, "desc": "Гусеницы, стрела и ковш. Черпает по-взрослому"},
	{"name": "Мега-шагоход", "kind": "walker", "tool_tier": 9, "price": 15000000, "dig_radius": 9.0, "power": 1.45, "interval": 2.5, "carry": 6000, "speed": 13.0, "node_damage": 220, "reach": 12.0, "windup": 1.0, "desc": "Четыре ноги и молот. Земля дрожит"},
]
const ROBOT_SLOTS := 3

# ----------------------------------------------------------------------
# Достижения (для Steam; id совпадают с API Name в Steamworks)
# ----------------------------------------------------------------------
var achievements := [
	{"id": "FIRST_STONE", "name": "Первый камешек", "desc": "Добудь первый камень"},
	{"id": "FIRST_SELL", "name": "Переработка", "desc": "Сдай рюкзак в переработчик"},
	{"id": "TOOL_SHOVEL", "name": "Честная лопата", "desc": "Купи лопату"},
	{"id": "TOOL_EXCAVATOR", "name": "Экскаватор в руке", "desc": "Купи мини-экскаватор"},
	{"id": "TOOL_BLACKHOLE", "name": "Гора? Какая гора?", "desc": "Купи карманную чёрную дыру"},
	{"id": "FIRST_ORE", "name": "Самоцвет", "desc": "Расколи первую руду"},
	{"id": "FAKE_PEBBLE", "name": "Ква!", "desc": "Откопай поддельный камешек"},
	{"id": "THE_PEBBLE", "name": "ТОТ САМЫЙ", "desc": "Донеси настоящий камешек в Зал славы"},
	{"id": "STONES_10K", "name": "Десять тысяч камешков", "desc": "Добудь 10 000 камней"},
	{"id": "MILLIONAIRE", "name": "Миллионер", "desc": "Накопи 1 000 000 монет"},
	{"id": "FIRST_BELT", "name": "Конвейерщик", "desc": "Довези камни конвейером до переработчика"},
	{"id": "FIRST_MOUNTAIN", "name": "Гора сдвинулась", "desc": "Разбей Сердце горы и перенеси первую гору"},
]

# Как копает каждый инструмент (только ПК-версия):
#  w — ширина воронки (радиус вдоль склона), d — глубина (внутрь склона),
#  soft — до какой твёрдости копает в полную силу, max — самый твёрдый материал, который вообще берёт,
#  slow — во сколько раз медленнее по материалам твёрже soft (до max).
# Твёрдость: трава/земля/песок/снег 0.6–0.8, песчаник 1.3, камень 1.5, известняк 1.7, сланец 1.9,
# лёд/булыжник 2.0, соль 2.3, базальт 3, обсидиан 4, лава 5.
var dig_profiles := [
	{"w": 1.9, "d": 1.2, "soft": 0.8, "max": 0.8, "slow": 0.0},     # руки: только земля и трава
	{"w": 2.0, "d": 1.4, "soft": 0.8, "max": 2.0, "slow": 0.12},    # ложка: камень берёт, но очень долго
	{"w": 2.5, "d": 1.8, "soft": 1.0, "max": 2.0, "slow": 0.3},    # лопата: земля быстро, камень медленно
	{"w": 2.2, "d": 2.7, "soft": 2.0, "max": 3.0, "slow": 0.3},     # кирка: узко и глубоко, камень — её стихия
	{"w": 2.3, "d": 3.2, "soft": 2.3, "max": 4.0, "slow": 0.35},    # отбойный молоток
	{"w": 4.2, "d": 3.0, "soft": 2.3, "max": 4.0, "slow": 0.45},    # мини-экскаватор: широкий ковш
	{"w": 6.5, "d": 2.4, "soft": 3.0, "max": 4.0, "slow": 0.5},     # бульдозер: очень широко, неглубоко
	{"w": 9.0, "d": 8.0, "soft": 4.0, "max": 5.0, "slow": 0.6},     # динамит: шар
	{"w": 3.0, "d": 7.5, "soft": 5.0, "max": 5.0, "slow": 1.0},     # лазер: узкий глубокий канал
	{"w": 12.0, "d": 9.0, "soft": 5.0, "max": 5.0, "slow": 1.0},    # грави-пушка
	{"w": 20.0, "d": 18.0, "soft": 5.0, "max": 5.0, "slow": 1.0},   # чёрная дыра
]

func dig_profile(tier: int) -> Dictionary:
	return dig_profiles[clampi(tier, 1, dig_profiles.size()) - 1]

## Насколько хорошо инструмент берёт материал: 1 — полностью, 0 — не берёт
func dig_efficiency(tier: int, hardness: float) -> float:
	var dp := dig_profile(tier)
	if hardness <= float(dp["soft"]) + 0.001:
		return 1.0
	if hardness <= float(dp["max"]) + 0.001:
		return float(dp["slow"])
	return 0.0

## Самый твёрдый слой, который берёт инструмент — словами (для лавки и панели)
func dig_reach_text(tier: int) -> String:
	var dp := dig_profile(tier)
	var mx: float = dp["max"]
	if mx < 1.3:
		return "только земля"
	var slow: float = dp["slow"]
	var soft: float = dp["soft"]
	if soft < 1.3:
		return "камень — очень медленно" if slow < 0.2 else "камень — медленно"
	if mx < 3.0:
		return "камень"
	if mx < 4.0:
		return "камень и базальт"
	if mx < 5.0:
		return "почти всё"
	return "всё"

# ----------------------------------------------------------------------
# Формулы
# ----------------------------------------------------------------------
func _ready() -> void:
	for i in materials.size():
		_mat_ids[materials[i]["name"]] = i

func speed_price(level: int) -> int:
	return int(floor(speed["base_price"] * pow(speed["growth"], level)))

func move_goal_for(n: int) -> float:
	var m := mountain
	return min(m["move_goal_base"] + m["move_goal_step"] * max(n - 1, 0), m["move_goal_max"])

func completion_reward_for(n: int) -> float:
	return mountain["completion_reward"] * pow(mountain["completion_growth"], max(n - 1, 0))

func rebirth_cost(r: int) -> int:
	return int(floor(rebirth["base_cost"] * pow(rebirth["growth"], r)))

func biome_for(n: int) -> Dictionary:
	return biomes[(n - 1) % biomes.size()]

func radius_for(n: int) -> float:
	return min(mountain["base_radius"] + (n - 1) * mountain["radius_growth"], mountain["max_radius"])

func pebble_reward(n: int) -> float:
	return pebble["reward_base"] * pow(pebble["reward_growth"], max(n - 1, 0))

func fake_reward(n: int) -> float:
	return pebble["fake_reward"] * pow(pebble["fake_growth"], max(n - 1, 0))

func world_value(n: int) -> float:
	return 1.0 + (n - 1) * 0.5

func tool_def(tier: int) -> Dictionary:
	return tools[clampi(tier, 1, tools.size()) - 1]

func bag_def(tier: int) -> Dictionary:
	return bags[clampi(tier, 1, bags.size()) - 1]

## 12345 -> "12.3K", как в Roblox-версии
func fmt(n: float) -> String:
	var v := floor(n)
	var a := absf(v)
	var suffixes := [[1e15, "Qa"], [1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]]
	for s in suffixes:
		if a >= s[0]:
			var x: float = v / s[0]
			if x >= 100:
				return "%d%s" % [int(x), s[1]]
			return "%.1f%s" % [x, s[1]]
	return str(int(v))
