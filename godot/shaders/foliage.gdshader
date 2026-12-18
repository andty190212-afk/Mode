shader_type spatial;
// Листва и хвоя из карточек с вырезом по альфе: ветер, контровой свет (солнце сквозь листья),
// «объёмные» сферические нормали задаются в меше. Оттенок — цвет экземпляра MultiMesh.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut = 0.42;
uniform float wind_strength = 0.12;
uniform float wind_speed = 1.3;
uniform vec3 translucency = vec3(0.55, 0.42, 0.18);
uniform float fade_dist = 0.0;

varying float sway_h;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float hgt = max(VERTEX.y, 0.0);
	sway_h = hgt;
	float ph = origin.x * 0.13 + origin.z * 0.09;
	// крупное покачивание всего дерева + мелкая дрожь листьев
	float big = sin(TIME * wind_speed * 0.6 + ph) * 0.6 + sin(TIME * wind_speed * 1.1 + ph * 1.7) * 0.4;
	float small = sin(TIME * wind_speed * 4.5 + VERTEX.x * 3.1 + VERTEX.z * 2.3 + ph) * 0.5;
	vec3 w = vec3(0.8, 0.0, 0.5) * big * wind_strength * hgt * 0.12;
	w += vec3(0.3, 0.6, 0.3) * small * wind_strength * 0.35;
	vec3 sx = MODEL_MATRIX[0].xyz;
	vec3 sy = MODEL_MATRIX[1].xyz;
	vec3 sz = MODEL_MATRIX[2].xyz;
	VERTEX += vec3(dot(w, sx) / max(dot(sx, sx), 1e-6), dot(w, sy) / max(dot(sy, sy), 1e-6), dot(w, sz) / max(dot(sz, sz), 1e-6));
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	if (t.a < alpha_cut) {
		discard;
	}
	vec3 tint = COLOR.rgb;
	ALBEDO = t.rgb * tint;
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
	// внутри кроны темнее
	AO = clamp(0.55 + max(sway_h, 0.0) * 0.05, 0.55, 1.0);
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = translucency * t.rgb * tint * 1.6;
}
