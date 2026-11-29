## Ground splat for the terrain renderer: each terrain type id picks a layer
## in client/scripts/map_theme/ground_layers.gd, whose detail patterns
## (cracked plates, fissures, grass blades, gravel, sand ripples, scorch,
## leaf litter) are written per vertex into CUSTOM0 / CUSTOM1 and averaged
## over the four cells around the vertex, so layers blend as smoothly as the
## colours. The shader snippets draw the patterns procedurally (no textures).
## Unknown ids carry no detail and the default roughness: the old look.
## ground_detail: 0 none (Low), 1 cracks + grass + ripples, 2 everything.
extends RefCounted

const GroundLayers = preload("res://scripts/map_theme/ground_layers.gd")

const CHANNELS := ["cracks", "fissure", "grass", "gravel", "ripple", "scorch", "leaves"]
const DEFAULT_ROUGH := 0.92
const FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)

const VERTEX := """
	g0 = CUSTOM0;
	g1 = CUSTOM1;
"""

const UNIFORMS := """
uniform int ground_detail = 2;
varying vec4 g0;
varying vec4 g1;
vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}
// Voronoi: x = distance to the nearest plate edge (F2 - F1), y = plate id.
vec2 plates(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float f1 = 8.0; float f2 = 8.0; float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash2(i + o) * 0.85 - f;
			float d = dot(r, r);
			if (d < f1) { f2 = f1; f1 = d; id = hash(i + o); } else if (d < f2) { f2 = d; }
		}
	}
	return vec2(sqrt(f2) - sqrt(f1), id);
}
// Round dots on a jittered grid: x = 1 inside a dot, y = its shade.
vec2 dots(vec2 p, float r) {
	vec2 i = floor(p);
	vec2 c = hash2(i) * 0.6 + 0.2;
	float d = length(fract(p) - c);
	return vec2(1.0 - smoothstep(r * 0.7, r, d), hash(i + 3.1));
}
"""

## After the theme pattern: base, rough, n and world_pos in scope.
const APPLY := """
	float far = 1.0 - smoothstep(0.08, 0.35, fwidth(world_pos.x));
	if (ground_detail > 0 && far > 0.0) {
		vec2 gp = world_pos.xz;
		if (g0.x > 0.01) {
			vec2 v = plates(gp * 0.55 + vnoise(gp * 0.8) * 0.35);
			float crack = 1.0 - smoothstep(0.02, 0.07, v.x);
			float rim = 1.0 - smoothstep(0.07, 0.2, v.x);
			vec3 plate = base * (0.92 + 0.16 * v.y) * (1.0 + 0.22 * rim);
			base = mix(base, mix(plate, base * 0.32, crack), g0.x * far);
		}
		if (g0.z > 0.01) {
			float blades = smoothstep(0.5, 0.95, vnoise(vec2(gp.x * 7.0 + vnoise(gp * 1.3) * 3.0, gp.y * 2.2)));
			float clump = vnoise(gp * 0.6);
			vec3 green = base * mix(vec3(0.78, 1.12, 0.66), vec3(1.08, 1.18, 0.8), blades);
			base = mix(base, green * (0.85 + 0.3 * clump), g0.z * far);
		}
		if (g1.x > 0.01) {
			float rip = sin(dot(gp, vec2(0.8, 0.45)) * 3.2 + vnoise(gp * 0.35) * 6.0) * 0.5 + 0.5;
			base = mix(base, base * (0.86 + 0.24 * rip), g1.x * far);
		}
		if (ground_detail > 1) {
			if (g0.y > 0.01) {
				float line = abs(vnoise(vec2(gp.x * 0.35, gp.y * 1.1) + vnoise(gp * 0.5) * 1.5) - 0.5);
				base = mix(base, base * 0.4, (1.0 - smoothstep(0.01, 0.035, line)) * g0.y * far);
			}
			if (g0.w > 0.01) {
				vec2 d = dots(gp * 2.2, 0.32);
				base = mix(base, mix(vec3(0.16, 0.15, 0.13), vec3(0.42, 0.4, 0.36), d.y), d.x * g0.w * far);
			}
			if (g1.y > 0.01) {
				float soot = smoothstep(0.3, 0.8, vnoise(gp * 0.4) * 0.7 + n * 0.3);
				base = mix(base, base * 0.25 + vec3(0.01, 0.008, 0.006), soot * g1.y);
			}
			if (g1.z > 0.01) {
				vec2 d = dots(gp * 1.4 + vnoise(gp * 2.0) * 0.4, 0.42);
				vec3 leaf = mix(vec3(0.35, 0.16, 0.04), vec3(0.55, 0.32, 0.06), d.y);
				base = mix(base, leaf, d.x * g1.z * 0.8 * far);
			}
		}
	}
	rough = min(rough, g1.w);
"""


## terrain type index -> [c0: Color, c1: Color] for `terrain_types`.
static func palette(terrain_types: Array) -> Array:
	var out: Array = []
	for t: Dictionary in terrain_types:
		var layer := GroundLayers.layer(str(t.get("id", "")))
		var pat: Dictionary = layer.get("pattern", {})
		var v: Array[float] = []
		for ch: String in CHANNELS:
			v.append(float(pat.get(ch, 0.0)))
		out.append([Color(v[0], v[1], v[2], v[3]),
			Color(v[4], v[5], v[6], float(layer.get("roughness", DEFAULT_ROUGH)))])
	return out


## Averages the up-to-four cells around vertex (x, y) into c0 / c1.
static func append_vertex(map, pal: Array, x: int, y: int, c0: PackedFloat32Array, c1: PackedFloat32Array) -> void:
	var a := Color(0, 0, 0, 0)
	var b := Color(0, 0, 0, 0)
	var n := 0
	for oy in [-1, 0]:
		for ox in [-1, 0]:
			var cx: int = x + ox
			var cy: int = y + oy
			if cx >= 0 and cy >= 0 and cx < map.width and cy < map.height:
				var t: int = map.terrain[cy * map.width + cx]
				if t < pal.size():
					a += pal[t][0]
					b += pal[t][1]
				else:
					b.a += DEFAULT_ROUGH
				n += 1
	a /= maxf(n, 1)
	b /= maxf(n, 1)
	c0.append_array([a.r, a.g, a.b, a.a])
	c1.append_array([b.r, b.g, b.b, b.a])


static func detail_for(level: String) -> int:
	return 0 if level == "low" else (1 if level == "med" else 2)
