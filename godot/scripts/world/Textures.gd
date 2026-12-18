extends RefCounted
class_name Textures
## Процедурные бесшовные текстуры для предметов: дерево, металл, краска, ткань, камень, резина.
## Рисуются один раз при первом обращении и кэшируются. Яркость 0.7–1.0 — умножается на цвет материала.

static var _albedo := {}
static var _normal := {}

static func albedo(kind: String) -> Texture2D:
	if not _albedo.has(kind):
		_make(kind)
	return _albedo[kind]

static func normal(kind: String) -> Texture2D:
	if not _normal.has(kind):
		_make(kind)
	return _normal[kind]

static func _noise_img(w: int, h: int, freq: float, seed: int, octaves := 4, cellular := false) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = octaves
	if cellular:
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	else:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var img := n.get_seamless_image(w, h, false, false, 0.15, true)
	img.convert(Image.FORMAT_L8)
	return img

## Растянутый шум: маленькая бесшовная картинка, растянутая до 256×256 — получаются волокна/царапины вдоль Y
static func _streaks(seed: int, across: int, along: int, freq: float) -> Image:
	var img := _noise_img(across, along, freq, seed, 3)
	img.resize(256, 256, Image.INTERPOLATE_CUBIC)
	return img

static func _make(kind: String) -> void:
	var S := 256
	var out := Image.create(S, S, false, Image.FORMAT_RGB8)
	var bump := Image.create(S, S, false, Image.FORMAT_RGB8)
	match kind:
		"wood", "wood_h":
			var warp := _noise_img(S, S, 0.012, 11, 3)
			var fib := _streaks(12, 256, 16, 0.05)
			var knots := _noise_img(S, S, 0.02, 13, 2)
			for y in S:
				for x in S:
					var w := warp.get_pixel(x, y).r
					var rings := 0.5 + 0.5 * sin(TAU * (float(x) / S * 7.0 + w * 2.2))
					rings = pow(rings, 3.0)
					var f := fib.get_pixel(x, y).r
					var k := smoothstep(0.78, 0.95, knots.get_pixel(x, y).r)
					var v := 0.93 - rings * 0.16 - (1.0 - f) * 0.12 - k * 0.2
					out.set_pixel(x, y, Color(v, v * 0.97, v * 0.93))
					var b := 1.0 - rings * 0.5 - (1.0 - f) * 0.5
					bump.set_pixel(x, y, Color(b, b, b))
			if kind == "wood_h":
				out.rotate_90(CLOCKWISE)
				bump.rotate_90(CLOCKWISE)
		"metal":
			var br := _streaks(21, 256, 8, 0.08)
			var fine := _noise_img(S, S, 0.25, 22, 2)
			var blot := _noise_img(S, S, 0.01, 23, 3)
			for y in S:
				for x in S:
					var s := br.get_pixel(x, y).r
					var v := 0.84 + s * 0.12 + (fine.get_pixel(x, y).r - 0.5) * 0.05 - smoothstep(0.6, 0.9, blot.get_pixel(x, y).r) * 0.08
					out.set_pixel(x, y, Color(v, v, v))
					bump.set_pixel(x, y, Color(s, s, s))
		"fabric":
			var nz := _noise_img(S, S, 0.03, 31, 3)
			for y in S:
				for x in S:
					var a := sin(TAU * x * 32.0 / S)
					var c := sin(TAU * y * 32.0 / S)
					var weave := (0.5 + 0.5 * absf(a)) if (a > 0.0) == (c > 0.0) else (0.5 + 0.5 * absf(c))
					var v := 0.8 + weave * 0.14 + (nz.get_pixel(x, y).r - 0.5) * 0.12
					out.set_pixel(x, y, Color(v, v, v))
					bump.set_pixel(x, y, Color(weave, weave, weave))
		"stone":
			var base := _noise_img(S, S, 0.02, 41, 5)
			var cells := _noise_img(S, S, 0.035, 42, 1, true)
			var grit := _noise_img(S, S, 0.3, 43, 2)
			for y in S:
				for x in S:
					var cr := smoothstep(0.0, 0.08, cells.get_pixel(x, y).r)
					var v := 0.72 + base.get_pixel(x, y).r * 0.22 + (grit.get_pixel(x, y).r - 0.5) * 0.1
					v *= 0.75 + 0.25 * cr
					out.set_pixel(x, y, Color(v, v * 0.99, v * 0.97))
					var b := base.get_pixel(x, y).r * 0.6 + cr * 0.4
					bump.set_pixel(x, y, Color(b, b, b))
		"bark":
			# вытянутые вдоль ствола пластины коры с тёмными трещинами
			var cells := _noise_img(S, 48, 0.07, 71, 1, true)
			cells.resize(S, S, Image.INTERPOLATE_CUBIC)
			var fib := _streaks(72, 256, 24, 0.06)
			var blot := _noise_img(S, S, 0.02, 73, 3)
			for y in S:
				for x in S:
					var cr := smoothstep(0.0, 0.12, cells.get_pixel(x, y).r)
					var f := fib.get_pixel(x, y).r
					var v := (0.55 + 0.4 * cr) * (0.85 + f * 0.2) * (0.9 + blot.get_pixel(x, y).r * 0.15)
					out.set_pixel(x, y, Color(v, v * 0.95, v * 0.88))
					var b := cr * 0.8 + f * 0.2
					bump.set_pixel(x, y, Color(b, b, b))
		"rubber":
			var nz := _noise_img(S, S, 0.2, 51, 2)
			for y in S:
				for x in S:
					var v := 0.9 + (nz.get_pixel(x, y).r - 0.5) * 0.1
					out.set_pixel(x, y, Color(v, v, v))
					bump.set_pixel(x, y, Color(v, v, v))
		_:  # краска / пластик: лёгкие разводы и мелкая шершавость
			var nz := _noise_img(S, S, 0.015, 61, 4)
			var grit := _noise_img(S, S, 0.35, 62, 2)
			for y in S:
				for x in S:
					var v := 0.9 + (nz.get_pixel(x, y).r - 0.5) * 0.12 + (grit.get_pixel(x, y).r - 0.5) * 0.05
					out.set_pixel(x, y, Color(v, v, v))
					var g := grit.get_pixel(x, y).r
					bump.set_pixel(x, y, Color(g, g, g))
	out.generate_mipmaps()
	_albedo[kind] = ImageTexture.create_from_image(out)
	bump.convert(Image.FORMAT_RGBA8)
	bump.bump_map_to_normal_map(2.0)
	bump.generate_mipmaps()
	_normal[kind] = ImageTexture.create_from_image(bump)
