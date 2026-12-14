// Inspector — reading and shaping one change. The title is the describe field; checkboxes pick hunks; the composer turns a selection
// into a commit (@: jj commit) or a split (jj split -r). Files, hunks and bookmarks can be dragged onto another change.
(() => {
const { Island, IconButton, Button, MenuButton, SplitButton, Menu, Flag, AtBadge, Icon, FileRow, DiffView, DiffHunk, Segmented, Checkbox, TextField, BookmarkChip, ChangeId, HatchSwatch, SplitDivider } = window.ZanshinDesignSystem_a33847;
// Story 10.39: the kit's workspace root, so copied paths are absolute as in the app.
const ZK_ROOT = "/Users/you/code/zanshin/";
// The tree (Story 10.39): folders by name, then files by name; a folder holding only one folder joins with it; closed folders hide their rows.
function zkTreeRows(files, closed) {
  const root = { name: "", path: "", dirs: new Map(), files: [] };
  for (const f of files) {
    const seg = f.path.split("/"); let node = root;
    for (let i = 0; i < seg.length - 1; i++) {
      if (!node.dirs.has(seg[i])) node.dirs.set(seg[i], { name: seg[i], path: seg.slice(0, i + 1).join("/"), dirs: new Map(), files: [] });
      node = node.dirs.get(seg[i]);
    }
    node.files.push(f);
  }
  const join = (d) => { while (!d.files.length && d.dirs.size === 1) { const k = [...d.dirs.values()][0]; d = { ...k, name: d.name + "/" + k.name }; } return d; };
  const under = (d) => [...d.files, ...[...d.dirs.values()].flatMap(under)];
  const out = [];
  const walk = (d, depth) => {
    for (const k of [...d.dirs.values()].map(join).sort((a, b) => a.name.localeCompare(b.name))) {
      const open = !closed.has(k.path);
      out.push({ dir: true, path: k.path, name: k.name, depth, files: under(k), open });
      if (open) walk(k, depth + 1);
    }
    for (const f of [...d.files].sort((a, b) => fname(a.path).localeCompare(fname(b.path)))) out.push({ dir: false, path: f.path, file: f, depth });
  };
  walk(root, 0);
  return out;
}
const Swatch = HatchSwatch || (() => null);
const first = (s) => (s || "").split("\n")[0].trim();
const joinMsg = (s, b) => (s.trim() + (b.trim() ? "\n\n" + b.trim() : "")).trim();
const fname = (p) => p.split("/").pop();
const VIEWED = new Map();

function ZKDescFields({ s, setS, b, setB, size = "lg", placeholder, onSubmit, onCancel, inputRef }) {
  const key = (e) => {
    if (e.key === "Escape" && onCancel) { e.preventDefault(); e.stopPropagation(); onCancel(); }
    if (e.key === "Enter" && (e.metaKey || e.ctrlKey || e.target.tagName === "INPUT")) { e.preventDefault(); onSubmit(); }
  };
  return (
    <div className="zk-desc-fields" onKeyDown={key}>
      <TextField size={size} inputRef={inputRef} value={s} onChange={(e) => setS(e.target.value)} placeholder={placeholder || "Summary"} aria-label="Summary"/>
      <TextField multiline size={size === "md" ? "md" : undefined} value={b} onChange={(e) => setB(e.target.value)} placeholder="Details (optional)" rows={2} aria-label="Details"/>
    </div>
  );
}

function ZKDescribe({ c, onSave, onCancel }) {
  const [s, setS] = React.useState(c.subject || ""), [b, setB] = React.useState(c.description || "");
  const ref = React.useRef(null);
  React.useEffect(() => { const t = setTimeout(() => { if (ref.current) { ref.current.focus(); ref.current.select(); } }, 20); return () => clearTimeout(t); }, []);
  return (
    <div className="zk-desc">
      <ZKDescFields s={s} setS={setS} b={b} setB={setB} inputRef={ref} onSubmit={() => onSave(s, b)} onCancel={onCancel}/>
      <div className="zk-desc-ft">
        <code title={"jj describe -r " + c.id}>jj describe -r {c.id.slice(0, 8)} -m “{first(s) || "…"}”</code>
        <Button onClick={onCancel}>Cancel</Button>
        <Button variant="primary" onClick={() => onSave(s, b)}>Save</Button>
      </div>
    </div>
  );
}

function ZKComposer({ c, isWC, files, sel, onRun, onClear }) {
  const [subj, setSubj] = React.useState(""), [body, setBody] = React.useState("");
  const id8 = c.id.slice(0, 8), msg = joinMsg(subj, body);
  const selF = files.map((f) => ({ f, hs: f.hunks.filter((h) => sel.has(h.id)) })).filter((x) => x.hs.length);
  const restF = files.map((f) => ({ f, hs: f.hunks.filter((h) => !sel.has(h.id)) })).filter((x) => x.hs.length);
  const s = window.zkCount(selF.map((x) => ({ hunks: x.hs }))), r = window.zkCount(restF.map((x) => ({ hunks: x.hs })));
  const partial = selF.some((x) => x.hs.length < x.f.hunks.length), everything = !restF.length;
  const m = msg ? first(msg) + (msg.includes("\n") ? "…" : "") : "";
  const paths = partial ? " -i" : isWC && everything ? "" : " " + selF.map((x) => x.f.path).join(" ");
  const verb = isWC ? "jj commit" : "jj split -r " + id8;
  const cmd = verb + (m ? ' -m "' + m + '"' : "") + paths;
  const valid = sel.size > 0 && (isWC || !everything);
  const splitsAll = !isWC && everything;
  const nf = (n) => n + (n === 1 ? " file" : " files");
  const stat = (x) => <span className="zk-comp-stat">{x.a > 0 && <span className="a">+{x.a}</span>}{x.r > 0 && <span className="r">−{x.r}</span>}</span>;
  const go = () => { if (valid) { onRun([...sel], msg); setSubj(""); setBody(""); } };
  // Discard: `jj restore` of the picks; only the pointer on it makes the preview and the command say what it does, as in
  // the app ↩ runs the gold button also while Discard has the focus. Without a gold button the app puts the restore in the
  // hint's place, for the pointer and the focus; the kit keeps the hint. The kit only drops the picks; the app restores
  // them to the parent's content, with Undo in the toast.
  const [hot, setHot] = React.useState(false);
  const restore = "jj restore" + (isWC ? "" : " -c " + id8) + (partial ? " -i" : " " + selF.map((x) => x.f.path).join(" "));
  const hotNow = hot && sel.size > 0;
  const discard = sel.size > 0 && <Button variant="danger" title={restore} onClick={() => { setHot(false); onClear(); }}
    onMouseEnter={() => setHot(true)} onMouseLeave={() => setHot(false)}>Discard</Button>;
  // Every change picked (Story 10.40): only the hint, Discard and Cancel; the draft stays and shows again once a pick goes.
  if (splitsAll) return (
    <div className="zk-comp" role="group" aria-label="Split">
      <div className="zk-comp-ft">
        <div className="zk-comp-hint" style={{ flex: 1 }}>Every change is picked — Split needs something left behind. To describe this change, click its title.</div>
        {discard}
        <Button onClick={onClear}>Cancel</Button>
      </div>
    </div>
  );
  return (
    <div className="zk-comp" role="group" aria-label={isWC ? "Commit" : "Split"}>
      <ZKDescFields size="md" s={subj} setS={setSubj} b={body} setB={setBody} onSubmit={go} placeholder={isWC ? "Summary of what you did" : "Summary of the selected changes"}/>
      <div className="zk-comp-result" aria-label="Result">
        <div className={"zk-comp-node is-rest" + (isWC ? " is-wc" : "")}>
          <span className="zk-comp-dot"></span>
          {isWC && <AtBadge size="sm"/>}
          <span className="zk-comp-l">{hotNow ? (isWC ? "Keeps" : "This change keeps") : isWC ? "New working copy" : "Rest"}</span>
          <span className="zk-comp-m">{everything ? (hotNow ? "nothing" : "empty") : <>{nf(restF.length)} {stat(r)}</>}</span>
          <span className="zk-comp-n">{hotNow ? "description and descendants stay" : isWC ? "stays here to keep working" : <>keeps “{first(c.subject)}”</>}</span>
        </div>
        <div className={"zk-comp-node is-sel" + (hotNow ? " is-gone" : "")}>
          <span className="zk-comp-dot"></span>
          <span className="zk-comp-l">{hotNow ? "Discarded" : "Selected"}</span>
          <span className="zk-comp-m">{sel.size ? <>{nf(selF.length)} {stat(s)}</> : "nothing yet"}</span>
          <span className={"zk-comp-n" + (msg && !hotNow ? " is-msg" : "")}>{hotNow ? "set back to the parent’s content" : msg ? <>“{first(msg)}”</> : "no description yet"}</span>
        </div>
      </div>
      <div className="zk-comp-ft">
        {/* The command is cut inside its message, never in the change id or the paths; while Discard is hot it is the restore. */}
        {hotNow
          ? <code className="zk-comp-cmd is-rem" title={restore}><span className="p">{restore}</span></code>
          : <code className="zk-comp-cmd" title={cmd}><span className="v">{verb}{m && ' -m "'}</span>{m && <span className="m">{m}</span>}<span className="v">{m && '"'}</span><span className="p">{paths}</span></code>}
        {discard}
        {!isWC && <Button onClick={onClear}>Cancel</Button>}
        <Button variant="primary" disabled={!valid} onClick={go} title="⌘↩">{isWC ? "Commit" : "Split"}</Button>
      </div>
    </div>
  );
}

// An inspector id: drawn by ChangeId, a faint lowered subscript (jj / git). A click copies the FULL id, /n included
// ("Click to copy" over it; "Copied" briefly; a Tab stop, Enter / Space copy too); a failed clipboard write shows the full id as selectable text until a click outside or Esc.
function ZKCopyId({ id = "", prefix = 0, offset, sub }) {
  const full = ChangeId.text({ id, length: id.length, offset });
  const [state, setState] = React.useState(null); // null · "copied" · "failed"
  React.useEffect(() => {
    if (state !== "failed") return;
    const k = (e) => { if (e.key === "Escape") { e.stopImmediatePropagation(); setState(null); } };
    const out = (e) => { if (!e.target.closest(".zk-copyid")) setState(null); };
    window.addEventListener("keydown", k, true); window.addEventListener("mousedown", out, true);
    return () => { window.removeEventListener("keydown", k, true); window.removeEventListener("mousedown", out, true); };
  }, [state]);
  const copy = () => navigator.clipboard.writeText(full).then(
    () => { setState("copied"); setTimeout(() => setState((s) => (s === "copied" ? null : s)), 1300); },
    () => setState("failed"));
  return (
    <span className="zk-copyid" title={"Click to copy\n" + full} role="button" tabIndex={0} onClick={copy}
      onKeyDown={(e) => { if (e.target === e.currentTarget && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); copy(); } }}>
      <ChangeId id={id} length={8} prefix={prefix} offset={offset}/>{sub && <sub>{sub}</sub>}
      {state === "copied" && <span className="zk-copyid-tip">Copied</span>}
      {state === "failed" && <span className="zk-copyid-pop" onClick={(e) => e.stopPropagation()}>{full}</span>}
    </span>
  );
}

// The description under the subject: 3 lines, then "Show more" while it is cut; open → "Show less". A new selection starts closed
// (the inspector keys it by the change). Story 10.38.
function ZKDesc({ text }) {
  const [open, setOpen] = React.useState(false), [cut, setCut] = React.useState(false), ref = React.useRef(null);
  React.useLayoutEffect(() => { const el = ref.current; if (el && !open) setCut(el.scrollHeight > el.clientHeight + 1); }, [text, open]);
  return <>
    <p ref={ref} className={"zk-ins-desc" + (open ? "" : " is-clamped")}>{text}</p>
    {(cut || open) && <button type="button" className="zk-ins-more" onClick={(e) => { e.stopPropagation(); setOpen(!open); }} onKeyDown={(e) => e.stopPropagation()}>{open ? "Show less" : "Show more"}</button>}
  </>;
}

// The files' share of the split per layout, app-wide (x: side by side, y: stacked); written when a drag ends or on reset.
const SPLIT_DEFAULT = Object.freeze({ x: .34, y: .38 });
const SPLIT = { ...SPLIT_DEFAULT };

function ZKInspector({ c, isWC, canSquash, diffMode, setDiffMode, editing, setEditing, lift, onClose, onEdit, onNew, onDescribe, onSquash, onAbandon, onCommit, onSplit, beginDrag, changeOf, parentShown, onSelectParent }) {
  const mutable = !c.immutable;
  const undescribed = !c.subject;
  const files = c.files;
  const allIds = React.useMemo(() => files.flatMap((f) => f.hunks.map((h) => h.id)), [files]);
  const [selRaw, setSel] = React.useState(() => new Set(isWC ? allIds : []));
  const sel = React.useMemo(() => new Set([...selRaw].filter((id) => allIds.includes(id))), [selRaw, allIds]);
  const [focus, setFocus] = React.useState(files[0] && files[0].path);
  const ff = files.find((f) => f.path === focus) || files[0];
  const [viewed, setViewedMap] = React.useState(() => VIEWED.get(c.id) || {});
  const setViewed = (p, v) => setViewedMap((o) => { const n = { ...o, [p]: v }; VIEWED.set(c.id, n); return n; });
  const viewedN = files.filter((f) => viewed[f.path]).length;
  const parents = [...c.parents, ...c.gapParents];
  // Picks by part (Story 10.38): a hunk of several parts keeps its picked parts here while only some are picked; all → the hunk's id
  // in `sel`, none → neither. The composer takes a partly picked hunk as picked.
  const [partSel, setPartSel] = React.useState({});
  const picked = React.useMemo(() => new Set([...sel, ...Object.keys(partSel).filter((id) => allIds.includes(id) && partSel[id].length)]), [sel, partSel, allIds]);
  const composing = mutable && (isWC ? files.length > 0 : picked.size > 0);
  const liftSet = lift ? new Set(lift) : null;
  // Story 10.39: flat or tree (an app setting in the app), the tree's closed folders for the session, the row and line menus.
  const [view, setView] = React.useState("flat"), [closed, setClosed] = React.useState(() => new Set()), [menu, setMenu] = React.useState(null);
  const rows = view === "tree" ? zkTreeRows(files, closed) : files.map((f) => ({ dir: false, path: f.path, file: f, depth: 0 }));
  const toggleDir = (p) => setClosed((s) => { const n = new Set(s); n.has(p) ? n.delete(p) : n.add(p); return n; });
  const copyText = (t) => { if (navigator.clipboard) navigator.clipboard.writeText(t); };
  const onDisk = isWC ? [] : ["sep", { note: "Opens the file on disk — @'s version; a later change may have moved its lines." }];
  React.useEffect(() => {
    if (!menu) return;
    const away = (e) => { if (!e.target.closest(".zk-menu")) setMenu(null); };
    window.addEventListener("pointerdown", away, true);
    return () => window.removeEventListener("pointerdown", away, true);
  }, [menu]);
  const openMenu = (e, row) => {
    e.preventDefault();
    if (!row.dir) setFocus(row.path);
    const abs = ZK_ROOT + row.path;
    // jj reads the ignore files on disk, which are @'s
    const ignore = isWC ? ["sep", { id: "ignore", label: "Ignore…" }] : [];
    const items = row.dir
      ? [{ id: "reveal", label: "Reveal in Finder", cmd: "open -R" }, "sep", { id: "copy:" + abs, label: "Copy path", shortcut: "⌘C" }, { id: "copy:" + row.path, label: "Copy relative path" }, ...ignore]
      : [{ id: "open", label: "Open in IntelliJ IDEA", cmd: "idea" }, { id: "reveal", label: "Reveal in Finder", cmd: "open -R" }, "sep",
        { id: "copy:" + abs, label: "Copy path", shortcut: "⌘C" }, { id: "copy:" + row.path, label: "Copy relative path" }, ...ignore, ...onDisk];
    setMenu({ x: e.clientX, y: e.clientY, items });
  };

  // The split: side by side from 780 wide, stacked below 740, the last layout between; the files' share per layout.
  const mainRef = React.useRef(null), splitRef = React.useRef(null);
  const [wide, setWide] = React.useState(null), [size, setSize] = React.useState({ w: 0, h: 0 }), [share, setShare] = React.useState(SPLIT);
  React.useLayoutEffect(() => {
    const ro = new ResizeObserver(() => {
      const w = mainRef.current ? mainRef.current.clientWidth : 0;
      setWide((was) => was === true ? w >= 740 : w >= 780);
      const s = splitRef.current; // the split's padding: 12 16 14
      if (s) setSize({ w: s.clientWidth - 32, h: s.clientHeight - 26 });
    });
    if (mainRef.current) ro.observe(mainRef.current);
    if (splitRef.current) ro.observe(splitRef.current);
    return () => ro.disconnect();
  }, [files.length]);
  const axis = wide ? "x" : "y", room = Math.max(0, (wide ? size.w : size.h) - 12);
  const minF = wide ? 220 : 110, maxF = room - (wide ? 320 : 140);
  const filesPx = Math.max(0, Math.min(maxF, Math.max(minF, share[axis] * room)));

  React.useEffect(() => { // Esc clears a split selection before it closes the panel
    if (isWC || !sel.size || editing) return;
    const k = (e) => { if (e.key === "Escape") { e.stopImmediatePropagation(); setSel(new Set()); } };
    window.addEventListener("keydown", k, true);
    return () => window.removeEventListener("keydown", k, true);
  }, [isWC, sel.size, editing]);

  const toggle = (ids) => {
    setSel((s) => { const n = new Set([...s].filter((id) => allIds.includes(id))); const on = ids.every((id) => n.has(id)); ids.forEach((id) => on ? n.delete(id) : n.add(id)); return n; });
    setPartSel((o) => { const n = { ...o }; ids.forEach((id) => delete n[id]); return n; });
  };
  // a hunk without parts is one part (DiffHunk, Story 10.43)
  const partsOf = (h) => new Set((h.parts || []).filter((p) => p != null)).size || 1;
  const togglePart = (h, p) => {
    const was = sel.has(h.id) ? [...Array(partsOf(h)).keys()] : partSel[h.id] || [];
    const next = was.includes(p) ? was.filter((x) => x !== p) : [...was, p];
    const whole = next.length === partsOf(h);
    setSel((s) => { const n = new Set(s); whole ? n.add(h.id) : n.delete(h.id); return n; });
    setPartSel((o) => ({ ...o, [h.id]: whole ? [] : next }));
  };
  const fileState = (f) => { const k = f.hunks.filter((h) => sel.has(h.id)).length, some = f.hunks.some((h) => (partSel[h.id] || []).length); return k === 0 && !some ? "none" : k === f.hunks.length ? "all" : "some"; };
  const allState = picked.size === 0 ? "none" : sel.size === allIds.length ? "all" : "some";
  const payload = (ids) => {
    const set = new Set(ids), fs = files.map((f) => ({ f, hs: f.hunks.filter((h) => set.has(h.id)) })).filter((x) => x.hs.length);
    const st = window.zkCount(fs.map((x) => ({ hunks: x.hs }))), whole = fs.every((x) => x.hs.length === x.f.hunks.length);
    const label = fs.length === 1 ? (whole ? fname(fs[0].f.path) : (ids.length === 1 ? "a hunk of " : ids.length + " hunks of ") + fname(fs[0].f.path)) : whole ? fs.length + " files" : ids.length + " hunks from " + fs.length + " files";
    return { kind: "diff", from: c.id, hunkIds: ids, files: fs.map((x) => ({ path: x.f.path, status: x.f.status })), whole, a: st.a, r: st.r, label };
  };
  const dragFile = (e, f) => { const ids = f.hunks.map((h) => h.id); beginDrag(e, payload(sel.size > 1 && ids.some((id) => sel.has(id)) ? [...sel] : ids)); };

  const actions = !mutable
    ? [<Button key="new" variant="primary" icon="plus" iconSize="md" onClick={() => onNew(c.id)} title={"jj new " + c.id.slice(0, 8)}>New change on top</Button>]
    : [
      isWC ? <Button key="new" onClick={() => onNew(c.id)} title="jj new — leave this change as it is and start a new one">New change</Button>
        : <Button key="edit" variant={composing ? "default" : "primary"} icon={<AtBadge size="sm"/>} onClick={onEdit} title="Move the working copy here — jj edit">Edit</Button>,
      // Story 10.48: a split button — the label squashes into the parent, the chevron offers both verbs.
      <SplitButton key="sq" label="Squash" onRun={onSquash} disabled={!canSquash}
        title={canSquash ? "jj squash -r " + c.id.slice(0, 8) : "Cannot squash merge commits without a specified destination"}
        onSelect={(id) => id === "squash" && onSquash()} items={[
        { id: "squash", label: "Squash into parent", cmd: "jj squash -r " + c.id.slice(0, 8), disabled: !canSquash, title: canSquash ? "jj squash -r " + c.id.slice(0, 8) : "Cannot squash merge commits without a specified destination" },
        // The kit keeps no line history, so nothing is ever absorbable here.
        { id: "absorb", label: "Absorb into ancestors", cmd: "jj absorb --from " + c.id.slice(0, 8), disabled: true, title: "Nothing to absorb: no hunk belongs to an earlier change." },
      ]} />,
      <Button key="ab" variant="danger" className="zk-push" onClick={onAbandon} title="jj abandon">Abandon</Button>,
    ];

  return (
    <Island shape="panel" className={"zk-ins" + (composing ? " is-composing" : "")} role="complementary" aria-label="Change details" data-screen-label={"Detail " + c.id}>
      <header className="zk-ins-hd">
        <span className="zk-ins-ids">
          <ZKCopyId {...window.zkCid(c)} sub="jj"/>
          <ZKCopyId id={c.commit} sub="git"/>
        </span>
        <span className="zk-ins-flags">
          {isWC && <Flag kind="wc">@ Working copy</Flag>}
          {c.immutable && <Flag icon={<Swatch/>} title={c.immWhy ? "Immutable · " + c.immWhy : "Part of trunk history"}>Immutable</Flag>}
          {!files.length && <Flag>Empty</Flag>}
          {c.merge && <Flag>Merge</Flag>}
          {c.conflict && <Flag kind="warn" icon="conflict">Conflict</Flag>}
        </span>
        <IconButton icon="close" iconSize="sm" size="sm" label="Close" title="Close (Esc)" onClick={onClose}/>
      </header>
      <div className="zk-ins-main" ref={mainRef}>
      {/* the top part: its natural height up to 48 %, then it scrolls (Story 10.38) */}
      <div className="zk-ins-top">
        {editing && mutable ? (
          <ZKDescribe c={c} onSave={(s, b) => { onDescribe(s, b); setEditing(false); }} onCancel={() => setEditing(false)}/>
        ) : (
          <div className={"zk-ins-title" + (mutable ? " is-editable" : "")} onClick={mutable ? () => setEditing(true) : undefined}
            onKeyDown={mutable ? (e) => { if (e.key === "Enter") { e.preventDefault(); setEditing(true); } } : undefined}
            role={mutable ? "button" : undefined} tabIndex={mutable ? 0 : undefined} title={mutable ? "Edit description — jj describe" : undefined}>
            <h2 className={"zk-ins-subj" + (undescribed ? " is-dim" : "")}>{undescribed ? (mutable ? "Describe this change…" : "(no description set)") : c.subject}{mutable && <Icon name="describe" size="sm" className="zk-ins-pen"/>}</h2>
            {c.description && <ZKDesc key={c.id} text={c.description}/>}
          </div>
        )}
        <div className="zk-ins-meta">
          {c.author && <span>{c.author}</span>}
          {c.date && <span>{c.date === "now" ? "just now" : c.date}</span>}
          {parents.length > 0 && <span className="zk-ins-parents">{parents.length > 1 ? "parents" : "parent"}&nbsp;{parents.map((p, i) => {
            // Each parent: its id with jj's prefix bold, then a jump that selects it — disabled outside the shown graph.
            const shown = !!(onSelectParent && parentShown && parentShown(p)), cid = window.zkCid(changeOf(p)), id8 = ChangeId.text({ ...cid, length: 8 });
            return (
              <React.Fragment key={p}>{i > 0 && " + "}<ZKCopyId {...cid}/>
                <button type="button" className="zk-ins-jump" disabled={!shown} onClick={() => onSelectParent(p)}
                  title={shown ? "Select parent " + id8 : "Parent " + id8 + " is not in the shown graph"} aria-label={"Select parent " + id8}><Icon name="parent" size="sm"/></button>
              </React.Fragment>
            );
          })}</span>}
        </div>
        {c.bookmarks.length > 0 && (
          <div className="zk-ins-bms">
            {c.bookmarks.map((b) => {
              const movable = b.state !== "remote" && !b.name.includes("@");
              return <BookmarkChip key={b.name} variant="tag" name={b.name} state={b.state} ahead={b.ahead} className={movable ? "is-grab" : ""}
                title={b.name + " — " + window.ZK_BM_STATE[b.state] + (movable ? " · drag onto a change to move it" : "")}
                onPointerDown={movable ? (e) => beginDrag(e, { kind: "bookmark", name: b.name, from: c.id }) : undefined}/>;
            })}
          </div>
        )}
        {!editing && <div className="zk-ins-act">{actions}</div>}
      </div>
          {files.length === 0 ? (
            <div className="zk-ins-body"><div className="zk-ch-empty">{isWC ? "No changes yet — whatever you edit in your editor lands here." : c.merge ? "A merge — no changes of its own." : "This change has no file changes."}</div></div>
          ) : (
          <div ref={splitRef} className={"zk-ins-split" + (wide ? " is-wide" : " is-narrow")}>
            <div className="zk-ins-files" style={{ flex: "0 0 " + filesPx + "px" }}>
            <div className="zk-ch-hd">
              {mutable && <Checkbox checked={allState === "all"} mixed={allState === "some"} onChange={() => { setSel(allState === "all" ? new Set() : new Set(allIds)); setPartSel({}); }} label={allState === "all" ? "Deselect all" : "Select all"}/>}
              <span className="zk-ch-title">Changes</span>
              <span className="zk-ch-meta">{files.length} {files.length === 1 ? "file" : "files"}</span>
              {viewedN > 0 && (
                <span className="zk-ch-viewed" title={viewedN + " of " + files.length + " files viewed"}>
                  {viewedN === files.length ? <><Icon name="check" size="xs"/>all viewed</> : <>{viewedN}/{files.length} viewed</>}
                  <button type="button" onClick={() => files.forEach((f) => setViewed(f.path, viewedN !== files.length))}>{viewedN === files.length ? "Reset" : "Mark all"}</button>
                </span>
              )}
              <Segmented size="sm" label="File list" value={view} onChange={setView} className="zk-ch-view"
                options={[{ value: "flat", icon: "list-flat", title: "Flat list" }, { value: "tree", icon: "list-tree", title: "Tree" }]}/>
            </div>
            <div className="zk-ch-files" role={view === "tree" ? "tree" : "list"}>
              {rows.map((r) => {
                if (r.dir) {
                  const ids = r.files.flatMap((f) => f.hunks.map((h) => h.id)), k = ids.filter((id) => sel.has(id)).length;
                  return <FileRow key={"d:" + r.path} open={r.open} name={r.name} path={r.path} depth={r.depth}
                    selectable={mutable} checked={k > 0 && k === ids.length} mixed={k > 0 && k < ids.length} onCheck={() => toggle(ids)}
                    onClick={() => toggleDir(r.path)} onContextMenu={(e) => openMenu(e, r)}/>;
                }
                const f = r.file, state = fileState(f), lifted = liftSet && f.hunks.every((h) => liftSet.has(h.id));
                return <FileRow key={f.path} status={f.status} path={f.path} tree={view === "tree"} depth={r.depth} selected={ff && ff.path === f.path} viewed={!!viewed[f.path]} lifted={!!lifted}
                  selectable={mutable} checked={state === "all"} mixed={state === "some"} onCheck={() => toggle(f.hunks.map((h) => h.id))}
                  onClick={() => setFocus(f.path)} onPointerDown={mutable ? (e) => dragFile(e, f) : undefined} onContextMenu={(e) => openMenu(e, r)}
                  title={mutable ? f.path + " — drag onto a change to move it there" : f.path}/>;
              })}
            </div>
            </div>
            {SplitDivider && <SplitDivider axis={axis} value={filesPx} min={minF} max={maxF} total={room} defaultValue={SPLIT_DEFAULT[axis] * room}
              onChange={(v) => setShare((s) => ({ ...s, [axis]: room ? v / room : s[axis] }))}
              onChangeEnd={(v) => { if (room) SPLIT[axis] = v / room; }}/>}
            <div className="zk-ins-diff">
            {ff && (
              <DiffView file={ff.path} copyPath={ZK_ROOT + ff.path} viewed={!!viewed[ff.path]} onViewedChange={(v) => setViewed(ff.path, v)}
                tools={<Segmented size="sm" label="Diff layout" value={diffMode} onChange={setDiffMode} options={[{ value: "unified", icon: "split-inline", title: "Unified" }, { value: "split", icon: "split-side", title: "Side by side" }]}/>}>
                {ff.hunks.map((h) => (
                  <DiffHunk key={h.id} oldStart={h.oldStart} newStart={h.newStart} lines={h.lines} mode={diffMode}
                    selectable={mutable} lifted={!!(liftSet && liftSet.has(h.id))}
                    parts={h.parts} picked={sel.has(h.id) ? [...Array(partsOf(h)).keys()] : partSel[h.id] || []} onTogglePart={(p) => togglePart(h, p)}/>
                ))}
              </DiffView>
            )}
            </div>
          </div>
          )}
      </div>
      {composing && <ZKComposer key={c.id + (isWC ? "w" : "s")} c={c} isWC={isWC} files={files} sel={picked}
        onRun={(ids, msg) => { (isWC ? onCommit : onSplit)(ids, msg); setSel(new Set()); setPartSel({}); }} onClear={() => { setSel(new Set()); setPartSel({}); }}/>}
      {menu && Menu && ReactDOM.createPortal(
        // a portal: the island's backdrop-filter would be the containing block of a fixed menu
        <div className="zk-menu" style={{ left: menu.x, top: menu.y }} onClick={(e) => e.stopPropagation()} onContextMenu={(e) => e.preventDefault()}>
          <Menu autoFocus items={menu.items} onClose={() => setMenu(null)}
            onSelect={(id) => { if (id && id.startsWith("copy:")) copyText(id.slice(5)); setMenu(null); }}/>
        </div>, document.body)}
    </Island>
  );
}

Object.assign(window, { ZKInspector });
})();
