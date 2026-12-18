shader_type canvas_item;
// Постобработка поверх 3D: мягкая виньетка, лёгкое плёночное зерно и чуть более «киношный» тон.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.28;
uniform float grain = 0.035;
uniform float lift = 0.012;      // тени чуть приподняты и прохладнее
uniform float warmth = 0.02;     // света чуть теплее

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c += vec3(-0.2, 0.0, 0.6) * lift * (1.0 - l);
	c += vec3(1.0, 0.4, -0.6) * warmth * l;
	vec2 d = SCREEN_UV - 0.5;
	d.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float v = smoothstep(0.95, 0.25, length(d) * 1.1);
	c *= mix(1.0 - vignette, 1.0, v);
	float n = hash(FRAGCOORD.xy + fract(TIME) * 157.0) - 0.5;
	c += n * grain * (0.6 + 0.4 * (1.0 - l));
	COLOR = vec4(c, 1.0);
}
