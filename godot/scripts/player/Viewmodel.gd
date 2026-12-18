extends Node3D
class_name Viewmodel
## Руки и инструмент перед камерой (вид от первого лица): покачивание, удары, отдача, смена инструмента.

const TOOL_SCALE := 0.34
const VM_SCALE := 0.62     # всё, что в руках, чуть меньше — не загораживает обзор

var right: Node3D        # точка качания правой руки
var right_arm: Node3D
var grip: Node3D         # кисть, к ней крепится инструмент
var left: Node3D
var left_grip: Node3D
var tool_node: Node3D
var detector_node: Node3D
var carry_node: Node3D
var style := "punch"
var swing_t := 1.0
var swing_len := 0.3
var equip_t := 1.0
var sway := Vector2.ZERO
var last_yaw := 0.0
var last_pitch := 0.0
var walk_phase := 0.0
var walk_amt := 0.0
var detector_on := false
var carrying := false
var rapid_hold := 0.0

func _ready() -> void:
	var sleeve := Models.mat(Color8(52, 104, 182), 0.85)
	var glove := Models.mat(Color8(126, 86, 54), 0.7)
	var cuff := Models.mat(Color8(220, 140, 40), 0.8)
	# правая рука: рукав, манжета, перчатка
	right = Node3D.new()
	right.position = Vector3(0.56, -0.5, -0.72)
	add_child(right)
	right.scale = Vector3.ONE * VM_SCALE
	right_arm = Node3D.new()
	right.add_child(right_arm)
	_arm(right_arm, sleeve, cuff, 1.0)
	grip = Node3D.new()
	right_arm.add_child(grip)
	_fist(grip, glove)
	# левая рука (появляется с искателем или камешком)
	left = Node3D.new()
	left.position = Vector3(-0.55, -0.55, -0.78)
	add_child(left)
	left.scale = Vector3.ONE * VM_SCALE
	_arm(left, sleeve, cuff, -1.0)
	left_grip = Node3D.new()
	left.add_child(left_grip)
	_fist(left_grip, glove)
	left.visible = false
	_no_shadows(self)
	refresh_tool()

func _arm(parent: Node3D, sleeve: Material, cuff: Material, side: float) -> void:
	var fore := Models.cyl(parent, 0.15, 0.19, 1.25, Color.WHITE, Vector3(0.08 * side, -0.1, 0.72), Vector3(PI / 2 + 0.12, 0.12 * side, 0), 10, sleeve)
	fore.name = "Sleeve"
	Models.cyl(parent, 0.165, 0.165, 0.12, Color.WHITE, Vector3(0.02 * side, -0.03, 0.16), Vector3(PI / 2 + 0.12, 0.12 * side, 0), 10, cuff)

func _fist(parent: Node3D, glove: Material) -> void:
	var palm := Models.ball(parent, 0.17, Color.WHITE, Vector3(0, 0, -0.02), 10, glove)
	palm.scale = Vector3(1.0, 1.05, 1.15)
	# пальцы обхватывают рукоять
	for i in 4:
		var f := Models.ball(parent, 0.065, Color.WHITE, Vector3(-0.1 + i * 0.065, 0.1 - i * 0.012, -0.13), 6, glove)
		f.scale = Vector3(0.9, 1.0, 1.3)
	var th := Models.ball(parent, 0.06, Color.WHITE, Vector3(-0.15, 0.06, -0.02), 6, glove)
	th.scale = Vector3(1.0, 1.0, 1.6)

func _no_shadows(n: Node) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(c as GeometryInstance3D).extra_cull_margin = 4.0

## Как держать инструмент: базис, где ось рукояти (-Y инструмента) смотрит в handle, рабочая сторона (-Z) — в work
static func _hold_basis(handle: Vector3, work: Vector3) -> Basis:
	var y := -handle.normalized()
	var z := -(work - y * work.dot(y)).normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)

func _is_gun(s: String) -> bool:
	return s in ["rapid", "beam", "gravity", "blackhole"]

func refresh_tool() -> void:
	if tool_node:
		tool_node.queue_free()
		tool_node = null
	var tier: int = GameState.data["tool_tier"]
	style = GameState.tool()["style"]
	tool_node = ToolModels.build(tier)
	grip.add_child(tool_node)
	var b: Basis
	match style:
		"rapid":
			b = _hold_basis(Vector3(-0.1, -0.55, -1.0), Vector3.UP)
		"beam", "gravity", "blackhole":
			b = _hold_basis(Vector3(-0.08, -0.12, -1.0), Vector3.UP)
		"slam":
			b = _hold_basis(Vector3(-0.2, 0.75, -0.65), Vector3(0, -0.3, -1))
		"throw":
			b = _hold_basis(Vector3(-0.1, 0.9, -0.3), Vector3(0, 0, -1))
		_:
			if tier == 4:
				# кирка: голова поперёк взгляда — видно силуэт
				b = _hold_basis(Vector3(-0.22, 0.9, -0.35), Vector3(-1.0, 0.15, -0.35))
			else:
				b = _hold_basis(Vector3(-0.22, 0.85, -0.5), Vector3(0, -0.35, -1))
	var s := TOOL_SCALE * (0.75 if style in ["slam"] else 1.0)
	tool_node.transform = Transform3D(b.scaled(Vector3.ONE * s), Vector3(0, 0.02, -0.05))
	if style in ["beam", "gravity", "blackhole", "rapid"]:
		tool_node.position = Vector3(-0.02, 0.12, 0.0)
	_no_shadows(tool_node)
	equip_t = 0.0

func set_detector(on: bool) -> void:
	detector_on = on
	if detector_node:
		detector_node.queue_free()
		detector_node = null
	if on:
		detector_node = ToolModels.detector(GameState.data["detector_tier"])
		left_grip.add_child(detector_node)
		detector_node.transform = Transform3D(_hold_basis(Vector3(0.15, -0.35, -1.0), Vector3(0, 1, 0)).scaled(Vector3.ONE * 0.38), Vector3.ZERO)
		_no_shadows(detector_node)
	_update_left()

func set_carry(on: bool) -> void:
	carrying = on
	if carry_node:
		carry_node.queue_free()
		carry_node = null
	if on:
		carry_node = Node3D.new()
		carry_node.position = Vector3(0, -0.62, -1.15)
		add_child(carry_node)
		carry_node.scale = Vector3.ONE * 0.8
		var p := Models.ball(carry_node, 0.36, Color8(255, 225, 130), Vector3.ZERO, 14, Models.mat(Color8(255, 225, 130), 0.2, 0.3, 1.4))
		p.scale = Vector3(1.1, 0.8, 0.95)
		var l := OmniLight3D.new()
		l.light_color = Color8(255, 225, 130)
		l.light_energy = 0.8
		l.omni_range = 4.0
		carry_node.add_child(l)
		_no_shadows(carry_node)
	_update_left()

func _update_left() -> void:
	left.visible = detector_on or carrying
	if detector_node:
		detector_node.visible = not carrying

func swing(s: String, length: float) -> void:
	style = s
	swing_t = 0.0
	swing_len = length
	if s == "rapid":
		rapid_hold = 0.25

func _process(delta: float) -> void:
	var cam := get_parent() as Node3D
	var rig: CameraRig = cam.get_parent().get_parent() as CameraRig if cam else null
	var t := Time.get_ticks_msec() / 1000.0
	# инерция при повороте взгляда
	if rig:
		var dyaw := wrapf(rig.yaw - last_yaw, -PI, PI)
		var dp := rig.pitch - last_pitch
		last_yaw = rig.yaw
		last_pitch = rig.pitch
		sway = sway.lerp(Vector2(clampf(dyaw * 2.2, -0.12, 0.12), clampf(-dp * 2.2, -0.1, 0.1)), 1.0 - exp(-delta * 10.0))
		walk_amt = rig.bob_amount
		walk_phase = rig.bob_phase
	else:
		sway = sway.lerp(Vector2.ZERO, 1.0 - exp(-delta * 6.0))
	var bob := Vector3(sin(walk_phase) * 0.035, -absf(cos(walk_phase)) * 0.045, 0.0) * walk_amt
	var breathe := Vector3(0, sin(t * 1.6) * 0.008, 0)
	var base := Vector3(0.56, -0.5, -0.72) + bob + breathe + Vector3(sway.x * 0.6, sway.y * 0.6, 0)
	var rot := Vector3(0, sway.x * 0.8, 0)
	var off := Vector3.ZERO
	var tool_visible := true
	# смена инструмента: рука выезжает снизу
	if equip_t < 1.0:
		equip_t = minf(equip_t + delta * 3.0, 1.0)
		var e := 1.0 - ease(equip_t, 0.4)
		off.y -= e * 0.7
		rot.x -= e * 0.8
	if swing_t < 1.0:
		swing_t = minf(swing_t + delta / maxf(swing_len, 0.05), 1.0)
		var s := swing_t
		match style:
			"punch":
				var k := sin(s * PI)
				off += Vector3(-0.18 * k, 0.08 * k, -0.5 * k)
				rot.x += 0.25 * k
			"chop":
				if s < 0.4:
					var a := ease(s / 0.4, 0.5)
					rot.x += 0.75 * a
					off += Vector3(0.04, 0.16, 0.12) * a
				elif s < 0.52:
					var a := (s - 0.4) / 0.12
					rot.x += lerpf(0.75, -1.15, a)
					off += Vector3(0.04, 0.16, 0.12).lerp(Vector3(-0.1, -0.08, -0.32), a)
				else:
					var a := ease((s - 0.52) / 0.48, 0.6)
					rot.x += lerpf(-1.15, 0.0, a)
					off += Vector3(-0.1, -0.08, -0.32).lerp(Vector3.ZERO, a)
			"slam":
				if s < 0.45:
					var a := ease(s / 0.45, 0.5)
					rot.x += 0.6 * a
					off += Vector3(-0.1, 0.25, 0.1) * a
				elif s < 0.6:
					var a := (s - 0.45) / 0.15
					rot.x += lerpf(0.6, -1.0, a)
					off += Vector3(-0.1, 0.25, 0.1).lerp(Vector3(-0.2, -0.15, -0.35), a)
				else:
					var a := ease((s - 0.6) / 0.4, 0.6)
					rot.x += lerpf(-1.0, 0.0, a)
					off += Vector3(-0.2, -0.15, -0.35).lerp(Vector3.ZERO, a)
			"throw":
				if s < 0.35:
					var a := ease(s / 0.35, 0.5)
					off += Vector3(0.1, 0.2, 0.35) * a
					rot.x += 0.7 * a
				elif s < 0.5:
					var a := (s - 0.35) / 0.15
					off += Vector3(0.1, 0.2, 0.35).lerp(Vector3(-0.15, 0.05, -0.55), a)
					rot.x += lerpf(0.7, -0.9, a)
				else:
					var a := ease((s - 0.5) / 0.5, 0.6)
					off += Vector3(-0.15, 0.05, -0.55).lerp(Vector3.ZERO, a)
					rot.x += lerpf(-0.9, 0.0, a)
					tool_visible = s > 0.85
			"beam", "gravity", "blackhole":
				var k := exp(-s * 6.0)
				off += Vector3(0, 0.03, 0.14) * k
				rot.x += 0.12 * k
	# отбойный молоток трясётся, пока держишь
	rapid_hold = maxf(rapid_hold - delta, 0.0)
	if style == "rapid" and rapid_hold > 0.0:
		off += Vector3(randf_range(-0.015, 0.015), randf_range(-0.015, 0.015), randf_range(-0.02, 0.02))
		rot.z += randf_range(-0.03, 0.03)
	if carrying:
		off.y -= 0.9
		tool_visible = false
	right.position = base + off
	right.rotation = rot
	if tool_node:
		tool_node.visible = tool_visible
	var lb := Vector3(-0.55, -0.55, -0.78) + bob * Vector3(-1, 1, 1) + breathe + Vector3(sway.x * 0.6, sway.y * 0.6, 0)
	if carrying:
		lb = Vector3(-0.32, -0.7, -0.95) + bob + breathe
	left.position = lb
	left.rotation = Vector3(0.1 if carrying else 0.0, sway.x * 0.8, 0)
	if carry_node:
		carry_node.position = Vector3(0, -0.62, -1.15) + bob + breathe + Vector3(sway.x * 0.5, sway.y * 0.5, 0)
		carry_node.rotation = Vector3(0, t * 0.6, 0)
