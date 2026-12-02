## Evolution definitions (experience, stats, traits, aspects, combos,
## element hooks, set bonuses, super forms), re-exported on GameData (moved
## out of game_data.gd for the 300-line rule).
extends RefCounted


## Combat experience an evolution step asks of the unit (0 = no need).
## time_alive in ticks; the rest are counts or HP.
class ExpReq:
	var hits: int = 0
	var kills: int = 0
	var battles: int = 0
	var damage_dealt: int = 0
	var damage_taken: int = 0
	var heals_done: int = 0
	var time_alive: int = 0

	func need(stat: String) -> int:
		return int(get(stat))

	func is_zero() -> bool:
		return hits == 0 and kills == 0 and battles == 0 and damage_dealt == 0 and damage_taken == 0 \
			and heals_done == 0 and time_alive == 0


## Flat stats an evolution trait, aspect, set bonus or combo adds (per rank or
## point), already in sim units. Applied through Heroes.stats, the same
## derived-stat path hero levels and items use.
class StatBlock:
	var hp: int = 0
	var armor: int = 0
	var damage: int = 0
	var attack_speed_pct: int = 0
	## Fixed-point units per tick.
	var speed: int = 0
	## Milli-hp per tick.
	var hp_regen_milli: int = 0
	## Visual size in percent added (client scales the model; collision unchanged).
	var scale_pct: int = 0

	func add(o: StatBlock, times: int = 1) -> void:
		hp += o.hp * times
		armor += o.armor * times
		damage += o.damage * times
		attack_speed_pct += o.attack_speed_pct * times
		speed += o.speed * times
		hp_regen_milli += o.hp_regen_milli * times
		scale_pct += o.scale_pct * times

	func is_zero() -> bool:
		return hp == 0 and armor == 0 and damage == 0 and attack_speed_pct == 0 and speed == 0 \
			and hp_regen_milli == 0 and scale_pct == 0


## Something a mutation building gives every unit that comes out of it
## (data/evolution/traits.json). Revisits rank it up to max_rank.
class TraitDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var building: String
	var max_rank: int = 1
	## Infusion price and time for this trait (a building's infusion sums the
	## costs of its traits and takes the longest time).
	var cost: Dictionary = {}
	var ticks: int = 0
	var stats := StatBlock.new()
	var abilities: Array[String] = []
	var tags: Array[String] = []
	## Experience for rank 1; rank r asks r times this.
	var experience: ExpReq = null


## An element (data/evolution/aspects.json). A building offers one or two
## (a fork: the player picks); each visit adds a point. The aspect with most
## points is the unit's element for the element matrix, its name and colour.
class AspectDef:
	var id: String
	var name: String
	## Variant name prefix: "Fire" -> "Fire Beetle".
	var adjective: String = ""
	var description: String = ""
	var icon: String = ""
	var color: String = "#ffffff"
	var material: String = ""
	var vfx: String = ""
	## Buildings that offer this aspect.
	var buildings: Array[String] = []
	var stats := StatBlock.new()
	## Abilities granted while the unit holds at least one point.
	var abilities: Array[String] = []
	## Damage type -> percent taken (Metal resists pierce); "dot" scales
	## damage over time.
	var resist: Dictionary = {}


## Two aspects together (data/evolution/combos.json): a hybrid name and
## softer element matchups.
class ComboDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var color: String = "#ffffff"
	var vfx: String = ""
	var aspects: Array[String] = []
	var stats := StatBlock.new()
	var abilities: Array[String] = []
	## Attacker element -> percent this hybrid takes (overrides the matrix).
	var takes: Dictionary = {}
	## Target element -> percent this hybrid deals (overrides the matrix).
	var deals: Dictionary = {}


## A named special when one element hits another (element_matrix.json hooks).
class ElementHookDef:
	var id: String
	var attacker: String
	var target: String
	## Buffs from these aspects' abilities are removed from the target.
	var cleanse: Array[String] = []
	## The target's abilities of these aspects go on cooldown for lock_ticks.
	var lock: Array[String] = []
	var lock_ticks: int = 0
	## Ability whose effects land on the target (e.g. armor melt), or "".
	var apply_ability: String = ""
	var vfx: String = ""


## Reached by visiting `distinct` different mutation buildings.
class SetBonusDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var faction: String
	## Species ids it applies to; empty = all of the faction.
	var species: Array[String] = []
	var distinct: int = 0
	## Form label shown with the unit name ("Elite", "Apex").
	var form: String = ""
	var stats := StatBlock.new()
	var abilities: Array[String] = []


## The end of the tree: a unit that has visited every mutation building of
## its faction (and holds the required aspects) ascends at `building`.
class SuperFormDef:
	var id: String
	var name: String
	var description: String = ""
	var icon: String = ""
	var faction: String
	var species: Array[String] = []
	var building: String
	var cost: Dictionary = {}
	var ticks: int = 0
	## Most super units a player may have at once (alive or ascending).
	var cap: int = 1
	## Default super unit; variants are tried first, in data order.
	var unit: String
	## [{"unit": id, "aspect": dominant aspect id or "", "last_building": [ids]}]
	var variants: Array[Dictionary] = []
	var all_buildings := true
	var aspects: Array[String] = []
	var experience: ExpReq = null

	func units() -> Array[String]:
		var out: Array[String] = [unit]
		for v: Dictionary in variants:
			if not out.has(v["unit"]):
				out.append(v["unit"])
		return out
