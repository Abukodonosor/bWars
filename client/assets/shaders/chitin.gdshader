// Stylized chitin: hand-painted look for the procedural insect models.
// The "painted" part is faked cheaply: a top-lit gradient, baked vertex AO
// (COLOR.r from mesh_kit.gd), soft mottling and a tinted rim, on top of
// regular PBR with clearcoat for the glossy chitin sheen.
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.4, 0.2, 0.1, 1.0);
// Team colour; `team_mix` decides how much of it this part shows.
uniform vec4 team_color : source_color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float team_mix : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.42;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.35;
uniform float rim : hint_range(0.0, 1.0) = 0.55;
uniform float rim_tint : hint_range(0.0, 1.0) = 0.5;
uniform float mottling : hint_range(0.0, 1.0) = 0.18;
uniform float mottle_scale = 7.0;
// Painted gradient: how much brighter tops are than undersides.
uniform float paint_gradient : hint_range(0.0, 1.0) = 0.35;
// Stripes along `band_axis` in mesh space (abdomen/leg banding); 0 disables.
uniform float band_freq = 0.0;
uniform vec3 band_axis = vec3(0.0, 0.0, 1.0);
uniform float band_strength : hint_range(0.0, 1.0) = 0.35;
// Colour the bands blend toward (dark by default; light for tarantula legs).
uniform vec4 band_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// Fresnel-driven emission, for crystals and glowing eyes.
uniform float fresnel_glow = 0.0;

varying vec3 local_pos;
varying vec3 world_normal;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	local_pos = VERTEX;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = mix(base_color.rgb, team_color.rgb, team_mix);
	float n = vnoise(local_pos * mottle_scale) * 0.6 + vnoise(local_pos * mottle_scale * 2.7) * 0.4;
	col *= 1.0 + (n - 0.5) * 2.0 * mottling;
	if (band_freq > 0.0) {
		float b = smoothstep(0.35, 0.65, abs(fract(dot(local_pos, band_axis) * band_freq) - 0.5) * 2.0);
		col = mix(col, band_color.rgb, b * band_strength);
	}
	float up = smoothstep(-0.4, 1.0, normalize(world_normal).y);
	col *= mix(1.0 - paint_gradient * 0.5, 1.0 + paint_gradient * 0.35, up);
	col *= COLOR.r;
	ALBEDO = col;
	ROUGHNESS = clamp(roughness * (0.8 + 0.4 * n), 0.04, 1.0);
	SPECULAR = specular;
	CLEARCOAT = clearcoat;
	CLEARCOAT_ROUGHNESS = 0.2;
	RIM = rim;
	RIM_TINT = rim_tint;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	EMISSION = emission_color.rgb * (emission_energy + fres * fresnel_glow);
}
