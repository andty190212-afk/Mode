extends Node3D
class_name CameraRig
## Камера от третьего лица: ПКМ — вращать, колесо — приблизить. Тряска от ударов.

var target: Node3D
var yaw := 0.6
var pitch := -0.35
var distance := 22.0
var want_distance := 22.0
var arm: SpringArm3D
var cam: Camera3D
var trauma := 0.0
var rotating := false
var saved_mouse := Vector2.ZERO
var noise := FastNoiseLite.new()
var shake_time := 0.0

func _ready() -> void:
	arm = SpringArm3D.new()
	arm.collision_mask = 1 | 8
	arm.margin = 0.6
	var sh := SphereShape3D.new()
	sh.radius = 0.6
	arm.shape = sh
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.2
	cam.far = 1600.0
	arm.add_child(cam)
	noise.frequency = 2.0

func add_trauma(a: float) -> void:
	trauma = clampf(trauma + a, 0.0, 1.2)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				rotating = true
				saved_mouse = get_viewport().get_mouse_position()
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				rotating = false
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				Input.warp_mouse(saved_mouse)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			want_distance = maxf(want_distance * 0.88, 6.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			want_distance = minf(want_distance * 1.12, 80.0)
	elif event is InputEventMouseMotion and rotating:
		var sens := 0.0045 * float(GameState.setting("mouse_sens"))
		yaw -= event.relative.x * sens
		var inv := -1.0 if GameState.setting("invert_y") else 1.0
		pitch = clampf(pitch - event.relative.y * sens * inv, -1.35, 0.6)

func release_mouse() -> void:
	if rotating:
		rotating = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	# поворот клавишами (стрелки) для тех, кому удобнее
	var turn := Input.get_axis("cam_left", "cam_right")
	yaw -= turn * delta * 2.2
	if target:
		var to := target.global_position + Vector3(0, 4.2, 0)
		global_position = global_position.lerp(to, 1.0 - exp(-delta * 16.0))
	rotation = Vector3(pitch, yaw, 0)
	distance = lerpf(distance, want_distance, 1.0 - exp(-delta * 10.0))
	arm.spring_length = distance
	# тряска
	trauma = maxf(trauma - delta * 1.6, 0.0)
	shake_time += delta * 30.0
	var s := trauma * trauma
	cam.h_offset = noise.get_noise_2d(shake_time, 0.0) * s * 1.2
	cam.v_offset = noise.get_noise_2d(0.0, shake_time) * s * 1.2
	cam.rotation.z = noise.get_noise_2d(shake_time, shake_time) * s * 0.06
