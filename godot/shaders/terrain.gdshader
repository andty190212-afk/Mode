shader_type spatial;
// Рельеф горы: цвет материала из вершин + процедурная детализация (трипланарный шум),
// рельефность через bump-mapping по производным, трава/земля/камень по наклону.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float detail_scale = 0.11;
uniform float macro_scale = 0.013;
uniform float bump_strength = 0.55;
uniform float grass_amount = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

// Безопасная нормализация: без NaN, если вектор почти нулевой (иначе чёрные кляксы через glow)
vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	if (!(l > 1e-6) || isinf(l)) {
		return fb;
	}
	return v / l;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-5);
}

float tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

void fragment() {
	vec3 n = safe_norm(wnrm, vec3(0.0, 1.0, 0.0));
	vec3 w = tri_w(n);
	float cam_d = length(wpos - CAMERA_POSITION_WORLD);
	float near_f = 1.0 - smoothstep(12.0, 45.0, cam_d);
	float d1 = tri(wpos * detail_scale, w);
	float d2 = tri(wpos * detail_scale * 3.7 + vec3(0.31), w);
	float d3 = tri(wpos * detail_scale * 11.0 + vec3(0.73), w);
	float m = tri(wpos * macro_scale, w);
	float grass = COLOR.a * grass_amount;
	vec3 col = COLOR.rgb;
	// крупные пятна и мелкое зерно
	col *= mix(0.86, 1.12, m);
	float grain = d1 * 0.55 + d2 * 0.3 + mix(0.5, d3, near_f) * 0.15;
	// камень: прожилки и трещинки
	float cracks = smoothstep(0.47, 0.5, abs(d2 - 0.5) + 0.46) * (1.0 - grass);
	col *= mix(0.86, 1.12, grain) * (1.0 - cracks * 0.25);
	// трава: выгоревшие пятна + штрихи травинок
	float dry = smoothstep(0.5, 0.8, m) * 0.6;
	float blades = texture(noise_tex, wpos.xz * vec2(1.6, 0.35)).r * texture(noise_tex, wpos.zx * vec2(1.3, 0.3)).r;
	vec3 gcol = col * mix(vec3(1.0), vec3(1.18, 1.06, 0.62), dry) * mix(1.0, mix(0.94, 1.05, clamp(blades * 1.7, 0.0, 1.0)), near_f);
	col = mix(col, gcol, grass);
	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.97, grass);
	SPECULAR = 0.35;
	// рельефность: высота из шума, нормаль через производные экранных координат
	float hgt = ((d1 * 0.5 + d2 * 0.35) + d3 * 0.15 * near_f) * mix(1.0, 0.5, grass) + blades * grass * 0.06 * near_f;
	vec3 dpdx = dFdx(wpos);
	vec3 dpdy = dFdy(wpos);
	float dhdx = dFdx(hgt);
	float dhdy = dFdy(hgt);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 bn = n;
	if (abs(det) > 1e-12) {
		vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
		// делим на |det|, чтобы величина не зависела от масштаба производных; ограничиваем наклон
		vec3 g = grad * bump_strength / abs(det);
		float gl = length(g);
		if (gl > 2.0) { g *= 2.0 / gl; }
		bn = safe_norm(n - g, n);
	}
	if (any(isnan(bn)) || any(isinf(bn))) { bn = n; }
	NORMAL = safe_norm((VIEW_MATRIX * vec4(bn, 0.0)).xyz, (VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// мягкое затенение впадин (по цвету вершины в синем канале не трогаем) — лёгкий AO от зерна
	AO = mix(0.75, 1.0, grain);
	AO_LIGHT_AFFECT = 0.3;
}
