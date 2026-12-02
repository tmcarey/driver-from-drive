shader_type spatial;
// City building, painted like an anime background rather than lit like a model: near-silhouette navy
// masses that fade into a lighter blue haze with distance, a soft city glow rising from street level,
// no visible window grid, only scattered lit windows and the odd lit office floor, and a thin moonlit
// rim on the moon-facing roof edges.
// INSTANCE_CUSTOM: r = seed, g = top height (m), b = style (0 office, 1 apartment, 2 glass), a = lit share.
render_mode diffuse_toon, specular_toon;

uniform vec3 origin = vec3(0.0);
uniform vec3 moon_xz = vec3(0.33, 0.0, -0.94);
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 cdat;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + origin;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cdat = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 n = abs(wnrm);
	float top = cdat.g;
	float style = cdat.b;
	vec3 cam = CAMERA_POSITION_WORLD + origin;
	float dist = length(wpos.xz - cam.xz);
	float haze = smoothstep(250.0, 1700.0, dist);
	float tone = hash(vec2(cdat.r, 1.0));
	// painted mass colour: deep navy up close, lifting toward the horizon haze far away
	vec3 near_c = mix(vec3(0.006, 0.009, 0.026), vec3(0.013, 0.018, 0.045), tone);
	vec3 far_c = mix(vec3(0.060, 0.085, 0.20), vec3(0.075, 0.10, 0.23), tone);
	vec3 base = mix(near_c, far_c, haze);
	// city glow rising from the streets, stronger in the distance where it reads as haze
	float glow = exp(-max(wpos.y, 0.0) / mix(10.0, 40.0, haze));
	vec3 glow_c = vec3(0.06, 0.07, 0.17) * (0.35 + 0.9 * haze) * glow;
	vec3 emit = glow_c;
	float moon_face = clamp(dot(normalize(wnrm.xz), normalize(moon_xz.xz)), 0.0, 1.0);
	if (n.y > 0.5) {
		ALBEDO = base * 0.5;
		emit += base * 0.25;
		ROUGHNESS = 0.95;
	} else {
		// faces turned to the moon get a second, lighter flat tone (two-tone cel painting)
		vec3 face_c = base * mix(0.75, 1.35, step(0.35, moon_face));
		float u = n.x > 0.5 ? wpos.z : wpos.x;
		float face = n.x > 0.5 ? (wnrm.x > 0.0 ? 1.0 : 2.0) : (wnrm.z > 0.0 ? 3.0 : 4.0);
		vec2 cell = style < 0.5 ? vec2(3.2, 3.6) : (style < 1.5 ? vec2(4.0, 3.0) : vec2(1.8, 3.6));
		cell *= vec2(0.75 + 0.6 * hash(vec2(cdat.r, 4.0)), 0.85 + 0.3 * hash(vec2(cdat.r, 5.0)));
		vec2 g = vec2(u / cell.x, wpos.y / cell.y);
		vec2 id = floor(g);
		vec2 f = fract(g);
		float win = step(0.22, f.x) * step(f.x, 0.78) * step(0.28, f.y) * step(f.y, 0.72);
		if (style > 1.5) win = step(0.1, f.x) * step(f.x, 0.9) * step(0.2, f.y) * step(f.y, 0.8);
		float r = hash(id + vec2(cdat.r * 91.7 + face * 13.1, cdat.r * 17.3));
		// lights come in clusters: a few occupied floors, a few lit runs along them
		float floor_k = hash(vec2(id.y, cdat.r * 53.0 + face));
		float run = hash(vec2(floor(id.x / 4.0), id.y + cdat.r * 7.0 + face));
		float office = step(0.93, hash(vec2(floor(id.y), cdat.r * 31.0 + face))) * step(style, 0.5);
		float lit = step(1.0 - cdat.a * 1.6, r) * step(0.35, floor_k) * step(0.3, run);
		lit = max(lit, office * step(0.15, r));
		lit *= step(0.1, hash(vec2(cdat.r, 9.0)));
		float tint = hash(id * 1.7 + cdat.r);
		vec3 wc = tint < 0.6 ? vec3(1.0, 0.76, 0.45) : (tint < 0.93 ? vec3(0.7, 0.82, 1.0) : vec3(0.6, 1.0, 0.85));
		float body = step(3.0, wpos.y) * step(wpos.y, top - 1.2);
		vec3 pattern = wc * win * lit * (0.55 + 0.9 * hash(id + 3.1));
		float aa = clamp(max(fwidth(g.x), fwidth(g.y)) * 2.0 - 0.35, 0.0, 1.0);
		vec3 avg = wc * cdat.a * 0.22;
		emit += mix(pattern, avg, aa) * body * mix(1.6, 1.0, haze);
		ALBEDO = face_c * 0.55;
		emit += face_c * 0.3;
		ROUGHNESS = 0.9;
		// thin moonlit rim along the roof line on moon-facing sides
		emit += vec3(0.25, 0.36, 0.7) * step(top - 0.45, wpos.y) * moon_face * 0.35 * (1.0 - haze * 0.6);
	}
	EMISSION = emit;
}
