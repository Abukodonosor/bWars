## Terrain shader snippet for map themes, spliced into the terrain shader by
## editor/map/terrain_renderer.gd. Procedural only: no textures.
##
## Walls are the raised wall mass and its cliffs; seen from the RTS camera the
## top of the wall mass is the cave ceiling, so "wall" patterns cover both.
## Patterns: 0 none, 1 honeycomb (walls), 2 growth rings (floor) + bark
## (walls), 3 soil strata (walls), 4 wet stone cracks (floor and walls),
## 5 bark stripes and moss (walls). One branch per pixel, cheap on Low.
extends RefCounted

const NONE := 0
const HONEYCOMB := 1
const RINGS := 2
const STRATA := 3
const WET_STONE := 4
const BARK := 5

const UNIFORMS := """
uniform int theme_pattern = 0;
uniform vec3 theme_tint = vec3(1.0);
uniform float theme_wet = 0.0;
uniform float theme_floor_gain = 1.0;
uniform float theme_wall_gain = 1.0;
float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.732);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = abs(dot(a, a) < dot(b, b) ? a : b);
	return smoothstep(0.40, 0.48, max(dot(g, normalize(r)), g.x));
}
"""

## Expects base, world_pos, slope, n (noise) and map_size in scope; writes base and rough.
const APPLY := """
	float wall = max(smoothstep(0.8, 2.0, world_pos.y), smoothstep(0.3, 0.65, slope));
	float rough = 0.92;
	// Underground: lighter floors, darker walls, so tunnels read (1.0 open air).
	base *= mix(theme_floor_gain, theme_wall_gain, wall);
	if (theme_pattern == 1) {
		base = mix(base, base * theme_tint, hex_edge(world_pos.xz * 0.9) * wall);
		base *= mix(1.0, 0.75 + 0.5 * hex_edge(world_pos.xz * 0.9 + 0.3), wall * 0.4);
	} else if (theme_pattern == 2) {
		float ring = abs(fract(length(world_pos.xz - map_size * 0.5) * 0.45 + n * 0.3) - 0.5);
		base = mix(base, base * theme_tint, (1.0 - smoothstep(0.03, 0.09, ring)) * (1.0 - wall) * 0.7);
		base *= mix(1.0, 0.7 + 0.5 * vnoise(vec2(world_pos.x * 0.4, world_pos.z * 4.0)), wall);
	} else if (theme_pattern == 3) {
		float band = sin(world_pos.y * 7.0 + n * 3.0) * 0.5 + 0.5;
		base = mix(base, base * theme_tint, band * wall * 0.6);
	} else if (theme_pattern == 4) {
		float crack = 1.0 - smoothstep(0.0, 0.06, abs(vnoise(world_pos.xz * 0.8) - 0.5));
		base = mix(base, base * theme_tint, crack * 0.6);
		rough = mix(0.92, 0.35, theme_wet * (1.0 - wall) * (0.6 + 0.4 * n));
	} else if (theme_pattern == 5) {
		float stripe = vnoise(vec2(world_pos.x * 3.0, world_pos.z * 0.35));
		base = mix(base, base * theme_tint, stripe * wall);
		base = mix(base, vec3(0.06, 0.11, 0.04), smoothstep(0.65, 0.9, n) * (1.0 - wall) * 0.5);
	}
	rough = theme_pattern == 4 ? rough : mix(0.92, 0.5, theme_wet * (1.0 - wall) * n);
"""
