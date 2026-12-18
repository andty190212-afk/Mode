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
	Models.box(root, size, Color.WHITE, Vector3.ZERO, Vector3.ZERO, Models.mat(c, 0.9))
	Models.box(root, Vector3(size.x * 0.8, size.y * 0.32, 0.12), Color.WHITE, Vector3(0, -size.y * 0.16, size.z * 0.5), Vector3.ZERO, Models.mat(c.darkened(0.25), 0.9))
	Models.box(root, Vector3(size.x * 1.02, size.y * 0.18, size.z * 1.04), Color.WHITE, Vector3(0, size.y * 0.42, 0), Vector3.ZERO, Models.mat(c.darkened(0.15), 0.9))
	for x in [-0.28, 0.28]:
		Models.box(root, Vector3(0.14, size.y * 0.9, 0.08), Color.WHITE, Vector3(x * size.x, 0, -size.z * 0.52), Vector3.ZERO, Models.mat(Color8(60, 50, 40), 0.9))
	return root

static func cart(bag: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Cart"
	var c: Color = bag["color"]
	var body := Models.mat(c, 0.6, 0.2)
	var dark := Models.mat(Color8(40, 40, 45), 0.8)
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
		var env := Models.ball(holder, 1.4, Color.WHITE, Vector3(0, 5.5, 0), 12, body)
		env.scale = Vector3(1.0, 0.9, 2.2)
		Models.box(holder, Vector3(1.2, 0.8, 2.0), Color.WHITE, Vector3(0, 3.6, 0), Vector3.ZERO, dark)
		for x in [-0.5, 0.5]:
			Models.box(holder, Vector3(0.05, 1.2, 0.05), Color.WHITE, Vector3(x, 4.5, 0), Vector3.ZERO, dark)
		Models.box(holder, Vector3(0.1, 1.2, 0.9), Color.WHITE, Vector3(0, 5.6, 2.9), Vector3.ZERO, Models.mat(c.darkened(0.2), 0.6))
	elif bag["kind"] == "portal":
		Models.torus(holder, 1.0, 1.3, c, Vector3(0, 2.0, 0), Vector3(PI / 2, 0, 0), Models.glow_mat(c, 3.0))
		Models.cyl(holder, 1.0, 1.0, 0.05, Color.WHITE, Vector3(0, 2.0, 0), Vector3(PI / 2, 0, 0), 16, Models.glow_mat(Color8(40, 10, 80), 1.0, 0.85))
	else:
		Models.box(holder, Vector3(2.0, 1.0, 2.6), Color.WHITE, Vector3(0, 1.2, 0), Vector3.ZERO, body)
		Models.box(holder, Vector3(1.8, 0.1, 2.4), Color.WHITE, Vector3(0, 1.65, 0), Vector3.ZERO, Models.mat(Color8(120, 110, 100), 0.95))
		var wheels := [[-1.05, -0.9], [-1.05, 0.9], [1.05, -0.9], [1.05, 0.9]]
		if bag["kind"] == "barrow":
			wheels = [[0.0, -1.5]]
			for x in [-0.6, 0.6]:
				Models.box(holder, Vector3(0.12, 0.12, 1.6), Color.WHITE, Vector3(x, 1.1, 1.9), Vector3(-0.2, 0, 0), Models.mat(Color8(140, 95, 55), 0.8))
		for w in wheels:
			Models.cyl(holder, 0.45, 0.45, 0.25, Color.WHITE, Vector3(w[0], 0.45, w[1]), Vector3(0, 0, PI / 2), 12, dark)
		if bag["kind"] in ["truck", "megatruck"]:
			Models.box(holder, Vector3(2.0, 1.6, 1.2), Color.WHITE, Vector3(0, 1.5, -2.0), Vector3.ZERO, body)
			Models.box(holder, Vector3(1.8, 0.7, 0.05), Color.WHITE, Vector3(0, 1.9, -2.62), Vector3.ZERO, Models.mat(Color8(150, 200, 230), 0.1, 0.3))
	var fill := Node3D.new()
	fill.name = "Stones"
	holder.add_child(fill)
	for i in 6:
		Models.rock(fill, 0.35, Color8(130, 120, 110), Vector3(randf_range(-0.7, 0.7), 1.8, randf_range(-1.0, 1.0)), i + 7)
	fill.visible = false
	return root
