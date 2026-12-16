import React from "react";

// ChangeId — jj change id; the unique prefix is bold (prefix: its length, 2 by default), in search rows too.
// It draws a commit id of 8 characters too (length 8, its own prefix, no offset), so both kinds look the same side by side.
// offset: jj's /n of a divergent or hidden change, bold like the prefix; with an unknown prefix (0) nothing is bold.
// Immutable history has no mark here — the card's hatch carries it (the ◆ is retired).
// link: the inspector's parent id — dotted underline, solid accent while hovered or while its peek is open (.is-open).
export function ChangeId({ id = "", length = 5, prefix = 2, offset, link = false }) {
  const n = offset == null ? null : "/" + offset;
  return (
    <span className={"zs-cid" + (link ? " is-link" : "")}>
      <b>{id.slice(0, prefix)}</b>
      {id.slice(prefix, length)}
      {n && prefix > 0 ? <b>{n}</b> : n}
    </span>
  );
}

// the same characters as plain text, where no weight can show: spoken labels, tooltips
ChangeId.text = ({ id = "", length = 5, prefix = 2, offset }) => id.slice(0, Math.max(prefix, length)) + (offset == null ? "" : "/" + offset);
