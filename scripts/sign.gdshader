shader_type spatial;
// Vertical neon shop sign: a column of procedural glyphs (stroke blocks like katakana/kanji at a
// distance) on a dark panel with a glowing border. Instance colour = neon tint, alpha = seed.
render_mode unshaded, cull_disabled;

varying vec4 tint;
varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	tint = COLOR;
	lp = VERTEX;
}

void fragment() {
	// unit box: local z runs across the face, y up, x is the panel thickness
	vec2 uv = vec2(lp.z + 0.5, lp.y + 0.5);
	float seed = tint.a * 97.0;
	float rows = 5.0;
	float border = step(uv.x, 0.06) + step(0.94, uv.x) + step(uv.y, 0.025) + step(0.975, uv.y);
	vec2 g = vec2(uv.x, uv.y * rows);
	float row = floor(g.y);
	vec2 f = vec2((g.x - 0.18) / 0.64, fract(g.y));
	float glyph = 0.0;
	if (f.x > 0.0 && f.x < 1.0 && f.y > 0.12 && f.y < 0.88) {
		vec2 c = floor(vec2(f.x * 4.0, (f.y - 0.12) / 0.76 * 4.0));
		float h = hash(c + vec2(row * 7.3 + seed, seed * 1.7));
		vec2 cf = fract(vec2(f.x * 4.0, (f.y - 0.12) / 0.76 * 4.0));
		float hbar = step(0.55, h) * step(0.35, cf.y) * step(cf.y, 0.65);
		float vbar = step(h, 0.4) * step(0.35, cf.x) * step(cf.x, 0.65);
		glyph = max(hbar, vbar);
	}
	float flick = 1.0;
	if (hash(vec2(seed, 3.0)) > 0.85) flick = step(0.08, fract(TIME * 0.7 + seed)) * (0.7 + 0.3 * step(0.5, fract(TIME * 9.0)));
	vec3 col = tint.rgb * (glyph * 2.6 + clamp(border, 0.0, 1.0) * 1.6) * flick + vec3(0.01, 0.012, 0.03);
	ALBEDO = col;
}
