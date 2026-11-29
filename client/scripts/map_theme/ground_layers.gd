## Ground layer table: one entry per terrain type id. A map's terrain_types
## pick the layers it uses (by id); editor/map/ground_splat.gd blends the
## layers' detail patterns per vertex, like the colours already blend.
## tools/prop_table.py parses the JSON block below for the map generator
## (keep it strict JSON). Unknown ids fall back to the plain look.
##   color      default palette colour (minimap and vertex colour)
##   roughness  0 wet/shiny .. 1 dry
##   pattern    detail channels (ground_splat.gd CHANNELS): cracks (Voronoi
##              plates), fissure (long crack lines), grass (blade noise),
##              gravel (pebble dots), ripple (sand ripples), scorch, leaves
##   speed, buildable, diggable   sim rules written into the map file (speed
##              is the existing terrain speed multiplier)
##   applies    where the generator paints it
extends RefCounted

# BEGIN TABLE
const LAYERS := {
	"ground": {"name": "Ground", "color": "#6b8a3a", "roughness": 0.9, "pattern": {"grass": 0.3}, "speed": 1.0, "buildable": true, "diggable": true, "applies": "default open ground"},
	"dirt": {"name": "Dirt", "color": "#8a6a43", "roughness": 0.92, "pattern": {"gravel": 0.3}, "speed": 1.0, "buildable": true, "diggable": true, "applies": "paths, bases"},
	"mud": {"name": "Mud", "color": "#5a4630", "roughness": 0.3, "pattern": {"cracks": 0.15}, "speed": 0.6, "buildable": false, "diggable": true, "applies": "swamps, river banks"},
	"moss": {"name": "Moss", "color": "#4f7a35", "roughness": 0.75, "pattern": {"grass": 0.5}, "speed": 0.9, "buildable": true, "diggable": true, "applies": "swamps, groves, shade"},
	"leaves": {"name": "Leaf litter", "color": "#a8732a", "roughness": 0.85, "pattern": {"leaves": 1.0}, "speed": 0.8, "buildable": false, "diggable": true, "applies": "under big plants"},
	"sand": {"name": "Sand", "color": "#c9b27a", "roughness": 0.95, "pattern": {"ripple": 1.0}, "speed": 0.85, "buildable": true, "diggable": true, "applies": "deserts, dunes, shores"},
	"rock": {"name": "Rock", "color": "#7d7a76", "roughness": 0.8, "pattern": {"fissure": 0.6}, "speed": 1.0, "buildable": true, "diggable": false, "applies": "outcrops, canyon floors"},
	"grass": {"name": "Grass", "color": "#5f9a3a", "roughness": 0.85, "pattern": {"grass": 1.0}, "speed": 1.0, "buildable": true, "diggable": true, "applies": "near water and bases"},
	"dry_earth": {"name": "Dry earth", "color": "#a88a5e", "roughness": 0.97, "pattern": {"fissure": 0.5, "gravel": 0.3}, "speed": 1.0, "buildable": true, "diggable": true, "applies": "deserts, canyons"},
	"cracked_earth": {"name": "Cracked earth", "color": "#b29169", "roughness": 0.98, "pattern": {"cracks": 1.0}, "speed": 1.0, "buildable": true, "diggable": true, "applies": "dry flats, around rocks"},
	"gravel": {"name": "Gravel", "color": "#8c857a", "roughness": 0.9, "pattern": {"gravel": 1.0}, "speed": 1.0, "buildable": true, "diggable": false, "applies": "lanes, canyon floors"},
	"scorched": {"name": "Scorched earth", "color": "#4a3c30", "roughness": 0.95, "pattern": {"scorch": 1.0, "cracks": 0.4}, "speed": 1.0, "buildable": true, "diggable": true, "applies": "canyon burns, craters"}
}
# END TABLE


static func layer(id: String) -> Dictionary:
	return LAYERS.get(id, {})
