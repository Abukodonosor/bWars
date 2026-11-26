## What one unit's evolution has been so far: the mutation buildings it came
## out of (in order), the traits it holds (with rank) and the mutations taken.
## Lives on the entity and is copied onto the unit a mutation produces, so a
## chain (worker -> Soldier -> Major) keeps everything the path gave.
## Also the aspects (elements) each visit added.
## Plain ints and strings so it hashes and serialises trivially.
extends RefCounted

## Buildings visited, oldest first; a revisit is not appended again.
var visited: Array[String] = []
## Trait id -> rank (1..TraitDef.max_rank).
var traits: Dictionary = {}
## Mutation / infusion / ascension ids taken, oldest first.
var path: Array[String] = []
## The last building the unit came out of ("" before the first step).
var last_building: String = ""
## Aspect id -> points (one per visit that granted it).
var aspects: Dictionary = {}
## The most recently gained aspect: breaks ties for the dominant one.
var last_aspect: String = ""
## Evolution.Bonus for this record (derived, not state: never hashed).
var cached_bonus = null


## The aspect with most points; ties go to the most recent, then the lowest id.
func dominant() -> String:
	var best := ""
	var best_pts := 0
	for a in aspect_ids():
		var p: int = aspects[a]
		if p > best_pts or (p == best_pts and a == last_aspect):
			best = a
			best_pts = p
	return best


## The runner-up aspect ("" with fewer than two aspects).
func secondary() -> String:
	var dom := dominant()
	var best := ""
	var best_pts := 0
	for a in aspect_ids():
		if a != dom and aspects[a] > best_pts:
			best = a
			best_pts = aspects[a]
	return best


func aspect_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(aspects.keys())
	out.sort()
	return out


func distinct() -> int:
	return visited.size()


func rank_of(trait_id: String) -> int:
	return traits.get(trait_id, 0)


## Traits in a stable order (sorted ids): stat sums and the UI iterate this.
func trait_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(traits.keys())
	out.sort()
	return out


func copy():
	var r = get_script().new()
	r.visited = visited.duplicate()
	r.traits = traits.duplicate()
	r.path = path.duplicate()
	r.last_building = last_building
	r.aspects = aspects.duplicate()
	r.last_aspect = last_aspect
	return r


## {"visited": [...], "traits": {id: rank}, "path": [...], "last_building": ""}
## for the client and tests.
func to_dict() -> Dictionary:
	return {"visited": visited.duplicate(), "traits": traits.duplicate(), "path": path.duplicate(),
		"last_building": last_building, "aspects": aspects.duplicate(), "dominant": dominant(),
		"secondary": secondary()}


func hash_into(h) -> void:
	h.add_int(visited.size())
	for b in visited:
		h.add_str(b)
	for t in trait_ids():
		h.add_str(t)
		h.add_int(traits[t])
	h.add_int(path.size())
	for p in path:
		h.add_str(p)
	h.add_str(last_building)
	for a in aspect_ids():
		h.add_str(a)
		h.add_int(aspects[a])
	h.add_str(last_aspect)
