import React from "react";
import { Icon } from "../brand/Icon.jsx";

// Callout — hover preview for a rail button; the arrow points at the button it belongs to.
// arrow={false}: the inline hint inside a form (no title), one quiet sentence and its quiet action button. It is a
// status, not a tooltip: a tooltip must not hold a button, and the hint is announced when it appears.
export function Callout({ icon, title, count, arrow = true, className = "", style, children }) {
  return (
    <div role={arrow ? "tooltip" : "status"} className={["zs-callout", !arrow && "no-arrow", className].filter(Boolean).join(" ")} style={style}>
      {title && (
        <div className="zs-callout-hd">
          {icon && <Icon name={icon} size="md" />}
          <span>{title}</span>
          {count != null && <span className="zs-callout-n">{count}</span>}
        </div>
      )}
      <div className="zs-callout-bd">{children}</div>
    </div>
  );
}

// CalloutText — the quiet one-liner for empty states ("No open reviews.").
export function CalloutText({ children }) {
  return <div className="zs-callout-text">{children}</div>;
}
