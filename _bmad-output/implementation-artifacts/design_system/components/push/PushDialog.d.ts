import * as React from "react";

/** jj's commit checks — three can be allowed by a flag (--allow-empty-description / --allow-private / --allow-conflicts), "no-author" can't. */
export type PushCommitRefusal = "empty-description" | "private" | "conflicts" | "no-author";
/** refusals of one remote, none allowable: the bookmark is conflicted there. Tracked: jj's reason with its hint `jj git fetch`; not tracked:
 * one sentence and a Fetch from that remote, as jj's own hint there (to track it) would make yours conflicted too. Since sync #35 a new remote
 * bookmark is no refusal (ticked, --bookmark tracks it), and an untracked one of the same name is PushTarget.untracked. */
export type PushRemoteRefusal = "conflicted";
/** the remote has a ref of this name you don't track (jj refuses it even with --bookmark), by ancestry of yours to the remote's:
 * equal or ahead → the row ticks and the push tracks it first (`jj bookmark track <name>@<remote>` above the push line) ·
 * behind (the remote is ahead) or diverged → the row can't be ticked; a note and Bring it in (· Rename mine… for a bookmark) */
export type PushUntracked = "equal" | "ahead" | "behind" | "diverged";

/** A change as the window names it: its id, or the id with its unique prefix's length and, for a divergent or hidden change, its `/n` (as ChangeId).
 * `commit`: the first 12 digits of its commit id, dimmed after the change id in a ref's line (`from`, `to`) */
export type PushChange = string | { id: string; prefix?: number; offset?: number; commit?: string };

/** What a ref does on one remote — the --dry-run result there. */
export interface PushTarget {
  /** tracked on this remote; a ref tracked nowhere is tracked by the push */
  tracked?: boolean;
  /** change the remote has now (null: not there) → the change it will have (null: deleted) */
  from?: PushChange | null;
  to?: PushChange | null;
  /** the words and the colour of the ref's line: new ("new on origin, at …") · forward ("move forward from … to …") · backward / sideways
   * (rewrite history) · delete ("delete on origin, was at …") · none (up to date, no text) */
  kind: "new" | "forward" | "backward" | "sideways" | "delete" | "none";
  /** part of what `jj git push` alone sends to this remote: a tracked bookmark in remote_bookmarks(remote=<remote>)..@, a tracked tag */
  inDefault?: boolean;
  /** only inside `remotes`: why this remote refuses it */
  refused?: PushRemoteRefusal | PushRemoteRefusal[];
  /** the remote has an untracked ref of this name: how yours relates to it (sync #35) */
  untracked?: PushUntracked;
}

/** A bookmark or tag the push could send. The top-level PushTarget fields are its result on every chosen remote (one remote, or the
 * same everywhere); `remotes` gives one per remote when they differ (forward on origin, new on upstream). Give a remote that is not chosen
 * too where it has the ref: once the ref is tracked on any remote, the push tracks it first where it is new. */
export interface PushBookmark extends Omit<PushTarget, "refused"> {
  name: string;
  /** a tag: marked TAG, sent by hand with --tag <name>; the default and every bulk choice include tags too */
  type?: "bookmark" | "tag";
  remotes?: Record<string, PushTarget>;
  /** jj refuses the commit(s) it would send — on every remote; several reasons at once ("has no description and has conflicts");
   * "conflicted" here = the local bookmark is conflicted (hint jj git fetch) */
  refused?: PushCommitRefusal | "conflicted" | (PushCommitRefusal | "conflicted")[];
  /** the offending change (defaults to `to`) */
  refusedAt?: PushChange;
}

/** One ref on one remote after a push that failed in part — jj checks the lease ref by ref, pushes the rest and records the operation. */
export interface PushResult {
  /** the bookmark's name; a tag as "tag:<name>" */
  ref: string;
  remote: string;
  /** pushed · lease (the remote moved the ref since the last fetch) · rejected (by the remote: permissions, hooks) · unsent ("not pushed": the
   * push stopped, or the one before it did not succeed in full) */
  status: "pushed" | "lease" | "rejected" | "unsent";
  /** the remote's own message for a rejection */
  message?: string;
}

/** Push window (a sheet until sync #35) — a surface for exactly the parameters of jj git push (v0.46.0); a click runs more than one command only to track a ref first, and to push refs that go to other remotes. States: preview (after the opening or another choice of remotes, dry runs are out: name and lines as far as jj's lists tell them, the checkbox and an open direction empty for 300 ms, then a Skeleton; remotes, modes and Push on) · ticks (the shown command's dry run has answered: disabled checkboxes, open directions wait) · checking (the shown command's dry run is out; Push on) · ready (the default selection) · hand-picked · bulk (tracked / all / deleted; each chip's tooltip says what it picks, then the command) · with tags · several remotes (one line per remote; a small checkbox where the ref is new while another chosen remote has it) · with a change (--change / --named) · warnings (backwards, sideways, delete) · refused — allowable (Allow chip, also on the change) or not (jj's hint), several reasons · untracked same-name ref (tracked first, or asks: behind / diverged) · nothing to push · pushing (progress, busy primary) · error (network, auth) · done (some refs pushed, some not: lease, rejected, not pushed; Push again after one of several pushes) · closing. */
export interface PushDialogProps {
  remotes?: string[];
  /** the remotes `jj git push` uses without --remote: git.push (a name, a list or a pattern, resolved), else the only remote, else origin */
  defaultRemotes?: string[];
  /** shorthand for one default remote */
  defaultRemote?: string;
  /** chosen remotes (default: defaultRemotes); any other choice lists every one as --remote <name> */
  remote?: string[];
  onRemote?: (remotes: string[]) => void;
  /** in jj's order: the bookmarks as `jj bookmark list` prints them, then the tags as `jj tag list` does; the rows and the names in the command keep it */
  bookmarks?: PushBookmark[];
  /** keys ticked (bookmark name, "tag:<name>"); null: the refs that `bulk` covers, without it those with inDefault on a chosen remote */
  selected?: string[] | null;
  /** null from a bulk chip: the selection then follows `bulk`; without `onBulk` the keys that the chip picks */
  onSelect?: (keys: string[] | null) => void;
  /** where the push creates a ticked ref that is new on a remote, as "<key>@<remote>" ("beta@upstream", "tag:v2@upstream"): the small checkboxes
   * that are on; also where it sends a ref that another remote blocks by name ("fix@origin"). null: as the mode does it. Keep it beside
   * `selected`; it counts only for these two */
  created?: string[] | null;
  /** null from a bulk chip, as onSelect. Comes after onRemote too: a ref goes to no remote that it was not picked for */
  onCreated?: (created: string[] | null) => void;
  /** the bulk choice the selection came from → --tracked / --all / --deleted; null = by hand (each --bookmark / --tag) */
  bulk?: "tracked" | "all" | "deleted" | null;
  onBulk?: (bulk: "tracked" | "all" | "deleted" | null) => void;
  /** push a change as a new bookmark: generated = templates.git_push_bookmark (push-<short id>); an edited name → --named <name>=@.
   * refused: jj checks its commit like any other (an @ without a description is the normal case) — checkbox disabled until allowed.
   * prefix · offset: the id's, as ChangeId */
  change?: { id: string; prefix?: number; offset?: number; generated: string; name?: string; on?: boolean; refused?: PushCommitRefusal | PushCommitRefusal[]; refusedAt?: PushChange };
  onChange?: (change: NonNullable<PushDialogProps["change"]>) => void;
  /** refusals the user allowed → --allow-empty-description / --allow-private / --allow-conflicts (one flag covers every commit) */
  allow?: { emptyDescription?: boolean; private?: boolean; conflicts?: boolean };
  onAllow?: (allow: { emptyDescription?: boolean; private?: boolean; conflicts?: boolean }) => void;
  state?: "ready" | "pushing" | "done";
  /** not all dry runs for the chosen remotes have answered (the window opened, or `remote` changed): `bookmarks` are the refs that differ from a
   * chosen remote, from jj's lists. A line shows its kind where the lists know it: new, delete, and the direction of a tracked bookmark. Any
   * other move has a place for its direction, a "conflicted" ref no kind and only the side that is not conflicted (the other one is null), an
   * "equal" one only its commits. A preview — the dry run's rows replace it. Remotes and modes can be chosen, rows and the change not; Push runs
   * the shown command: the mode's, or the set picked by hand. Also with state "pushing" */
  preview?: boolean;
  /** in the preview: the shown command's dry run has answered, so each early row shows a disabled checkbox, ticked where the command sends the
   * ref (from `kind`, `tracked`, `inDefault` and the refusals, as in a row). A set picked by hand shows its ticks without it */
  ticks?: boolean;
  /** whether the preview's empty places (the checkbox, an open direction) show a Skeleton; default: 300 ms after the preview began (anew for other remotes), all at once */
  skeletons?: boolean;
  /** the dry run of the shown command is out: the footer reads "Checking…" (nothing with state "pushing"); Push stays on */
  checking?: boolean;
  /** stops the whole push before anything is sent: network · auth */
  error?: { kind: "network" | "auth"; remote?: string } | null;
  /** 0–1 while pushing; omit for indeterminate */
  progress?: number;
  /** state "done": every ref × remote the push was to send; a remote without one shows no line */
  results?: PushResult[];
  /** state "done" after several jj git push: how many of them ran, and how many of those jj recorded. Default: all */
  ran?: { pushes: number; recorded: number };
  /** runs the command shown in the footer — one line per operation: the tracking lines first, then each jj git push */
  onPush?: (command: string) => void;
  /** "Push again", beside Done after one of several pushes did not succeed in full: pushes what was not pushed */
  onAgain?: () => void;
  /** a fix-it or an untracked row's action: runs the command (Fetch, Bring it in) or, for action "rename", opens the name popover; then the window re-runs its dry runs */
  onFix?: (command: string, target?: { ref: string; remote: string; action: "track" | "rename" }) => void;
  onCancel?: () => void;
  /** closes the "done" state (default onCancel); the result toast follows */
  onDone?: () => void;
  /** jj git fetch for the remotes whose lease failed */
  onFetch?: () => void;
  onRetry?: () => void;
  closing?: boolean;
  /** false (default): the content of a Window, filling it · true: the old modal sheet over a scrim (specimens) */
  scrim?: boolean;
  /** a fixed width; omit inside a Window */
  width?: number;
}
export declare function PushDialog(props: PushDialogProps): JSX.Element;
export declare namespace PushDialog {
  /** the exact commands for a dialog state, a line each: the tracking, then one jj git push per set of remotes ("" = nothing to push) */
  function command(state: { bookmarks?: PushBookmark[]; selected?: string[]; created?: string[] | null; bulk?: string | null; remotes?: string[]; defaultRemotes?: string[]; defaultRemote?: string; change?: PushDialogProps["change"]; allow?: PushDialogProps["allow"] }): string;
  const errors: Record<"network" | "auth", { text: (remote: string) => string }>;
  const outcomes: Record<"pushed" | "lease" | "rejected" | "unsent", { tone: string; icon: string; label: (remote: string) => string; text: (name: string, remote: string, message?: string) => string }>;
}
