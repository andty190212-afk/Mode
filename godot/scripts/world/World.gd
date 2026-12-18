extends Node3D
class_name World
## Окружение: небо, свет, туман, земля, деревья, переработчик, Зал славы, стройка новой горы.

var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ShaderMaterial
var sky: Sky
var grass: GrassField
var processor: Node3D
var processor_gears: Array[Node3D] = []
var processor_intake := Vector3.ZERO
var hall: Node3D
var hall_board: Label3D
var site_pile: Node3D
var ground_mat: ShaderMaterial
## Тропинки: [от, до, ширина] (рисует шейдер земли, на них нет травы)
var paths := [
	[Vector2(0, 62), Vector2(0, 300), 9.0],
	[Vector2(0, 150), Vector2(38, 150), 7.0],
	[Vector2(0, 160), Vector2(-56, 168), 7.0],
	[Vector2(0, 140), Vector2(62, 128), 7.0],
	[Vector2(0, 340), Vector2(0, 340), 150.0],
	[Vector2(0, 134.5), Vector2(0, 134.5), 21.0],
	[Vector2(-56, 168), Vector2(-56, 168), 22.0],
]
var t := 0.0

func build(biome: Dictionary) -> void:
	_build_environment()
	_build_ground()
	apply_biome(biome)
	_build_decor()
	grass = GrassField.new()
	grass.world = self
	add_child(grass)
	_build_processor()
	_build_hall()
	_build_site()
	_build_shop_stall()

# ----------------------------------------------------------------------
func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky = Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssil_enabled = false
	env.ssil_radius = 6.0
	env.ssil_intensity = 0.8
	env.fog_enabled = true
	env.fog_density = 0.0008
	env.fog_aerial_perspective = 0.45
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.0
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40.0), deg_to_rad(-38.0), 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.light_angular_distance = 0.8
	add_child(sun)

func _v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

func apply_biome(biome: Dictionary) -> void:
	sky_mat.set_shader_parameter("top_color", _v3(biome["sky_top"]))
	sky_mat.set_shader_parameter("horizon_color", _v3(biome["sky_horizon"]))
	sky_mat.set_shader_parameter("ground_color", _v3(Color(biome["ground"]).darkened(0.45)))
	env.fog_light_color = biome["fog"]
	sun.light_color = biome["sun"]
	var g: Color = biome["ground"]
	if ground_mat:
		ground_mat.set_shader_parameter("grass_color", _v3(g.darkened(0.08)))
		var cols: Dictionary = biome["colors"]
		var sub: Color = cols.get(biome.get("sub", "Ground"), Color8(112, 84, 60))
		ground_mat.set_shader_parameter("mountain_dirt", _v3(sub))
	if grass:
		grass.set_colors(g.darkened(0.55), g.darkened(0.02))

## Учесть размер текущей горы (осыпь у подножия)
func set_mountain(m: Mountain) -> void:
	if grass:
		grass.mountain = m
		grass.reset()
	if ground_mat:
		ground_mat.set_shader_parameter("mountain_center", Vector2(m.center.x, m.center.z))
		ground_mat.set_shader_parameter("mountain_r", m.R * 0.92)

## Качество графики: 0 — низкое, 1 — среднее, 2 — высокое
func apply_quality(q: int) -> void:
	env.ssao_enabled = q >= 1
	env.ssil_enabled = q >= 2
	env.glow_enabled = q >= 1
	if grass:
		grass.set_quality(q)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [140.0, 200.0, 260.0][clampi(q, 0, 2)]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096][clampi(q, 0, 2)], true)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(q, 0, 2)]

func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3000, 10, 3000)
	cs.shape = bs
	cs.position = Vector3(0, -5, 0)
	body.add_child(cs)
	add_child(body)
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	pm.subdivide_width = 0
	pm.subdivide_depth = 0
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://shaders/ground.gdshader")
	ground_mat.set_shader_parameter("noise_tex", VoxelTerrain.detail_noise_texture())
	var segs := PackedVector4Array()
	var widths := PackedFloat32Array()
	for p in paths:
		segs.append(Vector4(p[0].x, p[0].y, p[1].x, p[1].y))
		widths.append(p[2])
	ground_mat.set_shader_parameter("paths", segs)
	ground_mat.set_shader_parameter("path_w", widths)
	ground_mat.set_shader_parameter("path_count", paths.size())
	mi.material_override = ground_mat
	add_child(mi)

## Где не растёт трава: тропинки, площадки, постройки
func no_grass(p: Vector2) -> bool:
	for path in paths:
		var a: Vector2 = path[0]
		var b: Vector2 = path[1]
		var ab := b - a
		var t := 0.0 if ab.length_squared() < 0.01 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(a + ab * t) < path[2] * 0.5 + 0.8:
			return true
	if p.distance_to(Vector2(62, 128)) < 7.0:
		return true
	return false

func _excluded(p: Vector2) -> bool:
	var R: float = Config.mountain["max_radius"] + 14.0
	if p.length() < R:
		return true
	var keep := [Vector2(0, 135), Vector2(38, 150), Vector2(-56, 168), Vector2(0, 340), Vector2(62, 128)]
	var radii := [30.0, 22.0, 24.0, 90.0, 18.0]
	for i in keep.size():
		if p.distance_to(keep[i]) < radii[i]:
			return true
	# дорожки
	if absf(p.x) < 9.0 and p.y > 60.0 and p.y < 300.0:
		return true
	return false

func _build_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	# деревья (MultiMesh): ели из трёх ярусов и лиственные с пышной кроной
	var trunk_mm := _multimesh(_cyl_mesh(0.45, 0.75, 4.0, 7), _tint_mat(Color8(120, 88, 60), 0.9))
	var pine_a := _multimesh(_cone_mesh(3.6, 6.0, 8), _tint_mat(Color8(46, 98, 58), 0.85))
	var pine_b := _multimesh(_cone_mesh(2.8, 5.0, 8), _tint_mat(Color8(54, 112, 64), 0.85))
	var pine_c := _multimesh(_cone_mesh(1.9, 4.0, 8), _tint_mat(Color8(64, 126, 72), 0.85))
	var crown := _multimesh(_ico_mesh(3.0), _tint_mat(Color8(92, 146, 62), 0.85))
	var bush := _multimesh(_ico_mesh(1.4), _tint_mat(Color8(78, 128, 56), 0.9))
	var rock_mm := _multimesh(Models.rock_mesh(1.0, 9), _tint_mat(Color8(146, 142, 134), 0.95))
	var L := {"trunk": [], "pa": [], "pb": [], "pc": [], "crown": [], "bush": [], "rock": []}
	var C := {"trunk": [], "pa": [], "pb": [], "pc": [], "crown": [], "bush": [], "rock": []}
	var tries := 0
	var trees := 0
	while trees < 520 and tries < 8000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(125.0, 640.0)
		# рощицы: деревья чаще растут кучками
		var p := Vector2(cos(a) * r, sin(a) * r)
		if _excluded(p):
			continue
		trees += 1
		var s := rng.randf_range(0.8, 1.7)
		var tint := Color.from_hsv(rng.randf_range(-0.03, 0.04), rng.randf_range(0.0, 0.15), rng.randf_range(0.85, 1.12))
		var yaw := rng.randf() * TAU
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s)
		L["trunk"].append(Transform3D(basis, Vector3(p.x, 2.0 * s, p.y)))
		C["trunk"].append(Color(1, 1, 1))
		if rng.randf() < 0.58:
			L["pa"].append(Transform3D(basis, Vector3(p.x, 6.0 * s, p.y)))
			L["pb"].append(Transform3D(basis.rotated(Vector3.UP, 0.4), Vector3(p.x, 9.0 * s, p.y)))
			L["pc"].append(Transform3D(basis.rotated(Vector3.UP, 0.8), Vector3(p.x, 11.8 * s, p.y)))
			for k in ["pa", "pb", "pc"]:
				C[k].append(tint)
		else:
			for k in 3:
				var off := Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(-0.6, 1.4), rng.randf_range(-1.6, 1.6)) * s
				var cs := s * rng.randf_range(0.75, 1.1)
				L["crown"].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(cs, cs * 0.9, cs)), Vector3(p.x, 6.4 * s, p.y) + off))
				C["crown"].append(tint)
		# кусты у подножия
		if rng.randf() < 0.5:
			var bp := p + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
			var bs := rng.randf_range(0.7, 1.4)
			L["bush"].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(bs, bs * 0.75, bs)), Vector3(bp.x, 0.6 * bs, bp.y)))
			C["bush"].append(tint)
	tries = 0
	while L["rock"].size() < 190 and tries < 3000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(100.0, 520.0)
		var p := Vector2(cos(a) * r, sin(a) * r)
		if _excluded(p):
			continue
		var s := rng.randf_range(0.5, 3.4)
		L["rock"].append(Transform3D(Basis(Vector3(rng.randf(), 1, rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s)), Vector3(p.x, s * 0.25, p.y)))
		var v := rng.randf_range(0.82, 1.1)
		C["rock"].append(Color(v, v, v * rng.randf_range(0.95, 1.05)))
	_fill_mm(trunk_mm, L["trunk"], C["trunk"])
	_fill_mm(pine_a, L["pa"], C["pa"])
	_fill_mm(pine_b, L["pb"], C["pb"])
	_fill_mm(pine_c, L["pc"], C["pc"])
	_fill_mm(crown, L["crown"], C["crown"])
	_fill_mm(bush, L["bush"], C["bush"])
	_fill_mm(rock_mm, L["rock"], C["rock"])
	# дальние горы на горизонте (два слоя, растворяются в дымке)
	for layer in 2:
		var far_mm := _multimesh(_cone_mesh(1.0, 1.0, 7), _tint_mat(Color8(118, 138, 150) if layer == 0 else Color8(140, 160, 176), 1.0))
		var fars := []
		var fcols := []
		var n := 30 if layer == 0 else 26
		for i in n:
			var a := float(i) / n * TAU + rng.randf() * 0.12
			var r := rng.randf_range(820.0, 1000.0) if layer == 0 else rng.randf_range(1150.0, 1400.0)
			var w := rng.randf_range(110.0, 240.0) * (1.0 + layer * 0.5)
			var h := rng.randf_range(80.0, 210.0) * (1.0 + layer * 0.4)
			fars.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w)), Vector3(cos(a) * r, h * 0.5 - 6.0, sin(a) * r)))
			fcols.append(Color(1, 1, 1))
		_fill_mm(far_mm, fars, fcols)
		far_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# цветы
	var flower_cols := [Color8(255, 235, 120), Color8(255, 255, 255), Color8(230, 120, 200), Color8(140, 170, 255), Color8(255, 150, 90)]
	var flower_mm := _multimesh(_ico_mesh(0.22), _tint_mat(Color.WHITE, 0.6))
	var flowers := []
	var fc := []
	for i in 3200:
		var a := rng.randf() * TAU
		var r := rng.randf_range(Config.mountain["max_radius"] + 8.0, 360.0)
		var p := Vector2(cos(a) * r, sin(a) * r)
		if no_grass(p):
			continue
		flowers.append(Transform3D(Basis.IDENTITY, Vector3(p.x, rng.randf_range(0.55, 0.9), p.y)))
		fc.append(flower_cols[rng.randi() % flower_cols.size()])
	_fill_mm(flower_mm, flowers, fc)
	flower_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flower_mm.visibility_range_end = 160.0

func _tint_mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.vertex_color_use_as_albedo = true
	return m

func _multimesh(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	add_child(mmi)
	return mmi

func _fill_mm(mmi: MultiMeshInstance3D, xforms: Array, colors: Array = []) -> void:
	mmi.multimesh.instance_count = xforms.size()
	for i in xforms.size():
		mmi.multimesh.set_instance_transform(i, xforms[i])
		mmi.multimesh.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)

func _cyl_mesh(rt: float, rb: float, h: float, seg: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m

func _cone_mesh(r: float, h: float, seg: int) -> Mesh:
	return _flat(_cyl_mesh(0.0, r, h, seg))

func _ico_mesh(r: float) -> Mesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 7
	s.rings = 4
	return _flat(s)

## Плоские нормали — низкополигональный вид
func _flat(m: PrimitiveMesh) -> ArrayMesh:
	var arrays := m.get_mesh_arrays()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for n in ix.size():
		st.add_vertex(v[ix[n]])
	st.generate_normals()
	return st.commit()

func _solid_box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := Models.box(parent, size, Color.WHITE, pos, rot, material)
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)
	body.position = pos
	body.rotation = rot
	return mi

# ----------------------------------------------------------------------
# Переработчик
# ----------------------------------------------------------------------
func _build_processor() -> void:
	processor = Node3D.new()
	processor.name = "Processor"
	add_child(processor)
	var base: Vector3 = Config.mountain["processor_pos"]
	processor.position = base + Vector3(0, 0, 8)
	var wall := Models.wood(Color8(190, 124, 74), true)
	var beam_wood := Models.wood(Color8(120, 78, 46))
	var groove := Models.mat(Color8(95, 60, 36), 0.9, 0.0, 0.0, false, "")
	var stone := Models.mat(Color8(150, 146, 140), 0.95, 0.0, 0.0, false, "stone")
	var roof := Models.metal_mat(Color8(78, 88, 104), 0.5)
	var metal := Models.metal_mat(Color8(150, 158, 168), 0.35)
	var yellow := Models.paint(Color8(245, 190, 40), 0.5, 0.15)
	_solid_box(processor, Vector3(16, 9, 11), Vector3(0, 4.5, 3), wall)
	# каменный фундамент
	Models.box(processor, Vector3(16.8, 1.3, 11.8), Color.WHITE, Vector3(0, 0.55, 3), Vector3.ZERO, stone, 0.25)
	# швы между досками
	for k in 8:
		Models.box(processor, Vector3(16.06, 0.09, 11.06), Color.WHITE, Vector3(0, 1.9 + k * 0.9, 3), Vector3.ZERO, groove, 0.0)
	# угловые брёвна и балки
	for x in [-8.0, 8.0]:
		for z in [-2.5, 8.5]:
			Models.box(processor, Vector3(0.9, 9.2, 0.9), Color.WHITE, Vector3(x, 4.6, z), Vector3.ZERO, beam_wood, 0.2)
	Models.box(processor, Vector3(16.9, 0.7, 11.9), Color.WHITE, Vector3(0, 8.9, 3), Vector3.ZERO, beam_wood, 0.15)
	# крыша: металлический профлист с рёбрами
	_solid_box(processor, Vector3(17, 0.6, 12), Vector3(0, 9.5, 3), roof)
	Models.prism(processor, Vector3(17.6, 3.5, 12.6), Color.WHITE, Vector3(0, 11.55, 3), Vector3.ZERO, roof)
	var slope := atan2(3.5, 8.8)
	for k in 9:
		var z := -2.6 + k * 1.45
		for sd in [-1.0, 1.0]:
			Models.box(processor, Vector3(9.4, 0.16, 0.18), Color.WHITE, Vector3(sd * 4.4, 11.62, z), Vector3(0, 0, -sd * slope), roof, 0.05)
	Models.box(processor, Vector3(0.6, 0.35, 12.9), Color.WHITE, Vector3(0, 13.3, 3), Vector3.ZERO, roof, 0.12)
	# окна с тёплым светом и рамами
	for x in [-5.0, 5.0]:
		Models.box(processor, Vector3(2.6, 2.2, 0.2), Color.WHITE, Vector3(x, 5.5, -2.55), Vector3.ZERO, Models.glow_mat(Color8(255, 210, 140), 1.2))
		for fy in [4.3, 6.7]:
			Models.box(processor, Vector3(3.1, 0.3, 0.35), Color.WHITE, Vector3(x, fy, -2.6), Vector3.ZERO, beam_wood, 0.08)
		for fx in [-1.4, 1.4]:
			Models.box(processor, Vector3(0.3, 2.7, 0.35), Color.WHITE, Vector3(x + fx, 5.5, -2.6), Vector3.ZERO, beam_wood, 0.08)
		Models.box(processor, Vector3(0.12, 2.2, 0.3), Color.WHITE, Vector3(x, 5.5, -2.62), Vector3.ZERO, beam_wood, 0.03)
		Models.box(processor, Vector3(2.6, 0.12, 0.3), Color.WHITE, Vector3(x, 5.5, -2.62), Vector3.ZERO, beam_wood, 0.03)
	# дверь сбоку
	Models.box(processor, Vector3(0.3, 4.6, 2.6), Color.WHITE, Vector3(8.05, 2.9, 5.0), Vector3.ZERO, Models.wood(Color8(110, 70, 42)), 0.06)
	Models.ball(processor, 0.16, Color.WHITE, Vector3(8.3, 2.9, 4.1), 8, metal)
	# труба с дымом
	Models.cyl(processor, 1.0, 1.2, 9.0, Color.WHITE, Vector3(5.5, 14.0, 5.5), Vector3.ZERO, 8, Models.mat(Color8(160, 86, 64), 0.9, 0.0, 0.0, false, "stone"))
	Models.cyl(processor, 1.25, 1.25, 0.5, Color.WHITE, Vector3(5.5, 18.4, 5.5), Vector3.ZERO, 8, stone)
	var smoke := CPUParticles3D.new()
	smoke.amount = 26
	smoke.lifetime = 5.0
	smoke.direction = Vector3(0.2, 1, 0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 4.0
	smoke.gravity = Vector3(1.0, 0.6, 0)
	smoke.scale_amount_min = 1.6
	smoke.scale_amount_max = 3.2
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 1.6))
	smoke.scale_amount_curve = sc
	var sg := Gradient.new()
	sg.set_color(0, Color(0.9, 0.9, 0.9, 0.55))
	sg.set_color(1, Color(0.9, 0.9, 0.9, 0.0))
	smoke.color_ramp = sg
	var qm := QuadMesh.new()
	var smat := StandardMaterial3D.new()
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.vertex_color_use_as_albedo = true
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = smat
	smoke.mesh = qm
	smoke.position = Vector3(5.5, 19.0, 5.5)
	processor.add_child(smoke)
	# приёмная воронка спереди (к горе)
	var hopper := Node3D.new()
	hopper.position = Vector3(0, 0, -6.0)
	processor.add_child(hopper)
	Models.cyl(hopper, 4.2, 1.6, 3.5, Color.WHITE, Vector3(0, 5.2, 0), Vector3(0, PI / 4, 0), 4, metal)
	_solid_box(hopper, Vector3(3.0, 3.6, 3.0), Vector3(0, 1.8, 0), yellow)
	for x in [-2.6, 2.6]:
		Models.box(hopper, Vector3(0.4, 7.0, 0.4), Color.WHITE, Vector3(x, 3.5, 2.6), Vector3.ZERO, metal)
	# шестерёнки на фасаде
	for gp in [Vector3(-5.5, 2.4, -2.6), Vector3(5.5, 2.4, -2.6)]:
		var g := Node3D.new()
		g.position = gp
		processor.add_child(g)
		Models.cyl(g, 1.4, 1.4, 0.4, Color.WHITE, Vector3.ZERO, Vector3(PI / 2, 0, 0), 10, metal)
		for k in 8:
			var a := k * TAU / 8.0
			Models.box(g, Vector3(0.5, 0.5, 0.4), Color.WHITE, Vector3(cos(a) * 1.55, sin(a) * 1.55, 0), Vector3(0, 0, a), metal)
		processor_gears.append(g)
	# полоса «зоны сдачи» на земле
	var zone := Models.cyl(processor, 9.5, 9.5, 0.08, Color.WHITE, Vector3(0, 0.06, -8.5), Vector3.ZERO, 32, Models.glow_mat(Color8(255, 200, 70), 0.6, 0.25))
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Models.torus(processor, 9.0, 9.6, Color.WHITE, Vector3(0, 0.1, -8.5), Vector3.ZERO, Models.glow_mat(Color8(255, 200, 70), 1.5, 0.8))
	Models.label(processor, "ПЕРЕРАБОТЧИК", Vector3(0, 17.0, -3.0), 220, Color8(255, 220, 120), 30)
	Models.label(processor, "Подойди с камнями — они продадутся", Vector3(0, 14.6, -3.0), 110, Color(1, 1, 1, 0.9), 20)
	processor_intake = processor.position + Vector3(0, 0, -8.5)

func near_processor(p: Vector3) -> bool:
	var d := p - processor_intake
	d.y = 0
	return d.length() < 10.5

# ----------------------------------------------------------------------
# Зал славы
# ----------------------------------------------------------------------
func _build_hall() -> void:
	hall = Node3D.new()
	hall.name = "Hall"
	add_child(hall)
	hall.position = Config.pebble["hall_pos"]
	var marble := Models.mat(Color8(240, 234, 226), 0.45, 0.0, 0.0, false, "stone")
	var gold := Models.metal_mat(Color8(255, 200, 70), 0.25)
	var dais := Models.cyl(hall, 9.0, 10.0, 1.2, Color.WHITE, Vector3(0, 0.6, 0), Vector3.ZERO, 16, marble)
	var body := StaticBody3D.new()
	body.collision_layer = 8
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 9.5
	cyl.height = 1.2
	cs.shape = cyl
	body.add_child(cs)
	body.position = Vector3(0, 0.6, 0)
	hall.add_child(body)
	for k in 8:
		var a := k * TAU / 8.0
		var p := Vector3(cos(a) * 8.0, 0, sin(a) * 8.0)
		Models.cyl(hall, 0.55, 0.65, 8.0, Color.WHITE, p + Vector3(0, 5.2, 0), Vector3.ZERO, 8, marble)
		Models.box(hall, Vector3(1.6, 0.5, 1.6), Color.WHITE, p + Vector3(0, 9.4, 0), Vector3.ZERO, marble)
	Models.torus(hall, 7.4, 8.8, Color.WHITE, Vector3(0, 9.9, 0), Vector3.ZERO, marble)
	# пьедестал под камешек
	Models.cyl(hall, 1.6, 2.0, 2.6, Color.WHITE, Vector3(0, 2.5, 0), Vector3.ZERO, 8, marble)
	Models.cyl(hall, 1.8, 1.8, 0.25, Color.WHITE, Vector3(0, 3.9, 0), Vector3.ZERO, 8, gold)
	var glow := OmniLight3D.new()
	glow.light_color = Color8(255, 225, 150)
	glow.light_energy = 1.4
	glow.omni_range = 14.0
	glow.position = Vector3(0, 6, 0)
	hall.add_child(glow)
	Models.label(hall, "ЗАЛ СЛАВЫ", Vector3(0, 13.0, 0), 200, Color8(255, 215, 110), 30)
	hall_board = Models.label(hall, "", Vector3(0, 7.0, 0), 80, Color(1, 1, 1), 16)

func set_hall_text(text: String) -> void:
	hall_board.text = text

## Показать трофей на пьедестале
func set_trophy(on: bool) -> void:
	if hall == null:
		return
	var tr := hall.get_node_or_null("Trophy")
	if on and tr == null:
		tr = Node3D.new()
		tr.name = "Trophy"
		tr.position = Vector3(0, 4.9, 0)
		hall.add_child(tr)
		var p := Models.ball(tr, 0.85, Color8(255, 225, 130), Vector3.ZERO, 12, Models.mat(Color8(255, 225, 130), 0.2, 0.3, 1.6))
		p.scale = Vector3(1.1, 0.8, 0.95)
	elif not on and tr:
		tr.queue_free()

# ----------------------------------------------------------------------
# Стройка новой горы: куча растёт с прогрессом переезда
# ----------------------------------------------------------------------
func _build_site() -> void:
	var site := Node3D.new()
	site.name = "Site"
	add_child(site)
	site.position = Config.mountain["site_center"]
	var wood := Models.wood(Color8(150, 105, 60))
	var stripe := Models.paint(Color8(240, 180, 40), 0.6, 0.0)
	for k in 36:
		var a := k * TAU / 36.0
		var p := Vector3(cos(a) * 82.0, 0, sin(a) * 82.0)
		Models.box(site, Vector3(0.6, 3.0, 0.6), Color.WHITE, p + Vector3(0, 1.5, 0), Vector3.ZERO, wood)
		var a2 := (k + 0.5) * TAU / 36.0
		var p2 := Vector3(cos(a2) * 82.0, 2.2, sin(a2) * 82.0)
		Models.box(site, Vector3(14.4, 0.4, 0.3), Color.WHITE, p2, Vector3(0, -a2 + PI / 2, 0), stripe)
	Models.label(site, "СТРОЙКА НОВОЙ ГОРЫ", Vector3(0, 30, -70), 260, Color8(255, 220, 120), 30)
	site_pile = Node3D.new()
	site.add_child(site_pile)
	Models.cyl(site_pile, 0.0, 1.0, 1.0, Color.WHITE, Vector3(0, 0.5, 0), Vector3.ZERO, 9, Models.mat(Color8(130, 110, 90), 0.95))
	set_site_progress(0.0)

func set_site_progress(f: float) -> void:
	var s := maxf(f, 0.02)
	site_pile.scale = Vector3(70.0 * pow(s, 0.5), 60.0 * pow(s, 0.7), 70.0 * pow(s, 0.5))

func _build_shop_stall() -> void:
	var stall := Node3D.new()
	stall.position = Vector3(62, 0, 128)
	stall.rotation.y = -0.9
	add_child(stall)
	var wood := Models.wood(Color8(160, 110, 65))
	var plank := Models.wood(Color8(176, 122, 72), true)
	var dark_wood := Models.wood(Color8(112, 74, 44))
	_solid_box(stall, Vector3(8, 2.4, 3), Vector3(0, 1.2, 0), plank)
	for k in 3:
		Models.box(stall, Vector3(8.04, 0.07, 3.04), Color.WHITE, Vector3(0, 0.6 + k * 0.6, 0), Vector3.ZERO, Models.mat(Color8(95, 60, 36), 0.9, 0.0, 0.0, false, ""), 0.0)
	Models.box(stall, Vector3(8.6, 0.25, 3.5), Color.WHITE, Vector3(0, 2.5, 0), Vector3.ZERO, dark_wood, 0.08)
	for x in [-3.6, 3.6]:
		Models.box(stall, Vector3(0.4, 6.0, 0.4), Color.WHITE, Vector3(x, 3.0, -1.2), Vector3.ZERO, wood)
		Models.box(stall, Vector3(0.35, 4.2, 0.35), Color.WHITE, Vector3(x, 4.4, 1.3), Vector3.ZERO, wood)
	Models.box(stall, Vector3(7.6, 0.3, 0.3), Color.WHITE, Vector3(0, 5.9, -1.2), Vector3.ZERO, dark_wood)
	for i in 6:
		var c := Color8(230, 80, 70) if i % 2 == 0 else Color8(250, 240, 230)
		Models.box(stall, Vector3(1.4, 0.2, 4.2), Color.WHITE, Vector3(-3.5 + i * 1.4, 6.2, -0.6), Vector3(0.25, 0, 0), Models.fabric(c), 0.08)
		# свисающий край навеса
		Models.box(stall, Vector3(1.4, 0.55, 0.06), Color.WHITE, Vector3(-3.5 + i * 1.4, 5.42, 1.45), Vector3.ZERO, Models.fabric(c), 0.02)
	# ящик с камнями и мешок у прилавка
	Models.box(stall, Vector3(1.6, 1.0, 1.2), Color.WHITE, Vector3(-5.2, 0.5, 0.6), Vector3(0, 0.3, 0), plank)
	for i in 4:
		Models.rock(stall, 0.35, Color8(150, 140, 130), Vector3(-5.2 + (i % 2) * 0.5 - 0.25, 1.1, 0.6 + (i / 2) * 0.4 - 0.2), i + 20)
	var sack := Models.ball(stall, 0.8, Color.WHITE, Vector3(5.0, 0.7, 0.9), 10, Models.fabric(Color8(200, 175, 130)))
	sack.scale = Vector3(1.0, 1.1, 0.9)
	Models.label(stall, "ЛАВКА  [B]", Vector3(0, 8.2, 0), 160, Color8(255, 230, 150), 24)
	for i in 4:
		var tm := ToolModels.build(i + 2)
		tm.position = Vector3(-2.5 + i * 1.6, 4.4, 0.0)
		tm.rotation = Vector3(PI, 0, 0.3)
		stall.add_child(tm)

func _process(delta: float) -> void:
	t += delta
	for g in processor_gears:
		g.rotation.z += delta * 1.5
