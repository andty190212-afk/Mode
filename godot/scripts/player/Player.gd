extends CharacterBody3D
class_name Player
## Персонаж: процедурная модель и анимации (видна от 3-го лица и в тени), руки от 1-го лица — Viewmodel.

const JUMP_VELOCITY := 34.0
const ACCEL := 80.0

var camera_rig: CameraRig
var viewmodel: Viewmodel
var last_vy := 0.0
var model: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var hand_r: Node3D
var hand_l: Node3D
var knee_l: Node3D
var knee_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var lamp_mat: StandardMaterial3D
var headlamp: SpotLight3D
var lamp_on := false
var land_squash := 0.0
var idle_t := 0.0
var tool_node: Node3D
var detector_node: Node3D
var pack_node: Node3D
var cart_node: Node3D
var carry_node: Node3D
var walk_phase := 0.0
var step_flip := false
var swing_t := 1.0
var swing_len := 0.3
var swing_style := "punch"
var face_yaw := 0.0
var target_yaw := 0.0
var aim_lock_t := 0.0
var carrying := false
var detector_on := false
var input_enabled := true
var was_on_floor := true
var crouching := false
var crouch_amt := 0.0          # 0 — стоит, 1 — присел (плавно)
var body_shape: CapsuleShape3D
var body_cs: CollisionShape3D
const STAND_H := 5.0
const CROUCH_H := 3.0
var cart_pos := Vector3.ZERO

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 8
	floor_max_angle = deg_to_rad(62.0)
	floor_snap_length = 1.2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.0
	cap.height = STAND_H
	cs.shape = cap
	cs.position = Vector3(0, STAND_H * 0.5, 0)
	add_child(cs)
	body_shape = cap
	body_cs = cs
	_build_model()
	refresh_tool()
	refresh_bag()

func _build_model() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	var skin := Models.mat(Color8(255, 205, 160), 0.6, 0.0, 0.0, false, "")
	var shirt := Models.fabric(Color8(60, 120, 200))
	var pants := Models.fabric(Color8(58, 66, 92))
	var boots := Models.mat(Color8(92, 62, 42), 0.7, 0.0, 0.0, false, "rubber")
	torso = Node3D.new()
	torso.position = Vector3(0, 2.0, 0)
	model.add_child(torso)
	Models.box(torso, Vector3(2.0, 2.0, 1.0), Color.WHITE, Vector3(0, 1.0, 0), Vector3.ZERO, shirt)
	# лямки комбинезона
	Models.box(torso, Vector3(0.3, 2.0, 1.04), Color.WHITE, Vector3(0.55, 1.0, 0), Vector3.ZERO, Models.fabric(Color8(220, 140, 40)))
	Models.box(torso, Vector3(0.3, 2.0, 1.04), Color.WHITE, Vector3(-0.55, 1.0, 0), Vector3.ZERO, Models.fabric(Color8(220, 140, 40)))
	head = Node3D.new()
	head.position = Vector3(0, 2.0, 0)
	torso.add_child(head)
	Models.box(head, Vector3(1.25, 1.25, 1.2), Color.WHITE, Vector3(0, 0.7, 0), Vector3.ZERO, skin)
	var eye := Models.mat(Color8(30, 30, 35), 0.4)
	Models.box(head, Vector3(0.16, 0.24, 0.05), Color.WHITE, Vector3(0.25, 0.82, -0.61), Vector3.ZERO, eye)
	Models.box(head, Vector3(0.16, 0.24, 0.05), Color.WHITE, Vector3(-0.25, 0.82, -0.61), Vector3.ZERO, eye)
	Models.box(head, Vector3(0.45, 0.08, 0.05), Color.WHITE, Vector3(0, 0.45, -0.61), Vector3.ZERO, Models.mat(Color8(150, 70, 60), 0.6))
	Models.box(head, Vector3(0.2, 0.2, 0.1), Color.WHITE, Vector3(0.45, 0.6, -0.6), Vector3.ZERO, Models.mat(Color8(255, 160, 150), 0.7))
	Models.box(head, Vector3(0.2, 0.2, 0.1), Color.WHITE, Vector3(-0.45, 0.6, -0.6), Vector3.ZERO, Models.mat(Color8(255, 160, 150), 0.7))
	# каска с фонариком
	var helmet := Models.paint(Color8(250, 200, 40), 0.35, 0.1)
	var hl := Models.ball(head, 0.78, Color.WHITE, Vector3(0, 1.3, 0), 10, helmet)
	hl.scale = Vector3(1.0, 0.62, 1.05)
	Models.cyl(head, 0.95, 0.95, 0.08, Color.WHITE, Vector3(0, 1.28, -0.05), Vector3.ZERO, 12, helmet)
	var hl_lamp_mat := Models.glow_mat(Color8(120, 118, 105), 1.0)
	Models.cyl(head, 0.16, 0.16, 0.18, Color.WHITE, Vector3(0, 1.55, -0.72), Vector3(PI / 2, 0, 0), 8, hl_lamp_mat)
	# руки: плечо → локоть → кисть
	var al := _jointed(torso, Vector3(-1.3, 1.85, 0), 0.65, 0.95, 0.95, shirt, shirt, skin, 0.42, false)
	arm_l = al[0]
	elbow_l = al[1]
	var ar := _jointed(torso, Vector3(1.3, 1.85, 0), 0.65, 0.95, 0.95, shirt, shirt, skin, 0.42, false)
	arm_r = ar[0]
	elbow_r = ar[1]
	hand_r = Node3D.new()
	hand_r.position = Vector3(0, -0.95, 0)
	elbow_r.add_child(hand_r)
	hand_l = Node3D.new()
	hand_l.position = Vector3(0, -0.95, 0)
	elbow_l.add_child(hand_l)
	# ноги: бедро → колено → ботинок
	var ll := _jointed(model, Vector3(-0.5, 2.0, 0), 0.85, 1.0, 1.0, pants, pants, boots, 0.4, true)
	leg_l = ll[0]
	knee_l = ll[1]
	var lr := _jointed(model, Vector3(0.5, 2.0, 0), 0.85, 1.0, 1.0, pants, pants, boots, 0.4, true)
	leg_r = lr[0]
	knee_r = lr[1]
	_body_layer(model)
	lamp_mat = hl_lamp_mat

## Тело — на отдельном слое: в виде от 1-го лица камера его не рисует, но тень остаётся
func _body_layer(n: Node) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		var g := c as GeometryInstance3D
		g.layers = 1 << (CameraRig.BODY_LAYER - 1)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in n.find_children("*", "Light3D", true, false):
		(c as Light3D).visible = false

func on_view_changed(first_person: bool) -> void:
	if viewmodel:
		viewmodel.visible = first_person

## Конечность из двух сегментов с суставом посередине: [верхний шарнир, нижний шарнир]
func _jointed(parent: Node3D, pivot: Vector3, w: float, l1: float, l2: float, m1: Material, m2: Material, end_mat: Material, end_len: float, foot: bool) -> Array:
	var p := Node3D.new()
	p.position = pivot
	parent.add_child(p)
	Models.box(p, Vector3(w, l1 + 0.06, w), Color.WHITE, Vector3(0, -l1 * 0.5, 0), Vector3.ZERO, m1)
	var j := Node3D.new()
	j.position = Vector3(0, -l1, 0)
	p.add_child(j)
	var top := l2 - end_len
	Models.box(j, Vector3(w * 0.96, top + 0.06, w * 0.96), Color.WHITE, Vector3(0, -top * 0.5, 0), Vector3.ZERO, m2)
	Models.box(j, Vector3(w * 1.02, end_len, w * (1.2 if foot else 1.0)), Color.WHITE, Vector3(0, -l2 + end_len * 0.5, -0.08 if foot else 0.0), Vector3.ZERO, end_mat)
	return [p, j]

## Фонарик на каске (F)
func toggle_headlamp() -> void:
	lamp_on = not lamp_on
	Sfx.play("click", global_position, -4.0, 1.4 if lamp_on else 1.0)
	_apply_lamp()

func _apply_lamp() -> void:
	if not headlamp:
		headlamp = SpotLight3D.new()
		headlamp.top_level = true
		headlamp.light_color = Color(1.0, 0.95, 0.86)
		headlamp.light_energy = 6.0
		headlamp.spot_range = 75.0
		headlamp.spot_angle = 24.0
		headlamp.spot_angle_attenuation = 1.6
		headlamp.spot_attenuation = 0.9
		headlamp.shadow_enabled = true
		headlamp.shadow_bias = 0.05
		headlamp.light_volumetric_fog_energy = 0.6
		add_child(headlamp)
	headlamp.visible = lamp_on
	if lamp_mat:
		lamp_mat.albedo_color = Color8(255, 246, 210) if lamp_on else Color8(120, 118, 105)

func _update_headlamp() -> void:
	if not lamp_on or not headlamp or not camera_rig:
		return
	var cam := camera_rig.cam
	var fwd := -cam.global_basis.z
	var from: Vector3
	if camera_rig.first_person:
		from = cam.global_position + cam.global_basis.y * 0.35 + cam.global_basis.x * 0.15
	else:
		from = head.global_transform * Vector3(0, 1.55, -0.85)
	headlamp.global_position = from
	if absf(fwd.dot(Vector3.UP)) < 0.99:
		headlamp.look_at(from + fwd, Vector3.UP)

func _limb(parent: Node3D, pivot: Vector3, size: Vector3, top_mat: Material, end_mat: Material, end_len: float) -> Node3D:
	var p := Node3D.new()
	p.position = pivot
	parent.add_child(p)
	var end_h := size.y * 0.25 if end_len == 0.0 else end_len
	Models.box(p, Vector3(size.x, size.y - end_h, size.z), Color.WHITE, Vector3(0, -(size.y - end_h) * 0.5, 0), Vector3.ZERO, top_mat)
	Models.box(p, Vector3(size.x * 1.02, end_h, size.z * (1.15 if end_len > 0.0 else 1.0)), Color.WHITE, Vector3(0, -size.y + end_h * 0.5, -0.06 if end_len > 0.0 else 0.0), Vector3.ZERO, end_mat)
	return p

func refresh_tool() -> void:
	if tool_node:
		tool_node.queue_free()
	tool_node = ToolModels.build(GameState.data["tool_tier"])
	hand_r.add_child(tool_node)
	_body_layer(tool_node)
	if viewmodel:
		viewmodel.refresh_tool()

func set_detector(on: bool) -> void:
	detector_on = on
	if detector_node:
		detector_node.queue_free()
		detector_node = null
	if on:
		detector_node = ToolModels.detector(GameState.data["detector_tier"])
		hand_l.add_child(detector_node)
		_body_layer(detector_node)
	if viewmodel:
		viewmodel.set_detector(on)

func refresh_bag() -> void:
	if pack_node:
		pack_node.queue_free()
		pack_node = null
	if cart_node:
		cart_node.queue_free()
		cart_node = null
	var bag := Config.bag_def(GameState.data["bag_tier"])
	if bag["kind"] == "pack":
		pack_node = Node3D.new()
		torso.add_child(pack_node)
		var size: Vector3 = bag["size"]
		pack_node.position = Vector3(0, 1.05, 0.5 + size.z * 0.5)
		pack_node.add_child(BagModels.pack(bag))
		# камешки торчат из рюкзака, когда он наполняется
		var stones := Node3D.new()
		stones.name = "Stones"
		pack_node.add_child(stones)
		for i in 5:
			Models.rock(stones, 0.25 + randf() * 0.15, Color8(130, 120, 110), Vector3(randf_range(-0.4, 0.4) * size.x, size.y * 0.5, randf_range(-0.3, 0.3) * size.z), i + 3)
		stones.visible = false
		_body_layer(pack_node)
	else:
		cart_node = _build_cart(bag)
		get_parent().add_child.call_deferred(cart_node)
		cart_pos = global_position + global_transform.basis.z * 5.0

func _build_cart(bag: Dictionary) -> Node3D:
	return BagModels.cart(bag)

func update_bag_fill(frac: float) -> void:
	var n: Node3D = null
	if pack_node:
		n = pack_node.get_node_or_null("Stones")
	elif cart_node:
		n = cart_node.find_child("Stones", true, false)
	if n:
		n.visible = frac > 0.05
		n.scale = Vector3.ONE * (0.6 + frac * 0.6)

# ----------------------------------------------------------------------
# Удар
# ----------------------------------------------------------------------
func swing(style: String, target: Vector3, cooldown: float) -> void:
	swing_style = style
	swing_t = 0.0
	swing_len = clampf(cooldown * 0.95, 0.12, 0.6)
	if style in ["beam", "gravity"]:
		swing_len = maxf(cooldown, 0.25)
	look_toward(target)
	if viewmodel:
		viewmodel.swing(style, swing_len)

func look_toward(target: Vector3) -> void:
	var d := target - global_position
	d.y = 0
	if d.length() > 0.3:
		target_yaw = atan2(-d.x, -d.z)
		aim_lock_t = 0.6

## Момент удара (доля анимации), когда воронка появляется
func impact_fraction(style: String) -> float:
	match style:
		"chop": return 0.45
		"slam": return 0.5
		"throw": return 0.4
		"punch": return 0.35
	return 0.1

# ----------------------------------------------------------------------
# Движение
# ----------------------------------------------------------------------
func _set_capsule(h: float) -> void:
	body_shape.height = h
	body_cs.position = Vector3(0, h * 0.5, 0)

## Можно ли встать: над головой нет потолка
func _can_stand() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.95
	cap.height = STAND_H - CROUCH_H + 1.9
	q.shape = cap
	q.transform = Transform3D(Basis(), global_position + Vector3(0, CROUCH_H + (STAND_H - CROUCH_H) * 0.5 + 0.05, 0))
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	return space.intersect_shape(q, 1).is_empty()

func _physics_process(delta: float) -> void:
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	if not is_on_floor():
		velocity.y -= g * delta
	var dir := Vector3.ZERO
	if input_enabled:
		var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if camera_rig:
			var yaw: float = camera_rig.yaw
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var right := Vector3(cos(yaw), 0, -sin(yaw))
			dir = (right * iv.x - fwd * iv.y)
			if dir.length() > 1.0:
				dir = dir.normalized()
		var want_crouch := Input.is_action_pressed("crouch")
		if want_crouch != crouching:
			if want_crouch or _can_stand():
				crouching = want_crouch
				_set_capsule(CROUCH_H if crouching else STAND_H)
		if Input.is_action_just_pressed("jump") and is_on_floor():
			if crouching and _can_stand():
				crouching = false
				_set_capsule(STAND_H)
			if not crouching:
				velocity.y = JUMP_VELOCITY
				Sfx.play("jump", global_position, -6.0)
	var spd := GameState.walk_speed()
	var frac := GameState.bag_count() / maxf(GameState.capacity(), 1.0)
	spd *= 1.0 - float(Config.speed["full_bag_slowdown"]) * clampf(frac, 0.0, 1.0)
	if carrying:
		spd *= float(Config.pebble["carry_slow"])
	if crouching:
		spd *= 0.45
	var hv := Vector3(velocity.x, 0, velocity.z)
	var want := dir * spd
	hv = hv.move_toward(want, ACCEL * delta * (1.0 if is_on_floor() else 0.45))
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	if global_position.y < -30.0:
		global_position = Config.mountain["spawn_pos"] + Vector3(0, 3, 0)
		velocity = Vector3.ZERO
	if dir.length() > 0.1 and aim_lock_t <= 0.0:
		target_yaw = atan2(-dir.x, -dir.z)
	if is_on_floor() and not was_on_floor:
		land_squash = clampf(-last_vy / 60.0, 0.15, 1.0)
		Sfx.play("step", global_position, -4.0)
		if camera_rig:
			camera_rig.add_landing(-last_vy)
	was_on_floor = is_on_floor()
	last_vy = velocity.y

func _process(delta: float) -> void:
	aim_lock_t -= delta
	if camera_rig and camera_rig.first_person:
		target_yaw = camera_rig.yaw
	face_yaw = lerp_angle(face_yaw, target_yaw, 1.0 - exp(-delta * 14.0))
	model.rotation.y = face_yaw
	_animate(delta)
	_update_cart(delta)
	_update_headlamp()

func _animate(delta: float) -> void:
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var on_floor := is_on_floor()
	var moving := hspeed > 1.0 and on_floor
	if moving:
		var prev := walk_phase
		walk_phase += delta * hspeed * 0.55
		if int(prev / PI) != int(walk_phase / PI):
			Sfx.play("step", global_position, -10.0, randf_range(0.9, 1.1))
	else:
		walk_phase = lerpf(walk_phase, round(walk_phase / PI) * PI, 1.0 - exp(-delta * 10.0))
	var amp := clampf(hspeed / 16.0, 0.0, 1.3) * 0.8
	var ph := walk_phase
	var sw := sin(ph)
	var leg_a := sw * amp
	var t := Time.get_ticks_msec() / 1000.0
	var kk := 1.0 - exp(-delta * 18.0)
	crouch_amt = move_toward(crouch_amt, 1.0 if crouching else 0.0, delta * 7.0)
	land_squash = move_toward(land_squash, 0.0, delta * 3.5)
	var ca := crouch_amt
	# шаг: бедро качается, колено сгибается, пока нога идёт вперёд по воздуху
	var bend := ca * 1.05 + land_squash * 0.45
	var hip_l := leg_a + bend
	var hip_r := -leg_a + bend
	var kn_l := maxf(0.0, cos(ph)) * amp * 1.6 + 0.06 + bend * 2.0
	var kn_r := maxf(0.0, -cos(ph)) * amp * 1.6 + 0.06 + bend * 2.0
	if not on_floor:
		# в прыжке: одна нога поджата, другая чуть назад
		var up := clampf(velocity.y / 30.0, -1.0, 1.0)
		hip_l = 0.75 + up * 0.2
		kn_l = 1.2
		hip_r = -0.15
		kn_r = 0.55 + maxf(up, 0.0) * 0.3
	leg_l.rotation.x = lerpf(leg_l.rotation.x, hip_l, kk)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, hip_r, kk)
	knee_l.rotation.x = lerpf(knee_l.rotation.x, -kn_l, kk)
	knee_r.rotation.x = lerpf(knee_r.rotation.x, -kn_r, kk)
	# высота таза: при сгибе ног корпус опускается; при ходьбе — пружинит
	var hip_h := 2.0 * cos(bend)
	var walk_bob := (absf(cos(ph)) - 0.5) * amp * 0.32
	var breath := sin(t * 1.7) * 0.035
	leg_l.position.y = hip_h
	leg_r.position.y = hip_h
	torso.position.y = hip_h + walk_bob + breath * 0.5
	torso.rotation.x = lerpf(torso.rotation.x, -amp * 0.16 - ca * 0.35 - land_squash * 0.25, kk)
	torso.rotation.z = sw * amp * 0.06
	# голова смотрит вперёд, гасит качку корпуса; в покое иногда оглядывается
	idle_t += delta
	var look := 0.0
	if amp < 0.05 and swing_t >= 1.0:
		look = sin(idle_t * 0.35) * 0.25 * smoothstep(0.6, 1.0, sin(idle_t * 0.13))
	head.rotation.y = lerpf(head.rotation.y, -torso.rotation.y * 0.8 + look, kk)
	head.rotation.x = sin(ph * 2.0) * amp * 0.05 + breath * 0.3
	head.rotation.z = -torso.rotation.z * 0.7
	# руки
	var arm_l_x := -leg_a * 0.8
	var arm_r_x := leg_a * 0.8
	var arm_r_z := 0.0
	var arm_l_z := 0.0
	if carrying:
		arm_l_x = PI * 0.95
		arm_r_x = PI * 0.95
		arm_l_z = 0.25
		arm_r_z = -0.25
	elif detector_on:
		arm_l_x = 0.7
	if swing_t < 1.0:
		swing_t = minf(swing_t + delta / swing_len, 1.0)
		var s := swing_t
		match swing_style:
			"punch":
				arm_r_x = (sin(s * PI)) * 1.6
				torso.rotation.y = -sin(s * PI) * 0.25
			"chop":
				if s < 0.4:
					arm_r_x = lerpf(0.3, 2.9, ease(s / 0.4, 0.5))
				elif s < 0.55:
					arm_r_x = lerpf(2.9, 0.55, (s - 0.4) / 0.15)
				else:
					arm_r_x = lerpf(0.55, 0.2, (s - 0.55) / 0.45)
				arm_l_x = arm_r_x * 0.6
				torso.rotation.x = -0.15 + (0.25 if s > 0.45 and s < 0.7 else 0.0)
			"rapid":
				arm_r_x = 1.0 + sin(t * 60.0) * 0.06
				arm_l_x = 1.0 + sin(t * 60.0 + 1.0) * 0.06
				arm_r_z = 0.25
				arm_l_z = -0.25
			"slam":
				if s < 0.45:
					arm_r_x = lerpf(0.5, 2.6, ease(s / 0.45, 0.5))
				elif s < 0.6:
					arm_r_x = lerpf(2.6, 0.7, (s - 0.45) / 0.15)
				else:
					arm_r_x = 0.7
				arm_l_x = arm_r_x
				arm_r_z = 0.2
				arm_l_z = -0.2
			"throw":
				if s < 0.35:
					arm_r_x = lerpf(0.0, -1.0, s / 0.35)
				elif s < 0.5:
					arm_r_x = lerpf(-1.0, 2.6, (s - 0.35) / 0.15)
				else:
					arm_r_x = lerpf(2.6, 0.3, (s - 0.5) / 0.5)
			"beam", "gravity", "blackhole":
				arm_r_x = PI / 2
				arm_l_x = PI / 2 * 0.9
				arm_l_z = -0.35
	else:
		torso.rotation.y = lerpf(torso.rotation.y, -sw * amp * 0.2, delta * 10.0)
	var k := 1.0 - exp(-delta * 25.0)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, arm_r_x, k if swing_t >= 1.0 else 1.0)
	arm_l.rotation.x = lerpf(arm_l.rotation.x, arm_l_x, k)
	arm_r.rotation.z = lerpf(arm_r.rotation.z, arm_r_z, k)
	arm_l.rotation.z = lerpf(arm_l.rotation.z, arm_l_z, k)
	# локти: при ходьбе руки согнуты и «работают», в ударах — по стилю
	var el_r := 0.2 + amp * (0.35 + 0.35 * maxf(sw, 0.0))
	var el_l := 0.2 + amp * (0.35 + 0.35 * maxf(-sw, 0.0))
	if not on_floor:
		el_r = 0.7
		el_l = 0.7
	if swing_t < 1.0:
		match swing_style:
			"punch": el_r = 1.5 * (1.0 - sin(swing_t * PI))
			"chop", "slam": el_r = 0.35
			"rapid":
				el_r = 1.3
				el_l = 1.3
			"throw": el_r = 0.9 if swing_t < 0.35 else 0.15
			"beam", "gravity", "blackhole":
				el_r = 0.05
				el_l = 0.05
	if carrying:
		el_r = 0.15
		el_l = 0.15
	elif detector_on:
		el_l = 0.9
	elbow_r.rotation.x = lerpf(elbow_r.rotation.x, el_r, k)
	elbow_l.rotation.x = lerpf(elbow_l.rotation.x, el_l, k)
	if swing_t >= 1.0 and not carrying and not detector_on:
		arm_l.rotation.z = lerpf(arm_l.rotation.z, 0.06 + breath * 0.3, k)
		arm_r.rotation.z = lerpf(arm_r.rotation.z, -0.06 - breath * 0.3, k)
	# инструменты держатся по-разному
	if tool_node:
		match swing_style if swing_t < 1.0 else "idle":
			"rapid":
				tool_node.rotation.x = -1.0
				tool_node.position = Vector3(randf_range(-0.04, 0.04), 0, randf_range(-0.04, 0.04))
			"beam", "gravity", "blackhole":
				tool_node.rotation.x = 0.0
				tool_node.position = Vector3.ZERO
			_:
				tool_node.rotation.x = lerpf(tool_node.rotation.x, 0.25 + cos(ph) * amp * 0.12, k)
				tool_node.rotation.z = sw * amp * 0.12
				tool_node.position = Vector3.ZERO

func _update_cart(delta: float) -> void:
	if not cart_node or not cart_node.is_inside_tree():
		return
	var behind := global_position + Vector3(sin(face_yaw), 0, cos(face_yaw)) * 6.0
	cart_pos = cart_pos.lerp(behind, 1.0 - exp(-delta * 4.0))
	var bag := Config.bag_def(GameState.data["bag_tier"])
	var y := cart_pos.y
	if bag["kind"] != "airship":
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(cart_pos + Vector3(0, 12, 0), cart_pos + Vector3(0, -30, 0), 1)
		var hit := space.intersect_ray(q)
		y = hit["position"].y if not hit.is_empty() else global_position.y
	else:
		y = global_position.y + sin(Time.get_ticks_msec() / 700.0) * 0.4
	cart_node.global_position = Vector3(cart_pos.x, lerpf(cart_node.global_position.y, y, 1.0 - exp(-delta * 10.0)), cart_pos.z)
	var d := global_position - cart_node.global_position
	d.y = 0
	if d.length() > 0.5:
		cart_node.rotation.y = lerp_angle(cart_node.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-delta * 6.0))

func _exit_tree() -> void:
	if cart_node and is_instance_valid(cart_node):
		cart_node.queue_free()

func set_carry(on: bool) -> void:
	carrying = on
	if carry_node:
		carry_node.queue_free()
		carry_node = null
	if on:
		carry_node = Node3D.new()
		torso.add_child(carry_node)
		carry_node.position = Vector3(0, 5.2, 0)
		var p := Models.ball(carry_node, 0.9, Color8(255, 225, 130), Vector3.ZERO, 12, Models.mat(Color8(255, 225, 130), 0.2, 0.3, 1.6))
		p.scale = Vector3(1.1, 0.8, 0.95)
		var l := OmniLight3D.new()
		l.light_color = Color8(255, 225, 130)
		l.light_energy = 2.0
		l.omni_range = 14.0
		carry_node.add_child(l)
		var beam := Models.cyl(carry_node, 0.5, 0.5, 60.0, Color.WHITE, Vector3(0, 31.0, 0), Vector3.ZERO, 8, Models.glow_mat(Color8(255, 235, 150), 1.5, 0.25))
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body_layer(carry_node)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.layers = 1   # луч над головой видно всегда
	if viewmodel:
		viewmodel.set_carry(on)
