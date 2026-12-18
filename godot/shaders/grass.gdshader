shader_type spatial;
// Травинки: тёмные у корня, светлые на кончиках, качаются от ветра, исчезают вдали.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec3 base_color = vec3(0.16, 0.3, 0.08);
uniform vec3 tip_color = vec3(0.5, 0.72, 0.28);
uniform vec3 dry_color = vec3(0.78, 0.72, 0.36);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float wind_strength = 0.35;
uniform float fade_start = 70.0;
uniform float fade_end = 130.0;

varying float h;
varying float dryness;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	h = clamp(VERTEX.y / 1.2, 0.0, 1.0);
	float dist = length(origin - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(fade_start, fade_end, dist);
	VERTEX.y *= fade;
	VERTEX.xz *= mix(0.4, 1.0, fade);
	float gust = texture(noise_tex, origin.xz * 0.004 + vec2(TIME * 0.03, TIME * 0.017)).r;
	float sway = sin(TIME * 1.7 + origin.x * 0.15 + origin.z * 0.11) * 0.5 + gust * 1.2 - 0.4;
	vec3 wind = vec3(0.8, 0.0, 0.45) * sway * wind_strength * h * h;
	// ветер в мировых координатах → в локальные (без inverse(): при вырожденной матрице он даёт NaN)
	vec3 sx = MODEL_MATRIX[0].xyz;
	vec3 sy = MODEL_MATRIX[1].xyz;
	vec3 sz = MODEL_MATRIX[2].xyz;
	vec3 inv_s = vec3(1.0 / max(dot(sx, sx), 1e-6), 1.0 / max(dot(sy, sy), 1e-6), 1.0 / max(dot(sz, sz), 1e-6));
	VERTEX += vec3(dot(wind, sx), dot(wind, sy), dot(wind, sz)) * inv_s;
	dryness = smoothstep(0.5, 0.8, texture(noise_tex, origin.xz * 0.005).r) * 0.6;
	vec3 nn = mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.65);
	NORMAL = length(nn) > 1e-5 ? normalize(nn) : vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 tip = mix(tip_color, dry_color, clamp(dryness, 0.0, 1.0));
	// h интерполируется; при MSAA у корня травинки бывает чуть < 0, а pow(<0) = NaN → чёрная точка
	float hh = clamp(h, 0.0, 1.0);
	vec3 col = mix(base_color, tip, pow(hh, 0.8)) * COLOR.rgb;
	ALBEDO = col;
	ROUGHNESS = 0.9;
	AO = mix(0.45, 1.0, hh);
	AO_LIGHT_AFFECT = 0.5;
	BACKLIGHT = vec3(0.25, 0.35, 0.12) * hh;
}
