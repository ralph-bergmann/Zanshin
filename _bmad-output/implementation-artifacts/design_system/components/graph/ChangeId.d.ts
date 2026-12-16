import * as React from "react";

/** jj change id with bold unique prefix; a commit id of 8 characters too (`length={8}`, its own prefix, no offset). States: rest · link (dotted underline) · link hovered or open (solid --accent underline) — no mark for immutable (immutable has no mark here — the card's hatch carries it; the ◆ is retired). */
export interface ChangeIdProps {
  id: string;
  /** characters shown, default 5 (8 in detailed cards, menus, toasts, search rows) */
  length?: number;
  /** length of the unique prefix, set bold, default 2; in a search row too, whatever was typed; 0 when it is unknown */
  prefix?: number;
  /** jj's `/n` of a divergent or hidden change (0 is its newest commit), bold like the prefix; omit it for any other change */
  offset?: number;
  /** the inspector's parent id: reads as a link (dotted underline; solid --accent on hover or with .is-open while its parent peek shows) */
  link?: boolean;
}
export declare function ChangeId(props: ChangeIdProps): JSX.Element;
export declare namespace ChangeId {
  /** the id as shown, as plain text ("xsytz/1"): for a spoken label or a tooltip, which carry no weight */
  function text(props: Omit<ChangeIdProps, "link">): string;
}
