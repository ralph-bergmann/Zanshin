/* global React, ReactDOM */
// WHITESPACE PICKS STUDY (2026-12-01, Story 10.55): Ralph's case from the TWMS-Controller change qrxplumm
// (parse_test.go, first hunk). The rows are jj's own (`whitespace-picks-data.js`); picks are exact sections A, B, C and
// persist across the whitespace toggle, as in the app. Tweaks compare today's behaviour with the proposals.
(() => {
const { useState, useEffect, useMemo } = React;

// The exact sections of the hunk, by line ranges (old, new).
const SECTIONS = {
  A: { old: [144, 170], new: [144, 146] },
  B: { old: [174, 189], new: [150, 151] },
  C: { old: [194, 194], new: [156, 156] },
};
const NAMES = Object.keys(SECTIONS);
const inRange = (x, [a, b]) => x != null && x >= a && x <= b;
const secOld = (o) => NAMES.find((s) => inRange(o, SECTIONS[s].old)) ?? null;
const secNew = (n) => NAMES.find((s) => inRange(n, SECTIONS[s].new)) ?? null;
const kindOf = (r) => (r.ctx ? "c" : r.o != null && r.n != null ? "x" : r.o != null ? "r" : "a");

// Each row's part. A row touches the sections of its old and new number; one row touching two ties them (10.41).
// `orphan`: what a row the ignoring read shows as changed, on lines no section holds, gets:
// none (today) or above (the part of the nearest row above with a part).
function partition(rows, orphan) {
  const root = Object.fromEntries(NAMES.map((s) => [s, s]));
  const find = (s) => (root[s] === s ? s : (root[s] = find(root[s])));
  const tie = (a, b) => { root[find(a)] = find(b); };
  const touched = rows.map((r) => [...new Set([secOld(r.o), secNew(r.n)].filter(Boolean))]);
  touched.forEach((t) => t.slice(1).forEach((s) => tie(t[0], s)));
  const orphanAt = (i) => touched[i].length === 0 && !rows[i].ctx;
  const near = (i, step) => { for (let j = i + step; j >= 0 && j < rows.length; j += step) if (touched[j].length) return touched[j][0]; return null; };
  const anchor = rows.map((_, i) => {
    if (!orphanAt(i) || orphan === "none") return touched[i][0] ?? null;
    return near(i, -1) ?? near(i, 1);
  });
  const parts = {};
  rows.forEach((_, i) => { if (anchor[i]) touched[i].concat(anchor[i]).forEach((s) => { (parts[find(s)] ??= new Set()).add(s); }); });
  return rows.map((r, i) => ({
    ...r, k: kindOf(r), orphan: orphanAt(i),
    part: anchor[i] ? find(anchor[i]) : null,
    own: touched[i].length ? touched[i] : anchor[i] ? [...parts[find(anchor[i])]] : [],
  })).map((r, i, all) => ({
    ...r, sections: r.part ? [...parts[r.part]].sort() : [],
    first: r.part != null && all.findIndex((x) => x.part === r.part) === i,
    top: r.part != null && (i === 0 || all[i - 1].part !== r.part),
    end: r.part != null && (i === all.length - 1 || all[i + 1].part !== r.part),
  }));
}

const P = {
  check: <path d="M3 8.5l3 3 7-7" stroke="currentColor" strokeWidth="1.8" fill="none" strokeLinecap="round" strokeLinejoin="round"/>,
  dash: <path d="M4 8h8" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"/>,
  undo: <g stroke="currentColor" strokeWidth="1.5" fill="none" strokeLinecap="round" strokeLinejoin="round"><path d="M3.5 6.5H10a3.5 3.5 0 1 1 0 7H6"/><path d="M5.5 4L3 6.5 5.5 9"/></g>,
  close: <path d="M4 4l8 8M12 4l-8 8" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"/>,
};

// The toast after a mode switch cleared picks (DS Toast pill, as in Feedback Study): Undo switches back and restores them.
function ClearedToast({ toast, onUndo, onClose }) {
  const [hold, setHold] = useState(false);
  useEffect(() => {
    if (hold) return undefined;
    const t = setTimeout(onClose, 6000);
    return () => clearTimeout(t);
  }, [toast, hold]);
  return (
    <div className="wp-toast-at">
      <div className="wp-toast" role="status" onPointerEnter={() => setHold(true)} onPointerLeave={() => setHold(false)}>
        <span>Picks cleared — {toast.to === "w" ? "ignoring" : "showing all"} whitespace splits this change into different parts.</span>
        <button className="wp-toast-b" onClick={onUndo}><Ic n="undo" s={12}/>Undo</button>
        <button className="wp-toast-x" aria-label="Dismiss" onClick={onClose}><Ic n="close" s={10}/></button>
      </div>
    </div>
  );
}
const Ic = ({ n, s = 10 }) => <svg width={s} height={s} viewBox="0 0 16 16" aria-hidden="true">{P[n]}</svg>;

function Check({ state, onToggle }) {
  const label = state === true ? "Unpick these lines" : "Pick these lines";
  return (
    <button className={"gck" + (state === true ? " on" : state === null ? " mixed" : "")} role="checkbox"
      aria-checked={state === null ? "mixed" : state} aria-label={label} title={label}
      onClick={(e) => { e.stopPropagation(); onToggle(); }}>
      {state === true && <Ic n="check"/>}{state === null && <Ic n="dash"/>}
    </button>
  );
}

const stateOf = (picks, sections) => {
  const n = sections.filter((s) => picks.has(s)).length;
  return n === 0 ? false : n === sections.length ? true : null;
};

function Hunk({ rows, picks, setPicks, half }) {
  const [hover, setHover] = useState(null);
  const toggle = (sections) => setPicks((p) => {
    const next = new Set(p), on = stateOf(p, sections) !== true;
    sections.forEach((s) => (on ? next.add(s) : next.delete(s)));
    return next;
  });
  return (
    <div className="isd-dbody wp-body" onMouseLeave={() => setHover(null)}>
      <div className="isd-dcontent is-wide">
        {rows.map((r, i) => {
          const st = r.part ? stateOf(picks, r.sections) : false;
          // half-picked, "per line": a row lights when every section it holds is picked
          const mine = r.own.length > 0 && r.own.every((s) => picks.has(s));
          const pick = st === true ? "on" : st === null ? (half === "lines" ? (mine ? "on" : "part") : half) : "";
          const cls = "isd-line cs-line wp-line k" + r.k + (pick ? " wp-pick-" + pick : "")
            + (r.part && hover === r.part ? " hg-hover" : "") + (r.top ? " hg-first" : "") + (r.end ? " hg-last" : "")
            + (r.orphan ? " wp-orphan" : "");
          return (
            <div key={i} className={cls} onMouseEnter={() => setHover(r.part)}>
              <span className="cs-gut hg-gut">
                <span className={"hg-strip" + (r.part ? " is-part" : "")}><i className="hg-thin"/><i className="hg-wide"/></span>
                <span className="hg-box">{r.first && <Check state={st} onToggle={() => toggle(r.sections)}/>}</span>
              </span>
              <span className="isd-nums"><span className="l">{r.o ?? ""}</span><span className="r">{r.n ?? ""}</span></span>
              <span className="isd-txt">
                {r.s.map(([t, k], j) => (k === "eq" ? <React.Fragment key={j}>{t}</React.Fragment> : <span key={j} className={"wm " + k}>{t}</span>))}
              </span>
            </div>
          );
        })}
      </div>
    </div>
  );
}

const seg = (value, set, options) => (
  <div className="isd-seg" role="radiogroup">
    {options.map(([k, t]) => <button key={String(k)} className={value === k ? "on" : ""} aria-pressed={value === k} onClick={() => set(k)}>{t}</button>)}
  </div>
);

const RANGE = { A: "old 144–170 → new 144–146", B: "old 174–189 → new 150–151", C: "old 194 → new 156" };

function App() {
  const [mode, setMode] = useState("w");
  const [picks, setPicks] = useState(() => new Set());
  const [toast, setToast] = useState(null);
  const [orphan, setOrphan] = useState("above");
  const [nums, setNums] = useState("jj");
  const [dim, setDim] = useState(60);
  const [theme, setTheme] = useState(document.documentElement.dataset.theme || "dark");
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  // Ralph's choice: 60 % in Paper, 45 % in Night
  useEffect(() => { setDim(theme === "light" ? 60 : 45); }, [theme]);
  const rows = useMemo(() => partition(window.WP_ROWS[mode === "w" ? "ignoring" : "exact"], mode === "w" ? orphan : "none"), [mode, orphan]);

  return (
    <div className={"cs-win wp-win" + (nums === "jj" ? " wp-num-jj" : "")} style={{ "--hg-w": "8px", "--wp-dim": dim + "%" }}>
      <header className="cs-head">
        <b>Whitespace Picks Study</b> (Story 10.55) — your case from the TWMS-Controller change <code>qrxplumm</code>,
        the first hunk of <code>parse_test.go</code>. The rows are jj's own: <code>jj diff --color-words</code> and
        <code>jj diff -w --color-words</code>. A commit always takes exact sections — here <b>A</b>, <b>B</b> and <b>C</b> —
        and switching the whitespace mode clears your picks, so each view only ever shows picks made in its own parts.
        <div className="hg-tweaks">
          <span>Rows <code>-w</code> shows as changed on unchanged lines {seg(orphan, setOrphan, [["none", "No part (today)"], ["above", "Part above"]])}</span>
          <span>Context numbers {seg(nums, setNums, [["grey", "Grey (today)"], ["jj", "Dim hue (jj)"]])}
            {nums === "jj" && seg(dim, setDim, [[45, "45 %"], [60, "60 %"], [75, "75 %"]])}</span>
          <span>Theme {seg(theme, setTheme, [["light", "Paper"], ["dark", "Night"]])}</span>
        </div>
      </header>
      <section>
        <h2>1 · Try it</h2>
        <p className="cs-note">Pick in either view, then switch: the picks are cleared and the new view starts empty. Under
          <code> -w</code> one checkbox takes A and B together (one line pairs across them); old 171–173 and 190 are the rows jj
          shows as removed although the exact diff keeps them (marked with a dotted edge) — they sit under the checkbox above them.</p>
        <div className="force-code"><div className="isd-diff cs-code wp-diff">
          <div className="isd-dbar">
            <span className="isd-dpath"><span className="isd-dname">parse_test.go</span><span className="isd-ddir">rule-engine/engine/automation/</span></span>
            {seg(mode, (m) => {
              if (m === mode) return;
              setToast(picks.size ? { to: m, from: mode, picks } : null);
              setMode(m); setPicks(new Set());
            }, [["exact", "Show all whitespace"], ["w", "Ignore all whitespace"]])}
            <button className="wp-reset" onClick={() => setPicks(new Set())}>Clear picks</button>
          </div>
          <Hunk rows={rows} picks={picks} setPicks={setPicks} half="on"/>
        </div></div>
        <div className="wp-takes">
          A commit takes:
          {NAMES.map((s) => (
            <span key={s} className={"wp-sec" + (picks.has(s) ? " on" : "")}><b>{s}</b> {RANGE[s]} {picks.has(s) ? "✓" : "—"}</span>
          ))}
        </div>
      </section>
      <section>
        <h2>Open points (my proposals)</h2>
        <p className="cs-note">
          1. Switching the whitespace mode clears the picks of the file (the app: of the change, as the mode is the
          inspector's). No half-picked look is needed: within one view a part is always picked whole or not at all.
          When something was picked, a toast says so and why; <b>Undo</b> switches back and restores the picks. It
          leaves after 6 s and stays while the pointer is on it.<br/>
          2. <b>Part above</b>: rows <code>-w</code> shows as changed on unchanged lines sit under the checkbox above them,
          so the pick line runs through without a gap. (Tying above and below is dropped: it would tie old 190 to C, a
          part it has nothing to do with.)<br/>
          3. Context numbers in their side's hue, as jj prints them: <b>60 %</b> in Paper, <b>45 %</b> in Night.<br/>
          4. Side by side follows the same rules (not shown).
        </p>
      </section>
      {toast && <ClearedToast toast={toast} onClose={() => setToast(null)}
        onUndo={() => { setMode(toast.from); setPicks(toast.picks); setToast(null); }}/>}
    </div>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App/>);
})();
