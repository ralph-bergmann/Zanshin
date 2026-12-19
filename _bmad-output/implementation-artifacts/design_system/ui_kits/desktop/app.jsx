// App — repository state and jj operations (new · edit · describe · squash · revert · abandon · commit · split · rebase by drag · undo),
// direct manipulation (drag a change, bookmark, file or hunk onto a change), calm scrolling, and the floating composition.
(() => {
const { AtPill, Menu, DropMenu, DragGhost, Toast, ChangeId, RevsetDialog, PushDialog, Window, ResizeEdge, HatchSwatch, ImmutablePage } = window.ZanshinDesignSystem_a33847;
const Swatch = HatchSwatch || (() => null);
// Settings › Project › Immutable commits starts at jj's default: builtin_immutable_heads()
const IMM0 = { ...((ImmutablePage && ImmutablePage.defaults) || { trunk: true, tags: true, remoteBookmarks: true, remoteTags: true, others: false, bookmarks: [], custom: "" }) };
// TOP = --chrome-top: the bar 12 from the top, centred on the traffic lights moved to y 34 (34 + 22 + 12)
const EDGE = 12, TOP = 68, RAIL_R = 76, PANEL_W = 300, DETAIL_W = 460, MINI = 146, DROP_GAP = 8;
const s8 = (id) => id.slice(0, 8);
const short = (name) => { const m = name.match(/[A-Z][A-Z0-9]+-\d+/); return m ? m[0] : name.split("/").pop(); };

// Settings › General (sync #21). Density: [card compact, card detailed, gap x, gap y] — components/density.css.
// Zoom: the steps of Zoom In ⌘+ · Zoom Out ⌘− · Actual Size ⌘0.
const ZK_DENSITY = { compact: [40, 62, 56, 48], balanced: [44, 68, 62, 54], comfy: [48, 74, 68, 60] };
const ZK_ZOOM_STEPS = [90, 100, 110, 125, 150];
window.ZK_ZOOM_STEPS = ZK_ZOOM_STEPS;
// The kit zooms the page with CSS zoom; the browser then reports rects and pointer positions in zoomed pixels while CSS
// keeps unzoomed ones, so these divide them back — kit plumbing only (the app scales its views' pixel ratio instead).
(() => {
  if (window.__zsZoomPatched) return; window.__zsZoomPatched = true; // the kit page runs this file twice: in _ds_bundle.js, then from source
  const k = () => window.__zsZoom || 1;
  const rect = Element.prototype.getBoundingClientRect;
  Element.prototype.getBoundingClientRect = function () { const r = rect.call(this), z = k(); return z === 1 ? r : new DOMRect(r.x / z, r.y / z, r.width / z, r.height / z); };
  for (const p of ["clientX", "clientY", "pageX", "pageY", "x", "y"]) {
    const d = Object.getOwnPropertyDescriptor(MouseEvent.prototype, p);
    Object.defineProperty(MouseEvent.prototype, p, { configurable: true, get() { return d.get.call(this) / k(); } });
  }
  const at = Document.prototype.elementFromPoint, all = Document.prototype.elementsFromPoint;
  Document.prototype.elementFromPoint = function (x, y) { return at.call(this, x * k(), y * k()); };
  Document.prototype.elementsFromPoint = function (x, y) { return all.call(this, x * k(), y * k()); };
})();

function zkNewId(taken) { const a = "kmnopqrstuvwxyz"; let s; do { s = ""; for (let i = 0; i < 8; i++) s += a[Math.floor(Math.random() * a.length)]; } while (taken.has(s)); return s; }
const hex = () => Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, "0");

// ---------- pure graph operations ----------
const P = (c) => [...c.parents, ...c.gapParents];
const O = {
  desc(cs, id) { const s = new Set(), st = [id]; while (st.length) { const x = st.pop(); cs.forEach((c) => { if (P(c).includes(x) && !s.has(c.id)) { s.add(c.id); st.push(c.id); } }); } return s; },
  anc(cs, id) { const by = new Map(cs.map((c) => [c.id, c])), s = new Set(), st = [id]; while (st.length) { const c = by.get(st.pop()); if (!c) continue; P(c).forEach((p) => { if (!s.has(p)) { s.add(p); st.push(p); } }); } return s; },
  // take A out of its chain: its children inherit its parents
  lift(cs, id) {
    const A = cs.find((c) => c.id === id);
    return cs.map((c) => {
      if (c.id === id) return c;
      if (c.parents.includes(id)) return { ...c, parents: [...new Set(c.parents.flatMap((p) => p === id ? A.parents : [p]))], gapParents: [...new Set([...c.gapParents, ...A.gapParents])] };
      if (c.gapParents.includes(id)) return { ...c, gapParents: [...new Set(c.gapParents.flatMap((p) => p === id ? P(A) : [p]))] };
      return c;
    });
  },
  // the children of id go on top of `to` instead, the ones behind a gap too (jj's -A)
  after: (cs, id, to) => cs.map((c) => P(c).includes(id) ? { ...c, parents: c.parents.map((x) => x === id ? to : x), gapParents: c.gapParents.map((x) => x === id ? to : x) } : c),
  set: (cs, id, patch) => cs.map((c) => c.id === id ? { ...c, ...patch } : c),
  takeHunks(files, ids) { const set = new Set(ids); return files.map((f) => ({ ...f, hunks: f.hunks.filter((h) => !set.has(h.id)) })).filter((f) => f.hunks.length); },
  pickHunks(files, ids) { const set = new Set(ids); return files.map((f) => ({ ...f, hunks: f.hunks.filter((h) => set.has(h.id)) })).filter((f) => f.hunks.length); },
  mergeFiles(a, b) { const out = a.map((f) => ({ ...f, hunks: f.hunks.slice() })); b.forEach((f) => { const t = out.find((x) => x.path === f.path); if (t) t.hunks = [...t.hunks, ...f.hunks]; else out.push({ ...f, hunks: f.hunks.slice() }); }); return out; },
};

// the inverse of a diff (jj revert): + and − swap, added and deleted files swap; within a run removals stay ahead of additions;
// a changed word's delimiters follow its line ({+…+} ↔ [-…-])
const zkInvLines = (lines) => {
  const out = []; let run = [];
  const flush = () => { out.push(...run.filter((l) => l[0] === "-"), ...run.filter((l) => l[0] === "+")); run = []; };
  lines.forEach((l) => { const s = l[0] === "+" ? "-" + l.slice(1).replace(/\{\+/g, "[-").replace(/\+\}/g, "-]") : l[0] === "-" ? "+" + l.slice(1).replace(/\[-/g, "{+").replace(/-\]/g, "+}") : l; if (s[0] === "+" || s[0] === "-") run.push(s); else { flush(); out.push(s); } });
  flush(); return out;
};
const zkInvert = (files, tag) => files.map((f) => ({ ...f, status: f.status === "A" ? "D" : f.status === "D" ? "A" : f.status,
  hunks: f.hunks.map((h) => ({ ...h, id: h.id + tag, oldStart: h.newStart, newStart: h.oldStart, lines: zkInvLines(h.lines) })) }));

// what can happen when something is dropped on a change — only what makes sense, most likely first
function zkDropActions(p, tid, cs) {
  const M = new Map(cs.map((c) => [c.id, c])), T = M.get(tid);
  if (!T) return [];
  const b = s8(tid);
  if (p.kind === "change") {
    const A = M.get(p.id); if (!A || A.id === tid) return [];
    const a = s8(A.id), desc = O.desc(cs, A.id), anc = O.anc(cs, A.id), isDesc = desc.has(tid), isAnc = anc.has(tid);
    const onParent = A.parents.length === 1 && A.parents[0] === tid, onChild = T.parents.length === 1 && T.parents[0] === A.id;
    const mutA = !A.immutable, mutT = !T.immutable, kidsMut = cs.every((c) => !P(c).includes(tid) || c.id === A.id || !c.immutable);
    const out = [];
    if (mutA && !isDesc && !onParent) out.push({ id: "onto", group: "move", icon: "move-onto", label: "Move here", hint: "rebase -s", cmd: `jj rebase -s ${a} -o ${b}` });
    if (mutA && desc.size && !isDesc && !onParent) out.push({ id: "only", group: "move", icon: "move-only", label: "Move only this change", hint: "rebase -r", cmd: `jj rebase -r ${a} -o ${b}` });
    if (mutA && kidsMut && !onParent) out.push({ id: "after", group: "place", icon: "insert-after", label: "Insert after", hint: "rebase -A", cmd: `jj rebase -r ${a} -A ${b}` });
    if (mutA && mutT && !onChild) out.push({ id: "before", group: "place", icon: "insert-before", label: "Insert before", hint: "rebase -B", cmd: `jj rebase -r ${a} -B ${b}` });
    if (mutA && mutT) out.push({ id: "squash", group: "combine", icon: "squash-into", label: "Squash into this change", hint: "squash", cmd: `jj squash --from ${a} --into ${b}` });
    if (!isDesc && !isAnc) out.push({ id: "merge", group: "combine", icon: "merge-new", label: "New merge change", hint: "new", cmd: `jj new ${b} ${a}` });
    out.push({ id: "dup", group: "copy", icon: "duplicate", label: "Duplicate here", hint: "duplicate", cmd: `jj duplicate ${a} -o ${b}` });
    return out;
  }
  if (p.kind === "bookmark") {
    if (tid === p.from) return [];
    const fwd = O.desc(cs, p.from).has(tid);
    return [{ id: "bm", group: "move", icon: "bookmark", label: "Move " + short(p.name) + " here", hint: fwd ? "bookmark move" : undefined, note: fwd ? undefined : "backwards", warning: fwd ? undefined : "The bookmark leaves commits behind.", cmd: `jj bookmark move ${p.name} --to ${b}` }];
  }
  if (p.kind === "diff") {
    if (tid === p.from || T.immutable) return [];
    const a = s8(p.from), paths = p.whole ? " " + p.files.map((f) => f.path).join(" ") : " -i";
    const out = [{ id: "into", group: "move", icon: "squash-into", label: "Move into this change", hint: "squash", cmd: `jj squash --from ${a} --into ${b}${paths}` }];
    if (cs.every((c) => !P(c).includes(tid) || !c.immutable)) out.push({ id: "after", group: "place", icon: "insert-after", label: "Into a new change after", hint: "split -A", cmd: `jj split -r ${a} -A ${b}${paths}` });
    out.push({ id: "before", group: "place", icon: "insert-before", label: "Into a new change before", hint: "split -B", cmd: `jj split -r ${a} -B ${b}${paths}` });
    return out;
  }
  return [];
}

// git: git's words as a whole row of the bell's list. No <code>: that would stay semibold after the message was seen
function ZKToastText({ text }) {
  return <>{text.map((s, i) => typeof s === "string" ? <React.Fragment key={i}>{s}</React.Fragment> : s.id ? <ChangeId key={i} {...s} length={8}/> : s.git ? <span key={i} style={{ fontFamily: "var(--font-mono)", fontSize: "var(--fs-id)" }}>{s.git}</span> : <code key={i}>{s.mono}</code>)}</>;
}

// one toast with its own time: it goes after --dur-toast-hold (the kit's toasts have one line); the pointer or focus on it pauses the time
function ZKToast({ onGone, ...toast }) {
  const el = React.useRef(null), t = React.useRef(0), left = React.useRef(window.zkMs("--dur-toast-hold", 6500)), since = React.useRef(0), gone = React.useRef(onGone);
  gone.current = onGone;
  const run = () => { if (t.current || el.current.matches(":hover,:focus-within")) return; since.current = Date.now(); t.current = setTimeout(() => gone.current(), left.current); };
  const pause = () => { if (!t.current) return; clearTimeout(t.current); t.current = 0; left.current -= Date.now() - since.current; };
  React.useEffect(() => { run(); return pause; }, []);
  return <div ref={el} onMouseEnter={pause} onMouseLeave={run} onFocus={pause} onBlur={() => setTimeout(() => el.current && run())}><Toast {...toast}/></div>;
}
// what the bell holds when the kit opens: a failure, a warning and a success of earlier
const ZK_MSGS = [
  { n: -1, tone: "error", text: [{ git: "fatal: unable to access 'https://example.com/a/b.git/': Could not resolve host: example.com" }], when: "12 min ago", isNew: true },
  { n: -2, tone: "warn", text: ["Pushed 3 bookmarks to origin · Skipped signing 6 immutable commits · Bookmark main is already up to date on upstream"], when: "1 h ago", isNew: true },
  { n: -3, text: ["Fetched from origin"], when: "1 h ago" },
];

function ZKApp() {
  const D = window.ZK_DATA;
  const URLQ = new URLSearchParams(location.search);
  // what is immutable comes from Settings › Project (History › Trunk, Immutable commits) — immutable.js evaluates it, the cards re-hatch at once
  const [imm, setImm] = React.useState(IMM0);
  const [trunk, setTrunk] = React.useState("main");
  // the prefixes again: other sample data served in place of data.js (the preview film) brings none
  const [repo, setRepo] = React.useState(() => ({ changes: window.ZK_IMM.apply(window.zkPrefixes(D.changes), IMM0, "main", D.me), wc: D.wc, ops: D.OPS, opCount: D.opCount }));
  const [hist, setHist] = React.useState([]), [fut, setFut] = React.useState([]);
  const [sel, setSel] = React.useState(null);
  const [editing, setEditing] = React.useState(false);
  const [hover, setHover] = React.useState(null), [peek, setPeek] = React.useState(null);
  const [expanded, setExpanded] = React.useState([]);
  const [opts, setOpts] = React.useState({ layout: "free", detailed: true, stacks: true, cardW: 240 });
  const [prefs, setPrefs] = React.useState({ theme: ({ light: "paper", dark: "night" })[URLQ.get("theme")] || URLQ.get("theme") || "night", density: "compact", autoHide: true, diffMode: "unified", accent: URLQ.get("accentMode") || "macos" });
  // the macOS choice (System Settings › Appearance › Color) — the kit simulates it with ?accent=blue|purple|pink|red|orange|yellow|green|graphite (default: Multicolour)
  const SYS_ACCENT = URLQ.get("accent") || "multicolor";
  const [menu, setMenu] = React.useState(null);
  const [pinned, setPinned0] = React.useState(null);
  // every message, newest first; up: its toast shows · isNew: not seen yet · op: the operation its Undo takes back. Once the list closes, all are seen
  const [msgs, setMsgs] = React.useState(ZK_MSGS);
  const setPinned = (id) => { if (pinned === "notifications") setMsgs((m) => m.map((x) => ({ ...x, isNew: false }))); setPinned0(id); };
  // the inspector's and the panels' widths — resizable at their edge toward the graph (ResizeEdge), remembered app-wide
  const zkLS = (k, d) => { try { const v = +localStorage.getItem(k); return v > 0 ? v : d; } catch (e) { return d; } };
  const [insW, setInsW0] = React.useState(() => zkLS("zk-inspector-w", DETAIL_W)), [panW, setPanW0] = React.useState(() => zkLS("zk-panel-w", PANEL_W));
  const setInsW = (v) => { setInsW0(v); try { localStorage.setItem("zk-inspector-w", String(v)); } catch (e) { /* storage off */ } };
  const setPanW = (v) => { setPanW0(v); try { localStorage.setItem("zk-panel-w", String(v)); } catch (e) { /* storage off */ } };
  const [vw, setVw] = React.useState(window.innerWidth);
  React.useEffect(() => { const r = () => setVw(window.innerWidth); window.addEventListener("resize", r); return () => window.removeEventListener("resize", r); }, []);
  const [revset, setRevset] = React.useState("default");
  const [home, setHome] = React.useState("default");          // the default search — first in the search menu, ✕ returns to it
  const [configs, setConfigs] = React.useState(D.CONFIGS);
  const [cfgDlg, setCfgDlg] = React.useState(null);            // { draft, sel, home } while "jj log Configurations" is open
  const [goPend, setGoPend] = React.useState(null);
  const [tree, setTree] = React.useState(D.HOME_TREE);
  const [activeId, setActiveId] = React.useState(D.activeProjectId);
  // Settings and Projects are windows of their own; `key` is the key window — the others are inactive (tokens/inactive.css)
  const [projectsOpen, setProjectsOpen] = React.useState(URLQ.has("projects"));
  const [settingsOpen, setSettingsOpen] = React.useState(URLQ.has("settings"));
  const [setTab, setSetTab] = React.useState(/^(project|immutable)$/.test(URLQ.get("settings") || "") ? "project" : "general");
  const [setPage, setSetPage] = React.useState(URLQ.get("settings") === "immutable" ? "immutable" : null);   // a page inside the Project tab
  const [key, setKey] = React.useState(URLQ.has("settings") ? "settings" : URLQ.has("projects") ? "projects" : "project");
  const [push, setPush] = React.useState(null);
  // every row that shows ⌘, (Zanshin menu, project menu, the Projects sidebar) and ⌘, itself → the tab shown last, never switched ·
  // "Project Settings…" → Project · "Appearance, diffs and more" → General (those two show no ⌘,) · no project + Project last → General
  // page: open a page of the tab (the card menu's Immutable commits…); undefined leaves the window as it is
  const openSettings = (tab, page) => { if (tab === "general" || tab === "project") setSetTab(tab); if (page !== undefined) setSetPage(page); setSettingsOpen(true); setKey("settings"); };
  // ⌘W / the red button on the key window. Configurations asks first when dirty; the project window closes the project and shows Projects
  // (the start window — the kit keeps the graph behind it); Settings and Projects just close
  const closeWindow = (w) => {
    if (w === "configs") { setCfgDlg((d) => (d && (d.draft !== configs || d.home !== home) ? { ...d, ask: true } : null)); if (!(cfgDlg && (cfgDlg.draft !== configs || cfgDlg.home !== home))) setKey("project"); return; }
    if (w === "push") { setPush(null); setKey("project"); return; }
    if (w === "project") { setCfgDlg(null); setPush(null); setProjectsOpen(true); setKey("projects"); return; }
    if (w === "settings") { setSettingsOpen(false); setSetPage(null); } if (w === "projects") setProjectsOpen(false); setKey(w === "settings" && projectsOpen ? "projects" : "project");
  };
  const [cfgPos, setCfgPos] = React.useState({ x: 150, y: 96 });   // remembered while the kit runs, like the window's frame
  const dragWin = (e, pos, set) => {
    if (!e.target.closest('[data-drag="window"]') || e.target.closest("button,input")) return;
    const sx = e.clientX - pos.x, sy = e.clientY - pos.y;
    const mv = (ev) => set({ x: ev.clientX - sx, y: Math.max(0, ev.clientY - sy) });
    const up = () => { window.removeEventListener("mousemove", mv); window.removeEventListener("mouseup", up); };
    window.addEventListener("mousemove", mv); window.addEventListener("mouseup", up);
  };
  const [born, setBorn] = React.useState(null), [flash, setFlash] = React.useState([]);
  const [moving, setMoving] = React.useState(false), [calm, setCalm] = React.useState(false);
  const [drag, setDrag] = React.useState(null), [panning, setPanning] = React.useState(false);
  const [view, setView] = React.useState({ top: 0, bottom: 800, left: 0, right: 1280, w: 1280, h: 800 });
  const scRef = React.useRef(null), clickT = React.useRef(0), moveT = React.useRef(0), peekT = React.useRef(0), toastN = React.useRef(0),calmT = React.useRef(0), quiet = React.useRef(0), first = React.useRef(true), justDragged = React.useRef(false);
  const setOpt = (k, v) => setOpts((o) => ({ ...o, [k]: v }));
  const setPref = (k, v) => setPrefs((o) => ({ ...o, [k]: v }));
  React.useEffect(() => { setRepo((r) => { const n = window.ZK_IMM.apply(r.changes, imm, trunk, D.me); return n === r.changes ? r : { ...r, changes: n }; }); }, [repo.changes, imm, trunk]);
  const immInfo = React.useMemo(() => {
    const cs = repo.changes, ev = window.ZK_IMM.evaluate(cs, imm, trunk, D.me);
    return { count: ev.count, heads: ev.heads, unknown: ev.unknown, tags: cs.flatMap((c) => c.tags || []),
      remoteBookmarks: cs.flatMap((c) => c.bookmarks.filter((b) => b.state === "remote").map((b) => b.name)), bookmarks: [...new Set(cs.flatMap((c) => c.bookmarks.map((b) => b.name)))].sort() };
  }, [repo.changes, imm, trunk]);

  // ---- derived graph ----
  // Settings › Density (sync #21): card heights and the gaps between cards — the sets of components/density.css
  const [hC, hD, gx, gy] = ZK_DENSITY[prefs.density] || ZK_DENSITY.compact;
  Object.assign(window.ZK_G, { gapX: gx, gapY: gy });
  const W = opts.cardW, H = opts.detailed ? hD : hC;
  const visibleChanges = React.useMemo(() => {
    if (revset === "default" || revset === "all") return repo.changes;
    const keep = window.zkRevsetMatch(revset, configs, D.me);
    const ids = new Set(repo.changes.filter(keep).map((c) => c.id));
    const by = new Map(repo.changes.map((c) => [c.id, c]));
    const near = (id, seen = new Set()) => { const out = []; const c = by.get(id); if (!c) return out; P(c).forEach((p) => { if (seen.has(p)) return; seen.add(p); if (ids.has(p)) out.push(p); else out.push(...near(p, seen)); }); return out; };
    return repo.changes.filter((c) => ids.has(c.id)).map((c) => { const direct = c.parents.filter((p) => ids.has(p)); const hidden = [...new Set(near(c.id))].filter((p) => !direct.includes(p)); return { ...c, parents: direct, gapParents: hidden, realParents: P(c).length, endBelow: c.endBelow || (!direct.length && !hidden.length && P(c).length > 0) }; });
  }, [repo.changes, revset, configs]);
  const nodes = React.useMemo(() => window.zkFold(visibleChanges, repo.wc, opts.stacks, expanded), [visibleChanges, repo.wc, opts.stacks, expanded]);
  const L = React.useMemo(() => window.zkLayout(nodes, W, H, opts.layout), [nodes, W, H, opts.layout, gx, gy]);
  const byId = (id) => repo.changes.find((c) => c.id === id), cidOf = (id) => window.zkCid(byId(id));
  const selected = sel ? byId(sel) : null;
  const project = window.zkFlatten(tree, 0, true).map((x) => x.node).find((n) => n.id === activeId) || { name: "—", path: "" };
  const recent = window.zkFlatten(tree, 0, true).map((x) => x.node).filter((n) => n.kind === "project" && n.status !== "missing")
    .sort((a, b) => (a.id === activeId ? -1 : b.id === activeId ? 1 : 0)).slice(0, 5);
  const gaps = nodes.reduce((s, n) => s + n.gapParents.length + (n.endBelow ? 1 : 0), 0);

  React.useEffect(() => { if (first.current) { first.current = false; return; } setMoving(true); clearTimeout(moveT.current); moveT.current = setTimeout(() => setMoving(false), 470); }, [L]);
  React.useEffect(() => {
    const root = document.documentElement;
    if (prefs.theme === "system") { const m = matchMedia("(prefers-color-scheme: dark)"); const f = () => { root.dataset.theme = m.matches ? "night" : "paper"; }; f(); m.addEventListener("change", f); return () => m.removeEventListener("change", f); }
    root.dataset.theme = prefs.theme;
  }, [prefs.theme]);
  React.useEffect(() => { document.documentElement.dataset.density = prefs.density; }, [prefs.density]);
  // Zoom (sync #21): every window scales; the kit scales the page (see ZK_ZOOM_STEPS)
  React.useEffect(() => { const z = (prefs.zoom || 100) / 100; window.__zsZoom = z; document.documentElement.style.zoom = z === 1 ? "" : String(z); }, [prefs.zoom]);
  React.useEffect(() => {
    const k = (e) => {
      if (!(e.metaKey || e.ctrlKey) || e.altKey) return;
      const d = e.key === "=" || e.key === "+" ? 1 : e.key === "-" ? -1 : e.key === "0" ? 0 : null;
      if (d == null) return;
      e.preventDefault();
      setPrefs((p) => ({ ...p, zoom: d === 0 ? 100 : ZK_ZOOM_STEPS[Math.max(0, Math.min(ZK_ZOOM_STEPS.length - 1, ZK_ZOOM_STEPS.indexOf(p.zoom || 100) + d))] }));
    };
    window.addEventListener("keydown", k);
    return () => window.removeEventListener("keydown", k);
  }, []);
  React.useEffect(() => {
    const root = document.documentElement;
    if (prefs.accent === "macos" && SYS_ACCENT !== "multicolor") root.dataset.accent = SYS_ACCENT; else delete root.dataset.accent;
  }, [prefs.accent]);

  // ---- viewport, calm scrolling, @ locator ----
  const insets = { left: pinned ? RAIL_R + panW + EDGE : RAIL_R, right: sel ? insW + EDGE * 2 : MINI + EDGE };
  const measure = () => { const el = scRef.current; if (!el) return; setView({ top: el.scrollTop + TOP, bottom: el.scrollTop + el.clientHeight - EDGE, left: el.scrollLeft + insets.left, right: el.scrollLeft + el.clientWidth - insets.right, w: el.clientWidth, h: el.clientHeight }); };
  React.useEffect(() => { measure(); const ro = new ResizeObserver(measure); ro.observe(scRef.current); return () => ro.disconnect(); }, [sel, pinned]);
  const onScroll = () => {
    measure(); setPeek(null);
    if (!prefs.autoHide || drag || Date.now() < quiet.current) return;
    setCalm(true); clearTimeout(calmT.current); calmT.current = setTimeout(() => setCalm(false), window.zkMs("--delay-calm-return", 650));
  };
  const scrollTo = (id) => {
    const p = L.pos.get(id), el = scRef.current; if (!p || !el) return;
    quiet.current = Date.now() + 700;
    el.scrollTo({ top: Math.max(0, p.y + H / 2 - (TOP + el.clientHeight) / 2), left: Math.max(0, p.x + W / 2 - (insets.left + el.clientWidth - insets.right) / 2), behavior: "smooth" });
  };
  const goTo = (id) => { if (!visibleChanges.some((c) => c.id === id)) setRevset("all"); setGoPend(id); };
  React.useEffect(() => {
    if (!goPend) return;
    if (L.pos.get(goPend)) { setSel(goPend); scrollTo(goPend); setGoPend(null); return; }
    const run = nodes.find((n) => n.stack && n.members.some((m) => m.id === goPend));
    if (run) setExpanded((x) => x.includes(run.members[0].id) ? x : [...x, run.members[0].id]);
  }, [goPend, L]);
  // Edit Configurations… / ⌥⌘L: opens the window or brings it forward with its edits as they are
  const openConfigs = (id) => { setKey("configs"); setCfgDlg((d) => d || { draft: configs, sel: id === "default" || id === "all" || configs.some((c) => c.id === id) ? id : home, home }); };
  const applyConfigs = (d) => { setConfigs(d.draft); setHome(d.home); if (!d.draft.some((c) => c.id === revset) && !(revset === "default" || revset === "all") && !window.zkParseSearch(revset)) setRevset(d.home); };
  const wcPos = L.pos.get(repo.wc);
  const wcDir = !wcPos ? null : wcPos.y + H < view.top + 8 ? "up" : wcPos.y > view.bottom - 8 ? "down" : wcPos.x + W < view.left + 8 ? "left" : wcPos.x > view.right - 8 ? "right" : null;
  React.useEffect(() => { // keep the selected card clear of the inspector
    if (!sel) return; const p = L.pos.get(sel), el = scRef.current; if (!p || !el) return;
    const right = el.scrollLeft + el.clientWidth - insW - EDGE * 2;
    if (p.x + W > right) { quiet.current = Date.now() + 700; el.scrollTo({ left: p.x + W - el.clientWidth + insW + EDGE * 3, behavior: "smooth" }); }
  }, [sel]);

  // ---- operations: every one lands in the op log and can be undone ----
  const commitRepo = (cmd, next, extra = {}) => {
    const changes = window.zkPrefixes(next.changes).map((c) => ({ ...c, merge: c.parents.length > 1 }));
    setHist((h) => [...h.slice(-40), repo]); setFut([]);
    setRepo({ ...next, changes, ops: [{ cmd, when: "just now" }, ...repo.ops], opCount: repo.opCount + 1 });
    // a toast names a change as its card does; one the operation took away keeps the name it had
    if (extra.toast) showToast({ text: extra.toast.map((s) => (s.id ? window.zkCid(changes.find((c) => c.id === s.id) || byId(s.id)) : s)) });
    if (extra.flash) { setFlash(extra.flash); setTimeout(() => setFlash([]), window.zkMs("--dur-flash", 2400)); }
    if (extra.born) { setBorn(extra.born); setTimeout(() => setBorn(null), 700); }
    if (extra.select !== undefined) setSel(extra.select);
  };
  const taken = () => new Set(repo.changes.map((c) => c.id));
  const blank = (id, parents, lane) => ({ id, commit: hex(), parents, gapParents: [], bookmarks: [], author: D.me, description: "", subject: "", date: "now", t: 0, lane, files: [] });
  // moving @ away from an empty, undescribed change that no bookmark points to abandons it — as jj does
  const dropEmptyWc = (cs, wc, nextWc) => { const w = cs.find((c) => c.id === wc); if (!w || w.id === nextWc || w.files.length || w.subject || w.description || w.bookmarks.length || cs.some((c) => P(c).includes(w.id))) return cs; return O.lift(cs, w.id).filter((c) => c.id !== w.id); };

  const newChange = (on = repo.wc, mode = "new") => {
    const p = byId(on); if (!p || (mode !== "new" && mode !== "after" && p.immutable)) return;
    const id = zkNewId(taken()), n = blank(id, mode === "before" ? p.parents.slice() : [on], p.lane);
    let cs = repo.changes;
    if (mode === "after") cs = O.after(cs, on, id);
    if (mode === "before") { n.gapParents = p.gapParents.slice(); cs = O.set(cs, on, { parents: [id], gapParents: [] }); }
    cs = dropEmptyWc([n, ...cs], repo.wc, id);
    commitRepo("new " + (mode === "new" ? "" : mode === "after" ? "-A " : "-B ") + s8(on), { ...repo, changes: cs, wc: id }, { born: id, select: sel ? id : undefined });
  };
  const edit = (id) => { const c = byId(id); if (!c || c.immutable || id === repo.wc) return; commitRepo("edit " + s8(id), { ...repo, changes: dropEmptyWc(repo.changes, repo.wc, id), wc: id }, { flash: [id] }); };
  const describe = (id, s, b) => commitRepo('describe -m "' + s.trim().slice(0, 28) + (s.trim().length > 28 ? "…" : "") + '"', { ...repo, changes: O.set(repo.changes, id, { subject: s.trim(), description: b.trim() }) });
  const abandon = (id) => {
    const c = byId(id); if (!c || c.immutable) return;
    let cs = O.lift(repo.changes, id).filter((x) => x.id !== id), wc = repo.wc, born;
    if (id === repo.wc) { wc = born = zkNewId(taken()); cs = [{ ...blank(wc, c.parents, c.lane), gapParents: c.gapParents }, ...cs]; }
    commitRepo("abandon " + s8(id), { ...repo, changes: cs, wc }, { toast: ["Abandoned ", { id }], select: null, born });
  };
  // jj revert -r <change> -B @ — for a change in @'s history that changes something, immutable ones included (pushed history can't be
  // abandoned): a new change with the inverse diff slots in between @ and its parents; @ keeps its own diff on top and stays @
  const revertWhy = (id) => {
    if (id === repo.wc) return "The revert lands below @ — @ itself can’t be reverted";
    if (!O.anc(repo.changes, repo.wc).has(id)) return "The revert lands below @ — only changes in @’s history";
    const c = byId(id); if (!c || !c.files.length) return "Nothing to revert — the change is empty";
    return null;
  };
  const revert = (id) => {
    if (revertWhy(id)) return;
    const s = byId(id), w = byId(repo.wc), nid = zkNewId(taken());
    const n = { ...blank(nid, w.parents.slice(), w.lane), gapParents: w.gapParents.slice(), subject: 'Revert "' + (s.subject || "") + '"', description: "This reverts commit " + s.commit + ".", files: zkInvert(s.files, "r" + nid.slice(0, 3)) };
    const cs = O.set([n, ...repo.changes], repo.wc, { parents: [nid], gapParents: [] });
    commitRepo("revert -r " + s8(id) + " -B @", { ...repo, changes: cs }, { born: nid, toast: ["Reverted ", { id }, " — ", { id: nid }, " undoes it"], select: sel ? nid : undefined });
  };
  // the source goes, as in jj: the target takes a description only the source has, the source's bookmarks move to its parent, and a squashed
  // @ starts anew on the same parents; `what` names dragged files, for the toast
  // shortcut: where both have a description the target's stays, until the kit has the editor jj opens for the two
  // shortcut: a merge's bookmarks move to its first parent only, until the kit can show the conflicted bookmark jj makes of two
  const squashInto = (id, tid, cmd, what) => {
    const c = byId(id), t = byId(tid); if (!c || !t || c.immutable || t.immutable) return;
    const up = byId(P(c)[0]), said = t.subject || t.description ? t : c, rewritten = O.anc(repo.changes, id).has(tid);
    // one change further back a pushed bookmark is one less ahead of its remote; none ahead, it diverges where the squash rewrites the parent
    const back = (b) => {
      if (b.state !== "synced" && b.state !== "ahead") return b;
      const n = b.state === "ahead" ? (b.ahead || 1) - 1 : -1;
      return n > 0 ? { ...b, ahead: n } : { ...b, state: rewritten ? "diverged" : n ? "behind" : "synced" };
    };
    let cs = O.lift(repo.changes, id).filter((x) => x.id !== id), wc = repo.wc, born;
    cs = O.set(cs, tid, { files: O.mergeFiles(t.files, c.files), subject: said.subject, description: said.description });
    if (c.bookmarks.length) cs = O.set(cs, up.id, { bookmarks: [...up.bookmarks, ...c.bookmarks.map(back)] });
    if (id === wc) { wc = born = zkNewId(taken()); cs = [{ ...blank(wc, c.parents, c.lane), gapParents: c.gapParents }, ...cs]; }
    if (sel === id) setEditing(false);
    commitRepo(cmd || "squash -r " + s8(id), { ...repo, changes: cs, wc }, { toast: what ? ["Moved " + what + " into ", { id: tid }] : ["Squashed ", { id }, " into ", { id: tid }], flash: [tid], born, select: sel === id ? born || tid : sel });
  };
  const commitWc = (ids, msg) => {
    const c = byId(repo.wc), nid = zkNewId(taken());
    const [subject, ...rest] = (msg || "").split("\n");
    let cs = O.set(repo.changes, c.id, { files: O.pickHunks(c.files, ids), subject: msg ? subject.trim() : c.subject, description: msg ? rest.join("\n").trim() : c.description, date: "now" });
    cs = [blank(nid, [c.id], c.lane), ...cs]; cs = O.set(cs, nid, { files: O.takeHunks(c.files, ids) });
    commitRepo("commit" + (msg ? ' -m "' + subject.trim() + '"' : ""), { ...repo, changes: cs, wc: nid }, { born: nid, select: nid, toast: ["Committed ", { id: c.id }, msg ? " · “" + subject.trim() + "”" : ""] });
  };
  const split = (id, ids, msg) => {
    const c = byId(id), nid = zkNewId(taken());
    const [subject, ...rest] = (msg || "").split("\n");
    let cs = O.set(O.after(repo.changes, id, nid), id, { files: O.pickHunks(c.files, ids), subject: msg ? subject.trim() : c.subject, description: msg ? rest.join("\n").trim() : c.description });
    cs = [{ ...blank(nid, [id], c.lane), author: c.author, subject: c.subject, description: c.description, date: c.date, t: c.t, files: O.takeHunks(c.files, ids) }, ...cs];
    commitRepo("split -r " + s8(id), { ...repo, changes: cs }, { born: nid, select: id, toast: ["Split ", { id }, " — the rest is now ", { id: nid }] });
  };
  const applyDrop = (p, tid, act) => {
    const cs0 = repo.changes, T = byId(tid);
    if (p.kind === "change") {
      const A = byId(p.id), id = A.id;
      if (act.id === "squash") return squashInto(id, tid, act.cmd.slice(3));
      let cs = cs0, extra = { flash: [id] }, wc = repo.wc;
      const moved = (verb, how) => ({ toast: [verb + " ", { id }, how, { id: tid }] });
      if (act.id === "onto") { cs = O.set(cs, id, { parents: [tid], gapParents: [], lane: T.lane }); extra = { ...extra, ...moved("Moved", " onto ") }; }
      if (act.id === "only") { cs = O.set(O.lift(cs, id), id, { parents: [tid], gapParents: [], lane: T.lane }); extra = { ...extra, ...moved("Moved", " onto ") }; }
      if (act.id === "after") { cs = O.set(O.after(O.lift(cs, id), tid, id), id, { parents: [tid], gapParents: [], lane: T.lane }); extra = { ...extra, ...moved("Inserted", " after ") }; }
      if (act.id === "before") { cs = O.lift(cs, id); const t2 = cs.find((c) => c.id === tid); cs = O.set(O.set(cs, id, { parents: t2.parents.slice(), gapParents: t2.gapParents.slice(), lane: T.lane }), tid, { parents: [id], gapParents: [] }); extra = { ...extra, ...moved("Inserted", " before ") }; }
      if (act.id === "merge") { const nid = zkNewId(taken()); cs = dropEmptyWc([blank(nid, [tid, id], T.lane), ...cs], repo.wc, nid); wc = nid; setEditing(false); extra = { born: nid, select: sel ? nid : undefined, toast: ["Merged ", { id }, " and ", { id: tid }, " in a new change"] }; }
      if (act.id === "dup") { const nid = zkNewId(taken()); cs = [{ ...blank(nid, [tid], T.lane), author: A.author, subject: A.subject, description: A.description, conflict: A.conflict, files: A.files.map((f) => ({ ...f, hunks: f.hunks.map((h) => ({ ...h, id: h.id + "d" + nid.slice(0, 3) })) })) }, ...cs]; extra = { born: nid, toast: ["Duplicated ", { id }, " onto ", { id: tid }] }; }
      return commitRepo(act.cmd.slice(3), { ...repo, changes: cs, wc }, extra);
    }
    if (p.kind === "bookmark") {
      const bm = byId(p.from).bookmarks.find((b) => b.name === p.name);
      let cs = O.set(cs0, p.from, { bookmarks: byId(p.from).bookmarks.filter((b) => b.name !== p.name) });
      cs = O.set(cs, tid, { bookmarks: [...T.bookmarks, { ...bm, state: bm.state === "synced" ? "ahead" : bm.state }] });
      return commitRepo(act.cmd.slice(3), { ...repo, changes: cs }, { flash: [tid], toast: ["Moved ", { mono: short(p.name) }, " to ", { id: tid }] });
    }
    if (p.kind === "diff") {
      const A = byId(p.from), part = O.pickHunks(A.files, p.hunkIds), left = O.takeHunks(A.files, p.hunkIds);
      if (act.id === "into" && !left.length) return squashInto(A.id, tid, act.cmd.slice(3), p.label);
      let cs = O.set(cs0, A.id, { files: left });
      if (act.id === "into") { cs = O.set(cs, tid, { files: O.mergeFiles(T.files, part) }); return commitRepo(act.cmd.slice(3), { ...repo, changes: cs }, { flash: [tid], toast: ["Moved " + p.label + " into ", { id: tid }] }); }
      const nid = zkNewId(taken()), n = { ...blank(nid, act.id === "after" ? [tid] : T.parents.slice(), T.lane), files: part };
      if (act.id === "after") cs = O.after(cs, tid, nid);
      else { n.gapParents = T.gapParents.slice(); cs = O.set(cs, tid, { parents: [nid], gapParents: [] }); }
      return commitRepo(act.cmd.slice(3), { ...repo, changes: [n, ...cs] }, { born: nid, toast: ["Moved " + p.label + " into a new change " + (act.id === "after" ? "after " : "before "), { id: tid }] });
    }
  };
  // the newest three toasts show; the bell keeps every message (sync #43)
  const showToast = (t) => {
    const msg = { ...t, n: ++toastN.current, when: "just now", up: true, isNew: pinned !== "notifications", op: repo.opCount + 1 };
    setMsgs((m) => { let up = 0; return [msg, ...m].map((x) => (x.up && ++up > 3 ? { ...x, up: false } : x)); });
  };
  // × and Undo count as seen; a toast whose time is over does not
  const hideToast = (n, seen) => setMsgs((m) => m.map((x) => (x.n === n ? { ...x, up: false, isNew: x.isNew && !seen } : x)));
  // ⌘Z / Edit › Undo ‹action›: only Zanshin's own last operation, only while it is still the current one; a toast offers Redo (⇧⌘Z).
  // Undoing a push warns as the CLI does. Anything older is the Undo Timeline's job.
  const undo = () => {
    if (!hist.length) return;
    const prev = hist[hist.length - 1], last = repo.ops[0] ? repo.ops[0].cmd : "";
    setHist(hist.slice(0, -1)); setFut((f) => [...f, repo]);
    setRepo({ ...prev, ops: [{ cmd: "jj undo", when: "just now" }, ...repo.ops], opCount: repo.opCount + 1 });
    if (sel && !prev.changes.some((c) => c.id === sel)) setSel(null);
    showToast(last.startsWith("jj git push") ? { tone: "warn", redo: true, text: ["Undoing a push operation often leads to conflicted bookmarks."] } : { redo: true, text: ["Undid ", { mono: last }] });
  };
  const redo = () => {
    if (!fut.length) return;
    const next = fut[fut.length - 1];
    setFut(fut.slice(0, -1)); setHist((h) => [...h, repo]);
    setRepo({ ...next, ops: [{ cmd: "jj redo", when: "just now" }, ...repo.ops], opCount: repo.opCount + 1 });
    showToast({ text: ["Redid ", { mono: next.ops[0] ? next.ops[0].cmd : "the operation" }] });
  };
  // Push… — the window shows what jj git push would send; the kit maps each bookmark's sync state to the --dry-run kind, in the order of
  // jj bookmark list. It opens with the early rows, and another choice of remotes starts them again. The bare dry run answers after 700 ms, so that
  // both the empty places and the Skeleton show before its ticks; the others answer 700 ms later, and the rows come. The sample's commit ids have
  // 8 digits, the app's lines show 12
  const pushRows = () => repo.changes.flatMap((c) => c.bookmarks.map((b) => {
    const kind = { ahead: "forward", local: "new", diverged: "sideways", behind: "backward", remote: "delete" }[b.state] || "none";
    const at = (x) => ({ ...window.zkCid(x), commit: x.commit }), old = kind === "delete" ? c : byId(c.parents[0]);
    return { name: b.name, tracked: b.state !== "local", kind, inDefault: kind === "forward", from: kind === "new" || !old ? null : at(old), to: kind === "delete" ? null : at(c),
      refused: !c.subject && kind !== "delete" ? "empty-description" : undefined, refusedAt: window.zkCid(c) };
  })).sort((a, b) => (a.name < b.name ? -1 : 1));
  const pushTo = push && push.remote;
  React.useEffect(() => {
    if (!pushTo) return;
    const later = (ms, answer) => setTimeout(() => setPush((p) => p && { ...p, ...answer }), ms);
    const t = [later(700, { bareIn: true }), later(1400, { preview: false })];
    return () => t.forEach(clearTimeout);
  }, [pushTo]);
  // what the push sends: the set picked by hand, else what the mode covers
  const pushSends = (p, r) => (p.selected ? p.selected.includes(r.name) : !p.bulk ? r.inDefault : p.bulk === "deleted" ? r.kind === "delete" : r.kind !== "none" && r.kind !== "delete" && (p.bulk === "all" || r.tracked));
  const openPush = () => { setKey("push"); setPush({ preview: true, bareIn: false, rows: pushRows(), remote: ["origin"], selected: null, bulk: null, change: { ...cidOf(repo.wc), generated: "push-" + repo.wc.slice(0, 8), refused: (repo.changes.find((c) => c.id === repo.wc) || {}).subject ? undefined : "empty-description" }, allow: {}, state: "ready", error: null }); };
  const runPush = (cmd) => {
    setPush((p) => ({ ...p, state: "pushing", progress: 0 }));
    let k = 0; const iv = setInterval(() => { k += 1; setPush((p) => p && { ...p, progress: Math.min(1, k / 8) }); if (k >= 8) { clearInterval(iv); finishPush(cmd); } }, 140);
  };
  const finishPush = (cmd) => {
    setKey("project");
    setPush((p) => {
      if (!p) return p;
      const names = new Set(p.rows.filter((r) => pushSends(p, r)).map((r) => r.name));
      const n = names.size + (p.change.on ? 1 : 0);
      const changes = repo.changes.map((c) => ({ ...c, bookmarks: c.bookmarks.map((b) => names.has(b.name) ? { ...b, state: "synced" } : b) }));
      commitRepo(cmd, { ...repo, changes }, { toast: ["Pushed " + n + (n === 1 ? " bookmark" : " bookmarks") + " to " + p.remote.join(", ")] });
      return null;
    });
  };

  // ---- direct manipulation ----
  const dropSel = React.useRef(null); // sets the drop menu's row in the running drag, whose next move and release read it there
  const beginDrag = (e, payload) => {
    if (e.button !== 0) return;
    const x0 = e.clientX, y0 = e.clientY;
    let d = null, restT = 0;
    dropSel.current = (i) => { if (d) { d = { ...d, sel: i }; setDrag(d); } };
    // between the card and its open menu the target stays, so the pointer can cross; as in the app, the menu's box grown by the gap
    const inGap = (x, y) => { const m = d.menu && document.querySelector(".zk-dropwrap"); if (!m) return false; const r = m.getBoundingClientRect(); return x >= r.left - DROP_GAP && x <= r.right + DROP_GAP && y >= r.top - DROP_GAP && y <= r.bottom + DROP_GAP; };
    const find = (x, y) => { const el = document.elementFromPoint(x, y); if (!el) return {}; const menuEl = el.closest(".zs-drop"); const card = el.closest("[data-change]"); return { overMenu: !!menuEl, target: card && !card.dataset.change.startsWith("s:") ? card.dataset.change : null, card }; };
    const move = (ev) => {
      if (!d) { if (Math.hypot(ev.clientX - x0, ev.clientY - y0) < 5) return; d = { payload, src: payload.kind === "change" ? payload.id : null, from: payload.kind !== "change" ? payload.from : null, target: null, actions: [], sel: 0, menu: null }; setPeek(null); setMenu(null); }
      const f = find(ev.clientX, ev.clientY);
      let next = { ...d, x: ev.clientX, y: ev.clientY, overMenu: f.overMenu };
      if (!f.overMenu && f.target !== d.target && !inGap(next.x, next.y)) {
        clearTimeout(restT);
        const actions = f.target ? zkDropActions(payload, f.target, repo.changes) : [];
        next = { ...next, target: actions.length ? f.target : null, actions, sel: 0, menu: null };
        if (actions.length) {
          const r = f.card.getBoundingClientRect(), below = window.innerHeight - r.bottom > 60 + actions.length * 31;
          restT = setTimeout(() => { d = { ...d, menu: { x: r.left + r.width / 2, y: below ? r.bottom + DROP_GAP : r.top - DROP_GAP, place: below ? "below" : "above" } }; setDrag(d); }, window.zkMs("--delay-drop-menu", 520));
        }
      }
      d = next; setDrag(d);
    };
    const end = (ev, cancel) => {
      window.removeEventListener("pointermove", move); window.removeEventListener("pointerup", up); window.removeEventListener("keydown", key, true);
      clearTimeout(restT);
      if (d) {
        justDragged.current = true; setTimeout(() => { justDragged.current = false; }, 60);
        const act = d.actions[d.sel];
        if (!cancel && d.target && act) applyDrop(payload, d.target, act);
      }
      d = null; setDrag(null);
    };
    const up = (ev) => end(ev, false);
    const key = (ev) => { if (ev.key === "Escape") { ev.stopPropagation(); end(ev, true); } };
    window.addEventListener("pointermove", move); window.addEventListener("pointerup", up); window.addEventListener("keydown", key, true);
  };
  const onCanvasDown = (e) => {
    if (e.button !== 0 || e.target.closest("[data-change],.zk-peek,.zk-stackpop")) return;
    const el = scRef.current, x0 = e.clientX, y0 = e.clientY, sl = el.scrollLeft, st = el.scrollTop;
    setPanning(true);
    const mv = (ev) => { el.scrollLeft = sl - (ev.clientX - x0); el.scrollTop = st - (ev.clientY - y0); };
    const up = () => { setPanning(false); window.removeEventListener("pointermove", mv); window.removeEventListener("pointerup", up); };
    window.addEventListener("pointermove", mv); window.addEventListener("pointerup", up);
  };

  React.useEffect(() => { if (URLQ.has("push")) openPush(); }, []);
  // ---- keyboard: ⌘, Settings (last tab) · ⌘W closes the key window · ⇧⌘O All Projects… · ⌘Z / ⇧⌘Z undo / redo · Esc ----
  React.useEffect(() => {
    const k = (e) => {
      const cmd = e.metaKey || e.ctrlKey;
      if (cmd && e.key === ",") { e.preventDefault(); openSettings(); return; }
      if (cmd && e.key.toLowerCase() === "w") { e.preventDefault(); closeWindow(key); return; }
      if (cmd && e.shiftKey && e.key.toLowerCase() === "o") { e.preventDefault(); setProjectsOpen(true); setKey("projects"); return; }
      if (key !== "project") return;
      if (cmd && e.key.toLowerCase() === "z" && !/TEXTAREA|INPUT/.test(e.target.tagName)) { e.preventDefault(); if (e.shiftKey) redo(); else undo(); return; }
      // ⌘J scrolls to the selected change (the HIG's "scroll to a selection") · ⇧⌘J to the working copy (Go › Working Copy (@))
      if (cmd && e.key.toLowerCase() === "j") { e.preventDefault(); if (e.shiftKey) scrollTo(repo.wc); else if (sel) scrollTo(sel); return; }
      if (e.key === "Escape") { if (menu) setMenu(null); else if (editing) setEditing(false); else if (sel) setSel(null); else if (pinned === "notifications") setPinned(null); }
    };
    window.addEventListener("keydown", k); return () => window.removeEventListener("keydown", k);
  }, [menu, editing, key, projectsOpen, settingsOpen, hist, fut, cfgDlg, repo, sel, pinned]);

  const onSelect = (id, now) => { if (justDragged.current) return; clearTimeout(clickT.current); const go = () => { setSel(id); setEditing(false); setMenu(null); }; if (now) go(); else clickT.current = setTimeout(go, 200); };
  const onDouble = (id) => { clearTimeout(clickT.current); edit(id); };
  // a peek outlasts the gap between its card and itself; another card closes it at once
  const onHover = (id) => { setHover(id); clearTimeout(peekT.current); if (!id) { peekT.current = setTimeout(() => setPeek(null), 150); return; } if (id === peek) return; setPeek(null); const isStack = id.startsWith("s:"); peekT.current = setTimeout(() => setPeek(id), isStack ? window.zkMs("--delay-stack-list", 380) : window.zkMs("--delay-peek", 450)); };
  const onMenu = (id, e, fromButton) => {
    const r = fromButton ? e.currentTarget.getBoundingClientRect() : null;
    setPeek(null);
    setMenu(menu && menu.id === id && fromButton ? null : { id, x: Math.max(8, Math.min(fromButton ? r.right - 250 : e.clientX, window.innerWidth - 268)), y: Math.min(fromButton ? r.bottom + 6 : e.clientY, window.innerHeight - 300) });
  };
  const menuAct = (a) => {
    const id = menu.id; setMenu(null);
    if (a === "new" || a === "after" || a === "before") newChange(id, a);
    else if (a === "edit") edit(id);
    else if (a === "describe") { setSel(id); setEditing(true); }
    else if (a === "squash") { const c = byId(id); squashInto(id, c.parents[0]); }
    else if (a === "abandon") abandon(id);
    else if (a === "revert") revert(id);
    else if (a === "immutable") openSettings("project", "immutable");
  };
  const mc = menu && byId(menu.id), isWCm = mc && mc.id === repo.wc;
  const canSquash = (c) => c && !c.immutable && c.parents.length === 1 && byId(c.parents[0]) && !byId(c.parents[0]).immutable;
  // the card menu — Revert · Abandon in the last group. An immutable change keeps only what leaves it as it is (New change on top, Insert after
  // while its children are mutable, Revert), then why and where to change that; the rest is left out, not greyed
  const menuItems = !mc ? [] : (() => {
    const rw = revertWhy(mc.id);
    const NEW = { id: "new", label: "New change on top", icon: "new-on-top", cmd: "jj new" }, AFTER = { id: "after", label: "Insert after", icon: "insert-after", cmd: "jj new -A" };
    const REVERT = { id: "revert", label: "Revert", icon: "revert", cmd: "jj revert -B @", disabled: !!rw, title: rw || undefined };
    if (mc.immutable) return [NEW, ...(repo.changes.some((x) => P(x).includes(mc.id) && x.immutable) ? [] : [AFTER]), "sep", REVERT, "sep",
      { note: "Immutable · " + (mc.immWhy || "part of trunk() history"), icon: <Swatch/> }, { id: "immutable", label: "Immutable commits…", icon: "settings" }];
    return [NEW, AFTER, { id: "before", label: "Insert before", icon: "insert-before", cmd: "jj new -B" }, "sep",
      { id: "edit", label: "Edit", icon: "working-copy-at", cmd: "jj edit", disabled: isWCm },
      { id: "describe", label: "Describe…", icon: "describe", cmd: "jj describe" },
      { id: "squash", label: "Squash into parent", icon: "squash", cmd: "jj squash", disabled: !canSquash(mc) },
      "sep", REVERT, { id: "abandon", label: "Abandon", icon: "abandon", cmd: "jj abandon", danger: true }];
  })();
  const atR = sel ? insW + EDGE * 2 : MINI + EDGE;
  // Clear empties the list; a toast that still shows goes on
  const toasts = msgs.filter((m) => m.up).reverse(), kept = msgs.filter((m) => !m.cleared);
  // Undo (Redo) only while the message's operation is still the current one
  const undoOf = (m) => m.op === repo.opCount ? () => { hideToast(m.n, true); (m.redo ? redo : undo)(); } : undefined;
  const notes = kept.map((m) => ({ id: m.n, tone: m.tone, when: m.when, isNew: m.isNew, text: <ZKToastText text={m.text}/>, actions: undoOf(m) ? [{ label: m.redo ? "Redo" : "Undo", title: m.redo ? "jj redo" : "jj undo", onClick: undoOf(m) }] : [] }));
  // the badge: unseen warnings and failures whose toast is gone; the open list clears it
  const unseen = pinned === "notifications" ? [] : kept.filter((m) => m.isNew && m.tone && !m.up);
  const dragAct = drag && drag.actions[drag.sel];
  const visibleSet = new Set(nodes.flatMap((n) => n.stack ? n.members.map((m) => m.id) : [n.id]));
  const lift = drag && drag.payload.kind === "diff" ? drag.payload.hunkIds : null;

  return (
    <>
    <div className={"zk-win" + (calm ? " is-calm" : "") + (drag ? " is-dragging" : "") + (panning ? " is-panning" : "")} data-window={key === "project" ? undefined : "inactive"} style={{ "--inspector-w": insW + "px", "--panel-w": panW + "px" }}
      onMouseDown={() => key !== "project" && setKey("project")} onClick={() => menu && setMenu(null)}>
      <div className="zk-scroll" ref={scRef} onScroll={onScroll} onPointerDown={onCanvasDown}>
        <window.ZKPlane nodes={nodes} L={L} W={W} H={H} axisLeft={insets.left} detailed={opts.detailed} wcId={repo.wc} selId={sel} hoverId={hover} menuId={menu && menu.id} peekId={calm ? null : peek}
          dnd={drag} bornId={born} flashIds={flash} moving={moving} view={view}
          onSelect={onSelect} onDouble={onDouble} onMenu={onMenu} onHover={onHover} onCardDown={(e, n) => !n.stack && beginDrag(e, { kind: "change", id: n.id })}
          onToggleStack={(mid) => setExpanded((x) => x.includes(mid) ? x.filter((y) => y !== mid) : [...x, mid])}/>
      </div>
      <window.ZKMinimap nodes={nodes} L={L} W={W} H={H} wcId={repo.wc} selId={sel} view={view} scrollH={Math.max(L.height, view.h)} hidden={!!sel && !calm}
        onJump={(y) => { const el = scRef.current; quiet.current = Date.now() + 300; el.scrollTop = y - (TOP + (view.h - TOP - EDGE) / 2); }}/>
      <div className="zk-fl">
        <window.ZKTopBar D={D} project={project} recent={recent} activeId={activeId} onPickProject={setActiveId} onAllProjects={() => { setProjectsOpen(true); setKey("projects"); }} onSettings={openSettings} onPush={openPush}
          revset={revset} setRevset={setRevset} home={home} configs={configs} changes={repo.changes} visible={visibleSet} onGoTo={goTo} onEditConfigs={openConfigs}
          shown={visibleChanges.length} total={repo.changes.length} gaps={gaps} opts={opts} setOpt={setOpt} onNew={() => newChange(repo.wc)}/>
        <window.ZKRail pinned={pinned} setPinned={setPinned} changes={repo.changes} visible={visibleSet} ops={repo.ops} opCount={repo.opCount} onPick={(id) => { setSel(id); scrollTo(id); }}
          notes={notes} badge={unseen.length} badgeTone={unseen.some((m) => m.tone === "error") ? "error" : "warn"} onClearNotes={() => setMsgs((m) => m.filter((x) => x.up).map((x) => ({ ...x, cleared: true })))}/>
        {pinned && ResizeEdge && <ResizeEdge side="right" at={RAIL_R + panW} top={TOP} bottom={EDGE} value={panW} min={240} defaultValue={PANEL_W}
          limit={vw - RAIL_R - EDGE - 320 - (selected ? insW + EDGE * 2 : MINI + EDGE)} label="Panel width" onChange={setPanW}/>}
        {selected && ResizeEdge && <ResizeEdge side="left" at={EDGE + insW} top={TOP} bottom={EDGE} value={insW} min={380} defaultValue={DETAIL_W}
          limit={vw - (pinned ? RAIL_R + panW + EDGE : RAIL_R) - EDGE * 2 - 320} label="Inspector width" onChange={setInsW}/>}
        {selected && (
          <window.ZKInspector key={selected.id + ":" + (selected.id === repo.wc)} c={selected} isWC={selected.id === repo.wc} canSquash={canSquash(selected)}
            diffMode={prefs.diffMode} setDiffMode={(v) => setPref("diffMode", v)} editing={editing} setEditing={setEditing} lift={lift} beginDrag={beginDrag}
            onClose={() => setSel(null)} onEdit={() => edit(selected.id)} onNew={(id) => newChange(id)} onDescribe={(s, b) => describe(selected.id, s, b)}
            onSquash={() => squashInto(selected.id, selected.parents[0])} onAbandon={() => abandon(selected.id)}
            onCommit={(ids, msg) => commitWc(ids, msg)} onSplit={(ids, msg) => split(selected.id, ids, msg)}
            changeOf={byId} parentShown={(id) => visibleSet.has(id)} onSelectParent={(id) => { setSel(id); scrollTo(id); }}/>
        )}
        <div className={"zk-at" + (wcDir && !toasts.length ? " is-on" : "")} style={{ left: (insets.left + view.w - atR) / 2 }}>
          <AtPill direction={wcDir || "down"} onClick={() => scrollTo(repo.wc)} tabIndex={wcDir ? 0 : -1} aria-hidden={!wcDir}/>
        </div>
        {toasts.length > 0 && (
          <div className="zk-toast zs-toasts" role="region" aria-label="Notifications" style={{ left: (insets.left + view.w - atR) / 2 }}>
            {toasts.map((m) => (
              <ZKToast key={m.n} tone={m.tone} onUndo={undoOf(m)} undoLabel={m.redo ? "Redo" : "Undo"} onClose={() => hideToast(m.n, true)} onGone={() => hideToast(m.n, false)}><ZKToastText text={m.text}/></ZKToast>
            ))}
          </div>
        )}
      </div>
      {menu && mc && (
        <div className="zk-menu" style={{ left: menu.x, top: menu.y }} onClick={(e) => e.stopPropagation()} onContextMenu={(e) => e.preventDefault()}>
          <Menu {...window.zkCid(mc)} subject={mc.subject || "(no description set)"} workingCopy={isWCm} onSelect={menuAct} items={menuItems}/>
        </div>
      )}
      {drag && drag.menu && (
        <div className={"zk-dropwrap is-" + drag.menu.place} style={{ left: drag.menu.x, top: drag.menu.y }}>
          <DropMenu items={drag.actions} active={drag.sel} place={drag.menu.place} onActive={(i) => dropSel.current(i)}/>
        </div>
      )}
      {drag && (
        <div className="zk-ghost" style={{ left: drag.x, top: drag.y }}>
          <DragGhost className={drag.overMenu ? "is-muted" : ""}
            {...(drag.payload.kind === "change" ? (() => { const c = byId(drag.payload.id); return { kind: "change", ...window.zkCid(c), subject: c.subject, workingCopy: c.id === repo.wc }; })()
              : drag.payload.kind === "bookmark" ? (() => { const m = drag.payload.name.match(/[A-Z][A-Z0-9]+-\d+/); return { kind: "bookmark", bookmark: short(drag.payload.name), rest: m ? drag.payload.name.slice(m.index + m[0].length).replace(/^[_\-/.]+/, "") : "" }; })()
              : { kind: "diff", status: drag.payload.files.length === 1 ? drag.payload.files[0].status : null, label: drag.payload.label, added: drag.payload.a, removed: drag.payload.r })}
            command={drag.menu ? undefined : dragAct && dragAct.cmd} warning={dragAct && dragAct.warning}
            hint={drag.menu ? undefined : drag.payload.kind === "change" ? "Drop on a change" : drag.payload.kind === "bookmark" ? "Drop on the change it should point to" : "Drop on the change it belongs to"}/>
        </div>
      )}
    </div>
    {/* windows of their own, above the project window — the last one clicked is key */}
    <div className="zk-winlayer">
      {push && PushDialog && <div onMouseDown={() => setKey("push")} style={{ left: "calc(50% - 280px)", top: 40, zIndex: key === "push" ? 3 : 1 }}>
        <Window title="Push" active={key === "push"} buttons={{ close: true, zoom: true }} onClose={() => closeWindow("push")} width={560} height={640} style={{ maxHeight: "calc(100vh - 64px)" }}>
          <PushDialog remotes={["origin", "upstream"]} defaultRemotes={["origin"]} preview={push.preview} ticks={push.bareIn && !push.bulk} bookmarks={push.rows} remote={push.remote} onRemote={(r) => setPush({ ...push, remote: r, preview: true, bareIn: false })}
            selected={push.selected} onSelect={(s) => setPush((p) => ({ ...p, selected: s }))} bulk={push.bulk} onBulk={(b) => setPush((p) => ({ ...p, bulk: b }))}
            change={push.change} onChange={(c) => setPush({ ...push, change: c })} allow={push.allow} onAllow={(a) => setPush({ ...push, allow: a })}
            state={push.state} progress={push.progress} error={push.error} onFetch={() => setPush({ ...push, error: null })} onRetry={() => setPush({ ...push, error: null })}
            onPush={runPush} onCancel={() => closeWindow("push")}/>
        </Window>
      </div>}
      {cfgDlg && (() => {
        const d = cfgDlg, cnt = (id) => { const m = id === "default" || id === "all" ? () => true : window.zkRevsetMatch(id, d.draft, D.me); return repo.changes.filter(m).length; };
        const done = () => { setCfgDlg(null); setKey("project"); };
        return <div onMouseDown={(e) => { setKey("configs"); dragWin(e, cfgPos, setCfgPos); }} style={{ left: cfgPos.x, top: cfgPos.y, zIndex: key === "configs" ? 3 : 1 }}>
          <RevsetDialog active={key === "configs"} project={project.name} configs={d.draft} selected={d.sel} defaultId={d.home} me={D.me} matchCount={d.sel ? cnt(d.sel) : undefined} total={repo.changes.length}
            dirty={d.draft !== configs || d.home !== home} discarding={!!d.ask} onDiscarding={(v) => setCfgDlg((x) => x && { ...x, ask: v })}
            onSelect={(sel) => setCfgDlg((x) => ({ ...x, sel }))} onDefaultChange={(h) => setCfgDlg((x) => ({ ...x, home: h }))} onChange={(draft) => setCfgDlg((x) => ({ ...x, draft }))}
            onCancel={done} onApply={() => applyConfigs(d)}
            onOk={() => { applyConfigs(d); if (d.sel) setRevset(d.sel); done(); }}/>
        </div>;
      })()}
      {projectsOpen && window.ZanshinDesignSystem_a33847.Window && <window.ZKProjects tree={tree} setTree={setTree} activeId={activeId} active={key === "projects"} onFocus={() => setKey("projects")}
        style={{ left: settingsOpen ? 24 : "calc(50% - 450px)", top: 56, zIndex: key === "projects" ? 2 : 1 }}
        onOpen={(id) => { setActiveId(id); closeWindow("projects"); }} onClose={() => closeWindow("projects")} onSettings={() => openSettings()}/>}
      {settingsOpen && window.ZanshinDesignSystem_a33847.Window && <window.ZKSettings tab={setTab} setTab={setSetTab} page={setPage} setPage={setSetPage} imm={imm} setImm={setImm} trunk={trunk} setTrunk={setTrunk} immInfo={immInfo} active={key === "settings"} onFocus={() => setKey("settings")}
        style={{ left: projectsOpen ? "auto" : "calc(50% - 310px)", right: projectsOpen ? 24 : "auto", top: 40, zIndex: key === "settings" ? 2 : 1 }}
        onClose={() => closeWindow("settings")} prefs={prefs} setPref={setPref} project={project}/>}
    </div>
    </>
  );
}

Object.assign(window, { ZKApp });
})();
