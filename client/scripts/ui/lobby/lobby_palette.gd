## The twelve lobby player colours (slot colour index -> Color, name).
## EntityViews.player_color reads the per-match override built from these.
extends RefCounted

const COLORS: Array[Color] = [Color("e0321f"), Color("1f5ee0"), Color("1fc4b4"), Color("6a2aa8"),
	Color("f2e21a"), Color("f2861a"), Color("2fb52f"), Color("e66fb8"),
	Color("8f8f8f"), Color("7ebff1"), Color("146b3a"), Color("6b3e14")]
const NAMES: Array[String] = ["Red", "Blue", "Teal", "Purple", "Yellow", "Orange",
	"Green", "Pink", "Gray", "Light blue", "Dark green", "Brown"]


static func color(i: int) -> Color:
	return COLORS[posmod(i, COLORS.size())]


static func name_of(i: int) -> String:
	return NAMES[posmod(i, NAMES.size())]


## The first colour index no other active slot uses (for a newly opened slot).
static func free_index(slots: Array, skip_slot: int) -> int:
	var used := {}
	for s: Dictionary in slots:
		if int(s["slot"]) != skip_slot and str(s["kind"]) in ["human", "bot"]:
			used[int(s.get("colour", 0))] = true
	for i in COLORS.size():
		if not used.has(i):
			return i
	return 0
