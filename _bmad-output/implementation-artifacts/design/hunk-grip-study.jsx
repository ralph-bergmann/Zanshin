/* global React, ReactDOM */
// HUNK GRIP STUDY (2026-11-27): Ralph's idea for dragging a hunk part. The 2px pick line on the part's left edge becomes
// a two-column strip: a thin column (the line as today) and a wider grip column beside it. Not picked: pointer on the
// part lights both columns as one grip. Picked: the thin column stays on; pointer on the part adds the grip column.
// Either way a press anywhere on the strip (both columns, the part's full height) starts the drag. The checkbox only picks.
(() => {
const { useState, useEffect } = React;

const P = {
  check: <path d="M3 8.5l3 3 7-7" stroke="currentColor" strokeWidth="1.8" fill="none" strokeLinecap="round" strokeLinejoin="round"/>,
  unified: <g stroke="currentColor" strokeWidth="1.3" fill="none"><rect x="2" y="3" width="12" height="10" rx="1.2"/><path d="M2 8h12"/></g>,
  side: <g stroke="currentColor" strokeWidth="1.3" fill="none"><rect x="2" y="3" width="12" height="10" rx="1.2"/><path d="M8 3v10"/></g>,
};
const Ic = ({ n, s = 14 }) => <svg width={s} height={s} viewBox="0 0 16 16" aria-hidden="true">{P[n]}</svg>;

function Check({ on, onToggle, label }) {
  return (
    <button className={"gck" + (on ? " on" : "")} role="checkbox" aria-checked={on} aria-label={label} title={label}
      onPointerDown={(e) => e.stopPropagation()} onClick={(e) => { e.stopPropagation(); onToggle(); }}>
      {on && <Ic n="check" s={10}/>}
    </button>
  );
}

// Rows of a diff, each changed run a part (what can be picked and dragged on its own).
const parse = (src) => {
  let o = 0, n = 0, part = -1;
  const rows = src.split("\n").map((t) => {
    const k = t[0] || " ", s = t.slice(1);
    return { k, s, o: k !== "+" ? ++o : null, n: k !== "-" ? ++n : null };
  });
  rows.forEach((r, i) => {
    if (r.k === " ") return;
    const prev = rows[i - 1], next = rows[i + 1];
    if (!prev || prev.k === " ") { part++; r.first = true; }
    if (!next || next.k === " ") r.last = true;
    r.part = part;
  });
  return rows;
};

const SRC = ` class SettingsPage extends StatelessWidget {
   const SettingsPage({super.key});
+  static const route = '/settings';

   @override
   Widget build(BuildContext context) {
-    return Scaffold(
-      body: SettingsList(),
+    return ZsWindow(
+      title: 'Settings',
+      child: SettingsList(),
     );
   }

+  // Opens the page from anywhere.
+  static void open(BuildContext context) => context.go(route);
 }`;
const ROWS = parse(SRC);

const MINI = `   Widget build(BuildContext context) {
-    return Scaffold(
+    return ZsWindow(
       child: SettingsList(),`;
const MINI_ROWS = parse(MINI);

// One hunk with the grip strip. hover / grip: the part under the pointer, and on its strip; lifted: parts being dragged.
function Hunk({ rows, picks, toggle, hover, grip, lifted, dots, onHover, onGrip, onDragStart }) {
  return (
    <div className="isd-dbody" onMouseLeave={() => { onHover(null); onGrip(null); }}>
      <div className="isd-dcontent is-wide">
        {rows.map((l, i) => {
          const p = l.part ?? null, on = p != null && picks.has(p);
          const lit = p != null && (hover === p || grip === p);
          const cls = "isd-line cs-line k" + (l.k === "+" ? "a" : l.k === "-" ? "r" : "c")
            + (on ? " is-pick" : "") + (lit ? " hg-hover" : "") + (p != null && grip === p ? " hg-grip" : "")
            + (lit && dots ? " hg-dots" : "") + (p != null && lifted.has(p) ? " is-lifted" : "")
            + (l.first ? " hg-first" : "") + (l.last ? " hg-last" : "");
          return (
            <div key={i} className={cls} onMouseEnter={() => onHover(p)}>
              <span className="cs-gut hg-gut">
                <span className={"hg-strip" + (p != null ? " is-part" : "")} title={p != null ? "Drag these lines onto a change" : undefined}
                  onMouseEnter={() => onGrip(p)} onMouseLeave={() => onGrip(null)}
                  onPointerDown={(e) => { if (p != null) { e.preventDefault(); onDragStart(p, e); } }}>
                  <i className="hg-thin"/><i className="hg-wide"/>
                </span>
                <span className="hg-box">{l.first && <Check on={on} onToggle={() => toggle(p)} label={on ? "Unpick these lines" : "Pick these lines"}/>}</span>
              </span>
              <span className="isd-nums"><span>{l.o ?? ""}</span><span>{l.n ?? ""}</span></span>
              <span className="isd-sig">{l.k === "+" ? "+" : l.k === "-" ? "−" : ""}</span><span className="isd-txt">{l.s}</span>
            </div>
          );
        })}
      </div>
    </div>
  );
}

const DiffBar = ({ name, dir }) => (
  <div className="isd-dbar">
    <span className="isd-dpath"><span className="isd-dname">{name}</span><span className="isd-ddir">{dir}</span></span>
    <div className="isd-seg" role="radiogroup" aria-label="Diff layout">
      <button className="on" title="Unified"><Ic n="unified" s={13}/></button>
      <button title="Side by side"><Ic n="side" s={13}/></button>
    </div>
  </div>
);

// Section 1: real hover, real picks, a real drag (press on the strip and move; release anywhere drops nothing).
function Live({ dots }) {
  const [picks, setPicks] = useState(() => new Set([2]));
  const [hover, setHover] = useState(null);
  const [grip, setGrip] = useState(null);
  const [drag, setDrag] = useState(null);
  const toggle = (p) => setPicks((s) => { const n = new Set(s); n.has(p) ? n.delete(p) : n.add(p); return n; });
  // a picked part drags the whole pick (the app's rule since Story 10.27); an unpicked one drags itself
  const lifted = drag ? (picks.has(drag.part) ? new Set(picks) : new Set([drag.part])) : new Set();
  useEffect(() => {
    if (!drag) return undefined;
    document.body.classList.add("hg-dragging");
    const move = (e) => setDrag((d) => d && { ...d, x: e.clientX, y: e.clientY });
    const up = () => setDrag(null);
    window.addEventListener("pointermove", move);
    window.addEventListener("pointerup", up);
    return () => { document.body.classList.remove("hg-dragging"); window.removeEventListener("pointermove", move); window.removeEventListener("pointerup", up); };
  }, [drag != null]);
  const taken = ROWS.filter((r) => r.part != null && lifted.has(r.part));
  return (
    <div className="isd-diff cs-code hg-diff" tabIndex={-1}>
      <DiffBar name="settings_page.dart" dir="app/lib/src/features/settings/"/>
      <Hunk rows={ROWS} picks={picks} toggle={toggle} hover={drag ? null : hover} grip={drag ? drag.part : grip} lifted={lifted} dots={dots}
        onHover={setHover} onGrip={setGrip} onDragStart={(p, e) => setDrag({ part: p, x: e.clientX, y: e.clientY })}/>
      {drag && (
        <div className="hg-ghost" style={{ left: drag.x, top: drag.y }}>
          {lifted.size} {lifted.size === 1 ? "hunk" : "hunks"} · settings_page.dart
          <span className="a">+{taken.filter((r) => r.k === "+").length}</span>
          <span className="r">−{taken.filter((r) => r.k === "-").length}</span>
        </div>
      )}
    </div>
  );
}

// Section 2: every state, frozen.
const COLS = [["rest", "Pointer elsewhere"], ["part", "Pointer on the part"], ["strip", "Pointer on the strip"], ["drag", "Dragging"]];
function Frozen({ picked, state, dots }) {
  const picks = new Set(picked ? [0] : []);
  const noop = () => {};
  return (
    <div className={state === "rest" ? "" : "force-code"}>
      <div className="isd-diff cs-code">
        <Hunk rows={MINI_ROWS} picks={picks} toggle={noop} dots={dots}
          hover={state === "part" ? 0 : null} grip={state === "strip" || state === "drag" ? 0 : null}
          lifted={new Set(state === "drag" ? [0] : [])} onHover={noop} onGrip={noop} onDragStart={noop}/>
      </div>
    </div>
  );
}

function App() {
  const [width, setWidth] = useState(8);
  const [dots, setDots] = useState(false);
  const [theme, setTheme] = useState(document.documentElement.dataset.theme || "dark");
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  const seg = (value, set, options) => (
    <div className="isd-seg" role="radiogroup">
      {options.map(([k, t]) => <button key={String(k)} className={value === k ? "on" : ""} onClick={() => set(k)}>{t}</button>)}
    </div>
  );
  return (
    <div className="cs-win" style={{ "--hg-w": width + "px" }}>
      <header className="cs-head">
        <b>Hunk Grip Study</b> — dragging a hunk part by its edge instead of its checkbox. The 2px pick line becomes a
        strip of two columns: a thin one (the line as today) and a wider grip column beside it. <b>Not picked:</b> with
        the pointer on the part, both columns light up as one grip. <b>Picked:</b> the thin column stays on as today;
        with the pointer on the part, the grip column shows beside it. A press anywhere on the strip — both columns,
        the part's full height — starts the drag. The checkbox only picks.
        <div className="hg-tweaks">
          <span>Grip column {seg(width, setWidth, [[6, "6 px"], [8, "8 px"], [10, "10 px"]])}</span>
          <span>Dots {seg(dots, setDots, [[true, "on"], [false, "off"]])}</span>
          <span>Theme {seg(theme, setTheme, [["light", "Paper"], ["dark", "Night"]])}</span>
        </div>
      </header>
      <section>
        <h2>1 · Try it</h2>
        <p className="cs-note">Move over a part, pick one, press on the strip and drag. Part 3 starts picked: dragging
          it takes every picked part, an unpicked part drags alone (the app's rule today). The first part is one line,
          the case where the checkbox alone left no room for a grip.</p>
        <Live dots={dots}/>
      </section>
      <section>
        <h2>2 · Every state</h2>
        <div className="hg-board">
          <span/>
          {COLS.map(([k, t]) => <span key={k} className="hg-col">{t}</span>)}
          {[[false, "Not picked"], [true, "Picked"]].map(([picked, label]) => (
            <React.Fragment key={label}>
              <span className="hg-rowh">{label}</span>
              {COLS.map(([k]) => <Frozen key={k} picked={picked} state={k} dots={dots}/>)}
            </React.Fragment>
          ))}
        </div>
      </section>
      <section>
        <h2>Open points (my proposals)</h2>
        <p className="cs-note">
          1. The strip shows as soon as the pointer is anywhere on the part, so it can be found; the grab cursor and the
          stronger tint come only on the strip itself.<br/>
          2. The gutter grows by the grip column (22 → 30 px at 8 px).<br/>
          3. The dots say "grab here" without an icon; switch them off above to compare.<br/>
          4. Side by side the gutter leads the row, so the strip sits there the same way (not shown).
        </p>
      </section>
    </div>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App/>);
})();
