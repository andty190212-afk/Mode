extends Node3D
class_name GrassField
## Живая трава: пучки травинок вокруг игрока (на лугу и на травяных склонах горы).
## Плитки создаются по мере ходьбы; при копании трава в воронке исчезает.

const TILE := 32.0
const RADIUS := 112.0        # дальше трава не рисуется (шейдер плавно убирает её раньше)
const GEN_PER_FRAME := 2

var mountain: Mountain
var world: World
var mesh: ArrayMesh
var material: ShaderMaterial
var tiles := {}              # Vector2i -> {mmi, pos: PackedVector3Array}
var density := 1.1           # пучков на квадратную единицу (качество графики меняет)
var enabled := true
var _queue: Array[Vector2i] = []
var _last_center := Vector2i(999999, 999999)

func _ready() -> void:
	mesh = _make_clump()
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/grass.gdshader")
	material.set_shader_parameter("noise_tex", VoxelTerrain.detail_noise_texture())
	material.set_shader_parameter("fade_start", RADIUS * 0.45)
	material.set_shader_parameter("fade_end", RADIUS * 0.9)

func set_colors(base: Color, tip: Color) -> void:
	material.set_shader_parameter("base_color", Vector3(base.r, base.g, base.b))
	material.set_shader_parameter("tip_color", Vector3(tip.r, tip.g, tip.b))

func set_quality(q: int) -> void:
	var d: float = [0.35, 0.7, 1.15, 1.45][clampi(q, 0, 3)]
	enabled = d > 0.0
	if absf(d - density) > 0.01:
		density = d
		reset()
	visible = enabled

## Пучок из 7 травинок (каждая — сужающаяся полоска из 3 треугольников)
func _make_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for b in 8:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.6)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var hgt := rng.randf_range(0.45, 0.95)
		var w := rng.randf_range(0.06, 0.1)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0, sin(face))
		var lean := Vector3(-sin(face), 0, cos(face)) * rng.randf_range(0.1, 0.35)
		var tint := rng.randf_range(0.75, 1.1)
		var col := Color(tint, tint, tint * rng.randf_range(0.9, 1.05))
		var p0 := base - side * w
		var p1 := base + side * w
		var m0 := base + lean * 0.4 + Vector3(0, hgt * 0.55, 0) - side * w * 0.65
		var m1 := base + lean * 0.4 + Vector3(0, hgt * 0.55, 0) + side * w * 0.65
		var tip := base + lean + Vector3(0, hgt, 0)
		var n := lean.normalized().cross(side).normalized() if lean.length() > 0.01 else Vector3.UP
		for v in [p0, p1, m1, p0, m1, m0, m0, m1, tip]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()

func reset() -> void:
	for t in tiles.values():
		if is_instance_valid(t["mmi"]):
			t["mmi"].queue_free()
	tiles.clear()
	_queue.clear()
	_last_center = Vector2i(999999, 999999)

func _process(_delta: float) -> void:
	if not enabled:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var center := Vector2i(floori(cp.x / TILE), floori(cp.z / TILE))
	if center != _last_center:
		_last_center = center
		_refresh_queue(cp)
	var n := 0
	while n < GEN_PER_FRAME and not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		if not tiles.has(key):
			_build_tile(key)
		n += 1

func _refresh_queue(cp: Vector3) -> void:
	var r := int(ceil(RADIUS / TILE))
	var c := Vector2(cp.x, cp.z)
	var want := []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var key := _last_center + Vector2i(dx, dz)
			var mid := (Vector2(key) + Vector2(0.5, 0.5)) * TILE
			var d := mid.distance_to(c)
			if d < RADIUS + TILE * 0.71:
				if not tiles.has(key):
					want.append([d, key])
	want.sort_custom(func(a, b): return a[0] < b[0])
	_queue.clear()
	for w in want:
		_queue.append(w[1])
	# далёкие плитки убираем, у средних — реже трава
	for key in tiles.keys():
		var mid := (Vector2(key) + Vector2(0.5, 0.5)) * TILE
		var d := mid.distance_to(c)
		if d > RADIUS + TILE * 2.0:
			tiles[key]["mmi"].queue_free()
			tiles.erase(key)
		else:
			_apply_lod(tiles[key], d)

func _apply_lod(t: Dictionary, d: float) -> void:
	var mm: MultiMesh = t["mmi"].multimesh
	var f := 1.0 if d < 56.0 else (0.45 if d < 85.0 else 0.25)
	mm.visible_instance_count = int(mm.instance_count * f)

func _excluded(p: Vector2) -> bool:
	if world and world.no_grass(p):
		return true
	return false

func _build_tile(key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 1234
	var x0 := key.x * TILE
	var z0 := key.y * TILE
	var count := int(TILE * TILE * density)
	var terrain: VoxelTerrain = mountain.terrain if mountain else null
	var mr := (mountain.R + 12.0) if mountain else 0.0
	var mc := mountain.center if mountain else Vector3.ZERO
	# карта высот горы в этой плитке (по столбцам сетки)
	var hmap := {}
	var tile_mid := Vector2(x0 + TILE * 0.5, z0 + TILE * 0.5)
	var touches_mountain := terrain != null and tile_mid.distance_to(Vector2(mc.x, mc.z)) < mr + TILE
	var xf := PackedVector3Array()
	var basis_list := []
	for i in count:
		var x := x0 + rng.randf() * TILE
		var z := z0 + rng.randf() * TILE
		var s := rng.randf_range(0.7, 1.2)
		var yaw := rng.randf() * TAU
		var y := 0.0
		var p2 := Vector2(x, z)
		if touches_mountain and p2.distance_to(Vector2(mc.x, mc.z)) < mr:
			var hs := _surface(terrain, hmap, x, z)
			y = hs.x
			if y > 0.4:
				if hs.y > 0.55:
					continue   # круто — тут земля, не трава
				var m := terrain.material_at(Vector3(x, y - 1.2, z))
				if m != 1 and m != 2:
					continue
			else:
				y = 0.0
		if y <= 0.4 and _excluded(p2):
			continue
		y -= 0.12
		xf.append(Vector3(x, y, z))
		basis_list.append(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, Transform3D(basis_list[i], xf[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = RADIUS + TILE
	add_child(mmi)
	tiles[key] = {"mmi": mmi, "pos": xf}
	var cam := get_viewport().get_camera_3d()
	if cam:
		_apply_lod(tiles[key], tile_mid.distance_to(Vector2(cam.global_position.x, cam.global_position.z)))

## Высота поверхности горы (билинейно по столбцам) и крутизна склона
func _surface(terrain: VoxelTerrain, hmap: Dictionary, x: float, z: float) -> Vector2:
	var gx := (x - terrain.origin.x) / VoxelTerrain.VS
	var gz := (z - terrain.origin.z) / VoxelTerrain.VS
	var i := floori(gx)
	var k := floori(gz)
	var fx := gx - i
	var fz := gz - k
	var h00 := _col(terrain, hmap, i, k)
	var h10 := _col(terrain, hmap, i + 1, k)
	var h01 := _col(terrain, hmap, i, k + 1)
	var h11 := _col(terrain, hmap, i + 1, k + 1)
	var h := lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)
	var sx := (lerpf(h10, h11, fz) - lerpf(h00, h01, fz)) / VoxelTerrain.VS
	var sz := (lerpf(h01, h11, fx) - lerpf(h00, h10, fx)) / VoxelTerrain.VS
	return Vector2(h, sqrt(sx * sx + sz * sz))

func _col(terrain: VoxelTerrain, hmap: Dictionary, i: int, k: int) -> float:
	var key := Vector2i(i, k)
	if hmap.has(key):
		return hmap[key]
	var h := terrain.surface_y(terrain.origin.x + i * VoxelTerrain.VS, terrain.origin.z + k * VoxelTerrain.VS)
	hmap[key] = h
	return h

## Копание: убрать траву в воронке
func clear_radius(center: Vector3, radius: float) -> void:
	var r := radius + 1.2
	var r2 := r * r
	var k0 := Vector2i(floori((center.x - r) / TILE), floori((center.z - r) / TILE))
	var k1 := Vector2i(floori((center.x + r) / TILE), floori((center.z + r) / TILE))
	for kz in range(k0.y, k1.y + 1):
		for kx in range(k0.x, k1.x + 1):
			var key := Vector2i(kx, kz)
			if not tiles.has(key):
				continue
			var t: Dictionary = tiles[key]
			var pos: PackedVector3Array = t["pos"]
			var mm: MultiMesh = t["mmi"].multimesh
			for i in pos.size():
				var p := pos[i]
				if p.distance_squared_to(center) < r2:
					# прячем травинку глубоко под землю (нулевой масштаб давал NaN в шейдере → чёрные точки)
					mm.set_instance_transform(i, Transform3D(Basis(), Vector3(p.x, -500.0, p.z)))
					pos[i] = Vector3(1e9, 1e9, 1e9)
			t["pos"] = pos
