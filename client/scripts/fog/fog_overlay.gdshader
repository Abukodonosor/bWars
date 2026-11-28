// Fog of war mask, drawn as a full-screen pass over the opaque scene. Each
// pixel's world position is rebuilt from the depth buffer, so the fog follows
// terrain heights and covers doodads without touching their materials.
// fog_tex: R = 0 unexplored, ~0.5 explored, 1 visible (one texel per vision
// cell, linear filtered); prev_tex is the previous grid, blended in over a
// short time so edges glide instead of popping.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform sampler2D prev_tex : filter_linear, repeat_disable;
uniform float blend = 1.0;
// World rect covered by the grid: x, z, width, depth.
uniform vec4 map_rect = vec4(0.0, 0.0, 128.0, 128.0);
// One texel in uv (1 / texture size).
uniform vec2 texel = vec2(0.01, 0.01);
uniform int taps = 9;
uniform float animate = 1.0;
uniform vec3 unexplored_color : source_color = vec3(0.0, 0.0, 0.0);
// Neutral near-black: explored ground reads darker and desaturated, never tinted.
uniform vec3 explored_color : source_color = vec3(0.012, 0.013, 0.016);
uniform float explored_alpha = 0.7;

void vertex() {
	// A 2x2 quad becomes the whole screen.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float sample_fog(vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return mix(texture(prev_tex, uv).r, texture(fog_tex, uv).r, blend);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz - map_rect.xy) / map_rect.zw;
	// Soft edges: a blur 1.5 texels wide on top of the linear filter, so the
	// vision edge is a gradient, not a rim.
	float v = sample_fog(uv);
	vec2 o = texel * 1.5;
	if (taps >= 5) {
		float s = v * 2.0;
		s += sample_fog(uv + vec2(o.x, 0.0)) + sample_fog(uv - vec2(o.x, 0.0));
		s += sample_fog(uv + vec2(0.0, o.y)) + sample_fog(uv - vec2(0.0, o.y));
		float n = 6.0;
		if (taps >= 9) {
			s += sample_fog(uv + o) + sample_fog(uv - o);
			s += sample_fog(uv + vec2(o.x, -o.y)) + sample_fog(uv + vec2(-o.x, o.y));
			n = 10.0;
		}
		v = s / n;
	}
	// Gentle drifting wisps along the edges (not inside clear or black areas).
	float edge = 1.0 - abs(v * 2.0 - 1.0);
	float wisp = noise(world.xz * 0.35 + vec2(TIME * 0.05, TIME * 0.03)) - 0.5;
	v = clamp(v + wisp * 0.18 * animate * max(edge, 0.25 * step(v, 0.6)), 0.0, 1.0);
	float a;
	vec3 col;
	if (v <= 0.5) {
		float t = smoothstep(0.0, 0.5, v);
		a = mix(1.0, explored_alpha, t);
		col = mix(unexplored_color, explored_color, t);
	} else {
		// Wide, eased falloff from clear to explored-dim (no bright band).
		a = explored_alpha * (1.0 - smoothstep(0.52, 0.98, v));
		col = explored_color;
	}
	ALBEDO = col;
	ALPHA = a;
}
