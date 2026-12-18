extends RefCounted
class_name Models
## Процедурные низкополигональные модели из примитивов.

static var _mats := {}

static func mat(color: Color, rough := 0.85, metal := 0.0, emission := 0.0, transparent := false) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f|%s" % [color.to_html(), rough, metal, emission, transparent]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m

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

static func box(parent: Node3D, size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, material: Material = null) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _mi(m, material if material else mat(color), parent, pos, rot)

static func cyl(parent: Node3D, r_top: float, r_bottom: float, height: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, segments := 8, material: Material = null) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bottom
	m.height = height
	m.radial_segments = segments
	m.rings = 1
	return _mi(m, material if material else mat(color), parent, pos, rot)

static func ball(parent: Node3D, radius: float, color: Color, pos := Vector3.ZERO, segments := 8, material: Material = null) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = segments
	m.rings = maxi(segments / 2, 3)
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

## Низкополигональный «камень» (неровная сфера)
static func rock_mesh(radius: float, seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 6
	sm.rings = 4
	var arrays := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var jitter := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 100.0).round())
		if not jitter.has(key):
			jitter[key] = 0.75 + rng.randf() * 0.45
		verts[i] *= jitter[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in idxs.size():
		st.add_vertex(verts[idxs[n]])
	st.generate_normals()  # без индексов = плоские грани
	return st.commit()

static func rock(parent: Node3D, radius: float, color: Color, pos := Vector3.ZERO, seed := 1) -> MeshInstance3D:
	return _mi(rock_mesh(radius, seed), mat(color, 0.95), parent, pos, Vector3(seed * 0.7, seed * 1.3, seed * 0.4))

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

static func label(parent: Node3D, text: String, pos: Vector3, size := 64, color := Color.WHITE, outline := 12) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = size
	l.outline_size = outline
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.75)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.01
	l.font = UiTheme.font_bold()
	if parent:
		parent.add_child(l)
	return l
