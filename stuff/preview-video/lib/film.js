// Helpers shared by every scene of the Zanshin preview film. Loaded once by index.html, before the scenes mount.
//
// The scenes draw each frame from the film's time alone (a render seeks to any frame, in any order), so the
// helpers here are pure: tracks of keyframes read at a time, and builders that return DOM.
window.Film = (() => {
  const APP_W = 1920;
  const APP_H = 1080;

  // The music runs at 100 beats a minute, four to the bar; the cut is laid on it. bar(1) is the film's start.
  const BEAT = 0.6;
  const bar = (number, beat = 1) => (number - 1) * 4 * BEAT + (beat - 1) * BEAT;

  const eases = new Map();
  const ease = (name) => {
    if (!eases.has(name)) eases.set(name, gsap.parseEase(name || "none"));
    return eases.get(name);
  };
  const clamp01 = (u) => (u < 0 ? 0 : u > 1 ? 1 : u);
  const mix = (a, b, u) => a + (b - a) * u;

  // A value over time. keys: [[time, value, easeIntoThisKey], ...], sorted by time. The value is a number or an
  // array of numbers; it holds before the first key and after the last.
  function track(keys) {
    return (t) => {
      if (t <= keys[0][0]) return keys[0][1];
      for (let i = 1; i < keys.length; i++) {
        if (t < keys[i][0]) {
          const [t0, v0] = keys[i - 1];
          const [t1, v1, name] = keys[i];
          const u = ease(name || "power2.inOut")((t - t0) / (t1 - t0));
          return Array.isArray(v0) ? v0.map((v, k) => mix(v, v1[k], u)) : mix(v0, v1, u);
        }
      }
      return keys[keys.length - 1][1];
    };
  }

  // 0 before `start`, 1 after `start + duration`, eased in between.
  const ramp = (t, start, duration, name) => ease(name || "power2.out")(clamp01((t - start) / duration));

  // 1 at `start`, back to 0 after `duration`: a flash, a ring, a press.
  const pulse = (t, start, duration, name) => (t < start ? 0 : 1 - ease(name || "power2.out")(clamp01((t - start) / duration)));

  // One element from an HTML string.
  function el(html) {
    const template = document.createElement("template");
    template.innerHTML = html.trim();
    return template.content.firstElementChild;
  }

  // The camera: shows the app rectangle centred on (cx, cy) at `zoom` (1 = the app fills the frame).
  function camera(node, cx, cy, zoom) {
    const x = APP_W / 2 - cx * zoom;
    const y = APP_H / 2 - cy * zoom;
    node.style.transform = `translate(${x.toFixed(2)}px, ${y.toFixed(2)}px) scale(${zoom.toFixed(4)})`;
  }

  // Splits a title into word spans (for the per-word arrival) and returns them.
  function words(node) {
    const text = node.textContent.trim();
    node.textContent = "";
    return text.split(/\s+/).map((word, index, all) => {
      const span = document.createElement("span");
      span.className = "w";
      span.textContent = word;
      node.appendChild(span);
      if (index < all.length - 1) node.appendChild(document.createTextNode(" "));
      return span;
    });
  }

  // A title arrives word by word (blur and opacity, no travel), holds dead still, and leaves with a blur.
  function title(tl, node, at, until, options = {}) {
    const spans = words(node);
    const stagger = options.stagger ?? 0.067;
    tl.set(node, { opacity: 1 }, at);
    spans.forEach((span, index) => {
      tl.fromTo(
        span,
        { opacity: 0, filter: "blur(8px)" },
        { opacity: 1, filter: "blur(0px)", duration: 0.2, ease: "power2.out" },
        at + index * stagger,
      );
    });
    if (until != null) {
      tl.to(node, { opacity: 0, filter: "blur(8px)", duration: 0.2, ease: "power2.in" }, until - 0.2);
    }
    return spans;
  }

  return { APP_W, APP_H, BEAT, bar, ease, clamp01, mix, track, ramp, pulse, el, camera, words, title };
})();
