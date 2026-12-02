shader_type spatial;
// City floor far below the deck: dark blocks, a street grid (64 m pitch) with sodium streetlights and
// streams of head/tail lights. origin keeps the pattern stable across world rebases.
render_mode unshaded;

uniform float water_cell = 1100.0;
uniform float water_t = 0.34;
uniform vec3 moon_dir = vec3(0.32, 0.24, -0.92);
uniform vec3 sky_hor : source_color = vec3(0.2, 0.31, 0.62);

uniform vec3 origin = vec3(0.0);
varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float ihash(ivec2 c) {
	uint h = (uint(c.x) * 73856093u) ^ (uint(c.y) * 19349663u);
	h = h ^ (h >> 13u);
	h = h * 1274126177u;
	return float((h >> 8u) & 65535u) / 65535.0;
}

float water_n(vec2 a) {
	vec2 f = a / water_cell;
	vec2 i = floor(f);
	vec2 t = f - i;
	t = t * t * (3.0 - 2.0 * t);
	ivec2 ii = ivec2(i);
	float x0 = mix(ihash(ii), ihash(ii + ivec2(1, 0)), t.x);
	float x1 = mix(ihash(ii + ivec2(0, 1)), ihash(ii + ivec2(1, 1)), t.x);
	return mix(x0, x1, t.y);
}

float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + origin;
}

void fragment() {
	vec2 p = wpos.xz;
	const float PITCH = 64.0;
	const float ST = 14.0;
	vec2 g = mod(p, PITCH);
	vec2 cid = floor(p / PITCH);
	vec3 col = vec3(0.012, 0.017, 0.042) * (0.55 + 0.9 * hash(cid));
	float sx = step(PITCH - ST, g.x);
	float sz = step(PITCH - ST, g.y);
	float street = max(sx, sz);
	col = mix(col, vec3(0.007, 0.01, 0.026), street);
	float aa = clamp(fwidth(p.x) * 0.15, 0.0, 1.0);
	vec3 emit = vec3(0.0);
	// streetlight dots along both kerbs
	for (int ax = 0; ax < 2; ax++) {
		float along = ax == 0 ? p.y : p.x;
		float across = ax == 0 ? g.x : g.y;
		float on = ax == 0 ? sx : sz;
		float lx = abs(across - (PITCH - ST * 0.5)) - ST * 0.5 + 1.0;
		float lz = abs(mod(along, 22.0) - 11.0);
		float dotv = exp(-(lx * lx + lz * lz) * 2.5);
		float litst = step(0.2, hash(vec2(floor((ax == 0 ? p.x : p.y) / PITCH), 11.0 + float(ax))));
		float pool = exp(-(lx * lx + lz * lz) * 0.035);
		emit += vec3(1.0, 0.55, 0.22) * (dotv * 1.1 + pool * 0.07) * on * litst;
		// car light streams: two directions per street
		float lane = across - (PITCH - ST * 0.5);
		float dirn = lane > 0.0 ? 1.0 : -1.0;
		float seg = (along + dirn * TIME * 14.0 * (0.8 + 0.4 * hash(vec2(floor(p / PITCH)))));
		float slot = floor(seg / 9.0);
		float has = step(0.72, hash(vec2(slot, floor((ax == 0 ? p.x : p.y) / PITCH) + float(ax) * 7.0)));
		float fz = abs(fract(seg / 9.0) - 0.5) * 9.0;
		float fx = abs(abs(lane) - 2.5);
		float arterial = step(0.7, hash(vec2(floor((ax == 0 ? p.x : p.y) / PITCH), 5.0 + float(ax))));
		float car = has * exp(-(fx * fx * 4.0 + fz * fz * 1.5)) * on * arterial;
		emit += (dirn > 0.0 ? vec3(1.0, 0.15, 0.08) : vec3(1.0, 0.9, 0.75)) * car * 1.6;
	}
	// a sea of small lights inside the blocks: courtyards, signs, shop fronts
	vec2 lc = floor(p / 5.0);
	float lh = hash(lc + 41.0);
	vec2 lf = fract(p / 5.0) - 0.5;
	float ld = exp(-dot(lf, lf) * 60.0) * step(0.95, lh) * (1.0 - max(sx, sz));
	float lt = hash(lc + 7.0);
	emit += (lt < 0.6 ? vec3(1.0, 0.7, 0.4) : (lt < 0.9 ? vec3(0.6, 0.75, 1.0) : vec3(1.0, 0.4, 0.6))) * ld * 1.1;
	vec3 land = col + emit * (1.0 - smoothstep(0.0, 1.0, aa) * 0.6);
	// --- the bay: dark water, sky fresnel, a moon glitter path, embankment lights along the shore
	float wn = water_n(p);
	float wet = 1.0 - smoothstep(water_t - 0.004, water_t + 0.004, wn);
	if (wet > 0.0) {
		vec3 v = normalize(wpos - (INV_VIEW_MATRIX[3].xyz + origin));
		vec2 rp = p * vec2(0.06, 0.6) + vec2(TIME * 0.35, TIME * 0.6);
		float rip = vn(rp) * 0.6 + vn(rp * 2.7 + 3.0) * 0.4;
		vec3 n = normalize(vec3((rip - 0.5) * 0.08, 1.0, (vn(rp * 1.3 + 7.0) - 0.5) * 0.25));
		vec3 r = reflect(v, n);
		float fres = pow(1.0 - max(-v.y, 0.0), 4.0);
		vec3 water = vec3(0.006, 0.01, 0.03) + sky_hor * fres * 0.45;
		float glit = pow(max(dot(r, normalize(moon_dir)), 0.0), 900.0);
		water += vec3(0.75, 0.85, 1.0) * glit * 6.0 * step(0.45, rip);
		// distant city light reflections: thin shimmering horizontal flecks
		float fleck = step(0.93, vn(p * vec2(0.5, 3.0) + vec2(0.0, TIME * 0.8))) * fres;
		water += vec3(0.6, 0.7, 1.0) * fleck * 0.35;
		// the far shore's lights mirrored as long shimmering vertical streaks, broken by ripples
		float az = atan(v.x, -v.z);
		float cid = floor(az * 700.0);
		float sh = hash(vec2(cid, 3.0));
		float brk = step(0.42, vn(vec2(cid * 0.7, length(p - (INV_VIEW_MATRIX[3].xyz + origin).xz) * 0.05 - TIME * 0.6)));
		float strk = step(0.82, sh) * brk * smoothstep(0.55, 0.9, fres);
		vec3 scol = hash(vec2(cid, 8.0)) < 0.6 ? vec3(1.0, 0.7, 0.4) : vec3(0.6, 0.75, 1.0);
		water += scol * strk * (0.25 + 0.5 * hash(vec2(cid, 5.0)));
		float shore = smoothstep(0.012, 0.0, abs(wn - water_t));
		float lamps = step(0.75, fract((p.x + p.y) / 18.0)) * shore;
		water += vec3(1.0, 0.65, 0.3) * lamps * 1.4 + vec3(0.1, 0.15, 0.3) * shore * 0.4;
		land = mix(land, water, wet);
	}
	ALBEDO = land;
}
