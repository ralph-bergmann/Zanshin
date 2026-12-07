import * as React from "react";

/** The undo toast (and its refusal, warning and failure variants): a 36px glass pill (--control-lg), bottom centre; Undo / Redo / Retry 26px. warn and error are tinted (--warn-bg / --rem-bg) with an edge in their colour. Every toast goes by itself: --dur-toast-hold, plus --dur-toast-line per further line, at most --dur-toast-hold-max. States: in · success / warn / error · hover (its time paused) · replaced · closing · in the stack (.zs-toasts, the newest three). */
export interface ToastProps {
  children?: React.ReactNode;
  /** success (default, neutral) · warn (refused — nothing changed; or done with jj warnings) · error (failed — offer Retry) */
  tone?: "success" | "warn" | "error";
  /** jj's refusal, jj's warnings, a failed update-stale, or a report of several lines (at most 12): the text wraps, line breaks are kept and the pill grows with them, at least 36px high, its corners those of the one-line pill */
  multiline?: boolean;
  onUndo?: () => void;
  undoLabel?: string;
  /** a second quiet pill, e.g. { label: "Retry", onClick, title: "jj git fetch" } */
  action?: { label: string; onClick?: () => void; title?: string };
  onClose?: () => void;
  /** play the exit: slide 8px down + fade, --dur-exit-lg */
  closing?: boolean;
  /** replaced by a newer toast: fade in place, --dur-exit */
  replaced?: boolean;
  className?: string;
  style?: React.CSSProperties;
}
export declare function Toast(props: ToastProps): JSX.Element;
