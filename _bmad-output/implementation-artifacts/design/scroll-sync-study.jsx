/* SCROLL SYNC STUDY — where the side-by-side "Scroll sides together" toggle sits (2026-12-05, Story 14.35).
   Three places, each live: A in the diff options menu, B as a button in the diff header, C only in
   Settings › General › Diffs. Every panel scrolls for real; with the toggle on, one side drags the other. */
const { useState, useRef, useEffect } = React;

const I = {
  unified: "M3 4h10M3 8h10M3 12h10",
  side: "M2.5 3.5h11v9h-11zM8 3.5v9",
  tune: "M3 5h6M11 5h2M3 11h2M7 11h6M9 3.5v3M5 9.5v3",
  chevronDown: "M4.5 6.5 8 10l3.5-3.5",
  check: "M3.5 8.5 6.5 11.5 12.5 4.5",
  sync: "M2.5 6h11M10.5 3l3 3-3 3M13.5 10h-11M5.5 7l-3 3 3 3",
};
const Ico = ({ d, s = 16 }) => (
  <svg width={s} height={s} viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.4"
       strokeLinecap="round" strokeLinejoin="round"><path d={I[d]} /></svg>
);

// [kind, old number, old text, new number, new text]; c context, ch changed, a added
const ROWS = [
  ["c", 41, "  @override", 41, "  @override"],
  ["c", 42, "  Widget build(BuildContext context) {", 42, "  Widget build(BuildContext context) {"],
  ["ch", 43, "    final label = Text(title);", 43, "    final label = Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2));"],
  ["c", 44, "    return Padding(", 44, "    return Padding("],
  ["ch", 45, "      padding: const EdgeInsets.all(8),", 45, "      padding: const EdgeInsetsDirectional.only(start: 12, end: 8, top: 6, bottom: 6),"],
  ["a", null, "", 46, "      child: Semantics(label: title, button: onTap != null, child: GestureDetector(onTap: onTap, child: label)),"],
  ["ch", 46, "      child: label,", null, ""],
  ["c", 47, "    );", 47, "    );"],
  ["c", 48, "  }", 48, "  }"],
];
// together, both sides share the widest line's width, so the shorter side can follow all the way
const WIDEST = `calc(${Math.max(...ROWS.flatMap((r) => [r[2].length, r[4].length]))}ch + 18px)`;
const cls = (k, side) => k === "c" ? "" : k === "a" ? (side === 0 ? "kb" : "ka")
  : k === "ch" ? (side === 0 ? "kr" : "ka") : "";
const cellCls = (r, side) => {
  const text = side === 0 ? r[2] : r[4];
  const num = side === 0 ? r[1] : r[3];
  if (num == null) return "kb";
  return text === "" && r[0] !== "c" ? "kb" : cls(r[0], side);
};

/* Each side keeps its numbers pinned and scrolls its own text; together copies scrollLeft across. */
function Sides({ together }) {
  const refs = [useRef(null), useRef(null)];
  const [pos, setPos] = useState([0, 0]);
  const onScroll = (i) => () => {
    const me = refs[i].current, other = refs[1 - i].current;
    // the echo event from the other side finds both equal and stops there
    if (together && other.scrollLeft !== me.scrollLeft) other.scrollLeft = me.scrollLeft;
    setPos([refs[0].current.scrollLeft, refs[1].current.scrollLeft].map(Math.round));
  };
  useEffect(() => { // turning together on brings the old side to where the new side is
    if (together) { refs[0].current.scrollLeft = refs[1].current.scrollLeft; }
  }, [together]);
  return (
    <>
      <div className="isd-dbody sss-sides">
        {[0, 1].map((side) => (
          <div className="sss-col" key={side}>
            <div className="sss-nums">
              {ROWS.map((r, j) => <div key={j} className={cellCls(r, side)}>{(side === 0 ? r[1] : r[3]) ?? " "}</div>)}
            </div>
            <div className="sss-scroll" ref={refs[side]} onScroll={onScroll(side)}>
              <div className="sss-text" style={together ? { width: WIDEST } : null}>
                {ROWS.map((r, j) => {
                  const num = side === 0 ? r[1] : r[3];
                  return <div key={j} className={cellCls(r, side)}>{num == null ? " " : (side === 0 ? r[2] : r[4]) || " "}</div>;
                })}
              </div>
            </div>
          </div>
        ))}
      </div>
      <div className="sss-state">scrollLeft  old {pos[0]} px · new {pos[1]} px · {together ? "together" : "apart"}</div>
    </>
  );
}

function Bar({ layout, setLayout, extra, optOn, onOpt }) {
  return (
    <div className="isd-dbar">
      <button className="isd-dpath"><span className="isd-dname">header_tile.dart</span><span className="isd-ddir">lib/widgets</span></button>
      <div className="isd-seg">
        <button className={layout === "unified" ? "on" : ""} onClick={() => setLayout("unified")} title="Unified"><Ico d="unified" /></button>
        <button className={layout === "side" ? "on" : ""} onClick={() => setLayout("side")} title="Side by side"><Ico d="side" /></button>
      </div>
      {extra}
      <button className="isd-viewed"><span className="isd-vbox" />Viewed</button>
      <button className={"isd-optbtn" + (optOn ? " on" : "")} onClick={onOpt} title="Diff options"><Ico d="tune" /><Ico d="chevronDown" s={12} /></button>
    </div>
  );
}

function Unified() {
  return (
    <div className="isd-dbody sss-sides"><div className="sss-col"><div className="sss-scroll"><div className="sss-text">
      {ROWS.flatMap((r, j) => r[0] === "c" ? [<div key={j}>{r[2]}</div>]
        : [r[1] != null && <div key={j + "o"} className="kr">{r[2]}</div>, r[3] != null && <div key={j + "n"} className="ka">{r[4]}</div>])}
    </div></div></div></div>
  );
}

function MenuRow({ on, label, hint, isNew, onClick }) {
  return (
    <button className={"isd-menu-row" + (isNew ? " is-new" : "")} onClick={onClick}>
      <span className="sss-ck">{on && <Ico d="check" s={12} />}</span>
      <span className="isd-menu-l">{label}</span>
      {hint && <span className="isd-menu-h">{hint}</span>}
    </button>
  );
}

function PanelA() {
  const [layout, setLayout] = useState("side");
  const [together, setTogether] = useState(true);
  const [open, setOpen] = useState(true);
  return (
    <section className="sss-panel">
      <h2>A · In the diff options menu</h2>
      <p className="sss-note">Next to Whitespace and Context lines, under a head <b>Side by side</b> that shows only in that layout. Quiet: the header stays as it is; one click more to reach it.</p>
      <div className="isd-diff is-pinned">
        <Bar layout={layout} setLayout={setLayout} optOn={open} onOpt={() => setOpen(!open)} />
        {layout === "side" ? <Sides together={together} /> : <Unified />}
      </div>
      {open && (
        <div className="sss-menu">
          <div className="sss-menu-head">Whitespace</div>
          <MenuRow on label="Show all" hint="jj diff" />
          <MenuRow label="Ignore amount" hint="-b" />
          <MenuRow label="Ignore all" hint="-w" />
          <div className="isd-menu-sep" />
          <div className="sss-menu-head">Context lines</div>
          <MenuRow on label="3" hint="jj's default" />
          {layout === "side" && <>
            <div className="isd-menu-sep" />
            <div className="sss-menu-head">Side by side</div>
            <MenuRow on={together} isNew label="Scroll sides together" onClick={() => setTogether(!together)} />
          </>}
        </div>
      )}
    </section>
  );
}

function PanelB() {
  const [layout, setLayout] = useState("side");
  const [together, setTogether] = useState(true);
  const sync = layout === "side" && (
    <button className={"sss-sync" + (together ? " on" : "")} onClick={() => setTogether(!together)}
            title={together ? "Scroll sides together: on" : "Scroll sides together: off"}><Ico d="sync" /></button>
  );
  return (
    <section className="sss-panel">
      <h2>B · A button in the diff header</h2>
      <p className="sss-note">Beside the layout switch, only in side by side; lit while on. One click and always in sight, but one more icon in a full header, and its meaning needs the tooltip.</p>
      <div className="isd-diff is-pinned">
        <Bar layout={layout} setLayout={setLayout} extra={sync} />
        {layout === "side" ? <Sides together={together} /> : <Unified />}
      </div>
    </section>
  );
}

function PanelC() {
  const [layout, setLayout] = useState("side");
  const [together, setTogether] = useState(true);
  return (
    <section className="sss-panel">
      <h2>C · Only in Settings</h2>
      <p className="sss-note">The diff stays as it is; the switch sits in <b>Settings › General › Diffs</b> under Layout. Nothing new in the inspector, but a trip to Settings each time the need changes.</p>
      <div className="isd-diff is-pinned">
        <Bar layout={layout} setLayout={setLayout} />
        {layout === "side" ? <Sides together={together} /> : <Unified />}
      </div>
      <div className="sss-settings">
        <h3>Diffs</h3>
        <div className="sss-srow">Layout
          <div className="isd-seg">
            <button className={layout === "unified" ? "on" : ""} onClick={() => setLayout("unified")}><Ico d="unified" /></button>
            <button className={layout === "side" ? "on" : ""} onClick={() => setLayout("side")}><Ico d="side" /></button>
          </div>
        </div>
        <div className="sss-srow is-new" onClick={() => setTogether(!together)} style={{ cursor: "default" }}>
          <span>Scroll sides together<small>Side by side: one horizontal scroll moves both sides</small></span>
          <span className={"sss-switch" + (together ? " on" : "")} />
        </div>
      </div>
    </section>
  );
}

function App() {
  const [theme, setTheme] = useState(document.documentElement.dataset.theme || "dark");
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  return (
    <div className="sss-win">
      <p className="sss-head">
        <b>Scroll Sync Study</b> — Story 14.35: where does the side-by-side toggle sit? Scroll either side of a diff
        sideways; with the toggle on, the other side follows. The setting is remembered like Layout, so A and B
        also get a row in Settings › General › Diffs (as C shows); C has no control in the diff at all.
        <span className="isd-seg">
          <button className={theme === "light" ? "on" : ""} onClick={() => setTheme("light")}>Paper</button>
          <button className={theme === "dark" ? "on" : ""} onClick={() => setTheme("dark")}>Night</button>
        </span>
      </p>
      <div className="sss-row"><PanelA /><PanelB /><PanelC /></div>
    </div>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App />);
