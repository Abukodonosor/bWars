## Metal palettes per faction (user style order: alien, metallic, shining).
## Plates are metal colours (they read through metallic reflections, so they
## are brighter than the old matte albedos); legs are the dark soft joints.
## `seam` is the glow colour of tier 3 runes and the evolve burst; `glow`
## the emissive accent (eyes, vents). Centipedes come later.
extends RefCounted

const ANTS := {
	# Reference image: bronze armour over olive (unspecified / black ants).
	"": {"body": Color(0.55, 0.36, 0.17), "head": Color(0.45, 0.29, 0.14), "gaster": Color(0.36, 0.37, 0.17),
		"leg": Color(0.14, 0.1, 0.06), "seam": Color(1.0, 0.62, 0.25), "glow": Color(1.0, 0.55, 0.2)},
	# Copper and dark red-bronze with ember glow.
	"red_ants": {"body": Color(0.78, 0.36, 0.2), "head": Color(0.45, 0.15, 0.08), "gaster": Color(0.38, 0.12, 0.07),
		"leg": Color(0.2, 0.07, 0.04), "seam": Color(1.0, 0.35, 0.08), "glow": Color(1.0, 0.3, 0.05)},
	# Brass and gold; head and legs stay dark so they never melt into sand.
	"yellow_ants": {"body": Color(0.85, 0.66, 0.3), "head": Color(0.42, 0.3, 0.1), "gaster": Color(0.95, 0.75, 0.32),
		"leg": Color(0.2, 0.13, 0.05), "band": Color(0.25, 0.14, 0.04), "seam": Color(1.0, 0.85, 0.3),
		"glow": Color(1.0, 0.8, 0.25)},
}

## Gunmetal, violet and bone white.
const SPIDERS := {"body": Color(0.34, 0.35, 0.39), "abdomen": Color(0.36, 0.24, 0.5), "leg": Color(0.12, 0.11, 0.13),
	"band": Color(0.86, 0.83, 0.74), "fang": Color(0.86, 0.83, 0.74), "seam": Color(0.7, 0.45, 1.0),
	"glow": Color(0.75, 0.5, 1.0)}


static func ant(species: String) -> Dictionary:
	return (ANTS.get(species, ANTS[""]) as Dictionary).duplicate()


static func spider() -> Dictionary:
	return SPIDERS.duplicate()
