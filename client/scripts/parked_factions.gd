## Factions parked for stage 1 (docs/ROADMAP.md): their data stays, but no
## menu, lobby or Random pick offers them. Empty the list to bring them back.
extends RefCounted

const PARKED_FACTIONS: Array[String] = ["bees", "beetles", "centipedes"]


static func is_parked(faction_id: String) -> bool:
	return PARKED_FACTIONS.has(faction_id)
