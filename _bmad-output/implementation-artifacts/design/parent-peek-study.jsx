/* global React, ReactDOM */
// PARENT PEEK STUDY (2026-11-27): Ralph's idea, after a colleague's staging build whose line ran far down the graph.
// The parent id in the inspector reads like a link (Wikipedia's page preview): resting on it opens a peek of the parent —
// date, subject, the start of its description, how far back it is — with a row of two buttons: copy the change id,
// select the parent. The jump button beside the id goes away. A click on the id selects the parent, like a link.
(() => {
const { useState, useEffect, useRef } = React;

const P = {
  close: <path d="M3.5 3.5l9 9M12.5 3.5l-9 9" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round"/>,
  check: <path d="M3 8.5l3 3 7-7" stroke="currentColor" strokeWidth="1.8" fill="none" strokeLinecap="round" strokeLinejoin="round"/>,
  parent: <g stroke="currentColor" strokeWidth="1.5" fill="none" strokeLinecap="round" strokeLinejoin="round"><path d="M8 2.5v7M5 6.8L8 9.8l3-3"/><circle cx="8" cy="13" r="1.6"/></g>,
  copy: <g stroke="currentColor" strokeWidth="1.3" fill="none" strokeLinejoin="round"><rect x="5.5" y="5.5" width="8" height="8" rx="1.5"/><path d="M10.5 5.5v-2a1 1 0 0 0-1-1h-6a1 1 0 0 0-1 1v6a1 1 0 0 0 1 1h2"/></g>,
  down: <path d="M8 3v10M4.5 9.5L8 13l3.5-3.5" stroke="currentColor" strokeWidth="1.4" fill="none" strokeLinecap="round" strokeLinejoin="round"/>,
};
const Ic = ({ n, s = 14 }) => <svg width={s} height={s} viewBox="0 0 16 16" aria-hidden="true">{P[n]}</svg>;

// A staging build whose parent sits three days and 17 changes further down — the case that started this.
const CH = {
  stg: { id: "kxuwnoqzrtyp", pre: 1, commit: "4be19c07", author: "Mara Klein", date: "Nov 27, 10:14", rel: "today",
    subject: "chore(release): staging 1.42.0+318", description: "Bumps the build number for the staging track.\nBuilt from main, no code changes.",
    parents: ["ptv"] },
  ptv: { id: "ptvqkmrsxzwl", pre: 2, commit: "c81d04aa", author: "Ralph Stein", date: "Nov 24, 16:52", rel: "3 days earlier", between: 17,
    subject: "feat(onboarding): swipe gestures + haptic feedback",
    description: "Pages can now be swiped; each page change triggers a light haptic.\nThe dots below follow the swipe instead of jumping.\nOn iPad the gesture also works with the trackpad.",
    immutable: true, immWhy: "below trunk() · main", parents: ["fix"] },
  fix: { id: "zrlmuxwqopea", pre: 1, commit: "07ee3b91", author: "Ralph Stein", date: "Nov 24, 11:20", rel: "5 hours earlier", between: 0,
    subject: "fix(push): keep the remote list sorted", description: "", immutable: true, immWhy: "below trunk() · main", parents: ["ywnzlorx"] },
  mrg: { id: "smwqoptnkvla", pre: 1, commit: "e3a0f512", author: "Mara Klein", date: "Nov 26, 09:03", rel: "yesterday",
    subject: "Merge feature/settings-window into release", description: "", parents: ["ptv", "stg2"] },
  stg2: { id: "qnnyrbtwmeol", pre: 1, commit: "91f4c2d8", author: "Mara Klein", date: "Nov 25, 18:40", rel: "15 hours earlier", between: 2,
    subject: "feat(settings): Settings opens as a window of its own", description: "Settings and Projects are windows above the project window.", parents: ["ptv"] },
};
const short = (c) => c.id.slice(0, 8);
const Id = ({ c }) => <><b>{c.id.slice(0, c.pre)}</b>{c.id.slice(c.pre, 8)}</>;

// The peek: PeekCard's material and layout, the gesture hint replaced by an action row.
function Peek({ c, gapLine, onSelect, copied, onCopy, style, onEnter, onLeave }) {
  return (
    <div className="pp-peek" style={style} onMouseEnter={onEnter} onMouseLeave={onLeave} role="dialog" aria-label={"Parent " + c.subject}>
      <div className="pp-card">
        {c.immutable && <div className="gpeek-imm"><span className="gpeek-imm-l"><span className="isd-hatch"/>Immutable</span><span className="gpeek-imm-why">{c.immWhy}</span></div>}
        <div className="pp-subj">{c.subject}</div>
        {c.description && <div className="pp-desc">{c.description}</div>}
        <div className="gpeek-meta">
          <span className="pp-cid"><Id c={c}/></span><span className="gpeek-dim">{c.commit}</span><span>{c.author}</span><span>{c.date}</span>
        </div>
        {gapLine && c.between != null && (
          <div className="pp-gap"><Ic n="down" s={12}/>{c.rel}{c.between > 0 ? ` · ${c.between} changes between them in the graph` : " · right below"}</div>
        )}
        <div className="pp-act">
          <button className={"pp-btn" + (copied ? " is-done" : "")} onClick={onCopy}><Ic n={copied ? "check" : "copy"} s={12}/>{copied ? "Copied" : "Copy change id"}</button>
          <button className="pp-btn pp-sel" onClick={onSelect}><Ic n="parent" s={12}/>Select parent</button>
        </div>
      </div>
    </div>
  );
}

// The parent id that is not in the shown graph: no peek facts to show, a plain tooltip says why.
function Missing({ id }) {
  return <span className="isd-id plain pp-missing" title={`Parent ${id} is not in the shown graph`}>{id}</span>;
}

// The parent id as a link: rest 450 ms → peek; the peek stays while the pointer is on it; leaving closes after 150 ms.
function ParentLink({ pid, gapLine, onSelect, forced, forcedCopied }) {
  const c = CH[pid];
  const [open, setOpen] = useState(false);
  const [copied, setCopied] = useState(false);
  const t = useRef();
  if (!c) return <Missing id={pid}/>;
  const show = forced ?? open;
  const enter = () => { clearTimeout(t.current); t.current = setTimeout(() => setOpen(true), open ? 0 : 450); };
  const leave = () => { clearTimeout(t.current); t.current = setTimeout(() => setOpen(false), 150); };
  const copy = () => { navigator.clipboard?.writeText(c.id).catch(() => {}); setCopied(true); setTimeout(() => setCopied(false), 1300); };
  return (
    <span className="pp-anchor" onMouseEnter={enter} onMouseLeave={leave}>
      <button className={"isd-id pp-link" + (show ? " is-open" : "")} onClick={() => { setOpen(false); onSelect(pid); }}
        onFocus={enter} onBlur={leave} onKeyDown={(e) => { if (e.key === "Escape") setOpen(false); }}
        aria-haspopup="dialog" aria-expanded={show} aria-label={`Parent ${short(c)}, ${c.subject}. Press to select it.`}>
        <Id c={c}/>
      </button>
      {show && <Peek c={c} gapLine={gapLine} copied={forcedCopied || copied} onCopy={copy} onSelect={() => { setOpen(false); onSelect(pid); }}
        onEnter={enter} onLeave={leave}/>}
    </span>
  );
}

// The inspector's top: ids, subject, the meta line with the parent link(s).
function Head({ c, gapLine, onSelect, forced, forcedCopied, today }) {
  return (
    <div className="pp-ins isd-ins gins">
      <header className="gins-hd">
        <span className="isd-ids"><span className="isd-id"><Id c={c}/><sub>jj</sub></span><span className="isd-id"><b>{c.commit[0]}</b>{c.commit.slice(1)}<sub>git</sub></span></span>
        <span className="gins-flags"/>
        <button className="bcd-close" aria-label="Close"><Ic n="close" s={12}/></button>
      </header>
      <div className="pp-top">
        <h2 className="gins-subj">{c.subject}</h2>
        <div className="gins-meta">
          <span>{c.author}</span><span>{c.date}</span>
          <span className="isd-parents">{c.parents.length > 1 ? "parents" : "parent"}&nbsp;
            {c.parents.map((p, i) => (
              <React.Fragment key={p}>{i > 0 && <span className="pp-plus">+</span>}
                {today ? <>
                  <span className="isd-id"><Id c={CH[p]}/></span>
                  <button className="isd-jump" title={"Select parent " + short(CH[p])} aria-label="Select parent"><Ic n="parent" s={12}/></button>
                </> : <ParentLink pid={p} gapLine={gapLine} onSelect={onSelect} forced={forced === i ? true : forced != null ? false : undefined} forcedCopied={forcedCopied}/>}
              </React.Fragment>
            ))}
          </span>
        </div>
      </div>
    </div>
  );
}

// Stand-in for the graph: the cards in display order, the selection follows the inspector.
const ORDER = ["stg", "mrg", "stg2", "ptv", "fix"];
function MiniGraph({ sel, onSelect }) {
  return (
    <div className="pp-graph">
      {ORDER.map((k) => (
        <React.Fragment key={k}>
          {k === "ptv" && <div className="pp-hidden">… 14 more changes</div>}
          <button className={"pp-gcard" + (sel === k ? " is-sel" : "") + (CH[k].immutable ? " is-imm" : "")} onClick={() => onSelect(k)}>
            <span className="pp-gcard-s">{CH[k].subject}</span>
            <span className="pp-gcard-m"><Id c={CH[k]}/> · {CH[k].date}</span>
          </button>
        </React.Fragment>
      ))}
    </div>
  );
}

const FROZEN = [
  ["Today", { c: "stg", today: true }],
  ["Resting on the id (after 450 ms)", { c: "stg", forced: 0 }],
  ["Parent is immutable, short description", { c: "ptv", forced: 0 }],
  ["Copied", { c: "stg", forced: 0, copied: true }],
  ["Merge: each parent its own peek", { c: "mrg", forced: 1 }],
  ["Parent not in the shown graph", { c: "fix" }],
];

function App() {
  const [sel, setSel] = useState("stg");
  const [gapLine, setGapLine] = useState(true);
  const [theme, setTheme] = useState(document.documentElement.dataset.theme || "dark");
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  const seg = (value, set, options) => (
    <div className="isd-seg" role="radiogroup">
      {options.map(([k, t]) => <button key={String(k)} className={value === k ? "on" : ""} onClick={() => set(k)}>{t}</button>)}
    </div>
  );
  return (
    <div className="cs-win">
      <header className="cs-head">
        <b>Parent Peek Study</b> — the parent id in the inspector reads like a link. Resting on it opens a peek of the
        parent (like a link preview on Wikipedia): date and subject, the start of its description, how far back it is,
        and a row with <b>Copy change id</b> and <b>Select parent</b>. The jump button beside the id goes away. A click
        on the id selects the parent.
        <div className="hg-tweaks">
          <span>Distance line {seg(gapLine, setGapLine, [[true, "on"], [false, "off"]])}</span>
          <span>Theme {seg(theme, setTheme, [["light", "Paper"], ["dark", "Night"]])}</span>
        </div>
      </header>
      <section>
        <h2>1 · Try it</h2>
        <p className="cs-note">Rest on the parent id, move into the peek, copy or select. Selecting walks down the history,
          the next parent is again a link. The graph on the left is a stand-in, so you can see where the selection lands.</p>
        <div className="pp-live">
          <MiniGraph sel={sel} onSelect={setSel}/>
          <Head c={CH[sel]} gapLine={gapLine} onSelect={setSel}/>
        </div>
      </section>
      <section>
        <h2>2 · Every state</h2>
        <div className="pp-board">
          {FROZEN.map(([label, s]) => (
            <div key={label} className="pp-cell">
              <span className="hg-col">{label}</span>
              <Head c={CH[s.c]} gapLine={gapLine} onSelect={() => {}} forced={s.forced} forcedCopied={s.copied} today={s.today}/>
            </div>
          ))}
        </div>
      </section>
      <section>
        <h2>Open points (my proposals)</h2>
        <p className="cs-note">
          1. A click on the id selects the parent, like a link; copying moves into the peek (today a click copies). The
          right-click menu on the id keeps "Copy change id" as well, for quick copies without waiting.<br/>
          2. The distance line ("3 days earlier · 17 changes between them in the graph") answers "why does the line go so
          far down?" right away. Count = cards the graph shows between the two; switch it off above to compare.<br/>
          3. Same timing as the card peek: opens after <code>--delay-peek</code> (450 ms), stays while the pointer is on
          the id or the peek, closes 150 ms after leaving. Flips above the id when there is no room below.<br/>
          4. A parent that the revset hides gets no peek, only today's tooltip "Parent … is not in the shown graph" — the
          app has no facts about it without a query.<br/>
          5. Keyboard: Tab onto the id opens the peek after the same delay, Tab moves into its two buttons, Enter on the
          id selects, Esc closes. VoiceOver reads "Parent ptvqkmrs, feat(onboarding)…, press to select it".<br/>
          6. Description: at most two lines, then an ellipsis; the full text is one click away in the inspector.
        </p>
      </section>
    </div>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App/>);
})();
