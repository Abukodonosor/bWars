## The ten keys a new player needs, shown at the top of the F12 help
## panel's Controls section (help_panel.gd). Never a popup: nothing covers
## the screen or blocks input at match start.
extends RefCounted

const KEYS := [["B", "Build menu (with a worker selected)"], ["A", "Attack: click an enemy or the ground"],
	["S", "Stop"], ["H", "Hold position"], ["Tab", "Next group in a mixed selection"],
	["F", "Follow a unit (or double right-click it)"], ["Ctrl+1", "Make control group 1 (1 recalls it)"],
	["F8", "Select an idle worker"], ["E", "Evolve panel"], ["T", "Evolution Tree"]]


static func bbcode() -> String:
	var lines: Array[String] = ["[b]The ten keys to start with[/b]"]
	for k: Array in KEYS:
		lines.append("[color=#ffd34a]%s[/color]  %s" % [k[0], k[1]])
	lines.append("")
	return "\n".join(lines)
