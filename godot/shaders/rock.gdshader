shader_type spatial;
// Валуны: каменная текстура в мировых координатах (трипланар) + мох на верхних гранях.
render_mode diffuse_burley;

uniform sampler2D stone_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 moss_color = vec3(0.32, 0.4, 0.14);
uniform float moss_amount = 0.6;
uniform float tex_scale = 0.35;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = mat3(MODEL_MATRIX) * NORMAL;
	float wl = length(wnrm);
	wnrm = wl > 1e-6 ? wnrm / wl : vec3(0.0, 1.0, 0.0);
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy) * w.x + texture(t, p.xz) * w.y + texture(t, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= max(w.x + w.y + w.z, 1e-5);
	vec3 p = wpos * tex_scale;
	vec3 stone = tri(stone_tex, p, w).rgb * COLOR.rgb;
	float n = texture(noise_tex, wpos.xz * 0.05).r;
	float moss = smoothstep(0.35, 0.75, wnrm.y + (n - 0.5) * 0.6) * moss_amount;
	vec3 mossc = moss_color * (0.7 + texture(noise_tex, wpos.xz * 0.6).r * 0.6);
	ALBEDO = mix(stone, mossc, moss);
	ROUGHNESS = mix(0.88, 0.97, moss);
	vec3 nm = tri(stone_nrm, p, w).rgb;
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), moss * 0.6);
	NORMAL_MAP_DEPTH = 1.2;
	BACKLIGHT = mossc * moss * 0.15;
}
