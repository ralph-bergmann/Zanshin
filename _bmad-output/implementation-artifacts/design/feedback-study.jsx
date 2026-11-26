/* global React, ReactDOM */
// FEEDBACK STUDY (2026-11-26): the design round for Ralph's feedback list of 2026-11-26, before Stories 10.51, 10.53,
// 11.31 and 11.32 — a tag circle on the card, conflicts in the file list, Discard in the composer, dialogs without blur
// (names in a popover at the card, Push in a window of its own) and the tooltip timing. Everything is a proposal.
(() => {
const { useState, useEffect, useRef, createContext, useContext } = React;

// ------------------------------------------------------------ icons (paths from refs-study.jsx and extras-study.jsx)
const QA = { stroke: "currentColor", strokeWidth: 1.4, fill: "none", strokeLinecap: "round", strokeLinejoin: "round" };
const P = {
  tag: <g {...QA}><path d="M2.5 3.2v4.3c0 .3.1.6.35.8l5.6 5.6c.45.45 1.15.45 1.6 0l3.75-3.75c.45-.45.45-1.15 0-1.6l-5.6-5.6A1.1 1.1 0 0 0 7.4 2.5H3.2a.7.7 0 0 0-.7.7z"/><circle cx="5.4" cy="5.4" r="1.05"/></g>,
  conflict: <g {...QA}><path d="M8 1.5L1.5 13.5h13L8 1.5z"/><path d="M8 6v3.5M8 11v0.4"/></g>,
  folder: <path d="M2.5 4.5h4l1.5 1.5h5.5v6.5h-11V4.5z" stroke="currentColor" strokeWidth="1.3" fill="none" strokeLinejoin="round"/>,
  folderOpen: <g stroke="currentColor" strokeWidth="1.3" fill="none" strokeLinejoin="round"><path d="M2.5 12.5v-8h4l1.5 1.5h4.5v1.5"/><path d="M2.5 12.5l1.8-5h10l-1.8 5z"/></g>,
  check: <path d="M3 8.5l3 3 7-7" stroke="currentColor" strokeWidth="1.8" fill="none" strokeLinecap="round" strokeLinejoin="round"/>,
  dash: <path d="M4 8h8" stroke="currentColor" strokeWidth="2" strokeLinecap="round"/>,
  chev: <path d="M4.5 6.5l3.5 3.5 3.5-3.5" stroke="currentColor" strokeWidth="1.5" fill="none" strokeLinecap="round" strokeLinejoin="round"/>,
  plus: <path d="M8 3v10M3 8h10" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round"/>,
  search: <g stroke="currentColor" strokeWidth="1.5" fill="none" strokeLinecap="round"><circle cx="7" cy="7" r="4"/><path d="M10 10l3.5 3.5"/></g>,
  fetch: <g {...QA}><path d="M8 2.5v8M4.5 7L8 10.5 11.5 7"/><path d="M3 13.5h10"/></g>,
  push: <g {...QA}><path d="M8 13.5v-8M4.5 9L8 5.5 11.5 9"/><path d="M3 2.5h10"/></g>,
  undo: <g {...QA}><path d="M3.5 6.5H10a3.5 3.5 0 1 1 0 7H6"/><path d="M5.5 4L3 6.5 5.5 9"/></g>,
  reload: <g {...QA}><path d="M13 3.5v3h-3"/><path d="M12.6 6.5A5 5 0 1 0 13 9"/></g>,
  close: <path d="M4.5 4.5l7 7M11.5 4.5l-7 7" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round"/>,
  alert: <g {...QA}><circle cx="8" cy="8" r="6"/><path d="M8 5v3.5M8 10.8v.4"/></g>,
};
const Ic = ({ n, s = 14, c }) => <svg className={c} width={s} height={s} viewBox="0 0 16 16" aria-hidden="true" style={{ flexShrink: 0 }}>{P[n]}</svg>;
const BmGlyph = ({ filled, s = 14 }) => (
  <svg width={s} height={s} viewBox="0 0 16 16" aria-hidden="true" style={{ flexShrink: 0 }}>
    <path d="M4.6 2.2h6.8c.47 0 .85.38.85.85v10.4c0 .35-.4.55-.68.34L8 11.1l-3.57 2.69a.43.43 0 0 1-.68-.34V3.05c0-.47.38-.85.85-.85z"
      fill={filled ? "currentColor" : "none"} stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round"/>
  </svg>
);
const Cid = ({ id, n = 8 }) => <span className="gcid"><b>{id.slice(0, 2)}</b>{id.slice(2, n)}</span>;
const stop = (e) => e.stopPropagation();
const shortRef = (name) => { const seg = name.split("/"); return seg.length > 1 ? { prefix: seg.slice(0, -1).join("/") + "/", main: seg[seg.length - 1] } : { main: name }; };

function Seg({ value, set, opts, label }) {
  return (
    <div className="isd-seg" role="radiogroup" aria-label={label}>
      {opts.map(([k, t]) => <button key={String(k)} role="radio" aria-checked={value === k} className={value === k ? "on" : ""} onClick={() => set(k)}>{t}</button>)}
    </div>
  );
}
function Check({ state, onToggle, label }) {
  return (
    <button className={"gck" + (state === "all" ? " on" : state === "some" ? " mixed" : "")} role="checkbox"
      aria-checked={state === "all" ? true : state === "some" ? "mixed" : false} aria-label={label}
      onClick={(e) => { e.stopPropagation(); onToggle && onToggle(); }}>
      {state === "all" && <Ic n="check" s={10}/>}{state === "some" && <Ic n="dash" s={10}/>}
    </button>
  );
}

// The toast pill (DS Toast): tone "" (success) · "warn" · "error". `tinted` draws the proposal of section 6: a warn or error
// toast takes its tone's colour as a tint and an edge, not only on its glyph.
const TONE_ICON = { warn: "conflict", error: "alert" };
function ToastPill({ tone = "", tinted = true, children, action, onAction, onClose, onEnter, onLeave }) {
  return (
    <div className={"fs-t" + (tone ? " is-" + tone : "") + (tinted ? " is-tinted" : "")}
      role={tone === "error" ? "alert" : "status"} onPointerEnter={onEnter} onPointerLeave={onLeave}>
      {tone && <span className="fs-t-ic"><Ic n={TONE_ICON[tone]} s={14}/></span>}
      <span className="fs-t-t">{children}</span>
      {action && <button className="fs-toast-b" onClick={onAction}>{action === "Undo" && <Ic n="undo" s={12}/>}{action}</button>}
      <button className="fs-t-x" aria-label="Dismiss" onClick={onClose}><Ic n="close" s={10}/></button>
    </div>
  );
}
// The toast stack, bottom centre. Toasts that stay (jj warnings, errors) pile up, the newest lowest, three shown, the rest
// behind "N more"; "Dismiss all" from two on. A repeat of the same kind (o.id, e.g. a second failed fetch) replaces its
// earlier toast. Success and refusals keep one slot at the bottom, replace each other and hide after 6.5 s (paused while
// hovered). Undo shows only on the toast whose operation is still the current one (DS Toast › Undo, three places).
let showToast = () => {};
let opSeq = 0;
function ToastStack({ sticky, transient, lastOp, onDrop, onDropAll, onTransientClose, onEnter, onLeave, staticDemo }) {
  const [open, setOpen] = useState(false);
  const shown = open ? sticky : sticky.slice(-3);
  const more = sticky.length - shown.length;
  const act = (x) => (x.action === "Undo" && x.op !== lastOp ? null : x.action);
  return (
    <div className={"fs-tstack" + (staticDemo ? " is-static" : "")} role="region" aria-label="Notifications">
      {sticky.length > 1 && (
        <div className="fs-tst-hd">
          {more > 0 && <button onClick={() => setOpen(true)}>{more} more</button>}
          <button onClick={() => { setOpen(false); onDropAll(); }}>Dismiss all</button>
        </div>
      )}
      {shown.map((x) => <ToastPill key={x.key} tone={x.tone} action={act(x)} onAction={() => onDrop(x.key)} onClose={() => onDrop(x.key)}>{x.msg}</ToastPill>)}
      {transient && <ToastPill key={transient.key} tone={transient.tone} action={act(transient)} onAction={onTransientClose} onClose={onTransientClose}
        onEnter={onEnter} onLeave={onLeave}>{transient.msg}</ToastPill>}
    </div>
  );
}
function Toast() {
  const [sticky, setSticky] = useState([]);
  const [tr, setTr] = useState(null);
  const [lastOp, setLastOp] = useState(0);
  const h = useRef(null);
  const arm = () => { clearTimeout(h.current); h.current = setTimeout(() => setTr(null), 6500); };
  useEffect(() => {
    showToast = (msg, o = {}) => {
      const op = o.action === "Undo" ? ++opSeq : 0;
      if (op) setLastOp(op);
      const x = { msg, ...o, op, key: Date.now() + Math.random() };
      if (o.stays) setSticky((s) => [...s.filter((y) => !(o.id && y.id === o.id)), x]);
      else { setTr(x); arm(); }
    };
  }, []);
  if (!sticky.length && !tr) return null;
  return <ToastStack sticky={sticky} transient={tr} lastOp={lastOp} onDrop={(k) => setSticky((s) => s.filter((y) => y.key !== k))}
    onDropAll={() => setSticky([])} onTransientClose={() => setTr(null)} onEnter={() => clearTimeout(h.current)} onLeave={arm}/>;
}

// ------------------------------------------------------------ 1 · cards: the tag circle
const W = 260, H = 62; // graph-layout.jsx: hDetailed 62
const CARDS = {
  none: { id: "srkvzmop", subject: "docs: auth flow sequence diagrams", author: "Ralph", date: "Nov 15", bms: [], tags: [] },
  bm: { id: "kxqtvwnm", subject: "feat(onboarding): swipe between steps", author: "Ralph", date: "Nov 13", bms: ["feature/onboarding/swipe"], tags: [] },
  tag: { id: "wzpmrkoy", subject: "chore: bump build number to 1412", author: "Ralph", date: "Nov 14", bms: [], tags: ["nightly/2026-11-14"] },
  both: { id: "tnoyqlsv", subject: "release: 1.5.0-rc1", author: "Ralph", date: "Nov 14", bms: ["release/1.5.x"], tags: ["v1.5.0-rc1", "release/2026-11"] },
  sel: { id: "kmwnqzlt", subject: "feat(auth): login form validation", author: "Anna", date: "Nov 12", bms: [], tags: [], sel: true },
  wc: { id: "qkynoyuu", subject: "", author: "Ralph", date: "now", bms: [], tags: [], wc: true },
  imm: { id: "ypwulmnr", subject: "fix: crash when the queue is empty", author: "Anna", date: "Oct 30", bms: [], tags: [], imm: true },
};

function Legend({ kind, items }) {
  const tag = kind === "tag", s = shortRef(items[0]);
  return (
    <div className={"gbm is-legend has" + (tag ? " rs-tg" : "")} onClick={stop}>
      <button className="gbm-trigger" aria-label={(tag ? "Tags: " : "Bookmarks: ") + items.join(", ")}>
        {tag ? <Ic n="tag" s={11}/> : <BmGlyph filled s={11}/>}
        {s.prefix && <span className="gbm-rest gbm-prefix">{s.prefix}</span>}
        <span className="gbm-main">{s.main}</span>
        {items.length > 1 && <span className="gbm-more">+{items.length - 1}</span>}
      </button>
    </div>
  );
}
// The round add buttons: the bookmark circle on the top edge (as today), the tag circle on the bottom edge (new).
function AddCircle({ kind, open, onOpen }) {
  const tag = kind === "tag";
  return (
    <div className={"gbm is-btn" + (tag ? " fs-tagadd" : "") + (open ? " is-open fs-shown" : "")} onClick={stop}>
      <button className="gbm-trigger" aria-label={tag ? "Add a tag" : "Bookmarks"} title={tag ? "Add a tag" : "Bookmarks"}
        aria-haspopup="dialog" aria-expanded={!!open} onClick={onOpen}>
        {tag ? <Ic n="tag" s={12}/> : <BmGlyph s={13}/>}
      </button>
      {tag && open === "menu" && (
        <div className="gbm-pop">
          <div className="gbm-pop-inner">
            <div className="gbm-none">No tag on this change</div>
            <div className="gbm-actions"><button>Create tag here…</button><button>Move existing here…</button></div>
          </div>
        </div>
      )}
    </div>
  );
}
function Card({ c, x, y, hover, open, onBm, onTag, children }) {
  return (
    <div className={"gcard is-detailed add-menu" + (c.bms.length ? " has-legend" : "") + (c.imm ? " immutable" : "") + (c.sel ? " sel" : "") + (c.wc ? " wc" : "") + (hover ? " fs-hov" : "")}
      style={{ left: x, top: y, width: W, height: H }} tabIndex={0} role="button" aria-label={c.subject || "Working copy, no description"}>
      <div className="gline"><span className={"gsubj" + (c.subject ? "" : " fs-dim")}>{c.subject || "(no description set)"}</span></div>
      <div className="gline gmeta">{c.wc && <span className="gat sm">@</span>}<Cid id={c.id} n={c.wc ? 5 : 8}/><span className="gmeta-t au">{c.author}</span><span className="gmeta-t">{c.date}</span></div>
      {c.bms.length ? <Legend kind="bookmark" items={c.bms}/> : <AddCircle kind="bookmark" open={open === "bm"} onOpen={onBm}/>}
      {c.tags.length ? <Legend kind="tag" items={c.tags}/> : <AddCircle kind="tag" open={open === "tag" ? "menu" : open === "tagpop" ? "pop" : null} onOpen={onTag}/>}
      {children}
    </div>
  );
}

function CardsScene({ force }) {
  const col = (i) => 24 + i * (W + 30);
  const cap = (x, y, t) => <div key={t} className="rs-cap rs-abs" style={{ left: x, top: y }}>{t}</div>;
  const row1 = [["none", "(a) no refs"], ["bm", "(b) a bookmark"], ["tag", "(c) a tag"], ["both", "(d) both — no circle"]];
  const row2 = [["sel", "(e) selected"], ["wc", "(f) @"], ["imm", "(g) immutable"]];
  return (
    <div className={"gws rs-graph" + (force ? " fs-forced" : "")} data-imm="hatched">
      <div className="gplane rs-plane" style={{ width: col(4) + 6, height: 470 }}>
        {row1.map(([k, t], i) => <React.Fragment key={k}><Card c={CARDS[k]} x={col(i)} y={34}/>{cap(col(i), 112, t)}</React.Fragment>)}
        {row2.map(([k, t], i) => <React.Fragment key={k}><Card c={CARDS[k]} x={col(i)} y={164}/>{cap(col(i), 242, t)}</React.Fragment>)}
        {cap(col(0), 288, "(h) a click on the tag circle opens the tag popover, as a click on the tag pill does")}
        <Card c={CARDS.none} x={col(0)} y={318} hover open="tag"/>
      </div>
    </div>
  );
}

// ------------------------------------------------------------ 2 · conflicts in the file list
const FILES = [
  { p: "app/lib/src/features/graph/graph_layout.dart", conflict: true },
  { p: "app/lib/src/features/graph/graph_view.dart" },
  { p: "app/lib/src/features/graph/graph_peek.dart", status: "A" },
  { p: "app/pubspec.yaml", conflict: true },
  { p: "packages/zanshin_ui/lib/src/overlays/zs_tooltip.dart", viewed: true },
  { p: "README.md", viewed: true },
];
const fname = (p) => p.split("/").pop();
const dname = (p) => p.slice(0, Math.max(0, p.lastIndexOf("/")));
// a tree of the paths with chains of single folders joined (inspector rule, Story 10.39)
function treeRows(files) {
  const root = { dirs: new Map(), files: [] };
  for (const f of files) {
    const seg = f.p.split("/"); let n = root;
    for (let i = 0; i < seg.length - 1; i++) { if (!n.dirs.has(seg[i])) n.dirs.set(seg[i], { name: seg[i], dirs: new Map(), files: [] }); n = n.dirs.get(seg[i]); }
    n.files.push(f);
  }
  const join = (d) => { while (!d.files.length && d.dirs.size === 1) { const c = [...d.dirs.values()][0]; d = { ...c, name: d.name + "/" + c.name }; } d.dirs = new Map([...d.dirs].map(([k, v]) => [k, join(v)])); return d; };
  const all = (d) => [...d.files, ...[...d.dirs.values()].flatMap(all)];
  const out = [];
  const walk = (d, depth) => {
    for (const c of d.dirs.values()) { const j = join(c); out.push({ dir: true, name: j.name, depth, conflict: all(j).some((f) => f.conflict) }); walk(j, depth + 1); }
    for (const f of d.files) out.push({ ...f, depth });
  };
  walk(root, 0);
  return out;
}
const Conflict = () => <span className="fs-cf" aria-label="Conflict"><Ic n="conflict" s={12}/></span>;

function FilesPane({ view }) {
  const rows = view === "tree" ? treeRows(FILES) : FILES.map((f) => ({ ...f, depth: 0 }));
  return (
    <div className="xs-card cs-files fs-files">
      <div className="cs-fhd">
        <span className="cs-gut"/>
        <span className="cs-ftitle">Changes</span>
        <span className="cs-fmeta">{FILES.length} files</span>
        <span className="fs-viewed">2 / 6 viewed</span>
      </div>
      <div className="cs-flist" role={view === "tree" ? "tree" : "list"}>
        {rows.map((r, i) => r.dir ? (
          <div key={"d" + i} className="cs-row is-dir" role="treeitem" aria-expanded="true" title={r.conflict ? r.name + " · holds a conflict" : undefined}>
            <span className="cs-gut"/>
            <span className="cs-ind" style={{ paddingLeft: r.depth * 14 }}><span className="cs-ficon"><Ic n="folderOpen" s={14}/></span>{r.name}{r.conflict && <Conflict/>}</span>
          </div>
        ) : (
          <div key={r.p} className={"cs-row" + (r.viewed ? " fs-viewed-row" : "")} role={view === "tree" ? "treeitem" : "listitem"}
            title={r.p + (r.conflict ? " · conflict" : "")}>
            <span className="cs-gut"/>
            <span className="cs-ind" style={view === "tree" ? { paddingLeft: r.depth * 14 + 20 } : undefined}>
              <span className="cs-name">{fname(r.p)}</span>
              {r.status === "A" && <span className="cs-new">new</span>}
              {r.conflict && <Conflict/>}
              {view !== "tree" && <span className="cs-dir">{dname(r.p)}</span>}
            </span>
            {r.viewed && <span className="fs-vw" title="Viewed"><Ic n="check" s={11}/></span>}
          </div>
        ))}
      </div>
    </div>
  );
}

// ------------------------------------------------------------ 3 · Discard in the composer
const AT = { id: "qkynoyuu", wc: true };
const OTHER = { id: "wxkktntx", wc: false, subject: "WMMA-505 show error and retry when automations fail to load" };
const CFILES = ["lib/src/composer.dart", "lib/src/inspector.dart", "test/composer_test.dart", "pubspec.yaml", "README.md"];

function Composer({ change, pick }) {
  const [msg, setMsg] = useState("");
  const [discardHot, setDiscardHot] = useState(false);
  const picked = pick === "files" ? CFILES.slice(0, 2) : pick === "part" ? [CFILES[0]] : [];
  const any = pick !== "none";
  const label = change.wc ? (any ? "Split" : "Commit all") : "Split";
  const runCmd = change.wc && !any ? "jj commit" : `jj split -r ${change.id}${pick === "part" ? " -i" : ""}`;
  const runFull = `${runCmd} -m '${msg}'${pick === "files" ? " " + picked.join(" ") : ""}`;
  const restore = `jj restore${change.wc ? "" : " -c " + change.id}${pick === "part" ? " -i" : " " + picked.join(" ")}`;
  const what = pick === "part" ? "1 part" : picked.length + " files";
  const keep = pick === "part" ? "everything else" : CFILES.length - picked.length + " files";
  const hot = discardHot && any;
  const discard = () => showToast(`Discarded ${what} ${change.wc ? "from @" : "from " + change.id.slice(0, 5)} — ${restore}`, { action: "Undo" });
  return (
    <div className="gcomp xs-comp">
      <div className="gdesc-fields">
        <input className="gdesc-subj" value={msg} onChange={(e) => setMsg(e.target.value)} disabled={hot}
          placeholder={change.wc && !any ? "Summary of what you did" : "Summary of the selected changes"}/>
      </div>
      {hot ? (
        <div className="gcomp-result" aria-label="Result">
          <div className={"gcomp-node is-rest" + (change.wc ? " is-wc" : "")}>
            <span className="gcomp-dot"/>{change.wc && <span className="gat sm">@</span>}
            <span className="gcomp-l">{change.wc ? "Keeps" : "This change keeps"}</span><span className="gcomp-m">{keep}</span>
            <span className="gcomp-n">description and descendants stay</span>
          </div>
          <div className="gcomp-node is-sel fs-gone">
            <span className="gcomp-dot"/><span className="gcomp-l">Discarded</span><span className="gcomp-m">{what}</span>
            <span className="gcomp-n">set back to the parent’s content</span>
          </div>
        </div>
      ) : (
        <div className="gcomp-result" aria-label="Result">
          <div className={"gcomp-node is-rest" + (change.wc ? " is-wc" : "")}>
            <span className="gcomp-dot"/>
            {change.wc ? <><span className="gat sm">@</span><span className="gcomp-l">New working copy</span></> : <span className="gcomp-l">Rest</span>}
            <span className="gcomp-m">{change.wc && !any ? "empty" : keep}</span>
            <span className="gcomp-n">{change.wc ? "stays here to keep working" : <>keeps “{change.subject}”</>}</span>
          </div>
          <div className="gcomp-node is-sel">
            <span className="gcomp-dot"/><span className="gcomp-l">{change.wc && !any ? "Committed" : "Selected"}</span>
            <span className="gcomp-m">{change.wc && !any ? "all 5 files" : any ? what : "nothing yet"}</span>
            <span className={"gcomp-n" + (msg ? " is-msg" : "")}>{msg ? <>“{msg}”</> : "no description yet"}</span>
          </div>
        </div>
      )}
      <div className="gcomp-ft">
        <code className={"isd-cmd" + (hot ? " fs-cmd-rem" : "")} title={hot ? restore : runFull}>
          {hot ? <span className="v">{restore}</span> : <><span className="v">{runCmd} -m '</span><span className="m">{msg}</span><span className="v">'</span><span className="p">{pick === "files" ? " " + picked.join(" ") : ""}</span></>}
        </code>
        {any && <button className="gins-btn danger fs-discard" onClick={discard} title={restore}
          onMouseEnter={() => setDiscardHot(true)} onMouseLeave={() => setDiscardHot(false)} onFocus={() => setDiscardHot(true)} onBlur={() => setDiscardHot(false)}>Discard</button>}
        {!change.wc && <button className="gins-btn">Cancel</button>}
        {change.wc && any
          ? <span className="xs-split primary"><button className="xs-main" title={runFull}>{label}</button><span className="xs-div"/><button className="xs-chev" aria-label="More Split actions"><Ic n="chev" s={12}/></button></span>
          : <button className="gins-btn primary" disabled={!change.wc && !any} title={runFull}>{label}</button>}
      </div>
    </div>
  );
}

function DiscardLab() {
  const [who, setWho] = useState("at");
  const [pick, setPick] = useState("files");
  const change = who === "at" ? AT : OTHER;
  const state = (i) => pick === "files" ? (i < 2 ? "all" : "none") : pick === "part" ? (i === 0 ? "some" : "none") : "none";
  const what = pick === "none" ? (who === "at" ? "Nothing picked: no Discard. On @ the button reads “Commit all” (Story 10.51)." : "Nothing picked: no Discard, Split is off.")
    : "Point at Discard, or Tab to it: the preview and the command line show what it does. A click discards, and the toast offers Undo.";
  return (
    <div className="xs-lab">
      <div className="xs-ctl">
        <label>Change<Seg value={who} set={setWho} label="Change" opts={[["at", "@ working copy"], ["other", "another change"]]}/></label>
        <label>Picked<Seg value={pick} set={setPick} label="Picked" opts={[["files", "2 of 5 files"], ["part", "a part of one file"], ["none", "nothing"]]}/></label>
        <p className="xs-what">{what}</p>
      </div>
      <div className="xs-card xs-insp">
        <div className="xs-ihd">{change.wc && <span className="gat sm">@</span>}<b>{change.wc ? "Describe this change…" : change.subject}</b></div>
        <div className="xs-fakefiles">
          {CFILES.map((f, i) => <div key={f} className="xs-ff"><Check state={state(i)} label={"Pick " + f}/><span>{f}</span></div>)}
        </div>
        <Composer key={who + pick} change={change} pick={pick}/>
      </div>
    </div>
  );
}

// ------------------------------------------------------------ 4 · dialogs
// 4a · a sheet that stays a sheet: the same dim, no blur
function ScrimPair() {
  const box = (blur, title) => (
    <figure className="fs-fig">
      <div className="fs-scrimbox gws">
        <div className="gplane" style={{ width: 520, height: 300 }}>
          <Card c={CARDS.bm} x={20} y={24}/><Card c={CARDS.both} x={240} y={118}/><Card c={CARDS.tag} x={40} y={212}/>
        </div>
        <div className={"fs-scrim" + (blur ? " is-blur" : "")}>
          <div className="gconf" role="alertdialog" aria-label="Delete feature/onboarding/swipe?" style={{ width: 340 }}>
            <h2 className="gconf-title">Delete <span className="rs-mono">feature/onboarding/swipe</span>?</h2>
            <div className="gconf-body">It is a local bookmark. Undo brings it back.</div>
            <div className="gconf-ft"><button className="rsd-btn">Cancel</button><button className="rsd-btn danger">Delete</button></div>
          </div>
        </div>
      </div>
      <figcaption><b>{title}</b></figcaption>
    </figure>
  );
  return <div className="rs-flow">{box(true, "Today — dim + blur 12")}{box(false, "Proposed — the same dim, no blur")}</div>;
}

// 4b · names in a popover at the card (the field and its checks from 10.46)
const cleanName = (s) => s.replace(/[\s~^:?*[\\\x00-\x1f\x7f]/g, "_");
const RULES = [
  [(s) => s.startsWith("/"), "Must not start with “/”"], [(s) => s.endsWith("/"), "Must not end with “/”"],
  [(s) => s.startsWith("."), "Must not start with “.”"], [(s) => s.endsWith(".lock"), "Must not end with “.lock”"],
  [(s) => s.endsWith("."), "Must not end with “.”"], [(s) => s.includes(".."), "Must not contain “..”"],
  [(s) => s.includes("//"), "Must not contain “//”"], [(s) => s.includes("@{"), "Must not contain “@{”"],
];
const nameError = (s) => (s && (RULES.find(([bad]) => bad(s)) || [])[1]) || null;
console.assert(cleanName("fix/login ~ crash") === "fix/login___crash" && nameError("a.lock") === "Must not end with “.lock”", "name checks");

function NamePop({ title, on, init = "", verb, label, cmd, focus, style }) {
  const ref = useRef(null);
  const [v, setV] = useState(init);
  const [fixed, setFixed] = useState(false);
  // after the Push window's own mount focus (windows.jsx › WindowFrame), so the old name shows selected on load
  useEffect(() => { if (!focus) return; const t = setTimeout(() => { ref.current.focus({ preventScroll: true }); ref.current.select(); }, 60); return () => clearTimeout(t); }, [focus]);
  const err = nameError(v);
  return (
    <div className="isd-menu fs-npop" role="dialog" aria-label={title} style={style}>
      <div className="fs-np-hd"><b>{title}</b><span>on <Cid id={on.id}/> {on.subject}</span></div>
      <input ref={ref} className={"rsd-in rs-in" + (err ? " is-err" : "")} value={v} spellCheck="false" aria-label={label} aria-invalid={!!err}
        placeholder={label} onChange={(e) => { const n = cleanName(e.target.value); setFixed((f) => (f || n !== e.target.value) && n !== ""); setV(n); }}/>
      {err ? <span className="rs-ferr" role="alert">{err}</span> : fixed && <span className="rs-fnote">Spaces and ~ ^ : ? * [ \ become _</span>}
      <code className="fs-np-cmd">{cmd(v || "…")}</code>
      <div className="fs-np-ft"><span>↩ {verb} · Esc cancels</span><button className="rsd-btn primary fs-sm" disabled={!!err || !v || v === init}>{verb}</button></div>
    </div>
  );
}
const MOVE = [
  { name: "feature/auth-flow", at: "kmwnqzlt", short: "login form validation" },
  { name: "feature/onboarding/pager", at: "lmnuoyrw", short: "page indicator", dir: "backwards" },
  { name: "feature/onboarding/swipe", at: "kxqtvwnm", short: "swipe between steps", dir: "sideways" },
];
function MovePop({ on, style }) {
  const [q, setQ] = useState("feat");
  const [hi, setHi] = useState(0);
  const [allow, setAllow] = useState(false);
  const rows = MOVE.filter((r) => r.name.includes(q));
  const pick = rows[Math.min(hi, rows.length - 1)];
  const blocked = pick && pick.dir && !allow;
  return (
    <div className="isd-menu fs-npop is-move" role="dialog" aria-label={"Move a bookmark to " + on.id} style={style}>
      <div className="fs-np-hd"><b>Move a bookmark here</b><span>to <Cid id={on.id}/> {on.subject}</span></div>
      <input className="rsd-in rs-in" value={q} onChange={(e) => { setQ(e.target.value); setHi(0); }} spellCheck="false" aria-label="Bookmark" placeholder="Bookmark name"/>
      <div className="gs-list rs-plist" role="listbox">
        {rows.map((r, i) => (
          <div key={r.name} role="option" aria-selected={r === pick} className={"gs-row" + (r === pick ? " on" : "")} onMouseMove={() => setHi(i)}>
            <span className="gs-ic"><BmGlyph s={14}/></span>
            <span className="gs-main"><span className="gs-nm rs-mono">{r.name}</span></span>
            <span className="gs-meta">{r.dir && <span className="gs-tag rs-warn">{r.dir}</span>}<span className="rs-now">now on <Cid id={r.at}/></span></span>
          </div>
        ))}
      </div>
      <label className="rs-allow"><button role="switch" aria-checked={allow} className={"gtb-switch" + (allow ? " on" : "")} onClick={() => setAllow(!allow)}/>
        <span>Allow moving backwards or sideways</span></label>
      <code className="fs-np-cmd">{pick ? `jj bookmark move ${pick.name} --to ${on.id}${pick.dir && allow ? " --allow-backwards" : ""}` : "—"}</code>
      <div className="fs-np-ft"><span>{blocked ? <span className="rs-warn-t">Goes {pick.dir}: turn on the switch</span> : "↩ Move · Esc cancels"}</span>
        <button className="rsd-btn primary fs-sm" disabled={!pick || blocked}>Move</button></div>
    </div>
  );
}
function PopScene() {
  const cA = { ...CARDS.none }, cB = { ...CARDS.bm }, cC = { ...CARDS.wc, subject: "", bms: [], tags: [] }, cD = { ...CARDS.sel, sel: false };
  const L = 24, R = 620, popX = (x) => x + W + 12;
  const cap = (x, y, t) => <div className="rs-cap rs-abs" style={{ left: x, top: y }}>{t}</div>;
  return (
    <div className="gws rs-graph fs-popscene">
      <div className="gplane rs-plane" style={{ width: 1262, height: 690 }}>
        {cap(L, 8, "(a) the bookmark circle → Create bookmark here")}
        <Card c={cA} x={L} y={44} hover open="bm"/>
        <NamePop title="Create bookmark here" on={cA} label="Bookmark name" verb="Create" cmd={(n) => `jj bookmark create ${n} -r ${cA.id}`} style={{ left: popX(L), top: 33 }}/>
        {cap(R, 8, "(b) the tag circle → Create tag here")}
        <Card c={cC} x={R} y={44} hover open="tagpop"/>
        <NamePop title="Create tag here" on={{ id: cC.id, subject: "@" }} label="Tag name" verb="Create" cmd={(n) => `jj tag set ${n} -r ${cC.id}`} style={{ left: popX(R), top: 44 + H - 21 }}/>
        {cap(L, 300, "(c) Rename… from the bookmark popover — starts on the old name, selected (10.51)")}
        <Card c={cB} x={L} y={336} hover/>
        <NamePop title="Rename bookmark" on={cB} init="feature/onboarding/swipe" label="Bookmark name" verb="Rename" focus
          cmd={(n) => `jj bookmark rename feature/onboarding/swipe ${n}`} style={{ left: popX(L), top: 325 }}/>
        {cap(R, 300, "(d) Move existing here… as the same kind of popover")}
        <Card c={cD} x={R} y={336} hover/>
        <MovePop on={cD} style={{ left: popX(R), top: 325 }}/>
      </div>
    </div>
  );
}

// 4c · Push in a dialog window of its own
const PUSH_ROWS = [
  { name: "feature/auth-flow", from: "vruxwmqz", to: "kmwnqzlt", kind: "forward", on: true },
  { name: "feature/onboarding/pager", from: null, to: "lmnuoyrw", kind: "new", on: true, sub: "not tracked yet — the push tracks it" },
  { name: "release/1.4.x", from: "ypwulmnr", to: "tnoyqlsv", kind: "backwards", warn: true },
];
function PushWindow({ geo, setGeo, onClose, onZoom }) {
  const [sel, setSel] = useState(() => new Set(PUSH_ROWS.filter((r) => r.on).map((r) => r.name)));
  // minimal, as push-dialog.jsx › pushCommand: the preselection is what `jj git push` alone sends
  const asDefault = PUSH_ROWS.every((r) => !!r.on === sel.has(r.name));
  const cmd = asDefault ? "jj git push" : ["jj git push", ...PUSH_ROWS.filter((r) => sel.has(r.name)).map((r) => "--bookmark " + r.name)].join(" ");
  const toggle = (n) => setSel((s) => { const x = new Set(s); x.has(n) ? x.delete(n) : x.add(n); return x; });
  const WF = window.WindowFrame;
  return (
    <WF title="Push" active z={10} geo={geo} setGeo={setGeo} buttons={{ close: true, zoom: true }} onClose={onClose} onZoom={onZoom}
      resizable minW={560} minH={360} className="fs-pushwin"
      header={<div className="gpush-to" role="group" aria-label="To remote"><span>to</span><button className="gpush-chip is-mono on" aria-pressed="true">origin</button><button className="gpush-chip is-mono" aria-pressed="false">upstream</button></div>}>
      <div className="gpush fs-pushbody">
        <div className="gpush-bd">
          <section className="gpush-sec" aria-label="Bookmarks">
            <div className="gpush-sec-hd"><span>Bookmarks</span>
              <span className="gpush-bulk"><button className="gpush-bk on">As jj git push</button><button className="gpush-bk">Tracked</button><button className="gpush-bk">All</button><button className="gpush-bk">Deleted</button></span></div>
            <div className="gpush-list" role="group" aria-label="Bookmarks">
              {PUSH_ROWS.map((b) => (
                <div key={b.name} className={"gpush-row" + (sel.has(b.name) ? " is-sel" : "")} onClick={() => toggle(b.name)}>
                  <Check state={sel.has(b.name) ? "all" : "none"} onToggle={() => toggle(b.name)} label={b.name}/>
                  <span className="gpush-what"><span className="gpush-name">{b.name}</span>{b.sub && <span className="gpush-sub">{b.sub}</span>}</span>
                  <span className="gpush-move">{b.from ? <Cid id={b.from}/> : <span className="gpush-none">—</span>}<span className="gpush-arrow">→</span><Cid id={b.to}/></span>
                  <span className={"gpush-kind" + (b.kind === "new" ? " is-new" : b.warn ? " is-warn" : "")}>{b.warn && <Ic n="conflict" s={11}/>}{b.kind}</span>
                </div>
              ))}
            </div>
          </section>
          <div className="fs-pushnote">The preview reads again whenever the graph lands at a new operation — commit, fetch or undo in the project window while this stays open.</div>
        </div>
        <div className="gpush-ft">
          <code className="gpush-cmd">{sel.size ? cmd : "jj git push"}</code>
          <div className="gpush-btns"><span className="gpush-hint">Checked with <code>--dry-run</code></span><button className="rsd-btn" onClick={onClose}>Cancel</button><button className="rsd-btn primary" disabled={!sel.size}>Push</button></div>
        </div>
      </div>
    </WF>
  );
}
function PushScene() {
  const [geo, setGeo] = useState({ x: 470, y: 46, w: 560 });
  const [open, setOpen] = useState(true);
  const stage = useRef(null);
  // zoom fills the stage (standing in for the screen) and toggles back
  const zoom = () => setGeo((g) => g.zoomed ? g.zoomed : { x: 12, y: 12, w: stage.current.clientWidth - 24, h: stage.current.clientHeight - 24, zoomed: g });
  return (
    <div ref={stage} className="fs-pstage">
      <div className="fs-proj gws">
        <div className="fs-proj-bar"><span className="fs-isl">Zanshin · main</span><span className="fs-isl fs-sync"><Ic n="fetch" s={14}/>Fetch<span className="fs-pushbtn"><Ic n="push" s={14}/>Push</span><Ic n="reload" s={14}/></span></div>
        <div className="gplane" style={{ width: 900, height: 520 }}>
          <Card c={CARDS.bm} x={40} y={96}/><Card c={{ ...CARDS.sel, sel: true }} x={40} y={196}/><Card c={CARDS.both} x={330} y={296}/><Card c={CARDS.imm} x={40} y={396}/>
        </div>
      </div>
      {open ? <PushWindow geo={geo} setGeo={setGeo} onClose={() => setOpen(false)} onZoom={zoom}/>
        : <button className="rsd-btn primary fs-reopen" onClick={() => setOpen(true)}>Push…</button>}
    </div>
  );
}

// ------------------------------------------------------------ 5 · tooltip timing
const TipCtx = createContext({ show: 700, hide: 5000 });
let lastClose = 0; // the warm window: within 600 ms of a tooltip closing, the next one shows at once (ZsMotion.durTooltipWarm)
function Tip({ text, cmd, when, children }) {
  const { show, hide } = useContext(TipCtx);
  const ref = useRef(null);
  const [on, setOn] = useState(false);
  const [spent, setSpent] = useState(false); // hid by itself: shows again only after the pointer leaves and comes back
  const timers = useRef([]);
  const clear = () => { timers.current.forEach(clearTimeout); timers.current = []; };
  const enter = () => {
    if (spent || (when && !when(ref.current))) return;
    clear();
    const open = () => { setOn(true); if (hide) timers.current.push(setTimeout(() => { setOn(false); setSpent(true); lastClose = Date.now(); }, hide)); };
    Date.now() - lastClose < 600 ? open() : timers.current.push(setTimeout(open, show));
  };
  const leave = () => { clear(); if (on) lastClose = Date.now(); setOn(false); setSpent(false); };
  useEffect(() => clear, []);
  const r = on && ref.current && ref.current.getBoundingClientRect();
  return (
    <span ref={ref} className="fs-tipwrap" onPointerEnter={enter} onPointerLeave={leave} onFocus={enter} onBlur={leave}>
      {children}
      {on && ReactDOM.createPortal(<div className="fs-tip" role="tooltip" style={{ left: r.left + r.width / 2, top: r.bottom + 6 }}>{text}{cmd && <code className="fs-tip-cmd">{cmd}</code>}</div>, document.body)}
    </span>
  );
}
const SHOW = [[300, "0.3 s"], [500, "0.5 s"], [700, "0.7 s · default"], [1000, "1 s"], [1500, "1.5 s"], [2000, "2 s"]];
const HIDE = [[3000, "3 s"], [5000, "5 s · default"], [10000, "10 s"], [30000, "30 s"], [0, "Never"]];
const TIPFILES = ["app/lib/src/features/graph/graph_inspector.dart", "app/lib/src/features/graph/inspector_file_row.dart", "README.md", "app/pubspec.yaml",
  "packages/zanshin_ui/lib/src/overlays/zs_tooltip.dart", "Makefile.toml"];
const isCut = (el) => [...el.querySelectorAll(".cs-name,.cs-dir")].some((n) => n.scrollWidth > n.clientWidth + 0.5);

function TooltipLab() {
  const [show, setShow] = useState(700);
  const [hide, setHide] = useState(5000);
  const dim = (label, value) => <div className="gset-row"><div className="gset-lbl"><span>{label}</span></div><div className="gset-ctl"><span className="xs-dim">{value}</span></div></div>;
  return (
    <TipCtx.Provider value={{ show, hide }}>
      <div className="xs-fontlab">
        <div className="xs-card gset-grp xs-set">
          <h3>Appearance</h3>
          <div className="xs-setbox">
            {dim("Theme", "Paper · Night · Auto")}{dim("Zoom", "100%")}{dim("While you scroll", "Hide controls")}
            <div className="gset-row fs-new">
              <div className="gset-lbl"><span>Show tooltips after</span><span className="gset-hint">How long the pointer rests on a control before its tooltip shows.</span></div>
              <div className="gset-ctl"><select className="gset-sel" value={show} onChange={(e) => setShow(+e.target.value)} aria-label="Show tooltips after">{SHOW.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></div>
            </div>
            <div className="gset-row fs-new">
              <div className="gset-lbl"><span>Hide tooltips after</span><span className="gset-hint">Even while the pointer stays. Leave the control and come back to see it again.</span></div>
              <div className="gset-ctl"><select className="gset-sel" value={hide} onChange={(e) => setHide(+e.target.value)} aria-label="Hide tooltips after">{HIDE.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></div>
            </div>
          </div>
        </div>
        <div className="fs-tipcol">
          <div className="rs-cap">Try the times on these buttons</div>
          <div className="xs-card fs-tipbar">
            <Tip text="Fetch from origin — jj git fetch"><button className="fs-ib" aria-label="Fetch"><Ic n="fetch" s={16}/></button></Tip>
            <Tip text="Push… — choose what to send"><button className="fs-ib" aria-label="Push"><Ic n="push" s={16}/></button></Tip>
            <Tip text="Reload (⌘R)"><button className="fs-ib" aria-label="Reload"><Ic n="reload" s={16}/></button></Tip>
            <Tip text="Search (⌘F)"><button className="fs-ib" aria-label="Search"><Ic n="search" s={16}/></button></Tip>
          </div>
          <div className="rs-cap fs-gapcap">A file row has a tooltip only when its name or folder is cut. Move down the list: only the cut rows answer.</div>
          <div className="xs-card cs-files fs-tipfiles">
            <div className="cs-flist">
              {TIPFILES.map((p) => (
                <Tip key={p} text={p} when={isCut}>
                  <div className="cs-row"><span className="cs-gut"/><span className="cs-ind"><span className="cs-name">{fname(p)}</span><span className="cs-dir">{dname(p)}</span></span></div>
                </Tip>
              ))}
            </div>
          </div>
        </div>
      </div>
    </TipCtx.Provider>
  );
}

// ------------------------------------------------------------ 6 · toasts: colour by tone, warnings stay
const TOASTS = [
  { tone: "", label: "Success", when: "hides after 6.5 s", msg: <>Pushed 2 bookmarks to origin</>, action: "Undo" },
  { tone: "warn", label: "Refusal", when: "hides after 6.5 s — nothing happened", msg: <>Can’t move <Cid id="kxqtvwnm"/> onto its own descendant</> },
  { tone: "warn", label: "Done, with jj warnings", when: "stays", stays: true, msg: <>Pushed 3 bookmarks to origin · Skipped signing 6 immutable commits</>, action: "Undo" },
  { tone: "error", label: "Failed", when: "stays", stays: true, id: "push-failed", msg: <>Push failed — origin refused the credentials</>, action: "Retry" },
];
const fire = (t) => showToast(t.msg, { tone: t.tone, action: t.action, stays: t.stays, id: t.id });
// what the stack looks like after a push with a warning, a failed fetch and a commit (the commit is the current operation)
const DEMO = [
  { tone: "warn", msg: TOASTS[2].msg, action: "Undo", op: 1 },
  { tone: "error", id: "fetch", msg: <>Fetch failed — upstream is unreachable</>, action: "Retry" },
];
const DEMO_TR = { tone: "", msg: <>Committed <Cid id="qkynoyuu"/> · “fix the peek position”</>, action: "Undo", op: 2 };
function runDemo() {
  fire(TOASTS[2]);
  setTimeout(() => showToast(DEMO[1].msg, { tone: "error", action: "Retry", stays: true, id: "fetch" }), 600);
  setTimeout(() => showToast(DEMO_TR.msg, { action: "Undo" }), 1200);
}
function ToastLab() {
  const keyed = (xs) => xs.map((x, i) => ({ ...x, key: "d" + i }));
  return (
    <div className="fs-tlab">
      <div className="xs-card fs-tgrid">
        <span/><span className="fs-th">Today</span><span className="fs-th">Proposed</span><span className="fs-th">Timing</span><span/>
        {TOASTS.map((t, i) => (
          <React.Fragment key={i}>
            <span className="fs-tl">{t.label}</span>
            <ToastPill tone={t.tone} tinted={false} action={t.action}>{t.msg}</ToastPill>
            <ToastPill tone={t.tone} action={t.action}>{t.msg}</ToastPill>
            <span className={"fs-tw" + (t.stays ? " is-stays" : "")}>{t.when}</span>
            <button className="rsd-btn fs-sm" onClick={() => fire(t)}>Show</button>
          </React.Fragment>
        ))}
      </div>
      <div className="fs-tstackfig">
        <div>
          <div className="rs-cap">A stack: a push with a warning, then a failed fetch, then a commit. The push’s Undo is gone — the commit
            is the current operation now; the push stays undoable in the Undo Timeline.</div>
          <div className="xs-card fs-tstackbox">
            <ToastStack staticDemo sticky={keyed(DEMO)} transient={{ ...DEMO_TR, key: "t" }} lastOp={2} onDrop={() => {}} onDropAll={() => {}}
              onTransientClose={() => {}}/>
          </div>
        </div>
        <button className="rsd-btn" onClick={runDemo}>Run these three for real</button>
      </div>
    </div>
  );
}

// ------------------------------------------------------------ 7 · Push without thinking about tracking
// jj 0.47: `jj git push --bookmark <new>` tracks the new remote bookmark by itself; only bare `jj git push` refuses it
// ("Refusing to create new remote bookmark … Run `jj bookmark track`"). An untracked remote bookmark of the same name is
// refused even with --bookmark; tracking merges it into the local one (track_remote_bookmark), which is a fast-forward
// when one is an ancestor of the other (jj-core refs.rs find_pair_to_remove) and a conflicted bookmark when they diverged.
const P7 = [
  { name: "feature/auth-flow", from: "vruxwmqz", to: "kmwnqzlt", kind: "forward", on: true },
  { name: "test", from: null, to: "tnrrpzxu", kind: "new" },
  { name: "main", from: "pzoqtwuv", to: "ovknlmro", kind: "forward", track: "main@origin" },
  { name: "docs", from: "srkvzmop", to: "lmnuoyrw", kind: "behind", note: <>origin’s <code>docs</code> is ahead of yours — there is nothing to push.</>,
    acts: [["Bring it in", "jj bookmark track docs@origin — moves your docs forward to origin’s"]] },
  { name: "fix", from: "wqzrtsko", to: "qyxnrkpt", kind: "diverged", note: <>origin already has a different <code>fix</code>.</>,
    acts: [["Bring it in", "jj bookmark track fix@origin — your fix then holds both, as a conflict you resolve in the graph"], ["Rename mine…", "jj bookmark rename fix …"]] },
];
function PushSimple({ geo, setGeo }) {
  const [sel, setSel] = useState(() => new Set(P7.filter((r) => r.on).map((r) => r.name)));
  const toggle = (n) => setSel((s) => { const x = new Set(s); x.has(n) ? x.delete(n) : x.add(n); return x; });
  const send = P7.filter((r) => sel.has(r.name));
  // "As jj git push" is exactly bare `jj git push`: while the ticks match it, the command is bare (push-dialog.jsx › pushCommand)
  const bare = P7.every((r) => !!r.on === sel.has(r.name));
  const cmd = bare ? "jj git push" : [...send.filter((r) => r.track).map((r) => "jj bookmark track " + r.track),
    send.length ? ["jj git push", ...send.map((r) => "--bookmark " + r.name)].join(" ") : ""].filter(Boolean).join("\n");
  const chip = (label, text, c, on) => <Tip key={label} text={text} cmd={c}><button className={"gpush-bk" + (on ? " on" : "")}
    onClick={label === "As jj git push" ? () => setSel(new Set(P7.filter((r) => r.on).map((r) => r.name))) : undefined}>{label}</button></Tip>;
  const WF = window.WindowFrame;
  return (
    <WF title="Push" active z={10} geo={geo} setGeo={setGeo} buttons={{ close: true, zoom: true }} resizable minW={560} minH={360} className="fs-pushwin"
      header={<div className="gpush-to" role="group" aria-label="To remote"><span>to</span><button className="gpush-chip is-mono on" aria-pressed="true">origin</button></div>}>
      <div className="gpush fs-pushbody">
        <div className="gpush-bd">
          <section className="gpush-sec" aria-label="Bookmarks">
            <div className="gpush-sec-hd"><span>Bookmarks</span>
              <span className="gpush-bulk">
                {chip("As jj git push", "What jj git push sends without options: the bookmarks you track, on the commits between origin and @.", "jj git push", bare)}
                {chip("Tracked", "Every bookmark you track that has something to send — on any branch, not only up to @.", "jj git push --tracked")}
                {chip("All", "Every bookmark that has something to send, new ones too — jj tracks them.", "jj git push --all")}
                {chip("Deleted", "Deletes on origin the bookmarks you deleted here (only the ones you track).", "jj git push --deleted")}
              </span></div>
            <div className="gpush-list" role="group" aria-label="Bookmarks">
              {P7.map((b) => {
                const blocked = !!b.note, on = sel.has(b.name) && !blocked;
                return (
                  <div key={b.name} className={"gpush-row" + (on ? " is-sel" : "") + (blocked ? " fs-blocked" : "")} onClick={() => !blocked && toggle(b.name)}>
                    {blocked ? <span className="gck fs-ck-off" aria-hidden="true"/> : <Check state={on ? "all" : "none"} onToggle={() => toggle(b.name)} label={b.name}/>}
                    <span className="gpush-what"><span className="gpush-name">{b.name}</span>
                      {blocked && <span className="gpush-sub fs-p7note">{b.note}</span>}
                      {blocked && <span className="gpush-fix">{b.acts.map(([l, t]) => <button key={l} className="gpush-chip" title={t} onClick={(e) => e.stopPropagation()}>{l}</button>)}</span>}
                    </span>
                    <span className="gpush-move">{b.from ? <Cid id={b.from}/> : <span className="gpush-none">—</span>}<span className="gpush-arrow">→</span><Cid id={b.to}/></span>
                    <span className={"gpush-kind" + (b.kind === "new" ? " is-new" : b.kind === "diverged" ? " is-warn" : b.kind === "behind" ? " is-none" : "")}>{b.kind === "diverged" && <Ic n="conflict" s={11}/>}{b.kind}</span>
                  </div>
                );
              })}
            </div>
          </section>
          {!send.length && <div className="gpush-empty" role="status">Nothing to push. Tick a bookmark, or push @ as a new one.</div>}
        </div>
        <div className="gpush-ft">
          <code className="gpush-cmd">{cmd || "jj git push"}</code>
          <div className="gpush-btns"><span className="gpush-hint">Checked with <code>--dry-run</code></span><button className="rsd-btn">Cancel</button>
            <button className="rsd-btn primary" disabled={!send.length} onClick={() => showToast(<>Pushed {send.length} bookmarks to origin</>, { action: "Undo" })}>Push</button></div>
        </div>
      </div>
    </WF>
  );
}
function PushSimpleScene() {
  const [geo, setGeo] = useState({ x: 24, y: 20, w: 620 });
  return <div className="fs-p7stage"><PushSimple geo={geo} setGeo={setGeo}/>
    <ul className="rs-legend fs-p7legend">
      <li><b>test</b> — new: nothing on origin yet. Not ticked, because bare <code>jj git push</code> leaves new bookmarks out; tick it and <code>--bookmark</code> tracks it. No Track button, no refusal.</li>
      <li><b>main</b> — origin has a <code>main</code> you don’t track, and yours is ahead of it (the usual state after <code>jj git init --colocate</code>). Not ticked either, for the same reason; tick it and Zanshin tracks it first, then pushes — the command shows both.</li>
      <li><b>Chips</b> — point at one: its tooltip says in plain words what it picks, then the command.</li>
      <li><b>docs</b> — origin’s is ahead: tracking would move yours forward and push nothing, so the row asks.</li>
      <li><b>fix</b> — both moved: tracking leaves your bookmark conflicted, so the row asks — bring origin’s in, or push yours under another name.</li>
    </ul>
  </div>;
}

// ------------------------------------------------------------ page
function App() {
  const [theme, setTheme] = useState("dark");
  const [force, setForce] = useState(true);
  const [view, setView] = useState("flat");
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  return (
    <div className="xs-win fs-win">
      <header className="xs-head">
        <div><b>Feedback Study</b> — the design round for Ralph’s feedback list of 2026-11-26: a tag circle on the card and
          conflicts in the file list (Story 10.51), Discard (10.53), dialogs you can see past (11.31), the tooltip timing (11.32) and
          toasts you notice.
          Approved by Ralph on 2026-11-26, open questions included (sync #35).</div>
        <Seg value={theme} set={setTheme} label="Theme" opts={[["dark", "Night"], ["light", "Paper"]]}/>
      </header>

      <section>
        <h2>1 · A tag circle on the card <span className="xs-tag">10.51 · DS ChangeCard</span></h2>
        <p className="xs-note">The tag circle mirrors the bookmark circle: the same 20 px round button, card fill and ring, a tag glyph,
          on the bottom edge at the right — exactly where the tag pill sits once there is a tag, so the line to the parent stays free.
          It shows only while the pointer or the keyboard is on a card that has no tag. Its tooltip reads “Add a tag”; a click opens the
          tag popover with Create tag here… and Move existing here…. A card with a tag keeps its pill and has no circle.</p>
        <div className="fs-forcebar"><label><input type="checkbox" checked={force} onChange={(e) => setForce(e.target.checked)}/> Pretend the pointer is on every card</label></div>
        <CardsScene force={force}/>
      </section>

      <section>
        <h2>2 · Conflicts in the file list <span className="xs-tag">10.51 · DS FileRow</span></h2>
        <p className="xs-note">A conflicted file shows the conflict glyph after its name (and after its quiet word, such as “new”), in the
          colour of the header’s Conflict flag. Its tooltip and VoiceOver add “conflict”. In the tree, every folder on the way to a
          conflicted file shows the glyph too, so a closed folder still tells you. Viewed dims the name, never the glyph.</p>
        <div className="fs-flagline"><span className="fs-flag"><Ic n="conflict" s={12}/>Conflict</span><span className="xs-dim">the header’s flag, for the colour</span>
          <Seg value={view} set={setView} label="File list" opts={[["flat", "Flat"], ["tree", "Tree"]]}/></div>
        <FilesPane view={view}/>
      </section>

      <section>
        <h2>3 · Discard <span className="xs-tag">10.53 · composer</span></h2>
        <p className="xs-note">Discard sits in the composer’s footer, left of the run button, because it acts on the same picks. It is the
          danger button — quiet until the pointer is on it, then red — so it never competes with the gold Commit or Split. It shows only
          while something is picked. Pointing at it, or focusing it, turns the preview and the command line to what it does
          (<code>jj restore</code>, with <code>-c &lt;id&gt;</code> below @). There is no confirmation: the toast says what went and offers Undo.</p>
        <DiscardLab/>
      </section>

      <section className="fs-wide">
        <h2>4 · Dialogs you can see past <span className="xs-tag">11.31 · DS Dialog, Popover, Window</span></h2>
        <p className="xs-note"><b>4a · Sheets that stay sheets</b> — the delete confirmations — keep their dim but lose the blur, in both
          themes (<code>--scrim-blur: none</code>). The graph behind stays readable.</p>
        <ScrimPair/>
        <p className="xs-note fs-gap"><b>4b · Names in a popover at the card.</b> Create bookmark here…, Create tag here…, Rename…, Move to…
          and Move existing here… open beside the card, at the height of the chip or circle they came from, in the menu material — never
          over the card itself, and flipped to the left near the window edge. Nothing is dimmed. ↩ confirms; Esc or a click outside
          cancels. The field keeps its checks (10.46). Started from the Bookmarks list, the popover sits beside the row; started from the
          menu bar, beside the selected card. Type in the fields.</p>
        <PopScene/>
        <p className="xs-note fs-gap"><b>4c · Push in a window of its own.</b> The sheet’s content moves into a dialog window of the project
          window. It opens 560 wide with its height following the list, and it can be resized like Settings (minimum 560 × 360, zoom
          active): wider shows long bookmark names whole and the command on fewer lines. It keeps the size you gave it and opens on the
          project window’s display (11.33). The red button, Esc and ⌘W cancel; ↩ pushes. It is not modal — drag it by its header, pull
          its edges, keep working in the graph. One Push window per project window; Push… again brings it to the front. After a push it
          closes and the result shows as a toast in the project window.</p>
        <PushScene/>
      </section>

      <section>
        <h2>5 · Tooltip timing <span className="xs-tag">11.32 · Settings › General › Appearance</span></h2>
        <p className="xs-note">Two rows at the end of Appearance. A tooltip waits “Show tooltips after” before it shows and goes away after
          “Hide tooltips after”, even while the pointer stays; it shows again once the pointer has left the control and comes back.
          Within 600 ms of one closing, the next shows at once, as today.</p>
        <TooltipLab/>
      </section>

      <section className="fs-wide">
        <h2>6 · Toasts you notice <span className="xs-tag">DS Toast · 11.30</span></h2>
        <p className="xs-note">Today every toast is the same neutral glass; only the small glyph is amber or red. Proposed: a warn toast
          takes the warn colour (<code>--warn</code>, amber) as a tint and an edge, an error toast the red one (<code>--rem</code>); success
          stays neutral. Not gold: gold means @ and the one button to press, so a gold toast would read as an action — amber sits right
          next to it and keeps its own meaning. Timing: success and refusals hide after 6.5 s (paused while the pointer is on them); a
          toast that carries jj’s warnings, and an error, stay until × or their action — a newer toast never pushes them away. They
          stack bottom centre, the newest lowest; three show, older ones wait behind “N more”; from two on, “Dismiss all” clears them.
          A repeat of the same kind (a second failed fetch) replaces its earlier toast instead of piling up. Success and refusals
          keep one slot below the stack. Undo shows only on the toast whose operation is still the current one, as ⌘Z. Switch
          Night / Paper at the top; “Show” runs one for real.</p>
        <ToastLab/>
      </section>

      <section className="fs-wide">
        <h2>7 · Push without thinking about tracking <span className="xs-tag">11.34 · DS PushDialog · changes sync #19</span></h2>
        <p className="xs-note">Today a new bookmark shows “Refusing to create new remote bookmark … Run <code>jj bookmark track</code>” and a
          Track button while “As jj git push” is chosen, and nothing once you tick it: the row shows two different dry runs. Bare
          <code> jj git push</code> never creates a remote bookmark, but <code>jj git push --bookmark</code> tracks a new one by itself.
          Proposed: “As jj git push” stays exactly what bare <code>jj git push</code> sends. Every other row you tick just pushes, and
          tracking happens where it is safe, without a word. A row asks only when origin already has a different bookmark of that
          name. Tick rows to see the command.</p>
        <p className="xs-note"><b>Tooltips that name a command</b> say first, in plain words, what the control does, then the command —
          never the label again, never a flag alone (today “Tracked” shows “Tracked <code>--tracked</code>”). This is a rule for
          every tooltip, not only these four; Story 11.35 applies it to the rest of the app.</p>
        <PushSimpleScene/>
      </section>

      <section className="xs-open">
        <h2>Open questions — decided as proposed</h2>
        <ol>
          <li><b>Discard without a confirmation?</b> Proposal: yes — the toast offers Undo, and the operation log keeps the old content.</li>
          <li><b>Name popover: a Create button, or only ↩?</b> Proposal: a small button too, for the mouse.</li>
          <li><b>Refusals hide, warnings stay?</b> Proposal: a refusal (nothing happened, you are looking at it) hides like success;
            only toasts with jj’s warnings and errors stay, as Story 11.30 already says for the warnings.</li>
          <li><b>Three toasts before “N more”?</b> Proposal: three — more covers the graph’s bottom edge.</li>
          <li><b>Hide tooltips after 5 s</b> by default? IntelliJ hides after about 10 s; 5 s keeps the list calm.</li>
          <li><b>The scrim’s dim</b> stays as it is today (Night 48 %, Paper 18 %), only the blur goes.</li>
        </ol>
        <p className="xs-note fs-gap">Agreed by Ralph on 2026-11-26 with the proposals above. New with section 7:</p>
        <ol>
          <li><b>A diverged name: two choices or one?</b> Proposal: two — “Bring it in” when it is the same branch, “Rename mine…” when
            the name clash is an accident.</li>
        </ol>
      </section>
      <Toast/>
    </div>
  );
}

ReactDOM.createRoot(document.getElementById("root")).render(<App/>);
})();
