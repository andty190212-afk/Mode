extends Node3D
class_name Robots
## Роботы-копатели: сами выбирают место на склоне, подходят, копают и носят камни
## в ближайшую приёмную воронку (если её нет — в рюкзак; полный рюкзак — сразу в продажу).

var mountain: Mountain
var conveyor: Conveyor
var player: Player
var loot: Loot
var fx: Fx
var main: Node
var bots: Array = []
var t := 0.0
var next_id := 0

# ----------------------------------------------------------------------
# Флот
# ----------------------------------------------------------------------
func rebuild() -> void:
	for b in bots:
		(b["node"] as Node).queue_free()
	bots.clear()
	var base: Vector3 = player.global_position if player else Config.mountain["spawn_pos"]
	var list: Array = GameState.data.get("robots", [])
	for n in list.size():
		var a := n * 2.1 + 0.6
		var p := base + Vector3(cos(a) * 6.0, 0, sin(a) * 6.0)
		_spawn(int(list[n]), Vector3(p.x, _ground(p, p.y + 20.0), p.z))

func _spawn(tier: int, pos: Vector3) -> void:
	next_id += 1
	var def: Dictionary = Config.robots[tier - 1]
	var m := build_model(def["kind"])
	var node: Node3D = m["root"]
	add_child(node)
	node.global_position = pos
	var lbl := Models.label(node, def["name"], Vector3(0, m["height"] + 1.0, 0), 30, Color(1, 1, 1, 0.9), 8)
	bots.append({
		"id": next_id, "tier": tier, "def": def, "node": node, "parts": m, "label": lbl,
		"pos": pos, "face": Vector3(0, 0, 1), "state": "idle", "busy_until": 0.0,
		"carry": 0.0, "carry_value": 0.0, "color": Color8(132, 124, 112), "spot": null,
		"offset": randf_range(-1.0, 1.0), "swing_t": -1.0, "impact_done": true, "hit": Vector3.ZERO,
		"walk_phase": 0.0, "happy_t": 0.0, "dump_t": -1.0, "fails": 0,
	})

# ----------------------------------------------------------------------
# Помощники
# ----------------------------------------------------------------------
func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)

## Высота опоры под точкой (луч вниз от from_y)
func _ground(p: Vector3, from_y: float) -> float:
	var h := _ray(Vector3(p.x, from_y + 3.0, p.z), Vector3(p.x, from_y - 60.0, p.z))
	return maxf(float(h["position"].y) if not h.is_empty() else 0.0, 0.0)

func _is_terrain(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	var col: Object = hit["collider"]
	return col is StaticBody3D and (col as Node).get_parent() is VoxelTerrain

func _nearest_hopper(pos: Vector3) -> Variant:
	if conveyor == null:
		return null
	var best = null
	var bd := 1e9
	for hc in conveyor.hoppers:
		var d := _flat(conveyor.cell_center(hc) - pos).length()
		if d < bd:
			bd = d
			best = hc
	return best

func _anchor(b: Dictionary) -> Vector3:
	var hc = _nearest_hopper(b["pos"])
	if hc != null:
		return conveyor.cell_center(hc)
	return player.global_position if player else b["pos"]

func _pick_spot(b: Dictionary) -> Variant:
	var def: Dictionary = b["def"]
	var R := mountain.R
	var a := _anchor(b)
	var c := mountain.center
	var base := atan2(a.z - c.z, a.x - c.x)
	for attempt in 10:
		var spread := 0.7 if attempt < 5 else 3.1
		var ang := base + float(b["offset"]) * 0.35 + randf_range(-0.5, 0.5) * spread
		var y := 1.5 + randf() * float(def["reach"]) * 0.6
		var dir := Vector3(-cos(ang), 0, -sin(ang))
		var origin := c + Vector3(cos(ang) * (R + 30.0), y, sin(ang) * (R + 30.0))
		var res := _ray(origin, origin + dir * (R + 30.0))
		if _is_terrain(res) and mountain.in_dig_zone(res["position"]):
			var hp: Vector3 = res["position"]
			var stand := hp - dir * float(def["reach"]) * 0.8
			return {"stand": Vector3(stand.x, _ground(stand, hp.y), stand.z), "dir": dir, "y": hp.y}
	return null

func _move_toward(b: Dictionary, goal: Vector3, dt: float) -> bool:
	var pos: Vector3 = b["pos"]
	var d := _flat(goal - pos)
	var dist := d.length()
	var step: float = float(b["def"]["speed"]) * dt
	if dist <= maxf(step, 0.3):
		b["pos"] = Vector3(goal.x, _ground(goal, pos.y + 2.0), goal.z)
		return true
	var u := d / dist
	var np := pos + u * step
	var gy := _ground(np, pos.y + 2.5)
	# крутой подъём — карабкаемся медленнее, но не проваливаемся
	np.y = lerpf(pos.y, gy, minf(dt * 12.0, 1.0))
	b["pos"] = np
	b["face"] = u
	b["walk_phase"] = float(b["walk_phase"]) + step
	return false

## Идти к цели; если цель у горы на другой стороне — обходить гору по кругу, а не лезть через вершину
func _go(b: Dictionary, goal: Vector3, dt: float) -> bool:
	var c := mountain.center
	var rp := _flat(b["pos"] - c)
	var rg := _flat(goal - c)
	var ring := mountain.R + 6.0
	var a1 := atan2(rp.z, rp.x)
	var da := wrapf(atan2(rg.z, rg.x) - a1, -PI, PI)
	if absf(da) > 0.3 and rp.length() < ring + 40.0 and rg.length() < ring + 2.0:
		var r := maxf(rp.length(), ring)
		var wa := a1 + signf(da) * minf(absf(da), 0.25)
		_move_toward(b, c + Vector3(cos(wa) * r, 0, sin(wa) * r), dt)
		return false
	return _move_toward(b, goal, dt)

# ----------------------------------------------------------------------
# Удар
# ----------------------------------------------------------------------
func _strike(b: Dictionary) -> void:
	var def: Dictionary = b["def"]
	var spot: Dictionary = b["spot"]
	var dir: Vector3 = spot["dir"]
	var pos: Vector3 = b["pos"]
	var from := Vector3(pos.x, spot["y"], pos.z)
	var res := _ray(from, from + dir * (float(def["reach"]) + 8.0))
	if not _is_terrain(res):
		# забой ушёл вглубь: шагнуть вперёд или выбрать новое место
		var inward := pos + dir * 3.0
		if _flat(inward - mountain.center).length() < mountain.R * 0.32:
			b["spot"] = null
		else:
			spot["stand"] = inward
			b["state"] = "walk"
		return
	var hp: Vector3 = res["position"]
	if hp.distance_to(from) > float(def["reach"]):
		spot["stand"] = hp - dir * float(def["reach"]) * 0.8
		b["state"] = "walk"
		return
	b["face"] = dir
	b["state"] = "dig"
	b["hit"] = hp + dir * float(def["dig_radius"]) * 0.3
	b["swing_t"] = 0.0
	b["impact_done"] = false
	b["busy_until"] = t + float(def["interval"])

func _impact(b: Dictionary) -> void:
	b["impact_done"] = true
	if main and main.finale_running:
		return
	var def: Dictionary = b["def"]
	var tier: int = def["tool_tier"]
	var dp := Config.dig_profile(tier)
	var hit: Vector3 = b["hit"]
	var dir: Vector3 = (b["spot"]["dir"] if b["spot"] != null else b["face"])
	var res := mountain.dig(hit, float(def["dig_radius"]), float(def["power"]), float(dp["d"]), -dir, dp["soft"], dp["max"], dp["slow"])
	var near := player != null and player.global_position.distance_to(hit) < 70.0
	if res.get("blocked", false):
		b["fails"] = int(b["fails"]) + 1
		if near:
			Sfx.play("clang", hit, -10.0, 1.2, 0.1)
			fx.sparks(hit, Color8(255, 230, 160), 6)
		if int(b["fails"]) >= 2:
			b["spot"] = null
			b["fails"] = 0
		return
	b["fails"] = 0
	var stones: float = res["stones"]
	var mat: int = res["mat"]
	var color: Color = mountain.terrain.palette[mat] if mat > 0 else Color8(130, 120, 110)
	if mat == 1 or mat == 2:
		color = mountain.terrain.palette[3]
	var kind: String = def["kind"]
	if near:
		var vol := -12.0 + minf(float(def["dig_radius"]), 9.0)
		Sfx.play("dig", hit, vol, randf_range(0.85, 1.05) * (1.3 if kind == "mini" else 1.0), 0.05)
		if kind == "drill":
			fx.sparks(hit, Color8(255, 200, 120), 10)
		fx.dust(hit - dir * 0.5, color, float(def["dig_radius"]))
		loot.debris(hit, -dir, color, clampi(int(2.0 + stones * 0.2), 2, 6), clampf(float(def["dig_radius"]) / 2.5, 0.6, 2.5))
		if kind == "walker":
			Sfx.play("boom", hit, -6.0, 0.7)
			if player.global_position.distance_to(hit) < 40.0:
				fx.shake(0.25)
	# руды рядом
	var happy := false
	for n in mountain.nodes_in_radius(hit, float(def["dig_radius"]) + 1.0):
		if n is OreNode and is_instance_valid(n) and not n.is_queued_for_deletion():
			var r: String = n.damage(float(def["node_damage"]), tier, true)
			if r == "broken":
				main._break_node(n)
				happy = true
	if happy:
		b["happy_t"] = 1.0
	if stones <= 0.0:
		return
	var value: float = float(res["value"]) * Config.world_value(mountain.number)
	GameState.data["total_stones"] += stones
	if _nearest_hopper(b["pos"]) != null:
		b["carry"] = float(b["carry"]) + stones
		b["carry_value"] = float(b["carry_value"]) + value
		b["color"] = color
	else:
		_give(stones, value, color, hit)

## Камни — в рюкзак игрока, а что не влезло — сразу в продажу
func _give(stones: float, value: float, color: Color, from: Vector3) -> void:
	var taken := GameState.add_to_bag(stones, value)
	if taken > 0.0 and player and player.global_position.distance_to(from) < 60.0:
		loot.fly_visual(from + Vector3(0, 1.5, 0), player, color, 0.9)
	if taken > 0.0:
		GameState.bag_changed.emit(GameState.bag_count(), GameState.capacity())
	if taken < stones and main:
		var left := stones - taken
		main._on_belt_delivered(left, value * (left / stones))

# ----------------------------------------------------------------------
# Тик
# ----------------------------------------------------------------------
func _process(delta: float) -> void:
	t += delta
	for b in bots:
		_tick(b, delta)
		_animate(b, delta)

func _tick(b: Dictionary, dt: float) -> void:
	var def: Dictionary = b["def"]
	# удар в момент касания
	if float(b["swing_t"]) >= 0.0 and not b["impact_done"] and float(b["swing_t"]) >= float(def["windup"]):
		_impact(b)
	if t < float(b["busy_until"]):
		return
	# высыпать в воронку
	if float(b["dump_t"]) >= 0.0:
		return
	# финал горы: идут за хозяином
	if main and main.finale_running:
		b["spot"] = null
		var behind := player.global_position + Vector3(cos(b["id"] * 2.1) * 7.0, 0, sin(b["id"] * 2.1) * 7.0)
		if _flat(behind - b["pos"]).length() > 2.0:
			b["state"] = "walk"
			_go(b, behind, dt)
		else:
			b["state"] = "idle"
		return
	# полный кузов
	if float(b["carry"]) >= float(def["carry"]):
		var hc = _nearest_hopper(b["pos"])
		if hc == null:
			_give(b["carry"], b["carry_value"], b["color"], b["pos"])
			b["carry"] = 0.0
			b["carry_value"] = 0.0
			return
		var center := conveyor.cell_center(hc)
		var to_r := _flat(b["pos"] - center)
		var stand := center + (to_r.normalized() if to_r.length() > 0.1 else Vector3.RIGHT) * (3.4 + float(def["reach"]) * 0.25)
		if not _go(b, stand, dt):
			b["state"] = "walk"
			return
		var fd := _flat(center - b["pos"])
		if fd.length() > 0.1:
			b["face"] = fd.normalized()
		b["state"] = "dump"
		b["busy_until"] = t + 1.3
		b["dump_t"] = 0.0
		var stones: float = b["carry"]
		var value: float = b["carry_value"]
		var col: Color = b["color"]
		var top := center + Vector3(0, 4.6, 0)
		var from: Vector3 = b["pos"] + Vector3(0, float(b["parts"]["height"]) * 0.7, 0)
		b["carry"] = 0.0
		b["carry_value"] = 0.0
		for i in 4:
			get_tree().create_timer(0.2 + i * 0.12).timeout.connect(func(): loot.fly_visual(from, top, col, 1.2, 0.5))
		get_tree().create_timer(0.8).timeout.connect(func():
			if conveyor.hoppers.has(hc):
				conveyor.add_to_hopper(hc, stones, value)
			else:
				_give(stones, value, col, top)
			b["dump_t"] = -1.0)
		return
	# найти забой
	if b["spot"] == null:
		b["spot"] = _pick_spot(b)
		if b["spot"] == null:
			b["state"] = "idle"
			b["busy_until"] = t + 1.0
			return
	var spot: Dictionary = b["spot"]
	if _flat(spot["stand"] - b["pos"]).length() > 0.6:
		b["state"] = "walk"
		_go(b, spot["stand"], dt)
		return
	_strike(b)

# ----------------------------------------------------------------------
# Анимация
# ----------------------------------------------------------------------
func _swing_angle(b: Dictionary, rest: float, raised: float, strike: float) -> float:
	var st: float = b["swing_t"]
	if st < 0.0:
		return rest
	var w: float = b["def"]["windup"]
	if st < w:
		var u := st / w
		return lerpf(rest, raised, 1.0 - pow(1.0 - u, 2.0))
	if st < w + 0.08:
		return lerpf(raised, strike, (st - w) / 0.08)
	return lerpf(strike, rest, minf((st - w - 0.08) / 0.5, 1.0))

func _animate(b: Dictionary, delta: float) -> void:
	var node: Node3D = b["node"]
	var p: Dictionary = b["parts"]
	if float(b["swing_t"]) >= 0.0:
		b["swing_t"] = float(b["swing_t"]) + delta
		if float(b["swing_t"]) > float(b["def"]["windup"]) + 0.7:
			b["swing_t"] = -1.0
	if float(b["dump_t"]) >= 0.0:
		b["dump_t"] = float(b["dump_t"]) + delta
	b["happy_t"] = maxf(float(b["happy_t"]) - delta, 0.0)
	var target: Vector3 = b["pos"]
	var hop := sin(float(b["happy_t"]) * PI * 3.0) * 0.6 * float(b["happy_t"])
	node.global_position = node.global_position.lerp(target + Vector3(0, absf(hop), 0), minf(delta * 14.0, 1.0))
	var face: Vector3 = b["face"]
	node.rotation.y = lerp_angle(node.rotation.y, atan2(face.x, face.z), minf(delta * 8.0, 1.0))
	var walking: bool = b["state"] == "walk"
	var ph: float = b["walk_phase"]
	var kind: String = b["def"]["kind"]
	var lbl: Label3D = b["label"]
	lbl.visible = player != null and player.global_position.distance_to(node.global_position) < 45.0
	if lbl.visible:
		lbl.text = "%s · %d%%" % [b["def"]["name"], int(100.0 * float(b["carry"]) / float(b["def"]["carry"]))] if _nearest_hopper(b["pos"]) != null else String(b["def"]["name"])
	var fill := clampf(float(b["carry"]) / float(b["def"]["carry"]), 0.0, 1.0)
	var pile: Node3D = p["pile"]
	pile.visible = fill > 0.02
	var ps := 0.35 + fill * 0.75
	pile.scale = Vector3(ps, ps * 0.7, ps)
	var dump_tilt := 0.0
	if float(b["dump_t"]) >= 0.0:
		dump_tilt = sin(clampf(float(b["dump_t"]) / 1.1, 0.0, 1.0) * PI)
	match kind:
		"mini":
			var sw := sin(ph * 1.6) if walking else 0.0
			(p["hip_l"] as Node3D).rotation.x = sw * 0.6
			(p["hip_r"] as Node3D).rotation.x = -sw * 0.6
			(p["arm_l"] as Node3D).rotation.x = -sw * 0.5
			(p["body"] as Node3D).position.y = 1.6 + (absf(cos(ph * 1.6)) * 0.12 if walking else sin(t * 2.0) * 0.03)
			(p["arm"] as Node3D).rotation.x = _swing_angle(b, -0.3 + sw * 0.4, -2.6, 0.9)
			(p["bin"] as Node3D).rotation.x = -dump_tilt * 1.2
		"drill":
			for w in p["wheels"]:
				(w as Node3D).rotation.x = ph / 0.5
			var drill: Node3D = p["drill"]
			var digging := float(b["swing_t"]) >= 0.0
			drill.rotation.z += delta * (22.0 if digging else 2.0)
			drill.position.z = 1.3 + (sin(clampf(float(b["swing_t"]) / (float(b["def"]["windup"]) + 0.3), 0.0, 1.0) * PI) * 0.7 if digging else 0.0)
			(p["bin"] as Node3D).rotation.x = -dump_tilt * 1.2
		"excavator":
			for w in p["wheels"]:
				(w as Node3D).rotation.x = ph / 0.45
			(p["boom"] as Node3D).rotation.x = _swing_angle(b, -0.55, -0.85, 0.35) - dump_tilt * 0.4
			(p["stick"] as Node3D).rotation.x = _swing_angle(b, 0.9, 0.3, 1.5)
			(p["bucket"] as Node3D).rotation.x = _swing_angle(b, 0.6, -0.4, 1.6) - dump_tilt * 1.6
			(p["turret"] as Node3D).rotation.y = sin(t * 0.7 + float(b["id"])) * 0.05
		"walker":
			var legs: Array = p["legs"]
			for i in legs.size():
				var L: Array = legs[i]
				var sgn := 1.0 if i == 0 or i == 3 else -1.0
				var s := sin(ph * 0.55) * sgn if walking else 0.0
				(L[0] as Node3D).rotation.x = s * 0.45
				(L[1] as Node3D).rotation.x = maxf(-s, 0.0) * 0.7
			(p["body"] as Node3D).position.y = 5.0 + (absf(cos(ph * 0.55)) * 0.25 if walking else sin(t * 1.5) * 0.05)
			(p["arm"] as Node3D).rotation.x = _swing_angle(b, -0.2, -1.7, 0.7)
			(p["bin"] as Node3D).rotation.x = -dump_tilt * 1.0

# ----------------------------------------------------------------------
# Модели (вперёд — +Z, земля — y = 0)
# ----------------------------------------------------------------------
static func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

static func _bin(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> Dictionary:
	var bin := _pivot(parent, pos)
	Models.box(bin, Vector3(size.x, 0.12, size.z), Color.WHITE, Vector3(0, 0, 0), Vector3.ZERO, mat, 0.03)
	for sx in [-1.0, 1.0]:
		Models.box(bin, Vector3(0.1, size.y, size.z), Color.WHITE, Vector3(sx * size.x * 0.5, size.y * 0.5, 0), Vector3.ZERO, mat, 0.02)
	for sz in [-1.0, 1.0]:
		Models.box(bin, Vector3(size.x, size.y, 0.1), Color.WHITE, Vector3(0, size.y * 0.5, sz * size.z * 0.5), Vector3.ZERO, mat, 0.02)
	var pile := _pivot(bin, Vector3(0, size.y * 0.55, 0))
	Models.rock(pile, minf(size.x, size.z) * 0.55, Color8(132, 124, 112), Vector3.ZERO, 4)
	return {"bin": bin, "pile": pile}

static func build_model(kind: String) -> Dictionary:
	var root := Node3D.new()
	root.name = "Robot_" + kind
	var out := {"root": root, "height": 3.0}
	var paint := Models.paint(Color8(242, 182, 40), 0.45, 0.2)
	var dark := Models.metal_mat(Color8(60, 64, 72), 0.45)
	var steel := Models.metal_mat(Color8(175, 180, 188), 0.3)
	var rubber := Models.rubber()
	var eye := Models.glow_mat(Color8(90, 230, 255), 3.0)
	match kind:
		"mini":
			out["height"] = 3.2
			var body := _pivot(root, Vector3(0, 1.6, 0))
			Models.box(body, Vector3(1.3, 1.1, 1.0), Color.WHITE, Vector3.ZERO, Vector3.ZERO, paint, 0.18)
			Models.box(body, Vector3(0.8, 0.5, 0.05), Color.WHITE, Vector3(0, 0.05, 0.51), Vector3.ZERO, dark, 0.02)
			Models.box(body, Vector3(0.9, 0.7, 0.8), Color.WHITE, Vector3(0, 0.95, 0.05), Vector3.ZERO, paint, 0.16)
			Models.box(body, Vector3(0.7, 0.2, 0.05), Color.WHITE, Vector3(0, 1.0, 0.46), Vector3.ZERO, eye, 0.03)
			Models.cyl(body, 0.03, 0.03, 0.5, Color.WHITE, Vector3(0.25, 1.5, 0), Vector3.ZERO, 6, dark)
			Models.ball(body, 0.09, Color.WHITE, Vector3(0.25, 1.78, 0), 8, Models.glow_mat(Color8(255, 70, 60), 3.0))
			for sx in [-1.0, 1.0]:
				var hip := _pivot(root, Vector3(sx * 0.35, 1.05, 0))
				Models.box(hip, Vector3(0.32, 0.9, 0.32), Color.WHITE, Vector3(0, -0.45, 0), Vector3.ZERO, dark, 0.06)
				Models.box(hip, Vector3(0.42, 0.2, 0.62), Color.WHITE, Vector3(0, -0.95, 0.08), Vector3.ZERO, rubber, 0.05)
				out["hip_l" if sx < 0 else "hip_r"] = hip
			var arm := _pivot(body, Vector3(0.82, 0.35, 0))
			Models.box(arm, Vector3(0.26, 0.9, 0.26), Color.WHITE, Vector3(0, -0.4, 0), Vector3.ZERO, dark, 0.05)
			var pick := _pivot(arm, Vector3(0, -0.85, 0.1))
			Models.cyl(pick, 0.06, 0.06, 1.5, Color.WHITE, Vector3(0, 0, 0.55), Vector3(PI / 2, 0, 0), 6, Models.wood(Color8(130, 90, 55)))
			Models.box(pick, Vector3(0.14, 1.1, 0.14), Color.WHITE, Vector3(0, 0, 1.25), Vector3.ZERO, steel, 0.03)
			var arm_l := _pivot(body, Vector3(-0.82, 0.35, 0))
			Models.box(arm_l, Vector3(0.26, 0.9, 0.26), Color.WHITE, Vector3(0, -0.4, 0), Vector3.ZERO, dark, 0.05)
			var bn := _bin(body, Vector3(0, -0.2, -0.85), Vector3(1.0, 0.6, 0.6), dark)
			out.merge({"body": body, "arm": arm, "arm_l": arm_l, "bin": bn["bin"], "pile": bn["pile"]})
		"drill":
			out["height"] = 3.0
			Models.box(root, Vector3(1.8, 0.7, 2.4), Color.WHITE, Vector3(0, 0.95, 0), Vector3.ZERO, Models.paint(Color8(230, 110, 40), 0.45, 0.2), 0.15)
			var wheels: Array = []
			for sx in [-1.0, 1.0]:
				for sz in [-0.8, 0.8]:
					var w := _pivot(root, Vector3(sx * 1.0, 0.5, sz))
					Models.cyl(w, 0.5, 0.5, 0.35, Color.WHITE, Vector3.ZERO, Vector3(0, 0, PI / 2), 12, rubber)
					Models.box(w, Vector3(0.38, 0.6, 0.12), Color.WHITE, Vector3.ZERO, Vector3.ZERO, steel, 0.02)
					wheels.append(w)
			Models.box(root, Vector3(1.4, 1.0, 1.3), Color.WHITE, Vector3(0, 1.8, -0.2), Vector3.ZERO, paint, 0.2)
			Models.box(root, Vector3(1.1, 0.25, 0.05), Color.WHITE, Vector3(0, 2.0, 0.46), Vector3.ZERO, eye, 0.03)
			var drill := _pivot(root, Vector3(0, 1.2, 1.3))
			Models.cyl(drill, 0.0, 0.55, 1.6, Color.WHITE, Vector3(0, 0, 0.8), Vector3(PI / 2, 0, 0), 10, steel)
			for k in 4:
				Models.box(drill, Vector3(0.1, 0.9, 0.12), Color.WHITE, Vector3(0, 0.3, 0.3 + k * 0.32), Vector3(0.5, 0, k * 0.9), dark, 0.0)
			Models.cyl(root, 0.55, 0.55, 0.3, Color.WHITE, Vector3(0, 1.2, 1.2), Vector3(PI / 2, 0, 0), 12, dark)
			var bn := _bin(root, Vector3(0, 1.3, -0.95), Vector3(1.4, 0.6, 0.6), dark)
			out.merge({"wheels": wheels, "drill": drill, "bin": bn["bin"], "pile": bn["pile"]})
		"excavator":
			out["height"] = 5.0
			var wheels: Array = []
			for sx in [-1.0, 1.0]:
				Models.box(root, Vector3(0.95, 1.0, 4.2), Color.WHITE, Vector3(sx * 1.55, 0.55, 0), Vector3.ZERO, rubber, 0.35)
				for k in 4:
					var w := _pivot(root, Vector3(sx * 1.55, 0.55, -1.5 + k))
					Models.cyl(w, 0.36, 0.36, 1.0, Color.WHITE, Vector3.ZERO, Vector3(0, 0, PI / 2), 8, steel)
					Models.box(w, Vector3(1.02, 0.12, 0.7), Color.WHITE, Vector3.ZERO, Vector3.ZERO, dark, 0.0)
					wheels.append(w)
			var turret := _pivot(root, Vector3(0, 1.25, 0))
			Models.box(turret, Vector3(3.0, 0.7, 3.2), Color.WHITE, Vector3(0, 0.35, 0), Vector3.ZERO, paint, 0.15)
			Models.box(turret, Vector3(1.6, 1.7, 1.6), Color.WHITE, Vector3(-0.65, 1.55, -0.2), Vector3.ZERO, paint, 0.15)
			Models.box(turret, Vector3(1.3, 0.9, 0.06), Color.WHITE, Vector3(-0.65, 1.75, 0.61), Vector3.ZERO, Models.glow_mat(Color8(150, 220, 255), 0.6, 0.85), 0.02)
			Models.box(turret, Vector3(2.8, 0.9, 0.8), Color.WHITE, Vector3(0, 1.0, -1.5), Vector3.ZERO, dark, 0.15)
			var boom := _pivot(turret, Vector3(0.7, 1.0, 0.9))
			Models.box(boom, Vector3(0.45, 0.5, 3.4), Color.WHITE, Vector3(0, 0, 1.7), Vector3.ZERO, paint, 0.1)
			var stick := _pivot(boom, Vector3(0, 0, 3.4))
			Models.box(stick, Vector3(0.35, 0.4, 2.4), Color.WHITE, Vector3(0, 0, 1.2), Vector3.ZERO, dark, 0.08)
			var bucket := _pivot(stick, Vector3(0, 0, 2.4))
			Models.box(bucket, Vector3(1.3, 0.12, 1.0), Color.WHITE, Vector3(0, -0.5, 0.45), Vector3.ZERO, steel, 0.03)
			Models.box(bucket, Vector3(1.3, 0.9, 0.12), Color.WHITE, Vector3(0, -0.05, 0.0), Vector3.ZERO, steel, 0.03)
			for sx in [-0.62, 0.62]:
				Models.box(bucket, Vector3(0.08, 0.9, 1.0), Color.WHITE, Vector3(sx, -0.05, 0.45), Vector3.ZERO, steel, 0.02)
			for k in 4:
				Models.box(bucket, Vector3(0.14, 0.1, 0.3), Color.WHITE, Vector3(-0.45 + k * 0.3, -0.55, 1.05), Vector3.ZERO, dark, 0.0)
			var pile := _pivot(bucket, Vector3(0, -0.1, 0.45))
			Models.rock(pile, 0.6, Color8(132, 124, 112), Vector3.ZERO, 4)
			out.merge({"wheels": wheels, "turret": turret, "boom": boom, "stick": stick, "bucket": bucket, "pile": pile, "bin": bucket})
		"walker":
			out["height"] = 7.5
			var body := _pivot(root, Vector3(0, 5.0, 0))
			Models.box(body, Vector3(3.2, 1.6, 3.8), Color.WHITE, Vector3.ZERO, Vector3.ZERO, dark, 0.3)
			Models.box(body, Vector3(2.6, 0.4, 0.06), Color.WHITE, Vector3(0, 0.25, 1.91), Vector3.ZERO, Models.glow_mat(Color8(255, 80, 60), 3.0), 0.02)
			for k in 4:
				Models.box(body, Vector3(0.5, 1.62, 0.1), Color.WHITE, Vector3(-1.2 + k * 0.8, 0, 1.9), Vector3(0, 0, 0.5), paint, 0.0)
			var legs: Array = []
			for sz in [1.4, -1.4]:
				for sx in [-1.0, 1.0]:
					var hip := _pivot(body, Vector3(sx * 1.75, -0.4, sz))
					Models.ball(hip, 0.45, Color.WHITE, Vector3.ZERO, 10, steel)
					Models.box(hip, Vector3(0.5, 2.6, 0.5), Color.WHITE, Vector3(sx * 0.35, -1.25, 0), Vector3(0, 0, sx * 0.28), paint, 0.1)
					var knee := _pivot(hip, Vector3(sx * 0.7, -2.5, 0))
					Models.ball(knee, 0.35, Color.WHITE, Vector3.ZERO, 8, steel)
					Models.box(knee, Vector3(0.42, 2.2, 0.42), Color.WHITE, Vector3(0, -1.1, 0), Vector3.ZERO, dark, 0.08)
					Models.box(knee, Vector3(0.9, 0.3, 1.0), Color.WHITE, Vector3(0, -2.15, 0.1), Vector3.ZERO, rubber, 0.08)
					legs.append([hip, knee])
			var arm := _pivot(body, Vector3(0, 0.6, 1.6))
			Models.box(arm, Vector3(0.6, 0.6, 3.6), Color.WHITE, Vector3(0, 0, 1.8), Vector3.ZERO, paint, 0.1)
			Models.box(arm, Vector3(2.0, 1.4, 1.4), Color.WHITE, Vector3(0, -0.4, 3.8), Vector3.ZERO, steel, 0.15)
			var bn := _bin(body, Vector3(0, 0.8, -1.0), Vector3(2.4, 0.8, 1.4), steel)
			out.merge({"body": body, "legs": legs, "arm": arm, "bin": bn["bin"], "pile": bn["pile"]})
	return out
