shader_type spatial;
// Full-screen ink pass: anime-style outlines from depth and normal discontinuities, drawn in deep
// navy and faded out with distance so the far city stays soft. Lives on a quad parented to the
// camera; POSITION puts it over the whole screen.
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D nrm_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.015, 0.02, 0.06);
uniform float strength = 0.9;
uniform float near_fade = 140.0;
uniform float far_fade = 520.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin(vec2 uv, mat4 ip) {
	float d = texture(depth_tex, uv).r;
	vec4 v = ip * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 nrm(vec2 uv) {
	vec4 nr = texture(nrm_tex, uv);
	if (nr.w > 0.5) nr.z = 1.0 - nr.z;
	return normalize(nr.xyz * 2.0 - 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	float dc = lin(uv, INV_PROJECTION_MATRIX);
	vec3 nc = nrm(uv);
	float de = 0.0;
	float ne = 0.0;
	vec2 offs[4] = {vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0)};
	for (int i = 0; i < 4; i++) {
		vec2 o = uv + offs[i] * px;
		float dn = lin(o, INV_PROJECTION_MATRIX);
		// only the nearer side of a depth step draws, so lines stay 1px and hug silhouettes
		de = max(de, (dn - dc) / dc);
		ne = max(ne, 1.0 - dot(nc, nrm(o)));
	}
	float e = max(smoothstep(0.045, 0.12, de), smoothstep(0.25, 0.5, ne) * step(dc, 300.0));
	e *= 1.0 - smoothstep(near_fade, far_fade, dc);
	// the low city under the decks stays soft: ink only at deck height and above
	float d0 = texture(depth_tex, uv).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, d0, 1.0);
	vec3 wp = (INV_VIEW_MATRIX * vec4(vp.xyz / vp.w, 1.0)).xyz;
	e *= mix(0.12, 1.0, smoothstep(10.0, 22.0, wp.y));
	ALBEDO = ink;
	ALPHA = e * strength;
}
