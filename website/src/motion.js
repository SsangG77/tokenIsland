// Scroll-linked slide-in: cards and screenshots move in from the side as you scroll.
// Content stays fully visible without JS and for reduced-motion users.
(function () {
  if (!window.matchMedia || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  var els = [].slice.call(document.querySelectorAll("main .card, main .steps li, main .shot, main .row, main .rowimg img, main .tile, main .plan, main .band, main .final, main details"));
  if (!els.length) return;
  document.documentElement.classList.add("motion");
  els.forEach(function (el, i) {
    var dir = el.tagName === "IMG" || el.classList.contains("shot") ? 1 : (i % 2 ? 1 : -1);
    el.__dir = dir;
  });
  var ticking = false;
  function update() {
    ticking = false;
    var vh = window.innerHeight;
    els.forEach(function (el) {
      var r = el.getBoundingClientRect();
      var p = (vh - r.top) / (vh * 0.45);
      p = p < 0 ? 0 : p > 1 ? 1 : p;
      var e = 1 - Math.pow(1 - p, 2);
      var dist = el.tagName === "IMG" ? 110 : 70;
      el.style.transform = "translate3d(" + ((1 - e) * dist * el.__dir).toFixed(1) + "px,0,0)";
      el.style.opacity = (0.15 + 0.85 * e).toFixed(3);
    });
  }
  function onScroll() { if (!ticking) { ticking = true; requestAnimationFrame(update); } }
  window.addEventListener("scroll", onScroll, { passive: true });
  window.addEventListener("resize", onScroll);
  update();
})();
