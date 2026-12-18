extends Node3D
class_name Fx
## Визуальные эффекты: пыль, искры, всплывающие числа, волны.

var _quad_cache := {}
var camera_rig: Node   # для тряски

func _particle_mesh(color: Color, glow: bool) -> QuadMesh:
	var key := color.to_html() + str(glow)
	if _quad_cache.has(key):
		return _quad_cache[key]
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Models.soft_puff()
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 3.0
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = m
	_quad_cache[key] = qm
	return qm

func _burst(pos: Vector3, color: Color, amount: int, lifetime: float, vel_min: float, vel_max: float,
		size_min: float, size_max: float, gravity: float, glow := false, spread := 180.0, dir := Vector3.UP) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.mesh = _particle_mesh(color, glow)
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.gravity = Vector3(0, -gravity, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = size_min
	p.scale_amount_max = size_max
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.2, 1.0))
	curve.add_point(Vector2(1, 0.05))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(color, 0.95))
	grad.set_color(1, Color(color, 0.0))
	p.color_ramp = grad
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(lifetime + 0.5).timeout.connect(p.queue_free)
	return p

## Мягкое облачко пыли из воронки
func dust(pos: Vector3, color: Color, radius: float) -> void:
	var c := color.lerp(Color(0.85, 0.8, 0.72), 0.35)
	_burst(pos, c, int(clampf(6 + radius * 3.0, 6, 40)), 0.9, 2.0, 4.0 + radius, 0.6 + radius * 0.15, 1.4 + radius * 0.3, 2.0)
	# мелкая крошка
	_burst(pos, color.darkened(0.15), int(clampf(5 + radius * 2.0, 5, 30)), 0.7, 5.0, 10.0 + radius, 0.15, 0.35, 40.0, false, 70.0)

func sparks(pos: Vector3, color := Color(1.0, 0.85, 0.4), amount := 14) -> void:
	_burst(pos, color, amount, 0.45, 8.0, 16.0, 0.08, 0.2, 30.0, true)

func gem_burst(pos: Vector3, color: Color) -> void:
	_burst(pos, color, 26, 0.9, 6.0, 14.0, 0.15, 0.4, 20.0, true)
	_burst(pos, Color(1, 1, 1), 10, 0.6, 3.0, 8.0, 0.1, 0.25, 5.0, true)

func confetti(pos: Vector3) -> void:
	for c in [Color(1, 0.3, 0.3), Color(0.3, 0.8, 1), Color(1, 0.9, 0.2), Color(0.5, 1, 0.4), Color(1, 0.5, 1)]:
		_burst(pos, c, 10, 1.6, 6.0, 14.0, 0.15, 0.3, 12.0, true)

func smoke(pos: Vector3, color := Color(0.75, 0.75, 0.75)) -> void:
	_burst(pos, color, 18, 1.6, 1.0, 4.0, 1.0, 2.6, -1.0)

func float_text(pos: Vector3, text: String, color := Color(1, 0.9, 0.4), size := 72) -> void:
	var l := Models.label(self, text, Vector3.ZERO, size, color, 14)
	l.global_position = pos
	l.no_depth_test = true
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", pos + Vector3(0, 3.5, 0), 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 1.2).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)

## Расходящееся кольцо (сканер, взрыв)
func ring(pos: Vector3, radius: float, color: Color, time := 0.8) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 4
	mi.mesh = tm
	mi.material_override = Models.glow_mat(color, 3.0, 0.7)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), time).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "transparency", 1.0, time)
	tw.chain().tween_callback(mi.queue_free)

func flash(pos: Vector3, color: Color, energy := 4.0, rng := 18.0, time := 0.35) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	add_child(l)
	l.global_position = pos
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, time)
	tw.tween_callback(l.queue_free)

func shake(amount: float) -> void:
	if camera_rig:
		camera_rig.add_trauma(amount)
