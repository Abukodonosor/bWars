// Translucent insect wing: veined, iridescent at grazing angles.
// Also used (veins off, radial fade on) for the flap "blur fan" that sells a
// wingbeat far faster than the frame rate.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.82, 0.9, 1.0, 1.0);
uniform float alpha : hint_range(0.0, 1.0) = 0.3;
uniform float vein_strength : hint_range(0.0, 1.0) = 0.6;
uniform float iridescence : hint_range(0.0, 1.0) = 0.5;
// > 0 fades alpha in from the root (fan): radius where it reaches full.
uniform float radial_fade = 0.0;
// Set per frame by the rig: fan visibility follows flap speed.
uniform float strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	vec3 irid = 0.5 + 0.5 * vec3(sin(fres * 7.0), sin(fres * 7.0 + 2.1), sin(fres * 7.0 + 4.2));
	vec3 col = mix(tint.rgb, irid, iridescence * fres);
	// Veins: a few long ones fanning from the root plus soft cross veins.
	float along = abs(sin((lp.z - lp.x * 0.25) * 34.0));
	float cross = abs(sin(lp.x * 22.0));
	float vein = (1.0 - smoothstep(0.0, 0.1, along)) + (1.0 - smoothstep(0.0, 0.06, cross)) * 0.5;
	vein = clamp(vein, 0.0, 1.0) * vein_strength;
	float edge = COLOR.g;   // 1 at the outline (wing mesh), 0 elsewhere
	float a = alpha * (0.55 + 0.45 * fres) + vein * 0.35 + edge * 0.35 * vein_strength;
	if (radial_fade > 0.0) {
		a *= smoothstep(0.0, radial_fade, length(lp.xy));
	}
	ALBEDO = mix(col, col * 0.25, vein);
	ROUGHNESS = 0.15;
	SPECULAR = 0.8;
	RIM = 0.6;
	RIM_TINT = 0.5;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
