extends RefCounted
class_name ToolModels
## Модели инструментов. Ось инструмента — вниз от кисти (-Y), рабочая часть смотрит вперёд (-Z).

static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Tool"
	var steel := Models.mat(Color8(190, 195, 205), 0.3, 0.85)
	var wood := Models.mat(Color8(140, 95, 55), 0.8)
	var yellow := Models.mat(Color8(245, 190, 40), 0.55, 0.1)
	var dark := Models.mat(Color8(50, 52, 58), 0.6, 0.4)
	match tier:
		1:
			pass
		2:  # чайная ложка
			Models.box(root, Vector3(0.14, 1.5, 0.07), Color.WHITE, Vector3(0, -0.6, 0), Vector3.ZERO, steel)
			var bowl := Models.ball(root, 0.36, Color.WHITE, Vector3(0, -1.5, -0.05), 10, steel)
			bowl.scale = Vector3(1.0, 1.4, 0.4)
		3:  # лопата
			Models.cyl(root, 0.09, 0.09, 3.0, Color.WHITE, Vector3(0, -0.9, 0), Vector3.ZERO, 6, wood)
			Models.box(root, Vector3(0.6, 0.12, 0.12), Color.WHITE, Vector3(0, 0.55, 0), Vector3.ZERO, wood)
			Models.box(root, Vector3(0.95, 1.15, 0.08), Color.WHITE, Vector3(0, -2.85, -0.1), Vector3(0.15, 0, 0), steel)
		4:  # кирка
			Models.cyl(root, 0.09, 0.1, 3.0, Color.WHITE, Vector3(0, -0.9, 0), Vector3.ZERO, 6, wood)
			var head := Node3D.new()
			head.position = Vector3(0, -2.4, 0)
			root.add_child(head)
			Models.box(head, Vector3(0.24, 0.3, 1.6), Color.WHITE, Vector3.ZERO, Vector3.ZERO, steel)
			Models.cyl(head, 0.0, 0.17, 0.9, Color.WHITE, Vector3(0, -0.12, -1.15), Vector3(-PI / 2 - 0.25, 0, 0), 4, steel)
			Models.cyl(head, 0.0, 0.17, 0.9, Color.WHITE, Vector3(0, -0.12, 1.15), Vector3(PI / 2 + 0.25, 0, 0), 4, steel)
		5:  # отбойный молоток
			Models.box(root, Vector3(1.3, 0.18, 0.18), Color.WHITE, Vector3(0, 0.0, 0), Vector3.ZERO, dark)
			Models.cyl(root, 0.38, 0.38, 1.5, Color.WHITE, Vector3(0, -0.9, 0), Vector3.ZERO, 8, yellow)
			Models.cyl(root, 0.28, 0.32, 0.4, Color.WHITE, Vector3(0, -1.8, 0), Vector3.ZERO, 8, dark)
			Models.cyl(root, 0.06, 0.1, 1.2, Color.WHITE, Vector3(0, -2.55, 0), Vector3.ZERO, 6, steel)
		6:  # мини-экскаватор
			Models.box(root, Vector3(0.9, 0.7, 0.9), Color.WHITE, Vector3(0, -0.3, 0), Vector3.ZERO, yellow)
			Models.box(root, Vector3(0.35, 1.8, 0.35), Color.WHITE, Vector3(0, -1.4, -0.3), Vector3(0.3, 0, 0), yellow)
			Models.box(root, Vector3(0.3, 1.4, 0.3), Color.WHITE, Vector3(0, -2.5, -0.9), Vector3(-0.5, 0, 0), yellow)
			var bucket := Node3D.new()
			bucket.position = Vector3(0, -3.1, -0.6)
			root.add_child(bucket)
			Models.box(bucket, Vector3(1.0, 0.7, 0.7), Color.WHITE, Vector3.ZERO, Vector3.ZERO, dark)
			for i in 4:
				Models.cyl(bucket, 0.0, 0.08, 0.35, Color.WHITE, Vector3(-0.36 + i * 0.24, -0.45, -0.3), Vector3(PI, 0, 0), 4, steel)
		7:  # бульдозер
			Models.box(root, Vector3(1.0, 0.8, 1.0), Color.WHITE, Vector3(0, -0.4, 0), Vector3.ZERO, yellow)
			Models.box(root, Vector3(0.2, 1.6, 0.2), Color.WHITE, Vector3(0.6, -1.4, -0.2), Vector3.ZERO, dark)
			Models.box(root, Vector3(0.2, 1.6, 0.2), Color.WHITE, Vector3(-0.6, -1.4, -0.2), Vector3.ZERO, dark)
			Models.box(root, Vector3(3.2, 1.3, 0.25), Color.WHITE, Vector3(0, -2.4, -0.4), Vector3(0.35, 0, 0), yellow)
			Models.box(root, Vector3(3.2, 0.12, 0.3), Color.WHITE, Vector3(0, -3.05, -0.55), Vector3.ZERO, steel)
		8:  # ящик динамита (в руке — связка шашек)
			var red := Models.mat(Color8(210, 40, 35), 0.6)
			for i in 3:
				Models.cyl(root, 0.17, 0.17, 1.2, Color.WHITE, Vector3(-0.2 + i * 0.2, -0.75, 0), Vector3.ZERO, 8, red)
			Models.box(root, Vector3(0.7, 0.15, 0.4), Color.WHITE, Vector3(0, -0.75, 0), Vector3.ZERO, dark)
			Models.cyl(root, 0.03, 0.03, 0.5, Color.WHITE, Vector3(0, -1.5, 0), Vector3.ZERO, 4, Models.mat(Color8(230, 220, 200)))
			Models.ball(root, 0.09, Color8(255, 200, 80), Vector3(0, -1.75, 0), 6, Models.glow_mat(Color8(255, 200, 80), 5.0))
		9:  # горный лазер
			var body := Models.mat(Color8(230, 235, 240), 0.35, 0.3)
			Models.box(root, Vector3(0.5, 1.4, 0.6), Color.WHITE, Vector3(0, -0.6, 0.1), Vector3.ZERO, body)
			Models.cyl(root, 0.14, 0.2, 1.3, Color.WHITE, Vector3(0, -1.7, 0.1), Vector3.ZERO, 8, dark)
			Models.cyl(root, 0.16, 0.16, 0.12, Color.WHITE, Vector3(0, -2.38, 0.1), Vector3.ZERO, 8, Models.glow_mat(Color8(90, 230, 255), 4.0))
			Models.box(root, Vector3(0.52, 0.5, 0.15), Color.WHITE, Vector3(0, -0.5, -0.25), Vector3.ZERO, Models.glow_mat(Color8(90, 230, 255), 2.0))
		10:  # грави-пушка
			var orange := Models.mat(Color8(240, 120, 30), 0.5, 0.2)
			Models.box(root, Vector3(0.7, 1.6, 0.8), Color.WHITE, Vector3(0, -0.7, 0.1), Vector3.ZERO, dark)
			Models.box(root, Vector3(0.75, 0.6, 0.85), Color.WHITE, Vector3(0, -0.4, 0.1), Vector3.ZERO, orange)
			for a in [0.0, 2.1, 4.2]:
				Models.box(root, Vector3(0.12, 1.1, 0.12), Color.WHITE, Vector3(cos(a) * 0.35, -1.9, 0.1 + sin(a) * 0.35), Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3), orange)
			Models.ball(root, 0.22, Color.WHITE, Vector3(0, -1.9, 0.1), 8, Models.glow_mat(Color8(255, 170, 60), 4.0))
		11:  # карманная чёрная дыра
			Models.ball(root, 0.55, Color.BLACK, Vector3(0, -0.9, -0.2), 12, Models.mat(Color(0.02, 0.0, 0.04), 0.1, 0.0))
			Models.torus(root, 0.7, 0.85, Color8(170, 80, 255), Vector3(0, -0.9, -0.2), Vector3(0.6, 0, 0.3), Models.glow_mat(Color8(170, 80, 255), 4.0, 0.9))
			var l := OmniLight3D.new()
			l.light_color = Color8(170, 80, 255)
			l.light_energy = 1.5
			l.omni_range = 5.0
			l.position = Vector3(0, -0.9, -0.2)
			root.add_child(l)
	return root

## Модель камнеискателя (в левой руке)
static func detector(tier: int) -> Node3D:
	var root := Node3D.new()
	var dark := Models.mat(Color8(50, 52, 58), 0.6, 0.4)
	var col: Color = [Color8(150, 150, 150), Color8(80, 170, 255), Color8(90, 230, 140), Color8(255, 90, 90)][clampi(tier, 1, 4) - 1]
	Models.cyl(root, 0.06, 0.06, 2.6, Color.WHITE, Vector3(0, -1.2, -0.3), Vector3(0.35, 0, 0), 6, dark)
	Models.cyl(root, 0.55, 0.55, 0.08, Color.WHITE, Vector3(0, -2.4, -0.75), Vector3(0.35, 0, 0), 12, Models.mat(col, 0.4, 0.3))
	Models.box(root, Vector3(0.35, 0.25, 0.4), Color.WHITE, Vector3(0, -0.3, -0.05), Vector3.ZERO, Models.glow_mat(col, 1.5))
	return root
