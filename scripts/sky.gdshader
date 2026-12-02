shader_type sky;
// Anime night sky: deep navy zenith, a glowing city haze on the horizon, stars, thin moonlit cloud
// streaks, a big soft moon, and a far skyline silhouette with pin-prick windows.

uniform vec3 top_col : source_color = vec3(0.012, 0.02, 0.07);
uniform vec3 mid_col : source_color = vec3(0.04, 0.075, 0.2);
uniform vec3 hor_col : source_color = vec3(0.2, 0.31, 0.62);
uniform vec3 moon_dir = vec3(0.3, 0.26, -0.9);
uniform float moon_size = 0.045;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return v;
}

float cloud_dn(float az, float e) {
	vec2 cp = vec2(az * 0.9 + TIME * 0.002, 0.8 / (e + 0.1));
	float big = vnoise(cp * vec2(0.6, 0.5) + 11.0);
	return fbm(cp * vec2(1.0, 0.9) + vec2(0.0, 3.0)) * 0.75 + big * 0.35 - 0.05;
}

vec3 skyline(vec3 d, vec3 col, float e, float az) {
	for (int layer = 0; layer < 3; layer++) {
		float fl = float(layer) * 0.5;
		float w = mix(320.0, 130.0, fl);
		float x = az * w + fl * 31.0;
		float idb = floor(x);
		float fx = fract(x);
		float hb = hash(vec2(idb, 3.0 + fl * 7.0));
		float district = 0.5 + 0.5 * sin(az * 3.0 + fl * 1.7) * sin(az * 7.0 + 0.6);
		float hgt = (0.004 + hb * hb * hb * 0.05) * (0.3 + 1.0 * district) * mix(0.7, 1.0, fl);
		float gap = step(0.04, fx) * step(fx, 0.97);
		if (e < hgt && e > -0.02 && gap > 0.5) {
			vec3 bcol = mix(hor_col * 0.55, vec3(0.018, 0.03, 0.08), 0.15 + 0.85 * fl);
			vec2 wg = vec2(fx * 6.0, e * mix(1300.0, 800.0, fl));
			vec2 wf = fract(wg);
			float wr = step(0.3, wf.x) * step(wf.x, 0.7) * step(0.3, wf.y) * step(wf.y, 0.7);
			float lit = step(0.86, hash(floor(wg) + vec2(idb * 3.7, fl)));
			vec3 wc = mix(vec3(1.0, 0.82, 0.55), vec3(0.75, 0.88, 1.0), step(0.5, hash(floor(wg) + idb)));
			col = bcol + wc * wr * lit * mix(0.3, 0.6, fl);
			if (hb > 0.985 && e > hgt - 0.0012) col = vec3(1.0, 0.15, 0.1) * 1.2;
		}
	}
	// landmark: a lattice broadcast tower on the far horizon, lit warm
	float ta = az - 0.42;
	float th = 0.085;
	if (e > -0.01 && e < th) {
		float t = clamp(e / th, 0.0, 1.0);
		float hw = mix(0.0075, 0.0006, pow(t, 0.7));
		if (abs(ta) < hw) {
			float edge = smoothstep(hw * 0.65, hw, abs(ta));
			float lattice = step(0.75, fract(e * 900.0 + abs(ta) * 900.0)) + step(0.75, fract(e * 900.0 - abs(ta) * 900.0));
			vec3 tcol = vec3(1.0, 0.55, 0.22);
			col = mix(vec3(0.03, 0.03, 0.07), tcol * (0.45 + 0.6 * clamp(lattice, 0.0, 1.0)), 0.6 + 0.4 * edge);
			if (abs(e - th * 0.42) < 0.0016 || abs(e - th * 0.7) < 0.0012) col = tcol * 1.6;
		}
		col += vec3(1.0, 0.5, 0.2) * exp(-abs(ta) * 260.0) * smoothstep(th, 0.0, e) * 0.08;
	}
	return col;
}

void sky() {
	vec3 d = EYEDIR;
	float e = d.y;
	float az = atan(d.x, -d.z);
	vec3 col = mix(hor_col, mid_col, smoothstep(0.0, 0.16, e));
	col = mix(col, top_col, smoothstep(0.12, 0.55, e));
	if (e < 0.0) col = mix(hor_col * 0.8, vec3(0.03, 0.05, 0.13), smoothstep(0.0, -0.2, e));
	// city light pollution: a warm-violet glow hugging the horizon, varying around the compass
	float glow_v = 0.6 + 0.4 * sin(az * 3.0 + 1.3) * sin(az * 2.0);
	col += vec3(0.62, 0.24, 0.36) * exp(-max(e, 0.0) * 18.0) * 0.45 * glow_v;
	vec3 md = normalize(moon_dir);
	float ang = acos(clamp(dot(d, md), -1.0, 1.0));
	// halo first so clouds and skyline can sit in front of it
	col += vec3(0.5, 0.65, 1.0) * (exp(-ang * 7.0) * 0.35 + exp(-ang * 30.0) * 0.3);
	if (!AT_CUBEMAP_PASS) {
		vec2 sg = floor(vec2(az * 420.0, asin(clamp(e, -1.0, 1.0)) * 420.0));
		float st = hash(sg);
		float tw = 0.7 + 0.3 * sin(TIME * (1.0 + 3.0 * hash(sg + 2.0)) + st * 30.0);
		col += vec3(0.8, 0.88, 1.0) * step(0.9965, st) * smoothstep(0.06, 0.35, e) * (0.35 + 0.65 * hash(sg + 1.3)) * tw;
		// moon disc with a few soft maria
		float disc = 1.0 - smoothstep(moon_size - 0.002, moon_size, ang);
		vec3 rgt = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
		vec3 upv = cross(rgt, md);
		vec2 mp = vec2(dot(d, rgt), dot(d, upv)) / moon_size;
		float mar = fbm(mp * 2.2 + 4.0);
		vec3 mcol = mix(vec3(0.95, 0.97, 1.0), vec3(0.7, 0.78, 0.95), smoothstep(0.45, 0.7, mar));
		col = mix(col, mcol * 1.15, disc);
		// painted cel clouds: soft shapes in two flat tones with moonlit rims
		if (e > 0.004) {
			// azimuth noise wraps at +-PI: blend the two sides across the seam so it never shows
			float az2 = az < 0.0 ? az + 6.2831853 : az - 6.2831853;
			float wseam = 0.5 * smoothstep(2.5, 3.1415927, abs(az));
			float dn = mix(cloud_dn(az, e), cloud_dn(az2, e), wseam);
			float patch = smoothstep(0.38, 0.62, vnoise(vec2(cos(az), sin(az)) * 3.5 + 3.0));
			float hz = smoothstep(0.02, 0.07, e) * (1.0 - smoothstep(0.12, 0.24, e)) * patch;
			float shape = smoothstep(0.585, 0.6, dn) * hz;
			float core = smoothstep(0.65, 0.665, dn) * hz;
			float rim = (smoothstep(0.585, 0.6, dn) - smoothstep(0.6, 0.625, dn)) * hz;
			float lit = exp(-ang * 2.5);
			vec3 cmid = vec3(0.06, 0.1, 0.24) + vec3(0.3, 0.4, 0.65) * lit * 0.5;
			vec3 cdark = vec3(0.03, 0.05, 0.13) + vec3(0.12, 0.16, 0.3) * lit * 0.3;
			col = mix(col, cmid, shape * 0.75);
			col = mix(col, cdark, core * 0.85);
			col += vec3(0.45, 0.6, 1.0) * rim * (0.05 + 0.3 * lit);
		}
		col = skyline(d, col, e, az);
	}
	COLOR = col;
}
