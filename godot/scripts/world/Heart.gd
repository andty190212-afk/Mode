extends StaticBody3D
class_name Heart
## Сердце горы: светящееся ядро с кристаллами внутри камеры в центре горы.
## Пока гора не перенесена на нужный процент — закрыто щитом.

signal broken

var max_hp := 1.0
var hp := 1.0
var shield := true
var color := Color(1, 0.3, 0.4)
var core_mi: MeshInstance3D
var crystals: Node3D
var shield_mi: MeshInstance3D
var shield_mat: StandardMaterial3D
var core_mat: StandardMaterial3D
var light: OmniLight3D
var t := 0.0
var flash := 0.0
var dead := false

func setup(c: Color, hp_max: float) -> void:
	color = c
	max_hp = hp_max
	hp = hp_max
	collision_layer = 2
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 5.0
	cs.shape = sp
	add_child(cs)
	core_mat = Models.glow_mat(c, 3.0)
	core_mi = Models.ball(self, 4.0, c, Vector3.ZERO, 20, core_mat)
	# внутреннее «сердцебиение» — второй, светлый шар
	Models.ball(core_mi, 2.4, c, Vector3.ZERO, 12, Models.glow_mat(c.lightened(0.6), 5.0))
	crystals = Node3D.new()
	add_child(crystals)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 12:
		var h := rng.randf_range(6.0, 10.0)
		var holder := Node3D.new()
		holder.rotation = Vector3(rng.randf_range(-1.3, 1.3), rng.randf_range(0, TAU), rng.randf_range(-1.3, 1.3))
		crystals.add_child(holder)
		Models.crystal(holder, 0.8, h, c, true, Vector3(0, 2.0, 0))
	shield_mat = StandardMaterial3D.new()
	shield_mat.albedo_color = Color(c.lightened(0.5), 0.16)
	shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shield_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shield_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shield_mat.rim_enabled = false
	var sm := SphereMesh.new()
	sm.radius = 9.0
	sm.height = 18.0
	shield_mi = MeshInstance3D.new()
	shield_mi.mesh = sm
	shield_mi.material_override = shield_mat
	shield_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shield_mi)
	light = OmniLight3D.new()
	light.light_color = c
	light.omni_range = 42.0
	light.light_energy = 3.0
	light.shadow_enabled = false
	add_child(light)
	set_shield(true)

func set_shield(on: bool) -> void:
	shield = on
	shield_mi.visible = on

func frac() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)

## Возвращает "shield", "hit" или "broken"
func hit(dmg: float) -> String:
	if dead:
		return "hit"
	if shield:
		flash = 1.0
		return "shield"
	hp = maxf(hp - dmg, 0.0)
	flash = 1.0
	if hp <= 0.0:
		dead = true
		broken.emit()
		return "broken"
	return "hit"

func _process(delta: float) -> void:
	t += delta
	flash = maxf(flash - delta * 4.0, 0.0)
	# быстрее бьётся, когда мало здоровья
	var rate := 1.2 + (1.0 - frac()) * 2.2
	var beat := pow(maxf(sin(t * TAU * rate * 0.5), 0.0), 6.0)
	var s := 1.0 + beat * 0.12 + flash * 0.1
	core_mi.scale = Vector3(s, s, s)
	crystals.rotation.y += delta * 0.15
	core_mat.emission_energy_multiplier = 3.0 + beat * 2.5 + flash * 6.0
	light.light_energy = 2.4 + beat * 1.6 + flash * 3.0
	if shield:
		shield_mat.albedo_color.a = 0.12 + flash * 0.35 + sin(t * 2.0) * 0.03
