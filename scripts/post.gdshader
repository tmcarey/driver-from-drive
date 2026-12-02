shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float speed_k = 0.0;
uniform float chroma = 0.0;
uniform float dmg = 0.0;
uniform float vignette = 0.42;
uniform float time_s = 0.0;

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - vec2(0.5, 0.45);
	c.x *= 1.7778;
	float r = length(c);
	vec2 dv = normalize(c + 1e-5);
	float ca = (chroma * 0.008 + speed_k * 0.0015) * r;
	vec2 dvs = vec2(dv.x / 1.7778, dv.y);
	vec3 col;
	col.r = texture(screen_tex, uv + dvs * ca).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - dvs * ca).b;
	// speed lines: thin radial streaks that flicker
	float ang = atan(c.y, c.x);
	float slot = floor(ang * 90.0);
	float phase = floor(time_s * 18.0);
	float on = step(0.93, hash(slot * 13.7 + phase * 7.1));
	float along = fract(r * 2.5 - time_s * 4.0 + hash(slot) );
	float lines = on * smoothstep(0.35, 0.85, r) * smoothstep(0.0, 0.3, along) * speed_k;
	col += vec3(0.9, 0.95, 1.0) * lines * 0.22;
	// vignette (stronger at speed)
	float vig = vignette + speed_k * 0.15;
	col *= 1.0 - vig * smoothstep(0.45, 1.05, r);
	// damage: red edges
	col = mix(col, vec3(0.75, 0.04, 0.02), clamp(dmg, 0.0, 1.0) * smoothstep(0.35, 1.0, r) * 0.8);
	COLOR = vec4(col, 1.0);
}
