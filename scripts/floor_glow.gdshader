shader_type spatial;
// Light spilling onto the asphalt from a lamp: a streak that starts at the bumper and fades away
// from the car. Mixed (not added) so red stays red over the blue road instead of turning magenta.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 col : source_color = vec4(1.0, 0.05, 0.02, 1.0);
uniform float intensity = 0.5;

void fragment() {
	// UV.y = 0 at the bumper end, 1 far end; UV.x across
	float along = UV.y;
	// a cone: narrow under the lamp, spreading and fading as it runs back over the asphalt
	float x = (UV.x - 0.5) * 2.0 / (0.55 + 0.45 * along);
	float a = exp(-x * x * 2.2) * clamp(1.0 - x * x * 0.25, 0.0, 1.0) * pow(1.0 - along, 2.2) * smoothstep(0.0, 0.1, along);
	ALBEDO = col.rgb * 1.3;
	ALPHA = clamp(a * intensity, 0.0, 1.0);
}
