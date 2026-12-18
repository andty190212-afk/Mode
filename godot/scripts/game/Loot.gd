extends Node3D
class_name Loot
## Камни и самоцветы: вылетают из воронки, скачут по склону, магнит тянет их в рюкзак.

signal collected(stones: float, gem: bool)
signal bag_full

const GRAV := 60.0

var pieces: Array = []       # {node, vel, stones, value, gem, state, born, target_t}
var player: Node3D
var rock_meshes: Array = []
var magnet_timer := 0.0
var full_notified := 0.0

func _ready() -> void:
	for s in 5:
		rock_meshes.append(Models.rock_mesh(0.5, 100 + s))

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
			mi.material_override = Models.mat(color, 0.95)
		mi.scale = Vector3(randf_range(0.8, 1.2), randf_range(0.65, 0.95), randf_range(0.8, 1.2)) * size
		add_child(mi)
		mi.global_position = origin + Vector3(randf() - 0.5, randf() * 0.6, randf() - 0.5) * 1.5
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var v := push * randf_range(6.0, 12.0) + Vector3(randf_range(-6, 6), randf_range(12.0, 20.0), randf_range(-6, 6))
		pieces.append({"node": mi, "vel": v, "stones": st, "value": value / n, "gem": gem, "state": "fly",
			"born": Time.get_ticks_msec() / 1000.0, "spin": Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 10.0, "bounces": 0, "size": size})
	return true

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
	mi.material_override = Models.mat(color, 0.95)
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
		mi.scale = Vector3.ONE * size * 0.7 * (1.0 - t * 0.6)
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

func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var now := Time.get_ticks_msec() / 1000.0
	var lifetime: float = Config.loot["lifetime"]
	var ppos: Vector3 = player.global_position + Vector3(0, 2.5, 0) if player else Vector3.ZERO
	for i in range(pieces.size() - 1, -1, -1):
		var p: Dictionary = pieces[i]
		var node: MeshInstance3D = p["node"]
		if not is_instance_valid(node):
			pieces.remove_at(i)
			continue
		match p["state"]:
			"fly":
				var v: Vector3 = p["vel"]
				v.y -= GRAV * delta
				var from := node.global_position
				var to := from + v * delta
				var q := PhysicsRayQueryParameters3D.create(from, to + v.normalized() * 0.3 * p["size"], 1 | 8)
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					var n: Vector3 = hit["normal"]
					node.global_position = hit["position"] + n * 0.3 * p["size"]
					v = v.bounce(n) * 0.35
					p["bounces"] += 1
					if v.length() < 3.0 or p["bounces"] >= 4:
						p["state"] = "rest"
						v = Vector3.ZERO
				else:
					node.global_position = to
				node.rotation += p["spin"] * delta
				p["vel"] = v
				if node.global_position.y < -20.0:
					p["stones"] = 0.0
			"home":
				var t: float = p["target_t"] + delta * 3.2
				p["target_t"] = t
				var start: Vector3 = p["home_from"]
				var mid := start.lerp(ppos, 0.5) + Vector3(0, 2.5, 0)
				node.global_position = start.lerp(mid, t).lerp(mid.lerp(ppos, t), t)
				node.scale *= (1.0 - delta * 1.5)
				if t >= 1.0:
					node.queue_free()
					pieces.remove_at(i)
					continue
		if p["state"] != "home" and (now - p["born"] > lifetime or p["stones"] <= 0.0):
			node.queue_free()
			pieces.remove_at(i)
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
		n += 1
		collected.emit(got, p["gem"] != "")
