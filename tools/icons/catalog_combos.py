"""Combo kit ids (docs/COMBOS.md): carriers, lures, fire sources and burning
zones. They draw default dot codes from their own pool, started high, so adding
the combo kit never restyles an existing icon."""

IDS = {
    "carry_load", "carry_drop", "zone_burning", "spider_web_sheet", "spider_web_sheet_aura", "spider_spin_web_sheet",
    "spider_balloon_carrier", "centipede_glider", "mut_spider_spiderling_to_balloon_carrier", "mut_centipede_grub_to_glider",
    "ant_alate_lure", "spider_balloon_lure", "termite_alate_lure", "centipede_glider_lure", "wasp_hornet_lure",
    "ant_fire_bomb", "spider_flash_silk", "termite_kindling_jet", "centipede_phosphor_glob", "wasp_ember_pot",
}
POOL_START = 600


def owns(id_: str) -> bool:
    return id_ in IDS
