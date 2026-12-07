import * as React from "react";

/** A folded linear run of changes. States: rest · hover (both edges brighten) · selected · @ · focus-visible — as ChangeCard · immutable (every member is: the front card hatched). */
export interface StackCardProps extends React.HTMLAttributes<HTMLDivElement> {
  count: number; subject: string; from: string; to: string; author?: string; date?: string; detailed?: boolean; immutable?: boolean; width?: number;
  /** length of each id's unique prefix, as ChangeId's `prefix`: default 2; 0 when it is unknown */
  fromPrefix?: number; toPrefix?: number;
  /** each id's `/n` when that change is divergent or hidden, as ChangeId's `offset` */
  fromOffset?: number; toOffset?: number;
}
export declare function StackCard(props: StackCardProps): JSX.Element;
