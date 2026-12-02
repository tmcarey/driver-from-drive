shader_type spatial;
// Expressway deck surface. UV.x = lateral metres from centreline, UV.y = distance along road (metres,
// wrapped). Painted lines, soft lamp pools (lamps every 32 m, sides staggered by 16 m), faint
// asphalt grain. Toon lighting keeps the flat cel look.
render_mode diffuse_toon, specular_toon, cull_disabled;

uniform float hw = 7.25;
uniform float lane_w = 3.7;
uniform vec3 asphalt : source_color = vec3(0.105, 0.14, 0.28);
uniform vec3 paint : source_color = vec3(0.9, 0.94, 1.0);
uniform vec3 pool_col : source_color = vec3(0.45, 0.62, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float x = UV.x;
	float s = UV.y;
	float ax = abs(x);
	vec3 col = asphalt;
	// grain and long tyre-polished bands in each lane
	col *= 0.9 + 0.12 * vnoise(vec2(x * 3.0, s * 0.35)) + 0.05 * vnoise(vec2(x * 40.0, s * 40.0));
	float lane_c = fract(x / lane_w + 0.5);
	float wheel = smoothstep(0.12, 0.0, abs(abs(lane_c - 0.5) - 0.22));
	col *= 1.0 - 0.07 * wheel;
	// expansion joints every 32 m and patched resurfacing
	float joint = 1.0 - smoothstep(0.0, 0.05 + fwidth(s), abs(mod(s + 8.0, 32.0) - 16.0) - 15.92);
	col *= 1.0 - 0.35 * joint * (1.0 - smoothstep(0.5, 2.0, fwidth(s)));
	float patchv = step(0.78, vnoise(vec2(x * 0.15, s * 0.04)));
	col *= 1.0 - 0.08 * patchv;
	// paint: dashed lane dividers, solid edge lines
	float aa = fwidth(x) * 1.2;
	float pd = 0.0;
	for (int k = -1; k <= 1; k += 2) {
		float lx = float(k) * lane_w * 0.5;
		float line = 1.0 - smoothstep(0.08, 0.08 + aa, abs(x - lx));
		float dash = step(fract(s / 12.0), 0.5);
		pd = max(pd, line * dash);
	}
	float edge_x = hw - 1.35;
	pd = max(pd, 1.0 - smoothstep(0.1, 0.1 + aa, abs(ax - edge_x)));
	// far away the paint aliases: fade
	pd *= 1.0 - smoothstep(0.5, 1.5, fwidth(s) * 0.6);
	col = mix(col, paint, pd * 0.95);
	// lamp pools: elliptical, from lamp heads overhanging the outer lanes
	float pool = 0.0;
	for (int side = 0; side < 2; side++) {
		float sg = side == 0 ? 1.0 : -1.0;
		float ph = side == 0 ? 0.0 : 16.0;
		float ds = mod(s - ph + 16.0, 32.0) - 16.0;
		float dx = x - sg * (hw - 2.6);
		float r = length(vec2(dx / 5.5, ds / 7.5));
		pool += exp(-r * r * 1.6);
	}
	ALBEDO = col;
	ROUGHNESS = 0.42;
	SPECULAR = 0.5;
	EMISSION = pool_col * pool * 0.5 + paint * pd * 0.04;
}
