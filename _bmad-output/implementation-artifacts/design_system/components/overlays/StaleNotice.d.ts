import * as React from "react";

/** "Working copy is stale" — a project-level notice over the graph (not a menu: jj refuses the workspace list too). States: notice only (sentence + command, Copy) · with the action (Update working copy, the command in its tooltip) · busy. With `watcher` and no `command`: "The graph may be out of date" in the same slot — the watcher's message as the sentence's tooltip, a quiet Reload (⌘R). With `command` given, the stale notice wins: a stale working copy takes the slot. */
export interface StaleNoticeProps {
  /** default "jj workspace update-stale"; given, it shows the stale notice even with `watcher` */
  command?: string;
  /** offers "Update working copy" — runs the command, then the result toast */
  onUpdate?: () => void;
  onCopy?: () => void;
  /** the file watcher's error message: shows the watcher-failed variant when no `command` is given */
  watcher?: string;
  /** the watcher-failed variant's Reload — the app's Reload (⌘R) */
  onReload?: () => void;
  busy?: boolean;
  className?: string;
  style?: React.CSSProperties;
}
export declare function StaleNotice(props: StaleNoticeProps): JSX.Element;
