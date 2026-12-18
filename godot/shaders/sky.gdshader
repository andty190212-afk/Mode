shader_type sky;
// Небо: градиент, мягкое солнце с ореолом, процедурные кучевые облака.

uniform vec3 top_color : source_color = vec3(0.33, 0.55, 0.84);
uniform vec3 horizon_color : source_color = vec3(0.78, 0.86, 0.93);
uniform vec3 ground_color : source_color = vec3(0.36, 0.42, 0.3);
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.68, 0.78);
uniform float cloud_cover = 0.48;
uniform float cloud_speed = 0.004;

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
	// ореол и диск
	col += sun_col * (pow(sd, 6.0) * 0.18 + pow(sd, 64.0) * 0.35);
	col += sun_col * smoothstep(0.9993, 0.9997, sd) * 6.0;
	// облака
	if (y > 0.0 && !AT_CUBEMAP_PASS) {
		vec2 uv = dir.xz / (y + 0.18) * 1.6 + vec2(cloud_speed * 100.0, 3.0);
		float n = fbm(uv);
		float c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, n);
		float shade = smoothstep(0.0, 0.5, fbm(uv * 1.7 + vec2(3.1)) - (n - 0.5));
		vec3 cc = mix(cloud_color, cloud_shade, shade * 0.7);
		cc += sun_col * pow(sd, 8.0) * 0.4;
		float horizon_fade = smoothstep(0.0, 0.22, y);
		col = mix(col, cc, c * horizon_fade * 0.92);
	}
	COLOR = col;
}
