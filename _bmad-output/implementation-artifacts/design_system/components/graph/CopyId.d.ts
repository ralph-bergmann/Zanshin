import * as React from "react";

/** A change id or commit id that copies itself. States: rest · hover (title "Click to copy" over the full id) · focus (accent ring) · copied ("Copied" under it for 1.3 s) · failed (the full id as selectable text under it). */
export interface CopyIdProps {
  /** the full id; at least 8 characters of it show, more when its unique prefix is longer */
  id: string;
  /** length of the id's unique prefix, as ChangeId: default 2; 0 when it is unknown */
  prefix?: number;
  /** a change id's `/n` when the change is divergent or hidden, as ChangeId; it is copied too. A commit id has none */
  offset?: number;
  /** the faint, lowered word after the id: "jj" after a change id, "git" after a commit id */
  tool?: "jj" | "git";
  /** -1 where a card shows for the pointer alone, as the hover peek does; default 0 */
  tabIndex?: number;
}
export declare function CopyId(props: CopyIdProps): JSX.Element;
