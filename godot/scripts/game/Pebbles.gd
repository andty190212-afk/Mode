extends Node3D
class_name Pebbles
## ТОТ САМЫЙ камешек: один настоящий и подделки внутри горы, камнеискатель (Q), переноска в Зал славы.

signal state_changed(state: String)

var mountain: Mountain
var world: World
var player: Player
var fx: Fx
var loot: Loot
var camera_rig: CameraRig

var hidden: Array = []      # {pos: Vector3, real: bool}
var pickups: Array = []     # {node: Node3D, real: bool, pos: Vector3}
var state := "none"         # none / hidden / out / carried / delivered
var start_time := 0.0       # play_time, когда началась охота
var detector_on := false
var beep_timer := 0.0
var signal_strength := 0.0  # 0..1 для интерфейса
var signal_real := false
var arrow: Node3D
var arrow_target = null

func _ready() -> void:
	arrow = Node3D.new()
	add_child(arrow)
	var m := Models.glow_mat(Color8(255, 215, 90), 2.0)
	Models.cyl(arrow, 0.0, 0.7, 1.6, Color.WHITE, Vector3(0, 0, -0.8), Vector3(-PI / 2, 0, 0), 6, m)
	Models.box(arrow, Vector3(0.45, 0.2, 1.4), Color.WHITE, Vector3(0, 0, 0.6), Vector3.ZERO, m)
	arrow.visible = false

## Прячет камешки в новой горе (детерминированно от сида горы)
func setup() -> void:
	clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = mountain.seed_value * 7 + 3
	var n := mountain.number
	var pc: Dictionary = Config.pebble
	var depth := minf(pc["depth_base"] + (n - 1) * pc["depth_per_mountain"], pc["depth_max"])
	var real = _hide_point(depth + rng.randf() * 4.0, rng)
	if real != null:
		hidden.append({"pos": real, "real": true})
	var fakes := mini(pc["fakes_base"] + (n - 1) * pc["fakes_per_mountain"], pc["fakes_max"])
	for i in fakes:
		var p = _hide_point(2.5 + rng.randf() * (depth + 4.0), rng)
		if p != null:
			hidden.append({"pos": p, "real": false})
	start_time = GameState.data["play_time"]
	_set_state("hidden" if real != null else "none")

func _hide_point(depth: float, rng: RandomNumberGenerator):
	var R := mountain.R
	for attempt in 60:
		var a := rng.randf() * TAU
		var rr := R * (0.18 + rng.randf() * 0.6)
		var x := cos(a) * rr
		var z := sin(a) * rr
		var top := mountain.terrain.surface_y(x, z)
		var p := Vector3(x, top - depth, z)
		if p.y > 3.0 and p.distance_to(mountain.core) > 20.0 and mountain.terrain.density_at(p) > 0.5:
			return p
	return null

func clear() -> void:
	hidden.clear()
	for p in pickups:
		if is_instance_valid(p["node"]):
			p["node"].queue_free()
	pickups.clear()
	if player and player.carrying:
		player.set_carry(false)
	state = "none"

func _set_state(s: String) -> void:
	state = s
	state_changed.emit(s)

# ----------------------------------------------------------------------
# Откапывание (вызывается из Mountain.dig)
# ----------------------------------------------------------------------
func on_dig(center: Vector3, radius: float) -> int:
	var found := 0
	for i in range(hidden.size() - 1, -1, -1):
		var h: Dictionary = hidden[i]
		if h["pos"].distance_to(center) <= radius + 1.6:
			hidden.remove_at(i)
			found += 1
			var rest: Vector3 = h["pos"]
			var guard := 0
			while rest.y > 0.5 and mountain.terrain.density_at(rest + Vector3(0, -1.0, 0)) < 0.5 and guard < 40:
				rest.y -= 0.5
				guard += 1
			rest.y += 0.7
			_make_pickup(rest, h["real"])
			if h["real"]:
				_set_state("out")
			Sfx.play("crystal", rest, -2.0, 1.3)
			fx.gem_burst(rest, Color8(255, 236, 170))
			GameState.notify.emit("Блестящий камешек! Подойди и нажми F", Color8(255, 225, 130))
	return found

func _make_pickup(pos: Vector3, real: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos
	var p := Models.ball(root, 0.8, Color.WHITE, Vector3.ZERO, 12, Models.mat(Color8(255, 236, 190), 0.25, 0.35, 0.9))
	p.scale = Vector3(1.1, 0.8, 0.95)
	var l := OmniLight3D.new()
	l.light_color = Color8(255, 230, 150)
	l.light_energy = 1.6
	l.omni_range = 10.0
	root.add_child(l)
	var beam := Models.cyl(root, 0.6, 0.6, 46.0, Color.WHITE, Vector3(0, 23.5, 0), Vector3.ZERO, 8, Models.glow_mat(Color8(255, 235, 150), 1.4, 0.22))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lbl := Models.label(root, "F — подобрать", Vector3(0, 2.2, 0), 64, Color8(255, 240, 200))
	lbl.no_depth_test = true
	pickups.append({"node": root, "real": real, "pos": pos})

# ----------------------------------------------------------------------
# Подбор
# ----------------------------------------------------------------------
func nearest_pickup(from: Vector3, max_dist := 9.0) -> int:
	var best := -1
	var bd := max_dist
	for i in pickups.size():
		var d: float = pickups[i]["node"].global_position.distance_to(from)
		if d < bd:
			bd = d
			best = i
	return best

func try_pickup() -> bool:
	if player.carrying:
		return false
	var i := nearest_pickup(player.global_position + Vector3(0, 1.5, 0))
	if i < 0:
		return false
	var pk: Dictionary = pickups[i]
	var pos: Vector3 = pk["node"].global_position
	pk["node"].queue_free()
	pickups.remove_at(i)
	if pk["real"]:
		player.set_carry(true)
		_set_state("carried")
		Sfx.play("fanfare", null, -4.0)
		GameState.notify.emit("ЭТО ОН! ТОТ САМЫЙ КАМЕШЕК! Неси в Зал славы (золотая стрелка)", Color8(255, 215, 90))
		fx.gem_burst(pos, Color8(255, 220, 120))
	else:
		_fake_joke(pos)
	return true

func _fake_joke(pos: Vector3) -> void:
	var n := mountain.number
	var reward := floorf(Config.fake_reward(n) * GameState.multiplier())
	var jokes: Array = Config.fake_jokes
	var j: Array = jokes[randi() % jokes.size()]
	match j[0]:
		"лягушка":
			Sfx.play("frog", pos)
			_hop_frog(pos)
		"уточка":
			Sfx.play("pop", pos, 0.0, 1.8)
			_duck(pos)
		"конфетти":
			Sfx.play("puff", pos)
			fx.confetti(pos)
		"дым":
			Sfx.play("puff", pos)
			fx.smoke(pos)
		"монеты":
			Sfx.play("sell", pos)
			reward *= 2.0
			fx.sparks(pos, Color8(255, 210, 60), 24)
	GameState.add_coins(reward)
	GameState.data["fakes_found"] += 1
	GameState.unlock("FAKE_PEBBLE")
	fx.float_text(pos + Vector3(0, 1, 0), "+%s" % Config.fmt(reward), Color8(255, 220, 90))
	GameState.notify.emit("%s Подделка. Утешительный приз: +%s" % [j[1], Config.fmt(reward)], Color8(200, 230, 255))

func _hop_frog(pos: Vector3) -> void:
	var f := Node3D.new()
	add_child(f)
	f.global_position = pos
	var green := Models.mat(Color8(90, 190, 70), 0.6)
	var body := Models.ball(f, 0.55, Color.WHITE, Vector3(0, 0.4, 0), 8, green)
	body.scale = Vector3(1.2, 0.8, 1.0)
	for x in [-0.25, 0.25]:
		Models.ball(f, 0.16, Color.WHITE, Vector3(x, 0.85, -0.3), 6, Models.mat(Color.WHITE))
		Models.ball(f, 0.08, Color.WHITE, Vector3(x, 0.88, -0.43), 6, Models.mat(Color.BLACK))
	var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	var tw := create_tween()
	for k in 4:
		var a := f.global_position if k == 0 else pos + dir * 2.5 * k
		var b := pos + dir * 2.5 * (k + 1)
		tw.tween_method(func(t: float): f.global_position = a.lerp(b, t) + Vector3(0, sin(t * PI) * 1.6, 0), 0.0, 1.0, 0.35)
	tw.tween_property(f, "scale", Vector3.ZERO, 0.3)
	tw.tween_callback(f.queue_free)

func _duck(pos: Vector3) -> void:
	var d := Node3D.new()
	add_child(d)
	d.global_position = pos
	var y := Models.mat(Color8(255, 220, 40), 0.4)
	var b := Models.ball(d, 0.6, Color.WHITE, Vector3(0, 0.5, 0), 10, y)
	b.scale = Vector3(1.0, 0.8, 1.3)
	Models.ball(d, 0.38, Color.WHITE, Vector3(0, 1.1, -0.45), 10, y)
	Models.box(d, Vector3(0.3, 0.12, 0.3), Color.WHITE, Vector3(0, 1.05, -0.85), Vector3.ZERO, Models.mat(Color8(255, 140, 30)))
	var tw := create_tween()
	tw.tween_property(d, "global_position", pos + Vector3(0, 3, 0), 1.0).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(d, "rotation:y", TAU * 2.0, 1.0)
	tw.tween_property(d, "scale", Vector3.ZERO, 0.4)
	tw.tween_callback(d.queue_free)

# ----------------------------------------------------------------------
# Доставка, камнеискатель, стрелка
# ----------------------------------------------------------------------
func _process(delta: float) -> void:
	if not player:
		return
	if state == "carried" and player.carrying:
		var hall_pos: Vector3 = Config.pebble["hall_pos"]
		var d := player.global_position - hall_pos
		d.y = 0
		if d.length() <= float(Config.pebble["pedestal_radius"]) + 1.0:
			_deliver()
	_update_detector(delta)
	_update_arrow(delta)
	for p in pickups:
		var n: Node3D = p["node"]
		if is_instance_valid(n) and n.get_child_count() > 0:
			n.get_child(0).rotation.y += delta * 1.5
			n.get_child(0).position.y = sin(Time.get_ticks_msec() / 400.0) * 0.15

func _deliver() -> void:
	player.set_carry(false)
	var n := mountain.number
	var reward := floorf(Config.pebble_reward(n) * GameState.multiplier())
	GameState.add_coins(reward)
	GameState.data["pebbles_found"] += 1
	var elapsed: float = GameState.data["play_time"] - start_time
	var best: float = GameState.data["best_pebble_time"]
	var record := best <= 0.0 or elapsed < best
	if record:
		GameState.data["best_pebble_time"] = elapsed
	mountain.delivered += mountain.move_goal_stones() * float(Config.pebble["progress_boost"])
	GameState.unlock("THE_PEBBLE")
	_set_state("delivered")
	world.set_trophy(true)
	var hp: Vector3 = Config.pebble["hall_pos"]
	Sfx.play("fanfare", null, 0.0)
	Sfx.play("sell", null, -4.0)
	fx.confetti(hp + Vector3(0, 6, 0))
	fx.flash(hp + Vector3(0, 6, 0), Color8(255, 220, 130), 6.0, 30.0, 1.2)
	fx.float_text(hp + Vector3(0, 8, 0), "+%s" % Config.fmt(reward), Color8(255, 220, 90), 120)
	var t := "%d:%02d" % [int(elapsed) / 60, int(elapsed) % 60]
	GameState.notify.emit("ТОТ САМЫЙ КАМЕШЕК в Зале славы! +%s монет, гора сдвинулась на 25%%. Время: %s%s" % [Config.fmt(reward), t, "  НОВЫЙ РЕКОРД!" if record else ""], Color8(255, 215, 90))
	GameState.save_game()

func toggle_detector() -> void:
	detector_on = not detector_on
	player.set_detector(detector_on)
	Sfx.play("click")
	if detector_on:
		GameState.notify.emit("%s включён: пищит чаще, когда камешек близко" % Config.detector[GameState.data["detector_tier"] - 1]["name"], Color8(180, 220, 255))

func detector_def() -> Dictionary:
	return Config.detector[GameState.data["detector_tier"] - 1]

var nearest_d := INF   # расстояние до ближайшего сигнала (даже вне дальности) — для подсказки «тепло/холодно»

## «Расстояние» для искателя: глубина весит меньше — до камешка всё равно копать вниз
func _sig_dist(p: Vector3, pp: Vector3) -> float:
	var hd := Vector2(p.x - pp.x, p.z - pp.z).length()
	return hd + absf(p.y - pp.y) * 0.25

## Подсказка на панели искателя
func detector_hint() -> String:
	if not detector_on:
		return ""
	if hidden.is_empty():
		return "в этой горе сигналов нет"
	var rng: float = detector_def()["range"]
	if signal_strength > 0.0:
		if signal_strength > 0.85:
			return "очень близко — копай здесь!"
		return "сигнал · ближе к писку"
	if nearest_d < rng * 1.6:
		return "тепло — сигнал где-то рядом"
	if nearest_d < rng * 3.0:
		return "прохладно — иди к середине горы"
	return "тишина — поднимись на гору"

func _update_detector(delta: float) -> void:
	signal_strength = 0.0
	signal_real = false
	arrow_target = null
	nearest_d = INF
	if not detector_on:
		return
	var def := detector_def()
	var rng: float = def["range"]
	var pp := player.global_position
	for h in hidden:
		nearest_d = minf(nearest_d, _sig_dist(h["pos"], pp))
	if nearest_d > rng:
		# вне дальности — тихое тиканье, чтобы было слышно, что прибор включён
		beep_timer -= delta
		if beep_timer <= 0.0:
			beep_timer = 2.0
			Sfx.play("click", null, -20.0, 0.6)
		return
	var best_d := rng
	var best = null
	var filter: bool = def.get("filter", false)
	for h in hidden:
		var d: float = _sig_dist(h["pos"], pp)
		if d < best_d:
			best_d = d
			best = h
	# IV отличает подделки: настоящий сигнал важнее
	if filter:
		for h in hidden:
			if h["real"] and _sig_dist(h["pos"], pp) < rng:
				best = h
				best_d = _sig_dist(h["pos"], pp)
	if best == null:
		return
	signal_strength = clampf(1.0 - best_d / rng, 0.0, 1.0)
	signal_real = filter and best["real"]
	if def.get("arrow", false):
		arrow_target = best["pos"]
	beep_timer -= delta
	if beep_timer <= 0.0:
		beep_timer = lerpf(1.3, 0.08, pow(signal_strength, 0.8))
		Sfx.play("beep", null, -8.0 + signal_strength * 4.0, (0.75 if signal_real else 1.0) + signal_strength * 0.6)

func _update_arrow(delta: float) -> void:
	var target = null
	var col := Color8(255, 215, 90)
	if state == "carried":
		target = Config.pebble["hall_pos"]
	elif arrow_target != null:
		target = arrow_target
		col = Color8(255, 90, 90) if signal_real else Color8(120, 200, 255)
	arrow.visible = target != null
	if target == null:
		return
	var from := player.global_position + Vector3(0, 9.5, 0)
	var sc := 1.0
	if camera_rig and camera_rig.first_person:
		# от первого лица стрелка-«компас» парит перед глазами, внизу экрана
		var cb := camera_rig.cam.global_basis
		from = camera_rig.cam.global_position - cb.z * 6.0 - cb.y * 2.4
		sc = 0.45
	arrow.global_position = from
	var flat: Vector3 = target - from
	flat.y = 0
	if flat.length() > 0.5:
		arrow.look_at(from + flat, Vector3.UP)
	arrow.scale = Vector3.ONE * sc
	for mi in arrow.get_children():
		(mi as MeshInstance3D).material_override.albedo_color = col
		(mi as MeshInstance3D).material_override.emission = col

# ----------------------------------------------------------------------
# Сохранение
# ----------------------------------------------------------------------
func export_state() -> Dictionary:
	var h := []
	for x in hidden:
		h.append([x["pos"].x, x["pos"].y, x["pos"].z, x["real"]])
	var p := []
	for x in pickups:
		p.append([x["pos"].x, x["pos"].y, x["pos"].z, x["real"]])
	var st := state
	if st == "carried":
		st = "out"   # при загрузке камешек снова лежит на месте находки
		var lp := player.global_position + Vector3(0, 1.0, 0)
		p.append([lp.x, lp.y, lp.z, true])
	return {"hidden": h, "pickups": p, "state": st, "start": start_time}

func import_state(d: Dictionary) -> void:
	clear()
	for x in d.get("hidden", []):
		hidden.append({"pos": Vector3(x[0], x[1], x[2]), "real": bool(x[3])})
	for x in d.get("pickups", []):
		_make_pickup(Vector3(x[0], x[1], x[2]), bool(x[3]))
	start_time = float(d.get("start", GameState.data["play_time"]))
	_set_state(str(d.get("state", "hidden")))
	world.set_trophy(state == "delivered")
