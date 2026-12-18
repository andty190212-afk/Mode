extends Node
## Прогресс игрока и сохранение в файл (user://save.json).
## На Windows файл лежит в %APPDATA%\Godot\app_userdata\Перетащи гору\ (или в папке игры, см. README).

signal coins_changed(coins: float)
signal bag_changed(count: float, capacity: float)
signal upgrades_changed
signal notify(text: String, color: Color)
signal achievement_unlocked(id: String, title: String)

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

var data: Dictionary = {}
var dirty := false
var autosave_timer := 0.0
var loaded_ok := true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	data = default_data()
	load_game()

func default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": 0.0,
		"tool_tier": 1,
		"bag_tier": 1,
		"magnet_level": 1,
		"speed_level": 0,
		"detector_tier": 1,
		"scanner_tier": 1,
		"bag_count": 0.0,
		"bag_value": 0.0,
		"total_stones": 0.0,
		"total_coins": 0.0,
		"sells": 0,
		"ores_broken": 0,
		"fakes_found": 0,
		"pebbles_found": 0,
		"best_pebble_time": 0.0,
		"best_combo": 0,
		"rebirths": 0,
		"mountains": 0,
		"belt_speed": 0,
		"robots": [],
		"belt_delivered": 0.0,
		"layout": "",
		"collection": [],
		"achievements": [],
		"play_time": 0.0,
		"settings": {
			"master_volume": 0.8, "music_volume": 0.5, "sfx_volume": 0.9,
			"mouse_sens": 1.0, "quality": 2, "fullscreen": false, "invert_y": false, "fov": 80.0, "view": "fp", "day_cycle": 0,
		},
	}

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	data["play_time"] += delta
	autosave_timer += delta
	if autosave_timer >= 60.0:
		autosave_timer = 0.0
		save_game()

# ----------------------------------------------------------------------
# Сохранение
# ----------------------------------------------------------------------
func save_game() -> bool:
	if not loaded_ok:
		# старое сохранение не прочиталось — не затираем его пустым
		return false
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Не удалось сохранить: %s" % FileAccess.get_open_error())
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var dir := DirAccess.open("user://")
	if dir.file_exists("save.json"):
		dir.remove("save.json.bak")
		dir.rename("save.json", "save.json.bak")
	var err := dir.rename("save.json.tmp", "save.json")
	dirty = false
	return err == OK

func load_game() -> void:
	var path := SAVE_PATH
	if not FileAccess.file_exists(path):
		if FileAccess.file_exists(SAVE_PATH + ".bak"):
			path = SAVE_PATH + ".bak"
		else:
			return
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		# пробуем резервную копию
		if path != SAVE_PATH + ".bak" and FileAccess.file_exists(SAVE_PATH + ".bak"):
			parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH + ".bak"))
		if typeof(parsed) != TYPE_DICTIONARY:
			loaded_ok = false
			push_warning("Сохранение повреждено, прогресс не перезаписывается")
			return
	var d := default_data()
	for k in parsed.keys():
		if k == "settings" and typeof(parsed[k]) == TYPE_DICTIONARY:
			for sk in parsed[k].keys():
				d["settings"][sk] = parsed[k][sk]
		else:
			d[k] = parsed[k]
	# JSON возвращает числа как float — приводим целые поля
	for k in ["tool_tier", "bag_tier", "magnet_level", "speed_level", "detector_tier", "scanner_tier", "sells", "ores_broken", "fakes_found", "pebbles_found", "best_combo", "rebirths", "mountains", "belt_speed"]:
		d[k] = int(d[k])
	var rb: Array = []
	if typeof(d["robots"]) == TYPE_ARRAY:
		for r in d["robots"]:
			if int(r) >= 1 and int(r) <= Config.robots.size() and rb.size() < Config.ROBOT_SLOTS:
				rb.append(int(r))
	d["robots"] = rb
	d["tool_tier"] = clampi(d["tool_tier"], 1, Config.tools.size())
	d["bag_tier"] = clampi(d["bag_tier"], 1, Config.bags.size())
	d["magnet_level"] = clampi(d["magnet_level"], 1, Config.magnet.size())
	d["detector_tier"] = clampi(d["detector_tier"], 1, Config.detector.size())
	d["scanner_tier"] = clampi(d["scanner_tier"], 1, Config.scanner.size())
	data = d

func reset_progress() -> void:
	var keep: Dictionary = data["settings"].duplicate()
	data = default_data()
	data["settings"] = keep
	loaded_ok = true
	save_game()
	coins_changed.emit(coins())
	bag_changed.emit(bag_count(), capacity())
	upgrades_changed.emit()

# ----------------------------------------------------------------------
# Деньги и множители
# ----------------------------------------------------------------------
func coins() -> float:
	return data["coins"]

func add_coins(amount: float) -> void:
	if amount == 0:
		return
	data["coins"] = max(data["coins"] + amount, 0.0)
	if amount > 0:
		data["total_coins"] += amount
	if data["coins"] >= 1000000:
		unlock("MILLIONAIRE")
	dirty = true
	coins_changed.emit(data["coins"])

func spend(amount: float) -> bool:
	if data["coins"] < amount:
		return false
	data["coins"] -= amount
	dirty = true
	coins_changed.emit(data["coins"])
	return true

var event_multiplier := 1.0

func multiplier() -> float:
	var m: float = 1.0 + data["rebirths"] * Config.rebirth["bonus_per"]
	if data["collection"].size() >= Config.artifacts.size():
		m += Config.COLLECTION_BONUS
	m *= event_multiplier
	return m

## «база прогресса»: награда за текущую гору или цена следующего инструмента — что больше
func progress_base(mountain_number: int) -> float:
	var base := Config.completion_reward_for(mountain_number)
	var t: int = data["tool_tier"]
	if t < Config.tools.size():
		base = max(base, float(Config.tools[t]["price"]))
	return base

# ----------------------------------------------------------------------
# Рюкзак
# ----------------------------------------------------------------------
func capacity() -> float:
	return float(Config.bag_def(data["bag_tier"])["capacity"])

func bag_count() -> float:
	return data["bag_count"]

func space() -> float:
	return max(capacity() - data["bag_count"], 0.0)

func is_full() -> bool:
	return space() <= 0.001

## Кладёт камни в рюкзак, возвращает сколько поместилось
func add_to_bag(stones: float, value: float) -> float:
	if stones <= 0:
		return 0.0
	var take: float = min(stones, space())
	if take <= 0:
		return 0.0
	data["bag_count"] += take
	data["bag_value"] += value * (take / stones)
	dirty = true
	bag_changed.emit(data["bag_count"], capacity())
	return take

## Высыпает рюкзак: возвращает [камни, ценность]
func empty_bag() -> Array:
	var r := [data["bag_count"], data["bag_value"]]
	data["bag_count"] = 0.0
	data["bag_value"] = 0.0
	dirty = true
	bag_changed.emit(0.0, capacity())
	return r

# ----------------------------------------------------------------------
# Магазин
# ----------------------------------------------------------------------
## kind: tool / bag / magnet / speed / detector / scanner. Возвращает "" при успехе или текст ошибки.
## Можно ли купить робота: "" — да. Если все места заняты, заменяется самый слабый
func robot_can_buy(tier: int) -> String:
	var list: Array = data["robots"]
	if list.size() < Config.ROBOT_SLOTS:
		return ""
	var weakest := 99
	for t in list:
		weakest = mini(weakest, int(t))
	if tier <= weakest:
		return "Все %d места заняты роботами не слабее" % Config.ROBOT_SLOTS
	return ""

func add_robot(tier: int) -> void:
	var list: Array = data["robots"]
	if list.size() >= Config.ROBOT_SLOTS:
		var wi := 0
		for i in list.size():
			if int(list[i]) < int(list[wi]):
				wi = i
		list[wi] = tier
	else:
		list.append(tier)
	list.sort()
	list.reverse()
	data["robots"] = list
	dirty = true

func buy(kind: String, tier: int) -> String:
	if kind == "robot":
		if tier < 1 or tier > Config.robots.size():
			return "Недоступно"
		var why := robot_can_buy(tier)
		if why != "":
			return why
		if not spend(float(Config.robots[tier - 1]["price"])):
			return "Не хватает монет"
		add_robot(tier)
		save_game()
		return ""
	var price := price_of(kind, tier)
	if price < 0:
		return "Недоступно"
	var key := ""
	match kind:
		"tool": key = "tool_tier"
		"bag": key = "bag_tier"
		"magnet": key = "magnet_level"
		"detector": key = "detector_tier"
		"scanner": key = "scanner_tier"
		"speed": key = "speed_level"
		"belt_speed": key = "belt_speed"
	if key == "":
		return "Неизвестный товар"
	if kind == "speed":
		if data["speed_level"] >= Config.speed["max_level"]:
			return "Максимум"
		tier = data["speed_level"] + 1
	elif kind == "belt_speed":
		if data["belt_speed"] >= Config.belt["max_speed_level"]:
			return "Максимум"
		tier = data["belt_speed"] + 1
	elif tier <= data[key]:
		return "Уже есть"
	elif tier != data[key] + 1:
		return "Сначала купи предыдущий"
	if not spend(price):
		return "Не хватает монет"
	data[key] = tier
	dirty = true
	if kind == "tool":
		if tier >= 3: unlock("TOOL_SHOVEL")
		if tier >= 6: unlock("TOOL_EXCAVATOR")
		if tier >= 11: unlock("TOOL_BLACKHOLE")
	if kind == "bag":
		bag_changed.emit(data["bag_count"], capacity())
	upgrades_changed.emit()
	save_game()
	return ""

func price_of(kind: String, tier: int) -> float:
	match kind:
		"tool":
			return float(Config.tools[tier - 1]["price"]) if tier >= 1 and tier <= Config.tools.size() else -1.0
		"bag":
			return float(Config.bags[tier - 1]["price"]) if tier >= 1 and tier <= Config.bags.size() else -1.0
		"magnet":
			return float(Config.magnet[tier - 1]["price"]) if tier >= 1 and tier <= Config.magnet.size() else -1.0
		"detector":
			return float(Config.detector[tier - 1]["price"]) if tier >= 1 and tier <= Config.detector.size() else -1.0
		"scanner":
			return float(Config.scanner[tier - 1]["price"]) if tier >= 1 and tier <= Config.scanner.size() else -1.0
		"speed":
			return float(Config.speed_price(data["speed_level"]))
		"belt_speed":
			return float(Config.belt_speed_price(data["belt_speed"]))
	return -1.0

func walk_speed() -> float:
	return Config.speed["base"] + data["speed_level"] * Config.speed["per_level"]

func magnet_radius() -> float:
	return float(Config.magnet[data["magnet_level"] - 1]["radius"])

func tool() -> Dictionary:
	return Config.tool_def(data["tool_tier"])

# ----------------------------------------------------------------------
# Достижения (локально + Steam, если подключён)
# ----------------------------------------------------------------------
func unlock(id: String) -> void:
	if id in data["achievements"]:
		return
	data["achievements"].append(id)
	dirty = true
	var title := id
	for a in Config.achievements:
		if a["id"] == id:
			title = a["name"]
	SteamService.set_achievement(id)
	achievement_unlocked.emit(id, title)

func setting(key: String):
	return data["settings"].get(key)

func set_setting(key: String, value) -> void:
	data["settings"][key] = value
	dirty = true
