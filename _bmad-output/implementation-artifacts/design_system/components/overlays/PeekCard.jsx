import React from "react";
import { CopyId } from "../graph/CopyId.jsx";
import { HatchSwatch } from "../graph/HatchSwatch.jsx";
import { Icon } from "../brand/Icon.jsx";

// PeekCard — the hover card beside a change (after 450ms): subject, description, id · commit · author · date, file and line counts, how to act on it.
// immutable: an eyebrow above the subject — the swatch + IMMUTABLE (caps), then the reason (11.5, --text-dim); the reason drops to its own
// line as a whole when it doesn't fit and ellipsizes beyond that. The hint then leaves out "Double-click: jj edit".
// Both ids copy themselves (CopyId); they are Tab stops in the parent peek only, the others show for the pointer alone.
// The parent peek (the inspector's parent link): descLines clamps the description, distance says how far back the parent is,
// action takes the hint's place (Select parent, at the right end).
export function PeekCard({ id = "", prefix, offset, commit, commitPrefix = 0, subject, description, descLines, author, date, files, added = 0, removed = 0, hint, distance, action, immutable = false, immutableWhy, className = "", style }) {
  const f = files || {};
  const has = (f.a || 0) + (f.m || 0) + (f.d || 0) > 0;
  return (
    <div className={("zs-peek " + className).trim()} style={style}>
      {immutable && (
        <div className="zs-peek-imm">
          <span className="zs-peek-imm-l"><HatchSwatch />Immutable</span>
          {immutableWhy && <span className="zs-peek-imm-why" title={immutableWhy}>{immutableWhy}</span>}
        </div>
      )}
      <div className="zs-peek-subj">{subject}</div>
      {description && <div className={"zs-peek-desc" + (descLines ? " is-clamped" : "")} style={descLines ? { WebkitLineClamp: descLines } : undefined}>{description}</div>}
      <div className="zs-peek-meta">
        {id && <CopyId id={id} prefix={prefix} offset={offset} tool="jj" tabIndex={action ? 0 : -1} />}
        {commit && <CopyId id={commit} prefix={commitPrefix} tool="git" tabIndex={action ? 0 : -1} />}
        {author && <span>{author}</span>}
        {date && <span className="zs-peek-dim">{date}</span>}
      </div>
      {files !== undefined && (has ? (
        <div className="zs-peek-stats">
          <span className="fa" title="files added">A {f.a || 0}</span>
          <span className="fm" title="files modified">M {f.m || 0}</span>
          <span className="fd" title="files deleted">D {f.d || 0}</span>
          <span className="zs-peek-lines"><span className="la">+{added}</span><span className="lr">−{removed}</span></span>
        </div>
      ) : <div className="zs-peek-stats zs-peek-dim">No file changes</div>)}
      {distance && <div className="zs-peek-gap"><Icon name="history" size="sm" />{distance}</div>}
      {hint && <div className="zs-peek-hint">{hint}</div>}
      {action && <div className="zs-peek-act">{action}</div>}
    </div>
  );
}
