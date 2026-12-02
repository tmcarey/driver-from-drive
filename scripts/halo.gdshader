shader_type spatial;
// Camera-facing soft light halo (bokeh dot). Works on single quads and on MultiMesh instances
// (instance colour = tint, alpha = size multiplier). Halos never shrink below min_k * distance,
// so distant lamp chains still read as a string of dots instead of vanishing.
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float size = 1.0;
uniform float intensity = 1.0;
uniform float min_k = 0.004;
uniform float fog_k = 0.00045;
uniform float blink = 0.0;
uniform float pull = 1.5;
uniform float stretch = 1.0;
uniform float near_fade = 9.0;
varying vec4 tint;
varying float vfade;

void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float d = distance(center, cam);
	float s = max(size * COLOR.a, d * min_k);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 wp = center + (right * VERTEX.x * stretch + up * VERTEX.y) * s;
	wp += normalize(cam - center) * min(s * 0.6, pull);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	tint = COLOR;
	float f = exp(-d * fog_k);
	vfade = mix(0.18, 1.0, f) * smoothstep(near_fade * 0.12, near_fade, d);
	if (blink > 0.0) {
		float ph = fract(TIME * 0.55 + center.x * 0.013 + center.z * 0.021);
		vfade *= smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.18, 0.3, ph));
	}
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r2 = dot(c, c);
	float a = exp(-r2 * 10.0) * 1.4 + exp(-r2 * 4.5) * 0.3;
	a = max(a - 0.012, 0.0);
	ALBEDO = tint.rgb * a * intensity * vfade;
}
