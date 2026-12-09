import * as React from "react";

/** Tooltip: label (+ shortcut) over the jj command. --delay-tooltip (700ms) rest, at once while warm (--dur-tooltip-warm), hides by itself after hold (5s), fades out on --dur-exit; flips and clamps 8px inside the window. States: hidden · waiting (--delay-tooltip) · shown (flipped and clamped at the window edge) · warm (at once) · closing · spent (hid by itself: waits for the pointer to leave and come back). */
export interface TooltipProps {
  /** a control that runs a jj command: a plain sentence about what happens to your work ("Takes back the last operation") — never the control's label again, never a command or flag (sync #35) */
  label: React.ReactNode;
  /** the exact jj command, mono, second line */
  cmd?: string;
  /** plain-text shortcut, right of the label ("⌘N") */
  shortcut?: string;
  /** bottom (default, top-bar controls) · top · right (rail) · left */
  placement?: "bottom" | "top" | "right" | "left";
  /** the label is jj's own text (a refusal's `Caused by:` diagram, its hints): mono --fs-sm in --text, lines and spaces kept. With a diagram (a string label) the bubble is as wide as its widest diagram line, 300–640px and at most the window less 8px each side; diagram lines never wrap, a wider one is cut and opened with the marker in view; the words wrap */
  mono?: boolean;
  /** force it open (specimens) */
  open?: boolean;
  /** ms of rest before it shows: Settings › Appearance › "Show tooltips after" (0.3 · 0.5 · 0.7 · 1 · 1.5 · 2 s; default --delay-tooltip) */
  delay?: number;
  /** ms it stays before hiding by itself: "Hide tooltips after" (3 · 5 · 10 · 30 s · Never = null; default 5000) */
  hold?: number | null;
  children: React.ReactNode;
  className?: string;
}
export declare function Tooltip(props: TooltipProps): JSX.Element;
