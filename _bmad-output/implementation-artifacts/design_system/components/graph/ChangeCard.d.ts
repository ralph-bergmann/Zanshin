import * as React from "react";

/**
 * One jj change in the graph.
 * States: rest · hover · selected (accent edge + 3px ring) · @ (saffron edge, wash, glow) · @ + selected · focus-visible (3px outside) · drop target · drag source · dragged from · menu open · dim · flash (the moon ring fading) · immutable (the hatch — 135°, 1px every 6px in --hatch — on the normal card in every state; no ◆, no colour; VoiceOver "Immutable, …") · root · compact / detailed · conflict · workspaces (name@) · inactive window (the ring goes neutral).
 */
export interface ChangeCardProps extends Omit<React.HTMLAttributes<HTMLDivElement>, "prefix"> {
  id: string;
  /** length of the id's unique prefix, as ChangeId: default 2; 0 when it is unknown */
  prefix?: number;
  /** the id's `/n` when the change is divergent or hidden, as ChangeId; the spoken label says the id with it and ends "divergent" ("fix: …, xsytzwlp/1, divergent"); for a hidden commit pass `hidden` too */
  offset?: number;
  /** the `/n` is that of a hidden commit, not of a divergent change: the spoken label ends "hidden" instead of "divergent"; nothing else changes (not the HTML attribute) */
  hidden?: boolean;
  /** first line of the description; omit for "(no description set)" */
  subject?: string;
  author?: string;
  /** relative time: "now", "3h", "Sep 19" */
  date?: string;
  bookmarks?: string[];
  /** the tags, in jj's order: the tag legend on the bottom edge, right — the first tag and +N, calmer than the bookmark pill (tag glyph, dim regular text, a plain border), at most half the card less 34px */
  tags?: string[];
  /** the workspaces whose working copy is this commit — only when the repo has two or more (jj prints no marker with one): ours = the saffron name@, others = quiet name@ tags (two, then +N) */
  workspaces?: string[];
  /** this window's workspace (e.g. "default") */
  ownWorkspace?: string;
  workingCopy?: boolean;
  selected?: boolean;
  hover?: boolean;
  /** can't be rewritten (immutable_heads() and everything below): hatched */
  immutable?: boolean;
  empty?: boolean;
  root?: boolean;
  conflict?: boolean;
  merge?: boolean;
  /** 62px two-line (default) vs 40px one-line */
  detailed?: boolean;
  width?: number;
  dim?: boolean;
  /** highlighted as a rebase drop target */
  drop?: boolean;
  /** "src" = the card being dragged (faded) · "from" = the change a file/hunk/bookmark is dragged out of (dashed moon border) */
  dragging?: "src" | "from";
  /** moon pulse after an operation touched this change */
  flash?: boolean;
  /** its card menu is open (right-click, the context-menu key, ⇧F10 or VoiceOver's "Show menu"; the card has no ••• button) */
  menuOpen?: boolean;
  /** shows a round bookmark button on the top edge when the change has no bookmark */
  onBookmark?: (e: React.MouseEvent) => void;
  /** shows a round tag button ("Create or move a tag here") on the bottom edge, right, on hover or keyboard focus, when the change has no tag (never on root); a click opens the tag popover */
  onTag?: (e: React.MouseEvent) => void;
  /** a click on the tag legend: opens the tag popover; without it the legend is no button */
  onTags?: (e: React.MouseEvent) => void;
  /** extra absolutely-positioned layers (e.g. a PeekCard) */
  children?: React.ReactNode;
}
export declare function ChangeCard(props: ChangeCardProps): JSX.Element;
