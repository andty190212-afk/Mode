extends RefCounted
class_name BagModels
## Модели рюкзаков и тележек (для иконок в лавке и за спиной/позади игрока).

static func build(tier: int) -> Node3D:
	var bag := Config.bag_def(tier)
	if bag["kind"] == "pack":
		return pack(bag)
	return cart(bag)

static func pack(bag: Dictionary) -> Node3D:
	var root := Node3D.new()
	var size: Vector3 = bag["size"]
	var c: Color = bag["color"]
	var cloth := Models.fabric(c)
	var cloth2 := Models.fabric(c.darkened(0.22))
	var leather := Models.mat(Color8(92, 62, 40), 0.7, 0.0, 0.0, false, "rubber")
	var buckle := Models.metal_mat(Color8(200, 190, 150), 0.3)
	var r := minf(size.x, minf(size.y, size.z)) * 0.32
	# корпус — мягкий, со скруглёнными краями
	Models.box(root, size, Color.WHITE, Vector3.ZERO, Vector3.ZERO, cloth, r)
	# клапан сверху
	Models.box(root, Vector3(size.x * 1.03, size.y * 0.3, size.z * 1.06), Color.WHITE, Vector3(0, size.y * 0.37, 0.02), Vector3.ZERO, cloth2, r * 0.8)
	# передний карман
	Models.box(root, Vector3(size.x * 0.72, size.y * 0.34, size.z * 0.3), Color.WHITE, Vector3(0, -size.y * 0.18, size.z * 0.52), Vector3.ZERO, cloth2, r * 0.6)
	# боковые карманы
	for x in [-1.0, 1.0]:
		Models.box(root, Vector3(size.x * 0.18, size.y * 0.4, size.z * 0.6), Color.WHITE, Vector3(x * size.x * 0.54, -size.y * 0.15, 0), Vector3.ZERO, cloth2, r * 0.4)
	# ремешки клапана с пряжками
	for x in [-0.25, 0.25]:
		Models.box(root, Vector3(size.x * 0.1, size.y * 0.42, 0.06), Color.WHITE, Vector3(x * size.x, size.y * 0.22, size.z * 0.55), Vector3.ZERO, leather, 0.02)
		Models.box(root, Vector3(size.x * 0.14, size.x * 0.1, 0.08), Color.WHITE, Vector3(x * size.x, size.y * 0.06, size.z * 0.57), Vector3.ZERO, buckle, 0.02)
	# лямки со стороны спины
	for x in [-0.28, 0.28]:
		Models.box(root, Vector3(0.16, size.y * 0.88, 0.1), Color.WHITE, Vector3(x * size.x, 0, -size.z * 0.53), Vector3.ZERO, leather, 0.04)
	# скатка сверху у больших рюкзаков
	if size.y > 2.2:
		Models.cyl(root, size.z * 0.28, size.z * 0.28, size.x * 0.95, Color.WHITE, Vector3(0, size.y * 0.58, 0), Vector3(0, 0, PI / 2), 10, Models.fabric(Color8(90, 120, 80)))
	return root

static func _wheel(parent: Node3D, pos: Vector3, r: float, w: float) -> void:
	Models.cyl(parent, r, r, w, Color.WHITE, pos, Vector3(0, 0, PI / 2), 12, Models.rubber())
	Models.cyl(parent, r * 0.55, r * 0.55, w * 1.12, Color.WHITE, pos, Vector3(0, 0, PI / 2), 10, Models.metal_mat(Color8(170, 172, 178), 0.35))
	Models.cyl(parent, r * 0.18, r * 0.18, w * 1.3, Color.WHITE, pos, Vector3(0, 0, PI / 2), 8, Models.metal_mat(Color8(90, 92, 98), 0.4))

static func cart(bag: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Cart"
	var c: Color = bag["color"]
	var body := Models.paint(c, 0.5, 0.25)
	var dark := Models.paint(Color8(40, 40, 45), 0.6, 0.3)
	var steel := Models.metal_mat(Color8(150, 155, 162), 0.4)
	var wood := Models.wood(Color8(150, 104, 62), true)
	var s := 1.0
	match bag["kind"]:
		"barrow": s = 1.0
		"minecart": s = 1.3
		"truck": s = 1.9
		"megatruck": s = 2.6
		"airship": s = 2.2
		"portal": s = 1.4
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * s
	root.add_child(holder)
	if bag["kind"] == "airship":
		var env := Models.ball(holder, 1.4, Color.WHITE, Vector3(0, 5.5, 0), 12, Models.fabric(c))
		env.scale = Vector3(1.0, 0.9, 2.2)
		for i in 3:
			var ring := Models.torus(holder, 1.36, 1.44, Color.WHITE, Vector3(0, 5.5, -1.2 + i * 1.2), Vector3(PI / 2, 0, 0), Models.fabric(c.darkened(0.25)))
			ring.scale = Vector3(1.0, 1.0, 0.9 * (1.0 - absf(i - 1) * 0.25))
		Models.box(holder, Vector3(1.2, 0.8, 2.0), Color.WHITE, Vector3(0, 3.6, 0), Vector3.ZERO, wood)
		for x in [-0.5, 0.5]:
			for z in [-0.7, 0.7]:
				Models.beam(holder, Vector3(x, 4.0, z), Vector3(x * 1.4, 4.6, z * 1.4), 0.03, 0.03, Models.fabric(Color8(200, 190, 160)), 6)
		Models.box(holder, Vector3(0.1, 1.2, 0.9), Color.WHITE, Vector3(0, 5.6, 2.9), Vector3.ZERO, Models.paint(c.darkened(0.2)))
		Models.box(holder, Vector3(1.6, 0.1, 0.7), Color.WHITE, Vector3(0, 5.3, 2.9), Vector3.ZERO, Models.paint(c.darkened(0.2)))
	elif bag["kind"] == "portal":
		Models.torus(holder, 1.0, 1.3, c, Vector3(0, 2.0, 0), Vector3(PI / 2, 0, 0), Models.glow_mat(c, 3.0))
		Models.torus(holder, 1.28, 1.42, c, Vector3(0, 2.0, 0), Vector3(PI / 2, 0, 0), Models.metal_mat(Color8(80, 70, 100), 0.3))
		Models.cyl(holder, 1.0, 1.0, 0.05, Color.WHITE, Vector3(0, 2.0, 0), Vector3(PI / 2, 0, 0), 16, Models.glow_mat(Color8(40, 10, 80), 1.0, 0.85))
		Models.box(holder, Vector3(1.6, 0.3, 0.8), Color.WHITE, Vector3(0, 0.5, 0), Vector3.ZERO, Models.metal_mat(Color8(80, 70, 100), 0.3))
	elif bag["kind"] == "barrow":
		# тачка: металлическое корыто, одно колесо, деревянные ручки
		var tub := Node3D.new()
		tub.position = Vector3(0, 1.3, -0.1)
		tub.rotation = Vector3(0.08, 0, 0)
		holder.add_child(tub)
		Models.box(tub, Vector3(1.6, 0.15, 2.0), Color.WHITE, Vector3(0, -0.4, 0), Vector3.ZERO, body, 0.06)
		for x in [-1.0, 1.0]:
			Models.box(tub, Vector3(0.1, 0.95, 2.3), Color.WHITE, Vector3(x * 0.88, 0.0, 0), Vector3(0, 0, -x * 0.25), body, 0.04)
		for z in [-1.0, 1.0]:
			Models.box(tub, Vector3(1.9, 0.95, 0.1), Color.WHITE, Vector3(0, 0.0, z * 1.1), Vector3(z * 0.3, 0, 0), body, 0.04)
		for x in [-1.0, 1.0]:
			Models.box(tub, Vector3(0.12, 0.12, 2.6), Color.WHITE, Vector3(x * 1.0, 0.47, 0), Vector3.ZERO, steel, 0.05)
		for z in [-1.0, 1.0]:
			Models.box(tub, Vector3(2.1, 0.12, 0.12), Color.WHITE, Vector3(0, 0.47, z * 1.25), Vector3.ZERO, steel, 0.05)
		for x in [-0.6, 0.6]:
			Models.beam(holder, Vector3(x, 0.8, -1.3), Vector3(x * 1.05, 1.15, 2.7), 0.07, 0.07, wood, 8)
			Models.cyl(holder, 0.085, 0.085, 0.45, Color.WHITE, Vector3(x * 1.05, 1.15, 2.55), Vector3(PI / 2 - 0.1, 0, 0), 8, Models.rubber())
			Models.beam(holder, Vector3(x, 0.85, 0.6), Vector3(x * 0.9, 0.0, 1.0), 0.05, 0.05, steel, 6)
		Models.beam(holder, Vector3(-0.3, 0.45, -1.5), Vector3(0.3, 0.45, -1.5), 0.05, 0.05, steel, 6)
		_wheel(holder, Vector3(0, 0.45, -1.5), 0.45, 0.25)
	else:
		# вагонетка / грузовик: корпус с рёбрами и заклёпками, колёса с дисками
		Models.box(holder, Vector3(2.0, 0.2, 2.6), Color.WHITE, Vector3(0, 0.8, 0), Vector3.ZERO, body, 0.08)
		for x in [-0.95, 0.95]:
			Models.box(holder, Vector3(0.1, 1.0, 2.6), Color.WHITE, Vector3(x, 1.2, 0), Vector3.ZERO, body, 0.04)
		for z in [-1.25, 1.25]:
			Models.box(holder, Vector3(2.0, 1.0, 0.1), Color.WHITE, Vector3(0, 1.2, z), Vector3.ZERO, body, 0.04)
		Models.box(holder, Vector3(1.8, 0.1, 2.4), Color.WHITE, Vector3(0, 0.95, 0), Vector3.ZERO, Models.mat(Color8(110, 100, 92), 0.95, 0.0, 0.0, false, "stone"), 0.0)
		for x in [-1.0, 1.0]:
			Models.box(holder, Vector3(0.14, 0.12, 2.7), Color.WHITE, Vector3(x, 1.72, 0), Vector3.ZERO, steel, 0.05)
		for z in [-1.3, 1.3]:
			Models.box(holder, Vector3(2.14, 0.12, 0.14), Color.WHITE, Vector3(0, 1.72, z), Vector3.ZERO, steel, 0.05)
		for z in [-0.9, 0.0, 0.9]:
			for x in [-1.02, 1.02]:
				Models.box(holder, Vector3(0.08, 0.9, 0.14), Color.WHITE, Vector3(x, 1.2, z), Vector3.ZERO, Models.paint(c.darkened(0.2), 0.5, 0.3), 0.03)
		for x in [-1.03, 1.03]:
			for z in [-1.1, -0.4, 0.4, 1.1]:
				Models.ball(holder, 0.05, Color.WHITE, Vector3(x, 1.55, z), 6, steel)
		Models.box(holder, Vector3(1.6, 0.25, 2.4), Color.WHITE, Vector3(0, 0.6, 0), Vector3.ZERO, dark, 0.08)
		for w in [[-1.05, -0.9], [-1.05, 0.9], [1.05, -0.9], [1.05, 0.9]]:
			_wheel(holder, Vector3(w[0], 0.45, w[1]), 0.45, 0.25)
		if bag["kind"] in ["truck", "megatruck"]:
			Models.box(holder, Vector3(2.0, 1.6, 1.2), Color.WHITE, Vector3(0, 1.5, -2.0), Vector3.ZERO, body, 0.25)
			Models.box(holder, Vector3(1.7, 0.7, 0.05), Color.WHITE, Vector3(0, 1.95, -2.61), Vector3.ZERO, Models.mat(Color8(150, 200, 230), 0.1, 0.3, 0.0, false, ""))
			for x in [-0.7, 0.7]:
				Models.cyl(holder, 0.14, 0.14, 0.08, Color.WHITE, Vector3(x, 1.1, -2.61), Vector3(PI / 2, 0, 0), 8, Models.glow_mat(Color8(255, 245, 210), 1.5))
			Models.box(holder, Vector3(2.1, 0.3, 0.2), Color.WHITE, Vector3(0, 0.75, -2.62), Vector3.ZERO, steel, 0.08)
			_wheel(holder, Vector3(-1.05, 0.45, -2.0), 0.45, 0.25)
			_wheel(holder, Vector3(1.05, 0.45, -2.0), 0.45, 0.25)
	var fill := Node3D.new()
	fill.name = "Stones"
	holder.add_child(fill)
	for i in 6:
		Models.rock(fill, 0.35, Color8(130, 120, 110), Vector3(randf_range(-0.7, 0.7), 1.8, randf_range(-1.0, 1.0)), i + 7)
	fill.visible = false
	return root
