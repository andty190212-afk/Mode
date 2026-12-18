shader_type spatial;
// Пылинки и светлячки: мягкое круглое пятно, аддитивное — никогда не бывает тёмным.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.85);
uniform float strength = 0.35;

void vertex() {
	// всегда лицом к камере (как billboard у частиц)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = clamp(1.0 - d, 0.0, 1.0);
	a *= a;
	float fade = clamp(COLOR.a, 0.0, 1.0) * max(COLOR.r, 0.0);
	ALBEDO = tint * a * strength * fade;
}
