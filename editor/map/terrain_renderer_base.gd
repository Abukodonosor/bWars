## Shader sources of terrain_renderer.gd (split out to keep files short).
## terrain_renderer.gd extends this; always instantiate that one.
extends Node3D

const TERRAIN_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform bool show_grid = false;
uniform float cell_size = 2.0;
uniform vec3 brush_pos = vec3(-1000.0);
uniform float brush_radius = 0.0;
uniform vec4 brush_color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform vec2 map_size = vec2(128.0);
varying vec3 world_pos;
varying float slope;
//THEME_UNIFORMS

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
//GROUND_UNIFORMS

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = 1.0 - NORMAL.y;
//GROUND_VERTEX
}

void fragment() {
	// Vertex colours are authored in sRGB (the map file's hex colours).
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	// Two octaves of value noise break up flat vertex colours like a painted texture.
	float n = vnoise(world_pos.xz * 1.7) * 0.6 + vnoise(world_pos.xz * 6.0) * 0.4;
	// The ground is a backdrop: darker, desaturated earth so yellow and
	// bright units read on it. Big moss/earth patches add variation.
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, 0.55) * 0.72;
	float moss = vnoise(world_pos.xz * 0.22);
	base *= mix(vec3(1.0, 0.94, 0.86), vec3(0.86, 0.98, 0.84), moss);
	base *= 0.8 + 0.3 * n;
	// Cliffs read as bare earth.
	base = mix(base, vec3(0.11, 0.08, 0.055), smoothstep(0.3, 0.65, slope));
//THEME_APPLY
//GROUND_APPLY
	vec2 edge = min(world_pos.xz, map_size - world_pos.xz);
	base *= mix(0.55, 1.0, smoothstep(0.0, 3.0, min(edge.x, edge.y)));
	if (show_grid) {
		vec2 g = abs(fract(world_pos.xz / cell_size + 0.5) - 0.5) / fwidth(world_pos.xz / cell_size);
		float line = 1.0 - min(min(g.x, g.y), 1.0);
		base = mix(base, vec3(0.0), line * 0.35);
	}
	if (brush_radius > 0.0) {
		float d = distance(world_pos.xz, brush_pos.xz);
		float w = fwidth(d) * 1.5;
		float ring = smoothstep(brush_radius - w * 2.0, brush_radius - w, d) - smoothstep(brush_radius, brush_radius + w, d);
		float inner = (1.0 - smoothstep(0.0, brush_radius, d)) * 0.12;
		base = mix(base, brush_color.rgb, clamp(ring * 0.95 + inner, 0.0, 1.0));
		EMISSION = brush_color.rgb * ring * 0.6;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always;
uniform vec4 deep : source_color = vec4(0.07, 0.19, 0.27, 0.86);
uniform vec4 shallow : source_color = vec4(0.22, 0.42, 0.48, 0.7);
varying vec3 world_pos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float t = TIME * 0.35;
	float n = vnoise(world_pos.xz * 0.45 + vec2(t, t * 0.6)) * 0.6 + vnoise(world_pos.xz * 1.3 - vec2(t * 0.8, t)) * 0.4;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec4 c = mix(deep, shallow, n * 0.35 + fres * 0.35);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.05 + n * 0.1;
	SPECULAR = 0.8;
}
"""
