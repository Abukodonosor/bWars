// Evolve explorer: race picker, mutation tree, unit and building browsers.
(function () {
  "use strict";
  var E = window.Evolve, h = E.h;
  var races = [], byId = {}, current = null;
  var $ = function (id) { return document.getElementById(id); };

  function showDetail(target, race, item, kind) {
    target.replaceChildren(E.detail(race, item, kind));
  }

  function openDialog(race, item, kind) {
    var dlg = $("detail-dialog");
    var box = $("dialog-body");
    showDetail(box, race, item, kind);
    if (dlg.showModal) dlg.showModal(); else dlg.setAttribute("open", "");
  }

  function nodeButton(race, unit, onPick) {
    return h("button", { class: "node", type: "button", "data-id": unit.id, onclick: function () { onPick(unit); } }, [
      unit.img ? h("img", { src: unit.img, alt: "", width: 48, height: 48, loading: "lazy" }) : null,
      h("span", { class: "node-name", text: unit.name }), E.tag(unit.tag)
    ]);
  }

  // Worker at the root; each mutation step hangs under the unit it starts from.
  function renderTree(race) {
    var units = {}; race.units.forEach(function (u) { units[u.id] = u; });
    var kids = {};
    race.tree.forEach(function (s) { (kids[s.from] = kids[s.from] || []).push(s); });
    var seen = {};
    var panel = $("tree-detail");
    function pick(u) {
      document.querySelectorAll("#tree .node[aria-pressed]").forEach(function (b) { b.removeAttribute("aria-pressed"); });
      document.querySelectorAll('#tree .node[data-id="' + CSS.escape(u.id) + '"]').forEach(function (b) { b.setAttribute("aria-pressed", "true"); });
      showDetail(panel, race, u, "unit");
    }
    function branch(id, step) {
      seen[id] = true;
      var u = units[id];
      var label = step ? h("span", { class: "via", text: step.building_name + " · " + E.cost(step.cost) + " · " + step.time + "s" }) : null;
      var children = (kids[id] || []).filter(function (s) { return units[s.to] && !seen[s.to + "<" + id]; });
      var li = h("li", {}, [label, nodeButton(race, u, pick)]);
      if (children.length) {
        li.appendChild(h("ul", {}, children.map(function (s) {
          seen[s.to + "<" + id] = true;
          return branch(s.to, s);
        })));
      }
      return li;
    }
    var root = h("ul", { class: "tree", role: "list" }, [branch(race.worker, null)]);
    var apex = race.units.filter(function (u) { return (u.made_by || []).some(function (m) { return m.from === "*"; }); });
    var rest = race.units.filter(function (u) { return !seen[u.id] && apex.indexOf(u) < 0; });
    var tree = $("tree");
    tree.replaceChildren(root);
    if (apex.length) {
      tree.appendChild(h("h3", { text: "Apex forms" }));
      tree.appendChild(h("p", { class: "muted", text: "A veteran that has been through every mutation building and holds all four elements ascends once per game." }));
      tree.appendChild(h("div", { class: "node-row" }, apex.map(function (u) { return nodeButton(race, u, pick); })));
    }
    if (rest.length) {
      tree.appendChild(h("h3", { text: "Also in the brood" }));
      tree.appendChild(h("div", { class: "node-row" }, rest.map(function (u) { return nodeButton(race, u, pick); })));
    }
    pick(units[race.worker]);
  }

  function renderHeroes(race) {
    $("heroes").replaceChildren.apply($("heroes"), race.heroes.map(function (hero) {
      return card(race, hero, "hero");
    }));
  }

  function renderCombos(race) {
    $("combos").replaceChildren.apply($("combos"), race.combos.map(function (c) {
      return h("div", { class: "panel combo" }, [
        h("h3", { text: c.name }), h("p", { text: c.description }),
        h("ol", {}, c.steps.map(function (s) { return h("li", {}, [h("strong", { text: s.unit }), " (" + s.role + ")"]); })),
        h("p", {}, [h("strong", { class: "good", text: "Result: " }), c.result]),
        h("p", {}, [h("strong", { class: "weak", text: "Counter: " }), c.counter])
      ]);
    }));
  }

  function card(race, item, kind) {
    var meta = kind === "building"
      ? [item.key ? h("kbd", { text: item.key }) : null, " T" + item.tier + " · " + E.cost(item.cost)]
      : [(item.tier ? "T" + item.tier + " · " : "") + item.hp + " hp · " + item.damage + " dmg"];
    return h("button", { class: "card", type: "button", onclick: function () { openDialog(race, item, kind); } }, [
      item.img ? h("img", { src: item.img, alt: "", width: 72, height: 72, loading: "lazy" }) : null,
      h("span", { class: "card-name", text: item.name }), E.tag(item.tag),
      h("span", { class: "card-meta" }, meta.concat(races.length > 1 && $("unit-race").value === "" && kind !== "building" ? [" · " + race.name] : []))
    ]);
  }

  function filtered(raceSel, extra) {
    var list = raceSel.value ? [byId[raceSel.value]] : races;
    return list.reduce(function (acc, r) { return acc.concat(extra(r)); }, []);
  }

  function renderUnits() {
    var role = $("unit-role").value, tier = $("unit-tier").value;
    var items = filtered($("unit-race"), function (r) {
      return r.units.concat(r.heroes).filter(function (u) {
        return (!role || u.tag === role) && (!tier || String(u.tier || "") === tier);
      }).map(function (u) { return card(r, u, u.tag === "HERO" ? "hero" : "unit"); });
    });
    $("unit-grid").replaceChildren.apply($("unit-grid"), items);
    $("unit-count").textContent = items.length + " shown";
  }

  function renderBuildings() {
    var t = $("bld-tag").value;
    var items = filtered($("bld-race"), function (r) {
      return r.buildings.filter(function (b) { return !t || b.tag === t; })
        .map(function (b) { return card(r, b, "building"); });
    });
    $("bld-grid").replaceChildren.apply($("bld-grid"), items);
    $("bld-count").textContent = items.length + " shown";
  }

  function selectRace(id) {
    var race = byId[id] || races[0];
    current = race;
    document.querySelectorAll("#race-tabs button").forEach(function (b) {
      b.setAttribute("aria-pressed", String(b.dataset.race === race.id));
    });
    $("race-blurb").textContent = race.description;
    $("race-view").style.setProperty("--rc", race.color || "var(--gold)");
    renderTree(race); renderHeroes(race); renderCombos(race);
    if (location.hash.slice(1) !== race.id) history.replaceState(null, "", "#" + race.id);
  }

  function fillSelect(sel, values, labels) {
    values.forEach(function (v, i) { sel.appendChild(h("option", { value: v, text: labels ? labels[i] : v })); });
  }

  E.loadIndex().then(function (index) {
    return Promise.all(index.map(function (r) { return E.loadRace(r.id); }));
  }).then(function (list) {
    races = list;
    list.forEach(function (r) { byId[r.id] = r; });
    var tabs = $("race-tabs");
    list.forEach(function (r) {
      tabs.appendChild(h("button", { type: "button", "data-race": r.id, style: "--rc:" + (r.color || "var(--gold)"),
        text: r.name, onclick: function () { selectRace(r.id); } }));
    });
    ["unit-race", "bld-race"].forEach(function (id) {
      fillSelect($(id), list.map(function (r) { return r.id; }), list.map(function (r) { return r.name; }));
    });
    fillSelect($("unit-role"), ["WORK", "MELEE", "RANGE", "CASTER", "FLY", "SIEGE", "TANK", "HERO"],
      ["WORK", "MELEE", "RANGE", "CASTER", "FLY", "SIEGE", "TANK", "HERO"].map(function (t) { return t + " · " + E.TAG_NAMES[t]; }));
    fillSelect($("bld-tag"), ["SUPL", "ECO", "MUT", "BASE", "HERO", "DEF", "UPG", "UTL"],
      ["SUPL", "ECO", "MUT", "BASE", "HERO", "DEF", "UPG", "UTL"].map(function (t) { return t + " · " + E.TAG_NAMES[t]; }));
    ["unit-race", "unit-role", "unit-tier"].forEach(function (id) { $(id).addEventListener("change", renderUnits); });
    ["bld-race", "bld-tag"].forEach(function (id) { $(id).addEventListener("change", renderBuildings); });
    $("dialog-close").addEventListener("click", function () { $("detail-dialog").close(); });
    window.addEventListener("hashchange", function () { selectRace(location.hash.slice(1)); });
    selectRace(location.hash.slice(1));
    renderUnits(); renderBuildings();
    $("loading").hidden = true;
  }).catch(function (err) {
    $("loading").textContent = "Could not load the race data (" + err.message + "). Run make site to generate web-site/data.";
  });
})();
