// Evolve explorer: data loading and the shared detail card.
// Data is web-site/data/*.json, written by tools/export_site_data.py from the game's data/.
// Every string goes in through textContent, never innerHTML.
(function () {
  "use strict";
  var TAG_NAMES = {
    SUPL: "Supply", ECO: "Economy", MUT: "Mutation", HERO: "Hero", BASE: "Main base", DEF: "Defense",
    UPG: "Upgrade", UTL: "Utility", WORK: "Worker", MELEE: "Melee", RANGE: "Ranged", CASTER: "Caster",
    FLY: "Flyer", SIEGE: "Siege", TANK: "Tank"
  };

  function h(tag, attrs, kids) {
    var el = document.createElement(tag);
    if (attrs) {
      for (var k in attrs) {
        if (attrs[k] == null) continue;
        if (k === "text") el.textContent = attrs[k];
        else if (k === "class") el.className = attrs[k];
        else if (k === "style") el.setAttribute("style", attrs[k]);
        else if (k.slice(0, 2) === "on") el.addEventListener(k.slice(2), attrs[k]);
        else el.setAttribute(k, attrs[k]);
      }
    }
    (kids || []).forEach(function (c) {
      if (c == null || c === false) return;
      el.appendChild(typeof c === "string" ? document.createTextNode(c) : c);
    });
    return el;
  }

  function tag(t) {
    return h("span", { class: "tag", style: "--tc:var(--t-" + t + ")", title: TAG_NAMES[t] || t, text: t });
  }

  function cost(c) {
    if (!c) return "free";
    var parts = [];
    if (c.food) parts.push(c.food + " food");
    if (c.minerals) parts.push(c.minerals + " minerals");
    return parts.join(" + ") || "free";
  }

  function stat(label, value) {
    return h("div", { class: "stat" }, [h("dt", { text: label }), h("dd", { text: String(value) })]);
  }

  var cache = {};
  function loadIndex() {
    return fetch("data/index.json").then(function (r) {
      if (!r.ok) throw new Error("data/index.json: " + r.status);
      return r.json();
    });
  }
  function loadRace(id) {
    if (!cache[id]) {
      cache[id] = fetch("data/" + encodeURIComponent(id) + ".json").then(function (r) {
        if (!r.ok) throw new Error(id + ": " + r.status);
        return r.json();
      });
    }
    return cache[id];
  }

  function unitName(race, id) {
    if (id === "*") return "any veteran with all four elements";
    var u = race.units.find(function (x) { return x.id === id; });
    return u ? u.name : id;
  }

  // Detail card for a unit, hero or building.
  function detail(race, item, kind) {
    var img = item.img ? h("img", { src: item.img, alt: item.name, width: 256, height: 256, loading: "lazy" }) : null;
    var stats = h("dl", { class: "stats" }, kind === "building" ? [
      stat("HP", item.hp), stat("Armor", item.armor), stat("Tier", item.tier),
      stat("Cost", cost(item.cost)), item.key ? stat("Key", item.page + " " + item.key) : null
    ] : [
      stat("HP", item.hp), stat("Damage", item.damage), stat("Speed", item.speed),
      stat("Armor", item.armor + (item.armor_type ? " " + item.armor_type : "")),
      stat("Range", item.range), item.tier ? stat("Tier", item.tier) : null,
      item.supply ? stat("Supply", item.supply) : null
    ]);
    var body = [
      h("div", { class: "detail-head" }, [tag(item.tag), h("h3", { text: item.name })]),
      stats,
      item.description ? h("p", { text: item.description }) : null
    ];
    (item.made_by || []).forEach(function (m) {
      body.push(h("p", { class: "made" }, [
        h("strong", { text: "Mutates in " + (m.building_name || m.building) }), ": from " + unitName(race, m.from) +
        ", " + cost(m.cost) + ", " + m.time + " s" + (m.base_tier > 1 ? ", needs a tier " + m.base_tier + " base" : "")
      ]));
    });
    if (kind === "unit" && !(item.made_by || []).length && item.tag === "WORK") {
      body.push(h("p", { class: "made", text: "Trained at the main base. Every fighter starts as one of these." }));
    }
    if (item.good_vs) body.push(h("p", {}, [h("strong", { class: "good", text: "Good against " }), item.good_vs]));
    if (item.weak_vs) body.push(h("p", {}, [h("strong", { class: "weak", text: "Weak against " }), item.weak_vs]));
    if (item.mutates_into && item.mutates_into.length) {
      body.push(h("p", {}, [h("strong", { text: "Mutates: " }), item.mutates_into.join(", ")]));
    }
    if (item.requires && item.requires.length) {
      body.push(h("p", { class: "muted", text: "Requires " + item.requires.join(", ") }));
    }
    if (kind === "hero" && item.element) body.push(h("p", { class: "muted", text: "Element: " + item.element }));
    return h("article", { class: "detail" }, [img ? h("div", { class: "detail-art" }, [img]) : null, h("div", {}, body)]);
  }

  window.Evolve = { h: h, tag: tag, cost: cost, detail: detail, loadIndex: loadIndex, loadRace: loadRace, TAG_NAMES: TAG_NAMES };
})();
