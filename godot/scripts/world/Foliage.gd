extends RefCounted
class_name Foliage
## Процедурная растительность: текстуры листвы/хвои (рисуются листиками-штампами),
## меши деревьев, кустов, папоротников, пней и коряг. Всё оригинальное, ничего не скачивается.

static var _tex := {}
static var _mats := {}

const AUTUMN := [Color8(232, 122, 38), Color8(240, 172, 46), Color8(206, 72, 36), Color8(178, 104, 44), Color8(222, 196, 70), Color8(160, 150, 52), Color8(246, 140, 60)]
const SUMMER := [Color8(96, 148, 52), Color8(120, 166, 60), Color8(74, 126, 46), Color8(140, 176, 70), Color8(108, 140, 48)]
const SUMMER_DARK := [Color8(58, 104, 40), Color8(76, 122, 44), Color8(48, 90, 36), Color8(92, 132, 50), Color8(66, 112, 34)]
const FLOOR := [Color8(92, 112, 48), Color8(120, 104, 62), Color8(104, 84, 54), Color8(80, 96, 44), Color8(132, 118, 70)]

# ---------------------------------------------------------------- текстуры
static func texture(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var path := "user://cache/foliage_%s_v4.png" % kind
	var img: Image = null
	if FileAccess.file_exists(path):
		img = Image.load_from_file(path)
	if img == null or img.is_empty():
		img = _draw(kind)
		DirAccess.make_dir_recursive_absolute("user://cache")
		img.save_png(path)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t

## Листик-штамп: миндалевидная форма с прожилкой, светлее к одному краю
static func _leaf_stamp(length: int, width: int, angle: float, col: Color, rng: RandomNumberGenerator) -> Image:
	var S := int(ceil(maxf(length, width) * 1.1)) + 2
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var c := Vector2(S, S) * 0.5
	var ca := cos(angle)
	var sa := sin(angle)
	var hl := length * 0.5
	var hw := width * 0.5
	var shade := rng.randf_range(-0.12, 0.08)
	for y in S:
		for x in S:
			var d := Vector2(x + 0.5, y + 0.5) - c
			var u := d.x * ca + d.y * sa       # вдоль листа
			var v := -d.x * sa + d.y * ca      # поперёк
			var t := u / hl
			if absf(t) >= 1.0:
				continue
			var half := hw * pow(1.0 - t * t, 0.75) * (1.0 - 0.25 * maxf(t, 0.0))
			if absf(v) > half:
				continue
			var edge := absf(v) / maxf(half, 0.001)
			var k := 1.0 + shade + (v / hw) * 0.12 - edge * edge * 0.18
			if absf(v) < 0.7 and t > -0.95:
				k -= 0.16  # прожилка
			var pc := Color(col.r * k, col.g * k, col.b * k, 1.0)
			img.set_pixel(x, y, pc)
	return img

static func _draw(kind: String) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"autumn", "summer", "summer_dark":
			return _leaf_atlas({"autumn": AUTUMN, "summer": SUMMER, "summer_dark": SUMMER_DARK}[kind], rng)
		"needles":
			return _needle_atlas(rng, false)
		"fern":
			return _needle_atlas(rng, true)
		"litter":
			return _litter(rng)
	return Image.create(4, 4, false, Image.FORMAT_RGBA8)

## Атлас 2×2: в каждой клетке — пышный пучок листьев с прозрачным фоном
static func _leaf_atlas(pal: Array, rng: RandomNumberGenerator) -> Image:
	var S := 512
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var stamps := []
	for i in 48:
		var col: Color = pal[rng.randi() % pal.size()]
		col = col.lerp(pal[rng.randi() % pal.size()], rng.randf() * 0.4)
		stamps.append(_leaf_stamp(rng.randi_range(22, 34), rng.randi_range(11, 16), rng.randf() * TAU, col, rng))
	var twig := Color8(92, 64, 40)
	for cell in 4:
		var ox := (cell % 2) * 256
		var oy := (cell / 2) * 256
		# веточки
		for b in 5:
			var a0 := Vector2(128, 250)
			var a1 := Vector2(rng.randf_range(30, 226), rng.randf_range(30, 160))
			for s in 60:
				var p := a0.lerp(a1, s / 60.0)
				for dy in 2:
					for dx in 2:
						var px := ox + int(p.x) + dx
						var py := oy + int(p.y) + dy
						if px < ox + 256 and py < oy + 256:
							img.set_pixel(px, py, twig)
		# листья: гуще в центре, по краям реже — мягкий силуэт
		for i in 150:
			var r := 112.0 * sqrt(rng.randf()) * (0.75 + 0.25 * rng.randf())
			var a := rng.randf() * TAU
			var p := Vector2(128 + cos(a) * r, 120 + sin(a) * r * 0.9)
			var st: Image = stamps[rng.randi() % stamps.size()]
			var dst := Vector2i(ox + int(p.x) - st.get_width() / 2, oy + int(p.y) - st.get_height() / 2)
			dst.x = clampi(dst.x, ox, ox + 256 - st.get_width())
			dst.y = clampi(dst.y, oy, oy + 256 - st.get_height())
			img.blend_rect(st, Rect2i(Vector2i.ZERO, st.get_size()), dst)
	return img

## Атлас 2×2: хвойные лапы (или листья папоротника) — стебель с иголками/пёрышками по бокам
static func _needle_atlas(rng: RandomNumberGenerator, fern: bool) -> Image:
	var S := 512
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var base := Color8(52, 92, 48) if not fern else Color8(92, 140, 50)
	var tip := Color8(96, 140, 70) if not fern else Color8(150, 182, 70)
	for cell in 4:
		var ox := (cell % 2) * 256
		var oy := (cell / 2) * 256
		var stem := Color8(80, 62, 40) if not fern else Color8(90, 120, 46)
		# стебель вдоль X: от 8 до 248
		for x in range(8, 248):
			var yy := 128.0 + sin(x * 0.02 + cell) * 4.0
			for w in 3:
				img.set_pixel(ox + x, oy + int(yy) - 1 + w, stem)
		var step := 2 if not fern else 9
		for x in range(14, 244, step):
			var tt := float(x - 8) / 240.0
			var len := (1.0 - tt * 0.55) * (60.0 if not fern else 70.0) * rng.randf_range(0.8, 1.05)
			if fern:
				len *= sin(clampf(tt, 0.05, 1.0) * PI) * 0.9 + 0.2
			for side in [-1.0, 1.0]:
				var ang: float = (0.85 if not fern else 1.15) * side + rng.randf_range(-0.12, 0.12)
				var dir := Vector2(cos(ang) * 0.6 + 0.4, sin(ang))
				dir = dir.normalized()
				var p0 := Vector2(x, 128.0 + sin(x * 0.02 + cell) * 4.0)
				var steps := int(len)
				for s in steps:
					var f := float(s) / steps
					var p := p0 + dir * s
					var px := ox + int(p.x)
					var py := oy + int(p.y)
					if px < ox or px >= ox + 256 or py < oy or py >= oy + 256:
						break
					var c := base.lerp(tip, f * 0.8 + rng.randf() * 0.15)
					var wdt := 2 if not fern else int(lerpf(4.0, 1.0, f))
					for k in wdt:
						var qy := py + k
						if qy < oy + 256:
							img.set_pixel(px, qy, c)
	return img

## Опавшая листва на земле: бесшовная непрозрачная текстура
static func _litter(rng: RandomNumberGenerator) -> Image:
	var S := 512
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color8(84, 70, 46))
	var stamps := []
	var pal := FLOOR
	for i in 40:
		var col: Color = pal[rng.randi() % pal.size()]
		col = col.darkened(rng.randf_range(0.0, 0.35))
		stamps.append(_leaf_stamp(rng.randi_range(18, 30), rng.randi_range(9, 14), rng.randf() * TAU, col, rng))
	for i in 1500:
		var st: Image = stamps[rng.randi() % stamps.size()]
		var p := Vector2i(rng.randi() % S, rng.randi() % S)
		for ox in [0, -S]:
			for oy in [0, -S]:
				var q := p + Vector2i(ox, oy)
				if q.x + st.get_width() > 0 and q.y + st.get_height() > 0:
					img.blend_rect(st, Rect2i(Vector2i.ZERO, st.get_size()), q)
	return img

# ---------------------------------------------------------------- материалы
static func leaf_material(kind: String, wind := 0.12) -> ShaderMaterial:
	var key := "%s|%.2f" % [kind, wind]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("leaf_tex", texture(kind))
	m.set_shader_parameter("wind_strength", wind)
	if kind == "needles":
		m.set_shader_parameter("translucency", Vector3(0.18, 0.26, 0.12))
		m.set_shader_parameter("alpha_cut", 0.2)
	_mats[key] = m
	return m

static func bark_material() -> StandardMaterial3D:
	if _mats.has("bark"):
		return _mats["bark"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color8(120, 96, 76)
	m.albedo_texture = Textures.albedo("bark")
	m.normal_enabled = true
	m.normal_texture = Textures.normal("bark")
	m.normal_scale = 1.2
	m.roughness = 0.92
	m.uv1_scale = Vector3(1.0, 0.6, 1.0)
	m.vertex_color_use_as_albedo = true
	_mats["bark"] = m
	return m

# ---------------------------------------------------------------- геометрия
## Труба вдоль ломаной (ствол, ветка)
static func _tube(st: SurfaceTool, pts: Array, radii: Array, segs: int, col := Color.WHITE) -> void:
	var rings := []
	var vlen := 0.0
	for i in pts.size():
		var p: Vector3 = pts[i]
		var t: Vector3
		if i == 0:
			t = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			t = (pts[i] - pts[i - 1]).normalized()
		else:
			t = (pts[i + 1] - pts[i - 1]).normalized()
		if i > 0:
			vlen += (pts[i] - pts[i - 1]).length()
		var ref := Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT
		var n := ref.cross(t).normalized()
		var b := t.cross(n).normalized()
		var ring := []
		for s in segs + 1:
			var a := TAU * s / segs
			var d := n * cos(a) + b * sin(a)
			ring.append([p + d * float(radii[i]), d, Vector2(float(s) / segs * 2.0, vlen * 0.35)])
		rings.append(ring)
	for i in rings.size() - 1:
		for s in segs:
			var a: Array = rings[i][s]
			var b2: Array = rings[i][s + 1]
			var c: Array = rings[i + 1][s + 1]
			var d: Array = rings[i + 1][s]
			for tri in [[a, b2, c], [a, c, d]]:
				var cr: Vector3 = (tri[1][0] - tri[0][0]).cross(tri[2][0] - tri[0][0])
				var nn: Vector3 = tri[0][1] + tri[1][1] + tri[2][1]
				var order: Array = tri if cr.dot(nn) < 0.0 else [tri[0], tri[2], tri[1]]
				for q in order:
					st.set_color(col)
					st.set_normal(q[1])
					st.set_uv(q[2])
					st.add_vertex(q[0])

## Карточка листвы: прямоугольник с куском атласа; нормали — от центра кроны (мягкий объём)
static func _card(st: SurfaceTool, center: Vector3, right: Vector3, up: Vector3, w: float, h: float, cell: int, crown_c: Vector3, col := Color.WHITE, base_mid := false) -> void:
	var u0 := (cell % 2) * 0.5
	var v0 := (cell / 2) * 0.5
	var r := right.normalized() * w * 0.5
	var uu := up.normalized() * h * 0.5
	var corners := [center - r - uu, center + r - uu, center + r + uu, center - r + uu]
	if base_mid:
		# лапа/вайя: основание у ствола, кончик наружу (ось U атласа = вдоль ветки)
		corners = [center - uu, center + right - uu, center + right + uu, center + uu]
	var uvs := [Vector2(u0 + 0.005, v0 + 0.495), Vector2(u0 + 0.495, v0 + 0.495), Vector2(u0 + 0.495, v0 + 0.005), Vector2(u0 + 0.005, v0 + 0.005)]
	for idx in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[idx]
		var n := (p - crown_c).normalized()
		n = (n + Vector3.UP * 0.35).normalized()
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uvs[idx])
		st.add_vertex(p)

static func _rand_dir(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()

## Лиственное дерево: изогнутый ствол, ветки, пучки листвы на концах веток
static func deciduous_mesh(seed: int, leaf_kind := "summer") -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var H := rng.randf_range(7.0, 9.5)
	var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
	var trunk := []
	var tr := []
	for i in 6:
		var t := i / 5.0
		trunk.append(Vector3(0, t * H, 0) + lean * t * t + Vector3(sin(t * 5.0 + seed) * 0.15, 0, cos(t * 4.0 + seed) * 0.15))
		tr.append(lerpf(0.55, 0.14, t) * (1.25 if i == 0 else 1.0))
	_tube(bark, trunk, tr, 8)
	var crown_c := Vector3(lean.x, H * 0.82, lean.z)
	var clusters := []
	var nb := rng.randi_range(5, 7)
	for b in nb:
		var t := rng.randf_range(0.45, 0.85)
		var a := TAU * b / nb + rng.randf_range(-0.3, 0.3)
		var start := Vector3(0, t * H, 0) + lean * t * t
		var out := Vector3(cos(a), rng.randf_range(0.5, 0.9), sin(a)).normalized()
		var L := rng.randf_range(2.6, 4.0) * (1.15 - t * 0.4)
		var mid := start + out * L * 0.55 + Vector3(0, 0.3, 0)
		var end := start + out * L + Vector3(0, 0.6, 0)
		_tube(bark, [start, mid, end], [lerpf(0.5, 0.14, t) * 0.45, 0.09, 0.04], 5)
		clusters.append(end)
	for k in 4:
		clusters.append(crown_c + Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.2, 1.8), rng.randf_range(-1.6, 1.6)))
	for c in clusters:
		var cr := rng.randf_range(1.6, 2.4)
		for i in 15:
			var p: Vector3 = c + _rand_dir(rng) * cr * rng.randf_range(0.2, 0.85)
			var r := _rand_dir(rng)
			var u := r.cross(_rand_dir(rng)).normalized()
			var sz := rng.randf_range(2.0, 2.8)
			_card(leaves, p, r, u, sz, sz, rng.randi() % 4, crown_c)
	var mesh := bark.commit()
	leaves.commit(mesh)
	mesh.surface_set_material(0, bark_material())
	mesh.surface_set_material(1, leaf_material(leaf_kind))
	return mesh

## Ель: прямой ствол и ярусы свисающих лап (по две скрещённые карточки на лапу)
static func conifer_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lp := SurfaceTool.new()
	lp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var H := rng.randf_range(10.0, 14.0)
	_tube(bark, [Vector3.ZERO, Vector3(0, H * 0.5, 0), Vector3(0, H, 0)], [0.5, 0.3, 0.05], 7)
	var layers := 11
	for l in layers:
		var t := 0.18 + 0.8 * float(l) / (layers - 1)
		var y := t * H
		var R := (1.0 - t) * 3.6 + 0.5
		var n := int(lerpf(9.0, 5.0, t))
		var off := rng.randf() * TAU
		for i in n:
			var a := off + TAU * i / n + rng.randf_range(-0.15, 0.15)
			var dir := Vector3(cos(a), -0.28 - (1.0 - t) * 0.15, sin(a)).normalized()
			var base := Vector3(0, y, 0)
			var side := Vector3(-sin(a), 0, cos(a))
			var w := R * 0.55
			var crown_c := Vector3(0, y + 0.8, 0)
			_card(lp, base, dir * R, side, 1.0, w, rng.randi() % 4, crown_c, Color.WHITE, true)
			var up2 := dir.cross(side).normalized()
			_card(lp, base, dir * R * 0.9, up2, 1.0, w * 0.6, rng.randi() % 4, crown_c, Color.WHITE, true)
	# макушка
	for i in 3:
		var a := TAU * i / 3.0
		_card(lp, Vector3(0, H * 0.94, 0), Vector3(cos(a), 0.9, sin(a)).normalized() * 1.4, Vector3(-sin(a), 0, cos(a)), 1.0, 0.8, i, Vector3(0, H, 0), Color.WHITE, true)
	var mesh := bark.commit()
	lp.commit(mesh)
	mesh.surface_set_material(0, bark_material())
	mesh.surface_set_material(1, leaf_material("needles", 0.08))
	return mesh

## Куст: несколько пучков листвы у земли
static func bush_mesh(seed: int, leaf_kind := "summer") -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cc := Vector3(0, 0.6, 0)
	for k in 3:
		var c := Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.5, 1.0), rng.randf_range(-0.8, 0.8))
		for i in 9:
			var p := c + _rand_dir(rng) * rng.randf_range(0.1, 0.7)
			p.y = maxf(p.y, 0.45)
			var r := _rand_dir(rng)
			var u := r.cross(_rand_dir(rng)).normalized()
			var sz := rng.randf_range(1.3, 1.9)
			_card(st, p, r, u, sz, sz, rng.randi() % 4, cc)
	var mesh := st.commit()
	mesh.surface_set_material(0, leaf_material(leaf_kind, 0.06))
	return mesh

## Папоротник: розетка изогнутых вай
static func fern_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rng.randi_range(7, 10)
	for i in n:
		var a := TAU * i / n + rng.randf_range(-0.2, 0.2)
		var L := rng.randf_range(1.4, 2.0)
		var dir := Vector3(cos(a), rng.randf_range(0.35, 0.7), sin(a)).normalized()
		var side := Vector3(-sin(a), 0, cos(a))
		_card(st, Vector3(0, 0.05, 0), dir * L, side, 1.0, L * 0.55, rng.randi() % 4, Vector3(0, -0.5, 0), Color.WHITE, true)
	var mesh := st.commit()
	mesh.surface_set_material(0, leaf_material("fern", 0.1))
	return mesh

## Пень с корнями
static func stump_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := rng.randf_range(0.6, 1.1)
	_tube(st, [Vector3(0, -0.2, 0), Vector3(0, h * 0.5, 0), Vector3(0, h, 0)], [0.75, 0.6, 0.55], 9)
	# спил
	var top := Vector3(0, h, 0)
	for s in 9:
		var a0 := TAU * s / 9.0
		var a1 := TAU * (s + 1) / 9.0
		for p in [top, top + Vector3(cos(a1), 0, sin(a1)) * 0.55, top + Vector3(cos(a0), 0, sin(a0)) * 0.55]:
			st.set_color(Color(1.25, 1.05, 0.8))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x, p.z))
			st.add_vertex(p)
	for r in 4:
		var a := TAU * r / 4.0 + rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		_tube(st, [d * 0.4 + Vector3(0, 0.35, 0), d * 0.9 + Vector3(0, 0.05, 0), d * 1.4 + Vector3(0, -0.15, 0)], [0.28, 0.18, 0.08], 5)
	var mesh := st.commit()
	mesh.surface_set_material(0, bark_material())
	return mesh

## Поваленное бревно / коряга
static func log_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := rng.randf_range(4.0, 7.0)
	var pts := []
	var rad := []
	for i in 5:
		var t := i / 4.0
		pts.append(Vector3(-L * 0.5 + L * t, 0.4 + sin(t * 3.0 + seed) * 0.1, sin(t * 2.0 + seed) * 0.3))
		rad.append(lerpf(0.5, 0.36, t))
	_tube(st, pts, rad, 8)
	_tube(st, [pts[1], pts[1] + Vector3(0.3, 0.8, 0.4), pts[1] + Vector3(0.5, 1.3, 0.9)], [0.14, 0.08, 0.03], 5)
	var mesh := st.commit()
	mesh.surface_set_material(0, bark_material())
	return mesh
