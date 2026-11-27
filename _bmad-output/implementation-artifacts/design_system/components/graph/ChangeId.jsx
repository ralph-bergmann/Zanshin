import React from "react";

// ChangeId — jj change id; the unique prefix is bold (2 characters by default; search rows bold the typed prefix).
// Immutable history has no mark here — the card's hatch carries it (the ◆ is retired).
// link: the inspector's parent id — dotted underline, solid accent while hovered or while its peek is open (.is-open).
export function ChangeId({ id = "", length = 5, prefix = 2, link = false }) {
  return (
    <span className={"zs-cid" + (link ? " is-link" : "")}>
      <b>{id.slice(0, prefix)}</b>
      {id.slice(prefix, length)}
    </span>
  );
}
