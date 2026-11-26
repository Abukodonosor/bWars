// Flat ground decal for rings, auras and zones (a quad lying on the ground).
// One shader, several looks picked by `pattern`, so every ground effect shares
// one material type: 0 ring, 1 filled disc + rim (aura), 2 mist/cloud (noise),
// 3 web (radial spokes + concentric threads), 4 dust wave (thick noisy ring).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform int pattern = 0;
// Ring radius as a fraction of the quad half-size (0..1) and its width.
uniform float ring = 0.9;
uniform float width = 0.08;
// 0..1 overall fade, driven by the effect script.
uniform float fade = 1.0;
uniform float swirl_speed = 0.4;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * swirl_speed + seed;
	float band = 1.0 - smoothstep(0.0, width, abs(r - ring));
	float inside = 1.0 - smoothstep(ring - 0.02, ring + 0.02, r);
	float v = 0.0;
	if (pattern == 0) {
		v = band;
	} else if (pattern == 1) {
		float dash = 0.65 + 0.35 * sin(a * 12.0 + t * 6.0);
		v = band * dash + inside * 0.12;
	} else if (pattern == 2) {
		vec2 q = p * 2.5 + vec2(cos(t), sin(t * 0.8)) * 0.6;
		float n = noise(q) * 0.6 + noise(q * 2.3 + t) * 0.4;
		v = inside * smoothstep(0.25, 0.85, n) * (1.0 - r * 0.6) + band * 0.5;
	} else if (pattern == 3) {
		float spokes = 1.0 - smoothstep(0.0, 0.06, abs(sin(a * 4.0)));
		float rings = 1.0 - smoothstep(0.0, 0.08, abs(sin(r * 14.0)));
		v = inside * max(spokes, rings * 0.8) * (0.55 + 0.45 * r) + band * 0.6;
	} else {
		float n = noise(vec2(a * 3.0, r * 6.0) + t);
		float thick = width * (1.5 + n * 2.0);
		v = (1.0 - smoothstep(0.0, thick, abs(r - ring))) * (0.5 + 0.5 * n);
	}
	float edge = 1.0 - smoothstep(0.96, 1.0, r);
	ALBEDO = color.rgb * (1.0 + v * 0.5);
	ALPHA = clamp(v * color.a * fade * edge, 0.0, 1.0);
}
