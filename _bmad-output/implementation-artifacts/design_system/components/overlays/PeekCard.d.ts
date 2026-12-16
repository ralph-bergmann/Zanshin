import * as React from "react";

/** Hover card for a change (graph peek, stack rows, gap callouts, the inspector's parent link). States: shown after --delay-peek · flipped left near the right edge · immutable (eyebrow) · parent peek (distance line, action row). */
export interface PeekCardProps {
  /** change id, at least 8 characters shown */
  id?: string;
  /** length of the id's unique prefix, as ChangeId: default 2; 0 when it is unknown */
  prefix?: number;
  /** the id's `/n` when the change is divergent or hidden, as ChangeId */
  offset?: number;
  /** commit id, at least 8 characters shown, drawn as the change id beside it */
  commit?: string;
  /** length of the commit id's unique prefix, set bold; default 0, unknown: nothing is bold */
  commitPrefix?: number;
  subject: React.ReactNode;
  description?: string;
  /** clamp the description to this many lines (the parent peek: 2) */
  descLines?: number;
  author?: string;
  date?: string;
  /** file counts; pass {} for "No file changes", omit to hide the stats row */
  files?: { a?: number; m?: number; d?: number };
  added?: number;
  removed?: number;
  /** how to act: "Click: details · Double-click: jj edit · Drag: onto another change · Right-click: actions" (immutable: without the double-click) */
  hint?: string;
  /** the parent peek: how far back the parent is — "3 days earlier · 17 changes between them in the graph" */
  distance?: string;
  /** the parent peek: the button in the hint's place, at the right end — Select parent. With it the two ids are Tab stops */
  action?: React.ReactNode;
  /** the eyebrow above the subject: swatch + IMMUTABLE */
  immutable?: boolean;
  /** the head that locks it: "below trunk() · main", "tag v1.4.2", "release/1.5.x@origin, not tracked", "below a change by Bob", "your custom revset" */
  immutableWhy?: string;
  className?: string;
  style?: React.CSSProperties;
}
export declare function PeekCard(props: PeekCardProps): JSX.Element;
