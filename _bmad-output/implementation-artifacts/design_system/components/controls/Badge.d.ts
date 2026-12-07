/** Count badge: 15px pill, mono 9.5/700, tabular. accent (act on it), neutral, warn or error (unseen messages). States: hidden (0) · in · count change (rolls in) · out · dot · accent (with its --accent-line edge) / neutral / warn (--warn) / error (--rem), the last two with --fl-bg-solid as ink and no edge. */
export interface BadgeProps {
  /** number, text, or true for a dot; 0 / null hides it */
  count?: number | string | boolean | null;
  /** above this shows "max+" (default 99) */
  max?: number;
  /** warn and error: the bell's unseen jj warnings and failures; error as soon as one failure is among them */
  tone?: "accent" | "neutral" | "warn" | "error";
  label?: string;
  className?: string;
}
export declare function Badge(props: BadgeProps): JSX.Element;
