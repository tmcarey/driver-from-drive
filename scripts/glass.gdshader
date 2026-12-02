shader_type spatial;
// Car glass: dark navy with a cel specular and the classic anime diagonal reflection streaks.
render_mode diffuse_toon, specular_toon, cull_disabled;

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}

void fragment() {
	float u = lpos.z * 1.1 + lpos.y * 1.8 + lpos.x * 0.3;
	float streak = smoothstep(0.0, 0.02, fract(u * 0.55) - 0.62) * (1.0 - smoothstep(0.0, 0.02, fract(u * 0.55) - 0.7));
	float streak2 = smoothstep(0.0, 0.015, fract(u * 0.55) - 0.75) * (1.0 - smoothstep(0.0, 0.015, fract(u * 0.55) - 0.77));
	ALBEDO = vec3(0.02, 0.035, 0.09);
	ROUGHNESS = 0.06;
	METALLIC = 0.5;
	SPECULAR = 0.8;
	EMISSION = vec3(0.35, 0.5, 0.85) * (streak * 0.22 + streak2 * 0.3) * smoothstep(0.35, 0.7, 1.0 - abs(lnrm.x));
}
