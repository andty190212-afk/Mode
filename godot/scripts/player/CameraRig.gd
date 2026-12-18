extends Node3D
class_name CameraRig
## Камера: от первого лица (по умолчанию) или от третьего (V). Мышь захвачена — крутишь взглядом.
## Покачивание при ходьбе, тряска от ударов, плавное приседание глаз на ступеньках.

const EYE_HEIGHT := 4.35
const BODY_LAYER := 2       # слой, на котором нарисовано тело игрока (в 1-м лице камера его не видит)

var target: Node3D
var yaw := 0.6
var pitch := -0.1
var first_person := true
var distance := 14.0
var want_distance := 14.0
var arm: SpringArm3D
var cam: Camera3D
var trauma := 0.0
var rotating := true         # совместимость: взгляд всегда управляется мышью
var noise := FastNoiseLite.new()
var shake_time := 0.0
var eye_y := 0.0
var bob_phase := 0.0
var bob_amount := 0.0
var fov_kick := 0.0
var land_dip := 0.0
var mouse_enabled := true    # false, когда открыто окно интерфейса

func _ready() -> void:
	arm = SpringArm3D.new()
	arm.collision_mask = 1 | 8
	arm.margin = 0.5
	var sh := SphereShape3D.new()
	sh.radius = 0.5
	arm.shape = sh
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = float(GameState.setting("fov"))
	cam.near = 0.06
	cam.far = 1800.0
	arm.add_child(cam)
	noise.frequency = 2.0
	set_first_person(str(GameState.setting("view")) != "tp")

func set_first_person(on: bool) -> void:
	first_person = on
	# тело игрока видно только в виде от 3-го лица (тень отбрасывает всегда)
	cam.cull_mask = 0xFFFFF & ~(1 << (BODY_LAYER - 1)) if on else 0xFFFFF
	if target and target.has_method("on_view_changed"):
		target.on_view_changed(on)

func add_trauma(a: float) -> void:
	trauma = clampf(trauma + a, 0.0, 1.2)

func add_landing(v: float) -> void:
	land_dip = clampf(v / 60.0, 0.0, 0.6)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and mouse_enabled:
		var sens := 0.0026 * float(GameState.setting("mouse_sens"))
		yaw -= event.relative.x * sens
		var inv := -1.0 if GameState.setting("invert_y") else 1.0
		pitch = clampf(pitch - event.relative.y * sens * inv, -1.5, 1.45)
	elif event is InputEventMouseButton and event.pressed and not first_person:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			want_distance = maxf(want_distance * 0.88, 6.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			want_distance = minf(want_distance * 1.12, 60.0)

## Захват мыши: в игре курсор спрятан, в меню — виден
func set_mouse_enabled(on: bool) -> void:
	mouse_enabled = on
	if DisplayServer.get_name() == "headless":
		return
	var want := Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on and not get_window().has_focus():
		return
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func release_mouse() -> void:
	set_mouse_enabled(false)

## Направление взгляда (вперёд)
func forward() -> Vector3:
	return -cam.global_basis.z

func _process(delta: float) -> void:
	var turn := Input.get_axis("cam_left", "cam_right")
	yaw -= turn * delta * 2.2
	cam.fov = lerpf(cam.fov, float(GameState.setting("fov")) + fov_kick, 1.0 - exp(-delta * 8.0))
	if target:
		var tp := target.global_position
		# глаза догоняют ступеньки плавно, но не отстают при прыжке
		var crouch: float = target.crouch_amt if "crouch_amt" in target else 0.0
		var want_eye := tp.y + EYE_HEIGHT - crouch * 1.9
		if absf(want_eye - eye_y) > 6.0:
			eye_y = want_eye
		eye_y = lerpf(eye_y, want_eye, 1.0 - exp(-delta * 22.0))
		global_position = Vector3(tp.x, eye_y, tp.z)
		# покачивание от ходьбы
		var v: Vector3 = target.velocity if "velocity" in target else Vector3.ZERO
		var hs := Vector2(v.x, v.z).length()
		var on_floor: bool = target.is_on_floor() if target.has_method("is_on_floor") else true
		bob_amount = lerpf(bob_amount, clampf(hs / 22.0, 0.0, 1.0) if on_floor else 0.0, 1.0 - exp(-delta * 8.0))
		bob_phase += delta * (4.0 + hs * 0.36)
	land_dip = lerpf(land_dip, 0.0, 1.0 - exp(-delta * 7.0))
	rotation = Vector3(pitch, yaw, 0)
	if first_person:
		arm.spring_length = 0.0
		distance = 0.0
	else:
		distance = lerpf(distance, want_distance, 1.0 - exp(-delta * 10.0))
		arm.spring_length = distance
	# тряска + покачивание
	trauma = maxf(trauma - delta * 1.6, 0.0)
	shake_time += delta * 30.0
	var s := trauma * trauma
	var bob := bob_amount * (0.18 if first_person else 0.0)
	cam.h_offset = noise.get_noise_2d(shake_time, 0.0) * s * (0.5 if first_person else 1.2) + sin(bob_phase) * bob * 0.6
	cam.v_offset = noise.get_noise_2d(0.0, shake_time) * s * (0.5 if first_person else 1.2) - absf(cos(bob_phase)) * bob - land_dip
	cam.rotation.z = noise.get_noise_2d(shake_time, shake_time) * s * 0.05 + sin(bob_phase) * bob * 0.02
	if not first_person:
		cam.h_offset += 1.7   # вид из-за плеча
