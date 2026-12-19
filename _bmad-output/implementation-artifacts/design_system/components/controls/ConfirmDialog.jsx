import React from "react";
import { Icon } from "../brand/Icon.jsx";
import { Button } from "../actions/Button.jsx";
import { useSheetFocus } from "../surfaces/Dialog.jsx";

// ConfirmDialog — only for what jj undo can't take back. Everything else acts and offers Undo; pushing has its own sheet (PushDialog).
// ↩ runs the default button wherever the focus is; Space presses the focused button.
// tone destructive: the filled red button is the dialog's one primary; Cancel is the default and focused, ⌘↩ confirms.
// tone warn / default: the gold primary is the default and focused, ↩ confirms. Esc and Cancel cancel — a click on the scrim does nothing; Tab stays inside; focus returns.
// The 18px modal sheet (--dur-dialog in, glide; --dur-exit-lg out).
// choices: one decision with commands that differ (Story 10.44's delete sheet) — a radio group of rows, each its label (+ "default"),
// its commands (mono, one per line) and a note; a danger row in --rem. The choice's commands replace the one-command well.
// secondaryLabel: a third choice between Cancel and the confirm button (quiet, like Cancel); the "⌘↩ confirms" hint gives way to it.
// confirmLabel null: no confirm button — the choices are Cancel and the secondary one, Cancel is the default and focused.
export function ConfirmDialog({ title, children, cmd, choices, value, defaultValue, onChoose, choicesLabel = "Choices", confirmLabel = "Confirm", secondaryLabel, cancelLabel = "Cancel", tone = "destructive", onConfirm, onSecondary, onCancel, busy = false, closing = false, scrim = true, width = 420 }) {
  const box = React.useRef(null);
  const id = React.useId();
  const destructive = tone === "destructive";
  const confirms = confirmLabel != null;
  const [own, setOwn] = React.useState(defaultValue);
  const chosen = value !== undefined ? value : own;
  const choose = (v) => { setOwn(v); onChoose && onChoose(v); };
  useSheetFocus(box, destructive || !confirms ? '[data-k="cancel"]' : '[data-k="ok"]');
  // ↩ runs the default button wherever the focus is (macOS): preventDefault keeps a focused native button from taking it.
  // Space stays with the focused button. ⌘↩ confirms a destructive dialog; ⌃↩ is the Mac's context-menu key. While busy ↩ does nothing.
  const onKey = (e) => {
    if (e.key === "Escape") { e.preventDefault(); onCancel && onCancel(); }
    else if (e.key === "Enter" && !e.altKey && !e.ctrlKey) {
      e.preventDefault();
      if (busy) return;
      const run = e.metaKey ? (destructive && confirms ? onConfirm : null) : (destructive || !confirms ? onCancel : onConfirm);
      run && run();
    }
  };
  const sheet = (
    <div ref={box} role="alertdialog" aria-modal="true" aria-labelledby={id + "t"} aria-describedby={id + "d"} className={"zs-alert is-" + tone}
      style={{ width }} onKeyDown={onKey} onMouseDown={(e) => e.stopPropagation()}>
      <div className="zs-alert-hd">
        {tone === "warn" && <Icon name="conflict" size="lg" className="zs-alert-ic" />}
        <h2 id={id + "t"} className="zs-alert-title">{title}</h2>
      </div>
      <div id={id + "d"} className="zs-alert-body">{children}</div>
      {choices && (
        <div className="zs-alert-choices" role="radiogroup" aria-label={choicesLabel}>
          {choices.map((c) => (
            <button key={c.id} type="button" role="radio" aria-checked={chosen === c.id}
              className={"zs-alert-choice" + (chosen === c.id ? " is-on" : "") + (c.danger ? " is-danger" : "")} onClick={() => choose(c.id)}>
              <span className={"zs-radio" + (chosen === c.id ? " is-on" : "")} aria-hidden="true"><span className="zs-radio-dot" /></span>
              <span className="zs-alert-choice-t">
                <span className="zs-alert-choice-l">{c.label}{c.id === defaultValue && <span className="zs-alert-default">default</span>}</span>
                <code className="zs-alert-choice-cmd">{c.cmd.join("\n")}</code>
                {c.note && <span className="zs-alert-choice-n">{c.note}</span>}
              </span>
            </button>
          ))}
        </div>
      )}
      {cmd && !choices && <code className="zs-alert-cmd">{cmd}</code>}
      <div className="zs-alert-ft">
        {destructive && confirms && !secondaryLabel && <span className="zs-alert-key">⌘↩ confirms</span>}
        <Button size="md" data-k="cancel" onClick={onCancel}>{cancelLabel}</Button>
        {secondaryLabel && <Button size="md" data-k="second" onClick={onSecondary}>{secondaryLabel}</Button>}
        {confirms && <Button size="md" data-k="ok" variant={destructive ? "destructive" : "primary"} busy={busy} onClick={onConfirm} title={destructive ? "⌘↩" : "↩"}>{confirmLabel}</Button>}
      </div>
    </div>
  );
  return scrim ? <div className={"zs-scrim" + (closing ? " is-closing" : "")}>{sheet}</div> : sheet;
}
