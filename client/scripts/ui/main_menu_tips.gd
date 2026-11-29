## The main menu's tip line: twenty short gameplay tips (mutation, combos,
## expansion) shown one at a time, picked at random without repeating the
## last one.
##
##   var t := MenuTips.next(rng, last_index) -> {"index", "text"}
extends RefCounted

const TIPS: Array[String] = [
	"Every soldier was a worker once: mutate workers at a mutation building instead of training soldiers.",
	"Mutation needs experience: some evolutions ask for hits, kills or time in battle first.",
	"Mutate in waves, far from the front: a pack changing at once is weak for a moment.",
	"Shift-click an evolution in the Evolve panel (E) to queue the mutation for the whole selection.",
	"Elites come from soldiers, not workers: keep veterans alive and mutate them a second time.",
	"A pupa cannot fight: spin cocoons behind your lines, then let the adults walk out.",
	"Plan the path: the Race Tech Map (Shift+T) shows every mutation, what it needs and what it costs.",
	"Locked mutations on the tech map tell you why in their tooltip: usually a missing building.",
	"Combos reward mixing classes: melee holds the line while ranged and magic deal the damage.",
	"Combos chain effects: set a target burning, oiled or poisoned, then hit it with what makes it worse.",
	"Each race has its own combos; mutate the pieces of one together so they reach the fight at once.",
	"Burning, poison and acid stack over time: hit and run beats standing in the open.",
	"Taunting tanks pull fire away from your casters; place them a step ahead of the pack.",
	"Expand early: a second Feeder line pays for the mutations your army will need.",
	"Expansions need defense: one tower and a wall slow raiders until your army comes home.",
	"Supply buildings come first: an army that cannot grow is an army that cannot mutate.",
	"Scout with one cheap unit; knowing their race tells you which mutations to answer with.",
	"Heroes need an altar and buildings of the right tier for every extra hero slot.",
	"Watch the day dial on the top bar: day and night change the battle, so time your attacks.",
	"Every race is equal in power but not in shape: learn the strengths of the one you face.",
]


static func next(rng: RandomNumberGenerator, last: int = -1) -> Dictionary:
	var i := rng.randi_range(0, TIPS.size() - 1)
	if i == last:
		i = (i + 1) % TIPS.size()
	return {"index": i, "text": "Tip: " + TIPS[i]}
