// Camera-facing sprite drawn without textures: 0 soft glow, 1 plus sign,
// 2 star (stun), 3 down chevrons (slow), 4 web knot (root), 5 spark streak.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform int shape = 0;
uniform float fade = 1.0;
uniform float spin = 0.0;

void vertex() {
	// Keep the quad's own scale but face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float c = cos(spin);
	float s = sin(spin);
	vec2 q = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
	float r = length(p);
	float v = 0.0;
	if (shape == 0) {
		v = pow(max(1.0 - r, 0.0), 2.0);
	} else if (shape == 1) {
		float bar_h = step(abs(q.y), 0.18) * step(abs(q.x), 0.62);
		float bar_v = step(abs(q.x), 0.18) * step(abs(q.y), 0.62);
		v = max(bar_h, bar_v) + pow(max(1.0 - r, 0.0), 3.0) * 0.4;
	} else if (shape == 2) {
		float a = atan(q.y, q.x);
		float star = 0.35 + 0.3 * abs(cos(a * 2.5));
		v = 1.0 - smoothstep(star - 0.05, star + 0.05, r);
	} else if (shape == 3) {
		float y = fract(q.y * 1.5 + 0.5);
		float chev = 1.0 - smoothstep(0.08, 0.16, abs(y - 0.5 - abs(q.x) * 0.6));
		v = chev * step(abs(q.x), 0.7) * step(r, 0.95);
	} else if (shape == 4) {
		float a = atan(q.y, q.x);
		float spokes = 1.0 - smoothstep(0.0, 0.1, abs(sin(a * 3.0)));
		float rings = 1.0 - smoothstep(0.0, 0.1, abs(sin(r * 9.0)));
		v = max(spokes, rings * 0.7) * step(r, 0.9);
	} else {
		v = pow(max(1.0 - abs(q.y) * 4.0, 0.0), 2.0) * (1.0 - smoothstep(0.6, 1.0, abs(q.x)));
	}
	ALBEDO = color.rgb;
	ALPHA = clamp(v * color.a * fade, 0.0, 1.0);
}
