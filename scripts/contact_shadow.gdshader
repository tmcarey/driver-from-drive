shader_type spatial;
// Soft dark pool under a car so it sits on the asphalt.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform float strength = 0.55;

void fragment() {
	vec2 c = abs(UV - 0.5) * 2.0;
	float r = pow(pow(c.x, 4.0) + pow(c.y, 4.0), 0.25);
	float a = 1.0 - smoothstep(0.35, 1.0, r);
	a *= a;
	ALBEDO = vec3(0.005, 0.008, 0.02);
	ALPHA = a * strength;
}
