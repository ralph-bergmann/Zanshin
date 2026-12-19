import React from "react";
import { Icon } from "../brand/Icon.jsx";
import { Button } from "../actions/Button.jsx";
import { Checkbox } from "../forms/Checkbox.jsx";
import { Chip } from "../controls/Chip.jsx";
import { ProgressBar } from "../controls/ProgressBar.jsx";
import { Skeleton } from "../controls/Skeleton.jsx";
import { ChangeId } from "../graph/ChangeId.jsx";
import { Tooltip } from "../controls/Tooltip.jsx";
import { useSheetFocus } from "../surfaces/Dialog.jsx";

// the colour of a line by its kind; a forward move is quiet
const ZS_TONE = { new: "new", backward: "warn", sideways: "warn", delete: "warn" };
// commit checks (jj checks every commit a ref or change would send) — three can be allowed by a flag: [reason, flag, chip, allow key, what allowing does]
const ZS_ALLOW = {
  "empty-description": ["has no description", "--allow-empty-description", "Allow empty descriptions", "emptyDescription", "Pushes commits without a description too."],
  private: ["is private (git.private-commits)", "--allow-private", "Allow private commits", "private", "Pushes commits that git.private-commits marks as private too."],
  conflicts: ["has conflicts", "--allow-conflicts", "Allow conflicts", "conflicts", "Pushes commits with unresolved conflicts too."],
};
// refusals without a flag: jj's reason, the command its hint names (none where jj names none), the plain explanation for Git
// switchers (one or two sentences, the Git term next to the jj one — sync #19) and the fix-it: a quiet chip that runs the hint's
// command (its tooltip: what it does, then the command), then the window re-runs its dry runs. A ref you don't track that is conflicted on
// the remote has the explanation alone: jj's hint there is to track it, which would make yours conflicted too
const ZS_HARD = {
  "no-author": { text: () => "has no author and/or committer set", help: () => "Git would take your name from user.name and user.email; jj needs them set too (Settings › General)." },
  conflicted: { text: (n, r) => (r ? n + "@" + r : n) + " is conflicted", hint: () => "jj git fetch",
    help: (n, r) => r ? r + "’s " + n + " moved two ways since your last fetch. Fetching brings it up to date." : "Your " + n + " points at more than one commit — like a branch that moved two ways. Point it at one commit first.",
    fix: (n, r) => r ? ["Fetch", "jj git fetch", "Brings the remote’s bookmarks up to date."] : null },
};
// sync #35: the remote has a ref of this name you don't track (jj refuses that even with --bookmark). Equal, or yours ahead: the row
// ticks, and the push tracks it first — `jj bookmark track <n>@<r>` above the push line. The remote's ahead (tracking would move yours
// forward and push nothing) or both moved (tracking would leave yours conflicted): the row can't be ticked and asks.
const zsTrack = (b, r) => (b.type === "tag" ? "jj tag track " : "jj bookmark track ") + b.name + "@" + r;
const ZS_UNTRACKED = {
  behind: { kind: ["behind", "none"], note: (n, r) => <>{r}’s <code>{n}</code> is ahead of yours — there is nothing to push.</>,
    acts: (b, r) => [["Bring it in", "track", zsTrack(b, r), "Moves your " + b.name + " forward to " + r + "’s."]] },
  diverged: { kind: ["diverged", "warn"], note: (n, r) => <>{r} already has a different <code>{n}</code>.</>,
    acts: (b, r) => [["Bring it in", "track", zsTrack(b, r), "Your " + b.name + " then holds both, as a conflict you resolve in the graph."],
      ...(b.type === "tag" ? [] : [["Rename mine…", "rename", "jj bookmark rename " + b.name + " " + b.name + "-2", "Pushes yours under another name."]])] },
};
const zsTracksFirst = (t) => t.untracked === "equal" || t.untracked === "ahead";
const zsList = (x) => (x == null ? [] : Array.isArray(x) ? x : [x]);
const zsKey = (b) => (b.type === "tag" ? "tag:" : "") + b.name;
const zsLabel = (b) => (b.type === "tag" ? "tag " : "") + b.name;
// a ref's --dry-run result on one remote: its own entry in `remotes`, else the top-level fields (one remote, or the same everywhere)
const zsAt = (b, r) => (b.remotes ? b.remotes[r] || { kind: "none" } : b);
const zsSends = (b, r, byDefault) => { const t = zsAt(b, r); return t.kind !== "none" && (!byDefault || !!t.inDefault); };
// a change as a ref names it: its id alone, or { id, prefix, offset } — one ref can move between two commits of a divergent change
const zsCid = (c) => <ChangeId {...(typeof c === "string" ? { id: c } : c)} length={8}/>;
// a .zs-push-part stays in one row when a line breaks: the two ids of a commit, and each side of a move with its word
const zsCommit = (c) => <span className="zs-push-part">{zsCid(c)}{c.commit && <> <span className="zs-push-commit">{c.commit}</span></>}</span>;
// why jj would refuse a ref (or the change) on the remotes it goes to: commit reasons (some allowable), the local ref, each remote
function zsRefusal(b, to, allow, byDefault) {
  const top = zsList(b.refused);
  const commit = top.filter((x) => ZS_ALLOW[x] || x === "no-author");
  // the Allow chips follow every allowable reason, allowed or not, so a second tap takes an allow back
  const allowable = commit.filter((x) => ZS_ALLOW[x]);
  const open = allowable.filter((x) => !allow[ZS_ALLOW[x][3]]);
  const hard = [];
  if (commit.includes("no-author")) hard.push({ id: "no-author", commit: true });
  if (top.includes("conflicted")) hard.push({ id: "conflicted" });
  // in the preselection a ref goes only where it is in the default; otherwise (or ticked by hand) to every chosen remote
  const useDef = byDefault && to.some((r) => zsSends(b, r, true));
  const ask = [];
  to.forEach((r) => {
    if (!zsSends(b, r, useDef)) return;
    if (b.remotes) zsList(b.remotes[r].refused).forEach((id) => hard.push({ id, remote: r, untracked: !b.remotes[r].tracked }));
    if (ZS_UNTRACKED[zsAt(b, r).untracked]) ask.push({ kind: zsAt(b, r).untracked, remote: r });
  });
  return { commit, allowable, open, hard, ask, blocked: open.length > 0 || hard.length > 0 || ask.length > 0 };
}
// what a mode sends to a remote: default (jj git push alone) · tracked · all · deleted
const zsCovers = (k, b, r) => { const t = zsAt(b, r); return t.kind !== "none" && (k === "default" ? !!t.inDefault : k === "deleted" ? t.kind === "delete" : t.kind !== "delete" && (k === "all" || !!t.tracked)); };
const zsBulk = (rows, k, to) => rows.filter((b) => to.some((r) => zsCovers(k, b, r)));
const zsSame = (a, b) => a.length === b.length && a.every((x) => b.includes(x));
// a second remote: the ref does not exist there yet, while it has something to send to another chosen remote that has it. jj creates no ref
// by name once it tracks a remote, so creating it there is a choice of its own, with a small checkbox — also where that other remote's is ahead
// or diverged, which blocks the row by name
const zsSecond = (b, r, to) => zsAt(b, r).kind === "new" && to.some((x) => !["none", "new"].includes(zsAt(b, x).kind));
const zsMade = (b, r) => zsKey(b) + "@" + r;
// whether the remote blocks a push of the ref by name; the preselection still sends the ref to the others
const zsBars = (b, r) => { const { hard, ask } = zsRefusal(b, [r], {}, false); return ask.length > 0 || hard.some((h) => h.remote); };
// how a selection runs. runs: the mode it is, which is one push, and jj decides what goes where; null: the refs go by name, as they must
// beside @ or a refused one. goes: whether a ticked ref goes to a remote — by name to every one that does not block it, to a second one only if
// `created` says so (null: as the mode does it). refusal: why jj would refuse it
function zsPicked(rows, sel, created, bulk, to, allow, withChange) {
  const k = bulk || "default", picked = rows.filter((b) => sel.has(zsKey(b))), whole = zsSame(picked, zsBulk(rows, k, to));
  const second = picked.flatMap((b) => to.filter((r) => zsSecond(b, r, to)).map((r) => [b, r]));
  const byMode = whole ? second.filter(([b, r]) => zsCovers(k, b, r)) : [];
  const made = created ? second.filter(([b, r]) => created.includes(zsMade(b, r))) : byMode;
  const isMode = whole && !withChange && zsSame(made, byMode), refused = (b) => zsRefusal(b, to, allow, !bulk).blocked;
  const runs = isMode && picked.length && !picked.some(refused) ? k : null;
  // a ref that one remote blocks by name counts the others alone, once the mode or `created` sends it to one of them
  const free = (b) => to.filter((r) => !zsBars(b, r)), kept = (b) => (created ? free(b).some((r) => created.includes(zsMade(b, r))) : whole && !refused(b));
  return { isMode, runs, goes: (b, r) => (runs ? zsCovers(runs, b, r) : !zsBars(b, r) && (!zsSecond(b, r, to) || made.some(([x, y]) => x === b && y === r))),
    refusal: (b) => zsRefusal(b, kept(b) ? free(b) : to, allow, runs === "default") };
}
// by name jj creates a ref only while it tracks no remote, chosen or not: one that does, or that this push tracks first, is tracked there too
const zsTracksNew = (b, r, to) => zsAt(b, r).kind === "new" && !zsAt(b, r).tracked && Object.entries(b.remotes || {}).some(([x, t]) => x !== r && (t.tracked || (to.includes(x) && zsTracksFirst(t))));
// the default remotes need no flag; any other choice names every one
const zsRemotes = (to, defs) => (zsSame(to, defs) ? [] : to.map((r) => "--remote " + r));

// PushDialog — "Push" opens this window instead of pushing. A surface for exactly the parameters of `jj git push` (jj v0.48.0): nothing
// invented; a click runs more than one command only to track a ref first, and to push refs that go to other remotes. Since sync #35 a dialog
// window of the project window (in a Window: 560 × 640 at first, its last size afterwards, resizable to 560 × 360, zoom), not modal; the
// content never sizes it, the body scrolls. scrim keeps the old sheet for specimens.
// · preview — until all dry runs have answered, after the opening and after another choice of remotes: bookmarks and tags that differ from a
//   chosen remote, from what jj lists. THE EARLY ROWS ARE A PREVIEW, THE DRY RUN'S ROWS COUNT. An early row has its name and the same lines as
//   the dry run's, as far as the lists tell them; a tick and a refusal only the dry run knows, and the direction of a moved tag or of an untracked
//   bookmark. The places of the checkbox and of such a direction stay empty for 300 ms, then show a Skeleton, all at once. Remotes and modes
//   can be chosen, the footer follows, and Push runs the shown command.
// · ticks — the shown command's dry run has answered, others are out: each early row has a disabled checkbox, ticked where the command sends
//   the ref. A set picked by hand is the user's own answer and shows its ticks at once. Open directions, refusals and the choice of rows wait.
// · checking — the dry run of the shown command is out: the footer says so, and Push stays on (on the console a push needs no dry run).
// · Row order: as jj lists them, bookmarks (jj bookmark list), then tags (jj tag list). Choosing never moves a row.
// · Preselection = what `jj git push` alone sends, per remote: tracked bookmarks in remote_bookmarks(remote=<r>)..@ (revsets.git-push)
//   and the tracked tags. Remotes: git.push (one name, a list or a pattern) — without it the only remote, else origin; no flag for those.
// · Rows: bookmarks and tags (TAG) — tick one → --bookmark <name> / --tag <name>. Bulk: Tracked (--tracked) · All (--all) · Deleted
//   (--deleted) — tags included. Under the name one line per chosen remote says what happens there, in the colour of its kind; a pill beside it
//   only for what is no kind: "not sent", "up to date", "refused", "behind", "diverged", and what became of the push. A line that does not fit
//   breaks, a move before its "to". A ref deleted here can be ticked like any other, so its row has nothing but its name and its line.
// · Push a change (@): --change @ → templates.git_push_bookmark ("push-" + short id), shown in advance; an edited name → --named <name>=@.
// · Kinds (--dry-run, per remote): "new on origin, at …" · "delete on origin, was at …", without the remote where it stands before the line ·
//   "move forward | backward | sideways from … to …", jj's words. Backward, sideways and delete warn.
// · Refusals: jj refuses the WHOLE push while one refused commit or ref is in it, so a refused row can't be ticked. Commit reasons
//   (several at once: "has no description and has conflicts") — three with an Allow chip (--allow-empty-description / --allow-private /
//   --allow-conflicts), "no author" without; the ref itself (conflicted) or one remote (conflicted there) — no chip, jj's hint command
//   instead. The change (@) is checked the same way.
// · Tracking (sync #35): a new ref is no refusal — ticked, --bookmark / --tag tracks it. An untracked same-name ref on the remote
//   (untracked: equal · ahead · behind · diverged): equal or ahead ticks and is tracked first; behind or diverged asks (Bring it in ·
//   Rename mine…).
// · A second remote — chosen, the ref is new there, and it has something to send to another chosen remote that has it: its line starts with a
//   small checkbox, off unless the mode or the user creates the ref there; the text at the right says which, its tooltip why. Ticking it ticks
//   the row, unticking the row unticks it. In a row that can't be ticked it is off and disabled, also where that other remote's is ahead or
//   diverged. Without a second remote the row's checkbox creates the ref wherever it is new.
// · A tick changes only its own row: a ref that the preselection sends to one remote while another one blocks it by name stays ticked and goes to
//   every remote but the one that blocks it. By hand, the refs that go to the same remotes are one jj git push, the one to every chosen remote first.
// · After: all pushed → the window closes, result toast. Some failed → state "done": per row and remote pushed · remote moved (the lease) ·
//   rejected (permissions, hooks) · not pushed (the push before it failed); jj recorded the push (Undo works); Fetch where a lease failed;
//   Push again when it was one of several; Done.
// · Esc, ⌘W and Cancel cancel, ↩ pushes. As a sheet (scrim) a click on the scrim does nothing.
export function PushDialog({ remotes = ["origin"], defaultRemotes, defaultRemote = "origin", remote, onRemote, bookmarks = [], selected, onSelect, created, onCreated, bulk = null, onBulk,
  change, onChange, allow = {}, onAllow, state = "ready", preview = false, ticks = false, skeletons, checking = false, error, progress, results = [], ran, onPush, onAgain, onCancel, onDone, onFetch, onRetry, onFix, closing = false, scrim = false, width }) {
  const box = React.useRef(null);
  useSheetFocus(box, '[data-k="push"]');
  const defs = defaultRemotes || [defaultRemote];
  const to = remote || defs;
  const multi = to.length > 1;
  // one wait for all places of a preview, so that they fill together; a layout effect, so that a new preview never shows the old one's Skeletons
  const [waited, setWaited] = React.useState(false);
  React.useLayoutEffect(() => { setWaited(false); const t = setTimeout(() => setWaited(true), 300); return () => clearTimeout(t); }, [preview, to.join(" ")]);
  const filled = skeletons != null ? skeletons : waited;
  const rows = bookmarks.filter((b) => to.some((r) => zsSends(b, r, false) || zsAt(b, r).inDefault));
  const sel = new Set(selected != null ? selected : zsBulk(rows, bulk || "default", to).map(zsKey));
  const chg = change ? zsRefusal({ refused: preview ? undefined : change.refused }, to, allow, false) : null;
  const withChange = !!(change && change.on && !chg.blocked);
  const picked = zsPicked(rows, sel, created, bulk, to, allow, withChange);
  const selDefault = !bulk && picked.isMode, byDefault = picked.runs === "default";
  const done = state === "done", busy = state === "pushing", fixed = busy || done || preview;
  const ref = picked.refusal;
  // the change's one allowable reason: a short "Allow" at the end of its label line, the reason right below it (as in a row)
  const chgInline = !!(chg && chg.commit.length === 1 && chg.allowable.length === 1 && !chg.hard.length && !done);
  const pushSet = rows.filter((b) => sel.has(zsKey(b)) && !ref(b).blocked);
  const goes = (b, r) => zsAt(b, r).kind !== "none" && pushSet.includes(b) && picked.goes(b, r);
  // a set picked by hand (@ counts) needs no dry run: the command names it, in the preview too. A mode goes out as it is, and jj checks it when it runs
  const byHand = withChange || (selected != null && !bulk), mode = preview && !byHand;
  const lined = (mode ? ["jj git push", ...zsRemotes(to, defs), ...(bulk ? ["--" + bulk] : [])].join(" ")
    : PushDialog.command({ bookmarks, selected: [...sel], created, bulk, remotes: to, defaultRemotes: defs, change, allow })).split("\n");
  // after the push only the commands that ran
  const tracking = lined.filter((l) => !l.startsWith("jj git push")), pushes = lined.slice(tracking.length), several = pushes.length > 1;
  const cmd = [...tracking, ...(done && ran ? pushes.slice(0, ran.pushes) : pushes)].join("\n");
  const warnN = preview ? 0 : pushSet.filter((b) => to.some((r) => goes(b, r) && ZS_TONE[zsAt(b, r).kind] === "warn")).length;
  const empty = !mode && !pushSet.length && !withChange;
  const res = (b, r) => results.find((x) => x.ref === zsKey(b) && x.remote === r);
  const okN = results.filter((x) => x.status === "pushed").length, leases = [...new Set(results.filter((x) => x.status === "lease").map((x) => x.remote))];
  // what a choice by hand keeps for every other row, on the remotes `at`: the new refs that the push creates, and where it sends a ref that some
  // remote, chosen or not, blocks by name
  const news = (set, at) => set.flatMap((b) => at.filter((r) => (zsAt(b, r).kind === "new" || remotes.some((x) => zsBars(b, x))) && goes(b, r)).map((r) => zsMade(b, r)));
  const byHandNow = (keys, made) => { onSelect && onSelect(keys); onCreated && onCreated(made); onBulk && onBulk(null); };
  const toggle = (b) => { const k = zsKey(b); byHandNow(sel.has(k) ? [...sel].filter((x) => x !== k) : [...sel, k], news(pushSet.filter((x) => x !== b), to)); };
  const toggleMade = (b, r) => { const x = zsMade(b, r), made = news(pushSet, to); byHandNow([...new Set([...sel, zsKey(b)])], goes(b, r) ? made.filter((y) => y !== x) : [...made, x]); };
  // a set picked by hand goes to no remote it was not picked for: a ref that went to none of the remotes still chosen loses its tick
  const pickRemotes = (n) => {
    onRemote && onRemote(n);
    if (selected == null || bulk) return;
    const kept = n.filter((r) => to.includes(r));
    onSelect && onSelect(pushSet.filter((b) => kept.some((r) => goes(b, r))).map(zsKey));
    onCreated && onCreated(news(pushSet, kept));
  };
  // without `selected` the selection follows the mode: early rows do not say what it sends, and the choice must stay when the rows come. An
  // owner that keeps no mode gets the keys. @ goes off, as no mode takes it
  const pickBulk = (k) => {
    change && change.on && onChange && onChange({ ...change, on: false });
    onSelect && onSelect(onBulk || k === "default" ? null : zsBulk(rows, k, to).map(zsKey));
    onCreated && onCreated(onBulk || k === "default" ? null : rows.flatMap((b) => to.filter((r) => zsSecond(b, r, to) && zsCovers(k, b, r) && !to.some((x) => zsBars(b, x))).map((r) => zsMade(b, r))));
    onBulk && onBulk(k === "default" ? null : k);
  };
  const close = done ? onDone || onCancel : onCancel;
  const onKey = (e) => {
    if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); !busy && close && close(); }
    else if (e.key === "Enter" && !e.ctrlKey && !e.target.matches("input,textarea")) { e.preventDefault(); if (done) close && close(); else if (!empty && !busy) onPush && onPush(cmd); }
  };
  // inline (the end of the name's line, one reason): "Allow" — the reason stands below it; in the chip row under several reasons: the long label.
  // On while allowed; a second tap takes it back (the refusal returns, a checkbox only it freed turns off)
  const allowChip = (id, short) => { const k = ZS_ALLOW[id][3];
    return <Tooltip key={id} label={ZS_ALLOW[id][4]} cmd={ZS_ALLOW[id][1]}><Chip kind="toggle" size="sm" on={!!allow[k]} onChange={() => onAllow && onAllow({ ...allow, [k]: !allow[k] })} onClick={(e) => e.stopPropagation()}>{short ? "Allow" : ZS_ALLOW[id][2]}</Chip></Tooltip>; };
  // the sub-lines under a name: commit reasons, hard reasons with jj's hint, then the per-remote outcome of a push that failed in part
  const why = (b, rf, at, chipInline) => {
    const n = b.name, out = [];
    if (rf.commit.length) out.push(<span key="c" className="zs-push-sub is-refused">{rf.blocked && (rf.open.length || rf.hard.some((h) => h.commit)) ? "Refused — " : "Allowed — "}{zsCid(at)} {rf.commit.map((x) => (ZS_ALLOW[x] ? ZS_ALLOW[x][0] : ZS_HARD[x].text())).join(" and ")}</span>);
    if (rf.allowable.length > (chipInline ? 1 : 0) && !rf.hard.length) out.push(<span key="a" className="zs-push-allow">{rf.allowable.map((id) => allowChip(id))}</span>);
    rf.hard.filter((h) => !h.commit).forEach((h, i) => {
      const hint = ZS_HARD[h.id].hint && ZS_HARD[h.id].hint(n, h.remote);
      if (!h.untracked) out.push(<span key={"h" + i} className="zs-push-sub is-refused">Refused{multi && h.remote ? " on " + h.remote : ""} — {ZS_HARD[h.id].text(n, h.remote)}{hint && <> · <code>{hint}</code></>}</span>);
      // sync #19: the plain explanation under jj's words, and the fix-it where jj's hint names a command
      const fix = ZS_HARD[h.id].fix && ZS_HARD[h.id].fix(n, h.remote), run = fix && fix[1] + (h.untracked ? " --remote " + h.remote : "");
      if (ZS_HARD[h.id].help) out.push(<span key={"x" + i} className={h.untracked ? "zs-push-sub is-refused" : "zs-push-help"}>{ZS_HARD[h.id].help(n, h.remote)}</span>);
      if (fix && !done) out.push(<span key={"f" + i} className="zs-push-fix"><Tooltip label={fix[2]} cmd={run}><Chip kind="action" size="sm" onClick={(e) => { e.stopPropagation(); onFix && onFix(run); }}>{fix[0]}</Chip></Tooltip></span>);
    });
    // sync #35: an untracked same-name ref the remote is ahead of, or that diverged: the note and its actions, no jj words
    rf.ask.forEach((a, i) => {
      const u = ZS_UNTRACKED[a.kind];
      out.push(<span key={"u" + i} className="zs-push-sub">{u.note(n, a.remote)}</span>);
      if (!done) out.push(<span key={"ua" + i} className="zs-push-fix">{u.acts(b, a.remote).map(([l, id, c, s]) => <Tooltip key={id} label={s} cmd={c}><Chip kind="action" size="sm" onClick={(e) => { e.stopPropagation(); onFix && onFix(c, { ref: zsKey(b), remote: a.remote, action: id }); }}>{l}</Chip></Tooltip>)}</span>);
    });
    if (done) to.forEach((r) => { const x = res(b, r), said = x && PushDialog.outcomes[x.status].text(n, r, x.message); if (!said) return;
      out.push(<span key={"r" + r} className={"zs-push-sub " + (x.status === "lease" ? "is-refused" : "is-error")}>{said}</span>); });
    return out;
  };
  // what is no kind: the result of a push, or why the ref does not go to this remote
  const pillOf = (b, r, rf) => {
    const t = zsAt(b, r), x = done && res(b, r);
    if (x) { const o = PushDialog.outcomes[x.status]; return <span className={"zs-push-kind is-" + o.tone} title={x.message || undefined}>{o.icon && <Icon name={o.icon} size="sm"/>}{o.label(r)}</span>; }
    if (t.kind === "none") return <span className="zs-push-kind is-none">up to date</span>;
    if (rf.hard.some((h) => !h.remote || h.remote === r)) return <span className="zs-push-kind is-warn"><Icon name="conflict" size="sm"/>refused</span>;
    const u = rf.ask.find((a) => a.remote === r);
    if (u) { const k = ZS_UNTRACKED[u.kind].kind; return <span className={"zs-push-kind is-" + k[1]}>{k[1] === "warn" && <Icon name="conflict" size="sm"/>}{k[0]}</span>; }
    // a mode leaves a remote out, and so does a push by name where the remote blocks the ref: else a ticked ref goes wherever it exists
    if (pushSet.includes(b) && !goes(b, r)) return <span className="zs-push-kind is-none" title={byDefault ? "not in remote_bookmarks(remote=" + r + ")..@" : undefined}>not sent</span>;
    return null;
  };
  // a second remote's line: the small checkbox before the remote, and at the right what the push does there, both with the tooltip that says
  // why. It names the tracking only where the footer does: a mode creates the ref without it
  const second = (b, r) => {
    const n = b.name, on = goes(b, r), creates = "will create a new " + (b.type === "tag" ? "tag" : "bookmark"), text = on ? creates : "will not be pushed", blocked = ref(b).blocked;
    const tip = (x, at) => (blocked ? x : <Tooltip className={at} cmd={on && tracking.includes(zsTrack(b, r)) ? zsTrack(b, r) : undefined}
      label={on ? "Push creates " + n + " on " + r + ". From then on jj git push keeps it up to date there too." : n + " isn’t on " + r + " yet, and jj doesn’t create it there by itself. Pick this line to create it there."}>{x}</Tooltip>);
    return { on, box: tip(<Checkbox size="sm" checked={on} disabled={blocked || busy} title={undefined} label={n + " on " + r + ", " + text} onChange={() => toggleMade(b, r)}/>),
      text: tip(<span className={"zs-push-kind is-" + (on ? "new" : "none")} data-room={creates}>{text}</span>, "zs-push-end") };
  };
  // what the push does to the ref there, before the dry runs answer as after them. A remote that has the ref already gets no text, nor does a
  // ref that a dry run leaves where it is (conflicted, or untracked unless yours is ahead). Early a conflicted ref has no kind, and only the
  // list of a tracked bookmark tells the direction of a move: else it is a place as wide as "forward", so that the ids stay where they are
  const move = (b, r) => {
    const t = zsAt(b, r), conflicted = [...zsList(b.refused), ...zsList(t.refused)].includes("conflicted"), on = multi ? "" : " on " + r;
    const text = (kind, line) => <span className={"zs-push-move" + (ZS_TONE[kind] ? " is-" + ZS_TONE[kind] : "")}>{line}</span>;
    if (t.kind === "none" || (!preview && (conflicted || (t.untracked && t.untracked !== "ahead")))) return text();
    if (!conflicted && t.kind === "new") return text("new", <>new{on}, at {zsCommit(t.to)}</>);
    if (!conflicted && t.kind === "delete") return text("delete", <>delete{on}, was at {zsCommit(t.from)}</>);
    const kind = conflicted || (preview && (!t.tracked || b.type === "tag")) ? null : t.kind;
    const open = !kind && !conflicted && t.untracked !== "equal" && <>move <span className="zs-push-place is-direction">{filled && <Skeleton/>}</span> </>;
    return text(kind, <><span className="zs-push-part">{kind ? "move " + kind + " " : open}{t.from && <>from {zsCommit(t.from)}</>}</span>{t.from && t.to && " "}{t.to && <span className="zs-push-part">to {zsCommit(t.to)}</span>}</>);
  };
  const name = (b, chip) => <span className="zs-push-l1"><span className="zs-push-name">{b.name}</span>{b.type === "tag" && <span className="zs-push-type" title="--tag">tag</span>}{chip}</span>;
  // after the push a remote that the ref was not for has no line, as a ref that was not ticked has no row
  const lines = (b, rf) => <span className="zs-push-dests">{(done ? to.filter((r) => res(b, r)) : to).map((r) => {
    const place = !done && zsSecond(b, r, to), s = place && rf ? second(b, r) : null;
    return <span key={r} className={"zs-push-dest" + (s && !s.on ? " is-off" : "")}>{multi && <span className="zs-push-remote">{s ? s.box : place && <span className="zs-push-place is-small">{preview && filled && <Skeleton height={13} radius={3.5}/>}</span>}<span>{r}</span></span>}{move(b, r)}{s ? s.text : rf && pillOf(b, r, rf)}</span>;
  })}</span>;
  const earlyRow = (b) => (
    <div key={zsKey(b)} className="zs-push-row is-preview">
      {ticks || byHand ? <Checkbox checked={pushSet.includes(b)} disabled label={zsLabel(b)}/> : <span className="zs-push-place is-check">{filled && <Skeleton height={15} radius={4.5}/>}</span>}
      <span className="zs-push-what">{name(b)}</span>
      {lines(b)}
    </div>
  );
  const err = error && PushDialog.errors[error.kind];
  const hasTags = rows.some((b) => b.type === "tag");
  // sync #35: each bulk chip's tooltip says what it picks, then the command (Story 11.35's rule)
  const refWord = hasTags ? "bookmark or tag" : "bookmark", refsWord = hasTags ? "bookmarks and tags" : "bookmarks";
  const bulks = [
    ["default", "As jj git push", "What jj git push sends without options: the " + refsWord + " you track, on the commits between " + to.join(" / ") + " and @.", "jj git push"],
    ["tracked", "Tracked", "Every " + refWord + " you track that has something to send, except the ones you deleted here — also those outside @’s history.", "jj git push --tracked"],
    ["all", "All", "Every " + refWord + " that has something to send, except the ones you deleted here — new ones too, jj tracks them.", "jj git push --all"],
    ["deleted", "Deleted", "Deletes on " + to.join(" / ") + " the " + refsWord + " you deleted here (only the ones you track).", "jj git push --deleted"],
  ];
  const sheet = (
    <div ref={box} role="dialog" aria-modal={scrim ? "true" : undefined} aria-label="Push" className={"zs-push" + (scrim ? "" : " is-window")} style={width ? { width } : undefined} onKeyDown={onKey}>
      <div className="zs-push-hd">
        <h2 className="zs-push-title">Push</h2>
        <div className="zs-push-to" role="group" aria-label="To remote"><span>to</span>
          {remotes.map((r) => <Tooltip key={r} label={defs.includes(r) ? "The remote jj git push uses by itself (git.push)." : "Pushes to " + r + "."} cmd={defs.includes(r) ? undefined : "--remote " + r}>
            <Chip kind="toggle" size="sm" mono on={to.includes(r)} disabled={busy || done}
              onChange={() => { const n = to.includes(r) ? to.filter((x) => x !== r) : [...to, r]; if (n.length) pickRemotes(n); }}>{r}</Chip></Tooltip>)}
        </div>
      </div>
      <div className="zs-push-bd">
        {err && (
          <div className="zs-push-note is-error" role="alert">
            <Icon name="alert" size="md" className="zs-push-note-ic"/>
            <span className="zs-push-note-t">{err.text(error.remote || to[0])}</span>
            <Tooltip label="Runs the same push again." cmd={cmd || undefined}><Button size="sm" onClick={onRetry}>Try again</Button></Tooltip>
          </div>
        )}
        {done && (
          <div className="zs-push-note" role="status"><Icon name="conflict" size="md" className="zs-push-note-ic"/>
            <span className="zs-push-note-t">Pushed {okN} of {results.length} — the rest stayed as they were on {to.join(", ")}. {!ran || ran.recorded === pushes.length ? "The push is recorded, so Undo works as usual." : !ran.recorded ? "Nothing was recorded." : ran.recorded === 1 ? "Only the first push is recorded." : "Only the first " + ran.recorded + " pushes are recorded."}</span>
            {leases.length > 0 && <Tooltip label={"Brings " + leases.join(" / ") + "’s bookmarks up to date."} cmd={"jj git fetch " + leases.map((r) => "--remote " + r).join(" ")}><Button size="sm" icon="fetch" onClick={onFetch}>Fetch</Button></Tooltip>}
          </div>
        )}
        <section className="zs-push-sec" aria-label={hasTags ? "Bookmarks and tags" : "Bookmarks"}>
          <div className="zs-push-sec-hd"><span>{hasTags ? "Bookmarks and tags" : "Bookmarks"}</span>
            {!done && <span className="zs-push-bulk">
              {bulks.map(([k, l, t, c]) => (
                <Tooltip key={k} label={t} cmd={c}><button type="button" className={"zs-push-bk" + ((k === "default" ? selDefault : bulk === k) ? " is-on" : "")} disabled={busy} onClick={() => pickBulk(k)}>{l}</button></Tooltip>
              ))}
            </span>}
          </div>
          {rows.length ? (
            <div className="zs-push-list" role="group" aria-busy={preview || undefined}>
              {(done ? rows.filter((b) => to.some((r) => res(b, r))) : rows).map((b) => {
                if (preview) return earlyRow(b);
                const key = zsKey(b), rf = ref(b), blocked = rf.blocked, on = sel.has(key) && !blocked;
                const chipInline = !multi && rf.commit.length === 1 && rf.allowable.length === 1 && !rf.hard.length && !done;
                return (
                  <div key={key} className={"zs-push-row" + (on ? " is-sel" : "") + (blocked ? " is-refused" : "")} onClick={() => !blocked && !done && !busy && toggle(b)}>
                    <Checkbox checked={on} disabled={blocked || done || busy} label={zsLabel(b)} onChange={() => toggle(b)}/>
                    <span className="zs-push-what">
                      {name(b, chipInline && allowChip(rf.allowable[0], true))}
                      {why(b, rf, b.refusedAt || (zsAt(b, to[0]).to || ""), chipInline)}
                    </span>
                    {lines(b, rf)}
                  </div>
                );
              })}
            </div>
          ) : !preview && <div className="zs-push-empty">No bookmark or tag has anything to send to {to.join(", ")}.</div>}
        </section>
        {change && (
          <section className={"zs-push-change" + (withChange ? " is-on" : "") + (chg.blocked ? " is-refused" : "")} aria-label="Push a change">
            <Checkbox checked={withChange} disabled={chg.blocked || fixed} label="Push @ as a new bookmark" onChange={(v) => onChange && onChange({ ...change, on: v })}/>
            <div className="zs-push-change-t">
              <span className="zs-push-change-l"><span>Push {zsCid(change)} as a new bookmark</span>{chgInline && allowChip(chg.allowable[0], true)}</span>
              {chg.commit.length || chg.hard.length ? <>
                <span className="zs-push-sub is-refused">{chg.blocked ? "Refused — " : "Allowed — "}{zsCid(change.refusedAt || change)} {chg.commit.map((x) => (ZS_ALLOW[x] ? ZS_ALLOW[x][0] : ZS_HARD[x].text())).join(" and ")}{!chg.blocked && <> · pushed with <code>{chg.commit.map((x) => ZS_ALLOW[x][1]).join(" ")}</code></>}</span>
                {chg.allowable.length > (chgInline ? 1 : 0) && !chg.hard.length && <span className="zs-push-allow">{chg.allowable.map((id) => allowChip(id))}</span>}
              </> : null}
              <input className="zs-field zs-field--sm is-mono zs-push-change-in" value={preview && !withChange ? "" : change.name != null ? change.name : change.generated} disabled={!withChange || fixed} spellCheck="false" aria-label="Bookmark name"
                onChange={(e) => onChange && onChange({ ...change, name: e.target.value })}/>
              <span className="zs-push-sub">{(change.name == null || change.name === change.generated) ? <>The name jj generates (<code>templates.git_push_bookmark</code>) — type your own to name it.</> : <>Your name — pushed with <code>--named</code>.</>}</span>
            </div>
          </section>
        )}
        {!empty && !done && warnN > 0 && (
          <div className="zs-push-note" role="note"><Icon name="conflict" size="md" className="zs-push-note-ic"/>
            <span className="zs-push-note-t">{warnN === 1 ? "One ref" : warnN + " refs"} will rewrite or remove history on {to.join(", ")} — moved backwards, sideways or deleted. jj checks each one against what you last fetched; one that has moved there since isn’t pushed.</span></div>
        )}
        {empty && !err && !done && <div className="zs-push-empty" role="status">Nothing to push. Pick a {refWord}{change ? ", or push @ as a new one" : ""}.</div>}
      </div>
      <div className="zs-push-ft">
        {busy ? <div className="zs-push-run" role="status"><ProgressBar value={progress} label="Pushing" width="100%"/><span>Pushing {preview ? "" : pushSet.length + (withChange ? 1 : 0) + " "}to {to.join(", ")}…</span></div>
          : <code className="zs-push-cmd" aria-label="Command">{cmd || "jj git push"}</code>}
        <div className="zs-push-btns">
          <span className="zs-push-hint">{done ? "Ran" : preview || checking ? (busy ? "" : "Checking…") : <>Checked with <code>--dry-run</code></>}</span>
          {done ? <>
            {several && <Button size="md" onClick={onAgain}>Push again</Button>}
            <Button size="md" variant="primary" data-k="push" onClick={close}>Done</Button>
          </> : <>
            <Button size="md" onClick={onCancel} disabled={busy}>Cancel</Button>
            <Button size="md" variant="primary" data-k="push" busy={busy} disabled={empty} onClick={() => onPush && onPush(cmd)}>Push</Button>
          </>}
        </div>
      </div>
    </div>
  );
  return scrim ? <div className={"zs-scrim" + (closing ? " is-closing" : "")}>{sheet}</div> : sheet;
}

// the exact command for a dialog state — minimal: no flags for the defaults, a bulk flag only when the selection IS that bulk choice,
// and never the bare command or a bulk flag while it would carry a refused ref (jj would refuse the whole push): then each ref by name
PushDialog.command = ({ bookmarks = [], selected = [], created, bulk = null, remotes, defaultRemotes, defaultRemote = "origin", change, allow = {} }) => {
  const defs = defaultRemotes || [defaultRemote], to = remotes || defs;
  const rows = bookmarks.filter((b) => to.some((r) => zsSends(b, r, false)));
  const withChange = !!(change && change.on && !zsRefusal({ refused: change.refused }, to, allow, false).blocked);
  const { runs, goes, refusal } = zsPicked(rows, new Set(selected), created, bulk, to, allow, withChange);
  if (runs === "default") return ["jj git push", ...zsRemotes(to, defs)].join(" ");
  const send = rows.filter((b) => selected.includes(zsKey(b)) && !refusal(b).blocked);
  // one push: the remotes `at`, what it sends (`what`: the mode's flag or the names) and the switches its refs need
  const push = (at, refs, what, ch) => {
    const p = ["jj git push", ...zsRemotes(at, defs), ...what], reasons = new Set([...refs.flatMap((b) => zsList(b.refused)), ...(ch ? zsList(ch.refused) : [])]);
    if (ch) { const nm = ch.name; p.push(nm != null && nm !== ch.generated && nm.trim() ? "--named " + nm.trim() + "=@" : "--change @"); }
    Object.entries(ZS_ALLOW).forEach(([k, v]) => { if (reasons.has(k) && allow[v[3]]) p.push(v[1]); });
    return p.join(" ");
  };
  // sync #35: an untracked same-name ref that is equal or behind yours is tracked first — its own operation, one line each; by name so is a
  // ref that another remote tracks
  const track = send.flatMap((b) => to.filter((r) => goes(b, r) && (zsTracksFirst(zsAt(b, r)) || (!runs && zsTracksNew(b, r, to)))).map((r) => zsTrack(b, r)));
  if (runs) return [...track, push(to, send, ["--" + runs])].join("\n");
  // by name the refs that go to the same remotes are one push; the one to every chosen remote comes first and takes the change along
  const sets = [{ at: to, refs: [] }];
  send.forEach((b) => { const at = to.filter((r) => goes(b, r)), same = sets.find((s) => zsSame(s.at, at)); same ? same.refs.push(b) : sets.push({ at, refs: [b] }); });
  return [...track, ...sets.filter((s, i) => s.refs.length || (!i && withChange))
    .map((s, i) => push(s.at, s.refs, s.refs.map((b) => (b.type === "tag" ? "--tag " : "--bookmark ") + b.name), i || !withChange ? null : change))].join("\n");
};
// errors that stop the whole push before anything is sent
PushDialog.errors = {
  network: { text: (r) => "Couldn’t reach " + r + ". Check the connection, then try again." },
  auth: { text: (r) => r + " refused the credentials. Check your SSH key or token, then try again." },
};
// per ref and remote after a push — jj checks the lease ref by ref and pushes the rest ("Failed to push some bookmarks")
PushDialog.outcomes = {
  pushed: { tone: "new", icon: "check", label: () => "pushed", text: () => "" },
  lease: { tone: "warn", icon: "conflict", label: (r) => "moved on " + r, text: (n, r) => r + " has moved " + n + " since the last fetch. Fetch, point " + n + " where it should be, then push again." },
  unsent: { tone: "none", icon: "", label: () => "not pushed", text: () => "" },
  rejected: { tone: "error", icon: "alert", label: () => "rejected", text: (n, r, m) => r + " rejected the update" + (m ? ": " + m : "") + "." },
};
