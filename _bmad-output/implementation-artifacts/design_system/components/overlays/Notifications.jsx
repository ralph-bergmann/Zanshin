import React from "react";
import { Icon } from "../brand/Icon.jsx";

const ZS_NOTIF_ICON = { success: "check", warn: "conflict", error: "alert" };
// The most names an unfolded row shows: about 320 px, under half the panel on a laptop.
const ZS_NOTIF_NAMES = 20;

// One message: the glyph of its tone, its text, folded to two lines while it has more, then its time and its buttons.
// A message with names (the refs a Fetch or a Reload changed) shows them below its text in jj's lines, then `after`;
// folded, it shows its text and the first name (in the app VoiceOver reads every line, folded too). The names never wrap:
// unfolded they scroll sideways together, folded the one shown is cut at the right edge. A ref's name in `text` or `names` is
// a link to its commit: a `.zs-notif-ref` from the caller, who knows where it leads.
function ZsNotification({ tone = "success", text, names = [], after, when, times = 1, isNew = false, actions = [] }) {
  const ref = React.useRef(null);
  const namesRef = React.useRef(null);
  const [cut, setCut] = React.useState(false);
  const [open, setOpen] = React.useState(false);
  const [wide, setWide] = React.useState(false);
  const listed = names.length > 0;
  const long = listed ? names.length > 1 || after != null : cut;
  const scrolls = open || !long;
  // Only the folded text can tell: unfolded, nothing is cut off.
  React.useLayoutEffect(() => { if (!open && !listed) setCut(ref.current.scrollHeight > ref.current.clientHeight + 1); });
  React.useLayoutEffect(() => { if (listed) setWide(scrolls && namesRef.current.scrollWidth > namesRef.current.clientWidth); });
  const shown = open ? names.slice(0, ZS_NOTIF_NAMES) : names.slice(0, 1);
  const more = names.length - shown.length;
  return (
    <li className={["zs-notif", tone !== "success" && "is-" + tone, isNew && "is-new"].filter(Boolean).join(" ")}>
      <span className="zs-notif-ic"><Icon name={ZS_NOTIF_ICON[tone]} size="md" /></span>
      <div className="zs-notif-b">
        <div ref={ref} className={"zs-notif-t" + (open || listed ? "" : " is-folded")}>
          {text}
          {listed && <span ref={namesRef} className={["zs-notif-names", scrolls && "is-scroll", wide && "is-wide"].filter(Boolean).join(" ")}>{shown.map((name, i) => <React.Fragment key={i}>{i > 0 && "\n"}{name}</React.Fragment>)}</span>}
          {listed && open && more > 0 && <span className="zs-notif-after">… and {more} more</span>}
          {listed && open && after != null && <span className="zs-notif-after">{after}</span>}
        </div>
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
  if (!messages.length) return <p className="zs-notif-empty">No messages yet. Short messages that pop up while you work are kept here until you quit Zanshin.</p>;
  const shown = limit ? messages.slice(0, limit) : messages;
  const more = messages.length - shown.length;
  return (
    <>
      <ul className="zs-notifs" aria-label="Notifications">{shown.map(({ id, ...m }) => <ZsNotification key={id} {...m} />)}</ul>
      {more > 0 && <button type="button" className="zs-notif-more" onClick={onMore}>+{more} more</button>}
    </>
  );
}
