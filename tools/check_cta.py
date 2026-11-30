#!/usr/bin/env python3
"""Static check: every action (CTA) works by mouse click, not only by key.

Reads the GDScript sources (nothing is run) and fails when:
  * a hotkey-table entry (client/scripts/ui/hotkeys.gd) has no command-card
    button, or its action has no single function in game_actions.gd;
  * a direct key handler in game_input.gd's _handle_key calls a function that no
    button / pressed signal calls too (keyboard-only path);
  * a HUD button may take keyboard focus (focus_mode not NONE) or uses
    button_down instead of the pressed signal.

Usage: python3 tools/check_cta.py   (exit 0 = ok, 1 = problems found)
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "client" / "scripts"
HOTKEYS = SCRIPTS / "ui" / "hotkeys.gd"
CARD = SCRIPTS / "ui" / "command_card.gd"
# The card's pages (unit, build, mutate, building) live in card_pages.gd.
CARD_PAGES = SCRIPTS / "ui" / "card_pages.gd"
BUILD_MENU = SCRIPTS / "ui" / "build_menu.gd"
# build_menu.gd places buttons by build_slots.gd, which picks their keys.
BUILD_SLOTS = SCRIPTS / "ui" / "build_slots.gd"
ACTIONS = SCRIPTS / "game_actions.gd"
GAME = SCRIPTS / "game.gd"
# game.gd is split by concern: key handling and scene wiring live in scripts/game/.
GAME_INPUT = SCRIPTS / "game" / "game_input.gd"
GAME_BUILD = SCRIPTS / "game" / "game_build.gd"
# game_build.gd hands the HUD signal wiring to game_hud_wire.gd.
GAME_HUD_WIRE = SCRIPTS / "game" / "game_hud_wire.gd"

# Card actions that only switch the card's page (handled in the card itself).
PAGE_ACTIONS = {"build_page", "mutate_page", "back"}
# Key handlers that are navigation, not actions, with their mouse twin.
NAVIGATION = {
    "_group_key": "control groups (mouse: drag-select / click)",
    "_cancel_targeting": "cancel (mouse: right-click)",
    "cycle_subgroup": "Tab (mouse: click a group tile)",
    "handle_hotkey": "routes to the same button the mouse presses",
}


def read(p: Path) -> str:
    return p.read_text(encoding="utf-8")


def dict_block(src: str, name: str) -> str:
    m = re.search(r"const %s := \{(.*?)\n\}" % name, src, re.S)
    return m.group(1) if m else ""


def dispatch_actions(actions_src: str) -> dict[str, str]:
    """action -> first function its dispatch arm calls."""
    m = re.search(r"func dispatch\(.*?\n(.*?)\n\n\n", actions_src, re.S)
    body = m.group(1) if m else ""
    out: dict[str, str] = {}
    for arm, call in re.findall(r"^\t\t((?:\"[a-z_]+\",?\s*)+):\n\t\t\t([\w.]+)\(", body, re.M):
        for a in re.findall(r"\"([a-z_]+)\"", arm):
            out[a] = call
    return out


def check_hotkey_table(errors: list[str]) -> None:
    hk, card, acts = read(HOTKEYS), read(CARD) + read(CARD_PAGES), read(ACTIONS)
    dispatch = dispatch_actions(acts)
    for action in re.findall(r"\"([a-z_]+)\":\s*\[\d+,\s*\"[A-Z]\"\]", dict_block(hk, "ORDERS")):
        if f'_order("{action}"' not in card and f'"{action}"' not in card:
            errors.append(f"hotkeys.ORDERS {action}: no command-card button")
        if action not in PAGE_ACTIONS and action not in dispatch:
            errors.append(f"hotkeys.ORDERS {action}: no function in game_actions.dispatch")
    for const, action in [("RALLY", "rally"), ("RALLY_ATTACK", "rally_attack"), ("CLEAR_RALLY", "clear_rally")]:
        if f"const {const} :=" in hk:
            if f"Hotkeys.{const}[" not in card:
                errors.append(f"hotkeys.{const}: no command-card button")
            if action not in dispatch:
                errors.append(f"hotkeys.{const}: '{action}' not dispatched")
    if "const PRODUCTION_KEYS" in hk:
        for action in ("train", "building_mutate"):
            if f'"{action}"' not in card or action not in dispatch:
                errors.append(f"hotkeys.PRODUCTION_KEYS: '{action}' needs a card button and a dispatch arm")
    # The build menu (build_menu.gd, opened from the card's Build page) owns the build buttons.
    build_menu = read(BUILD_MENU) + "\n" + read(BUILD_SLOTS)
    if "const BUILD :=" in hk and ('Hotkeys.pick(Hotkeys.BUILD' not in build_menu or dispatch.get("build") != "enter_build_place"):
        errors.append("hotkeys.BUILD: build menu buttons must dispatch to enter_build_place")
    if "IDLE_WORKERS" in hk:
        game = read(GAME_BUILD) + "\n" + read(GAME_HUD_WIRE)
        if not re.search(r"select_next\.connect\((?:[\w.]+\.)?select_next_idle_worker\)", game):
            errors.append("hotkeys.IDLE_WORKERS: the idle-worker button must call select_next_idle_worker")


def check_key_handlers(errors: list[str]) -> None:
    game = read(GAME_INPUT)
    m = re.search(r"func _handle_key\(.*?\n(.*?)\n\n\n", game, re.S)
    body = m.group(1) if m else ""
    sources = "\n".join(read(p) for p in SCRIPTS.rglob("*.gd"))
    dispatch = dispatch_actions(read(ACTIONS))
    for block in re.split(r"\n\tif ", body):
        calls = re.findall(r"^\t\t(?:[\w.]+\.)?(\w+)\(", block, re.M)
        if not calls:
            continue
        fn = calls[0]
        if fn in NAVIGATION:
            continue
        # A button reaches the same function: a card button (dispatch) or a
        # signal connect on one line (named or inline func).
        bound = fn in dispatch.values() or re.search(r"\.connect\([^\n]*\b%s\b" % fn, sources)
        if not bound:
            errors.append(f"game_input._handle_key: '{fn}' is keyboard-only (no button calls it)")


# Start-menu screens: never shown during a match, and keyboard navigation
# (arrow keys, Enter) needs focusable buttons there. HUD files stay checked.
MENU_SCREENS = {"main_menu.gd", "menu_style.gd", "side_picker.gd"}


def check_buttons(errors: list[str]) -> None:
    for p in sorted((SCRIPTS / "ui").glob("*.gd")) + [GAME] + sorted((SCRIPTS / "game").glob("*.gd")):
        if p.name in MENU_SCREENS:
            continue
        src = read(p)
        rel = p.relative_to(ROOT)
        if "button_down" in src:
            errors.append(f"{rel}: uses button_down; use the pressed signal")
        for cls in re.findall(r"^(?:class \w+ )?extends Button:?", src, re.M):
            if "focus_mode = Control.FOCUS_NONE" not in src:
                errors.append(f"{rel}: a Button class without focus_mode NONE")
        for var in re.findall(r"var (\w+) := Button\.new\(\)", src):
            if f"{var}.focus_mode = Control.FOCUS_NONE" not in src:
                errors.append(f"{rel}: button '{var}' can take keyboard focus (set FOCUS_NONE)")


def main() -> int:
    errors: list[str] = []
    check_hotkey_table(errors)
    check_key_handlers(errors)
    check_buttons(errors)
    for e in errors:
        print("CTA:", e)
    print("check_cta: %s" % ("ok" if not errors else "%d problem(s)" % len(errors)))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
