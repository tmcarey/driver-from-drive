shader_type canvas_item;
// Anime night grade. Maps scene luminance onto a navy -> cobalt -> ice-blue ramp (the flat blue look
// of 80s cel animation), lets saturated reds/warm lights keep their hue, adds soft halation, faint
// chroma split, film grain and a vignette.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float grade_amt = 0.72;
uniform float grain = 0.035;
uniform float vignette = 0.5;
uniform float chroma = 0.0005;
uniform float halation = 0.2;
uniform float time_s = 0.0;
uniform float fade_in = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec3 ramp(float l) {
	vec3 c0 = vec3(0.004, 0.007, 0.025);
	vec3 c1 = vec3(0.035, 0.065, 0.2);
	vec3 c2 = vec3(0.17, 0.32, 0.7);
	vec3 c3 = vec3(0.62, 0.78, 1.0);
	vec3 c4 = vec3(0.95, 0.98, 1.0);
	if (l < 0.12) return mix(c0, c1, l / 0.12);
	if (l < 0.38) return mix(c1, c2, (l - 0.12) / 0.26);
	if (l < 0.7) return mix(c2, c3, (l - 0.38) / 0.32);
	return mix(c3, c4, clamp((l - 0.7) / 0.5, 0.0, 1.0));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	c.x *= 1.7778;
	float r = length(c);
	vec2 off = (uv - 0.5) * chroma * (1.0 + 3.0 * r);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;
	// halation: wide blurred red-shifted bloom from the mip chain
	vec3 blur = textureLod(screen_tex, uv, 4.5).rgb * 0.5 + textureLod(screen_tex, uv, 6.0).rgb * 0.5;
	col += blur * vec3(1.0, 0.55, 0.6) * halation * 0.35;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 graded = ramp(pow(1.0 - exp(-l * 1.4), 1.22));
	// keep warm, saturated light (tail lights, sodium windows) out of the blue ramp
	float warm = clamp((col.r - max(col.g, col.b)) * 2.5, 0.0, 1.0);
	float amt = grade_amt * (1.0 - warm * 0.85);
	col = mix(col, graded * (0.75 + 0.25 * length(col) / (length(graded) + 1e-3)), amt);
	// gentle shoulder
	col = col / (1.0 + col * 0.12);
	// grain + vignette
	float n = hash(uv * vec2(1920.0, 1080.0) + fract(time_s * 13.7) * 100.0) - 0.5;
	col += n * grain;
	col *= 1.0 - vignette * smoothstep(0.35, 1.05, r);
	col *= fade_in;
	COLOR = vec4(col, 1.0);
}
