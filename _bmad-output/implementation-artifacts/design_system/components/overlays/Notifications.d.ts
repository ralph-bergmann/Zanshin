import * as React from "react";

/** The bell's list: every message a toast showed, newest first, kept until Zanshin quits. The body of the pinned panel, and with `limit` of the bell's hover callout. States: filled · new (semibold) · folded (more than two lines; with names, the text and the first name) / unfolded · repeated ("3×", for VoiceOver "Happened 3 times") · row hover --fl-hover · empty. */
export interface NotificationsProps {
  /** newest first */
  messages?: NotificationMessage[];
  /** the callout: only the newest ones, then "+N more" */
  limit?: number;
  /** "+N more": pin the list */
  onMore?: () => void;
}
export interface NotificationMessage {
  id: string | number;
  /** the toast's tone: check in --text-dim · conflict in --warn · alert in --rem */
  tone?: "success" | "warn" | "error";
  /** the toast's text, line breaks kept; the drawn lines of a jj diagram in a `.zs-notif-dia` span, which scrolls sideways once unfolded; a bookmark's or a tag's name in a `.zs-notif-ref` (`role="button"`; in the list `tabIndex={0}` and a handler for Space and ↩), the link to its commit */
  text: React.ReactNode;
  /** the refs a Fetch or a Reload changed, as jj prints them but without quotes around a name, one line each, in mono below the text: `bookmark: main@origin [updated] tracked` (Reload's lines end after the bracket), with one space after each name. They never wrap. Folded: the text and the first name, cut at the right edge; unfolded: at most 20, scrolling sideways together, then "… and n more". The name in a line is a `.zs-notif-ref` too where it leads to a commit */
  names?: React.ReactNode[];
  /** what follows the names once unfolded: jj's warnings in --warn, the reasons why a remote could not be checked; shows only with `names` */
  after?: React.ReactNode;
  /** "just now", "12 min ago"; a repeated message's is the last time */
  when: string;
  /** how often the same failure came; shown from 2 */
  times?: number;
  /** not seen before the list opened */
  isNew?: boolean;
  /** the toast's buttons while they still work: Retry, Undo of the current operation */
  actions?: { label: string; onClick?: () => void; title?: string }[];
}
export declare function Notifications(props: NotificationsProps): JSX.Element;
