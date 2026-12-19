import React from "react";
import { ChangeId } from "./ChangeId.jsx";

// CopyId — a change id or a commit id that copies itself: the id as ChangeId draws both kinds, at least 8 characters, then a faint,
// lowered subscript (tool: jj / git). A click copies the FULL id, /n included ("Click to copy" over it; "Copied" briefly; a Tab
// stop, Enter / Space copy too); a failed clipboard write shows the full id as selectable text until a click outside or Esc.
export function CopyId({ id = "", prefix, offset, tool, tabIndex = 0 }) {
  const full = ChangeId.text({ id, length: id.length, offset });
  const [state, setState] = React.useState(null); // null · "copied" · "failed"
  const root = React.useRef(null), timer = React.useRef(0);
  React.useEffect(() => {
    if (state !== "failed") return;
    const k = (e) => { if (e.key === "Escape") { e.stopImmediatePropagation(); setState(null); } };
    const out = (e) => { if (!root.current.contains(e.target)) setState(null); };
    window.addEventListener("keydown", k, true); window.addEventListener("mousedown", out, true);
    return () => { window.removeEventListener("keydown", k, true); window.removeEventListener("mousedown", out, true); };
  }, [state]);
  const copy = () => navigator.clipboard.writeText(full).then(
    () => { setState("copied"); clearTimeout(timer.current); timer.current = setTimeout(() => setState((s) => (s === "copied" ? null : s)), 1300); },
    () => setState("failed"));
  return (
    <span ref={root} className="zs-copyid" title={"Click to copy\n" + full} role="button" tabIndex={tabIndex} onClick={copy}
      onKeyDown={(e) => { if (!e.ctrlKey && e.target === e.currentTarget && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); copy(); } }}>
      <ChangeId id={id} length={8} prefix={prefix} offset={offset} />{tool && <sub>{tool}</sub>}
      {state === "copied" && <span className="zs-copyid-tip">Copied</span>}
      {state === "failed" && <span className="zs-copyid-pop" onClick={(e) => e.stopPropagation()}>{full}</span>}
    </span>
  );
}
