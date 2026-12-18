import React from "react";
import { SettingsPage } from "./SettingsPage.jsx";
import { Icon } from "../brand/Icon.jsx";
import { Button } from "../actions/Button.jsx";

// ConfigFilePage — the GUI half of `jj config edit` (sync #20): a page inside each Settings tab, reached from the scope line's "Edit…"
// (General → --user, Project → --repo; the scope's first file, as the CLI picks). It takes the window's height; the window is resizable.
// Low, the editor keeps six lines: the heading, the well and the error scroll together (with their own padding, so the bar stands at the
// window's edge), Revert and Save stay below them. A refused Save scrolls to the error, Show to the marked spot; the next edit takes the
// mark and Show away, not the error. The editor: the file's exact text, monospaced, line numbers, no wrapping (long lines scroll sideways).
// Save (gold, ⌘S) — jj checks the
// text as TOML first (the CLI's re-edit loop): an error writes nothing, marks its span (gutter line + wavy underline), names line and column
// and shows jj's message; you keep editing or Revert (the CLI's "previous config will be restored"). After a save Settings reads the file
// again. Unsaved edits ask before Back, another tab or closing (onDirtyChange — the window asks with a ConfirmDialog). stale: the file
// changed on disk while you edited — a notice with Reload. onSave(text) returns null or { error: { message, start, end } } (text offsets).
function zsCfgPos(text, at) {
  const before = text.slice(0, at).split("\n");
  return { line: before.length, col: before[before.length - 1].length + 1 };
}
// where a view of this size at this scroll position must scroll to show from…to with 8px around it, its start first
function zsCfgNear(at, size, from, to) { return Math.max(0, Math.min(from - 8, Math.max(at, to + 8 - size))); }

export function ConfigFilePage({ scope = "user", path, text = "", back, project, onBack, onSave, onReload, onDirtyChange, stale = false,
  initialDraft, initialError = null, className = "" }) {
  const [draft, setDraft] = React.useState(initialDraft != null ? initialDraft : text);
  // with the text jj refused: its spot is marked only while the draft still is that text
  const [error, setError] = React.useState(initialError && { ...initialError, draft });
  const [saved, setSaved] = React.useState(false);
  const ta = React.useRef(null), gut = React.useRef(null), mir = React.useRef(null), scr = React.useRef(null), err = React.useRef(null);
  // a new saved text (a save, Reload) replaces the draft; the first render keeps initialDraft
  const mounted = React.useRef(false);
  React.useEffect(() => { if (mounted.current) { setDraft(text); setError(null); } mounted.current = true; }, [text]);
  const dirty = draft !== text;
  React.useEffect(() => { if (onDirtyChange) onDirtyChange(dirty); }, [dirty]);
  const lines = draft.split("\n").length;
  const pos = error ? zsCfgPos(error.draft, error.start) : null, marked = error && error.draft === draft;
  const sync = () => {
    const el = ta.current; if (!el) return;
    if (gut.current) gut.current.style.transform = "translateY(" + -el.scrollTop + "px)";
    if (mir.current) mir.current.style.transform = "translate(" + -el.scrollLeft + "px," + -el.scrollTop + "px)";
  };
  React.useLayoutEffect(sync, [draft, error]);
  // the caret to the marked spot, and the spot into the editor's view and the page's
  const show = () => {
    const el = ta.current, mark = mir.current.querySelector("mark"), page = scr.current;
    el.focus({ preventScroll: true }); el.setSelectionRange(error.start, error.start);
    el.scrollTop = zsCfgNear(el.scrollTop, el.clientHeight, mark.offsetTop, mark.offsetTop + mark.offsetHeight);
    el.scrollLeft = zsCfgNear(el.scrollLeft, el.clientWidth, mark.offsetLeft, mark.offsetLeft + mark.offsetWidth);
    sync();
    const top = el.parentNode.offsetTop + mark.offsetTop - el.scrollTop;
    page.scrollTop = zsCfgNear(page.scrollTop, page.clientHeight, top, top + mark.offsetHeight);
  };
  // a refusal shows from its heading: it comes before the spot, which Show leads to; a card's initialError takes no focus
  React.useLayoutEffect(() => { if (!error) return; if (mounted.current) show(); scr.current.scrollTop = err.current.offsetTop; }, [error]);
  const save = () => {
    if (!dirty) return;
    const res = onSave ? onSave(draft) : null;
    if (res && res.error) { setError({ ...res.error, draft }); return; }
    setError(null); setSaved(true); setTimeout(() => setSaved(false), 1600);
  };
  // the keys of the whole page, its buttons too; SettingsPage has taken ⌘[ already where the focus is inside it
  const onKey = (e) => {
    if (!(e.metaKey || e.ctrlKey) || e.defaultPrevented) return;
    if (e.key.toLowerCase() === "s") { e.preventDefault(); e.stopPropagation(); save(); }
    else if (e.key === "[" && onBack) { e.preventDefault(); onBack(); }
  };
  return (
    <div className={("zs-cfg-page " + className).trim()} onKeyDown={onKey}>
      <div className="zs-cfg-scroll" ref={scr}>
        <SettingsPage back={back} onBack={onBack} title="Config file"
          intro={scope === "user" ? "jj’s settings for every repository on this Mac, as TOML. The rows in General write here too."
            : <>jj’s settings for <b>{project || "this project"}</b> only. They win over your user config.</>}>
          <div className={"zs-cfg" + (error ? " has-error" : "")}>
            <div className="zs-cfg-bar">
              <code className="zs-cfg-path" title={path}>{path}</code>
              <span className={"zs-cfg-state" + (dirty ? " is-dirty" : "")}>{dirty ? "Edited" : saved ? <><Icon name="check" size="xs" />Saved</> : null}</span>
            </div>
            {stale && (
              <div className="zs-cfg-note" role="status">
                <Icon name="conflict" size="sm" /><span>The file changed on disk while you edited it.</span>
                <Button size="sm" onClick={onReload} title="Replaces your edits with the file on disk">Reload</Button>
              </div>
            )}
            <div className="zs-cfg-ed">
              <div className="zs-cfg-gut" aria-hidden="true"><div ref={gut}>{Array.from({ length: lines }, (_, i) => <span key={i} className={marked && pos.line === i + 1 ? "is-error" : undefined}>{i + 1}</span>)}</div></div>
              <div className="zs-cfg-text">
                <pre className="zs-cfg-mirror" aria-hidden="true" ref={mir}>{marked ? <>{draft.slice(0, error.start)}<mark>{draft.slice(error.start, error.end) || " "}</mark>{draft.slice(error.end)}</> : draft}{"\n"}</pre>
                <textarea ref={ta} value={draft} onChange={(e) => setDraft(e.target.value)} onScroll={sync} wrap="off" spellCheck={false} autoCapitalize="off" autoComplete="off" aria-label={"Contents of " + path} />
              </div>
            </div>
          </div>
          {error && (
            <div className="zs-cfg-err" role="alert" ref={err}>
              <Icon name="conflict" size="sm" />
              <div><b>Not saved: line {pos.line}, column {pos.col}</b><span className="zs-cfg-msg">{error.message}</span>
                <span className="zs-cfg-help">jj only writes a file it can read back. Fix the marked spot, or Revert to the saved file.</span></div>
              {marked && <Button size="sm" onClick={show}>Show</Button>}
            </div>
          )}
        </SettingsPage>
      </div>
      <div className="zs-cfg-ft">
        <span className="zs-cfg-key">⌘S saves</span>
        <Button size="md" disabled={!dirty} onClick={() => { setDraft(text); setError(null); }} title="Back to the saved file">Revert</Button>
        <Button size="md" variant="primary" disabled={!dirty} onClick={save} title="⌘S">Save</Button>
      </div>
    </div>
  );
}
ConfigFilePage.position = zsCfgPos;
