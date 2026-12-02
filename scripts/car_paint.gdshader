shader_type spatial;
// Anime car paint: toon-lit base, a soft sky fill on upward faces, and the crisp horizon-reflection
// highlight band that cel animators paint along a car's flanks.
render_mode diffuse_toon, specular_toon;

uniform vec4 col : source_color = vec4(0.42, 0.015, 0.035, 1.0);
uniform float band = 0.7;

varying vec3 wn;
varying vec3 lp;

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lp = VERTEX;
}

void fragment() {
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 r = reflect(-v, wn);
	float up = clamp(wn.y, 0.0, 1.0);
	// reflected horizon: a thin bright band just above the reflected horizon line, dark below
	// offset by height on the body so flat panels get a single painted line, not a full wash
	float hy = r.y * 0.6 + (lp.y - 0.74) * 1.0;
	float h = smoothstep(-0.03, 0.0, hy) * (1.0 - smoothstep(0.02, 0.05, hy));
	float side = smoothstep(0.3, 0.9, 1.0 - abs(wn.y)) * 0.5 * (1.0 - smoothstep(0.5, 0.8, abs(wn.x)));
	ALBEDO = col.rgb;
	ROUGHNESS = 0.32;
	METALLIC = 0.25;
	SPECULAR = 0.6;
	RIM = 0.35;
	RIM_TINT = 0.7;
	float fr = pow(1.0 - clamp(dot(v, wn), 0.0, 1.0), 3.0);
	EMISSION = col.rgb * (0.2 + 0.2 * up) + vec3(0.18, 0.26, 0.6) * fr * 0.06 + vec3(0.55, 0.7, 1.0) * h * side * band * 0.3;
}
