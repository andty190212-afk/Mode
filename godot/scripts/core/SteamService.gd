extends Node
## Обёртка над GodotSteam. Игра работает и без Steam.
##
## Сейчас (игра добавлена в Steam как «сторонняя»): STEAM_APP_ID = 0, Steam API не трогаем.
## Когда будет страница в магазине (Steam Direct):
##   1. Впиши сюда свой App ID.
##   2. Положи плагин GodotSteam (GDExtension для 4.3) в папку addons/ — код ниже его подхватит сам,
##      без правок в остальной игре.
##   3. В Steamworks создай достижения с API Name из Config.achievements (FIRST_STONE, THE_PEBBLE, ...).

const STEAM_APP_ID := 0

var steam: Object = null
var active := false
var user_name := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if STEAM_APP_ID == 0 or not Engine.has_singleton("Steam"):
		return
	steam = Engine.get_singleton("Steam")
	var res = steam.call("steamInitEx", true, STEAM_APP_ID)
	if typeof(res) == TYPE_DICTIONARY and int(res.get("status", 1)) == 0:
		active = true
		user_name = str(steam.call("getPersonaName"))
		# догоняем достижения, полученные без Steam
		for id in GameState.data.get("achievements", []):
			steam.call("setAchievement", id)
		steam.call("storeStats")
	else:
		push_warning("Steam не запущен: %s" % [res])

func _process(_delta: float) -> void:
	if active:
		steam.call("run_callbacks")

func set_achievement(id: String) -> void:
	if not active:
		return
	steam.call("setAchievement", id)
	steam.call("storeStats")

func set_stat(stat: String, value: int) -> void:
	if not active:
		return
	steam.call("setStatInt", stat, value)
	steam.call("storeStats")
