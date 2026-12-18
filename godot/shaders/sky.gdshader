shader_type sky;
// Небо: градиент, мягкое солнце с ореолом, процедурные кучевые облака.

uniform vec3 top_color : source_color = vec3(0.33, 0.55, 0.84);
uniform vec3 horizon_color : source_color = vec3(0.78, 0.86, 0.93);
uniform vec3 ground_color : source_color = vec3(0.36, 0.42, 0.3);
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.68, 0.78);
uniform float cloud_cover = 0.48;
uniform float cloud_speed = 0.004;
uniform float night = 0.0;      // 0 — день, 1 — ночь (звёзды, луна вместо солнца)
uniform float dusk = 0.0;       // закат/рассвет: тёплое свечение у горизонта
uniform vec3 dusk_color : source_color = vec3(1.0, 0.52, 0.3);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = EYEDIR;
	float y = dir.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(y, 0.0, 1.0), 0.55));
	if (y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-y * 3.0, 0.0, 1.0));
	}
	vec3 sun_dir = LIGHT0_DIRECTION;
	float sd = max(dot(dir, sun_dir), 0.0);
	vec3 sun_col = LIGHT0_COLOR;
	// закат: тёплая полоса у горизонта, ярче со стороны солнца
	float toward = pow(max(dot(normalize(dir.xz + 1e-4), normalize(sun_dir.xz + 1e-4)), 0.0), 2.0);
	col = mix(col, dusk_color, dusk * exp(-max(y, 0.0) * 7.0) * (0.35 + 0.65 * toward));
	// звёзды
	if (night > 0.01 && y > 0.0) {
		vec3 sp = dir * 260.0;
		vec3 cell = floor(sp);
		float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		vec3 f = fract(sp) - 0.5;
		float star = step(0.985, h) * smoothstep(0.12, 0.0, length(f)) * (0.6 + 0.4 * sin(TIME * (1.5 + h * 4.0) + h * 40.0));
		col += vec3(0.85, 0.9, 1.0) * star * night * smoothstep(0.0, 0.25, y) * 2.2;
	}
	// ореол и диск (ночью — небольшая луна)
	float halo = mix(1.0, 0.25, night);
	col += sun_col * (pow(sd, 6.0) * 0.18 + pow(sd, 64.0) * 0.35) * halo;
	float disc = mix(smoothstep(0.9993, 0.9997, sd) * 6.0, smoothstep(0.99955, 0.99975, sd) * 14.0, night);
	col += sun_col * disc;
	// облака
	if (y > 0.0 && !AT_CUBEMAP_PASS) {
		vec2 uv = dir.xz / (y + 0.18) * 1.6 + vec2(cloud_speed * 100.0, 3.0);
		float n = fbm(uv);
		float c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, n);
		float shade = smoothstep(0.0, 0.5, fbm(uv * 1.7 + vec2(3.1)) - (n - 0.5));
		vec3 cc = mix(cloud_color, cloud_shade, shade * 0.7);
		cc = mix(cc, cc * vec3(0.06, 0.07, 0.12), night);
		cc = mix(cc, cc * dusk_color * 1.3, dusk * 0.6);
		cc += sun_col * pow(sd, 8.0) * 0.4;
		float horizon_fade = smoothstep(0.0, 0.22, y);
		col = mix(col, cc, c * horizon_fade * 0.92);
	}
	COLOR = col;
}
