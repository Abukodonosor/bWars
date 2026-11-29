"""The evolution tree derived from data, for tools/validate.py and tools/gen_evolution_doc.py.

Mirrors sim/evolution_tree.gd: nodes are unit types, edges are type mutations; infusions
(keep the type, gain a building's traits and element) and the super form sit on top.
Everything is sorted by id so output is deterministic. Stdlib only.
"""

from __future__ import annotations

from dataclasses import dataclass, field

MAX_DEPTH = 6
ELEMENTS = ("fire", "water", "earth", "metal")
# Units that are not part of the tree: heroes, hero forms, summons and super forms
# (super forms hang off the tree as its last node).
NON_TREE_TAGS = {"hero", "hero_form", "super", "ground_effect", "invulnerable"}


@dataclass
class Data:
    """Plain dict views of the data, by type then id."""

    units: dict = field(default_factory=dict)
    buildings: dict = field(default_factory=dict)
    mutations: dict = field(default_factory=dict)
    factions: dict = field(default_factory=dict)
    species: dict = field(default_factory=dict)
    abilities: dict = field(default_factory=dict)
    heroes: dict = field(default_factory=dict)
    traits: dict = field(default_factory=dict)
    aspects: dict = field(default_factory=dict)
    combos: dict = field(default_factory=dict)
    set_bonuses: dict = field(default_factory=dict)
    super_forms: dict = field(default_factory=dict)
    element_matrix: dict = field(default_factory=dict)

    @classmethod
    def from_index(cls, index: dict) -> "Data":
        """From validate.CrossRefChecker.index ({type: {id: Entity}})."""
        d = cls()
        for attr, typ in (
            ("units", "unit"), ("buildings", "building"), ("mutations", "mutation"),
            ("factions", "faction"), ("species", "species"), ("abilities", "ability"),
            ("heroes", "hero"), ("traits", "trait"), ("aspects", "aspect"), ("combos", "combo"),
            ("set_bonuses", "set_bonus"), ("super_forms", "super_form"),
        ):
            setattr(d, attr, {k: e.obj for k, e in index.get(typ, {}).items()})
        matrices = list(index.get("element_matrix", {}).values())
        d.element_matrix = matrices[0].obj if matrices else {}
        return d

    # --- species overlays -------------------------------------------------------------

    def species_of_faction(self, faction: str) -> list[str]:
        return sorted(sid for sid, s in self.species.items() if s.get("faction") == faction)

    def available(self, content_id: str, species: str) -> bool:
        owners = [sid for sid, s in self.species.items()
                  if any(content_id in ids for ids in s.get("add", {}).values())]
        if owners and species not in owners:
            return False
        sp = self.species.get(species, {})
        return not any(content_id in ids for ids in sp.get("remove", {}).values())


class Tree:
    def __init__(self, data: Data, faction: str, species: str = ""):
        self.data = data
        self.faction = faction
        self.species = species

    # --- nodes and edges --------------------------------------------------------------

    def mutations(self) -> list[dict]:
        import mutation_inputs

        d, sp = self.data, self.species
        worker = d.factions.get(self.faction, {}).get("worker", "")
        out = []
        for mid in sorted(d.mutations):
            if d.buildings.get(d.mutations[mid].get("building"), {}).get("faction") != self.faction:
                continue
            # Fusions and tag inputs become one edge from their primary source.
            m = mutation_inputs.normalized(d.units, worker, self.faction, d.mutations[mid])
            if not m["from_unit"] or not m["to_unit"]:
                continue
            if all(d.available(x, sp) for x in (mid, m["from_unit"], m["to_unit"], m["building"])):
                out.append(m)
        # Pupa stage (sim/metamorphosis.gd): the pupa becomes its adult on its own,
        # an edge from the pupa placed at the building that spun it.
        for m in list(out):
            meta = d.units.get(m["to_unit"], {}).get("metamorphosis")
            if meta and d.available(meta["into"], sp):
                out.append({"id": f"metamorphosis_{m['to_unit']}", "from_unit": m["to_unit"],
                            "to_unit": meta["into"], "building": m["building"], "cost": {},
                            "time": meta.get("time", 0)})
        return out

    def roots(self) -> list[str]:
        d = self.data
        out = set()
        worker = d.factions.get(self.faction, {}).get("worker")
        if worker:
            out.add(worker)
        for bid, b in d.buildings.items():
            if b.get("faction") != self.faction or not d.available(bid, self.species):
                continue
            for uid in b.get("produces", []):
                if uid in d.units and uid not in d.heroes and d.available(uid, self.species):
                    out.add(uid)
        return sorted(out)

    def units(self) -> list[str]:
        out = set(self.roots())
        for m in self.mutations():
            out.update((m["from_unit"], m["to_unit"]))
        return sorted(out)

    def depths(self) -> dict[str, int]:
        """Longest-path depth from the roots (bounded, so a cycle cannot loop forever)."""
        depth = {r: 0 for r in self.roots()}
        edges = self.mutations()
        for _ in range(MAX_DEPTH * 2 + 2):
            changed = False
            for m in edges:
                f, t = m["from_unit"], m["to_unit"]
                if f in depth and depth[f] + 1 > depth.get(t, -1) and depth[f] + 1 <= MAX_DEPTH * 2 + 1:
                    depth[t] = depth[f] + 1
                    changed = True
            if not changed:
                break
        return depth

    def rows(self) -> list[list[str]]:
        """Rows by depth, ordered by the parents' mean column then id (as layout() in GDScript)."""
        depth = self.depths()
        rows: list[list[str]] = []
        for uid in sorted(depth):
            while len(rows) <= depth[uid]:
                rows.append([])
            rows[depth[uid]].append(uid)
        col: dict[str, int] = {}
        edges = self.mutations()
        for row in rows:
            def key(uid: str):
                cols = [col[m["from_unit"]] for m in edges if m["to_unit"] == uid and m["from_unit"] in col]
                return (sum(cols) / len(cols) if cols else -1.0, uid)
            row.sort(key=key)
            for i, uid in enumerate(row):
                col[uid] = i
        return rows

    def cycles(self) -> list[list[str]]:
        """Each mutation that closes a cycle, as the unit chain."""
        edges: dict[str, list[str]] = {}
        for m in self.mutations():
            edges.setdefault(m["from_unit"], []).append(m["to_unit"])
        found = []
        for m in self.mutations():
            # Is from_unit reachable from to_unit?
            seen, stack = set(), [m["to_unit"]]
            while stack:
                u = stack.pop()
                if u == m["from_unit"]:
                    found.append([m["from_unit"], m["to_unit"]])
                    break
                if u in seen:
                    continue
                seen.add(u)
                stack.extend(edges.get(u, []))
        return found

    # --- evolution layer --------------------------------------------------------------

    def evolution_buildings(self) -> list[str]:
        d = self.data
        out = set()
        for t in d.traits.values():
            b = d.buildings.get(t.get("building"))
            if b and b.get("faction") == self.faction and d.available(t["building"], self.species):
                out.add(t["building"])
        return sorted(out)

    def traits_of(self, building: str) -> list[str]:
        return sorted(tid for tid, t in self.data.traits.items() if t.get("building") == building)

    def aspects_of(self, building: str) -> list[str]:
        return sorted(aid for aid, a in self.data.aspects.items() if building in a.get("buildings", []))

    def super_form(self) -> dict | None:
        for fid in sorted(self.data.super_forms):
            f = self.data.super_forms[fid]
            if f.get("faction") == self.faction and (not f.get("species") or self.species in f["species"]):
                return f
        return None

    def set_bonuses(self) -> list[dict]:
        out = [s for s in self.data.set_bonuses.values()
               if s.get("faction") == self.faction and (not s.get("species") or self.species in s["species"])]
        return sorted(out, key=lambda s: (s["distinct_buildings"], s["id"]))

    def combos(self) -> list[dict]:
        reach = {a for b in self.evolution_buildings() for a in self.aspects_of(b)}
        return [self.data.combos[c] for c in sorted(self.data.combos)
                if all(a in reach for a in self.data.combos[c].get("aspects", []))]

    # --- rules ------------------------------------------------------------------------

    def problems(self) -> list[str]:
        d = self.data
        where = f"{self.faction}/{self.species or 'base'}"
        out = []
        depth = self.depths()
        for c in self.cycles():
            out.append(f"{where}: mutation cycle {c[0]} -> {c[1]} -> ... -> {c[0]}")
        for m in self.mutations():
            if m["building"] not in d.buildings:
                out.append(f"{where}: mutation {m['id']}: building {m['building']!r} does not exist")
            if m["from_unit"] not in depth:
                out.append(f"{where}: mutation {m['id']}: {m['from_unit']} is not reachable from a worker or trained unit")
        if depth and max(depth.values()) > MAX_DEPTH:
            out.append(f"{where}: tree deeper than {MAX_DEPTH} mutations")
        # Orphans and the evolution rules below need a complete pack: partial packs
        # (tests, mods adding one unit) without an evolution layer skip them.
        tree_units = set(self.units())
        summoned = _summoned_units(d)
        for uid, u in sorted(d.units.items()) if d.traits else []:
            if u.get("faction") != self.faction or not d.available(uid, self.species):
                continue
            if uid in tree_units or uid in summoned or uid in d.heroes or set(u.get("tags", [])) & NON_TREE_TAGS:
                continue
            out.append(f"{where}: unit {uid} is an orphan (no mutation or building makes it)")
        # Every mutation building grants a trait (once the data has an evolution layer).
        for bid, b in sorted(d.buildings.items()) if d.traits else []:
            if b.get("faction") != self.faction or not d.available(bid, self.species):
                continue
            # Mutation-role buildings; a supply house that also hosts a healer
            # mutation is not part of the evolution path.
            if b.get("role") == "mutation" and not self.traits_of(bid):
                out.append(f"{where}: mutation building {bid} grants no evolution trait")
        f = self.super_form()
        if d.traits and f is None:
            out.append(f"{where}: no super form at the end of the tree")
        if f is not None:
            offered = {a for b in self.evolution_buildings() for a in self.aspects_of(b)}
            for a in f.get("requires", {}).get("aspects", []):
                if a not in offered:
                    out.append(f"{where}: super form {f['id']} needs aspect {a!r} but no building offers it")
            if f.get("building") not in d.buildings or not d.available(f["building"], self.species):
                out.append(f"{where}: super form {f['id']} ascends at {f.get('building')!r}, which this species lacks")
        return out


def _summoned_units(d: Data) -> set[str]:
    out = set()
    for a in d.abilities.values():
        for eff in a.get("effects", []):
            if "unit" in eff:
                out.add(eff["unit"])
    return out


def faction_trees(d: Data) -> list[Tree]:
    """One tree per faction (base) and per species of it, sorted."""
    out = []
    for fid in sorted(d.factions):
        if fid == "neutral":
            continue
        out.append(Tree(d, fid, ""))
        out.extend(Tree(d, fid, sid) for sid in d.species_of_faction(fid))
    return out
