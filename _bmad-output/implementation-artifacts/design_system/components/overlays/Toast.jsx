import React from "react";
import { Icon } from "../brand/Icon.jsx";

// Toast — every graph edit can be taken back. Glass pill at the bottom centre: what happened (ids in mono), Undo (jj undo), dismiss.
// tone: success (default — past tense + Undo, neutral) · warn (refused, or done with jj warnings) · error (failed — action Retry). warn and
// error take their colour as a tint and an edge (sync #35). Every toast goes by itself: 6.5s, 1.5s more per further line, at most 15s; the
// newest three show in .zs-toasts, the newest lowest (sync #43). replaced → the old fades in place, the new rises in. closing → slides down and fades.
// multiline → a report of several lines: the pill grows with them.
export function Toast({ children, tone = "success", multiline = false, onUndo, undoLabel = "Undo", action, onClose, closing = false, replaced = false, className = "", style }) {
  const icon = tone === "warn" ? "conflict" : tone === "error" ? "alert" : null;
  const cls = ["zs-toast", tone !== "success" && "is-" + tone, multiline && "is-multiline", closing && "is-closing", replaced && "is-replaced", className].filter(Boolean).join(" ");
  return (
    <div role={tone === "error" ? "alert" : "status"} className={cls} style={style}>
      {icon && <span className="zs-toast-ic"><Icon name={icon} size="md" /></span>}
      <span className="zs-toast-t">{children}</span>
      {onUndo && <button type="button" className="zs-toast-undo" onClick={onUndo} title="jj undo">{undoLabel}</button>}
      {action && <button type="button" className="zs-toast-undo" onClick={action.onClick} title={action.title}>{action.label}</button>}
      {onClose && <button type="button" className="zs-toast-x" onClick={onClose} aria-label="Dismiss"><Icon name="close" size="xs" /></button>}
    </div>
  );
}
