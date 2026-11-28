## Metal palettes per faction: copper, brass, steel, gunmetal (user order).
## Plates are metal colours (they read through metallic reflections, so they
## are brighter than the old matte albedos); legs are the dark soft joints.
## `seam` is the glow colour of tier 3 runes and the evolve burst; `glow`
## the emissive accent (eyes, vents). Centipedes come later.
extends RefCounted

## Real metal reflectance colours, slightly darkened for grit. Metal shows
## its colour in what it reflects, so these are bright on purpose.
const COPPER := Color(0.86, 0.5, 0.34)
const RED_BRONZE := Color(0.58, 0.26, 0.15)
const BRASS := Color(0.88, 0.72, 0.38)
const GOLD := Color(0.98, 0.78, 0.38)
const STEEL := Color(0.64, 0.66, 0.7)
const GUNMETAL := Color(0.38, 0.4, 0.45)

const ANTS := {
	# Steel plates (unspecified / black ants), bronze-olive gaster.
	"": {"body": STEEL, "head": Color(0.48, 0.5, 0.53), "gaster": Color(0.5, 0.5, 0.3),
		"leg": Color(0.12, 0.11, 0.1), "seam": Color(0.5, 0.8, 1.0), "glow": Color(0.5, 0.8, 1.0)},
	# Copper and dark red-bronze with ember glow.
	"red_ants": {"body": COPPER, "head": RED_BRONZE, "gaster": Color(0.49, 0.22, 0.13),
		"leg": Color(0.2, 0.07, 0.04), "seam": Color(1.0, 0.35, 0.08), "glow": Color(1.0, 0.3, 0.05)},
	# Brass and gold; head and legs stay dark so they never melt into sand.
	"yellow_ants": {"body": BRASS, "head": Color(0.5, 0.48, 0.43), "gaster": GOLD,
		"leg": Color(0.2, 0.13, 0.05), "band": Color(0.25, 0.14, 0.04), "seam": Color(1.0, 0.85, 0.3),
		"glow": Color(1.0, 0.8, 0.25)},
}

## Gunmetal plates, violet abdomen, bone-white bands and fangs.
const SPIDERS := {"body": GUNMETAL, "abdomen": Color(0.42, 0.3, 0.6), "leg": Color(0.12, 0.11, 0.13),
	"band": Color(0.86, 0.83, 0.74), "fang": Color(0.86, 0.83, 0.74), "seam": Color(0.7, 0.45, 1.0),
	"glow": Color(0.75, 0.5, 1.0)}


static func ant(species: String) -> Dictionary:
	return (ANTS.get(species, ANTS[""]) as Dictionary).duplicate()


static func spider() -> Dictionary:
	return SPIDERS.duplicate()
