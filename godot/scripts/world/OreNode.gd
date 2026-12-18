extends StaticBody3D
class_name OreNode
## Рудная жила внутри горы. Видна, когда её откопали. Твёрдую руду слабым инструментом не расколоть.

var ore_name := ""
var def: Dictionary = {}
var hp := 1.0
var max_hp := 1.0
var min_tier := 1
var node_id := 0
var kind := "ore"      # ore / weak
var label: Label3D
var visual: Node3D
var shake_t := 0.0
var label_t := 0.0

func setup(name_: String, def_: Dictionary, mountain_number: int, id: int, rng: RandomNumberGenerator) -> void:
	ore_name = name_
	def = def_
	node_id = id
	min_tier = int(def["min_tier"])
	max_hp = float(def["hp"]) * (1.0 + (mountain_number - 1) * 0.6)
	hp = max_hp
	collision_layer = 2
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.7
	cs.shape = sh
	add_child(cs)
	visual = Node3D.new()
	add_child(visual)
	_build_visual(rng)
	rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0, TAU), rng.randf_range(-0.4, 0.4))

func _build_visual(rng: RandomNumberGenerator) -> void:
	var c: Color = def["color"]
	var glow: bool = def.get("glow", false)
	match def["shape"]:
		"crystal":
			Models.rock(visual, 1.3, Color(0.35, 0.33, 0.32), Vector3(0, -0.4, 0), rng.randi() % 100)
			for n in rng.randi_range(3, 5):
				var a := rng.randf_range(0, TAU)
				var tilt := rng.randf_range(0.15, 0.7)
				Models.crystal(visual, rng.randf_range(0.25, 0.45), rng.randf_range(0.9, 1.9), c, glow,
					Vector3(cos(a) * 0.45, -0.1, sin(a) * 0.45), Vector3(cos(a) * tilt, 0, sin(a) * tilt))
		"nugget":
			for n in rng.randi_range(3, 5):
				var p := Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.7, 0.7))
				var mi := Models.rock(visual, rng.randf_range(0.35, 0.65), c, p, rng.randi() % 100)
				mi.material_override = Models.mat(c, 0.25, 0.9, 0.15)
		"chunk":
			var mi := Models.rock(visual, 1.25, c.darkened(0.2), Vector3.ZERO, rng.randi() % 100)
			mi.material_override = Models.mat(c.darkened(0.25), 0.9, 0.0, 0.6 if glow else 0.0)
			for n in 5:
				var p := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * 1.05
				Models.ball(visual, rng.randf_range(0.18, 0.32), c.lightened(0.25), p, 6, Models.mat(c.lightened(0.2), 0.4, 0.3, 1.2 if glow else 0.0))
		"fossil":
			Models.rock(visual, 1.2, Color(0.55, 0.5, 0.45), Vector3.ZERO, rng.randi() % 100)
			Models.torus(visual, 0.35, 0.75, c, Vector3(0, 0, 1.0), Vector3(PI / 2, 0, 0))
			Models.torus(visual, 0.1, 0.35, c, Vector3(0.2, 0.1, 1.15), Vector3(PI / 2, 0, 0))
		"candy":
			var m := Models.mat(c, 0.2, 0.0, 0.6 if glow else 0.1)
			for n in 3:
				var p := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.3, 0.5), rng.randf_range(-0.6, 0.6))
				var holder := Node3D.new()
				holder.position = p
				holder.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
				visual.add_child(holder)
				Models.ball(holder, 0.45, c, Vector3.ZERO, 8, m)
				Models.cyl(holder, 0.0, 0.3, 0.4, c.lightened(0.3), Vector3(0.6, 0, 0), Vector3(0, 0, PI / 2), 6, m)
				Models.cyl(holder, 0.0, 0.3, 0.4, c.lightened(0.3), Vector3(-0.6, 0, 0), Vector3(0, 0, -PI / 2), 6, m)
	if glow:
		var l := OmniLight3D.new()
		l.light_color = c
		l.omni_range = 6.0
		l.light_energy = 1.2
		l.shadow_enabled = false
		add_child(l)

func _process(delta: float) -> void:
	if shake_t > 0.0:
		shake_t -= delta
		visual.position = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.08 * (shake_t / 0.2)
		if shake_t <= 0.0:
			visual.position = Vector3.ZERO
	if label and label_t > 0.0:
		label_t -= delta
		if label_t <= 0.0:
			label.visible = false

func show_hp(locked: bool, need_name := "") -> void:
	if label == null:
		label = Models.label(null, "", Vector3(0, 2.6, 0), 56)
		label.top_level = true
		label.no_depth_test = true
		add_child(label)
	label.global_position = global_position + Vector3(0, 2.8, 0)
	var bar := "%d / %d" % [int(ceil(maxf(hp, 0.0))), int(ceil(max_hp))]
	if locked:
		label.text = "%s\nНужен: %s" % [ore_name, need_name]
		label.modulate = Color(1.0, 0.55, 0.5)
	else:
		label.text = "%s\n%s" % [ore_name, bar]
		label.modulate = Color(1, 1, 1)
	label.visible = true
	label_t = 2.5

## Удар. Возвращает "clang" (не хватает инструмента), "hit" или "broken"
func damage(dmg: float, tier: int, silent := false) -> String:
	if tier < min_tier:
		if not silent:
			shake_t = 0.15
			show_hp(true, Config.tool_def(min_tier)["name"])
		return "clang"
	hp -= dmg
	shake_t = 0.2
	if hp <= 0.0:
		return "broken"
	if not silent:
		show_hp(false)
	return "hit"
