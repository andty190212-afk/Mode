extends RefCounted
class_name ToolModels
## Модели инструментов. Ось инструмента — вниз от кисти (-Y), рабочая часть смотрит вперёд (-Z).
## Все детали — скруглённые, с текстурами (дерево, металл, резина, краска).

static func _flat(mi: MeshInstance3D, sx: float, sz: float) -> MeshInstance3D:
	var b := mi.basis
	mi.basis = Basis(b.x * sx, b.y, b.z * sz)
	return mi

## Изогнутое плечо кирки: несколько сужающихся звеньев по дуге
static func _pick_arm(head: Node3D, side: float, steel: Material, chisel: bool) -> void:
	var pts := []
	for i in 5:
		var t := float(i) / 4.0
		pts.append(Vector3(0, 0.05 + 0.42 * t * t, side * (0.18 + 1.25 * t)))
	for i in 4:
		var ra := lerpf(0.17, 0.05, float(i) / 4.0)
		var rb := lerpf(0.17, 0.05, float(i + 1) / 4.0)
		if i == 3 and not chisel:
			rb = 0.0
		var mi := Models.beam(head, pts[i], pts[i + 1], ra, rb, steel, 6)
		if chisel:
			_flat(mi, 1.0 + i * 0.35, 1.0 - i * 0.12)

static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Tool"
	var steel := Models.metal_mat(Color8(196, 200, 208), 0.3)
	var dark_steel := Models.metal_mat(Color8(90, 94, 102), 0.45)
	var wood := Models.wood(Color8(156, 104, 60))
	var grip := Models.rubber(Color8(38, 38, 42))
	var yellow := Models.paint(Color8(245, 188, 36), 0.45, 0.15)
	var dark := Models.paint(Color8(52, 54, 60), 0.55, 0.35)
	match tier:
		1:
			pass
		2:  # чайная ложка
			var h := Models.cyl(root, 0.045, 0.075, 1.45, Color.WHITE, Vector3(0, -0.62, 0), Vector3.ZERO, 8, steel)
			_flat(h, 1.0, 0.45)
			Models.ball(root, 0.09, Color.WHITE, Vector3(0, 0.12, 0), 8, steel)
			var neck := Models.cyl(root, 0.075, 0.05, 0.3, Color.WHITE, Vector3(0, -1.44, -0.01), Vector3(0.1, 0, 0), 8, steel)
			_flat(neck, 1.0, 0.5)
			var bowl := Models.ball(root, 0.36, Color.WHITE, Vector3(0, -1.85, -0.06), 10, steel)
			bowl.scale = Vector3(1.0, 1.35, 0.38)
		3:  # лопата
			Models.cyl(root, 0.085, 0.085, 2.9, Color.WHITE, Vector3(0, -0.95, 0), Vector3.ZERO, 8, wood)
			# D-образная ручка
			var d := Models.torus(root, 0.17, 0.25, Color.WHITE, Vector3(0, 0.78, 0), Vector3(PI / 2, 0, 0), dark)
			d.scale = Vector3(1.25, 1.0, 1.0)
			Models.cyl(root, 0.07, 0.07, 0.5, Color.WHITE, Vector3(0, 0.82, 0), Vector3(0, 0, PI / 2), 8, grip)
			Models.cyl(root, 0.1, 0.1, 0.25, Color.WHITE, Vector3(0, 0.5, 0), Vector3.ZERO, 8, dark)
			# металлическая втулка и полотно
			Models.cyl(root, 0.1, 0.13, 0.55, Color.WHITE, Vector3(0, -2.55, -0.02), Vector3.ZERO, 8, steel)
			var blade := Node3D.new()
			blade.position = Vector3(0, -3.2, -0.1)
			blade.rotation = Vector3(0.14, 0, 0)
			root.add_child(blade)
			Models.box(blade, Vector3(0.95, 0.95, 0.06), Color.WHITE, Vector3(0, 0.05, 0), Vector3.ZERO, steel, 0.03)
			Models.box(blade, Vector3(0.66, 0.66, 0.06), Color.WHITE, Vector3(0, -0.38, 0), Vector3(0, 0, PI / 4), steel, 0.03)
			Models.cyl(blade, 0.045, 0.045, 0.98, Color.WHITE, Vector3(0, 0.52, 0.02), Vector3(0, 0, PI / 2), 8, steel)
			# рёбра жёсткости
			for x in [-0.22, 0.22]:
				Models.box(blade, Vector3(0.06, 0.7, 0.05), Color.WHITE, Vector3(x, 0.1, 0.05), Vector3.ZERO, steel, 0.02)
		4:  # кирка
			Models.cyl(root, 0.095, 0.115, 3.0, Color.WHITE, Vector3(0, -0.9, 0), Vector3.ZERO, 8, wood)
			# обмотка рукояти
			Models.cyl(root, 0.125, 0.125, 0.9, Color.WHITE, Vector3(0, 0.15, 0), Vector3.ZERO, 8, grip)
			for i in 4:
				Models.cyl(root, 0.13, 0.13, 0.05, Color.WHITE, Vector3(0, -0.22 + i * 0.25, 0), Vector3.ZERO, 8, dark)
			Models.ball(root, 0.13, Color.WHITE, Vector3(0, 0.6, 0), 8, grip)
			var head := Node3D.new()
			head.position = Vector3(0, -2.45, 0)
			root.add_child(head)
			Models.box(head, Vector3(0.34, 0.5, 0.46), Color.WHITE, Vector3.ZERO, Vector3.ZERO, dark_steel, 0.08)
			Models.cyl(head, 0.13, 0.13, 0.12, Color.WHITE, Vector3(0, 0.3, 0), Vector3.ZERO, 8, dark_steel)
			_pick_arm(head, -1.0, steel, false)
			_pick_arm(head, 1.0, steel, true)
		5:  # отбойный молоток
			# Т-образная ручка
			Models.cyl(root, 0.11, 0.11, 1.5, Color.WHITE, Vector3(0, 0.0, 0), Vector3(0, 0, PI / 2), 8, grip)
			for x in [-0.8, 0.8]:
				Models.cyl(root, 0.13, 0.13, 0.12, Color.WHITE, Vector3(x, 0, 0), Vector3(0, 0, PI / 2), 8, dark)
			Models.cyl(root, 0.12, 0.16, 0.5, Color.WHITE, Vector3(0, -0.25, 0), Vector3.ZERO, 8, dark)
			# корпус с рёбрами
			Models.cyl(root, 0.36, 0.4, 1.5, Color.WHITE, Vector3(0, -1.2, 0), Vector3.ZERO, 10, yellow)
			for i in 4:
				Models.cyl(root, 0.42, 0.42, 0.07, Color.WHITE, Vector3(0, -0.6 - i * 0.22, 0), Vector3.ZERO, 10, dark)
			Models.box(root, Vector3(0.3, 0.55, 0.3), Color.WHITE, Vector3(0.38, -1.0, 0), Vector3.ZERO, dark)
			Models.torus(root, 0.06, 0.12, Color.WHITE, Vector3(0.55, -0.7, 0), Vector3(0, 0, PI / 2), grip)
			# патрон и пика
			Models.cyl(root, 0.24, 0.3, 0.45, Color.WHITE, Vector3(0, -2.15, 0), Vector3.ZERO, 8, dark_steel)
			Models.cyl(root, 0.075, 0.075, 0.9, Color.WHITE, Vector3(0, -2.8, 0), Vector3.ZERO, 8, steel)
			Models.cyl(root, 0.0, 0.075, 0.3, Color.WHITE, Vector3(0, -3.4, 0), Vector3(PI, 0, 0), 4, steel)
		6:  # мини-экскаватор
			Models.box(root, Vector3(0.95, 0.75, 0.95), Color.WHITE, Vector3(0, -0.3, 0), Vector3.ZERO, yellow)
			Models.box(root, Vector3(0.8, 0.4, 0.05), Color.WHITE, Vector3(0, -0.2, -0.48), Vector3.ZERO, Models.mat(Color8(140, 190, 225), 0.1, 0.4, 0.0, false, ""))
			for x in [-0.55, 0.55]:
				Models.box(root, Vector3(0.22, 0.32, 1.15), Color.WHITE, Vector3(x, -0.72, 0), Vector3.ZERO, grip, 0.12)
			var a1 := Vector3(0, -0.6, -0.3)
			var a2 := Vector3(0, -2.2, -0.75)
			var a3 := Vector3(0, -3.05, -0.45)
			Models.box(root, Vector3(0.3, (a2 - a1).length(), 0.32), Color.WHITE, (a1 + a2) * 0.5, Vector3(atan2(a2.z - a1.z, a1.y - a2.y) * -1.0, 0, 0), yellow)
			Models.box(root, Vector3(0.26, (a3 - a2).length(), 0.28), Color.WHITE, (a2 + a3) * 0.5, Vector3(atan2(a3.z - a2.z, a2.y - a3.y) * -1.0, 0, 0), yellow)
			Models.beam(root, a1 + Vector3(0, 0, -0.25), a2 + Vector3(0, 0.5, -0.2), 0.06, 0.06, steel, 6)
			Models.cyl(root, 0.1, 0.1, 0.4, Color.WHITE, a2, Vector3(0, 0, PI / 2), 8, dark_steel)
			var bucket := Node3D.new()
			bucket.position = Vector3(0, -3.2, -0.6)
			root.add_child(bucket)
			Models.box(bucket, Vector3(1.0, 0.7, 0.7), Color.WHITE, Vector3.ZERO, Vector3.ZERO, dark)
			for i in 4:
				Models.cyl(bucket, 0.0, 0.08, 0.35, Color.WHITE, Vector3(-0.36 + i * 0.24, -0.45, -0.3), Vector3(PI, 0, 0), 4, steel)
		7:  # бульдозер
			Models.box(root, Vector3(1.0, 0.8, 1.0), Color.WHITE, Vector3(0, -0.4, 0), Vector3.ZERO, yellow)
			Models.box(root, Vector3(0.7, 0.5, 0.05), Color.WHITE, Vector3(0, -0.3, -0.5), Vector3.ZERO, Models.mat(Color8(140, 190, 225), 0.1, 0.4, 0.0, false, ""))
			Models.cyl(root, 0.07, 0.07, 0.5, Color.WHITE, Vector3(0.3, 0.2, 0.3), Vector3.ZERO, 8, dark)
			for x in [0.6, -0.6]:
				Models.box(root, Vector3(0.2, 1.6, 0.2), Color.WHITE, Vector3(x, -1.4, -0.2), Vector3.ZERO, dark)
				Models.beam(root, Vector3(x * 0.6, -0.5, -0.5), Vector3(x * 0.9, -2.1, -0.5), 0.07, 0.05, steel, 6)
			Models.box(root, Vector3(3.2, 1.3, 0.25), Color.WHITE, Vector3(0, -2.4, -0.4), Vector3(0.35, 0, 0), yellow)
			for i in 5:
				Models.box(root, Vector3(0.08, 1.1, 0.1), Color.WHITE, Vector3(-1.2 + i * 0.6, -2.35, -0.25), Vector3(0.35, 0, 0), dark, 0.03)
			Models.box(root, Vector3(3.2, 0.12, 0.3), Color.WHITE, Vector3(0, -3.05, -0.55), Vector3.ZERO, steel)
		8:  # связка динамита
			var red := Models.paint(Color8(205, 42, 36), 0.65, 0.0)
			var band := Models.fabric(Color8(235, 220, 190))
			for i in 3:
				Models.cyl(root, 0.17, 0.17, 1.2, Color.WHITE, Vector3(-0.2 + i * 0.2, -0.75, 0), Vector3.ZERO, 8, red)
				Models.cyl(root, 0.175, 0.175, 0.3, Color.WHITE, Vector3(-0.2 + i * 0.2, -0.95, 0), Vector3.ZERO, 8, band)
			Models.cyl(root, 0.17, 0.17, 1.2, Color.WHITE, Vector3(-0.1, -0.75, 0.25), Vector3.ZERO, 8, red)
			Models.cyl(root, 0.17, 0.17, 1.2, Color.WHITE, Vector3(0.1, -0.75, 0.25), Vector3.ZERO, 8, red)
			for y in [-0.45, -1.2]:
				Models.box(root, Vector3(0.75, 0.12, 0.65), Color.WHITE, Vector3(0, y, 0.12), Vector3.ZERO, Models.rubber(Color8(60, 55, 50)), 0.05)
			var fuse := Models.mat(Color8(230, 215, 190), 0.9, 0.0, 0.0, false, "fabric")
			Models.beam(root, Vector3(0, -1.35, 0), Vector3(0.1, -1.6, -0.05), 0.03, 0.03, fuse, 6)
			Models.beam(root, Vector3(0.1, -1.6, -0.05), Vector3(0.0, -1.8, -0.1), 0.03, 0.025, fuse, 6)
			Models.ball(root, 0.09, Color8(255, 200, 80), Vector3(0, -1.82, -0.1), 6, Models.glow_mat(Color8(255, 200, 80), 5.0))
		9:  # горный лазер
			var body := Models.paint(Color8(232, 236, 242), 0.35, 0.25)
			Models.box(root, Vector3(0.5, 1.4, 0.6), Color.WHITE, Vector3(0, -0.6, 0.1), Vector3.ZERO, body)
			Models.box(root, Vector3(0.3, 0.6, 0.35), Color.WHITE, Vector3(0, 0.2, 0.25), Vector3(-0.3, 0, 0), grip)
			for i in 4:
				Models.box(root, Vector3(0.62, 0.06, 0.5), Color.WHITE, Vector3(0, -0.3 - i * 0.18, 0.15), Vector3.ZERO, dark, 0.02)
			Models.cyl(root, 0.14, 0.2, 1.3, Color.WHITE, Vector3(0, -1.7, 0.1), Vector3.ZERO, 8, dark_steel)
			for i in 3:
				Models.cyl(root, 0.22, 0.22, 0.06, Color.WHITE, Vector3(0, -1.3 - i * 0.3, 0.1), Vector3.ZERO, 8, steel)
			Models.cyl(root, 0.16, 0.16, 0.12, Color.WHITE, Vector3(0, -2.38, 0.1), Vector3.ZERO, 8, Models.glow_mat(Color8(90, 230, 255), 4.0))
			Models.box(root, Vector3(0.4, 0.4, 0.06), Color.WHITE, Vector3(0, -0.5, -0.22), Vector3.ZERO, Models.glow_mat(Color8(90, 230, 255), 2.0))
		10:  # грави-пушка
			var orange := Models.paint(Color8(240, 120, 30), 0.45, 0.2)
			Models.box(root, Vector3(0.7, 1.6, 0.8), Color.WHITE, Vector3(0, -0.7, 0.1), Vector3.ZERO, dark)
			Models.box(root, Vector3(0.75, 0.6, 0.85), Color.WHITE, Vector3(0, -0.4, 0.1), Vector3.ZERO, orange)
			Models.box(root, Vector3(0.3, 0.6, 0.35), Color.WHITE, Vector3(0, 0.3, 0.3), Vector3(-0.3, 0, 0), grip)
			for i in 3:
				Models.cyl(root, 0.42, 0.42, 0.07, Color.WHITE, Vector3(0, -0.9 - i * 0.2, 0.1), Vector3.ZERO, 10, steel)
			for a in [0.0, 2.1, 4.2]:
				Models.beam(root, Vector3(cos(a) * 0.3, -1.5, 0.1 + sin(a) * 0.3), Vector3(cos(a) * 0.45, -2.35, 0.1 + sin(a) * 0.45), 0.08, 0.05, orange, 6)
			Models.ball(root, 0.22, Color.WHITE, Vector3(0, -1.9, 0.1), 8, Models.glow_mat(Color8(255, 170, 60), 4.0))
		11:  # карманная чёрная дыра
			Models.ball(root, 0.55, Color.BLACK, Vector3(0, -0.9, -0.2), 12, Models.mat(Color(0.02, 0.0, 0.04), 0.1, 0.0, 0.0, false, ""))
			Models.torus(root, 0.7, 0.85, Color8(170, 80, 255), Vector3(0, -0.9, -0.2), Vector3(0.6, 0, 0.3), Models.glow_mat(Color8(170, 80, 255), 4.0, 0.9))
			var l := OmniLight3D.new()
			l.light_color = Color8(170, 80, 255)
			l.light_energy = 1.5
			l.omni_range = 5.0
			l.position = Vector3(0, -0.9, -0.2)
			root.add_child(l)
	return root

## Кулак для иконки «Голые руки»
static func fist_icon() -> Node3D:
	var root := Node3D.new()
	var skin := Models.mat(Color8(240, 188, 150), 0.6, 0.0, 0.0, false, "")
	var sleeve := Models.fabric(Color8(60, 120, 200))
	Models.box(root, Vector3(0.9, 0.85, 0.7), Color.WHITE, Vector3(0, 0, 0), Vector3.ZERO, skin, 0.3)
	for i in 4:
		var f := Models.cyl(root, 0.15, 0.15, 0.55, Color.WHITE, Vector3(-0.3 + i * 0.2, 0.25 - absf(i - 1.5) * 0.04, -0.33), Vector3(0, 0, PI / 2), 8, skin)
		f.scale = Vector3(1.0, 0.55, 1.0)
	var th := Models.cyl(root, 0.13, 0.15, 0.55, Color.WHITE, Vector3(-0.3, -0.12, -0.3), Vector3(0, 0, PI / 2 - 0.25), 8, skin)
	th.scale = Vector3(1.0, 1.0, 1.0)
	Models.cyl(root, 0.4, 0.42, 0.7, Color.WHITE, Vector3(0, -0.75, 0.05), Vector3.ZERO, 10, sleeve)
	Models.cyl(root, 0.43, 0.43, 0.14, Color.WHITE, Vector3(0, -0.42, 0.05), Vector3.ZERO, 10, Models.fabric(Color8(220, 140, 40)))
	return root

## Модель камнеискателя (в левой руке)
static func detector(tier: int) -> Node3D:
	var root := Node3D.new()
	var dark := Models.paint(Color8(50, 52, 58), 0.55, 0.35)
	var shaft := Models.metal_mat(Color8(170, 175, 185), 0.35)
	var col: Color = [Color8(150, 150, 150), Color8(80, 170, 255), Color8(90, 230, 140), Color8(255, 90, 90)][clampi(tier, 1, 4) - 1]
	var paint := Models.paint(col, 0.4, 0.25)
	Models.beam(root, Vector3(0, 0.05, 0.1), Vector3(0, -2.4, -0.75), 0.06, 0.05, shaft, 8)
	# рукоять и подлокотник
	Models.cyl(root, 0.1, 0.1, 0.55, Color.WHITE, Vector3(0, -0.05, 0.08), Vector3(0.3, 0, 0), 8, Models.rubber())
	var cuff := Models.cyl(root, 0.22, 0.22, 0.2, Color.WHITE, Vector3(0, 0.35, 0.3), Vector3(0.3, 0, 0), 10, dark)
	cuff.scale = Vector3(1.0, 1.0, 0.6)
	# блок с экраном
	Models.box(root, Vector3(0.38, 0.3, 0.44), Color.WHITE, Vector3(0, -0.35, -0.08), Vector3(0.3, 0, 0), paint)
	Models.box(root, Vector3(0.26, 0.04, 0.26), Color.WHITE, Vector3(0, -0.19, -0.1), Vector3(0.3, 0, 0), Models.glow_mat(col, 1.5), 0.0)
	# катушка
	Models.cyl(root, 0.55, 0.55, 0.08, Color.WHITE, Vector3(0, -2.45, -0.78), Vector3(0.35, 0, 0), 12, paint)
	Models.torus(root, 0.44, 0.58, Color.WHITE, Vector3(0, -2.42, -0.79), Vector3(0.35, 0, 0), dark)
	Models.cyl(root, 0.12, 0.12, 0.1, Color.WHITE, Vector3(0, -2.38, -0.8), Vector3(0.35, 0, 0), 8, Models.glow_mat(col, 1.2))
	return root
