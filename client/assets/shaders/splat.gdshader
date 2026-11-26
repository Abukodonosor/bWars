// Ground splat left by ichor and acid: a wet, irregular blot that fades.
// Colour and fade are per instance so every splat shares one material.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_schlick_ggx;

instance uniform vec4 splat_color : source_color = vec4(0.6, 0.8, 0.2, 1.0);
instance uniform float fade = 1.0;
instance uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 c = UV - 0.5;
	float r = length(c) * 2.0;
	float a = atan(c.y, c.x);
	// Lobed outline plus a few droplets around the edge.
	float edge = 0.55 + 0.25 * noise(vec2(a * 2.5, seed)) + 0.12 * noise(c * 9.0);
	float blot = 1.0 - smoothstep(edge - 0.08, edge, r);
	float drops = step(0.82, noise(c * 14.0 + seed)) * (1.0 - smoothstep(0.7, 1.0, r));
	float m = max(blot, drops);
	ALBEDO = splat_color.rgb * (0.7 + 0.3 * r);
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	EMISSION = splat_color.rgb * 0.08;
	ALPHA = m * fade * 0.85;
}
