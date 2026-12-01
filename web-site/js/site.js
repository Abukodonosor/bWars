// Shared page behaviour: mobile nav, background parallax and drifting spores.
// Everything here is decoration; the pages work without JavaScript.
(function () {
  "use strict";
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)");

  var toggle = document.querySelector(".nav-toggle");
  var nav = document.getElementById("nav");
  if (toggle && nav) {
    toggle.addEventListener("click", function () {
      var open = nav.classList.toggle("open");
      toggle.setAttribute("aria-expanded", String(open));
    });
  }

  // Parallax: one CSS variable; each layer scales it by its own --depth.
  var backdrop = document.querySelector(".backdrop");
  var ticking = false;
  function onScroll() {
    if (ticking || reduce.matches || !backdrop) return;
    ticking = true;
    requestAnimationFrame(function () {
      backdrop.style.setProperty("--py", String(window.scrollY));
      ticking = false;
    });
  }
  window.addEventListener("scroll", onScroll, { passive: true });

  // Spores and embers: a few dozen soft dots on one canvas, paused when the
  // tab is hidden and never started for reduced motion.
  var canvas = document.getElementById("spores");
  if (!canvas || reduce.matches || !canvas.getContext) return;
  var ctx = canvas.getContext("2d");
  var dots = [];
  var w = 0, h = 0, raf = 0;
  var colors = ["255,190,90", "255,140,50", "170,220,110", "255,220,150"];

  function resize() {
    var dpr = Math.min(window.devicePixelRatio || 1, 2);
    w = window.innerWidth; h = window.innerHeight;
    canvas.width = w * dpr; canvas.height = h * dpr;
    canvas.style.width = w + "px"; canvas.style.height = h + "px";
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    var want = Math.round(Math.min(60, (w * h) / 26000));
    while (dots.length < want) dots.push(spawn(true));
    dots.length = want;
  }
  function spawn(anywhere) {
    return {
      x: Math.random() * w, y: anywhere ? Math.random() * h : h + 10,
      r: 0.6 + Math.random() * 2.2, vy: -(0.12 + Math.random() * 0.4),
      sway: Math.random() * Math.PI * 2, c: colors[(Math.random() * colors.length) | 0],
      a: 0.15 + Math.random() * 0.45
    };
  }
  function frame(t) {
    ctx.clearRect(0, 0, w, h);
    for (var i = 0; i < dots.length; i++) {
      var d = dots[i];
      d.y += d.vy;
      d.x += Math.sin(t / 1800 + d.sway) * 0.25;
      if (d.y < -10) dots[i] = d = spawn(false);
      var g = ctx.createRadialGradient(d.x, d.y, 0, d.x, d.y, d.r * 4);
      g.addColorStop(0, "rgba(" + d.c + "," + d.a + ")");
      g.addColorStop(1, "rgba(" + d.c + ",0)");
      ctx.fillStyle = g;
      ctx.beginPath(); ctx.arc(d.x, d.y, d.r * 4, 0, Math.PI * 2); ctx.fill();
    }
    raf = requestAnimationFrame(frame);
  }
  document.addEventListener("visibilitychange", function () {
    if (document.hidden) cancelAnimationFrame(raf);
    else raf = requestAnimationFrame(frame);
  });
  reduce.addEventListener && reduce.addEventListener("change", function () {
    if (reduce.matches) { cancelAnimationFrame(raf); ctx.clearRect(0, 0, w, h); }
  });
  window.addEventListener("resize", resize);
  resize();
  raf = requestAnimationFrame(frame);
})();
