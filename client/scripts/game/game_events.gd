## Sim stepping for game.gd: bots, the sandbox and tour hooks, one world
## step, then every sim event to the HUD, effects, stats and the selection.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Selection = preload("res://scripts/selection.gd")
const BuildingNotes = preload("res://scripts/ui/building_notes.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")
const EvolutionTreeView = preload("res://scripts/ui/evolution_tree_view.gd")
const SandboxPanel = preload("res://scripts/ui/sandbox_panel.gd")
const DemoTourPlayer = preload("res://scripts/demo_tour_player.gd")
const Bot = preload("res://sim/ai/bot.gd")
const BotLogFile = preload("res://scripts/bot_log_file.gd")

## The match (game.gd).
var g: Node3D

## Units that were selected when they walked into a building to mutate; the
## unit that comes out is selected again unless the player moved on.
var _reselect_on_exit := {}
var ai_enabled: bool:
	get: return g.ai_enabled
var sandbox_panel: SandboxPanel:
	get: return g.sandbox_panel
var tour_player: DemoTourPlayer:
	get: return g.tour_player
var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
var ai: Bot:
	get: return g.ai
var ai_self: Bot:
	get: return g.ai_self
var bot_scheduler: RefCounted:
	get: return g.bot_scheduler
var evolution_view: EvolutionTreeView:
	get: return g.evolution_view
var views: Node3D:
	get: return g.views
var hud: CanvasLayer:
	get: return g.hud
var combat_fx: Node3D:
	get: return g.combat_fx
var vfx: VfxManager:
	get: return g.vfx
var ability_input: AbilityInput:
	get: return g.ability_input
var fog: FogView:
	get: return g.fog
var stats: Dictionary:
	get: return g.stats


func _init(game: Node3D) -> void:
	g = game


func _step_sim() -> void:
	views.snapshot()
	if ai != null and ai_enabled:
		ai.think()
		BotLogFile.flush(ai, world.tick)
	if ai_self != null:
		ai_self.think()
	if bot_scheduler != null and ai_enabled:
		bot_scheduler.think(world.tick)
	if tour_player != null:
		tour_player.before_step()
	if sandbox_panel != null and sandbox_panel.tools != null:
		sandbox_panel.tools.before_step()
	world.step()
	if tour_player != null:
		tour_player.after_step(world.events)
	if sandbox_panel != null and sandbox_panel.tools != null:
		sandbox_panel.tools.after_step(world.events)
	# "Ready to evolve" markers for the selection, once a second (it scans buildings).
	if world.tick % World.TICK_RATE == 0:
		hud.health_bars.ready_ids = EvolutionLogic.ready_ids(world, Game.LOCAL_PLAYER, selection.ids)
	combat_fx.on_events(world.events)
	vfx.on_events(world.events)
	for note in fog.on_events(world.events, func(at: Vector3) -> void: hud.minimap.ping(at, Color("ff4a3a"))):
		hud.show_message(note, 3.0)
	for note in ability_input.on_events(world.events):
		hud.show_message(note, 4.0)
	for ev in world.events:
		match ev["type"]:
			"deposited":
				if ev["player"] == Game.LOCAL_PLAYER:
					hud.income.record(world.tick, ev["resource"], ev["amount"])
					stats["gathered"] += int(ev["amount"])
			"depleted":
				g.game_frame._on_node_depleted(ev["id"])
			"died":
				if ev["owner"] == Game.LOCAL_PLAYER:
					stats["lost"] += 1
				elif ev["owner"] >= 0:
					stats["killed" if ev["kind"] == Entity.Kind.UNIT else "razed"] += 1
			"game_over":
				g.game_orders._cancel_targeting()
				var result: String = world.victory.result_for(Game.LOCAL_PLAYER)
				var s := stats.duplicate()
				s["time"] = world.tick / World.TICK_RATE
				hud.message_label.visible = false
				hud.end_screen.show_result(result, s)
				g._update_mouse_mode()
			"raid_warning":
				if ev["player"] == Game.LOCAL_PLAYER:
					hud.show_message(String(ev["text"]), 6.0)
					hud.minimap.raid_ping(EntityViews.to_3d(ev["target_pos"]), EntityViews.to_3d(ev["from"]),
						float(ev["eta_ticks"]) / World.TICK_RATE, bool(ev.get("boss", false)) or ev["kind"] in ["hazard", "sky"])
			"raid_defeated":
				if ev["player"] == Game.LOCAL_PLAYER:
					hud.show_message("Raid repelled", 3.0)
			"rejected":
				if ev.get("player", Game.LOCAL_PLAYER) == Game.LOCAL_PLAYER:
					hud.show_error(String(ev["reason"]).capitalize())
			"construction_paused":
				var site := world.get_entity(ev["id"])
				if site != null and site.owner == Game.LOCAL_PLAYER:
					hud.show_error("%s is waiting for builders (%d of %d): right-click it with more workers" % [
						world.data.buildings[site.type_id].name, ev["active"], ev["required"]])
			"construction_finished":
				if ev["player"] == Game.LOCAL_PLAYER:
					stats["built"] += 1
					hud.show_message(BuildingNotes.completion_text(world, ev["building"]), 5.0)
					if world.data.buildings[ev["building"]].base_tier >= 2:
						hud.show_message("Base upgraded to T%d: new buildings and mutations unlocked" %
							world.data.buildings[ev["building"]].base_tier, 6.0)
						hud.command_card.new_unlocks.assign(preload("res://scripts/ui/base_tier_badge.gd").unlock_ids(
							world, Game.LOCAL_PLAYER))
			"construction_started":
				if ev["player"] == Game.LOCAL_PLAYER:
					hud.command_card.new_unlocks.erase(ev["building"])
			"trained":
				if ev["player"] == Game.LOCAL_PLAYER:
					hud.show_message("%s ready" % world.data.units[ev["unit"]].name, 2.0)
			"fusion_waiting", "fusion_timeout":
				if ev["player"] == Game.LOCAL_PLAYER:
					hud.show_message(ev["text"] if ev["type"] == "fusion_waiting" else "Fusion timed out: the unit came back out", 3.0)
			"mutation_started":
				if selection.has(ev["id"]):
					_reselect_on_exit[ev["id"]] = true
			"mutated":
				# Same id for an infusion; a new id for a new unit type: groups
				# and the selection follow the unit either way.
				selection.replace_id(ev["from_id"], ev["to_id"])
				if _reselect_on_exit.has(ev["from_id"]):
					_reselect_on_exit.erase(ev["from_id"])
					if selection.ids.is_empty():
						selection.click(world.get_entity(ev["to_id"]), false)
				hud.set_groups(selection.groups)
				var out := world.get_entity(ev["to_id"])
				if out != null and out.owner == Game.LOCAL_PLAYER:
					hud.show_message("%s ready" % world.evolution.display_name(out))
				if evolution_view.is_open():
					evolution_view.refresh()
			"hero_level_up", "hero_revived":
				hud.hero_panel.flash_hero(ev["id"])
