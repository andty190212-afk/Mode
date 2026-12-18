extends Node3D
class_name World
## Окружение: небо, свет, туман, земля, деревья, переработчик, Зал славы, стройка новой горы.

var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var processor: Node3D
var processor_gears: Array[Node3D] = []
var processor_intake := Vector3.ZERO
var hall: Node3D
var hall_board: Label3D
var site_pile: Node3D
var ground_mat: StandardMaterial3D
var t := 0.0

func build(biome: Dictionary) -> void:
	_build_environment()
	_build_ground()
	apply_biome(biome)
	_build_decor()
	_build_paths()
	_build_processor()
	_build_hall()
	_build_site()
	_build_shop_stall()

# ----------------------------------------------------------------------
func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 30.0
	sky_mat.sun_curve = 0.12
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.98
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 2.5
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.fog_enabled = true
	env.fog_density = 0.0016
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.22
	env.adjustment_contrast = 1.04
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-35.0), 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_blend_splits = true
	sun.light_angular_distance = 0.6
	add_child(sun)

func apply_biome(biome: Dictionary) -> void:
	sky_mat.sky_top_color = biome["sky_top"]
	sky_mat.sky_horizon_color = biome["sky_horizon"]
	sky_mat.ground_horizon_color = biome["sky_horizon"]
	sky_mat.ground_bottom_color = Color(biome["ground"]).darkened(0.4)
	sky_mat.sky_curve = 0.12
	env.fog_light_color = biome["fog"]
	sun.light_color = biome["sun"]
	if ground_mat:
		var tex: NoiseTexture2D = ground_mat.albedo_texture
		var g: Color = biome["ground"]
		tex.color_ramp.set_color(0, g.darkened(0.28))
		tex.color_ramp.set_color(1, g.darkened(0.05))

## Качество графики: 0 — низкое, 1 — среднее, 2 — высокое
func apply_quality(q: int) -> void:
	env.ssao_enabled = q >= 1
	env.glow_enabled = q >= 1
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
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	ground_mat = StandardMaterial3D.new()
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	tex.width = 512
	tex.height = 512
	var grad := Gradient.new()
	grad.set_color(0, Color8(88, 132, 60))
	grad.set_color(1, Color8(118, 160, 74))
	tex.color_ramp = grad
	ground_mat.albedo_texture = tex
	ground_mat.uv1_scale = Vector3(60, 60, 60)
	ground_mat.roughness = 0.95
	mi.material_override = ground_mat
	add_child(mi)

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
	# деревья (MultiMesh: стволы + кроны)
	var trunk_mm := _multimesh(_cyl_mesh(0.5, 0.7, 4.0, 6), Models.mat(Color8(110, 80, 55), 0.9))
	var pine_mm := _multimesh(_cone_mesh(3.2, 8.0, 7), Models.mat(Color8(52, 110, 64), 0.85))
	var pine2_mm := _multimesh(_cone_mesh(2.4, 6.0, 7), Models.mat(Color8(62, 125, 70), 0.85))
	var round_mm := _multimesh(_ico_mesh(3.4), Models.mat(Color8(98, 150, 64), 0.85))
	var rock_mm := _multimesh(Models.rock_mesh(1.0, 9), Models.mat(Color8(140, 136, 128), 0.95))
	var trunks := []
	var pines := []
	var pines2 := []
	var rounds := []
	var rocks := []
	var tries := 0
	while trunks.size() < 420 and tries < 6000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(125.0, 620.0)
		var p := Vector2(cos(a) * r, sin(a) * r)
		if _excluded(p):
			continue
		var s := rng.randf_range(0.8, 1.6)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
		trunks.append(Transform3D(basis, Vector3(p.x, 2.0 * s, p.y)))
		if rng.randf() < 0.62:
			pines.append(Transform3D(basis, Vector3(p.x, 7.5 * s, p.y)))
			pines2.append(Transform3D(basis, Vector3(p.x, 11.5 * s, p.y)))
		else:
			rounds.append(Transform3D(basis, Vector3(p.x, 6.8 * s, p.y)))
	tries = 0
	while rocks.size() < 160 and tries < 3000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(110.0, 500.0)
		var p := Vector2(cos(a) * r, sin(a) * r)
		if _excluded(p):
			continue
		var s := rng.randf_range(0.6, 3.2)
		rocks.append(Transform3D(Basis(Vector3(rng.randf(), 1, rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s)), Vector3(p.x, s * 0.3, p.y)))
	_fill_mm(trunk_mm, trunks)
	_fill_mm(pine_mm, pines)
	_fill_mm(pine2_mm, pines2)
	_fill_mm(round_mm, rounds)
	_fill_mm(rock_mm, rocks)
	# дальние горы на горизонте
	var far_mm := _multimesh(_cone_mesh(1.0, 1.0, 6), Models.mat(Color8(120, 140, 150), 1.0))
	var fars := []
	for i in 34:
		var a := float(i) / 34.0 * TAU + rng.randf() * 0.1
		var r := rng.randf_range(900.0, 1250.0)
		var w := rng.randf_range(120.0, 260.0)
		var h := rng.randf_range(90.0, 230.0)
		fars.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w)), Vector3(cos(a) * r, h * 0.5 - 6.0, sin(a) * r)))
	_fill_mm(far_mm, fars)
	far_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# травяные кочки и цветы
	var tuft_mm := _multimesh(_cone_mesh(0.3, 0.8, 4), Models.mat(Color8(66, 112, 44), 0.9))
	var flower_mm := _multimesh(_ico_mesh(0.25), Models.mat(Color8(255, 235, 120), 0.6))
	var tufts := []
	var flowers := []
	for i in 2600:
		var a := rng.randf() * TAU
		var r := rng.randf_range(100.0, 380.0)
		var p := Vector2(cos(a) * r, sin(a) * r)
		if p.length() < Config.mountain["max_radius"] + 6.0:
			continue
		var s := rng.randf_range(0.5, 1.0)
		tufts.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.8, s)), Vector3(p.x, 0.3 * s, p.y)))
		if rng.randf() < 0.18:
			flowers.append(Transform3D(Basis.IDENTITY, Vector3(p.x + 0.4, 0.5, p.y + 0.3)))
	_fill_mm(tuft_mm, tufts)
	_fill_mm(flower_mm, flowers)
	tuft_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flower_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _multimesh(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	add_child(mmi)
	return mmi

func _fill_mm(mmi: MultiMeshInstance3D, xforms: Array) -> void:
	mmi.multimesh.instance_count = xforms.size()
	for i in xforms.size():
		mmi.multimesh.set_instance_transform(i, xforms[i])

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

func _build_paths() -> void:
	var dirt := Models.mat(Color8(170, 140, 100), 0.98)
	var strips := [
		[Vector3(0, 0.03, 100.0), Vector3(10, 0.06, 40)],
		[Vector3(0, 0.03, 175.0), Vector3(9, 0.06, 40)],
		[Vector3(0, 0.03, 255.0), Vector3(8, 0.06, 90)],
	]
	for s in strips:
		var b := Models.box(self, s[1], Color.WHITE, s[0], Vector3.ZERO, dirt)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for pts in [[Vector3(0, 0.035, 150), Vector3(38, 0.035, 150)], [Vector3(0, 0.035, 160), Vector3(-56, 0.035, 168)], [Vector3(0, 0.035, 140), Vector3(62, 0.035, 128)]]:
		var a: Vector3 = pts[0]
		var b2: Vector3 = pts[1]
		var mid := (a + b2) * 0.5
		var length := a.distance_to(b2)
		var seg := Models.box(self, Vector3(7, 0.06, length), Color.WHITE, mid, Vector3(0, atan2(b2.x - a.x, b2.z - a.z), 0), dirt)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	var wall := Models.mat(Color8(196, 120, 72), 0.85)
	var roof := Models.mat(Color8(70, 78, 92), 0.7, 0.3)
	var metal := Models.mat(Color8(150, 158, 168), 0.35, 0.8)
	var yellow := Models.mat(Color8(245, 190, 40), 0.55)
	_solid_box(processor, Vector3(16, 9, 11), Vector3(0, 4.5, 3), wall)
	_solid_box(processor, Vector3(17, 1.2, 12), Vector3(0, 9.6, 3), roof)
	Models.prism(processor, Vector3(17, 3.5, 12), Color.WHITE, Vector3(0, 11.9, 3), Vector3.ZERO, roof)
	# окна с тёплым светом
	for x in [-5.0, 5.0]:
		Models.box(processor, Vector3(2.6, 2.2, 0.2), Color.WHITE, Vector3(x, 5.5, -2.55), Vector3.ZERO, Models.glow_mat(Color8(255, 210, 140), 1.2))
	# труба с дымом
	Models.cyl(processor, 1.0, 1.2, 9.0, Color.WHITE, Vector3(5.5, 14.0, 5.5), Vector3.ZERO, 8, Models.mat(Color8(150, 80, 60), 0.9))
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
	var marble := Models.mat(Color8(236, 230, 220), 0.5)
	var gold := Models.mat(Color8(255, 200, 70), 0.25, 0.9)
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
	var wood := Models.mat(Color8(150, 105, 60), 0.85)
	var stripe := Models.mat(Color8(240, 180, 40), 0.6)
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
	var wood := Models.mat(Color8(160, 110, 65), 0.85)
	_solid_box(stall, Vector3(8, 2.4, 3), Vector3(0, 1.2, 0), wood)
	for x in [-3.6, 3.6]:
		Models.box(stall, Vector3(0.4, 6.0, 0.4), Color.WHITE, Vector3(x, 3.0, -1.2), Vector3.ZERO, wood)
	for i in 6:
		var c := Color8(230, 80, 70) if i % 2 == 0 else Color8(250, 240, 230)
		Models.box(stall, Vector3(1.4, 0.3, 4.2), Color.WHITE, Vector3(-3.5 + i * 1.4, 6.2, -0.6), Vector3(0.25, 0, 0), Models.mat(c, 0.8))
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
