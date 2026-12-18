extends RefCounted
class_name Models
## Процедурные низкополигональные модели из примитивов.

static var _mats := {}
static var _meshes := {}
## Текстуры на предметах (можно выключить для слабых ПК — тогда только цвет)
static var textured := true

## Какой «материал» у цвета: дерево, металл, камень или краска — угадываем, если не сказали явно
static func guess_kind(color: Color, rough: float, metal: float) -> String:
	if metal >= 0.5:
		return "metal"
	if rough >= 0.75 and color.h > 0.03 and color.h < 0.13 and color.s > 0.3 and color.s < 0.8 and color.v < 0.72:
		return "wood"
	if rough >= 0.93 and color.s < 0.22:
		return "stone"
	return "paint"

const KIND_SCALE := {"wood": 0.5, "wood_h": 0.5, "metal": 0.45, "paint": 0.22, "fabric": 0.45, "stone": 0.35, "rubber": 0.8}
const KIND_NORMAL := {"wood": 0.6, "wood_h": 0.6, "metal": 0.25, "paint": 0.2, "fabric": 0.8, "stone": 1.0, "rubber": 0.4}

static func mat(color: Color, rough := 0.85, metal := 0.0, emission := 0.0, transparent := false, kind := "auto") -> StandardMaterial3D:
	if kind == "auto":
		kind = "" if (emission > 0.0 or transparent) else guess_kind(color, rough, metal)
	if not textured:
		kind = ""
	var key := "%s|%.2f|%.2f|%.2f|%s|%s" % [color.to_html(), rough, metal, emission, transparent, kind]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if metal > 0.4:
		m.metallic_specular = 0.6
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if kind != "":
		m.albedo_texture = Textures.albedo(kind)
		m.normal_enabled = true
		m.normal_texture = Textures.normal(kind)
		m.normal_scale = KIND_NORMAL.get(kind, 0.3)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * float(KIND_SCALE.get(kind, 0.3))
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if kind == "metal":
			m.roughness_texture = Textures.albedo("metal")
			m.roughness = clampf(rough + 0.15, 0.2, 1.0)
	_mats[key] = m
	return m

static func wood(color: Color, horizontal := false) -> StandardMaterial3D:
	return mat(color, 0.8, 0.0, 0.0, false, "wood_h" if horizontal else "wood")

static func metal_mat(color: Color, rough := 0.35) -> StandardMaterial3D:
	return mat(color, rough, 0.85, 0.0, false, "metal")

static func fabric(color: Color) -> StandardMaterial3D:
	return mat(color, 0.95, 0.0, 0.0, false, "fabric")

static func paint(color: Color, rough := 0.5, metal := 0.15) -> StandardMaterial3D:
	return mat(color, rough, metal, 0.0, false, "paint")

static func rubber(color := Color8(35, 35, 38)) -> StandardMaterial3D:
	return mat(color, 0.9, 0.0, 0.0, false, "rubber")

static func glow_mat(color: Color, energy := 2.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _mi(mesh: Mesh, material: Material, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	if parent:
		parent.add_child(mi)
	return mi

static func box(parent: Node3D, size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, material: Material = null, bevel := -1.0) -> MeshInstance3D:
	var r := bevel
	if r < 0.0:
		var mn := minf(size.x, minf(size.y, size.z))
		r = clampf(mn * 0.22, 0.0, 0.3)
	var m: Mesh
	if r < 0.008:
		var bm := BoxMesh.new()
		bm.size = size
		m = bm
	else:
		m = rounded_box_mesh(size, r)
	return _mi(m, material if material else mat(color), parent, pos, rot)

## Коробка со скруглёнными рёбрами (плоские грани + мягкие фаски, гладкие нормали)
static func rounded_box_mesh(size: Vector3, radius: float) -> ArrayMesh:
	var key := "rb|%.3f|%.3f|%.3f|%.3f" % [size.x, size.y, size.z, radius]
	if _meshes.has(key):
		return _meshes[key]
	var h := size * 0.5
	var r := minf(radius, minf(h.x, minf(h.y, h.z)) * 0.98)
	var inner := h - Vector3.ONE * r
	var K := 3
	var coords := []
	for a in 3:
		var c := []
		for i in K + 1:
			c.append(-h[a] + r * float(i) / K)
		for i in K + 1:
			c.append(inner[a] + r * float(i) / K)
		coords.append(c)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		var ua := (axis + 1) % 3
		var va := (axis + 2) % 3
		for sgn in [-1.0, 1.0]:
			var fn := Vector3.ZERO
			fn[axis] = sgn
			var cu: Array = coords[ua]
			var cv: Array = coords[va]
			var grid := []
			for iu in cu.size():
				var row := []
				for iv in cv.size():
					var p := Vector3.ZERO
					p[axis] = sgn * h[axis]
					p[ua] = cu[iu]
					p[va] = cv[iv]
					var q := p.clamp(-inner, inner)
					var n := (p - q).normalized()
					row.append([q + n * r, n, Vector2(cu[iu] / size[ua] + 0.5, cv[iv] / size[va] + 0.5)])
				grid.append(row)
			for iu in cu.size() - 1:
				for iv in cv.size() - 1:
					var a: Array = grid[iu][iv]
					var b: Array = grid[iu + 1][iv]
					var c: Array = grid[iu + 1][iv + 1]
					var d: Array = grid[iu][iv + 1]
					_quad(st, a, b, c, d, fn)
	st.generate_tangents()
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh

static func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array, fn: Vector3) -> void:
	var flip: bool = ((b[0] - a[0]).cross(c[0] - a[0])).dot(fn) > 0.0
	for v in ([a, c, b, a, d, c] if flip else [a, b, c, a, c, d]):
		st.set_normal(v[1])
		st.set_uv(v[2])
		st.add_vertex(v[0])

static func cyl(parent: Node3D, r_top: float, r_bottom: float, height: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, segments := 8, material: Material = null, bevel := true) -> MeshInstance3D:
	var m: Mesh
	if segments <= 4:
		var cm := CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bottom
		cm.height = height
		cm.radial_segments = segments
		cm.rings = 1
		m = cm
	else:
		m = lathe_cyl(r_top, r_bottom, height, maxi(segments * 2, 16), bevel)
	return _mi(m, material if material else mat(color), parent, pos, rot)

## Цилиндр/конус с мягкой фаской на торцах (вращение профиля)
static func lathe_cyl(r_top: float, r_bot: float, height: float, segs: int, bevel := true) -> ArrayMesh:
	var key := "lc|%.3f|%.3f|%.3f|%d|%s" % [r_top, r_bot, height, segs, bevel]
	if _meshes.has(key):
		return _meshes[key]
	var hh := height * 0.5
	var rmax := maxf(r_top, r_bot)
	var bv := minf(minf(rmax * 0.22, hh * 0.45), 0.18) if bevel else 0.0
	var side := Vector2(height, r_bot - r_top).normalized()  # нормаль боковины в профиле (x — наружу, y — вверх)
	var side_ang := atan2(side.y, side.x)
	var prof := []  # [Vector2 (радиус, высота), Vector2 нормаль]
	if r_bot > 0.001:
		prof.append([Vector2(0, -hh), Vector2(0, -1)])
		var cb := Vector2(maxf(r_bot - bv, 0.0), -hh + bv)
		for i in 4:
			var ang := lerpf(-PI / 2, side_ang, float(i) / 3.0)
			var n := Vector2(cos(ang), sin(ang))
			prof.append([cb + n * bv, n])
	else:
		prof.append([Vector2(0, -hh), Vector2(side.x, side.y)])
	if r_top > 0.001:
		var ct := Vector2(maxf(r_top - bv, 0.0), hh - bv)
		for i in 4:
			var ang := lerpf(side_ang, PI / 2, float(i) / 3.0)
			var n := Vector2(cos(ang), sin(ang))
			prof.append([ct + n * bv, n])
		prof.append([Vector2(0, hh), Vector2(0, 1)])
	else:
		prof.append([Vector2(0, hh), Vector2(side.x, side.y)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in segs:
		var a0 := TAU * j / segs
		var a1 := TAU * (j + 1) / segs
		for i in prof.size() - 1:
			var p0: Array = prof[i]
			var p1: Array = prof[i + 1]
			var v := [_lv(p0, a0), _lv(p0, a1), _lv(p1, a1), _lv(p1, a0)]
			for tri in [[0, 1, 2], [0, 2, 3]]:
				var A: Array = v[tri[0]]
				var B: Array = v[tri[1]]
				var C: Array = v[tri[2]]
				var cr: Vector3 = (B[0] - A[0]).cross(C[0] - A[0])
				if cr.length_squared() < 1e-12:
					continue
				var nn: Vector3 = A[1] + B[1] + C[1]
				var order := [A, B, C] if cr.dot(nn) < 0.0 else [A, C, B]
				for q in order:
					st.set_normal(q[1])
					st.set_uv(q[2])
					st.add_vertex(q[0])
	st.generate_tangents()
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh

static func _lv(p: Array, ang: float) -> Array:
	var pos: Vector2 = p[0]
	var n: Vector2 = p[1]
	return [Vector3(pos.x * cos(ang), pos.y, pos.x * sin(ang)), Vector3(n.x * cos(ang), n.y, n.x * sin(ang)).normalized(), Vector2(ang / TAU, pos.y)]

## Цилиндр от точки a до точки b (радиусы на концах ra, rb)
static func beam(parent: Node3D, a: Vector3, b: Vector3, ra: float, rb: float, material: Material, segments := 8) -> MeshInstance3D:
	var d := b - a
	var mi := cyl(parent, rb, ra, d.length(), Color.WHITE, (a + b) * 0.5, Vector3.ZERO, segments, material, false)
	var y := d.normalized()
	var helper := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := helper.cross(y).normalized()
	var z := x.cross(y).normalized()
	mi.basis = Basis(x, y, z)
	return mi

static func ball(parent: Node3D, radius: float, color: Color, pos := Vector3.ZERO, segments := 8, material: Material = null) -> MeshInstance3D:
	var key := "sp|%.3f|%d" % [radius, segments]
	var m: SphereMesh = _meshes.get(key)
	if m == null:
		m = SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = maxi(segments * 2, 16)
		m.rings = maxi(segments, 8)
		_meshes[key] = m
	return _mi(m, material if material else mat(color), parent, pos)

static func prism(parent: Node3D, size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, material: Material = null) -> MeshInstance3D:
	var m := PrismMesh.new()
	m.size = size
	return _mi(m, material if material else mat(color), parent, pos, rot)

static func torus(parent: Node3D, inner: float, outer: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, material: Material = null) -> MeshInstance3D:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 6
	return _mi(m, material if material else mat(color), parent, pos, rot)

## «Камень»: неровная сфера с шумом, гранёная (плоские грани), но не кубик
static func rock_mesh(radius: float, seed: int) -> ArrayMesh:
	var key := "rock|%.3f|%d" % [radius, seed]
	if _meshes.has(key):
		return _meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var nz := FastNoiseLite.new()
	nz.seed = seed
	nz.frequency = 1.1
	nz.fractal_octaves = 3
	var squash := Vector3(rng.randf_range(0.9, 1.15), rng.randf_range(0.6, 0.85), rng.randf_range(0.85, 1.1))
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 7
	var arrays := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in verts.size():
		var v := verts[i]
		var d := 1.0 + nz.get_noise_3dv(v * 1.0) * 0.32
		# срезы — как у колотого камня
		if v.y > 0.55:
			d *= lerpf(1.0, 0.82, (v.y - 0.55) / 0.45)
		verts[i] = v * d * squash * radius
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in idxs.size():
		st.add_vertex(verts[idxs[n]])
	st.generate_normals()  # без индексов = плоские грани
	# чистим нормали: у вырожденных треугольников на полюсах они нулевые (на Vulkan → NaN → чёрные точки)
	var tmp := st.commit_to_arrays()
	var nv: PackedVector3Array = tmp[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = tmp[Mesh.ARRAY_NORMAL]
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vi in range(0, nv.size(), 3):
		var a0 := nv[vi]
		var a1 := nv[vi + 1]
		var a2 := nv[vi + 2]
		if (a1 - a0).cross(a2 - a0).length_squared() < 1e-12:
			continue  # вырожденный треугольник — выбрасываем
		for q in 3:
			var n := nn[vi + q]
			if not n.is_finite() or n.length_squared() < 1e-8:
				n = nv[vi + q].normalized() if nv[vi + q].length_squared() > 1e-8 else Vector3.UP
			st.set_normal(n.normalized())
			st.add_vertex(nv[vi + q])
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh

static func rock(parent: Node3D, radius: float, color: Color, pos := Vector3.ZERO, seed := 1) -> MeshInstance3D:
	return _mi(rock_mesh(radius, seed), mat(color, 0.95, 0.0, 0.0, false, "stone"), parent, pos, Vector3(seed * 0.7, seed * 1.3, seed * 0.4))

## Кристалл: шестигранная призма с острой верхушкой
static func crystal(parent: Node3D, radius: float, height: float, color: Color, glow: bool, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
	var m := mat(color, 0.15, 0.1, 0.9 if glow else 0.0)
	cyl(root, radius, radius * 0.9, height, color, Vector3(0, height * 0.5, 0), Vector3.ZERO, 6, m)
	cyl(root, 0.0, radius, height * 0.45, color, Vector3(0, height + height * 0.225, 0), Vector3.ZERO, 6, m)
	return root

static var _plain := {}
## Простой материал камня без текстур и карт нормалей (для мелких физических камней)
static func plain_rock(color: Color) -> StandardMaterial3D:
	var c := Color(snappedf(color.r, 0.04), snappedf(color.g, 0.04), snappedf(color.b, 0.04))
	var key := c.to_html()
	if _plain.has(key):
		return _plain[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	_plain[key] = m
	return m

static var _puff: ImageTexture
## Мягкое круглое облачко для частиц (дым, пыль, искры) — вместо квадратиков
static func soft_puff() -> ImageTexture:
	if _puff:
		return _puff
	var S := 64
	var img := Image.create(S, S, true, Image.FORMAT_RGBA8)
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 0.08
	for y in S:
		for x in S:
			var d := Vector2(x + 0.5 - S * 0.5, y + 0.5 - S * 0.5).length() / (S * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a *= 0.8 + 0.2 * nz.get_noise_2d(x, y)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	_puff = ImageTexture.create_from_image(img)
	return _puff

static func label(parent: Node3D, text: String, pos: Vector3, size := 64, color := Color.WHITE, outline := 12) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	# шрифт растеризуем вдвое крупнее и уменьшаем — надписи чёткие и вблизи, и издалека
	l.font_size = size * 2
	l.pixel_size = 0.005
	l.outline_size = outline * 2
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.75)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font = UiTheme.font_bold()
	if parent:
		parent.add_child(l)
	return l
