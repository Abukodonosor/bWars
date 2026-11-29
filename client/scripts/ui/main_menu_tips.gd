## The main menu's tip line: twenty short gameplay tips (evolution, combos,
## expansion) shown one at a time, picked at random without repeating the
## last one.
##
##   var t := MenuTips.next(rng, last_index) -> {"index", "text"}
extends RefCounted

const TIPS: Array[String] = [
	"Every soldier was a worker once: evolve workers at a mutation building instead of training soldiers.",
	"A unit gains experience by fighting; some evolutions need hits, kills or time in battle first.",
	"Evolve in waves: a pack mutating at once is weak for a moment, so do it far from the front.",
	"Shift-click an evolution in the Evolve panel (E) to queue it for the whole selection.",
	"Elites come from soldiers, not workers: keep veterans alive and evolve them a second time.",
	"Combos reward mixing classes: melee holds the line while ranged and magic deal the damage.",
	"Taunting tanks pull fire away from your casters; place them a step ahead of the pack.",
	"Burning, poison and acid stack over time: hit and run beats standing in the open.",
	"Expand early: a second Feeder line doubles your income long before it pays for an army.",
	"Expansions need defense: one tower and a wall slow raiders until your army comes home.",
	"Watch the Race Tech Map (Shift+T) for what you can get next and what it costs.",
	"Locked nodes on the tech map tell you why in their tooltip: usually a missing building.",
	"Supply buildings come first: an army that cannot grow is an army that loses.",
	"Scout with one cheap unit; knowing their race tells you which towers to build.",
	"Heroes need an altar and buildings of the right tier for every extra hero slot.",
	"A pupa cannot fight: spin cocoons behind your lines, then let the adults walk out.",
	"Air units ignore walls; only towers that hit air and ranged units can stop them.",
	"Workers build faster together: put more on a big building when it matters.",
	"Watch the day dial on the top bar: day and night change the battle, so time your attacks.",
	"Every race is equal in power but not in shape: learn the strengths of the one you face.",
]


static func next(rng: RandomNumberGenerator, last: int = -1) -> Dictionary:
	var i := rng.randi_range(0, TIPS.size() - 1)
	if i == last:
		i = (i + 1) % TIPS.size()
	return {"index": i, "text": "Tip: " + TIPS[i]}
