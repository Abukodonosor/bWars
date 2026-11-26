// Spider silk sheet: nearly invisible film crossed by radial and spiral
// threads that catch the light. Low specular so it never reads as plastic.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, diffuse_burley;

uniform vec4 tint : source_color = vec4(0.92, 0.92, 0.98, 1.0);
uniform float film = 0.07;
uniform float spokes = 42.0;
uniform float spiral = 9.0;
uniform float thread = 0.55;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float a = atan(lp.z, lp.x);
	float r = length(lp.xz);
	float fs = fract(a / 6.2831853 * spokes);
	float fr = fract(r * spiral + a * 0.16);
	// Distance to the nearest thread (0 on it), then a thin line.
	float radial = 1.0 - smoothstep(0.0, 0.05, min(fs, 1.0 - fs));
	float ring = 1.0 - smoothstep(0.0, 0.07, min(fr, 1.0 - fr));
	float t = clamp(max(radial, ring), 0.0, 1.0);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = tint.rgb;
	ROUGHNESS = 0.6;
	SPECULAR = 0.25;
	ALPHA = clamp(film * (0.6 + fres) + t * thread, 0.0, 0.85);
}
