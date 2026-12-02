shader_type spatial;
render_mode cull_disabled;

// UV.x = lateral metres from the centreline, UV.y = distance along the road (m)
uniform float lane_w = 4.0;
uniform float lanes = 3.0;

varying vec2 rc;
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float band(float x, float c, float w) {
	float d = abs(x - c);
	float aa = fwidth(x) * 1.2 + 0.001;
	return 1.0 - smoothstep(w * 0.5 - aa, w * 0.5 + aa, d);
}

void vertex() {
	rc = UV;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = rc.x;
	float s = rc.y;
	float edge = lane_w * lanes * 0.5;
	float n1 = vnoise(wp.xz * 0.35);
	float n2 = vnoise(wp.xz * 3.0);
	float n3 = vnoise(wp.xz * 0.04);
	vec3 col = vec3(0.115, 0.115, 0.125) * (0.85 + 0.25 * n1 + 0.1 * n2) + vec3(0.02, 0.015, 0.0) * n3;
	float rough = 0.82;
	// tyre wear streaks: darker in the wheel tracks
	for (float k = 0.0; k < 3.0; k += 1.0) {
		float lc = -edge + lane_w * (k + 0.5);
		col *= 1.0 - 0.18 * band(x, lc - 0.95, 0.7) - 0.18 * band(x, lc + 0.95, 0.7);
	}
	// shoulders
	if (abs(x) > edge) {
		col = vec3(0.16, 0.155, 0.15) * (0.85 + 0.25 * n1 + 0.15 * n2);
		float rumble = step(0.5, fract(s / 1.4)) * band(abs(x), edge + 0.75, 0.7);
		col = mix(col, vec3(0.24), rumble * 0.7);
		rough = 0.9;
	}
	// solid edge lines
	float wl = band(x, edge, 0.22);
	float yl = band(x, -edge, 0.22);
	// dashed lane lines
	float dash = step(fract(s / 13.0), 0.42);
	float dl = 0.0;
	for (float k = 1.0; k < 3.0; k += 1.0) {
		dl = max(dl, band(x, -edge + lane_w * k, 0.16) * dash);
	}
	float paint_wear = 0.75 + 0.25 * vnoise(wp.xz * 1.7);
	col = mix(col, vec3(0.9, 0.9, 0.86) * paint_wear, max(wl, dl));
	col = mix(col, vec3(0.95, 0.72, 0.12) * paint_wear, yl);
	rough = mix(rough, 0.55, max(max(wl, dl), yl));
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
