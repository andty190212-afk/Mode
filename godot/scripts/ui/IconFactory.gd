extends Node
class_name IconFactory
## Рисует иконки инструментов и рюкзаков: настоящие 3D-модели снимаются в отдельном окне-сцене.

signal icon_ready(key: String)

const SIZE := 192

static var icons := {}       # "tool3" -> Texture2D
var _vp: SubViewport
var _holder: Node3D
var _cam: Camera3D
var _queue: Array = []
var _busy := false

func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-40), deg_to_rad(-30), 0)
	key.light_energy = 1.5
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-10), deg_to_rad(150), 0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.75, 0.85, 1.0)
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)

static func get_icon(key: String) -> Texture2D:
	return icons.get(key)

func request_all() -> void:
	for i in Config.tools.size():
		_queue.append(["tool%d" % (i + 1), i + 1])
	for i in Config.bags.size():
		_queue.append(["bag%d" % (i + 1), -(i + 1)])
	for i in Config.detector.size():
		_queue.append(["det%d" % (i + 1), 100 + i + 1])
	for i in Config.robots.size():
		_queue.append(["robot%d" % (i + 1), 200 + i + 1])
	if not _busy:
		_run()

func _model_for(code: int) -> Node3D:
	if code >= 200:
		return Robots.build_model(Config.robots[code - 201]["kind"])["root"]
	if code >= 100:
		return ToolModels.detector(code - 100)
	if code == 1:
		return ToolModels.fist_icon()
	if code > 0:
		return ToolModels.build(code)
	return BagModels.build(-code)

func _run() -> void:
	_busy = true
	while not _queue.is_empty():
		var job: Array = _queue.pop_front()
		var key: String = job[0]
		if icons.has(key):
			continue
		for c in _holder.get_children():
			c.queue_free()
		var m := _model_for(job[1])
		_holder.add_child(m)
		# кадрируем модель
		var aabb := _aabb(m)
		var ctr := aabb.get_center()
		var ext := aabb.size.length() * 0.8
		if ext < 0.01:
			# голые руки: рисуем кулак
			Models.box(m, Vector3(0.9, 0.9, 0.9), Color8(240, 190, 150))
			aabb = AABB(Vector3(-0.45, -0.45, -0.45), Vector3(0.9, 0.9, 0.9))
			ctr = Vector3.ZERO
			ext = 1.2
		_holder.rotation = Vector3(0.35, -0.75, 0.0) if job[1] > 0 else Vector3(0.3, 0.6, 0)
		if job[1] > 0 and job[1] < 100:
			_holder.rotation = Vector3(0.0, -0.9, -0.75)
		if job[1] == 1:
			_holder.rotation = Vector3(0.35, 0.55, 0.2)
		if job[1] == 4:
			# кирка: показываем клюв сбоку, а не ребром
			_holder.basis = Basis(Vector3(0, 0, 1), PI - 0.55) * Basis(Vector3(1, 0, 0), 0.25) * Basis(Vector3(0, 1, 0), PI / 2 - 0.35)
		m.position = -ctr
		# размер кадра — по повёрнутой рамке модели
		var hb := _holder.basis
		var w2 := 0.0
		var h2 := 0.0
		for i in 8:
			var corner := aabb.get_endpoint(i) - ctr
			var q := hb * corner
			w2 = maxf(w2, absf(q.x))
			h2 = maxf(h2, absf(q.y))
		ext = maxf(maxf(w2, h2) * 2.0, 0.3)
		_cam.size = ext * 1.12
		_cam.position = Vector3(0, 0, ext * 3.0 + 4.0)
		_cam.far = ext * 8.0 + 20.0
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := _vp.get_texture().get_image()
		if img and not img.is_empty():
			icons[key] = ImageTexture.create_from_image(img)
			icon_ready.emit(key)
	_busy = false

func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := (n as Node3D).global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else mi.transform
		var b := t * mi.mesh.get_aabb()
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out
