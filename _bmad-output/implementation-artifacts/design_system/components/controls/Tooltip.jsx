import React from "react";
import { zsMs } from "../menus/Menu.jsx";

let zsTipWarmUntil = 0;
const ZS_FLIP = { bottom: "top", top: "bottom", right: "left", left: "right" };

// jj's diagrams in a mono label, cut out with the app's two expressions (JjMessage): a run of gutter lines (spaces, a line
// number, `|`) that holds a marker line such as `  |     ^-----^` is drawn; everything else is words. null without a diagram.
const ZS_GUTTER = /(?:^ *\d* \|(?: [^\n]*)?(?:\n|$))+/gm;
const ZS_MARKER = /^( +\|[ \t]+)(\^[-^]*)[ \t\r]*$/m;
function zsTipParts(text) {
  const parts = [];
  let from = 0;
  for (const run of text.matchAll(ZS_GUTTER)) {
    const m = ZS_MARKER.exec(run[0]);
    if (!m) continue;
    if (run.index > from) parts.push({ text: text.slice(from, run.index - 1) });
    const end = run[0].endsWith("\n") ? run.index + run[0].length - 1 : run.index + run[0].length;
    parts.push({ text: text.slice(run.index, end), at: m.index + m[1].length, len: m[2].length });
    from = end + 1;
  }
  if (!parts.length) return null;
  if (from <= text.length) parts.push({ text: text.slice(from) });
  return parts;
}

// Tooltip — replaces the HTML title on controls. After --delay-tooltip (700ms) of rest; at once while "warm" (another tooltip closed
// less than --dur-tooltip-warm ago). Verbs first, jj underneath: label (+ shortcut, plain text) on the first line, the exact command under it.
// Placement: 8px from the control; when it would leave the window it FLIPS to the other side, then CLAMPS 8px inside the edges
// (shifted along its axis, the arrowless box never covers the control). Hides on leave (--dur-exit fade) and on press.
// Keyboard focus shows it after the same delay; it is the control's description for VoiceOver (aria-describedby) while shown.
// A disabled control with a reason: wrap it — the anchor keeps the hover while the control takes none (base.css › disabled).
// mono: the label is jj's own text (a refusal's Caused by: diagram and hints), mono --fs-sm, lines and spaces kept. With a diagram
// the bubble is as wide as its widest diagram line (300–640px, never wider than the window less 8px each side); the diagram lines
// never wrap, a wider one is cut and opened with the marker in view (16px free beside it, as the app's JjDiagram opens); words wrap.
// hold (sync #35): it hides by itself after 5s (Settings › Appearance › "Hide tooltips after"; null = never) and shows again only
// after the pointer has left and come back. delay follows "Show tooltips after" (0.7s default = --delay-tooltip).
export function Tooltip({ label, cmd, shortcut, placement = "bottom", mono, open, delay, hold = 5000, children, className = "" }) {
  const [show, setShow] = React.useState(false);
  const [closing, setClosing] = React.useState(false);
  const [fit, setFit] = React.useState({ side: placement, dx: 0, dy: 0, done: false });
  const t = React.useRef(0), tip = React.useRef(null), spent = React.useRef(false);
  const id = React.useId();
  React.useEffect(() => () => clearTimeout(t.current), []);
  const fade = () => { setClosing(true); t.current = setTimeout(() => { setShow(false); setClosing(false); }, zsMs("--dur-exit", 120)); };
  const enter = () => {
    if (spent.current) return;
    clearTimeout(t.current);
    t.current = setTimeout(() => {
      setClosing(false); setFit({ side: placement, dx: 0, dy: 0, done: false }); setShow(true);
      if (hold != null) t.current = setTimeout(() => { spent.current = true; fade(); }, hold);
    }, Date.now() < zsTipWarmUntil ? 0 : delay != null ? delay : zsMs("--delay-tooltip", 700));
  };
  const leave = () => {
    spent.current = false;
    clearTimeout(t.current);
    if (!show) return;
    zsTipWarmUntil = Date.now() + zsMs("--dur-tooltip-warm", 600);
    fade();
  };
  const visible = open != null ? open : show;
  const parts = mono && typeof label === "string" ? zsTipParts(label) : null;
  // a diagram: widen the bubble to its widest line, then open each cut line at the marker (before the flip and clamp measure it)
  React.useLayoutEffect(() => {
    const el = tip.current; if (!visible || !el || !parts) return;
    const lines = [...el.querySelectorAll(".zs-tip-dia")];
    const widest = Math.max(...lines.map((d) => d.scrollWidth));
    el.style.setProperty("--tip-max", Math.max(0, Math.min(640, window.innerWidth - 16, Math.max(300, widest + 18))) + "px");
    for (const d of lines) {
      const box = d.getBoundingClientRect(), mark = d.querySelector(".zs-tip-mark").getBoundingClientRect();
      const left = mark.left - box.left + d.scrollLeft, right = left + mark.width, view = d.clientWidth;
      const room = Math.min(16, Math.max(0, (view - (right - left)) / 2));
      d.scrollLeft = Math.min(Math.max(0, Math.min(right + room - view, left - room)), Math.max(0, d.scrollWidth - view));
    }
  }, [visible, label, mono]);
  // measure once per showing: flip if the preferred side has no room, then clamp along the other axis
  React.useLayoutEffect(() => {
    const el = tip.current; if (!visible || !el || fit.done) return;
    const r = el.getBoundingClientRect(), W = window.innerWidth, H = window.innerHeight, m = 8;
    let side = fit.side;
    const out = { bottom: r.bottom > H - m, top: r.top < m, right: r.right > W - m, left: r.left < m };
    if (out[side] && side === placement) { setFit({ side: ZS_FLIP[side], dx: 0, dy: 0, done: false }); return; }
    const vertical = side === "bottom" || side === "top";
    const dx = vertical ? (r.left < m ? m - r.left : r.right > W - m ? W - m - r.right : 0) : 0;
    const dy = vertical ? 0 : (r.top < m ? m - r.top : r.bottom > H - m ? H - m - r.bottom : 0);
    setFit({ side, dx, dy, done: true });
  }, [visible, fit]);
  return (
    <span className={("zs-tip-anchor " + className).trim()} onMouseEnter={enter} onMouseLeave={leave} onPointerDown={leave}
      onFocus={(e) => { try { if (e.target.matches(":focus-visible")) enter(); } catch (_) {} }} onBlur={leave} aria-describedby={visible ? id : undefined}>
      {children}
      {visible && (
        <span ref={tip} id={id} role="tooltip" className={["zs-tip", "is-" + fit.side, mono && "is-mono", parts && "has-diagram", closing && "is-closing"].filter(Boolean).join(" ")}
          style={{ "--tip-dx": fit.dx + "px", "--tip-dy": fit.dy + "px" }}>
          <span className="zs-tip-l"><span>{parts ? parts.map((p, i) => p.at == null
            ? <span key={i} className="zs-tip-w">{p.text}</span>
            : <span key={i} className="zs-tip-dia">{p.text.slice(0, p.at)}<span className="zs-tip-mark">{p.text.slice(p.at, p.at + p.len)}</span>{p.text.slice(p.at + p.len)}</span>) : label}</span>{shortcut && <span className="zs-tip-k">{shortcut}</span>}</span>
          {cmd && <code className="zs-tip-cmd">{cmd}</code>}
        </span>
      )}
    </span>
  );
}
