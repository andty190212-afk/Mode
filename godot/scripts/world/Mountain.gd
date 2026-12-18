extends Node3D
class_name Mountain
## Гора: генерация рельефа по биому, руды, туннели старых шахт, трещины, копание.

signal dug(center: Vector3, radius: float, stones: float, mat: int)

var number := 1
var seed_value := 0
var biome: Dictionary
var R := 78.0
var H := 78.0
var center := Vector3.ZERO
var terrain: VoxelTerrain
var nodes_root: Node3D
var props_root: Node3D
var weak_root: Node3D
var total_voxels := 1.0
var mined_voxels := 0.0
var delivered := 0.0
var broken_nodes := {}      # id -> true
var core := Vector3.ZERO
var tunnels: Array = []
var n1 := FastNoiseLite.new()
var n2 := FastNoiseLite.new()
var n3 := FastNoiseLite.new()
var n4 := FastNoiseLite.new()
var peak2 := Vector2.ZERO
var weak_timer := 0.0
var pebbles: Node   # Pebbles (ставится из Main)
var heart: Heart
var heart_open := false
var heart_root: Node3D

func _ready() -> void:
	terrain = VoxelTerrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	nodes_root = Node3D.new()
	nodes_root.name = "Ores"
	add_child(nodes_root)
	props_root = Node3D.new()
	props_root.name = "Props"
	add_child(props_root)
	weak_root = Node3D.new()
	weak_root.name = "WeakPoints"
	add_child(weak_root)
	heart_root = Node3D.new()
	heart_root.name = "HeartRoot"
	add_child(heart_root)
	for n in [n1, n2, n3, n4]:
		n.noise_type = FastNoiseLite.TYPE_PERLIN
		n.frequency = 1.0
		n.fractal_type = FastNoiseLite.FRACTAL_NONE

# ----------------------------------------------------------------------
# Форма (порт makeHeightFn из Roblox-версии)
# ----------------------------------------------------------------------
func height_at(x: float, z: float) -> float:
	var d := sqrt(x * x + z * z) / R
	if d >= 1.0:
		return 0.0
	var s := float(seed_value % 1000) * 0.1
	var base := pow(1.0 - d, 1.3)
	var a := n1.get_noise_3d(x * 0.017 + s, z * 0.017 - s, 0.31) * 0.7
	var b := n2.get_noise_3d(x * 0.06 - s, z * 0.06 + s, 0.77) * 0.7
	var ridge := 1.0 - absf(n3.get_noise_3d(x * 0.028 + s * 1.7, z * 0.028, 1.9) * 0.7) * 2.0
	var d2 := Vector2(x, z).distance_to(peak2) / (R * 0.42)
	var p2 := pow(1.0 - d2, 2.0) * 0.32 if d2 < 1.0 else 0.0
	var h := H * (base * (0.9 + 0.45 * a) + p2 * (1.0 - d)) + b * 5.0 * (1.0 - d) + ridge * 3.5 * (1.0 - d)
	var edge := clampf((1.0 - d) / 0.1, 0.0, 1.0)
	return clampf(h * edge, 0.0, H * 1.25)

func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.dot(ab), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func material_at(x: float, y: float, z: float, h: float) -> int:
	if y < 0.0:
		return Config.mat_id(biome["sub"])
	var depth := h - y
	if depth < 3.5:
		if y > H * float(biome["snow_line"]):
			return Config.mat_id(biome["peak"])
		return Config.mat_id(biome["surface"])
	if depth < 9.0:
		return Config.mat_id(biome["sub"])
	var c := 1.0 - Vector3(x, y, z).distance_to(core) / (R * 0.8)
	c += n4.get_noise_3d(x * 0.05, y * 0.05, z * 0.05) * 0.1
	if biome.has("stripes") and c < 0.7:
		var st: Array = biome["stripes"]
		var i := int(floor((y + n4.get_noise_2d(x * 0.02, z * 0.02) * 5.0) / 6.0)) % st.size()
		return Config.mat_id(st[posmod(i, st.size())])
	var m: String = biome["layers"][0][1]
	for L in biome["layers"]:
		if c >= L[0]:
			m = L[1]
	return Config.mat_id(m)

# ----------------------------------------------------------------------
# Генерация
# ----------------------------------------------------------------------
func generate(n: int, seed_: int) -> void:
	number = n
	seed_value = seed_
	biome = Config.biome_for(n)
	R = Config.radius_for(n)
	H = R * float(Config.mountain["height_ratio"])
	center = Config.mountain["center"]
	core = Vector3(0, H * 0.2, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for k in 4:
		[n1, n2, n3, n4][k].seed = seed_ + k * 101
	var s := float(seed_ % 1000) * 0.1
	peak2 = Vector2(cos(s * 7.0) * R * 0.38, sin(s * 7.0) * R * 0.38)
	broken_nodes.clear()
	mined_voxels = 0.0
	delivered = 0.0
	for c in nodes_root.get_children(): c.queue_free()
	for c in props_root.get_children(): c.queue_free()
	for c in weak_root.get_children(): c.queue_free()
	for c in heart_root.get_children(): c.queue_free()
	heart = null
	heart_open = false

	# палитра биома
	var pal: Array[Color] = []
	var cols: Dictionary = biome["colors"]
	for m in Config.materials:
		pal.append(cols.get(m["name"], m["color"]))
	terrain.set_palette(pal)
	terrain.setup(center, R, H)
	terrain.dig_limit_r2 = (R + 10.0) * (R + 10.0)

	# туннели старых шахт
	tunnels.clear()
	for k in 2:
		var ang := s + k * PI * (0.8 + rng.randf() * 0.4)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var re := R * 0.95
		while re > 20.0 and height_at(dir.x * re, dir.z * re) < 16.0:
			re -= 2.0
		var a := dir * (re + 8.0) + Vector3(0, 4.5, 0)
		var b := dir * maxf(re - 40.0, 22.0) + Vector3(0, 4.5, 0)
		tunnels.append([center + a, center + b])

	total_voxels = terrain.fill(height_at, _mat_with_tunnels)
	_carve_tunnels()
	# камера Сердца в ядре
	_carve_capsule(core, core, 8.5, false)
	total_voxels = terrain.volume()
	terrain.build_all()
	for seg in tunnels:
		_tunnel_props(seg[0], seg[1])
	heart = Heart.new()
	heart.name = "Heart"
	heart_root.add_child(heart)
	heart.position = core
	heart.setup(biome.get("heart", Color8(255, 80, 110)), heart_max_hp(n))

	# рудные жилы
	var count: int = Config.mountain["node_base"] + (n - 1) * Config.mountain["node_per_mountain"]
	var placed := 0
	var tries := 0
	var id := 0
	while placed < count and tries < count * 8:
		tries += 1
		var ang := rng.randf_range(0, TAU)
		var rr := R * sqrt(rng.randf()) * 0.85
		var x := cos(ang) * rr
		var z := sin(ang) * rr
		var h := height_at(x, z)
		if h > 14.0:
			var y := rng.randf_range(4.0, h - 6.0)
			var pos := center + Vector3(x, y, z)
			if pos.distance_to(core) > 18.0:
				var c := 1.0 - pos.distance_to(core) / (R * 0.8)
				_place_node(_pick_ore(c, rng), pos, id, rng)
				id += 1
				placed += 1
	# богатые жилы в конце туннелей
	var ores: Array = biome["ores"]
	for seg in tunnels:
		var d: Vector3 = (seg[1] - seg[0]).normalized()
		var side := d.cross(Vector3.UP).normalized()
		_place_node(ores[mini(2, ores.size() - 1)][0], seg[1] + d * 4.0 + side * 2.0, id, rng); id += 1
		_place_node(ores[mini(3, ores.size() - 1)][0], seg[1] + d * 3.0 - side * 3.0 + Vector3(0, 3, 0), id, rng); id += 1
	weak_timer = 3.0

func _mat_with_tunnels(x: float, y: float, z: float, h: float) -> int:
	return material_at(x, y, z, h)

func _carve_tunnels() -> void:
	var t := terrain
	for seg in tunnels:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var lo := (Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z)) - Vector3.ONE * 7.0 - t.origin) / t.VS
		var hi := (Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z)) + Vector3.ONE * 7.0 - t.origin) / t.VS
		for k in range(maxi(int(lo.z), 1), mini(int(hi.z) + 1, t.nz - 1)):
			for j in range(maxi(int(lo.y), 1), mini(int(hi.y) + 1, t.ny - 1)):
				for i in range(maxi(int(lo.x), 1), mini(int(hi.x) + 1, t.nx - 1)):
					var p := t.sample_pos(i, j, k)
					if p.y < 0.0:
						continue
					var dd := _seg_dist(p, a, b)
					if dd < 5.6:
						var id := t.idx(i, j, k)
						t.dens[id] = minf(t.dens[id], clampf((dd - 4.6) / t.VS + 0.5, 0.0, 1.0))

func _carve_capsule(a: Vector3, b: Vector3, r: float, mark: bool) -> void:
	var t := terrain
	var lo := (Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z)) - Vector3.ONE * (r + 2.0) - t.origin) / t.VS
	var hi := (Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z)) + Vector3.ONE * (r + 2.0) - t.origin) / t.VS
	var ab := b - a
	var L2 := ab.dot(ab)
	for k in range(maxi(int(lo.z), 1), mini(int(hi.z) + 1, t.nz - 1)):
		for j in range(maxi(int(lo.y), 1), mini(int(hi.y) + 1, t.ny - 1)):
			for i in range(maxi(int(lo.x), 1), mini(int(hi.x) + 1, t.nx - 1)):
				var p := t.sample_pos(i, j, k)
				if p.y < 0.0:
					continue
				var tt := clampf((p - a).dot(ab) / L2, 0.0, 1.0) if L2 > 1e-6 else 0.0
				var dd := p.distance_to(a + ab * tt)
				if dd < r + 1.0:
					var id := t.idx(i, j, k)
					var nv := minf(t.dens[id], clampf((dd - r) / t.VS + 0.5, 0.0, 1.0))
					if nv < t.dens[id]:
						t.dens[id] = nv
						if mark:
							t._mark_dirty(i, j, k)

# ----------------------------------------------------------------------
# Сердце горы
# ----------------------------------------------------------------------
func heart_max_hp(n: int) -> float:
	return floorf(float(Config.heart["base_hp"]) * pow(float(Config.heart["growth"]), n - 1))

func heart_entrance() -> Vector3:
	return center + Vector3(0, 0, R + 6.0)

## Щит снят: прорубаем светящийся туннель от подножия (со стороны переработчика) к ядру
func open_heart() -> void:
	if heart_open or heart == null:
		return
	heart_open = true
	heart.set_shield(false)
	var a := center + Vector3(0, 2.6, R + 4.0)
	var b := core + Vector3(0, -1.5, 5.0)
	_carve_capsule(a, b, 4.8, true)
	_carve_capsule(core, core, 8.5, true)
	var col: Color = heart.color
	var dir := (b - a).normalized()
	var length := a.distance_to(b)
	var d := 6.0
	var k := 0
	while d < length:
		var p := a + dir * d
		var side := -1.0 if k % 2 == 0 else 1.0
		var holder := Node3D.new()
		heart_root.add_child(holder)
		holder.position = p + Vector3(side * 3.6, -1.2, 0)
		holder.rotation = Vector3(0, 0, side * 0.5)
		Models.crystal(holder, 0.45, 2.2, col, true)
		if k % 2 == 0:
			var l := OmniLight3D.new()
			l.light_color = col
			l.omni_range = 15.0
			l.light_energy = 1.5
			l.position = Vector3(0, 2.0, 0)
			holder.add_child(l)
		k += 1
		d += 9.0
	var sign := Models.label(heart_root, "К СЕРДЦУ ГОРЫ ↓", center + Vector3(0, 14.0, R + 8.0), 200, col.lightened(0.4), 28)
	sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y

func _tunnel_props(a: Vector3, b: Vector3) -> void:
	var dir := (b - a).normalized()
	var length := a.distance_to(b)
	var wood := Color8(110, 75, 45)
	var i := 0
	var t := 3.0
	while t < length - 2.0:
		i += 1
		var p := a + dir * t
		var frame := Node3D.new()
		frame.position = Vector3(p.x, 0.0, p.z)
		props_root.add_child(frame)
		frame.look_at_from_position(frame.position, frame.position + dir, Vector3.UP)
		Models.box(frame, Vector3(0.7, 7.5, 0.7), wood, Vector3(3.4, 3.75, 0))
		Models.box(frame, Vector3(0.7, 7.5, 0.7), wood, Vector3(-3.4, 3.75, 0))
		Models.box(frame, Vector3(7.6, 0.7, 0.8), wood, Vector3(0, 7.6, 0))
		Models.box(frame, Vector3(0.25, 0.25, 7.0), Color8(90, 90, 95), Vector3(1, 0.4, 3.5), Vector3.ZERO, Models.mat(Color8(90, 90, 95), 0.4, 0.8))
		Models.box(frame, Vector3(0.25, 0.25, 7.0), Color8(90, 90, 95), Vector3(-1, 0.4, 3.5), Vector3.ZERO, Models.mat(Color8(90, 90, 95), 0.4, 0.8))
		if i % 2 == 1:
			Models.box(frame, Vector3(0.6, 0.8, 0.6), Color8(255, 190, 90), Vector3(0, 6.8, 0), Vector3.ZERO, Models.glow_mat(Color8(255, 190, 90), 3.0))
			var l := OmniLight3D.new()
			l.light_color = Color8(255, 180, 90)
			l.omni_range = 16.0
			l.light_energy = 1.6
			l.position = Vector3(0, 6.2, 0)
			frame.add_child(l)
		t += 7.0

func _pick_ore(coreness: float, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for o in biome["ores"]:
		if coreness >= o[2]:
			total += o[1]
	var r := rng.randf() * total
	for o in biome["ores"]:
		if coreness >= o[2]:
			r -= o[1]
			if r <= 0.0:
				return o[0]
	return biome["ores"][0][0]

func _place_node(ore_name: String, pos: Vector3, id: int, rng: RandomNumberGenerator) -> void:
	var node := OreNode.new()
	nodes_root.add_child(node)
	node.position = pos
	node.setup(ore_name, Config.ores[ore_name], number, id, rng)

func remove_broken(ids: Array) -> void:
	for id in ids:
		broken_nodes[int(id)] = true
	for node in nodes_root.get_children():
		if node is OreNode and broken_nodes.has(node.node_id):
			node.queue_free()

# ----------------------------------------------------------------------
# Копание
# ----------------------------------------------------------------------
func in_dig_zone(p: Vector3) -> bool:
	var d := p - center
	return d.y > 0.3 and d.x * d.x + d.z * d.z <= (R + 10.0) * (R + 10.0)

## Возвращает {stones, value, mat} — value до множителей игрока
func dig(at: Vector3, radius: float, power: float, depth := -1.0, normal := Vector3.UP, soft := 99.0, max_hard := 99.0, slow := 1.0) -> Dictionary:
	var res := terrain.dig(at, radius, power, depth, normal, soft, max_hard, slow)
	var total: float = res["total"]
	if total <= 0.0:
		return {"stones": 0.0, "value": 0.0, "mat": 0, "blocked": res["blocked"], "blocked_mat": res["blocked_mat"]}
	mined_voxels += total
	var value := 0.0
	var best := 0
	var best_amt := 0.0
	var removed: Dictionary = res["removed"]
	for m in removed.keys():
		var amt: float = removed[m]
		value += amt * float(Config.materials[m]["value"])
		if amt > best_amt:
			best_amt = amt
			best = m
	var spv: float = Config.mountain["stones_per_voxel"]
	var stones := total * spv
	if pebbles:
		pebbles.on_dig(at, radius)
	dug.emit(at, radius, stones, best)
	return {"stones": stones, "value": value * spv * float(Config.mountain["coin_per_stone"]), "mat": best, "blocked": false, "blocked_mat": res["blocked_mat"]}

func nodes_in_radius(p: Vector3, radius: float) -> Array:
	var out := []
	for node in nodes_root.get_children():
		if node is OreNode and not node.is_queued_for_deletion() and node.global_position.distance_to(p) <= radius + 1.5:
			out.append(node)
	return out

func move_goal_stones() -> float:
	return maxf(total_voxels * float(Config.mountain["stones_per_voxel"]) * Config.move_goal_for(number), 1.0)

func move_progress() -> float:
	return clampf(delivered / move_goal_stones(), 0.0, 1.0)

func left_fraction() -> float:
	return clampf(1.0 - mined_voxels / maxf(total_voxels, 1.0), 0.0, 1.0)

# ----------------------------------------------------------------------
# Трещины (слабые места): удар даёт воронку +6, силу ×2.5 и камни ×1.5
# ----------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	weak_timer -= delta
	if weak_timer <= 0.0:
		weak_timer = float(Config.mountain["weak_point_every"])
		if weak_root.get_child_count() < int(Config.mountain["max_weak_points"]):
			spawn_weak_point()

func spawn_weak_point() -> Node3D:
	var space := get_world_3d().direct_space_state
	for attempt in 8:
		var ang := randf() * TAU
		var y := 6.0 + randf() * H * 0.6
		var from := center + Vector3(cos(ang) * (R + 40.0), y, sin(ang) * (R + 40.0))
		var to := center + Vector3(0, y * 0.8, 0)
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not in_dig_zone(hit["position"]):
			continue
		var wp := StaticBody3D.new()
		wp.collision_layer = 2
		wp.collision_mask = 0
		wp.set_meta("weak", true)
		weak_root.add_child(wp)
		wp.global_position = hit["position"]
		var normal: Vector3 = hit["normal"]
		var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
		wp.look_at(wp.global_position + normal, up)
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 2.5
		cs.shape = sh
		wp.add_child(cs)
		var col := Color8(255, 200, 70)
		var gm := Models.glow_mat(col, 4.0)
		var p := Vector2.ZERO
		for i in 7:
			var a := deg_to_rad(randf_range(-70, 70)) + (PI if i % 2 == 0 else 0.0)
			var length := 1.0 + randf() * 1.6
			var d := Vector2(cos(a), sin(a))
			var mid := p + d * length * 0.5
			Models.box(wp, Vector3(length, 0.22, 0.3), col, Vector3(mid.x, mid.y, -0.1), Vector3(0, 0, a), gm)
			p += d * length * 0.8
			if p.length() > 3.0:
				p = Vector2.ZERO
		var l := OmniLight3D.new()
		l.light_color = col
		l.omni_range = 10.0
		l.light_energy = 2.0
		l.position = Vector3(0, 0, -1.0)
		wp.add_child(l)
		var fx := CPUParticles3D.new()
		fx.amount = 10
		fx.lifetime = 0.9
		fx.direction = Vector3(0, 0, -1)
		fx.spread = 60.0
		fx.initial_velocity_min = 1.5
		fx.initial_velocity_max = 4.0
		fx.gravity = Vector3.ZERO
		fx.scale_amount_min = 0.1
		fx.scale_amount_max = 0.25
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		var pm := Models.glow_mat(col, 4.0, 0.9)
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.material = pm
		fx.mesh = qm
		wp.add_child(fx)
		get_tree().create_timer(40.0).timeout.connect(func(): if is_instance_valid(wp): wp.queue_free())
		return wp
	return null

# ----------------------------------------------------------------------
# Сохранение
# ----------------------------------------------------------------------
func export_state() -> Dictionary:
	return {
		"number": number, "seed": seed_value, "delivered": delivered, "mined": mined_voxels,
		"heart_hp": heart.hp if heart else 0.0,
		"broken": broken_nodes.keys(), "terrain": terrain.export_state(),
	}

func import_state(st: Dictionary) -> void:
	generate(int(st.get("number", 1)), int(st.get("seed", 1)))
	delivered = float(st.get("delivered", 0.0))
	mined_voxels = float(st.get("mined", 0.0))
	var bytes = st.get("terrain")
	if bytes is PackedByteArray and terrain.import_state(bytes):
		terrain.clear_chunks()
		terrain.build_all()
	remove_broken(st.get("broken", []))
	if move_progress() >= 1.0:
		open_heart()
	if heart and st.has("heart_hp"):
		heart.hp = clampf(float(st["heart_hp"]), 1.0, heart.max_hp)
