import React from "react";
import { ChangeId } from "./ChangeId.jsx";

// StackCard — a linear run of ≥ 2 changes (one parent, one child, no bookmark, not @) folded into one card.
// The count bubble leads; the meta line shows the range oldest‥newest, the way its date runs (from = bottom member,
// to = top member; sync #23).
// immutable: every member is — the front card is hatched like a ChangeCard.
export function StackCard({ count, subject, from = "", fromPrefix, fromOffset, to = "", toPrefix, toOffset, author, date, detailed = true, immutable = false, width, className = "", style, ...rest }) {
  const cls = ["zs-card is-stack", !detailed && "is-compact", immutable && "is-immutable", className].filter(Boolean).join(" ");
  return (
    <div role="button" tabIndex={0} className={cls} style={{ width, ...style }} title={count + " changes — click to expand"} {...rest}>
      <div className="zs-card-line">
        <span className="zs-stack-n">{count}</span>
        <span className="zs-card-subj">{subject}</span>
      </div>
      {detailed && (
        <div className="zs-card-line zs-card-meta">
          <span className="zs-cid"><ChangeId id={from} prefix={fromPrefix} offset={fromOffset} /><span className="zs-range-sep">‥</span><ChangeId id={to} prefix={toPrefix} offset={toOffset} /></span>
          {author && <span className="zs-card-meta-t au">{author}</span>}
          {date && <span className="zs-card-meta-t">{date}</span>}
        </div>
      )}
    </div>
  );
}
