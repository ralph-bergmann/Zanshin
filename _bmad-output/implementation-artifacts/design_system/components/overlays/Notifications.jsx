import React from "react";
import { Icon } from "../brand/Icon.jsx";

const ZS_NOTIF_ICON = { success: "check", warn: "conflict", error: "alert" };

// One message: the glyph of its tone, its text, folded to two lines while it has more, then its time and its buttons.
function ZsNotification({ tone = "success", text, when, times = 1, isNew = false, actions = [] }) {
  const ref = React.useRef(null);
  const [long, setLong] = React.useState(false);
  const [open, setOpen] = React.useState(false);
  // Only the folded text can tell: unfolded, nothing is cut off.
  React.useLayoutEffect(() => { if (!open) setLong(ref.current.scrollHeight > ref.current.clientHeight + 1); });
  return (
    <li className={["zs-notif", tone !== "success" && "is-" + tone, isNew && "is-new"].filter(Boolean).join(" ")}>
      <span className="zs-notif-ic"><Icon name={ZS_NOTIF_ICON[tone]} size="md" /></span>
      <div className="zs-notif-b">
        <div ref={ref} className={"zs-notif-t" + (open ? "" : " is-folded")}>{text}</div>
        <div className="zs-notif-f">
          <span aria-label={times > 1 ? when + " · Happened " + times + " times" : undefined}>{when}{times > 1 && " · " + times + "×"}</span>
          {long && <button type="button" aria-expanded={open} onClick={() => setOpen(!open)}>{open ? "Show less" : "Show more"}</button>}
          {actions.map((a) => <button key={a.label} type="button" title={a.title} onClick={a.onClick}>{a.label}</button>)}
        </div>
      </div>
    </li>
  );
}

// Notifications — what the bell bottom left keeps: every message a toast showed, newest first. The body of the pinned panel, and with
// `limit` of the bell's hover callout (the newest three and "+N more").
export function Notifications({ messages = [], limit, onMore }) {
  if (!messages.length) return <p className="zs-notif-empty">No messages yet. Everything that shows at the bottom is kept here until you quit Zanshin.</p>;
  const shown = limit ? messages.slice(0, limit) : messages;
  const more = messages.length - shown.length;
  return (
    <>
      <ul className="zs-notifs" aria-label="Notifications">{shown.map(({ id, ...m }) => <ZsNotification key={id} {...m} />)}</ul>
      {more > 0 && <button type="button" className="zs-notif-more" onClick={onMore}>+{more} more</button>}
    </>
  );
}
