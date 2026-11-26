// Ground disc under every unit: a soft dark contact shadow plus a thin
// team-coloured ring, so units separate from same-coloured ground (yellow
// ants on sand) and teams read at a glance. One material per team colour.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 team : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float shadow = 0.42;
uniform float ring = 0.55;

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float core = (1.0 - smoothstep(0.35, 0.8, d)) * shadow;
	float band = smoothstep(0.78, 0.84, d) * (1.0 - smoothstep(0.9, 0.97, d)) * ring;
	ALBEDO = mix(vec3(0.0), team.rgb, band / max(core + band, 0.001));
	ALPHA = clamp(core + band, 0.0, 1.0);
}
