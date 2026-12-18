shader_type spatial;
// Резиновая лента конвейера: рёбра и стрелки бегут вдоль UV.y со скоростью ленты.

uniform vec4 base_col : source_color = vec4(0.12, 0.12, 0.13, 1.0);
uniform vec4 arrow_col : source_color = vec4(0.95, 0.74, 0.2, 1.0);
uniform float speed = 3.0;      // ед. UV.y в секунду × 2
uniform float glow = 0.0;

void fragment() {
	float v = UV.y * 2.0 - TIME * speed;
	float f = fract(v);
	// поперечные рёбра ленты
	float r = fract(v * 4.0);
	float rib = smoothstep(0.0, 0.1, r) * smoothstep(0.55, 0.45, r);
	vec3 col = base_col.rgb * (0.75 + 0.35 * rib);
	// шеврон, смотрит в +UV.y
	float x = abs(UV.x - 0.5);
	float c = f + x * 0.9;
	float band = smoothstep(0.52, 0.57, c) * smoothstep(0.82, 0.77, c) * (1.0 - smoothstep(0.3, 0.34, x));
	col = mix(col, arrow_col.rgb, band * 0.85);
	// края ленты темнее
	col *= mix(0.65, 1.0, smoothstep(0.5, 0.42, x));
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.45, band);
	METALLIC = 0.0;
	EMISSION = arrow_col.rgb * band * glow;
}
