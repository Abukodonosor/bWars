## Colours of the map frames (docs/MAPS.md, schema "frames"): organic, never
## hard lines. Each style has a core and an edge colour; alpha is the
## strength at the core (edges always fade to nothing). Also the minimap
## line colours (editor/map/minimap_marks.gd).
extends RefCounted

## style -> [core, edge, core alpha]
const STYLES := {
	"roots": [Color("#4a3220"), Color("#8c6a43"), 0.55],
	"stone": [Color("#5f5a52"), Color("#a8a194"), 0.5],
	"log": [Color("#7a5a36"), Color("#a7865a"), 0.6],
	"moss": [Color("#3f6e2c"), Color("#5f8f3c"), 0.22],
	"grass": [Color("#5f8f36"), Color("#7aa548"), 0.18],
	"sand": [Color("#d6c08a"), Color("#c9ae74"), 0.32],
	"dry": [Color("#b0926a"), Color("#9a7b55"), 0.34],
}
## type -> default style when a frame names none.
const DEFAULT := {"rim": "roots", "ridge": "roots", "track": "dry", "slope": "log", "zone": "moss"}
## Minimap line colour per type (zones and labels draw no line).
## Rims and ridges draw no line: big props are the boundaries now.
const MINIMAP := {"track": Color("#d9c49a"), "slope": Color("#f0dca0")}


static func style_of(f: Dictionary) -> Array:
	var t := str(f.get("type", "track"))
	return STYLES.get(str(f.get("style", DEFAULT.get(t, "dry"))), STYLES["dry"])
