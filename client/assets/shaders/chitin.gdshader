// Insect cuticle for the procedural models, aiming for "real insect, readable
// at RTS distance": wet, glossy chitin (clearcoat over a darker, slightly
// rough base), micro-pitting and striation as normal detail, faceted
// compound eyes, velvety hair sheen and light bleeding through thin parts.
// Vertex COLOR.r carries baked AO from mesh_kit.gd.
//
// Per-model effects (fx_params.gd gives the model private material copies
// while they are non-zero; no instance uniforms, for GLES3 Compatibility):
//   hit_flash  0..1  brief bright flash when struck
//   dissolve   0..1  death fade; noisy discard so it reads as crumbling away
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.4, 0.2, 0.1, 1.0);
// Team colour; `team_mix` decides how much of it this part shows.
uniform vec4 team_color : source_color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float team_mix : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.42;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.35;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.12;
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
uniform vec4 band_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// Fresnel-driven emission, for crystals and glowing eyes.
uniform float fresnel_glow = 0.0;
// Cuticle micro-relief: pits (punctation) and fine striae, as normal detail.
uniform float pitting : hint_range(0.0, 1.0) = 0.0;
uniform float pit_scale = 60.0;
uniform float striae : hint_range(0.0, 1.0) = 0.0;
uniform float striae_freq = 90.0;
// Compound eye: hexagon-ish ommatidia cells (0 disables).
uniform float facets : hint_range(0.0, 1.0) = 0.0;
uniform float facet_scale = 70.0;
// Hair sheen (bees, tarantulas): velvet-like grazing highlight, kills gloss.
uniform float fuzz : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fuzz_color : source_color = vec4(1.0, 0.85, 0.6, 1.0);
// Light through thin chitin (legs, antennae, wing bases, silk).
uniform float translucency : hint_range(0.0, 1.0) = 0.0;
// Silhouette edge darkening (a soft outline): separates units from ground
// of the same colour. 0 for props.
uniform float outline : hint_range(0.0, 1.0) = 0.0;
// Vertex-colour green channel marks team-plate areas painted by the builder
// (1 = plate). Lets one mesh carry both body chitin and team armour.
uniform float team_plate_mix : hint_range(0.0, 1.0) = 0.0;

// Skinned units carry their part-space position in CUSTOM0 (see
// skin_builder.gd); props use VERTEX directly.
uniform bool skinned = false;

uniform float hit_flash = 0.0;
// 0 by day, 1 at full night (daynight/sky_cycle.gd): eyes, sacs and
// bioluminescent accents glow brighter after dark.
global uniform float night_glow;
// Fake environment reflection (env_reflect.gd keeps these in step with the
// sky): a sky / horizon / ground gradient plus a sun hot spot, looked up
// with the world reflection vector. Metal needs something to reflect; the
// GLES3 Compatibility renderer has no SSR and a weak radiance map, so this
// carries the metal look there (fake_env higher) and tops it up on Forward+.
global uniform vec4 env_sky : source_color;
global uniform vec4 env_horizon : source_color;
global uniform vec4 env_ground : source_color;
global uniform vec3 env_sun_dir;
global uniform vec4 env_sun_color : source_color;
global uniform float fake_env;
uniform float dissolve = 0.0;
// Buildings: 0..1 battle damage (cracks, soot, embers in the cracks).
uniform float damage = 0.0;
// Metal finish and evolution (tier_finish.gd): metallic plates, a slow pulse
// on emissive accents, twinkling specular sparkle, glowing seams (T3 runes).
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float glow_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 1.3;
uniform float sparkle : hint_range(0.0, 1.0) = 0.0;
uniform float seams : hint_range(0.0, 1.0) = 0.0;
uniform vec4 seam_color : source_color = vec4(1.0, 0.6, 0.2, 1.0);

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

// Distance to the nearest jittered cell centre (F1) and that centre.
vec4 cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float best = 8.0;
	vec3 best_c = vec3(0.0);
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = vec3(hash(i + g), hash(i + g + 17.1), hash(i + g + 31.7)) * 0.7 + 0.15;
		vec3 d = g + o - f;
		float dd = dot(d, d);
		if (dd < best) {
			best = dd;
			best_c = d;
		}
	}
	return vec4(best_c, sqrt(best));
}

// F2 - F1 of a jittered grid: near 0 on the borders between cells (cracks).
float cell_edge(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = vec3(hash(i + g), hash(i + g + 17.1), hash(i + g + 31.7)) * 0.8 + 0.1;
		float d = length(g + o - f);
		if (d < f1) {
			f2 = f1;
			f1 = d;
		} else if (d < f2) {
			f2 = d;
		}
	}
	return f2 - f1;
}

void vertex() {
	local_pos = skinned ? CUSTOM0.xyz : VERTEX;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (dissolve > 0.0) {
		float dn = vnoise(local_pos * 9.0) * 0.7 + vnoise(local_pos * 31.0) * 0.3;
		if (dn < dissolve * 1.15 - 0.05) {
			discard;
		}
	}
	float plate = clamp(COLOR.g < 0.5 ? 1.0 - COLOR.g * 2.0 : 0.0, 0.0, 1.0) * team_plate_mix;
	vec3 col = mix(base_color.rgb, team_color.rgb, max(team_mix, plate));
	float n = vnoise(local_pos * mottle_scale) * 0.6 + vnoise(local_pos * mottle_scale * 2.7) * 0.4;
	col *= 1.0 + (n - 0.5) * 2.0 * mottling;
	if (band_freq > 0.0) {
		float b = smoothstep(0.35, 0.65, abs(fract(dot(local_pos, band_axis) * band_freq) - 0.5) * 2.0);
		col = mix(col, band_color.rgb, b * band_strength);
	}
	float up = smoothstep(-0.4, 1.0, normalize(world_normal).y);
	col *= mix(1.0 - paint_gradient * 0.5, 1.0 + paint_gradient * 0.35, up);
	col *= COLOR.r;

	// Micro-relief as a view-space normal tilt from a local-space gradient.
	vec3 nrm = NORMAL;
	mat3 to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	float rough_mod = 1.0;
	if (pitting > 0.0) {
		vec3 p = local_pos * pit_scale;
		vec4 c = cells(p);
		// A pit is a shallow dimple around each cell centre.
		float pit = 1.0 - smoothstep(0.05, 0.42, c.w);
		vec3 tilt = to_view * (-c.xyz) * pit * pitting * 1.4;
		nrm = normalize(nrm + tilt - NORMAL * dot(tilt, NORMAL));
		// Fade the pits out with distance: sub-pixel dimples only shimmer.
		float near = 1.0 - smoothstep(12.0, 40.0, length(VERTEX));
		col *= 1.0 - pit * pitting * 0.12 * near;
		rough_mod += pit * pitting * 0.6;
	}
	if (striae > 0.0) {
		float s = sin(dot(local_pos, vec3(0.31, 0.12, 1.0)) * striae_freq + vnoise(local_pos * 20.0) * 3.0);
		vec3 tilt = to_view * vec3(0.31, 0.12, 1.0) * s * striae * 0.25;
		nrm = normalize(nrm + tilt - NORMAL * dot(tilt, NORMAL));
	}
	float facet_edge = 0.0;
	if (facets > 0.0) {
		vec4 c = cells(local_pos * facet_scale);
		// Each ommatidium is a tiny lens: bulge toward its centre, dark rim.
		vec3 tilt = to_view * (-c.xyz) * facets * 0.9;
		nrm = normalize(nrm + tilt - NORMAL * dot(tilt, NORMAL));
		facet_edge = smoothstep(0.38, 0.55, c.w) * facets;
		col *= 1.0 - facet_edge * 0.5;
	}
	NORMAL = nrm;

	vec3 ember = vec3(0.0);
	if (damage > 0.0) {
		// Cracks along cell borders appear in patches as damage grows.
		float edge = cell_edge(local_pos * 2.2);
		float patch = vnoise(local_pos * 1.3 + 7.0);
		float crack = (1.0 - smoothstep(0.02, 0.07, edge)) * smoothstep(patch - 0.1, patch + 0.1, damage * 1.2);
		float soot = smoothstep(0.35, 0.85, vnoise(local_pos * 1.1 + 3.0) + damage * 0.5) * damage;
		col = mix(col, col * 0.35, soot * 0.6);
		col *= 1.0 - crack * 0.8;
		ember = vec3(1.0, 0.35, 0.06) * crack * smoothstep(0.6, 1.0, damage) * 1.5;
	}

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	col *= 1.0 - outline * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * 0.7;
	vec3 emit = emission_color.rgb * (emission_energy + fres * fresnel_glow) * (1.0 + 1.4 * night_glow);
	if (fuzz > 0.0) {
		// Velvet: hair scatters light at grazing angles and never looks wet.
		float v = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
		col = mix(col, col * 0.75 + fuzz_color.rgb * 0.25, fuzz * 0.5);
		emit += fuzz_color.rgb * v * fuzz * 0.12 * up;
	}
	emit *= 1.0 + glow_pulse * sin(TIME * pulse_speed + local_pos.x * 4.0 + local_pos.z * 3.0);
	if (metallic > 0.0 && fake_env > 0.0) {
		vec3 rv = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
		vec3 env = rv.y > 0.0 ? mix(env_horizon.rgb, env_sky.rgb, smoothstep(0.0, 0.6, rv.y))
				: mix(env_horizon.rgb, env_ground.rgb, smoothstep(0.0, 0.35, -rv.y));
		float gloss = 1.0 - clamp(roughness, 0.0, 1.0);
		// Sun glint: tight on polished plates, broad on dull ones.
		float sp = pow(max(dot(rv, normalize(env_sun_dir)), 0.0), mix(8.0, 160.0, gloss * gloss));
		env += env_sun_color.rgb * sp * 2.5 * gloss;
		// Metal tints what it reflects; grazing angles reflect more.
		emit += env * col * metallic * fake_env * gloss * mix(0.45, 1.0, fres) * (1.0 - fuzz);
	}
	float glint = 0.0;
	if (sparkle > 0.0) {
		// Tiny facets that catch the light and twinkle; faded with distance
		// so they never shimmer at RTS zoom-out.
		vec3 cell = floor(local_pos * 70.0);
		float h = hash(cell);
		glint = step(1.0 - 0.04 * sparkle, h) * (0.5 + 0.5 * sin(TIME * 3.0 + h * 40.0));
		glint *= (1.0 - smoothstep(14.0, 45.0, length(VERTEX))) * up;
		emit += vec3(1.0, 0.95, 0.85) * glint * 0.5;
	}
	if (seams > 0.0) {
		// Glowing seams between armour cells (the T3 runes): cracks lit from
		// inside, breathing slowly; stronger at night through night_glow.
		float seam = (1.0 - smoothstep(0.015, 0.06, cell_edge(local_pos * 5.0))) * seams;
		col *= 1.0 - seam * 0.6;
		emit += seam_color.rgb * seam * (1.1 + 0.5 * sin(TIME * 1.6)) * (1.0 + night_glow);
	}
	emit += vec3(1.0, 0.9, 0.8) * hit_flash * 0.9 + ember;

	ALBEDO = col;
	ROUGHNESS = clamp(roughness * (0.8 + 0.4 * n) * rough_mod * (1.0 - glint * 0.8) + fuzz * 0.5, 0.04, 1.0);
	SPECULAR = min(specular * (1.0 - fuzz * 0.6) * (1.0 + glint), 1.0);
	METALLIC = metallic * (1.0 - fuzz);
	CLEARCOAT = clearcoat * (1.0 - fuzz) * (1.0 - facet_edge * 0.5);
	CLEARCOAT_ROUGHNESS = clearcoat_roughness;
	RIM = rim;
	RIM_TINT = rim_tint;
	BACKLIGHT = col * translucency * 1.5;
	EMISSION = emit;
}
