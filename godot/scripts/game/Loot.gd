extends Node3D
class_name Loot
## Камни и самоцветы: настоящие физические тела — вылетают из воронки, катятся по склону,
## сталкиваются друг с другом. Магнит тянет их в рюкзак. Плюс мелкие комья-обломки для красоты.

signal collected(stones: float, gem: bool)
signal bag_full

const LAYER := 16           # слой камней-добычи
const DEBRIS_LAYER := 32    # слой мелких обломков
const MAX_DEBRIS := 48

var pieces: Array = []       # {node: RigidBody3D, mesh, stones, value, gem, state, born, target_t}
var debris_list: Array = []  # {node, born, life}
var mountain: Mountain
var phys_mat: PhysicsMaterial
var debris_mat: PhysicsMaterial
var player: Node3D
var rock_meshes: Array = []
var magnet_timer := 0.0
var full_notified := 0.0

func _ready() -> void:
	for s in 5:
		rock_meshes.append(Models.rock_mesh(0.5, 100 + s))
	phys_mat = PhysicsMaterial.new()
	phys_mat.friction = 0.85
	phys_mat.bounce = 0.22
	phys_mat.rough = true
	debris_mat = PhysicsMaterial.new()
	debris_mat.friction = 0.7
	debris_mat.bounce = 0.3

func _body(size: float, layer: int, mask: int, pm: PhysicsMaterial, mass: float) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.collision_layer = layer
	b.collision_mask = mask
	b.physics_material_override = pm
	b.mass = mass
	b.gravity_scale = 0.7
	b.continuous_cd = true
	b.linear_damp = 0.15
	b.angular_damp = 0.6
	b.can_sleep = true
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = maxf(0.18, 0.4 * size)
	cs.shape = sh
	b.add_child(cs)
	return b

func count() -> int:
	return pieces.size()

## Камни из удара. push — направление выброса (обычно к игроку)
func spawn(origin: Vector3, push: Vector3, stones: float, value: float, color: Color, gem := "", gem_color := Color.WHITE, n_pieces := 0) -> bool:
	if stones <= 0.0:
		return true
	if pieces.size() >= int(Config.loot["max"]):
		return false
	var n := n_pieces if n_pieces > 0 else clampi(int(ceil(stones / 8.0)), 1, 3)
	for i in n:
		var st := stones / n
		var size := clampf(0.55 + pow(st, 0.42) * 0.32, 0.55, 3.4) if gem == "" else 1.0
		var mi := MeshInstance3D.new()
		var body := _body(size, LAYER, 1 | 8 | LAYER, phys_mat, clampf(size * size, 0.4, 8.0))
		body.add_child(mi)
		if gem != "":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.3
			cm.height = 0.9
			cm.radial_segments = 6
			cm.rings = 1
			mi.mesh = cm
			mi.material_override = Models.mat(gem_color, 0.15, 0.2, 1.4)
		else:
			mi.mesh = rock_meshes[randi() % rock_meshes.size()]
			mi.material_override = Models.plain_rock(color)
		mi.scale = Vector3(randf_range(0.85, 1.15), randf_range(0.7, 0.95), randf_range(0.85, 1.15)) * size
		add_child(body)
		body.global_position = origin + Vector3(randf() - 0.5, randf() * 0.6, randf() - 0.5) * 1.5
		body.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		body.linear_velocity = push * randf_range(5.0, 10.0) + Vector3(randf_range(-5, 5), randf_range(10.0, 17.0), randf_range(-5, 5))
		body.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 12.0
		pieces.append({"node": body, "mesh": mi, "stones": st, "value": value / n, "gem": gem, "state": "fly",
			"born": Time.get_ticks_msec() / 1000.0, "size": size})
	return true

## Мелкие комья и щебень из воронки: катятся и исчезают через пару секунд (в рюкзак не идут)
func debris(origin: Vector3, normal: Vector3, color: Color, n: int, spread := 1.0) -> void:
	for i in n:
		if debris_list.size() >= MAX_DEBRIS:
			var old: Dictionary = debris_list.pop_front()
			if is_instance_valid(old["node"]):
				old["node"].queue_free()
		var size := randf_range(0.18, 0.42) * spread
		var body := _body(size, DEBRIS_LAYER, 1 | 8, debris_mat, 0.2)
		var mi := MeshInstance3D.new()
		mi.mesh = rock_meshes[randi() % rock_meshes.size()]
		mi.material_override = Models.plain_rock(color.darkened(randf_range(0.0, 0.25)))
		mi.scale = Vector3(randf_range(0.7, 1.3), randf_range(0.5, 0.9), randf_range(0.7, 1.3)) * size
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		add_child(body)
		body.global_position = origin + normal * 0.4 + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * spread
		var out := (normal * randf_range(6.0, 12.0) + Vector3(randf_range(-6, 6), randf_range(4.0, 10.0), randf_range(-6, 6))) * clampf(spread, 0.6, 2.0)
		body.linear_velocity = out
		body.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 20.0
		debris_list.append({"node": body, "mesh": mi, "born": Time.get_ticks_msec() / 1000.0, "life": randf_range(2.5, 4.5), "size": size})

## Земля под камнями изменилась (копнули рядом) — будим их, чтобы они скатились в яму
func wake_near(pos: Vector3, radius: float) -> void:
	get_tree().create_timer(0.12).timeout.connect(func():
		var r2 := (radius + 3.0) * (radius + 3.0)
		for p in pieces:
			var b: RigidBody3D = p["node"]
			if is_instance_valid(b) and p["state"] != "home" and b.global_position.distance_squared_to(pos) < r2:
				b.sleeping = false
		for d in debris_list:
			var b: RigidBody3D = d["node"]
			if is_instance_valid(b) and b.global_position.distance_squared_to(pos) < r2:
				b.sleeping = false)

## Взрыв: толкает камни и обломки от центра (strength < 0 — тянет к центру)
func blast(center: Vector3, radius: float, strength: float) -> void:
	var r2 := radius * radius
	var bodies: Array = []
	for p in pieces:
		if p["state"] != "home":
			bodies.append(p["node"])
	for d in debris_list:
		bodies.append(d["node"])
	for b in bodies:
		var rb := b as RigidBody3D
		if not is_instance_valid(rb):
			continue
		var off := rb.global_position - center
		var d2 := off.length_squared()
		if d2 > r2:
			continue
		var k := 1.0 - sqrt(d2) / radius
		var dir := (off.normalized() if d2 > 0.01 else Vector3.UP) + Vector3(0, 0.6 if strength > 0.0 else 0.2, 0)
		rb.sleeping = false
		rb.apply_central_impulse(dir.normalized() * strength * k * rb.mass)

## Игрок пинает камни ногами (капсула игрока с ними не сталкивается — толкаем сами)
func _kick(ppos_feet: Vector3, pvel: Vector3) -> void:
	var hv := Vector3(pvel.x, 0, pvel.z)
	var spd := hv.length()
	if spd < 2.0:
		return
	for p in pieces:
		if p["state"] == "home":
			continue
		_kick_one(p["node"], float(p["size"]), ppos_feet, hv, spd)
	for d in debris_list:
		_kick_one(d["node"], float(d["size"]), ppos_feet, hv, spd)

func _kick_one(rb: RigidBody3D, size: float, feet: Vector3, hv: Vector3, spd: float) -> void:
	if not is_instance_valid(rb):
		return
	var off := rb.global_position - feet
	if off.y > 2.2 or off.y < -1.5:
		return
	off.y = 0.0
	var reach := 1.3 + size * 0.45
	if off.length_squared() > reach * reach:
		return
	var away := off.normalized() if off.length() > 0.05 else hv.normalized()
	var dir := (hv.normalized() * 0.7 + away * 0.6).normalized() + Vector3(0, 0.35, 0)
	rb.sleeping = false
	rb.apply_central_impulse(dir * spd * 0.55 * rb.mass)

## Камни сразу летят в рюкзак (грави-пушка, чёрная дыра). Если не влезли — падают на землю.
func direct(origin: Vector3, stones: float, value: float, color: Color) -> void:
	var taken := GameState.add_to_bag(stones, value)
	if taken > 0.0:
		for i in clampi(int(ceil(taken / 10.0)), 1, 7):
			fly_visual(origin + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 6.0, player, color, 0.8 + randf() * 0.8)
		collected.emit(taken, false)
	if taken < stones:
		spawn(origin, Vector3.ZERO, stones - taken, value * (1.0 - taken / stones), color)
		bag_full.emit()

## Чисто визуальный полёт камешка к цели (в рюкзак или в переработчик)
func fly_visual(from: Vector3, target, color: Color, size := 1.0, time := 0.45) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = rock_meshes[randi() % rock_meshes.size()]
	mi.material_override = Models.plain_rock(color)
	mi.scale = Vector3.ONE * size * 0.7
	add_child(mi)
	mi.global_position = from
	var mid := from.lerp(_target_pos(target), 0.5) + Vector3(0, 4.0, 0)
	var tw := create_tween()
	tw.tween_method(func(t: float):
		if not is_instance_valid(mi):
			return
		var to := _target_pos(target)
		var a := from.lerp(mid, t)
		var b := mid.lerp(to, t)
		mi.global_position = a.lerp(b, t)
		mi.scale = Vector3.ONE * size * 0.7 * (1.0 - t * 0.5)
	, 0.0, 1.0, time).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

func _target_pos(target) -> Vector3:
	if target is Vector3:
		return target
	if target is Node3D and is_instance_valid(target):
		return target.global_position + Vector3(0, 3.0, 0)
	return Vector3.ZERO

func clear() -> void:
	for p in pieces:
		p["node"].queue_free()
	pieces.clear()
	for d in debris_list:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	debris_list.clear()

func _physics_process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var lifetime: float = Config.loot["lifetime"]
	var ppos: Vector3 = player.global_position + Vector3(0, 2.5, 0) if player else Vector3.ZERO
	for i in range(pieces.size() - 1, -1, -1):
		var p: Dictionary = pieces[i]
		var node: RigidBody3D = p["node"]
		if not is_instance_valid(node):
			pieces.remove_at(i)
			continue
		if p["state"] == "home":
			var t: float = p["target_t"] + delta * 3.2
			p["target_t"] = t
			var start: Vector3 = p["home_from"]
			var mid := start.lerp(ppos, 0.5) + Vector3(0, 2.5, 0)
			node.global_position = start.lerp(mid, t).lerp(mid.lerp(ppos, t), t)
			var mesh: Node3D = p["mesh"]
			if mesh.scale.x > 0.25:
				mesh.scale *= (1.0 - delta * 1.5)
			if t >= 1.0:
				node.queue_free()
				pieces.remove_at(i)
			continue
		if node.global_position.y < -20.0:
			p["stones"] = 0.0
		# камни катятся по склону, но успокаиваются; у подножия горы быстро останавливаются
		var age: float = now - p["born"]
		if age > 0.8 and not node.freeze:
			var off_mountain := false
			if mountain:
				var hd := Vector2(node.global_position.x - mountain.center.x, node.global_position.z - mountain.center.z).length()
				off_mountain = hd > mountain.R + 4.0
			node.linear_damp = 6.0 if off_mountain else (0.6 if age < 3.0 else 2.5)
			node.angular_damp = 6.0 if off_mountain else 2.0
		if now - p["born"] > lifetime or p["stones"] <= 0.0:
			node.queue_free()
			pieces.remove_at(i)
	# обломки: сжимаются и пропадают
	for i in range(debris_list.size() - 1, -1, -1):
		var d: Dictionary = debris_list[i]
		var b: RigidBody3D = d["node"]
		if not is_instance_valid(b):
			debris_list.remove_at(i)
			continue
		var age: float = now - d["born"]
		var life: float = d["life"]
		if age > life or b.global_position.y < -20.0:
			b.queue_free()
			debris_list.remove_at(i)
		elif age > life - 0.6:
			var m: Node3D = d["mesh"]
			m.scale = m.scale.lerp(m.scale * 0.5, delta * 3.0)
			if m.scale.x < 0.08:
				m.visible = false
	if player and "velocity" in player:
		_kick(player.global_position, player.velocity)
	# магнит
	magnet_timer -= delta
	if magnet_timer <= 0.0 and player:
		magnet_timer = 0.1
		_magnet(ppos)

func _magnet(ppos: Vector3) -> void:
	var radius := GameState.magnet_radius()
	var r2 := radius * radius
	var n := 0
	for p in pieces:
		if n >= 14:
			break
		if p["state"] == "home":
			continue
		var node: Node3D = p["node"]
		if node.global_position.distance_squared_to(ppos) > r2:
			continue
		if GameState.is_full():
			var now := Time.get_ticks_msec() / 1000.0
			if now - full_notified > 2.5:
				full_notified = now
				bag_full.emit()
			return
		var got := GameState.add_to_bag(p["stones"], p["value"])
		if got <= 0.0:
			continue
		if got < p["stones"] - 0.001:
			p["value"] *= (1.0 - got / p["stones"])
			p["stones"] -= got
			collected.emit(got, p["gem"] != "")
			continue
		p["state"] = "home"
		p["target_t"] = 0.0
		p["home_from"] = node.global_position
		var rb := node as RigidBody3D
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		rb.freeze = true
		rb.collision_layer = 0
		rb.collision_mask = 0
		n += 1
		collected.emit(got, p["gem"] != "")
