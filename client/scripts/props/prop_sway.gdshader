// Ambient props (client/scripts/props): vertex colours as albedo, UV2.x as
// glow, COLOR.a as the wind sway weight. sway_amount is 0 on the Low tier.
shader_type spatial;
render_mode cull_disabled;

uniform float sway_amount = 1.0;
uniform float wind_speed = 1.3;
varying float glow;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float w = COLOR.a * sway_amount;
	float t = TIME * wind_speed + wp.x * 0.15 + wp.z * 0.11;
	VERTEX.x += sin(t) * w * 0.35;
	VERTEX.z += cos(t * 0.8) * w * 0.25;
	glow = UV2.x;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = 0.8;
	EMISSION = c * glow * 2.0;
}
