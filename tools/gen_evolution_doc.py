#!/usr/bin/env python3
"""Generate the data-driven part of docs/EVOLUTION_TREES.md from data/.

Usage:
    python3 tools/gen_evolution_doc.py [--data DIR] [--schema DIR] [--check]

Only the text between the generated markers is rewritten; the prose around it is kept.
Output is deterministic (sorted ids, no timestamps). --check exits 1 when the doc is stale.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS_DIR))

import evolution_tree  # noqa: E402
import mutation_inputs  # noqa: E402
import validate  # noqa: E402

REPO = TOOLS_DIR.parent
DOC = REPO / "docs" / "EVOLUTION_TREES.md"
START = "<!-- evolution:generated:start -->"
END = "<!-- evolution:generated:end -->"


def load(data_dir: Path, schema_dir: Path) -> evolution_tree.Data:
    report = validate.Report()
    entities = validate.load_entities(data_dir, report)
    checker = validate.CrossRefChecker.__new__(validate.CrossRefChecker)
    checker.report = report
    checker.index = {t: {} for t in list(validate.TYPE_DIRS.values()) + list(validate.EVOLUTION_FILES.values())}
    for ent in entities:
        if isinstance(ent.id, str):
            # Other data types (glossary, AI, loot, ...) just ride along; the tree reads what it needs.
            checker.index.setdefault(ent.data_type, {}).setdefault(ent.id, ent)
    return evolution_tree.Data.from_index(checker.index)


def _name(d: evolution_tree.Data, kind: str, ident: str) -> str:
    table = {"unit": d.units, "building": d.buildings, "aspect": d.aspects, "trait": d.traits}[kind]
    return table.get(ident, {}).get("name", ident)


def _cost(cost: dict) -> str:
    return "/".join(str(cost.get(r, 0)) for r in ("food", "minerals"))


def _tree_section(d: evolution_tree.Data, t: evolution_tree.Tree) -> list[str]:
    title = d.factions[t.faction].get("name", t.faction)
    if t.species:
        title += f" / {d.species[t.species].get('name', t.species)}"
    out = [f"### {title} (`{t.faction}`{', `' + t.species + '`' if t.species else ''})", ""]
    out.append("```")
    rows = t.rows()
    for r, row in enumerate(rows):
        out.append(f"row {r}: " + "   ".join(f"{_name(d, 'unit', u)} [{u}]" for u in row))
    out.append("")
    for m in t.mutations():
        extra = []
        if m.get("requires"):
            extra.append("needs " + ", ".join(_name(d, "building", b) for b in m["requires"]))
        if m.get("requires_research"):
            extra.append("research " + ", ".join(m["requires_research"]))
        if m.get("requires_hero_level"):
            extra.append(f"hero level {m['requires_hero_level']}")
        if m.get("time_of_day"):
            extra.append(f"{m['time_of_day']} only")
        needs = mutation_inputs.needs_text(d.units, m)
        if needs:
            extra.append(needs.lower())
        out.append(f"{_name(d, 'unit', m['from_unit'])} --[{_name(d, 'building', m['building'])} "
                   f"{_cost(m['cost'])}, {m['time']} s]--> {_name(d, 'unit', m['to_unit'])}"
                   + (f"   ({'; '.join(extra)})" if extra else ""))
    out.append("```")
    out.append("")
    out.append("```mermaid")
    out.append("graph TD")
    for m in t.mutations():
        out.append(f"  {m['from_unit']}[{_name(d, 'unit', m['from_unit'])}] -->|{_name(d, 'building', m['building'])} "
                   f"{_cost(m['cost'])}| {m['to_unit']}[{_name(d, 'unit', m['to_unit'])}]")
    f = t.super_form()
    if f:
        out.append(f"  any((every building)) -->|{_name(d, 'building', f['building'])} {_cost(f['cost'])}| "
                   f"{f['unit']}{{{{{_name(d, 'unit', f['unit'])}}}}}")
    out.append("```")
    out.append("")
    buildings = t.evolution_buildings()
    out.append(f"Super bug progress counts **{len(buildings)} buildings**: "
               + ", ".join(_name(d, "building", b) for b in buildings) + ".")
    out.append("")
    out.append("| building | traits (rank) | aspect | infusion food/minerals, s |")
    out.append("|---|---|---|---|")
    for b in buildings:
        traits = [d.traits[x] for x in t.traits_of(b)]
        cost = {}
        for tr in traits:
            for k, v in tr.get("cost", {}).items():
                cost[k] = cost.get(k, 0) + v
        tt = max((tr.get("time", 0) for tr in traits), default=0)
        ts = ", ".join(f"{tr['name']} `{tr['id']}`" + (f" (max {tr['max_rank']})" if tr.get("max_rank", 1) > 1 else "")
                       for tr in traits)
        asp = " or ".join(_name(d, "aspect", a) for a in t.aspects_of(b)) or "-"
        if len(t.aspects_of(b)) > 1:
            asp += " (fork)"
        out.append(f"| {_name(d, 'building', b)} `{b}` | {ts} | {asp} | {_cost(cost)}, {tt} |")
    out.append("")
    sets = t.set_bonuses()
    if sets:
        out.append("Set bonuses: " + "; ".join(f"**{s['name']}** at {s['distinct_buildings']} buildings ({s['description']})"
                                             for s in sets) + ".")
        out.append("")
    if f:
        variants = ", ".join(f"{_name(d, 'unit', v['unit'])} `{v['unit']}` when "
                             + (f"{_name(d, 'aspect', v['aspect'])} dominates" if v.get("aspect") else "")
                             + (f"last building {', '.join(v['last_building'])}" if v.get("last_building") else "")
                             for v in f.get("variants", []))
        req = f.get("requires", {})
        out.append(f"Super form **{f['name']}** `{f['id']}`: ascend at {_name(d, 'building', f['building'])} for "
                   f"{_cost(f['cost'])} in {f['time']} s, limit {f['cap']} per player, after "
                   + ("every building above" if req.get("all_buildings", True) else "any path")
                   + (" and holding " + ", ".join(_name(d, "aspect", a) for a in req.get("aspects", [])) if req.get("aspects") else "")
                   + f". Default {_name(d, 'unit', f['unit'])} `{f['unit']}`" + (f"; variants: {variants}" if variants else "") + ".")
        out.append("")
    combos = t.combos()
    if combos:
        out.append("Reachable hybrids: " + ", ".join(f"{c['name']} ({' + '.join(_name(d, 'aspect', a) for a in c['aspects'])})"
                                                   for c in combos) + ".")
        out.append("")
    return out


def _elements(d: evolution_tree.Data) -> list[str]:
    m = d.element_matrix
    if not m:
        return []
    els = [e for e in evolution_tree.ELEMENTS if e in m.get("deals", {})] + \
        sorted(e for e in m.get("deals", {}) if e not in evolution_tree.ELEMENTS)
    out = ["## Element matrix (generated)", "",
           "Percent of a basic attack's damage, attacker element (row) against target element (column):", "",
           "| attacker \\ target | " + " | ".join(_name(d, "aspect", e) for e in els) + " |",
           "|---|" + "---|" * len(els)]
    for a in els:
        out.append(f"| {_name(d, 'aspect', a)} | " + " | ".join(str(m['deals'][a].get(t, 100)) for t in els) + " |")
    out.append("")
    if m.get("hooks"):
        out.append("Element hooks:")
        out.append("")
        for h in m["hooks"]:
            out.append(f"- `{h['id']}` ({_name(d, 'aspect', h['attacker'])} hits {_name(d, 'aspect', h['target'])}): "
                       f"{h.get('description', '')} VFX `{h.get('vfx', '-')}`.")
        out.append("")
    out.append("| aspect | colour | icon | material | vfx | stats per point | abilities | resists |")
    out.append("|---|---|---|---|---|---|---|---|")
    for aid in sorted(d.aspects, key=lambda x: (evolution_tree.ELEMENTS.index(x) if x in evolution_tree.ELEMENTS else 9, x)):
        a = d.aspects[aid]
        stats = ", ".join(f"{k} {v:+g}" for k, v in sorted(a.get("stats", {}).items()))
        res = ", ".join(f"{k} {v}%" for k, v in sorted(a.get("resist", {}).items()))
        out.append(f"| {a['name']} `{aid}` | `{a['color']}` | `{a['icon']}` | `{a.get('material', '-')}` | "
                   f"`{a.get('vfx', '-')}` | {stats or '-'} | {', '.join(a.get('abilities', [])) or '-'} | {res or '-'} |")
    out.append("")
    out.append("| hybrid | aspects | colour | icon | vfx | takes | stats |")
    out.append("|---|---|---|---|---|---|---|")
    for cid in sorted(d.combos):
        c = d.combos[cid]
        takes = ", ".join(f"{_name(d, 'aspect', k)} {v}%" for k, v in sorted(c.get("takes", {}).items()))
        stats = ", ".join(f"{k} {v:+g}" for k, v in sorted(c.get("stats", {}).items()))
        out.append(f"| {c['name']} `{cid}` | {' + '.join(c['aspects'])} | `{c.get('color', '-')}` | `{c['icon']}` | "
                   f"`{c.get('vfx', '-')}` | {takes or '-'} | {stats or '-'} |")
    out.append("")
    return out


def _ids(d: evolution_tree.Data) -> list[str]:
    supers = sorted({u for f in d.super_forms.values() for u in [f["unit"]] + [v["unit"] for v in f.get("variants", [])]})
    abilities = sorted({ab for table in (d.traits, d.aspects, d.combos, d.set_bonuses) for x in table.values()
                        for ab in x.get("abilities", [])} | {h["apply_ability"] for h in d.element_matrix.get("hooks", [])
                                                            if "apply_ability" in h}
                       | {ab for u in supers for ab in d.units.get(u, {}).get("abilities", [])})
    out = ["## Ids for Agents G (models, materials), L (VFX) and O (icons) (generated)", ""]
    out.append("- Super form units (G: one model each; O: unit icon): " + ", ".join(f"`{u}`" for u in supers) + ".")
    out.append("- Element materials (G: a material per element on chitin/silk plates): "
               + ", ".join(f"`{a['material']}`" for a in (d.aspects[k] for k in sorted(d.aspects)) if a.get("material")) + ".")
    out.append("- Element and hybrid VFX (L): "
               + ", ".join(f"`{x['vfx']}`" for t in (d.aspects, d.combos) for x in (t[k] for k in sorted(t)) if x.get("vfx"))
               + "; hook VFX: " + ", ".join(f"`{h['vfx']}`" for h in d.element_matrix.get("hooks", []) if h.get("vfx")) + ".")
    out.append("- Icons (O): traits " + ", ".join(f"`{d.traits[k]['icon']}`" for k in sorted(d.traits))
               + "; elements " + ", ".join(f"`{d.aspects[k]['icon']}`" for k in sorted(d.aspects))
               + "; hybrids " + ", ".join(f"`{d.combos[k]['icon']}`" for k in sorted(d.combos))
               + "; set bonuses " + ", ".join(sorted({f"`{s['icon']}`" for s in d.set_bonuses.values()}))
               + "; super forms " + ", ".join(f"`{d.super_forms[k]['icon']}`" for k in sorted(d.super_forms)) + ".")
    out.append("- New abilities (O: ability icon each): " + ", ".join(f"`{a}`" for a in abilities) + ".")
    out.append("- Trait ids: " + ", ".join(f"`{k}`" for k in sorted(d.traits)) + ".")
    out.append("- Aspect ids: " + ", ".join(f"`{k}`" for k in sorted(d.aspects)) + "; hybrid names: "
               + ", ".join(f"{d.combos[k]['name']} `{k}`" for k in sorted(d.combos)) + ".")
    out.append("")
    return out


def generated(d: evolution_tree.Data) -> str:
    lines = [START, "", "## Trees per faction and species (generated)", ""]
    for t in evolution_tree.faction_trees(d):
        lines += _tree_section(d, t)
    lines += _elements(d)
    lines += _ids(d)
    lines.append(END)
    return "\n".join(lines) + "\n"


def generated_part(text: str) -> str:
    if START not in text or END not in text:
        return ""
    return text[text.index(START):text.index(END) + len(END)]


def render(data_dir: Path, schema_dir: Path, current: str | None = None) -> str:
    gen = generated(load(data_dir, schema_dir))
    if current is None:
        current = DOC.read_text(encoding="utf-8") if DOC.exists() else ""
    if START in current and END in current:
        return current[:current.index(START)] + gen.rstrip("\n") + current[current.index(END) + len(END):]
    return "# Evolution trees\n\n" + gen


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--data", type=Path, default=REPO / "data")
    parser.add_argument("--schema", type=Path, default=REPO / "schema")
    parser.add_argument("--check", action="store_true", help="exit 1 if docs/EVOLUTION_TREES.md is stale")
    args = parser.parse_args(argv)
    current = DOC.read_text(encoding="utf-8") if DOC.exists() else ""
    text = render(args.data, args.schema, current)
    if args.check:
        if text != current:
            print("docs/EVOLUTION_TREES.md is stale: run python3 tools/gen_evolution_doc.py")
            return 1
        print("docs/EVOLUTION_TREES.md is current")
        return 0
    DOC.write_text(text, encoding="utf-8")
    print(f"wrote {DOC.relative_to(REPO)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
