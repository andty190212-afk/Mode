extends Node3D
class_name Scanner
## Сканер недр (E): волна по горе, метки на рудах. В начале — «Ржавый щуп», почти бесполезный.

var mountain: Mountain
var player: Player
var fx: Fx
var cooldown_left := 0.0
var markers: Array = []
var scan_id := 0

func def() -> Dictionary:
	return Config.scanner[GameState.data["scanner_tier"] - 1]

func scan() -> void:
	if cooldown_left > 0.0:
		GameState.notify.emit("Сканер перезаряжается: %d с" % int(ceil(cooldown_left)), Color8(200, 200, 210))
		Sfx.play("error", null, -8.0)
		return
	var d := def()
	cooldown_left = d["cooldown"]
	_clear_markers()
	var pp := player.global_position + Vector3(0, 2, 0)
	var radius: float = d["radius"]
	fx.ring(pp, radius, Color8(120, 220, 255), 1.0)
	Sfx.play("beep", null, -4.0, 0.6)
	Sfx.play("whoosh", null, -6.0, 0.7)
	var found := []
	for n in mountain.nodes_root.get_children():
		if n is OreNode and not n.is_queued_for_deletion():
			var dist: float = n.global_position.distance_to(pp)
			if dist <= radius:
				found.append([dist, n])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var maxn: int = d["max"]
	var tier: int = GameState.data["tool_tier"]
	var hl: int = d.get("highlight", 0)
	var shown := 0
	for f in found:
		if shown >= maxn:
			break
		var node: OreNode = f[1]
		var text := "?"
		var col := Color8(200, 230, 255)
		if d.get("names", false):
			text = node.ore_name
			if d.get("lock", false) and tier < node.min_tier:
				text += "\n(нужен: %s)" % Config.tool_def(node.min_tier)["name"]
				col = Color8(255, 150, 140)
			else:
				col = Color(node.def["color"]).lightened(0.35)
			if d.get("value", false):
				text += "\n%s" % Config.fmt(float(node.def["value"]) * float(node.def["gems"]) * Config.world_value(mountain.number))
		var l := Models.label(self, text, Vector3.ZERO, 72, col)
		l.global_position = node.global_position + Vector3(0, 2.2, 0)
		l.no_depth_test = shown < hl or not d.get("names", false)
		markers.append(l)
		if shown < hl:
			var glow := Models.ball(self, 1.6, col, Vector3.ZERO, 10, Models.glow_mat(col, 1.5, 0.35))
			glow.global_position = node.global_position
			glow.material_override.no_depth_test = true
			markers.append(glow)
		shown += 1
	if shown == 0:
		GameState.notify.emit("Сканер: рядом пусто", Color8(200, 200, 210))
	elif not d.get("names", false):
		GameState.notify.emit("Сканер: «там что-то есть» (%d). Улучши сканер, чтобы видеть, что именно" % shown, Color8(200, 230, 255))
	else:
		GameState.notify.emit("Сканер нашёл: %d" % shown, Color8(200, 230, 255))
	scan_id += 1
	var my_id := scan_id
	get_tree().create_timer(9.0).timeout.connect(func(): if my_id == scan_id: _clear_markers())

func _clear_markers() -> void:
	for m in markers:
		if is_instance_valid(m):
			m.queue_free()
	markers.clear()

func _process(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
