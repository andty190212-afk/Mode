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
var _blk := {}   # Vector2i(клетка 16×16) -> [Vector3(x, z, радиус)] — деревья, фонари, валуны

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
	_build_lanterns()
	_build_ambient_particles()
	_build_post()
	day_t = float(GameState.data.get("day_t", 0.32))
	_update_daylight()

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
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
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
	env.fog_density = 0.0006
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.12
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
	_biome_cols = {"sky_top": biome["sky_top"], "sky_horizon": biome["sky_horizon"], "fog": biome["fog"], "sun": biome["sun"], "ground": biome["ground"]}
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
	_update_daylight()

## Учесть размер текущей горы (осыпь у подножия)
func set_mountain(m: Mountain) -> void:
	if grass:
		grass.mountain = m
		grass.reset()
	if ground_mat:
		ground_mat.set_shader_parameter("mountain_center", Vector2(m.center.x, m.center.z))
		ground_mat.set_shader_parameter("mountain_r", m.R * 0.92)

## Качество графики: 0 — низкое, 1 — среднее, 2 — высокое, 3 — ультра
func apply_quality(q: int) -> void:
	q = clampi(q, 0, 3)
	env.ssao_enabled = q >= 1
	RenderingServer.environment_set_ssao_quality([0, 1, 2, 3][q] as RenderingServer.EnvironmentSSAOQuality, q < 3, 0.5, 2, 50.0, 300.0)
	env.ssil_enabled = q >= 3
	env.glow_enabled = q >= 1
	# объёмный туман и глобальное освещение — только Forward+ (на «Совместимости» игнорируются)
	env.volumetric_fog_enabled = q >= 3
	env.volumetric_fog_density = 0.0012
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = [64.0, 64.0, 96.0, 160.0][q]
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.1
	env.volumetric_fog_sky_affect = 0.0
	env.sdfgi_enabled = q >= 3
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.4
	env.sdfgi_energy = 0.8
	RenderingServer.environment_set_volumetric_fog_volume_size(128 if q >= 3 else 64, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(q >= 3)
	if grass:
		grass.set_quality(q)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [140.0, 200.0, 260.0, 340.0][q]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096, 8192][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([1, 2, 3, 4][q] as RenderingServer.ShadowQuality)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q >= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	# глубина резкости: даль слегка размыта (высокое и ультра)
	var ca := CameraAttributesPractical.new()
	ca.dof_blur_far_enabled = q >= 3
	ca.dof_blur_far_distance = 450.0
	ca.dof_blur_far_transition = 300.0
	ca.dof_blur_amount = 0.03
	world_env.camera_attributes = ca
	for l in lanterns:
		(l as OmniLight3D).shadow_enabled = q >= 3
	if motes:
		motes.amount = [30, 60, 90, 140][q]
	if post:
		post.visible = q >= 1
		(post.material as ShaderMaterial).set_shader_parameter("grain", 0.0 if q < 2 else 0.035)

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

func add_blocker(x: float, z: float, r: float) -> void:
	var k := Vector2i(floori(x / 16.0), floori(z / 16.0))
	if not _blk.has(k):
		_blk[k] = []
	_blk[k].append(Vector3(x, z, r))

## Мешает ли дерево/фонарь/валун квадрату со стороной 2×half вокруг (x, z)
func blocked_at(x: float, z: float, half: float) -> bool:
	var k := Vector2i(floori(x / 16.0), floori(z / 16.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for b in _blk.get(k + Vector2i(dx, dz), []):
				var ddx := maxf(absf(b.x - x) - half, 0.0)
				var ddz := maxf(absf(b.y - z) - half, 0.0)
				if ddx * ddx + ddz * ddz < b.z * b.z:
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
	# ---- лес: рощи вокруг горы, ели и лиственные деревья с подлеском
	var kinds := {
		"c0": Foliage.conifer_mesh(11), "c1": Foliage.conifer_mesh(12), "c2": Foliage.conifer_mesh(13),
		"d0": Foliage.deciduous_mesh(21), "d1": Foliage.deciduous_mesh(22, "summer_dark"), "d2": Foliage.deciduous_mesh(23),
		"g0": Foliage.deciduous_mesh(24, "summer_dark"),
		"b0": Foliage.bush_mesh(31), "b1": Foliage.bush_mesh(32, "summer_dark"),
		"f0": Foliage.fern_mesh(41), "f1": Foliage.fern_mesh(42),
		"s0": Foliage.stump_mesh(51), "l0": Foliage.log_mesh(61), "l1": Foliage.log_mesh(62),
	}
	var L := {}
	var C := {}
	for k in kinds:
		L[k] = []
		C[k] = []
	var rock_l := []
	var rock_c := []
	var min_r: float = Config.mountain["max_radius"] + 14.0
	var groves := []
	var tries := 0
	while groves.size() < 70 and tries < 4000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(min_r + 20.0, 620.0)
		var gp := Vector2(cos(a) * r, sin(a) * r)
		if _excluded(gp):
			continue
		groves.append([gp, rng.randf_range(16.0, 42.0), rng.randf()])
	# рощи + одиночные деревья
	var spots := []
	for g in groves:
		var n := int(g[1] * 0.75)
		for i in n:
			var off: Vector2 = Vector2.from_angle(rng.randf() * TAU) * float(g[1]) * sqrt(rng.randf())
			spots.append([g[0] + off, g[2], true])
	for i in 260:
		var a := rng.randf() * TAU
		var r := rng.randf_range(min_r + 10.0, 640.0)
		spots.append([Vector2(cos(a) * r, sin(a) * r), rng.randf(), false])
	for sp in spots:
		var p: Vector2 = sp[0]
		if _excluded(p) or p.length() < min_r:
			continue
		var conifer_share: float = 0.25 + 0.5 * float(sp[1])
		var key := ""
		if rng.randf() < conifer_share:
			key = "c%d" % (rng.randi() % 3)
		else:
			key = "g0" if rng.randf() < 0.15 else "d%d" % (rng.randi() % 3)
		var s := rng.randf_range(0.8, 1.45)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s))
		L[key].append(Transform3D(basis, Vector3(p.x, -0.15, p.y)))
		add_blocker(p.x, p.y, 1.6 * s)
		C[key].append(Color.from_hsv(rng.randf_range(0.12, 0.3), rng.randf_range(0.0, 0.12), rng.randf_range(0.82, 1.1)))
		# подлесок в рощах
		if sp[2] and rng.randf() < 0.75:
			for u in rng.randi_range(1, 3):
				var q := p + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
				if _excluded(q):
					continue
				var roll := rng.randf()
				var uk := "f%d" % (rng.randi() % 2) if roll < 0.45 else ("b%d" % (0 if rng.randf() < 0.7 else 1) if roll < 0.8 else ("s0" if roll < 0.9 else "l%d" % (rng.randi() % 2)))
				var us := rng.randf_range(0.7, 1.3)
				L[uk].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * us), Vector3(q.x, 0.0, q.y)))
				C[uk].append(Color.from_hsv(rng.randf_range(0.12, 0.3), rng.randf_range(0.0, 0.1), rng.randf_range(0.8, 1.1)))
	# валуны (с мхом)
	tries = 0
	while rock_l.size() < 240 and tries < 4000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(min_r - 4.0, 560.0)
		var p := Vector2(cos(a) * r, sin(a) * r)
		if _excluded(p):
			continue
		var s := rng.randf_range(0.5, 3.2)
		rock_l.append(Transform3D(Basis(Vector3(rng.randf(), 1, rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s)), Vector3(p.x, s * 0.2, p.y)))
		add_blocker(p.x, p.y, s * 0.9)
		var v := rng.randf_range(0.8, 1.08)
		rock_c.append(Color(v, v, v * rng.randf_range(0.95, 1.05)))
	for k in kinds:
		if L[k].is_empty():
			continue
		var mmi := _multimesh(kinds[k], null)
		_fill_mm(mmi, L[k], C[k])
		if k.begins_with("f") or k.begins_with("b") or k.begins_with("s") or k.begins_with("l"):
			mmi.visibility_range_end = 190.0
			mmi.visibility_range_end_margin = 20.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if k.begins_with("f"):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rock_mat := ShaderMaterial.new()
	rock_mat.shader = load("res://shaders/rock.gdshader")
	rock_mat.set_shader_parameter("stone_tex", Textures.albedo("stone"))
	rock_mat.set_shader_parameter("stone_nrm", Textures.normal("stone"))
	rock_mat.set_shader_parameter("noise_tex", VoxelTerrain.detail_noise_texture())
	var rock_mm := _multimesh(Models.rock_mesh(1.0, 9), rock_mat)
	_fill_mm(rock_mm, rock_l, rock_c)
	# горный хребет на горизонте: зелёные склоны, скалы, снег на пиках
	_build_mountain_range()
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

## Кольцо гор вокруг долины: гребни из шума, цвет по высоте и крутизне
func _build_mountain_range() -> void:
	var nz := FastNoiseLite.new()
	nz.seed = 77
	nz.noise_type = FastNoiseLite.TYPE_PERLIN
	nz.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	nz.fractal_octaves = 5
	nz.frequency = 0.0022
	var nb := FastNoiseLite.new()
	nb.seed = 78
	nb.frequency = 0.0009
	var A := 288
	var RR := 44
	var r0 := 620.0
	var r1 := 1650.0
	var hf := func(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		var t := clampf((r - r0) / (r1 - r0), 0.0, 1.0)
		var env := smoothstep(0.0, 0.28, t) * (0.55 + 0.45 * t)
		var ridge := (nz.get_noise_2d(x, z) + 1.0) * 0.5
		var big := (nb.get_noise_2d(x, z) + 1.0) * 0.5
		return env * (30.0 + pow(ridge, 1.7) * 240.0 * (0.45 + big)) - 8.0
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var snow := Color(0.93, 0.95, 0.98)
	var rock := Color(0.42, 0.43, 0.46)
	var rock2 := Color(0.5, 0.46, 0.42)
	var green := Color(0.28, 0.42, 0.2)
	var forest := Color(0.16, 0.28, 0.14)
	for j in RR:
		var tr := float(j) / (RR - 1)
		var r := lerpf(r0, r1, pow(tr, 1.3))
		for i in A:
			var a := float(i) / A * TAU
			var x := cos(a) * r
			var z := sin(a) * r
			var h: float = hf.call(x, z)
			var e := 3.0
			var n := Vector3(float(hf.call(x - e, z)) - float(hf.call(x + e, z)), 2.0 * e, float(hf.call(x, z - e)) - float(hf.call(x, z + e))).normalized()
			var slope := 1.0 - n.y
			var c := forest.lerp(green, smoothstep(10.0, 70.0, h))
			c = c.lerp(rock.lerp(rock2, (nb.get_noise_2d(x * 3.0, z * 3.0) + 1.0) * 0.5), clampf(smoothstep(60.0, 140.0, h) + smoothstep(0.3, 0.6, slope), 0.0, 1.0))
			var snow_line := 205.0 + nb.get_noise_2d(z, x) * 45.0
			var sn := smoothstep(snow_line, snow_line + 30.0, h) * (1.0 - smoothstep(0.45, 0.75, slope))
			c = c.lerp(snow, sn)
			verts.append(Vector3(x, h, z))
			norms.append(n)
			cols.append(c)
	var idx := PackedInt32Array()
	for j in RR - 1:
		for i in A:
			var i2 := (i + 1) % A
			var a0 := j * A + i
			var a1 := j * A + i2
			var b0 := (j + 1) * A + i
			var b1 := (j + 1) * A + i2
			idx.append_array([a0, b0, a1, a1, b0, b1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.albedo_texture = Textures.albedo("stone")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.02
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "MountainRange"
	add_child(mi)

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
	smat.albedo_texture = Models.soft_puff()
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
	zone_mat = Models.glow_mat(Color8(255, 200, 70), 0.6, 0.25)
	var zone := Models.cyl(processor, 9.5, 9.5, 0.08, Color.WHITE, Vector3(0, 0.06, -8.5), Vector3.ZERO, 32, zone_mat)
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
	_day_tick(delta)
	for g in processor_gears:
		g.rotation.z += delta * 1.5

# ----------------------------------------------------------------------
# Смена суток
# ----------------------------------------------------------------------
const DAY_LENGTH := 1200.0     # полные сутки — 20 минут
const DAY_START := 0.2         # восход
const DAY_END := 0.85          # закат (день ~13 мин, ночь ~7 мин)
var day_t := 0.32              # 0..1, 0.5 — полдень
var day_frozen := false        # «Всегда день» в настройках
var _biome_cols := {}
var _sky_timer := 0.0
var lanterns: Array = []       # {light: OmniLight3D, mat: StandardMaterial3D}
var lamp_mat: StandardMaterial3D
var zone_mat: StandardMaterial3D
var night_amount := 0.0
var post: ColorRect
var motes: CPUParticles3D
var fireflies: CPUParticles3D

## Время суток для проверки и консоли: "day", "noon", "golden"/"evening", "night", "morning" или число 0..1
func set_time_of_day(v: String) -> void:
	match v:
		"day", "noon": day_t = 0.5
		"morning": day_t = 0.27
		"golden", "evening": day_t = 0.835
		"night": day_t = 0.0
		_: day_t = fposmod(float(v), 1.0)
	_update_daylight()

func _day_tick(delta: float) -> void:
	day_frozen = int(GameState.setting("day_cycle") if GameState.setting("day_cycle") != null else 0) == 1
	if day_frozen:
		day_t = lerpf(day_t, 0.45, minf(delta * 0.5, 1.0))
	else:
		day_t = fposmod(day_t + delta / DAY_LENGTH, 1.0)
	GameState.data["day_t"] = day_t
	_sky_timer -= delta
	if _sky_timer <= 0.0:
		_sky_timer = 0.25
		_update_daylight()

func _update_daylight() -> void:
	if _biome_cols.is_empty():
		return
	var is_day := day_t >= DAY_START and day_t <= DAY_END
	var s: float
	var el: float
	if is_day:
		s = (day_t - DAY_START) / (DAY_END - DAY_START)
		el = sin(s * PI) * deg_to_rad(64.0)
	else:
		s = fposmod(day_t - DAY_END, 1.0) / (1.0 - DAY_END + DAY_START)
		el = sin(s * PI) * deg_to_rad(48.0)
	var az := deg_to_rad(-38.0) + (s - 0.5) * deg_to_rad(150.0) + (0.0 if is_day else PI)
	sun.rotation = Vector3(-maxf(el, deg_to_rad(1.5)), az, 0)
	var h := sin(el)                              # высота светила 0..1
	var up := smoothstep(0.0, 0.16, h)            # светило поднялось
	# день/ночь и закат
	var dayf := up if is_day else 0.0
	night_amount = 1.0 - dayf if not is_day else 0.0
	if not is_day:
		night_amount = 1.0
	var edge := 1.0 - smoothstep(0.05, 0.42, h)  # у горизонта
	var dusk := edge * (1.0 if is_day else 0.0)
	var dusk_col := Color(1.0, 0.5, 0.26)
	var bs: Color = _biome_cols["sun"]
	if is_day:
		sun.light_color = bs.lerp(Color(1.0, 0.62, 0.36), dusk * 0.85)
		sun.light_energy = 1.35 * up * (1.0 - dusk * 0.25)
	else:
		sun.light_color = Color(0.62, 0.72, 1.0)
		sun.light_energy = 0.5 * up
	# смешивание: короткие сумерки, когда солнце у горизонта (ночь подкрадывается плавно)
	var twilight := 0.0
	if is_day:
		twilight = 1.0 - smoothstep(0.0, 0.12, h)
	else:
		twilight = 1.0 - smoothstep(0.0, 0.2, h)
	var nightf := (twilight * 0.6) if is_day else (1.0 - twilight * 0.4)
	night_amount = nightf
	var top: Color = _biome_cols["sky_top"]
	var hor: Color = _biome_cols["sky_horizon"]
	var fog: Color = _biome_cols["fog"]
	var n_top := Color(0.02, 0.035, 0.08)
	var n_hor := Color(0.08, 0.11, 0.19)
	top = top.lerp(top.darkened(0.35), dusk * 0.6).lerp(n_top, nightf)
	hor = hor.lerp(Color(1.0, 0.72, 0.5), dusk * 0.45).lerp(n_hor, nightf)
	fog = fog.lerp(Color(0.98, 0.7, 0.5), dusk * 0.4).lerp(Color(0.05, 0.065, 0.11), nightf)
	sky_mat.set_shader_parameter("top_color", _v3(top))
	sky_mat.set_shader_parameter("horizon_color", _v3(hor))
	sky_mat.set_shader_parameter("ground_color", _v3(Color(_biome_cols["ground"]).darkened(0.45).lerp(Color(0.02, 0.025, 0.04), nightf)))
	sky_mat.set_shader_parameter("night", nightf)
	sky_mat.set_shader_parameter("dusk", dusk * (1.0 - nightf))
	sky_mat.set_shader_parameter("dusk_color", _v3(dusk_col))
	env.fog_light_color = fog
	env.ambient_light_energy = lerpf(0.65, 0.38, nightf)
	env.tonemap_exposure = lerpf(1.0, 1.55, nightf)
	env.volumetric_fog_albedo = fog
	env.volumetric_fog_emission = Color(0.02, 0.025, 0.045) * nightf
	sun.shadow_enabled = sun.light_energy > 0.03
	# фонари
	var lamp := smoothstep(0.25, 0.6, nightf)
	if lamp_mat:
		lamp_mat.emission_energy_multiplier = 0.2 + lamp * 5.0
	if zone_mat:
		zone_mat.albedo_color.a = lerpf(0.25, 0.07, nightf)
	for l in lanterns:
		(l as OmniLight3D).light_energy = lamp * 2.6
		(l as OmniLight3D).visible = lamp > 0.02
	if motes:
		motes.emitting = nightf < 0.5
	if fireflies:
		fireflies.emitting = nightf > 0.6

## Фонари вдоль главной тропы и у построек: включаются в сумерках
func _build_lanterns() -> void:
	lamp_mat = Models.glow_mat(Color8(255, 196, 120), 0.2, 1.0)
	var post_wood := Models.wood(Color8(92, 64, 40))
	var iron := Models.metal_mat(Color8(46, 46, 50), 0.5)
	var spots: Array = []
	var z := 78.0
	var side := 1.0
	while z < 300.0:
		spots.append(Vector3(6.2 * side, 0, z))
		side = -side
		z += 26.0
	spots.append(Config.mountain["processor_pos"] + Vector3(-14, 0, 2))
	spots.append(Config.mountain["processor_pos"] + Vector3(14, 0, 2))
	spots.append(Vector3(55, 0, 124))
	spots.append(Config.pebble["hall_pos"] + Vector3(10, 0, 9))
	spots.append(Config.pebble["hall_pos"] + Vector3(-10, 0, 9))
	spots.append(Config.mountain["site_center"] + Vector3(-12, 0, -30))
	spots.append(Config.mountain["site_center"] + Vector3(12, 0, -30))
	var root := Node3D.new()
	root.name = "Lanterns"
	add_child(root)
	for p in spots:
		var n := Node3D.new()
		root.add_child(n)
		n.position = p
		add_blocker(p.x, p.z, 0.8)
		Models.box(n, Vector3(0.5, 0.4, 0.5), Color.WHITE, Vector3(0, 0.2, 0), Vector3.ZERO, Models.mat(Color8(110, 106, 100), 0.9, 0, 0, false, "stone"), 0.06)
		Models.cyl(n, 0.13, 0.17, 3.6, Color.WHITE, Vector3(0, 2.2, 0), Vector3.ZERO, 8, post_wood)
		Models.box(n, Vector3(0.9, 0.1, 0.1), Color.WHITE, Vector3(0.35, 3.85, 0), Vector3.ZERO, iron, 0.02)
		var lp := Vector3(0.75, 3.35, 0)
		Models.cyl(n, 0.02, 0.02, 0.4, Color.WHITE, lp + Vector3(0, 0.42, 0), Vector3.ZERO, 4, iron)
		Models.box(n, Vector3(0.46, 0.06, 0.46), Color.WHITE, lp + Vector3(0, 0.3, 0), Vector3.ZERO, iron, 0.02)
		Models.box(n, Vector3(0.36, 0.06, 0.36), Color.WHITE, lp + Vector3(0, -0.3, 0), Vector3.ZERO, iron, 0.02)
		Models.box(n, Vector3(0.3, 0.5, 0.3), Color.WHITE, lp, Vector3.ZERO, lamp_mat, 0.03)
		for cx in [-1, 1]:
			for cz in [-1, 1]:
				Models.box(n, Vector3(0.04, 0.56, 0.04), Color.WHITE, lp + Vector3(0.17 * cx, 0, 0.17 * cz), Vector3.ZERO, iron, 0.0)
		var l := OmniLight3D.new()
		l.light_color = Color8(255, 190, 120)
		l.omni_range = 16.0
		l.omni_attenuation = 1.4
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.position = lp + Vector3(0, -0.1, 0)
		n.add_child(l)
		lanterns.append(l)

func _glow_quad(size: float, tint: Color, strength: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/particle_glow.gdshader")
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("strength", strength)
	q.material = m
	return q

func _fade_ramp(points: Array) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	for p in points:
		g.add_point(p[0], Color(p[1], p[1], p[1], 1))
	return g

## Пылинки днём и светлячки ночью вокруг игрока
func _build_ambient_particles() -> void:
	motes = CPUParticles3D.new()
	motes.amount = 90
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.local_coords = false
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(14, 5, 14)
	motes.direction = Vector3(0.3, 0.2, 0.1)
	motes.spread = 180.0
	motes.gravity = Vector3(0, 0.02, 0)
	motes.initial_velocity_min = 0.05
	motes.initial_velocity_max = 0.25
	motes.mesh = _glow_quad(0.07, Color(1.0, 0.96, 0.82), 0.5)
	motes.color_ramp = _fade_ramp([[0.25, 1.0], [0.75, 1.0]])
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
	fireflies = CPUParticles3D.new()
	fireflies.amount = 60
	fireflies.lifetime = 6.0
	fireflies.preprocess = 6.0
	fireflies.local_coords = false
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(28, 2.0, 28)
	fireflies.spread = 180.0
	fireflies.gravity = Vector3.ZERO
	fireflies.initial_velocity_min = 0.2
	fireflies.initial_velocity_max = 0.7
	fireflies.mesh = _glow_quad(0.3, Color(0.8, 1.0, 0.4), 3.0)
	fireflies.color_ramp = _fade_ramp([[0.2, 1.0], [0.4, 0.15], [0.6, 1.0]])
	fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireflies.emitting = false
	add_child(fireflies)

## Пылинки и светлячки следуют за камерой
func follow_camera(p: Vector3) -> void:
	if motes:
		motes.global_position = p
	if fireflies:
		fireflies.global_position = Vector3(p.x, maxf(p.y - 1.0, 1.5), p.z)

## Постобработка: виньетка, лёгкое зерно и мягкая цветокоррекция (поверх 3D, под интерфейсом)
func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	post = ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/post.gdshader")
	post.material = m
	layer.add_child(post)
