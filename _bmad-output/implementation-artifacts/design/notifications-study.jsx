/* NOTIFICATIONS STUDY — when a toast goes by itself, and a bell that keeps what it said (2026-12-06, Ralph's idea
   after Story 14.50). One live window, four rules to compare: Today · A · B · C. Ralph chose A with the bell bottom
   left the same day (sync #43); the page opens with it.
   URL: ?mode=today|a|b|c · ?bell=rail|corner · ?open (the list pinned) · ?post=commit,refuse,warn,fail · ?theme=light */
const { useState, useEffect, useRef } = React;
const Q = new URLSearchParams(location.search);

// DS icons (Icon.jsx); the bell is new, on the same 16 px grid with the 1.5 stroke
const I = {
  bookmark: "M4.6 2.2h6.8c.47 0 .85.38.85.85v10.4c0 .35-.4.55-.68.34L8 11.1l-3.57 2.69a.43.43 0 0 1-.68-.34V3.05c0-.47.38-.85.85-.85z",
  tag: "M2.5 3.2v4.3c0 .3.1.6.35.8l5.6 5.6c.45.45 1.15.45 1.6 0l3.75-3.75c.45-.45.45-1.15 0-1.6l-5.6-5.6A1.1 1.1 0 0 0 7.4 2.5H3.2a.7.7 0 0 0-.7.7zM5.4 4.35a1.05 1.05 0 1 0 0 2.1 1.05 1.05 0 0 0 0-2.1z",
  undo: "M6 3.5L3 6.5l3 3M3 6.5h7a3.5 3.5 0 0 1 0 7H6",
  bell: "M3.25 11.5c.9-.9 1.5-1.9 1.5-3.6V6.75a3.25 3.25 0 0 1 6.5 0V7.9c0 1.7.6 2.7 1.5 3.6zM6.75 13.75h2.5M8 3.5V2.25",
  conflict: "M8 1.75L1.75 13.5h12.5zM8 6.05v2.25M8 10.9v.01",
  alert: "M8 2.25a5.75 5.75 0 1 0 0 11.5 5.75 5.75 0 0 0 0-11.5zM8 5.5v2.25M8 10.35v.01",
  check: "M3 8.5l3 3 7-7",
  close: "M3.5 3.5l9 9M12.5 3.5l-9 9",
};
const Ico = ({ d, s = 16 }) => (
  <svg width={s} height={s} viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.5"
       strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d={I[d]} /></svg>
);
const Id = ({ c }) => <code className="ns-id"><b>{c.slice(0, 2)}</b>{c.slice(2)}</code>;

/* What the app reports. `needs`: jj warned or something failed. Today exactly these stay until ×. */
const KINDS = {
  commit: { tone: "success", op: true, lines: [<>Committed <Id c="qkynoyuu" /> · “fix the peek position”</>] },
  fetched: { tone: "success", lines: ["Fetched from origin · 2 bookmarks changed"] },
  undid: { tone: "success", lines: ["Undid the last operation"] },
  refuse: {
    tone: "warn", lines: [
      "Commit 3f9c1e07ab52 is immutable",
      <>Hint: Could not modify commit: <Id c="vruxwmqv" /> 3f9c1e07 main | release 1.4</>,
      "Hint: Immutable commits are used to protect shared history.",
      "Hint: For more information, see:",
      "      - https://docs.jj-vcs.dev/latest/config/#set-of-immutable-commits",
      "      - `jj help -k config`, \"Set of immutable commits\"",
      "Hint: This operation would rewrite 3 immutable commits.",
    ],
  },
  warn: { tone: "warn", needs: true, lines: ["Pushed 3 bookmarks to origin · Skipped signing 6 immutable commits"] },
  fail: { tone: "error", needs: true, retry: true, lines: ["Fetch failed — origin is unreachable"] },
};
const BUTTONS = [["commit", "Commit"], ["refuse", "Edit an immutable commit"], ["warn", "Push with a jj warning"], ["fail", "Fetch without network"]];

const MODES = {
  today: { l: "Today", bell: false, note: "Successes and refusals go after 6.5 s; jj's warnings and failures stay until you close them. Nothing on the toast tells the two apart, and a toast that went is gone." },
  a: { l: "A · Bell keeps everything", bell: true, note: "One rule: every toast goes by itself, and every toast is in the bell afterwards. Long ones stay longer. You never have to close one; the × only sends it away sooner. The badge counts warnings and failures you have not seen." },
  b: { l: "B · Bell keeps problems", bell: true, note: "Every toast goes by itself, as in A. The bell keeps only refusals, warnings and failures; what worked is in the Undo Timeline. A shorter list, but you have to know which message went where." },
  c: { l: "C · No bell, a visible timer", bell: false, note: "Today's two rules, made visible: the ring around × runs down on a toast that goes by itself; a toast without a ring waits for you. Nothing new on the left, but a toast that went is still gone." },
};
const MAX = 3;
const oneRule = (m) => m === "a" || m === "b";
const keeps = (m, n) => m === "a" || (m === "b" && n.tone !== "success");
const stays = (m, n) => !oneRule(m) && !!n.needs;
// 6.5 s is --dur-toast-hold; with one rule each further line adds 1.5 s, at most 15 s
const holdOf = (m, n) => oneRule(m) ? Math.min(15000, 6500 + (n.lines.length - 1) * 1500) : 6500;

let nextId = 1;
const make = (kind, extra) => ({ id: nextId++, kind, ...KINDS[kind], when: "now", seen: false, ...extra });
const seed = () => [
  make("fail", { when: "4 min ago" }),
  make("commit", { when: "12 min ago", seen: true, op: false }),
  make("fetched", { when: "26 min ago", seen: true }),
  make("refuse", { when: "1 h ago", seen: true }),
];

function Lines({ lines }) {
  return lines.map((l, i) => <span className="ns-line" key={i}>{l}</span>);
}

function Toast({ n, mode, closing, canUndo, onGone, onClose, onUndo, onRetry }) {
  const goes = !stays(mode, n);
  const multi = n.lines.length > 1;
  return (
    <div role={n.tone === "error" ? "alert" : "status"}
         className={"fs-t is-tinted ns-toast is-" + n.tone + (multi ? " is-multi" : "") + (closing ? " is-closing" : "")}>
      {n.tone !== "success" && <span className="fs-t-ic"><Ico d={n.tone === "warn" ? "conflict" : "alert"} s={14} /></span>}
      <span className="fs-t-t"><Lines lines={n.lines} /></span>
      {canUndo && <button className="fs-toast-b" onClick={onUndo}>Undo</button>}
      {n.retry && !n.fixed && <button className="fs-toast-b" onClick={onRetry}>Retry</button>}
      <button className="fs-t-x ns-x" onClick={onClose} aria-label="Dismiss">
        {/* the ring is the timer too: hovering the toast pauses it */}
        {goes && (
          <svg className={"ns-ring" + (mode === "c" ? " is-shown" : "")} viewBox="0 0 26 26" aria-hidden="true">
            <circle cx="13" cy="13" r="11.5" pathLength="1" style={{ animationDuration: holdOf(mode, n) + "ms" }} onAnimationEnd={onGone} />
          </svg>
        )}
        <Ico d="close" s={10} />
      </button>
    </div>
  );
}

function Row({ n, canUndo, onUndo, onRetry }) {
  const [all, setAll] = useState(false);
  const long = n.lines.length > 2;
  return (
    <li className={"ns-row is-" + n.tone + (n.seen ? "" : " is-new")}>
      <span className="ns-row-ic"><Ico d={n.tone === "success" ? "check" : n.tone === "warn" ? "conflict" : "alert"} s={14} /></span>
      <div className="ns-row-b">
        <div className="ns-row-t"><Lines lines={long && !all ? n.lines.slice(0, 2) : n.lines} /></div>
        <div className="ns-row-f">
          <span>{n.when}{n.fixed ? " · worked on retry" : ""}</span>
          {long && <button onClick={() => setAll(!all)}>{all ? "Show less" : "Show more"}</button>}
          {canUndo && <button onClick={onUndo}>Undo</button>}
          {n.retry && !n.fixed && <button onClick={onRetry}>Retry</button>}
        </div>
      </div>
    </li>
  );
}

function BellButton({ count, tone, on, ...rest }) {
  return (
    <button className={"fl-rail-btn" + (on ? " on" : "")} aria-pressed={!!on}
            aria-label={"Notifications" + (count ? `, ${count} unseen` : "")} {...rest}>
      <Ico d="bell" s={19} />
      {count > 0 && <span className={"ns-badge is-" + tone} key={count}>{count}</span>}
    </button>
  );
}

const CARDS = [
  [330, 96, "@", "qkynoyuu", "fix the peek position"], [330, 186, "", "ovknlmro", "peek: follow the pointer"],
  [610, 232, "", "zwtmrsxk", "graph: keep the day labels"], [330, 300, "", "lqpyvnzo", "toast: one slot"],
  [330, 400, "main", "vruxwmqv", "release 1.4"],
];

function Stage({ mode, bellAt }) {
  const [notes, setNotes] = useState(seed);
  const [toasts, setToasts] = useState([]); // [{ id, closing }], oldest first
  const [open, setOpen] = useState(Q.has("open"));
  const [peek, setPeek] = useState(false);
  const peekT = useRef(null);
  const listed = notes.filter((n) => keeps(mode, n));
  const hasBell = MODES[mode].bell;
  const current = notes.find((n) => n.op && !n.undone);
  const canUndo = (n) => n === current && notes[0].kind !== "undid";
  // a message counts once its toast is gone: the badge takes over from the toast
  const unseen = listed.filter((n) => n.needs && !n.seen && !n.fixed && !toasts.some((t) => t.id === n.id));
  const tone = unseen.some((n) => n.tone === "error") ? "error" : "warn";

  const patch = (id, p) => setNotes((ns) => ns.map((n) => n.id === id ? { ...n, ...p } : n));
  const drop = (id) => {
    setToasts((ts) => ts.map((t) => t.id === id ? { ...t, closing: true } : t));
    setTimeout(() => setToasts((ts) => ts.filter((t) => t.id !== id)), 180);
  };
  const post = (kind) => {
    const n = make(kind, { needs: KINDS[kind].needs, seen: open && hasBell });
    setNotes((ns) => [n, ...ns.map((o) => o.when === "now" ? { ...o, when: "just now" } : o)]);
    setToasts((ts) => {
      // one rule: the newest three, each with its own time; today: what stays piles up, the rest shares one slot
      const rest = oneRule(mode) ? ts : ts.filter((t) => t.stays);
      const next = [...rest, { id: n.id, stays: stays(mode, n) }];
      return next.slice(-MAX);
    });
  };
  const undo = (n) => { patch(n.id, { undone: true, seen: true }); drop(n.id); post("undid"); };
  const retry = (n) => { patch(n.id, { fixed: true, seen: true }); drop(n.id); post("fetched"); };
  const see = () => setNotes((ns) => ns.map((n) => ({ ...n, seen: true })));

  useEffect(() => { (Q.get("post") || "").split(",").filter((k) => KINDS[k]).forEach(post); }, []);

  const hover = (on) => { clearTimeout(peekT.current); peekT.current = setTimeout(() => setPeek(on), on ? 90 : 200); };
  const toggle = () => { clearTimeout(peekT.current); setPeek(false); if (open) see(); setOpen(!open); };
  const rows = (list) => list.map((n) => <Row key={n.id} n={n} canUndo={canUndo(n)} onUndo={() => undo(n)} onRetry={() => retry(n)} />);
  const bell = <BellButton count={open ? 0 : unseen.length} tone={tone} on={open} onClick={toggle} onMouseEnter={() => !open && hover(true)} onMouseLeave={() => hover(false)} />;
  const corner = bellAt === "corner";

  return (
    <>
      <div className="ns-fire" role="group" aria-label="Send a message">
        <span>Try it:</span>
        {BUTTONS.map(([k, l]) => <button key={k} onClick={() => post(k)}>{l}</button>)}
      </div>
      <div className="ns-stage">
        <div className="ns-lights"><i /><i /><i /></div>
        <div className="ns-proj fl-glass">zanshin</div>
        <div className={"ns-graph" + (hasBell && open ? " is-aside" : "")}>
          <svg className="ns-edges" aria-hidden="true"><path d="M450 130v270M730 266v60q0 24-24 24H474q-24 0-24 24" /></svg>
          {CARDS.map(([x, y, ref, id, s]) => (
            <div className={"ns-card" + (ref === "@" ? " is-at" : "")} style={{ left: x, top: y }} key={id}>
              <span><Id c={id} />{ref && <em>{ref}</em>}</span><b>{s}</b>
            </div>
          ))}
        </div>

        <nav className="fl-rail fl-glass" aria-label="Panels">
          {[["bookmark", "Bookmarks"], ["tag", "Tags"], ["undo", "Undo Timeline"]].map(([d, l]) => (
            <button className="fl-rail-btn" aria-label={l} title={l} key={d}><Ico d={d} s={19} /></button>
          ))}
          {hasBell && !corner && bell}
        </nav>
        {hasBell && corner && <div className="fl-rail fl-glass ns-corner">{bell}</div>}

        {hasBell && peek && !open && (
          <div className={"fl-callout ns-callout" + (corner ? " is-corner" : "")} onMouseEnter={() => hover(true)} onMouseLeave={() => hover(false)}>
            <div className="fl-co-hd"><Ico d="bell" s={14} /><span>Notifications</span><span className="fl-co-n">{listed.length}</span></div>
            <ul className="ns-list">{rows(listed.slice(0, 3))}</ul>
            {listed.length > 3 && <div className="fl-co-more">+{listed.length - 3} more</div>}
          </div>
        )}
        {hasBell && open && (
          <section className="fl-panel fl-glass" aria-label="Notifications">
            <header className="ns-phd"><Ico d="bell" s={16} /><h3>Notifications</h3>
              {listed.length > 0 && <button className="ns-clear" onClick={() => setNotes((ns) => ns.filter((n) => !keeps(mode, n)))}>Clear</button>}
              <button className="fs-t-x" onClick={toggle} aria-label="Close panel"><Ico d="close" s={12} /></button>
            </header>
            {listed.length
              ? <ul className="ns-list is-full">{rows(listed)}</ul>
              : <p className="ns-empty">{mode === "a" ? "No messages yet. Everything that shows at the bottom is kept here until you quit Zanshin." : "No problems. Refusals, warnings and failures are kept here until you quit Zanshin."}</p>}
          </section>
        )}

        <div className="ns-toasts" role="region" aria-label="Messages" style={{ left: hasBell && open ? "calc(50% + 156px)" : "50%" }}>
          {toasts.map((t) => {
            const n = notes.find((x) => x.id === t.id);
            return n && (
              <Toast key={t.id} n={n} mode={mode} closing={t.closing} canUndo={canUndo(n)} onGone={() => drop(t.id)}
                     onClose={() => { patch(t.id, { seen: true }); drop(t.id); }} onUndo={() => undo(n)} onRetry={() => retry(n)} />
            );
          })}
        </div>
      </div>
    </>
  );
}

function Seg({ value, set, opts, label }) {
  return (
    <span className="isd-seg ns-seg" role="radiogroup" aria-label={label}>
      {opts.map(([v, l]) => <button key={v} role="radio" aria-checked={value === v} className={value === v ? "on" : ""} onClick={() => set(v)}>{l}</button>)}
    </span>
  );
}

const TABLE = [
  ["Done, e.g. Committed", "goes, 6.5 s", "goes · in the bell", "goes · Undo Timeline only", "goes, ring"],
  ["Refused, e.g. immutable", "goes, 6.5 s", "goes, longer · in the bell", "goes, longer · in the bell", "goes, ring"],
  ["Done with jj's warning", "stays until ×", "goes · bell + badge", "goes · bell + badge", "stays, no ring"],
  ["Failed, e.g. Fetch", "stays until ×", "goes · bell + badge, Retry there", "goes · bell + badge, Retry there", "stays, no ring"],
];

function App() {
  const [theme, setTheme] = useState(Q.get("theme") === "light" ? "light" : "dark");
  const [mode, setMode] = useState(MODES[Q.get("mode")] ? Q.get("mode") : "a");
  const [bellAt, setBellAt] = useState(Q.get("bell") === "rail" ? "rail" : "corner");
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  return (
    <main className="ns-page">
      <header className="ns-head">
        <h1>Notifications Study</h1>
        <p>When does a toast go by itself, and where is it afterwards? Pick a rule, then send messages.</p>
        <Seg label="Theme" value={theme} set={setTheme} opts={[["light", "Paper"], ["dark", "Night"]]} />
      </header>
      <div className="ns-bar">
        <Seg label="Rule" value={mode} set={setMode} opts={Object.entries(MODES).map(([k, m]) => [k, m.l])} />
        {MODES[mode].bell && <Seg label="Place of the bell" value={bellAt} set={setBellAt} opts={[["rail", "Bell in the rail"], ["corner", "Bell bottom left"]]} />}
      </div>
      <p className="ns-note">{MODES[mode].note}</p>
      <Stage key={mode} mode={mode} bellAt={bellAt} />

      <section className="ns-below">
        <div>
          <h2>The bell</h2>
          <div className="ns-bells">
            {[[0, "", false, "Nothing new"], [2, "warn", false, "Unseen jj warnings"], [1, "error", false, "Unseen failure"], [0, "", true, "List pinned"]].map(([c, t, on, l]) => (
              <figure key={l}><div className="fl-glass ns-bellbox"><BellButton count={c} tone={t} on={on} tabIndex={-1} /></div><figcaption>{l}</figcaption></figure>
            ))}
          </div>
        </div>
        <div className="ns-tablebox">
          <h2>What happens to each message</h2>
          <table className="ns-table">
            <thead><tr><th scope="col">Message</th>{["today", "a", "b", "c"].map((m) => <th scope="col" key={m} className={m === mode ? "on" : ""}>{m === "today" ? "Today" : m.toUpperCase()}</th>)}</tr></thead>
            <tbody>{TABLE.map(([h, ...c]) => <tr key={h}><th scope="row">{h}</th>{c.map((x, i) => <td key={i} className={["today", "a", "b", "c"][i] === mode ? "on" : ""}>{x}</td>)}</tr>)}</tbody>
          </table>
        </div>
      </section>
    </main>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App />);
