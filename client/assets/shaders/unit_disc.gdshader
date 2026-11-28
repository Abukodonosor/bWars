// Ground disc under every unit: a soft dark contact shadow plus a thin
// team-coloured ring, so units separate from same-coloured ground (yellow
// ants on sand) and teams read at a glance. One material per team colour.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 team : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float shadow = 0.55;
uniform float ring = 0.85;

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float core = (1.0 - smoothstep(0.35, 0.8, d)) * shadow;
	// Dark hairline outside the team band so it reads on bright ground too.
	float band = smoothstep(0.76, 0.82, d) * (1.0 - smoothstep(0.9, 0.95, d)) * ring;
	float edge = smoothstep(0.9, 0.93, d) * (1.0 - smoothstep(0.95, 0.99, d)) * 0.5;
	ALBEDO = mix(vec3(0.0), team.rgb, band / max(core + band + edge, 0.001));
	ALPHA = clamp(core + band + edge, 0.0, 1.0);
}
