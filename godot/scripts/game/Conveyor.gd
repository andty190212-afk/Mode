extends Node3D
class_name Conveyor
## Конвейеры: игрок сам строит линию «приёмная воронка → ленты → переработчик» (режим стройки — C).
## Сетка 4×4, у каждой клетки направление. Камни из воронки едут по ленте и продаются в переработчике.

signal delivered(stones: float, value: float)

const DIRS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]  # 0:+Z 1:+X 2:-Z 3:-X
const KIND_CHAR := {"belt": "b", "hopper": "h", "booster": "s", "crusher": "c"}
const CHAR_KIND := {"b": "belt", "h": "hopper", "s": "booster", "c": "crusher"}
const KINDS := ["belt", "hopper", "booster", "crusher"]
const BELT_Y := 1.25
const MAX_ITEMS := 1500
const PROCESSOR_DROP := Vector3(0, 7.6, 137)

var world: World
var mountain: Mountain
var player: Player
var loot: Loot
var fx: Fx

var CELL := 4.0
var grid := {}       # Vector2i -> {kind, dir, node}
var hoppers := {}    # Vector2i -> состояние воронки
var items: Array = []
var mm: MultiMeshInstance3D
var belt_mat: ShaderMaterial
var boost_mat: ShaderMaterial
var m_frame: StandardMaterial3D
var m_steel: StandardMaterial3D
var m_rubber: StandardMaterial3D
var m_yellow: StandardMaterial3D
var m_orange: StandardMaterial3D
var m_dark: StandardMaterial3D
var rollers: Array = []
var t := 0.0
var paths_dirty := true
var dump_t := 0.0
var label_t := 0.0
var speed := 6.0

# стройка
var build_on := false
var sel := 0
var dir := 0
var demolish := false
var ghost: Node3D
var ghost_mat: StandardMaterial3D
var ghost_box: MeshInstance3D
var ghost_arrow: MeshInstance3D
var aim_cell := Vector2i.ZERO
var aim_valid := false
var aim_msg := ""
var drag_last = null
var dragging := false
# интерфейс
var ui: CanvasLayer
var panel: PanelContainer
var slot_panels: Array = []
var slot_counts: Array = []
var msg_lbl: Label
var mode_lbl: Label

func _ready() -> void:
	CELL = float(Config.belt["cell"])
	belt_mat = ShaderMaterial.new()
	belt_mat.shader = load("res://shaders/belt.gdshader")
	boost_mat = ShaderMaterial.new()
	boost_mat.shader = belt_mat.shader
	boost_mat.set_shader_parameter("arrow_col", Color8(255, 105, 40))
	boost_mat.set_shader_parameter("glow", 2.2)
	boost_mat.set_shader_parameter("base_col", Color8(36, 30, 30))
	m_frame = Models.metal_mat(Color8(78, 84, 94), 0.45)
	m_steel = Models.metal_mat(Color8(170, 176, 184), 0.3)
	m_rubber = Models.rubber(Color8(28, 28, 31))
	m_yellow = Models.paint(Color8(242, 182, 40), 0.5, 0.2)
	m_orange = Models.paint(Color8(240, 110, 40), 0.45, 0.2)
	m_dark = Models.mat(Color8(22, 20, 20), 0.95)
	# камни на ленте — один MultiMesh на все
	mm = MultiMeshInstance3D.new()
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = Models.rock_mesh(0.55, 5)
	m.instance_count = MAX_ITEMS
	m.visible_instance_count = 0
	mm.multimesh = m
	var rm := StandardMaterial3D.new()
	rm.vertex_color_use_as_albedo = true
	rm.roughness = 0.92
	mm.material_override = rm
	mm.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 200, 4000))
	add_child(mm)
	refresh_speed()
	_build_ghost()
	_build_ui()

# ----------------------------------------------------------------------
# Сетка и правила стройки
# ----------------------------------------------------------------------
func cell_center(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL, 0.0, c.y * CELL)

func to_cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))

## Клетка уже внутри приёмной зоны переработчика (туда лента «впадает»)
func in_intake(c: Vector2i) -> bool:
	var p := cell_center(c)
	var d := p - world.processor_intake
	d.y = 0.0
	if d.length() < 10.5:
		return true
	var pp: Vector3 = Config.mountain["processor_pos"]
	return absf(p.x) < 9.5 and p.z > pp.z + 3.0 and p.z < pp.z + 18.0

func check_cell(c: Vector2i) -> String:
	if grid.has(c):
		return "Клетка занята"
	var p := cell_center(c)
	var flat := Vector2(p.x - mountain.center.x, p.z - mountain.center.z).length()
	if flat < mountain.R + float(Config.belt["mountain_gap"]):
		return "Слишком близко к горе"
	if flat > float(Config.belt["build_radius"]):
		return "Слишком далеко"
	if in_intake(c):
		return "Здесь переработчик — веди ленту к нему"
	if p.distance_to(Config.mountain["site_center"]) < float(Config.mountain["max_radius"]) * 0.72 + 18.0:
		return "Здесь стройка горы"
	if p.distance_to(Config.mountain["spawn_pos"]) < 7.0:
		return "Здесь точка появления"
	if p.distance_to(Config.pebble["hall_pos"]) < 22.0:
		return "Здесь Зал славы"
	if p.distance_to(Vector3(62, 0, 128)) < 11.0:
		return "Здесь лавка"
	if world.blocked_at(p.x, p.z, 1.9):
		return "Мешает дерево или фонарь"
	if is_inside_tree():
		var q := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(3.6, 4.0, 3.6)
		q.shape = bs
		q.transform = Transform3D(Basis(), p + Vector3(0, 2.4, 0))
		q.collision_mask = 8
		for hit in get_world_3d().direct_space_state.intersect_shape(q, 4):
			var col: Object = hit["collider"]
			if col is Node and not (col as Node).has_meta("conveyor"):
				return "Мешает постройка"
	return ""

func count(kind: String) -> int:
	var n := 0
	for c in grid:
		if grid[c]["kind"] == kind:
			n += 1
	return n

# ----------------------------------------------------------------------
# Поставить / снести / повернуть
# ----------------------------------------------------------------------
func place(kind: String, c: Vector2i, d: int, free := false) -> String:
	var def := Config.piece_def(kind)
	if def.is_empty():
		return "?"
	if count(kind) >= int(def["max"]):
		return "Лимит: %d шт." % int(def["max"])
	var err := check_cell(c)
	if err != "":
		return err
	if not free:
		var price := float(def["price"])
		if not GameState.spend(price):
			return "Не хватает %s монет" % Config.fmt(price - GameState.coins())
	_create(kind, c, posmod(d, 4))
	if not free:
		save_layout()
	paths_dirty = true
	return ""

func remove(c: Vector2i) -> String:
	if not grid.has(c):
		return "Здесь нечего сносить"
	var p: Dictionary = grid[c]
	var def := Config.piece_def(p["kind"])
	var refund := float(def["price"])
	if hoppers.has(c):
		var h: Dictionary = hoppers[c]
		refund += floorf(float(h["value"]) * GameState.multiplier())
		hoppers.erase(c)
	(p["node"] as Node).queue_free()
	grid.erase(c)
	GameState.add_coins(refund)
	save_layout()
	paths_dirty = true
	return "+%s монет" % Config.fmt(refund)

func rotate_piece(c: Vector2i, d: int) -> void:
	if not grid.has(c):
		return
	var p: Dictionary = grid[c]
	p["dir"] = posmod(d, 4)
	(p["node"] as Node3D).rotation.y = p["dir"] * PI * 0.5
	save_layout()
	paths_dirty = true

func clear_all() -> void:
	for c in grid.keys():
		(grid[c]["node"] as Node).queue_free()
	grid.clear()
	hoppers.clear()
	items.clear()
	rollers.clear()
	paths_dirty = true

## Новая гора шире — снять детали, которые оказались слишком близко, деньги вернуть
func clear_zone() -> float:
	var refund := 0.0
	for c in grid.keys():
		var p := cell_center(c)
		if Vector2(p.x, p.z).length() < mountain.R + float(Config.belt["mountain_gap"]):
			refund += float(Config.piece_def(grid[c]["kind"])["price"])
			if hoppers.has(c):
				refund += float(hoppers[c]["value"])
				hoppers.erase(c)
			(grid[c]["node"] as Node).queue_free()
			grid.erase(c)
	if refund > 0.0:
		GameState.add_coins(refund)
		GameState.notify.emit("Гора выросла и задела конвейер. Возвращено %s монет" % Config.fmt(refund), Color8(255, 200, 120))
		save_layout()
		paths_dirty = true
	return refund

# ----------------------------------------------------------------------
# Модели деталей (вперёд — по +Z)
# ----------------------------------------------------------------------
func _create(kind: String, c: Vector2i, d: int) -> void:
	var n := Node3D.new()
	n.name = "%s_%d_%d" % [kind, c.x, c.y]
	add_child(n)
	n.position = cell_center(c)
	n.rotation.y = d * PI * 0.5
	match kind:
		"belt": _model_belt(n, false)
		"booster": _model_belt(n, true)
		"hopper": _model_hopper(n)
		"crusher": _model_crusher(n)
	grid[c] = {"kind": kind, "dir": d, "node": n}
	if kind == "hopper":
		var lbl := Models.label(n, "", Vector3(0, 6.2, 0), 70, Color(1, 1, 1, 0.95), 12)
		lbl.top_level = false
		hoppers[c] = {"buffer": 0.0, "value": 0.0, "color": Color8(132, 124, 112), "next_emit": 0.0,
			"ok": false, "pts": PackedVector3Array(), "cum": PackedFloat32Array(), "mult": 1.0, "label": lbl, "pile": n.get_node("Pile")}
	if world and world.grass:
		world.grass.clear_radius(cell_center(c), 2.4)

func _model_belt(n: Node3D, booster: bool) -> void:
	for x in [-1.85, 1.85]:
		Models.box(n, Vector3(0.3, 0.5, 4.0), Color.WHITE, Vector3(x, 0.95, 0), Vector3.ZERO, m_frame, 0.06)
		for z in [-1.5, 1.5]:
			Models.box(n, Vector3(0.26, 0.8, 0.26), Color.WHITE, Vector3(x * 0.9, 0.4, z), Vector3.ZERO, m_frame, 0.04)
	Models.box(n, Vector3(3.4, 0.3, 3.96), Color.WHITE, Vector3(0, 0.84, 0), Vector3.ZERO, m_rubber, 0.03)
	for z in [-1.9, 1.9]:
		Models.cyl(n, 0.2, 0.2, 3.45, Color.WHITE, Vector3(0, 0.86, z), Vector3(0, 0, PI / 2), 10, m_steel)
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.4, 4.0)
	var top := MeshInstance3D.new()
	top.mesh = pm
	top.material_override = boost_mat if booster else belt_mat
	top.position = Vector3(0, 1.0, 0)
	n.add_child(top)
	if booster:
		Models.box(n, Vector3(0.7, 0.7, 1.6), Color.WHITE, Vector3(2.2, 0.75, 0), Vector3.ZERO, m_orange, 0.08)
		Models.box(n, Vector3(0.08, 0.3, 1.2), Color.WHITE, Vector3(2.56, 0.8, 0), Vector3.ZERO, Models.glow_mat(Color8(255, 140, 60), 3.0))

func _model_hopper(n: Node3D) -> void:
	for x in [-1.5, 1.5]:
		for z in [-1.5, 1.5]:
			Models.box(n, Vector3(0.35, 1.6, 0.35), Color.WHITE, Vector3(x, 0.8, z), Vector3.ZERO, m_frame, 0.04)
	Models.box(n, Vector3(3.6, 1.1, 3.6), Color.WHITE, Vector3(0, 1.95, 0), Vector3.ZERO, m_yellow, 0.12)
	for k in 3:
		Models.box(n, Vector3(3.64, 0.14, 0.5), Color.WHITE, Vector3(0, 1.65 + k * 0.32, -1.6), Vector3(0, 0, 0.5), m_dark, 0.0)
	Models.cyl(n, 2.75, 1.55, 2.0, Color.WHITE, Vector3(0, 3.5, 0), Vector3(0, PI / 4, 0), 4, m_steel)
	Models.cyl(n, 2.45, 2.45, 0.06, Color.WHITE, Vector3(0, 4.42, 0), Vector3(0, PI / 4, 0), 4, m_dark, false)
	# выходной лоток к ленте
	Models.box(n, Vector3(2.0, 0.25, 1.3), Color.WHITE, Vector3(0, 1.35, 1.9), Vector3(-0.25, 0, 0), m_steel, 0.05)
	var pile := Node3D.new()
	pile.name = "Pile"
	pile.position = Vector3(0, 4.3, 0)
	n.add_child(pile)
	Models.rock(pile, 1.6, Color8(132, 124, 112), Vector3.ZERO, 9)
	pile.visible = false
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	body.set_meta("conveyor", true)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.6, 4.4, 3.6)
	cs.shape = bs
	cs.position = Vector3(0, 2.2, 0)
	body.add_child(cs)
	n.add_child(body)

func _model_crusher(n: Node3D) -> void:
	_model_belt(n, false)
	# корпус-тоннель над лентой: камни заезжают в тёмный проём
	Models.box(n, Vector3(3.9, 2.0, 3.3), Color.WHITE, Vector3(0, 2.2, 0), Vector3.ZERO, m_yellow, 0.14)
	for z in [-1.66, 1.66]:
		Models.box(n, Vector3(3.0, 1.25, 0.06), Color.WHITE, Vector3(0, 1.75, z), Vector3.ZERO, m_dark, 0.0)
	# предупреждающие полосы
	for k in 5:
		Models.box(n, Vector3(0.36, 0.5, 0.05), Color.WHITE, Vector3(-1.6 + k * 0.8, 2.95, -1.68), Vector3(0, 0, 0.6), m_dark, 0.0)
	# приёмный короб и валки сверху
	Models.box(n, Vector3(3.2, 0.7, 2.6), Color.WHITE, Vector3(0, 3.55, 0), Vector3.ZERO, m_frame, 0.08)
	Models.box(n, Vector3(2.8, 0.05, 2.2), Color.WHITE, Vector3(0, 3.91, 0), Vector3.ZERO, m_dark, 0.0)
	for z in [-0.5, 0.5]:
		var r := Node3D.new()
		r.position = Vector3(0, 3.95, z)
		n.add_child(r)
		Models.cyl(r, 0.4, 0.4, 2.6, Color.WHITE, Vector3.ZERO, Vector3(0, 0, PI / 2), 10, m_steel)
		for k in 6:
			var a := k * TAU / 6.0
			Models.box(r, Vector3(2.6, 0.2, 0.2), Color.WHITE, Vector3(0, sin(a) * 0.42, cos(a) * 0.42), Vector3(a, 0, 0), m_frame, 0.0)
		rollers.append([r, 1.0 if z < 0.0 else -1.0])
	# моторчик сбоку
	Models.cyl(n, 0.5, 0.5, 0.6, Color.WHITE, Vector3(2.25, 2.4, 0), Vector3(0, 0, PI / 2), 10, m_orange)
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	body.set_meta("conveyor", true)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.9, 3.2, 3.3)
	cs.shape = bs
	cs.position = Vector3(0, 2.4, 0)
	body.add_child(cs)
	n.add_child(body)

# ----------------------------------------------------------------------
# Пути камней
# ----------------------------------------------------------------------
func refresh_speed() -> void:
	speed = Config.belt_speed(int(GameState.data.get("belt_speed", 0)))
	belt_mat.set_shader_parameter("speed", speed * 0.5)
	boost_mat.set_shader_parameter("speed", speed)
	paths_dirty = true

func _rebuild_paths() -> void:
	paths_dirty = false
	for hc in hoppers.keys():
		var h: Dictionary = hoppers[hc]
		var cells: Array = [hc]
		var visited := {hc: true}
		var cur: Vector2i = hc
		var ok := false
		while cells.size() < 240:
			var nxt: Vector2i = cur + DIRS[grid[cur]["dir"]]
			if in_intake(nxt):
				ok = true
				break
			if not grid.has(nxt) or grid[nxt]["kind"] == "hopper" or visited.has(nxt):
				break
			visited[nxt] = true
			cells.append(nxt)
			cur = nxt
		h["ok"] = ok
		var pts := PackedVector3Array()
		var cum := PackedFloat32Array()
		var tt := 0.0
		var crushers := 0
		pts.append(cell_center(hc) + Vector3(0, 4.0, 0))
		cum.append(0.0)
		for i in cells.size():
			var c: Vector2i = cells[i]
			var p := cell_center(c) + Vector3(0, BELT_Y, 0)
			if i == 0:
				p += Vector3(DIRS[grid[c]["dir"]].x, 0, DIRS[grid[c]["dir"]].y) * 2.0
				tt += 0.6
			else:
				var prev: Vector2i = cells[i - 1]
				var k := 2.0 if grid[prev]["kind"] == "booster" else 1.0
				tt += pts[pts.size() - 1].distance_to(p) / (speed * k)
			pts.append(p)
			cum.append(tt)
			if grid[c]["kind"] == "crusher":
				crushers += 1
		# край последней клетки и бросок в воронку переработчика
		var last: Vector2i = cells[cells.size() - 1]
		var dl: Vector2i = DIRS[grid[last]["dir"]]
		var edge := cell_center(last) + Vector3(dl.x * 2.0, BELT_Y, dl.y * 2.0)
		if cells.size() > 1:
			tt += pts[pts.size() - 1].distance_to(edge) / (speed * (2.0 if grid[last]["kind"] == "booster" else 1.0))
			pts.append(edge)
			cum.append(tt)
		tt += maxf(edge.distance_to(PROCESSOR_DROP) / (speed * 1.6), 0.5)
		pts.append(PROCESSOR_DROP)
		cum.append(tt)
		h["pts"] = pts
		h["cum"] = cum
		h["mult"] = 1.0 + minf(crushers, Config.belt["max_crushers"]) * Config.belt["crusher_bonus"]
		h["crushers"] = crushers

func add_to_hopper(c: Vector2i, stones: float, value: float) -> bool:
	if not hoppers.has(c) or stones <= 0.0:
		return false
	hoppers[c]["buffer"] += stones
	hoppers[c]["value"] += value
	return true

func nearest_hopper(pos: Vector3) -> Variant:
	var best = null
	var bd := 1e9
	for hc in hoppers:
		var p := cell_center(hc)
		var d := Vector2(pos.x - p.x, pos.z - p.z).length()
		if d < bd and absf(pos.y - p.y) < 9.0:
			bd = d
			best = hc
	if best != null and bd <= float(Config.belt["dump_radius"]):
		return best
	return null

# ----------------------------------------------------------------------
# Кадр
# ----------------------------------------------------------------------
func _process(delta: float) -> void:
	t += delta
	if paths_dirty:
		_rebuild_paths()
	for r in rollers:
		if is_instance_valid(r[0]):
			(r[0] as Node3D).rotation.x += delta * 6.0 * float(r[1])
	# игрок высыпает рюкзак в свою воронку
	dump_t -= delta
	if player and dump_t <= 0.0 and GameState.bag_count() > 0.0:
		var hc = nearest_hopper(player.global_position)
		if hc != null:
			dump_t = 0.6
			var r := GameState.empty_bag()
			add_to_hopper(hc, r[0], r[1])
			var top := cell_center(hc) + Vector3(0, 4.6, 0)
			if loot:
				for i in clampi(int(ceil(float(r[0]) / 15.0)), 2, 8):
					var from := player.global_position + Vector3(0, 3.5, 0)
					get_tree().create_timer(i * 0.05).timeout.connect(func(): loot.fly_visual(from, top, Color8(140, 125, 110), 1.0, 0.45))
			Sfx.play("pop", top, -4.0, 0.8)
			GameState.notify.emit("Высыпано в воронку: %s камней — едут к переработчику" % Config.fmt(r[0]), Color8(200, 220, 255))
			GameState.bag_changed.emit(GameState.bag_count(), GameState.capacity())
	# выпуск камней из воронок
	for hc in hoppers:
		var h: Dictionary = hoppers[hc]
		if h["buffer"] > 0.0 and h["ok"] and t >= h["next_emit"]:
			var take := minf(h["buffer"], maxf(8.0, h["buffer"] * 0.22))
			var val: float = h["value"] * (take / h["buffer"])
			h["buffer"] -= take
			h["value"] -= val
			if h["buffer"] < 0.01:
				h["buffer"] = 0.0
				h["value"] = 0.0
			h["next_emit"] = t + float(Config.belt["emit_interval"])
			if items.size() < MAX_ITEMS:
				var cum: PackedFloat32Array = h["cum"]
				items.append({"pts": h["pts"], "cum": cum, "total": cum[cum.size() - 1], "t": 0.0, "k": 0,
					"stones": take, "value": val, "mult": h["mult"], "color": (h["color"] as Color).lightened(randf() * 0.25),
					"size": clampf(0.75 + log(take) * 0.08, 0.75, 1.5), "spin": randf() * TAU})
			else:
				delivered.emit(take, val * float(h["mult"]))
	# движение камней
	var mmm := mm.multimesh
	var i := 0
	while i < items.size():
		var it: Dictionary = items[i]
		it["t"] += delta
		if it["t"] >= it["total"]:
			delivered.emit(it["stones"], it["value"] * it["mult"])
			items[i] = items[items.size() - 1]
			items.pop_back()
			continue
		i += 1
	mmm.visible_instance_count = items.size()
	for n in items.size():
		var it: Dictionary = items[n]
		var p := _item_pos(it)
		var s: float = it["size"]
		var spin: float = it["spin"] + float(it["t"]) * (3.0 if int(it["k"]) >= (it["pts"] as PackedVector3Array).size() - 2 else 0.4)
		mmm.set_instance_transform(n, Transform3D(Basis(Vector3(0.3, 1, 0.2).normalized(), spin).scaled(Vector3(s, s * 0.8, s)), p))
		mmm.set_instance_color(n, it["color"])
	# надписи и кучки в воронках
	label_t -= delta
	if label_t <= 0.0:
		label_t = 0.25
		for hc in hoppers:
			var h: Dictionary = hoppers[hc]
			var lbl: Label3D = h["label"]
			if not h["ok"]:
				lbl.text = "НЕТ ПУТИ К ПЕРЕРАБОТЧИКУ\nразверни ленту (R)"
				lbl.modulate = Color8(255, 110, 100)
			elif h["buffer"] > 0.0:
				lbl.text = "%s камней" % Config.fmt(floorf(h["buffer"]))
				lbl.modulate = Color(1, 1, 1, 0.95)
			else:
				lbl.text = "Воронка · подойди с камнями" + ("\nДробилок: %d (+%d%%)" % [h["crushers"], int((float(h["mult"]) - 1.0) * 100.0)] if int(h.get("crushers", 0)) > 0 else "")
				lbl.modulate = Color(0.85, 0.95, 1.0, 0.85)
			var pile: Node3D = h["pile"]
			pile.visible = h["buffer"] > 0.0
			var ps := clampf(0.45 + log(1.0 + float(h["buffer"])) * 0.1, 0.45, 1.25)
			pile.scale = Vector3(ps, ps * 0.6, ps)
	if build_on:
		_update_ui()

func _item_pos(it: Dictionary) -> Vector3:
	var cum: PackedFloat32Array = it["cum"]
	var pts: PackedVector3Array = it["pts"]
	var k: int = it["k"]
	var tt: float = it["t"]
	while k < cum.size() - 2 and tt > cum[k + 1]:
		k += 1
	it["k"] = k
	var u := clampf((tt - cum[k]) / maxf(cum[k + 1] - cum[k], 0.0001), 0.0, 1.0)
	var p := pts[k].lerp(pts[k + 1], u)
	if k == pts.size() - 2:
		p.y += sin(u * PI) * 4.0
	elif k == 0:
		p.y = lerpf(pts[0].y, pts[1].y, u * u)
	return p

# ----------------------------------------------------------------------
# Сохранение
# ----------------------------------------------------------------------
func save_layout() -> void:
	var out: PackedStringArray = []
	for c in grid:
		var p: Dictionary = grid[c]
		var s := "%s,%d,%d,%d" % [KIND_CHAR[p["kind"]], c.x, c.y, p["dir"]]
		if hoppers.has(c) and hoppers[c]["buffer"] > 0.0:
			s += ",%.1f,%.1f" % [hoppers[c]["buffer"], hoppers[c]["value"]]
		out.append(s)
	GameState.data["layout"] = ";".join(out)
	GameState.dirty = true

func restore() -> void:
	clear_all()
	var layout: String = GameState.data.get("layout", "")
	if layout == "":
		return
	var refund := 0.0
	for entry in layout.split(";", false):
		var f := entry.split(",")
		if f.size() < 4 or not CHAR_KIND.has(f[0]):
			continue
		var kind: String = CHAR_KIND[f[0]]
		var c := Vector2i(int(f[1]), int(f[2]))
		var err := place(kind, c, int(f[3]), true)
		if err != "":
			refund += float(Config.piece_def(kind)["price"])
		elif kind == "hopper" and f.size() >= 6:
			add_to_hopper(c, float(f[4]), float(f[5]))
	if refund > 0.0:
		GameState.add_coins(refund)
		GameState.notify.emit("Часть конвейера не поместилась — возвращено %s монет" % Config.fmt(refund), Color8(255, 200, 120))
	save_layout()

# ----------------------------------------------------------------------
# Режим стройки
# ----------------------------------------------------------------------
func _build_ghost() -> void:
	ghost = Node3D.new()
	ghost.top_level = true
	add_child(ghost)
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.albedo_color = Color(0.3, 1.0, 0.45, 0.35)
	ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ghost_box = MeshInstance3D.new()
	ghost_box.mesh = BoxMesh.new()
	ghost_box.material_override = ghost_mat
	ghost_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.add_child(ghost_box)
	# стрелка направления
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := [Vector3(-1.3, 0, 0.2), Vector3(0, 0, 1.9), Vector3(1.3, 0, 0.2),
		Vector3(-0.5, 0, -1.6), Vector3(-0.5, 0, 0.2), Vector3(0.5, 0, 0.2),
		Vector3(-0.5, 0, -1.6), Vector3(0.5, 0, 0.2), Vector3(0.5, 0, -1.6)]
	for v in tri:
		st.add_vertex(v)
	ghost_arrow = MeshInstance3D.new()
	ghost_arrow.mesh = st.commit()
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.albedo_color = Color(1, 1, 1, 0.9)
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.no_depth_test = true
	ghost_arrow.material_override = am
	ghost.add_child(ghost_arrow)
	ghost.visible = false

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 2
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	ui.add_child(root)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.glass(18, 0.86))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.place(panel, 0.5, 1, 0, -128)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	mode_lbl = UiTheme.lbl("СТРОЙКА КОНВЕЙЕРА", 16, UiTheme.ACCENT, true)
	mode_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(mode_lbl)
	top.add_child(UiTheme.lbl("Линия: воронка → ленты → переработчик", 13, UiTheme.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var pieces: Array = Config.belt["pieces"]
	for i in pieces.size():
		var d: Dictionary = pieces[i]
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(178, 0)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pc)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 0)
		pc.add_child(pv)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		pv.add_child(h)
		h.add_child(UiTheme.keycap(str(i + 1), 13))
		h.add_child(UiTheme.lbl(d["name"], 15, UiTheme.TEXT, true))
		var cl := UiTheme.lbl("", 13, UiTheme.MUTED)
		pv.add_child(cl)
		slot_panels.append(pc)
		slot_counts.append(cl)
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 14)
	v.add_child(hints)
	for kh in [["ЛКМ", "поставить (тяни — линия)"], ["ПКМ", "снести"], ["R", "повернуть"], ["X", "режим сноса"], ["C", "выйти"]]:
		hints.add_child(UiTheme.key_hint(kh[0], kh[1], 13))
	msg_lbl = UiTheme.lbl("", 14, UiTheme.MUTED, true)
	v.add_child(msg_lbl)
	panel.visible = false

func _update_ui() -> void:
	var pieces: Array = Config.belt["pieces"]
	for i in pieces.size():
		var d: Dictionary = pieces[i]
		var pc: PanelContainer = slot_panels[i]
		var on := i == sel and not demolish
		pc.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(1.0, 0.79, 0.29, 0.2) if on else UiTheme.CARD, 10, 2 if on else 0, UiTheme.ACCENT if on else UiTheme.LINE))
		(slot_counts[i] as Label).text = "%s монет · %d/%d" % [Config.fmt(d["price"]), count(d["kind"]), int(d["max"])]
	mode_lbl.text = "СНОС: ЛКМ — снести деталь (деньги вернутся)" if demolish else "СТРОЙКА КОНВЕЙЕРА · %s" % pieces[sel]["desc"]
	mode_lbl.add_theme_color_override("font_color", UiTheme.BAD if demolish else UiTheme.ACCENT)
	if not aim_valid:
		msg_lbl.text = "Наведи прицел на землю"
		msg_lbl.add_theme_color_override("font_color", UiTheme.MUTED)
	elif aim_msg != "":
		msg_lbl.text = aim_msg
		msg_lbl.add_theme_color_override("font_color", UiTheme.BAD)
	else:
		msg_lbl.text = "Можно ставить" if not demolish else "Снести эту деталь"
		msg_lbl.add_theme_color_override("font_color", UiTheme.GOOD)

func toggle_build() -> void:
	set_build(not build_on)

func set_build(on: bool) -> void:
	build_on = on
	demolish = false
	dragging = false
	drag_last = null
	panel.visible = on
	ghost.visible = false
	if on:
		_update_ui()

func select(i: int) -> void:
	sel = clampi(i, 0, KINDS.size() - 1)
	demolish = false
	Sfx.play("click")

func toggle_demolish() -> void:
	demolish = not demolish
	Sfx.play("click")

func rotate_action() -> void:
	if aim_valid and grid.has(aim_cell) and not demolish:
		rotate_piece(aim_cell, int(grid[aim_cell]["dir"]) + 1)
	dir = posmod(dir + 1, 4)
	Sfx.play("click")

## Обновить прицел стройки по лучу из камеры
func update_aim(hit: Dictionary) -> void:
	aim_valid = not hit.is_empty()
	if not aim_valid:
		ghost.visible = false
		return
	aim_cell = to_cell(hit["position"])
	var kind: String = KINDS[sel]
	if demolish:
		aim_msg = "" if grid.has(aim_cell) else "Здесь нечего сносить"
	elif grid.has(aim_cell):
		aim_msg = "Клетка занята · R — повернуть, ПКМ — снести"
	else:
		aim_msg = check_cell(aim_cell)
		var def := Config.piece_def(kind)
		if aim_msg == "" and count(kind) >= int(def["max"]):
			aim_msg = "Лимит: %d шт." % int(def["max"])
		elif aim_msg == "" and GameState.coins() < float(def["price"]):
			aim_msg = "Не хватает %s монет" % Config.fmt(float(def["price"]) - GameState.coins())
	ghost.visible = true
	ghost.global_position = cell_center(aim_cell)
	var hgt := 1.3
	if grid.has(aim_cell):
		hgt = 4.6 if grid[aim_cell]["kind"] == "hopper" else (3.9 if grid[aim_cell]["kind"] == "crusher" else 1.3)
	elif not demolish:
		hgt = 4.6 if kind == "hopper" else (3.9 if kind == "crusher" else 1.3)
	(ghost_box.mesh as BoxMesh).size = Vector3(3.9, hgt, 3.9)
	ghost_box.position = Vector3(0, hgt * 0.5, 0)
	var shown_dir := dir
	if grid.has(aim_cell):
		shown_dir = grid[aim_cell]["dir"]
	ghost_arrow.position = Vector3(0, hgt + 0.15, 0)
	ghost_arrow.rotation.y = shown_dir * PI * 0.5
	var col := Color(0.3, 1.0, 0.45, 0.33)
	if demolish:
		col = Color(1.0, 0.35, 0.3, 0.4) if grid.has(aim_cell) else Color(1, 1, 1, 0.15)
	elif aim_msg != "":
		col = Color(1.0, 0.85, 0.3, 0.3) if grid.has(aim_cell) else Color(1.0, 0.3, 0.3, 0.33)
	ghost_mat.albedo_color = col

func press() -> void:
	if not aim_valid:
		return
	if demolish:
		_try_remove(aim_cell)
		return
	dragging = true
	drag_last = null
	_try_place(aim_cell, dir)

func release() -> void:
	dragging = false
	drag_last = null

func remove_at_aim() -> void:
	if aim_valid:
		_try_remove(aim_cell)

## Тянем с зажатой ЛКМ — ставим линию и разворачиваем её по ходу
func drag_update() -> void:
	if not dragging or not aim_valid or demolish or drag_last == null:
		return
	var guard := 0
	while drag_last != aim_cell and guard < 6:
		guard += 1
		var diff: Vector2i = aim_cell - drag_last
		var step := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
		var d := DIRS.find(step)
		if grid.has(drag_last) and grid[drag_last]["dir"] != d and grid[drag_last]["kind"] != "hopper":
			rotate_piece(drag_last, d)
		elif grid.has(drag_last) and grid[drag_last]["kind"] == "hopper" and grid[drag_last]["dir"] != d:
			rotate_piece(drag_last, d)
		var nc: Vector2i = drag_last + step
		dir = d
		if grid.has(nc):
			drag_last = nc
			continue
		if not _try_place(nc, d):
			dragging = false
			return

func _try_place(c: Vector2i, d: int) -> bool:
	var kind: String = KINDS[sel]
	if grid.has(c):
		drag_last = c
		return true
	var err := place(kind, c, d)
	if err != "":
		Sfx.play("error")
		GameState.notify.emit(err, UiTheme.BAD)
		return false
	drag_last = c
	Sfx.play("pop", cell_center(c), -2.0, 1.2)
	if fx:
		fx.dust(cell_center(c) + Vector3(0, 0.5, 0), Color8(150, 140, 120), 2.5)
	if kind == "hopper":
		sel = 0  # после воронки сразу — ленты
	return true

func _try_remove(c: Vector2i) -> void:
	if not grid.has(c):
		return
	var msg := remove(c)
	Sfx.play("puff", cell_center(c), -2.0)
	if fx:
		fx.dust(cell_center(c) + Vector3(0, 1, 0), Color8(150, 140, 120), 3.0)
	GameState.notify.emit("Снесено: %s" % msg, Color8(255, 220, 140))
