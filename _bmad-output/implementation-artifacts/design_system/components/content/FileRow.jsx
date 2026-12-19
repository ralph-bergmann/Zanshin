import React from "react";
import { Icon } from "../brand/Icon.jsx";
import { Checkbox } from "../forms/Checkbox.jsx";

// FileRow — one changed file in the inspector's Files list (Story 10.39, calmed in Story 10.42): the name first, then its quiet word —
// "new" (A), "deleted" (D), "from <old>" (R / C with from: the old name, the old path when the folder changed), nothing for a
// modification — then (flat) its folder dimmed and cut in its middle: the head gives way first, then the last folder, then the name
// with its word. No status letter, no +/− counts. selectable reserves a 22 px check column at the row's left edge; inside a pane with
// .zs-check-reveal its unchecked box shows only on hover or focus. viewed shows a green check and dims name and folder; lifted = being
// dragged. tree: the name only, indented 14 × depth + 20 (after the check column, else after 8 px). A folder row of the tree: pass open —
// the folder glyph open or closed (no chevron, no count), then the name (a joined chain reads "a/b/c"); indented 14 × depth.
// masked (Story 10.49): a file mask hides the row and it shows anyway — the row at .55, eye-off after the name.
// conflict (sync #35): the conflict glyph after the name and its word, outside the name so viewed never dims it; a folder row passes
// it when a file below it is conflicted. The tooltip and VoiceOver add "conflict".
// Keyboard (a list, one Tab stop — the selected row): ↑ ↓ move to the next row and call its onSelect · ↩ acts as a click · Space
// toggles the checkbox, which takes no focus of its own. The app's list has more keys (FileRow.prompt.md).
function zsFileKeys(e, { onClick, toggle }) {
  if (e.target !== e.currentTarget || e.ctrlKey || e.metaKey || e.altKey || e.shiftKey) return;
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault();
    const next = e.key === "ArrowDown" ? e.currentTarget.nextElementSibling : e.currentTarget.previousElementSibling;
    if (next && next.matches(".zs-file")) next.focus();
  } else if (e.key === "Enter" && onClick) { e.preventDefault(); if (!e.repeat) onClick(e); }
  else if (e.key === " ") { e.preventDefault(); if (toggle && !e.repeat) toggle(); }
}
export function FileRow({ status = "M", path = "", from, name, folder, tree = false, depth = 0, open, selected = false, viewed = false, masked = false, conflict = false, lifted = false, selectable = false, checked = false, mixed = false, onCheck, onClick, onSelect, tabIndex, className = "", ...rest }) {
  const isDir = open !== undefined;
  const file = name ?? path.split("/").pop();
  const dir = folder ?? (path.includes("/") ? path.slice(0, path.lastIndexOf("/") + 1) : "");
  const cut = dir.lastIndexOf("/", dir.length - 2);
  // the folder of path itself, never the folder display prop: same folder → the old name only
  const folderOf = (p) => (p.includes("/") ? p.slice(0, p.lastIndexOf("/") + 1) : "");
  const note = isDir ? null
    : status === "A" ? <span className="zs-file-note is-new">new</span>
    : status === "D" ? <span className="zs-file-note is-del">deleted</span>
    : (status === "R" || status === "C") && from ? <span className="zs-file-note is-from">from {folderOf(from) === folderOf(path) ? from.split("/").pop() : from}</span>
    : null;
  const indent = isDir ? depth * 14 : tree ? depth * 14 + 20 : 0;
  const focus = (e) => { if (onSelect && e.target === e.currentTarget && e.currentTarget.matches(":focus-visible")) onSelect(); };
  // Space does what a click on the box does: mixed becomes checked
  const toggle = selectable && onCheck ? () => onCheck(mixed ? true : !checked) : undefined;
  return (
    <div role={tree || isDir ? "treeitem" : "listitem"} aria-expanded={isDir ? open : undefined} aria-current={selected || undefined} tabIndex={tabIndex != null ? tabIndex : selected ? 0 : -1}
      className={["zs-file", isDir && "is-dir", selectable && "has-gut", selected && "is-sel", viewed && "is-viewed", masked && "is-masked", lifted && "is-lifted", className].filter(Boolean).join(" ")}
      onClick={onClick} onFocus={focus} onKeyDown={(e) => zsFileKeys(e, { onClick, toggle })} title={(masked ? (path || file) + " · hidden by a file mask" : from ? from + " → " + path : path || file) + (conflict ? " · conflict" : "")} {...rest}>
      {/* a press focuses a button even with tabIndex −1, and the list's keys act on the row: the prevented mousedown keeps the focus there */}
      {selectable && <span className="zs-file-gut"><Checkbox size="sm" checked={checked} mixed={mixed} onChange={onCheck} label={path || file} tabIndex={-1} onMouseDown={(e) => e.preventDefault()} /></span>}
      <span className="zs-file-ind" style={indent ? { paddingLeft: indent } : undefined}>
        {isDir && <span className="zs-file-fold"><Icon name={open ? "folder-open" : "folder"} size="md" /></span>}
        <span className="zs-file-name">{file}{note}{masked && !isDir && <span className="zs-file-mask" aria-label="hidden by a file mask"><Icon name="eye-off" size="sm" /></span>}</span>
        {conflict && <span className="zs-file-cf" aria-label="conflict"><Icon name="conflict" size="sm" /></span>}
        {!tree && !isDir && dir && <span className="zs-file-dir"><span className="h">{dir.slice(0, cut + 1)}</span><span className="t">{dir.slice(cut + 1)}</span></span>}
      </span>
      {viewed && <span className="zs-file-vw" title="Viewed"><Icon name="check" size="xs" /></span>}
    </div>
  );
}
