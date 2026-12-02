shader_type spatial;

uniform vec3 grass_a : source_color = vec3(0.30, 0.42, 0.13);
uniform vec3 grass_b : source_color = vec3(0.52, 0.50, 0.20);
uniform vec3 dirt : source_color = vec3(0.42, 0.33, 0.20);

varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return s;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float big = fbm(wp.xz * 0.008);
	float mid = fbm(wp.xz * 0.06);
	float fine = vnoise(wp.xz * 1.3);
	vec3 col = mix(grass_a, grass_b, smoothstep(0.35, 0.7, big));
	col = mix(col, dirt, smoothstep(0.62, 0.8, mid) * 0.55);
	col *= 0.82 + 0.3 * fine;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
