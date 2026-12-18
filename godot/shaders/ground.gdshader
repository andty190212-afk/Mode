shader_type spatial;
// Земля вокруг горы: луг с пятнами, тропинки (рисуются шейдером), рельефность через производные.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_color = vec3(0.33, 0.52, 0.2);
uniform vec3 dirt_color = vec3(0.56, 0.45, 0.32);
uniform vec4 paths[10];
uniform float path_w[10];
uniform int path_count = 0;
uniform vec2 mountain_center = vec2(0.0);
uniform float mountain_r = 80.0;
uniform vec3 mountain_dirt = vec3(0.44, 0.33, 0.24);

varying vec3 wpos;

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
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);   // круглые площадки: a == b
	return length(pa - ba * h);
}

void fragment() {
	vec2 p = wpos.xz;
	float cam_d = length(wpos - CAMERA_POSITION_WORLD);
	float near_f = 1.0 - smoothstep(12.0, 45.0, cam_d);
	float m = texture(noise_tex, p * 0.005).r;
	float m2 = texture(noise_tex, p * 0.021 + vec2(0.3)).r;
	float d1 = texture(noise_tex, p * 0.11).r;
	float d2 = texture(noise_tex, p * 0.41 + vec2(0.5)).r;
	float blades = texture(noise_tex, p * vec2(1.6, 0.35)).r * texture(noise_tex, p.yx * vec2(1.3, 0.3)).r;
	float dry = smoothstep(0.5, 0.8, m) * 0.6;
	vec3 g = grass_color * mix(vec3(1.0), vec3(1.18, 1.06, 0.62), dry);
	g *= mix(0.84, 1.1, m2) * mix(0.9, 1.08, d1) * mix(1.0, mix(0.94, 1.05, clamp(blades * 1.7, 0.0, 1.0)), near_f);
	float path = 0.0;
	for (int i = 0; i < 10; i++) {
		if (i >= path_count) break;
		float dd = seg(p, paths[i].xy, paths[i].zw);
		float w = path_w[i] * 0.5 + (d1 - 0.5) * 2.2;
		path = max(path, 1.0 - smoothstep(w - 1.0, w + 0.6, dd));
	}
	// осыпь у подножия горы
	float rim = length(p - mountain_center) - mountain_r;
	float scree = (1.0 - smoothstep(-2.0, 7.0 + d1 * 6.0, rim)) * 0.4;
	vec3 dirt = dirt_color * mix(1.0, mix(0.84, 1.1, d2), near_f * 0.7 + 0.3) * mix(0.9, 1.08, d1);
	vec3 col = mix(g, mountain_dirt * mix(0.8, 1.15, d2), scree * smoothstep(0.35, 0.6, d1 + 0.2));
	col = mix(col, dirt, path);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.3;
	vec3 n = vec3(0.0, 1.0, 0.0);
	float hgt = mix(d1 * 0.4 + (d2 * 0.25 + blades * 0.08) * near_f, d1 * 0.4 + d2 * 0.5 * near_f, path);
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
		vec3 g = grad * 0.5 / abs(det);
		float gl = length(g);
		if (gl > 2.0) { g *= 2.0 / gl; }
		bn = safe_norm(n - g, n);
	}
	if (any(isnan(bn)) || any(isinf(bn))) { bn = n; }
	NORMAL = safe_norm((VIEW_MATRIX * vec4(bn, 0.0)).xyz, (VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
