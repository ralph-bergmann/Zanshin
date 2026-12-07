import * as React from "react";

/** Bookmark as a card legend (ticket id leads) or as a tag with its sync state. States: rest · on a hovered card (hover edge) · on a selected or @ card (that edge) · tag with its sync state. */
export interface BookmarkChipProps extends React.HTMLAttributes<HTMLSpanElement> {
  /** full bookmark name, e.g. "feature/ZAN-412_onboarding-swipe-gestures" or "main@origin" */
  name: string;
  /** legend: number of further bookmarks on the same change (+N) */
  more?: number;
  /** tag: the Bookmarks panel's state — synced ✓ (only with a tracked remote) · ahead ↑n · behind ↓ · diverged ↕ · local (no tracked remote) · remote; leave it out while the state is unknown */
  state?: "synced" | "ahead" | "behind" | "local" | "remote" | "diverged";
  /** commits ahead of the remote (state "ahead") */
  ahead?: number;
  /** legend = pill on the card's top edge · tag = inspector / lists */
  variant?: "legend" | "tag";
  title?: string;
}
export declare function BookmarkChip(props: BookmarkChipProps): JSX.Element;
