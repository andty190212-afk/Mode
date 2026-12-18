extends Node3D
class_name VoxelTerrain
## Воксельный рельеф горы: поле «заполненности» 0..1 на сетке с шагом VS,
## поверхность строится методом Surface Nets с гладкими нормалями; детали рисует шейдер terrain.gdshader.
## Копание уменьшает заполненность — как Terrain в Roblox-версии.

const VS := 2.0          # шаг сетки (единиц)
const CS := 16           # размер чанка в ячейках
const ISO := 0.5
const ROBLOX_VOXEL := 64.0  # объём вокселя Roblox (4×4×4)

var nx := 0
var ny := 0
var nz := 0
var origin := Vector3.ZERO     # мировая позиция образца (0,0,0)
var dens := PackedFloat32Array()
var mats := PackedByteArray()
var chunks := {}               # Vector3i -> {mesh, body, shape}
var dirty := {}
var palette: Array[Color] = []
var material: ShaderMaterial
var dig_limit_r2 := 1e12        # копать можно только внутри круга (радиус горы + 10)
var dig_center := Vector3.ZERO
var build_faces_below := 0.2    # грани ниже этой высоты (под землёй) не строим

func setup(center: Vector3, radius: float, height: float) -> void:
	var ext := ceilf((radius + 10.0) / VS) * VS
	var top := ceilf((height * 1.3 + 10.0) / VS) * VS
	origin = center + Vector3(-ext, -VS * 2.0, -ext)
	nx = int(ext * 2.0 / VS) + 1
	nz = nx
	ny = int((top + VS * 2.0) / VS) + 1
	dens = PackedFloat32Array()
	dens.resize(nx * ny * nz)
	mats = PackedByteArray()
	mats.resize(nx * ny * nz)
	dig_center = center
	clear_chunks()
	if material == null:
		material = ShaderMaterial.new()
		material.shader = load("res://shaders/terrain.gdshader")
		material.set_shader_parameter("noise_tex", detail_noise_texture())

## Общая шумовая текстура для шейдеров рельефа и земли
static var _noise_tex: NoiseTexture2D
static func detail_noise_texture() -> NoiseTexture2D:
	if _noise_tex == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.015
		noise.fractal_octaves = 4
		noise.seed = 7
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.noise = noise
		_noise_tex.seamless = true
		_noise_tex.width = 512
		_noise_tex.height = 512
		_noise_tex.generate_mipmaps = true
		_noise_tex.normalize = true
	return _noise_tex

func clear_chunks() -> void:
	for c in chunks.values():
		if is_instance_valid(c["mesh"]):
			c["mesh"].queue_free()
		if is_instance_valid(c["body"]):
			c["body"].queue_free()
	chunks.clear()
	dirty.clear()

func set_palette(colors: Array[Color]) -> void:
	palette = colors

func idx(i: int, j: int, k: int) -> int:
	return i + nx * (j + ny * k)

func sample_pos(i: int, j: int, k: int) -> Vector3:
	return origin + Vector3(i, j, k) * VS

## Заполняет поле по функции высоты. mat_fn(x, y, z, h) -> id материала (мировые координаты)
func fill(height_fn: Callable, mat_fn: Callable, scale := 1.0) -> float:
	var total := 0.0
	for k in nz:
		var z := origin.z + k * VS
		for i in nx:
			var x := origin.x + i * VS
			var h: float = height_fn.call(x, z) * scale
			for j in ny:
				var y := origin.y + j * VS
				var id := idx(i, j, k)
				var o := 0.0
				if j == 0 or i == 0 or k == 0 or i == nx - 1 or k == nx - 1 or j == ny - 1:
					o = 0.0
				elif y < 0.0:
					o = 1.0
				elif h > 0.0:
					o = clampf(0.5 + (h - y) / VS, 0.0, 1.0)
				dens[id] = o
				if o > 0.0:
					mats[id] = mat_fn.call(x, y, z, h)
					if y >= 0.0:
						total += o
				else:
					mats[id] = 0
	return total * VS * VS * VS / ROBLOX_VOXEL

## Общий объём горы (над землёй), в вокселях Roblox
func volume() -> float:
	var total := 0.0
	var j0 := int(ceil(-origin.y / VS))
	for k in nz:
		for j in range(j0, ny):
			var base := nx * (j + ny * k)
			for i in nx:
				total += dens[base + i]
	return total * VS * VS * VS / ROBLOX_VOXEL

# ----------------------------------------------------------------------
# Сетка
# ----------------------------------------------------------------------
func build_all() -> void:
	var cx := int(ceil(float(nx - 1) / CS))
	var cy := int(ceil(float(ny - 1) / CS))
	var cz := int(ceil(float(nz - 1) / CS))
	for k in cz:
		for j in cy:
			for i in cx:
				build_chunk(Vector3i(i, j, k))

## Перестройка изменённых чанков с бюджетом времени на кадр (без рывков у быстрых инструментов)
var budget_usec := 7000
func _process(_delta: float) -> void:
	if dirty.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for c in dirty.keys():
		dirty.erase(c)
		build_chunk(c)
		if Time.get_ticks_usec() - t0 > budget_usec:
			break

func rebuild_dirty() -> void:
	for c in dirty.keys():
		build_chunk(c)
	dirty.clear()

func build_chunk(c: Vector3i) -> void:
	var i0 := c.x * CS
	var j0 := c.y * CS
	var k0 := c.z * CS
	var i1 := mini(i0 + CS, nx - 1)
	var j1 := mini(j0 + CS, ny - 1)
	var k1 := mini(k0 + CS, nz - 1)
	# кэш вершин для ячеек [i0-1, i1) × ...
	var ci0 := maxi(i0 - 1, 0)
	var cj0 := maxi(j0 - 1, 0)
	var ck0 := maxi(k0 - 1, 0)
	var w := i1 - ci0
	var h := j1 - cj0
	var d := k1 - ck0
	var vcache := PackedInt32Array()
	vcache.resize(w * h * d)
	vcache.fill(-1)
	_vp = PackedVector3Array()
	_vn = PackedVector3Array()
	_vpatch = PackedFloat32Array()
	var sx := 1
	var sy := nx
	var sz := nx * ny
	var any_surface := false
	for k in range(ck0, k1):
		for j in range(cj0, j1):
			var base := idx(ci0, j, k)
			for i in range(ci0, i1):
				var b := base + (i - ci0)
				var d000 := dens[b]
				var d100 := dens[b + sx]
				var d010 := dens[b + sy]
				var d110 := dens[b + sx + sy]
				var d001 := dens[b + sz]
				var d101 := dens[b + sx + sz]
				var d011 := dens[b + sy + sz]
				var d111 := dens[b + sx + sy + sz]
				var mask := 0
				if d000 >= ISO: mask |= 1
				if d100 >= ISO: mask |= 2
				if d010 >= ISO: mask |= 4
				if d110 >= ISO: mask |= 8
				if d001 >= ISO: mask |= 16
				if d101 >= ISO: mask |= 32
				if d011 >= ISO: mask |= 64
				if d111 >= ISO: mask |= 128
				if mask == 0 or mask == 255:
					continue
				any_surface = true
				var acc := Vector3.ZERO
				var cnt := 0
				# 12 рёбер ячейки
				if (mask & 1) != ((mask >> 1) & 1): acc += Vector3((ISO - d000) / (d100 - d000), 0, 0); cnt += 1
				if ((mask >> 2) & 1) != ((mask >> 3) & 1): acc += Vector3((ISO - d010) / (d110 - d010), 1, 0); cnt += 1
				if ((mask >> 4) & 1) != ((mask >> 5) & 1): acc += Vector3((ISO - d001) / (d101 - d001), 0, 1); cnt += 1
				if ((mask >> 6) & 1) != ((mask >> 7) & 1): acc += Vector3((ISO - d011) / (d111 - d011), 1, 1); cnt += 1
				if (mask & 1) != ((mask >> 2) & 1): acc += Vector3(0, (ISO - d000) / (d010 - d000), 0); cnt += 1
				if ((mask >> 1) & 1) != ((mask >> 3) & 1): acc += Vector3(1, (ISO - d100) / (d110 - d100), 0); cnt += 1
				if ((mask >> 4) & 1) != ((mask >> 6) & 1): acc += Vector3(0, (ISO - d001) / (d011 - d001), 1); cnt += 1
				if ((mask >> 5) & 1) != ((mask >> 7) & 1): acc += Vector3(1, (ISO - d101) / (d111 - d101), 1); cnt += 1
				if (mask & 1) != ((mask >> 4) & 1): acc += Vector3(0, 0, (ISO - d000) / (d001 - d000)); cnt += 1
				if ((mask >> 1) & 1) != ((mask >> 5) & 1): acc += Vector3(1, 0, (ISO - d100) / (d101 - d100)); cnt += 1
				if ((mask >> 2) & 1) != ((mask >> 6) & 1): acc += Vector3(0, 1, (ISO - d010) / (d011 - d010)); cnt += 1
				if ((mask >> 3) & 1) != ((mask >> 7) & 1): acc += Vector3(1, 1, (ISO - d110) / (d111 - d110)); cnt += 1
				var p := origin + (Vector3(i, j, k) + acc / cnt) * VS
				vcache[(i - ci0) + w * ((j - cj0) + h * (k - ck0))] = _vp.size()
				_vp.append(p)
				# гладкая нормаль: против градиента заполненности
				var gn := Vector3(
					(d100 + d110 + d101 + d111) - (d000 + d010 + d001 + d011),
					(d010 + d110 + d011 + d111) - (d000 + d100 + d001 + d101),
					(d001 + d101 + d011 + d111) - (d000 + d100 + d010 + d110))
				_vn.append(-gn.normalized() if gn.length_squared() > 1e-6 else Vector3.ZERO)
				_vpatch.append(sin(p.x * 0.045 + sin(p.z * 0.03) * 2.0) * sin(p.z * 0.05 + p.y * 0.02))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	if any_surface:
		for k in range(k0, k1):
			for j in range(j0, j1):
				for i in range(i0, i1):
					var b := idx(i, j, k)
					var s0 := dens[b] >= ISO
					# ребро по X: ячейки (i, j-1|j, k-1|k)
					if j > cj0 and k > ck0:
						var s1 := dens[b + sx] >= ISO
						if s0 != s1:
							_quad(verts, norms, cols, vcache, w, h, ci0, cj0, ck0,
								Vector3i(i, j - 1, k - 1), Vector3i(i, j, k - 1), Vector3i(i, j, k), Vector3i(i, j - 1, k),
								Vector3(1, 0, 0) if s0 else Vector3(-1, 0, 0), mats[b] if s0 else mats[b + sx])
					if i > ci0 and k > ck0:
						var s1 := dens[b + sy] >= ISO
						if s0 != s1:
							_quad(verts, norms, cols, vcache, w, h, ci0, cj0, ck0,
								Vector3i(i - 1, j, k - 1), Vector3i(i, j, k - 1), Vector3i(i, j, k), Vector3i(i - 1, j, k),
								Vector3(0, 1, 0) if s0 else Vector3(0, -1, 0), mats[b] if s0 else mats[b + sy])
					if i > ci0 and j > cj0:
						var s1 := dens[b + sz] >= ISO
						if s0 != s1:
							_quad(verts, norms, cols, vcache, w, h, ci0, cj0, ck0,
								Vector3i(i - 1, j - 1, k), Vector3i(i, j - 1, k), Vector3i(i, j, k), Vector3i(i - 1, j, k),
								Vector3(0, 0, 1) if s0 else Vector3(0, 0, -1), mats[b] if s0 else mats[b + sz])
	_apply_chunk(c, verts, norms, cols)

func _vert(vcache: PackedInt32Array, w: int, h: int, ci0: int, cj0: int, ck0: int, c: Vector3i) -> int:
	return vcache[(c.x - ci0) + w * ((c.y - cj0) + h * (c.z - ck0))]

func _quad(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, vcache: PackedInt32Array,
		w: int, h: int, ci0: int, cj0: int, ck0: int, a: Vector3i, b: Vector3i, c: Vector3i, d: Vector3i, dir: Vector3, mat: int) -> void:
	var ia := _vert(vcache, w, h, ci0, cj0, ck0, a)
	var ib := _vert(vcache, w, h, ci0, cj0, ck0, b)
	var ic := _vert(vcache, w, h, ci0, cj0, ck0, c)
	var id := _vert(vcache, w, h, ci0, cj0, ck0, d)
	if ia < 0 or ib < 0 or ic < 0 or id < 0:
		return
	var pa: Vector3 = _vp[ia]
	var pb: Vector3 = _vp[ib]
	var pc: Vector3 = _vp[ic]
	var pd: Vector3 = _vp[id]
	if maxf(maxf(pa.y, pb.y), maxf(pc.y, pd.y)) < build_faces_below:
		return
	var base_col: Color = palette[mat] if mat < palette.size() else Color(0.5, 0.5, 0.5)
	_tri(verts, norms, cols, ia, ib, ic, dir, base_col, mat)
	_tri(verts, norms, cols, ia, ic, id, dir, base_col, mat)

var _vp := PackedVector3Array()
var _vn := PackedVector3Array()
var _vpatch := PackedFloat32Array()

func _tri(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray,
		ia: int, ib: int, ic: int, dir: Vector3, col: Color, mat: int) -> void:
	var a := _vp[ia]
	var b := _vp[ib]
	var c := _vp[ic]
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-8:
		return
	# Godot: лицевая сторона — по часовой стрелке, т.е. cross(b-a, c-a) смотрит ВНУТРЬ
	if n.dot(dir) > 0.0:
		var t := ib
		ib = ic
		ic = t
		n = -n
	var fn := -n.normalized()
	for vi: int in [ia, ib, ic]:
		var p := _vp[vi]
		var vn := _vn[vi]
		if vn == Vector3.ZERO or vn.dot(fn) < 0.0:
			vn = fn
		var patch := _vpatch[vi]
		var cc := col
		var grass := 0.0
		if mat == 1 or mat == 2:
			# трава только на пологом, на крутых склонах — земля
			var steep := clampf((0.8 - vn.y) / 0.3, 0.0, 1.0)
			cc = cc.lerp(Color(cc.r * 1.12, cc.g * 1.04, cc.b * 0.72), clampf(patch, 0.0, 1.0) * 0.45)
			cc = cc.lerp(palette[3] if palette.size() > 3 else cc, steep * 0.8)
			grass = 1.0 - steep
		elif mat == 6 and vn.y < 0.35:
			cc = cc.darkened(0.1)
		else:
			cc = cc.lightened(patch * 0.06) if patch > 0.0 else cc.darkened(-patch * 0.08)
		verts.append(p)
		norms.append(vn)
		cols.append(Color(cc.r, cc.g, cc.b, grass))

func _apply_chunk(c: Vector3i, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var entry = chunks.get(c)
	if verts.size() == 0:
		if entry != null:
			entry["mesh"].visible = false
			entry["shape"].shape = null
		return
	if entry == null:
		var mi := MeshInstance3D.new()
		mi.material_override = material
		add_child(mi)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		body.add_child(cs)
		add_child(body)
		entry = {"mesh": mi, "body": body, "shape": cs}
		chunks[c] = entry
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	entry["mesh"].mesh = m
	entry["mesh"].visible = true
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(verts)
	entry["shape"].shape = shape

# ----------------------------------------------------------------------
# Копание
# ----------------------------------------------------------------------
## Возвращает {"total": объём в вокселях Roblox, "removed": {mat_id: объём}}
## Выкопать воронку-эллипсоид: radius — ширина (вдоль поверхности), depth — глубина (внутрь по нормали).
## soft/max_hard/slow — какие материалы инструмент берёт (см. Config.dig_profiles).
func dig(center: Vector3, radius: float, power: float, depth := -1.0, normal := Vector3.UP, soft := 99.0, max_hard := 99.0, slow := 1.0) -> Dictionary:
	if depth < 0.0:
		depth = radius
	var n_in := -normal.normalized() if normal.length() > 0.01 else Vector3.DOWN
	var reach := maxf(radius, depth) * 1.45 + VS
	var lo := ((center - Vector3.ONE * reach) - origin) / VS
	var hi := ((center + Vector3.ONE * reach) - origin) / VS
	var i0 := clampi(int(floor(lo.x)), 1, nx - 2)
	var j0 := clampi(int(floor(lo.y)), 1, ny - 2)
	var k0 := clampi(int(floor(lo.z)), 1, nz - 2)
	var i1 := clampi(int(ceil(hi.x)), 1, nx - 2)
	var j1 := clampi(int(ceil(hi.y)), 1, ny - 2)
	var k1 := clampi(int(ceil(hi.z)), 1, nz - 2)
	var removed := {}
	var total := 0.0
	var blocked := 0.0
	var blocked_mat := 0
	for k in range(k0, k1 + 1):
		for j in range(j0, j1 + 1):
			var y := origin.y + j * VS
			if y <= 0.5:
				continue  # землю под горой не копаем
			for i in range(i0, i1 + 1):
				var id := idx(i, j, k)
				var o := dens[id]
				if o <= 0.0:
					continue
				var p := origin + Vector3(i, j, k) * VS
				var rel := p - dig_center
				if rel.x * rel.x + rel.z * rel.z > dig_limit_r2:
					continue
				var d := p - center
				var a := d.dot(n_in)
				var side := (d - n_in * a).length()
				var dn := sqrt(pow(side / radius, 2.0) + pow(a / depth, 2.0))
				# на расстоянии «ширина/глубина» сила вдвое меньше, дальше быстро сходит на нет
				var fall := clampf(0.5 + (1.0 - dn) * 1.2, 0.0, 1.0)
				if fall <= 0.0:
					continue
				var m := mats[id]
				var hard: float = Config.materials[m]["hardness"] if m < Config.materials.size() else 1.5
				var eff := 1.0
				if hard > soft + 0.001:
					eff = slow if hard <= max_hard + 0.001 else 0.0
				if eff <= 0.0:
					blocked += o * fall
					if blocked_mat == 0 or hard > float(Config.materials[blocked_mat]["hardness"]):
						blocked_mat = m
					continue
				var take := minf(o, power * fall * eff / hard)
				if take <= 0.0:
					continue
				o -= take
				if o < 0.04:
					take += o
					o = 0.0
				dens[id] = o
				removed[m] = removed.get(m, 0.0) + take
				total += take
				_mark_dirty(i, j, k)
	var scale := VS * VS * VS / ROBLOX_VOXEL
	for key in removed.keys():
		removed[key] *= scale
	return {"total": total * scale, "removed": removed, "blocked": blocked > 0.05 and total * scale < 0.05, "blocked_mat": blocked_mat}

func _mark_dirty(i: int, j: int, k: int) -> void:
	# образец влияет на ячейки (i-1..i) — значит, возможно, на соседний чанк
	for di in range(-1, 1):
		for dj in range(-1, 1):
			for dk in range(-1, 1):
				var ci := (i + di) / CS
				var cj := (j + dj) / CS
				var ck := (k + dk) / CS
				if i + di < 0 or j + dj < 0 or k + dk < 0:
					continue
				dirty[Vector3i(ci, cj, ck)] = true

## Заполненность в точке (ближайший образец)
func density_at(p: Vector3) -> float:
	var g := (p - origin) / VS
	var i := int(round(g.x))
	var j := int(round(g.y))
	var k := int(round(g.z))
	if i < 0 or j < 0 or k < 0 or i >= nx or j >= ny or k >= nz:
		return 0.0
	return dens[idx(i, j, k)]

func material_at(p: Vector3) -> int:
	var g := (p - origin) / VS
	var i := clampi(int(round(g.x)), 0, nx - 1)
	var j := clampi(int(round(g.y)), 0, ny - 1)
	var k := clampi(int(round(g.z)), 0, nz - 1)
	return mats[idx(i, j, k)]

## Высота поверхности в столбце (x, z) — без физики
func surface_y(x: float, z: float) -> float:
	var i := int(round((x - origin.x) / VS))
	var k := int(round((z - origin.z) / VS))
	if i < 1 or k < 1 or i >= nx - 1 or k >= nz - 1:
		return 0.0
	for j in range(ny - 2, 0, -1):
		var o := dens[idx(i, j, k)]
		if o >= ISO:
			var above := dens[idx(i, j + 1, k)]
			var t := (o - ISO) / maxf(o - above, 0.0001)
			return origin.y + (j + clampf(t, 0.0, 1.0)) * VS
	return 0.0

# ----------------------------------------------------------------------
# Сохранение состояния
# ----------------------------------------------------------------------
func export_state() -> PackedByteArray:
	var q := PackedByteArray()
	q.resize(dens.size())
	for n in dens.size():
		q[n] = int(round(dens[n] * 255.0))
	return q.compress(FileAccess.COMPRESSION_ZSTD)

func import_state(bytes: PackedByteArray) -> bool:
	var q := bytes.decompress(dens.size(), FileAccess.COMPRESSION_ZSTD)
	if q.size() != dens.size():
		return false
	for n in dens.size():
		var o := q[n] / 255.0
		if o < dens[n]:
			dens[n] = o
			if o <= 0.0:
				mats[n] = 0
	return true
