// Paste into the Browser pane's javascript_tool on the design-system-preview page (http://localhost:8767/) while the pane is
// in view. Hidden, it draws too few frames and checks fail at random: run render_check.html in headless Chromium instead
// (SKILL.md, section E).
// Renders Menu, PeekCard, CopyId, PushDialog, ChangeCard, ProjectRow, FileRow, a Select, a MenuButton and a SplitButton in a
// ConfirmDialog and in a Dialog, and the desktop UI kit from the files as they are on disk, the components from _ds_bundle.js (so
// run bundle_check.js first), and checks what they show: change ids with their unique prefix and /n, commit ids with theirs, what
// a click on an id copies, ChangeCard's spoken label, the lists of the three controls, what ↩ with ⌃ and ⌘ does (⌃↩ passes
// ProjectRow, its name field, PushDialog and the other controls that act on ↩), the context-menu key and ⇧F10 on ProjectRow and in
// the kit's Projects window, the keys and the one Tab stop of the file list in the kit's inspector, the kit's operations, that its
// Settings window has one size on every tab and page, what its Config file page shows in the least window after a refused Save, and
// the rows of its drop menu and the way there.
// The checks take three to five minutes and go on in the page. A call returns within 40 s: with the report, or with the line
// that says to run `await DS_RENDER()` for the rest. Pasting the script again while the checks run starts nothing.
// The report: one FAIL line per failed check (an exception or a console.error in a checked page is one too), then
// `render checks: N passed, M failed`.
await (async () => {
// Runs first in each checked page: the helpers, as globals, and what that page needs to behave like a fresh, focused window.
const helpers = () => {
  const checks = { ok: 0, bad: [] }, wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const $ = (q, r = document) => r.querySelector(q), $$ = (q, r = document) => [...r.querySelectorAll(q)];
  const is = (name, got, want) => { if (JSON.stringify(got) === JSON.stringify(want)) checks.ok++; else checks.bad.push(name + ": got " + JSON.stringify(got) + ", want " + JSON.stringify(want)); };
  const step = async (name, f, failed) => { try { await f(); } catch (e) { checks.bad.push(name + ": " + e.message); if (failed) await failed(); } };
  // an id as drawn, its bold parts between stars
  const marks = (el) => [...el.childNodes].map((n) => (n.nodeName === "B" ? (n.textContent ? "*" + n.textContent + "*" : "") : n.textContent)).join("");
  const key = (k, to = window, more) => to.dispatchEvent(new KeyboardEvent("keydown", { key: k, bubbles: true, ...more }));
  const taken = (k, to, more) => !key(k, to, { cancelable: true, ...more });
  const menuOn = async (card) => { card.dispatchEvent(new MouseEvent("contextmenu", { bubbles: true, clientX: 500, clientY: 300 })); await wait(150); };
  const menuRow = (text) => $$(".zk-menu .zs-menu-item").find((b) => b.textContent.startsWith(text));
  // a pane in the background draws one frame a second at best: a scroll is told and a card moves only then, and for
  // a while after a scroll the kit hides its chrome and opens no peek
  const settled = async () => {
    await Promise.race([new Promise((r) => requestAnimationFrame(r)), wait(2000)]); await wait(500);
    for (let i = 0; i < 40 && $(".zk-win.is-calm"); i++) await wait(50);
  };
  Object.assign(window, { checks, wait, $, $$, is, step, marks, key, taken, menuOn, menuRow, settled });
  const problem = (text) => checks.bad.push("error in the page: " + String(text).slice(0, 400));
  window.addEventListener("error", (e) => problem(e.message || "cannot load " + (e.target.src || e.target.href)), true);
  window.addEventListener("unhandledrejection", (e) => problem(e.reason && e.reason.message || e.reason));
  const error = console.error;
  console.error = (...a) => { problem(a.join(" ")); error.apply(console, a); };
  // the widths the kit remembers belong to whoever used it in this browser
  Storage.prototype.getItem = () => null;
  // with so few frames a smooth scroll would still run when the next check starts
  const scrollTo = Element.prototype.scrollTo;
  Element.prototype.scrollTo = function (to) { scrollTo.call(this, { ...to, behavior: "instant" }); };
  // focus() and blur() in a page without the system's focus move the focus but send no event
  for (const name of ["focus", "blur"]) {
    const real = HTMLElement.prototype[name];
    HTMLElement.prototype[name] = function (...a) {
      const from = document.activeElement;
      let told = false;
      const hear = () => { told = true; };
      ["focusin", "focusout"].forEach((t) => window.addEventListener(t, hear, true));
      real.apply(this, a);
      ["focusin", "focusout"].forEach((t) => window.removeEventListener(t, hear, true));
      const to = document.activeElement;
      if (told || from === to) return;
      if (from !== document.body) from.dispatchEvent(new FocusEvent("focusout", { bubbles: true, relatedTarget: to === document.body ? null : to }));
      if (to !== document.body) to.dispatchEvent(new FocusEvent("focusin", { bubbles: true, relatedTarget: from === document.body ? null : from }));
    };
  }
};

const components = async () => {
  const Z = window.ZanshinDesignSystem_a33847, h = React.createElement, host = $("#root");
  let mounted;
  const draw = (type, props) => { if (mounted) mounted.unmount(); mounted = ReactDOM.createRoot(host); ReactDOM.flushSync(() => mounted.render(h(type, props))); };
  const ids = (q) => $$(q + " .zs-cid").map(marks);
  const label = (p) => { draw(Z.ChangeCard, p); return $(".zs-card").getAttribute("aria-label"); };

  await step("Menu", () => {
    draw(Z.Menu, { id: "tnrkslqw", prefix: 1, offset: 1, subject: "s", items: [] });
    is("Menu: prefix and /n", ids(".zs-menu-head"), ["*t*nrkslqw*/1*"]);
    is("Menu: prefix is no attribute", $(".zs-menu").hasAttribute("prefix"), false);
    draw(Z.Menu, { id: "tnrkslqw", subject: "s", items: [] });
    is("Menu: without them", ids(".zs-menu-head"), ["*tn*rkslqw"]);
  });
  await step("Peek", async () => {
    const p = { id: "tnrkslqw", prefix: 3, offset: 1, commit: "f3bef9a5c0d1", commitPrefix: 3, subject: "s" };
    const look = (x) => { const s = getComputedStyle(x); return [s.fontWeight, s.color, s.fontSize]; };
    draw(Z.PeekCard, p);
    is("Peek: both ids", ids(".zs-peek-meta"), ["*tnr*kslqw*/1*", "*f3b*ef9a5"]);
    is("Peek: jj and git", $$(".zs-peek sub").map((x) => x.textContent), ["jj", "git"]);
    const [cid, git] = $$(".zs-peek .zs-cid");
    is("Peek: both ids look the same", [look(git), look($("b", git))], [look(cid), look($("b", cid))]);
    is("Peek: its ids are no Tab stops", $$(".zs-copyid").map((x) => x.tabIndex), [-1, -1]);
    draw(Z.PeekCard, { ...p, commitPrefix: undefined }); is("Peek: an unknown commit prefix", ids(".zs-peek")[1], "f3bef9a5");
    draw(Z.PeekCard, { ...p, commitPrefix: 10 }); is("Peek: a commit prefix over 8", ids(".zs-peek")[1], "*f3bef9a5c0*");
    draw(Z.PeekCard, { ...p, distance: "right below", action: h(Z.Button, { size: "sm", icon: "parent" }, "Select parent") });
    is("Parent peek: one button", $$(".zs-peek button").map((b) => b.textContent), ["Select parent"]);
    is("Parent peek: it sits at the right end", Math.round($(".zs-peek-act").getBoundingClientRect().right - $(".zs-peek button").getBoundingClientRect().right), 0);
    is("Parent peek: its ids are Tab stops", $$(".zs-copyid").map((x) => x.tabIndex), [0, 0]);
  });
  await step("CopyId", async () => {
    let copied = null, refuse = false;
    Object.defineProperty(navigator, "clipboard", { configurable: true, value: { writeText: async (t) => { if (refuse) throw new Error("no"); copied = t; } } });
    draw(Z.CopyId, { id: "tnrkslqwxyzv", prefix: 3, offset: 1, tool: "jj" });
    const id = $(".zs-copyid"), pop = () => ($(".zs-copyid-pop") || {}).textContent;
    is("CopyId: the tooltip names the full id", id.title, "Click to copy\ntnrkslqwxyzv/1");
    id.click(); await wait(20); is("CopyId: a click copies it whole", [copied, $(".zs-copyid-tip").textContent], ["tnrkslqwxyzv/1", "Copied"]);
    copied = null; key("Enter", id); await wait(20); is("CopyId: Enter too", copied, "tnrkslqwxyzv/1");
    copied = null; key(" ", id); await wait(20); is("CopyId: Space too", copied, "tnrkslqwxyzv/1");
    await wait(900); id.click(); await wait(700); is("CopyId: Copied shows its whole time after a second copy", ($(".zs-copyid-tip") || {}).textContent, "Copied");
    refuse = true; id.click(); await wait(20); is("CopyId: a refused copy shows it whole", pop(), "tnrkslqwxyzv/1");
    key("Escape"); await wait(20); is("CopyId: Esc closes that", pop(), undefined);
    id.click(); await wait(20); document.body.dispatchEvent(new MouseEvent("mousedown", { bubbles: true })); await wait(20);
    is("CopyId: a press beside it too", pop(), undefined);
    draw(Z.PeekCard, { id: "tnrkslqw", commit: "f3bef9a5c0d1", subject: "s" });
    for (const x of $$(".zs-copyid")) { x.dispatchEvent(new MouseEvent("mousedown", { bubbles: true })); x.click(); await wait(20); }
    is("CopyId: a press on the id beside it too", $$(".zs-copyid-pop").map((x) => x.textContent), ["f3bef9a5c0d1"]);
  });
  await step("Push", () => {
    const A = { id: "tnrkslqw", prefix: 3, offset: 1 }, B = { id: "tnrkslqw", prefix: 3, offset: 0 }, C = { id: "kqwtlmzr", prefix: 1, offset: 2 };
    const rows = [{ name: "exp", tracked: true, from: A, to: B, kind: "sideways", refused: "empty-description", refusedAt: C }];
    const change = { id: "ovknlmro", prefix: 1, offset: 4, generated: "push-ovknlmro", refused: "empty-description" };
    draw(Z.PushDialog, { bookmarks: rows, change });
    is("Push: from and to", ids(".zs-push-move"), ["*tnr*kslqw*/1*", "*tnr*kslqw*/0*"]);
    is("Push: the refused commit", ids(".zs-push-what"), ["*k*qwtlmzr*/2*"]);
    is("Push: the change and its refusal", ids(".zs-push-change"), ["*o*vknlmro*/4*", "*o*vknlmro*/4*"]);
    draw(Z.PushDialog, { bookmarks: [{ ...rows[0], refusedAt: undefined }], change: { ...change, refusedAt: C } });
    is("Push: without refusedAt the refused commit is `to`", ids(".zs-push-what"), ["*tnr*kslqw*/0*"]);
    is("Push: the change's refusedAt", ids(".zs-push-change"), ["*o*vknlmro*/4*", "*k*qwtlmzr*/2*"]);
    draw(Z.PushDialog, { remotes: ["origin", "upstream"], remote: ["origin", "upstream"], bookmarks: [{ name: "exp", remotes: { origin: { tracked: true, from: A, to: B, kind: "sideways" }, upstream: { from: null, to: B, kind: "new" } } }] });
    is("Push: per remote", ids(".zs-push-dests"), ["*tnr*kslqw*/1*", "*tnr*kslqw*/0*", "*tnr*kslqw*/0*"]);
    draw(Z.PushDialog, { bookmarks: [{ name: "exp", tracked: true, from: "xyzrmwpo", to: "plkmnvxo", kind: "forward", refused: "private" }], change: { id: "ovknlmro", generated: "push-ovknlmro" } });
    is("Push: plain strings", ids(".zs-push"), ["*pl*kmnvxo", "*xy*zrmwpo", "*pl*kmnvxo", "*ov*knlmro"]);
    is("Push: the command names no id", Z.PushDialog.command({ bookmarks: rows, selected: ["exp"], allow: { emptyDescription: true }, change: { ...change, on: true } }), "jj git push --bookmark exp --change @ --allow-empty-description");
  });
  await step("Push, what it does to each ref", () => {
    const A = { id: "xyzrmwpo", commit: "3b4c5d6e7f80" }, B = { id: "plkmnvxo", commit: "3c4d5e6f7081" }, from = "xyzrmwpo 3b4c5d6e7f80", to = "plkmnvxo 3c4d5e6f7081";
    const moves = ["forward", "backward", "sideways"].map((kind) => ({ name: kind, tracked: true, from: A, to: B, kind }));
    const bookmarks = [{ name: "fresh", from: null, to: B, kind: "new" }, { name: "gone", tracked: true, from: A, to: null, kind: "delete" }, ...moves, { ...moves[0], name: "v1", type: "tag" }];
    const lines = () => $$(".zs-push-move").map((m) => [m.textContent, m.className.slice(13)]);
    const places = () => $$(".zs-push-row, .zs-push-move .zs-cid").map((x) => { const b = x.getBoundingClientRect(); return [b.left, b.top, b.height].map(Math.round); });
    const move = (kind) => "move " + kind + " from " + from + " to " + to;
    const told = [["new on origin, at " + to, "is-new"], ["delete on origin, was at " + from, "is-warn"], [move("forward"), ""], [move("backward"), "is-warn"], [move("sideways"), "is-warn"]];
    draw(Z.PushDialog, { bookmarks, preview: true, skeletons: true });
    is("Push: an early line, its open direction a place", lines(), [...told, [move(""), ""]]);
    is("Push: only the checkboxes and that place wait", $$(".zs-push-row").map((r) => r.querySelectorAll(".zs-skel").length), [1, 1, 1, 1, 1, 2]);
    const before = places();
    draw(Z.PushDialog, { bookmarks });
    is("Push: the dry run's line, no pill beside it", [lines(), $$(".zs-push-kind").length], [[...told, [move("forward"), ""]], 0]);
    is("Push: it moves no row and no id", places(), before);
    draw(Z.PushDialog, { remotes: ["origin", "upstream"], remote: ["origin", "upstream"], bookmarks: bookmarks.slice(0, 2) });
    is("Push: several remotes stand before their lines", $$(".zs-push-dest").map((d) => d.textContent), ["originnew, at " + to, "upstreamnew, at " + to, "origindelete, was at " + from, "upstreamdelete, was at " + from]);
    draw(Z.PushDialog, { bookmarks: [{ ...moves[0], refused: "conflicted" }, { ...moves[0], name: "docs", tracked: false, untracked: "behind" }, { ...moves[0], name: "fix", tracked: false, untracked: "diverged" }] });
    is("Push: a pill alone where the push does nothing", $$(".zs-push-dest").map((d) => d.textContent), ["refused", "behind", "diverged"]);
  });
  await step("Push, a click on a checkbox", async () => {
    const bookmarks = [{ name: "main", tracked: true, from: "xyzrmwpo", to: "plkmnvxo", kind: "forward", inDefault: true }, { name: "old", tracked: true, from: "qrvtmkxl", to: null, kind: "delete" }];
    let told = 0;
    const keeps = () => { const [s, set] = React.useState(null); return h(Z.PushDialog, { bookmarks, selected: s, onSelect: (k) => { told++; set(k); } }); };
    draw(keeps);
    const box = () => $$(".zs-push-row .zs-check")[1], shows = () => [box().getAttribute("aria-checked"), $(".zs-push-cmd").textContent, told];
    box().click(); await wait(20); is("Push: a click on a checkbox ticks its row once", shows(), ["true", "jj git push --bookmark main --bookmark old", 1]);
    box().click(); await wait(20); is("Push: another click unticks it", shows(), ["false", "jj git push", 2]);
    $$(".zs-push-row")[1].click(); await wait(20); is("Push: so does a click beside it", shows(), ["true", "jj git push --bookmark main --bookmark old", 3]);
    is("Push: the row of a deleted bookmark has its name and its line only", $$(".zs-push-row")[1].textContent, "olddelete on origin, was at qrvtmkxl");
  });
  await step("Push, a line that does not fit", () => {
    const A = { id: "xyzrmwpo", commit: "3b4c5d6e7f80" }, B = { id: "plkmnvxo", commit: "3c4d5e6f7081" }, from = "from xyzrmwpo 3b4c5d6e7f80", to = "to plkmnvxo 3c4d5e6f7081";
    const bookmarks = [{ name: "main", tracked: true, from: A, to: B, kind: "forward", inDefault: true }, { name: "v1", type: "tag", tracked: true, from: A, to: B, kind: "forward", inDefault: true }];
    // the rows in which a text is drawn, top to bottom: [its text, left, middle, right]
    const drawn = (el) => {
      const rows = [], texts = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
      for (let n; (n = texts.nextNode());) for (let i = 0; i < n.length; i++) {
        const one = document.createRange(); one.setStart(n, i); one.setEnd(n, i + 1);
        const b = one.getClientRects()[0]; if (!b) continue;
        const mid = (b.top + b.bottom) / 2; let row = rows.find((r) => Math.abs(r[2] - mid) < 5);
        if (!row) rows.push(row = ["", b.left, mid, b.right]);
        row[0] += n.data[i]; row[1] = Math.min(row[1], b.left); row[3] = Math.max(row[3], b.right);
      }
      return rows.map(([t, ...place]) => [t.trim().replace(/\s+/g, " "), ...place.map(Math.round)]);
    };
    const near = (a, b) => Math.abs(a - b) <= 1;
    const open = (remotes, p) => draw(Z.PushDialog, { width: 560, remotes, remote: remotes, defaultRemotes: remotes, bookmarks, ...p });
    // of the first row's line on the first remote: the texts of the line, of the remote and of the pill, and what the places say
    const line = (i = 0) => {
      const row = $$(".zs-push-row")[i], dest = $(".zs-push-dest", row), end = dest.getBoundingClientRect().right;
      const move = drawn($(".zs-push-move", dest)), name = drawn($(".zs-push-remote", dest) || document.createElement("i")), pill = $(".zs-push-kind", dest) ? drawn($(".zs-push-kind", dest)) : [];
      return { texts: [name, move, pill].map((x) => x.map((r) => r[0])), name, move, pill, inside: [...name, ...move, ...pill].every((r) => r[3] <= end + 1), end };
    };
    const lease = (remote) => ({ state: "done", results: bookmarks.map((b) => ({ ref: (b.type === "tag" ? "tag:" : "") + b.name, remote, status: "lease" })) });
    for (const [when, p, i, direction, pill] of [
      ["an early line", { preview: true }, 0, "forward ", []], ["an open direction", { preview: true, skeletons: false }, 1, "", []], ["its Skeleton", { preview: true, skeletons: true }, 1, "", []],
      ["the dry run's line", {}, 0, "forward ", []], ["the line after the push", lease("origin"), 0, "forward ", ["moved on origin"]],
    ]) {
      open(["origin", "upstream"], p); const l = line(i);
      is("Push: " + when + " breaks before its to", [l.texts, l.inside], [[["origin"], ["move " + direction + from, to], pill], true]);
      is("Push: " + when + ": to stands under move, the remote and the pill on the first row", [l.move.length > 1 && near(l.move[0][1], l.move[1][1]), [...l.name, ...l.pill].every((r) => near(r[2], l.move[0][2]))], [true, true]);
    }
    for (const [remote, above] of [["ralph-bergmann", false], ["ralphbergmannsecondmirror", false], ["ralphbergmannmirrorofallmyproject", true]]) {
      open([remote, "upstream"], lease(remote)); const l = line();
      is("Push: with the remote " + remote + " no text is cut", [l.texts, l.inside], [[[remote], above ? ["move forward " + from + " " + to] : ["move forward " + from, to], ["moved on " + remote]], true]);
      is("Push: " + remote + (above ? " stands above" : " stands before") + " its line, the pill below it at the right", [l.name[0][2] < l.move[0][2] - 5, l.pill[0][2] > l.move[l.move.length - 1][2] + 5, l.end - l.pill[0][3] < 12], [above, true, true]);
    }
    const far = "mirror".repeat(18); open([far, "upstream"], lease(far)); const l = line();
    is("Push: a remote name wider than the row breaks too", [l.texts.map((t) => t.join("").replace(/ /g, "")), l.inside], [[far, ("move forward " + from + " " + to).replace(/ /g, ""), "movedon" + far], true]);
    open([far], { bookmarks: [{ name: "old", tracked: true, from: A, to: null, kind: "delete" }] }); const alone = line();
    is("Push: so does one inside a sentence", [alone.texts[1].join("").replace(/ /g, ""), alone.inside], ["deleteon" + far + ",wasat" + from.slice(5).replace(/ /g, ""), true]);
    open(["ralphbergmannmirrorforeveryrepositoryofmine"], { bookmarks: [{ name: "old", tracked: true, from: A, to: null, kind: "delete" }] });
    is("Push: a sentence breaks between its words, not between the two ids", line().texts[1], ["delete on ralphbergmannmirrorforeveryrepositoryofmine, was at", from.slice(5)]);
    open(["origin"]); is("Push: a line that fits stays in one row", line().texts, [[], ["move forward " + from + " " + to], []]);
    open(["origin", "upstream"], { width: 760 }); is("Push: in a wide window one of several remotes too", line().texts, [["origin"], ["move forward " + from + " " + to], []]);
  });
  await step("Push, before the dry runs answer", async () => {
    const two = ["origin", "upstream"], same = { tracked: true, from: "plkmnvxo", to: "plkmnvxo", kind: "none" };
    const bookmarks = [{ name: "docs", remotes: { origin: { tracked: true, from: "xyzrmwpo", to: "plkmnvxo", kind: "sideways", inDefault: true }, upstream: same } }, { name: "old", remotes: { origin: { tracked: true, from: "qrvtmkxl", to: null, kind: "delete" }, upstream: same } }, { name: "v1", type: "tag", remotes: { origin: { from: null, to: "plkmnvxo", kind: "new", refused: "conflicted" }, upstream: { from: null, to: "plkmnvxo", kind: "new" } } }];
    let ran;
    const props = { remotes: two, defaultRemotes: two, bookmarks, preview: true, change: { id: "ovknlmro", generated: "push-ovknlmro", refused: "empty-description" }, onPush: (cmd) => { ran = cmd; } };
    const tops = () => $$(".zs-push-row, .zs-push-change").map((r) => { const b = r.getBoundingClientRect(); return [b.top, b.height]; });
    const push = () => $$(".zs-push-btns button").find((b) => b.textContent === "Push");
    draw(Z.PushDialog, props);
    is("Push: early rows say what the lists tell", $$(".zs-push-row").map((r) => r.textContent), ["docsoriginmove sideways from xyzrmwpo to plkmnvxoupstream", "oldorigindelete, was at qrvtmkxlupstream", "v1tagoriginto plkmnvxoupstreamnew, at plkmnvxo"]);
    is("Push: an early row has no checkbox, pill or refusal", $$(".zs-push-row .zs-check, .zs-push-row .zs-push-kind, .zs-push .is-refused, .zs-push-note").length, 0);
    is("Push: its places are empty at first", $$(".zs-push .zs-skel").length, 0);
    is("Push: the remotes and the modes can be chosen, @ not yet", $$(".zs-push-to button, .zs-push-bk, .zs-push-change .zs-check, .zs-push-change-in").map((b) => b.disabled), [...Array(6).fill(false), true, true]);
    is("Push: the command, its check, Push on", [$(".zs-push-cmd").textContent, $(".zs-push-hint").textContent, push().disabled], ["jj git push", "Checking…", false]);
    push().click(); is("Push: it runs the shown command", ran, "jj git push");
    const before = tops(); await wait(1500);
    is("Push: then a Skeleton for each checkbox", $$(".zs-push-row").map((r) => r.querySelectorAll(".zs-skel").length), [1, 1, 1]);
    is("Push: no row moves", tops(), before);
    const ticks = () => $$(".zs-push-row .zs-check").map((c) => [c.getAttribute("aria-checked"), c.disabled]);
    draw(Z.PushDialog, { ...props, ticks: true, skeletons: true });
    is("Push: the shown command's dry run ticks what it sends", ticks(), [["true", true], ["false", true], ["false", true]]);
    is("Push: no row moves with the ticks", [$$(".zs-push .zs-skel").length, tops()], [0, before]);
    draw(Z.PushDialog, { ...props, ticks: true, bulk: "deleted" });
    is("Push: another mode's ticks", ticks(), [["false", true], ["true", true], ["false", true]]);
    draw(Z.PushDialog, { ...props, preview: false, bulk: "deleted" });
    is("Push: the mode chosen in the preview stays when the rows come", [ticks(), $(".zs-push-cmd").textContent], [[["false", false], ["true", false], ["false", true]], "jj git push --deleted"]);
    draw(Z.PushDialog, { ...props, preview: false, checking: true });
    is("Push: a changed command's check leaves Push on", [$(".zs-push-hint").textContent, push().disabled], ["Checking…", false]);
    // the window with its choices kept, as an app keeps them
    const keeps = (first) => () => {
      const [s, set] = React.useState(first), up = (k) => (v) => set((p) => ({ ...p, [k]: v }));
      return h(Z.PushDialog, { ...props, defaultRemotes: ["origin"], ...s, onRemote: up("remote"), onBulk: up("bulk"), onSelect: up("selected") });
    };
    const pick = async (text) => { $$(".zs-push-to button, .zs-push-bk").find((b) => b.textContent === text).click(); await null; };
    draw(keeps({ selected: ["old"] }));
    is("Push: a set picked by hand needs no dry run", [ticks(), $(".zs-push-cmd").textContent], [[["false", true], ["true", true], ["false", true]], "jj git push --bookmark old"]);
    await pick("upstream"); is("Push: another remote keeps it", $(".zs-push-cmd").textContent, "jj git push --remote origin --remote upstream --bookmark old");
    await pick("All"); push().click();
    is("Push: the footer follows the remote and the mode, and Push runs it", [$(".zs-push-cmd").textContent, ran, ticks()], [...Array(2).fill("jj git push --remote origin --remote upstream --all"), []]);
    await wait(1500); const skeletons = () => $$(".zs-push .zs-skel").length;
    const filled = skeletons(); await pick("origin"); const anew = skeletons(); await wait(1500);
    is("Push: another remote starts the 300 ms anew", [filled, anew, skeletons()], [3, 0, 1]);
    const keys = []; let at = true;
    draw(Z.PushDialog, { ...props, preview: false, onSelect: (k) => keys.push(k) });
    await pick("All"); await pick("Deleted"); await pick("As jj git push");
    is("Push: an owner that keeps no mode gets the keys a mode picks", keys, [["docs", "tag:v1"], ["old"], null]);
    draw(Z.PushDialog, { ...props, change: { ...props.change, refused: undefined, on: true }, onChange: (c) => { at = c.on; } });
    await pick("All"); is("Push: a mode unticks @", at, false);
  });
  // a chosen remote where a ref is new while it has something to send to another chosen one that has it: a small checkbox creates it there
  {
    const A = { id: "xyzrmwpo", commit: "3b4c5d6e7f80" }, B = { id: "plkmnvxo", commit: "3c4d5e6f7081" }, two = ["origin", "upstream"];
    const moved = { tracked: true, from: A, to: B, kind: "forward", inDefault: true }, fresh = { from: null, to: B, kind: "new" }, same = { tracked: true, from: B, to: B, kind: "none" };
    const ref = (name, origin, upstream, more) => ({ name, remotes: { origin, upstream }, ...more });
    const beta = ref("beta", moved, fresh), docs = ref("docs", moved, moved), main = ref("main", moved, moved), v2 = ref("v2", moved, fresh, { type: "tag" });
    const rowOf = (name) => $$(".zs-push-row").find((r) => $(".zs-push-name", r).textContent === name);
    const row = (name) => $(".zs-check", rowOf(name)), small = (name) => $(".zs-push-dests .zs-check", rowOf(name));
    const on = (box) => box && box.getAttribute("aria-checked") === "true", pills = (name) => $$(".zs-push-kind", rowOf(name)).map((k) => k.textContent);
    const cmd = () => $(".zs-push-cmd").textContent.split("\n"), track = "jj bookmark track beta@upstream";
    const places = () => $$(".zs-push-row, .zs-push-move, .zs-push-remote").map((x) => { const b = x.getBoundingClientRect(); return [b.left, b.top, b.height].map(Math.round); });
    const click = async (el) => { el.click(); await wait(20); };
    const pick = (text) => click($$(".zs-push button").find((b) => b.textContent === text));
    const tip = async (el) => {
      el.dispatchEvent(new MouseEvent("mouseover", { bubbles: true })); await wait(900);
      const text = ["l", "cmd"].map((part) => ($(".zs-tip-" + part) || {}).textContent);
      el.dispatchEvent(new MouseEvent("mouseout", { bubbles: true, relatedTarget: document.body })); await wait(300);
      return text;
    };
    // the window with its choices kept, as an app keeps them
    const open = (bookmarks, p) => draw(() => {
      const [s, set] = React.useState({ remote: two, selected: null, created: null, bulk: null, allow: {} }), up = (k) => (v) => set((x) => ({ ...x, [k]: v }));
      return h(Z.PushDialog, { width: 560, remotes: two, defaultRemotes: two, bookmarks, ...s, onRemote: up("remote"), onSelect: up("selected"), onCreated: up("created"), onBulk: up("bulk"), onAllow: up("allow"), ...p });
    });
    await step("Push, the small checkbox of a second remote", async () => {
      const off = "beta isn’t on upstream yet, and jj doesn’t create it there by itself. Pick this line to create it there.", made = "Push creates beta on upstream. From then on jj git push keeps it up to date there too.";
      open([beta, docs, main]);
      is("Push: one line has it, off, and says so", [$$(".zs-push-dests .zs-check").length, on(small("beta")), pills("beta"), small("beta").getAttribute("aria-label")], [1, false, ["will not be pushed"], "beta on upstream, will not be pushed"]);
      is("Push: it stands before the remote's name, 13 wide, and the line is dimmed", [small("beta").offsetWidth, !!small("beta").closest(".zs-push-remote"), getComputedStyle($$(".zs-push-move", rowOf("beta"))[1]).color === getComputedStyle($(".zs-push-remote")).color], [13, true, true]);
      is("Push: the tooltip of it and of its text", [await tip(small("beta")), await tip($(".zs-push-kind", rowOf("beta")))], [[off, undefined], [off, undefined]]);
      const before = places(); await click(small("beta"));
      is("Push: ticked, it creates the bookmark there and tracks it first", [on(small("beta")), pills("beta"), small("beta").getAttribute("aria-label"), cmd()], [true, ["will create a new bookmark"], "beta on upstream, will create a new bookmark", [track, "jj git push --bookmark beta --bookmark docs --bookmark main"]]);
      is("Push: that moves no row", places(), before);
      is("Push: the tooltip then names the command of the footer", await tip(small("beta")), [made, track]);
      await click(row("beta")); is("Push: unticking the row turns it off", [on(row("beta")), on(small("beta"))], [false, false]);
      await click(small("beta")); is("Push: ticking it ticks the row", [on(row("beta")), on(small("beta"))], [true, true]);
      await click(small("beta")); is("Push: unticking it leaves the row ticked", [on(row("beta")), on(small("beta"))], [true, false]);
      await pick("All"); is("Push: All creates the bookmark by itself", [on(small("beta")), cmd(), await tip(small("beta"))], [true, ["jj git push --all"], [made, undefined]]);
      await click(row("docs")); is("Push: a tick in another row leaves it on", [on(small("beta")), cmd()], [true, [track, "jj git push --bookmark beta --bookmark main"]]);
      await pick("All"); await click(small("beta")); is("Push: off again, the rows of All are the preselection, which jj git push sends alone", [on(row("beta")), on(small("beta")), cmd()], [true, false, ["jj git push"]]);
      open([v2]); await click(small("v2")); is("Push: a tag", [pills("v2"), cmd()], [["will create a new tag"], ["jj tag track v2@upstream", "jj git push --tag v2"]]);
    });
    await step("Push, the first tick by hand", async () => {
      open([beta, docs, main]); const before = places(); await click(row("docs"));
      is("Push: it changes only its own row, and each set of remotes gets a push", [["beta", "docs", "main"].map((n) => on(row(n))), cmd()], [[true, false, true], ["jj git push --bookmark main", "jj git push --remote origin --bookmark beta"]]);
      is("Push: it moves no row", places(), before);
    });
    await step("Push, another choice of remotes", async () => {
      open([beta, docs, main]); await click(row("docs")); await pick("origin");
      is("Push: a row that goes to no remote still chosen loses its tick", [on(row("beta")), cmd()], [false, ["jj git push --remote upstream --bookmark main"]]);
      await pick("origin"); is("Push: choosing the remote again creates nothing on the other", [on(row("beta")), on(small("beta")), cmd()], [false, false, ["jj git push --bookmark main"]]);
      open([beta, ref("done", same, fresh), ref("new", fresh, fresh)]); await pick("origin");
      for (const name of ["beta", "done", "new"]) await click(row(name));
      is("Push: without a second remote the row's checkbox is enough, and only a ref that another remote tracks is tracked first", [$$(".zs-push-dests .zs-check").length, cmd()], [0, [track, "jj bookmark track done@upstream", "jj git push --remote upstream --bookmark beta --bookmark done --bookmark new"]]);
    });
    await step("Push, a refused row with a second remote", async () => {
      const shows = () => [on(small("beta")), small("beta").disabled], allow = () => pick("Allow empty descriptions");
      open([{ ...beta, refused: "empty-description" }]); is("Push: its small checkbox is off and disabled", shows(), [false, true]);
      await allow(); await click(small("beta")); is("Push: Allow enables it", [shows(), cmd()], [[true, false], [track, "jj git push --bookmark beta --allow-empty-description"]]);
      await allow(); is("Push: taking Allow back turns it off", shows(), [false, true]);
    });
    await step("Push, an early row with a second remote", () => {
      open([beta, docs, main]); const ready = places();
      const early = (skeletons) => { open([beta, docs, main], { preview: true, skeletons }); return [$$(".zs-push-dests .zs-push-place").map((p) => [p.offsetWidth, p.offsetHeight, $$(".zs-skel", p).length]), $$(".zs-push-dests .zs-check, .zs-push-kind").length]; };
      is("Push: it keeps the place of the small checkbox free, then shows a Skeleton there", [early(false), early(true)], [[[[13, 13, 0]], 0], [[[13, 13, 1]], 0]]);
      is("Push: so no row and no line moves", places(), ready);
    });
    for (const [pill, kind] of [["diverged", "sideways"], ["behind", "backward"]]) await step("Push, a new ref whose other remote is " + pill, async () => {
      const refs = [ref("fix", fresh, { from: A, to: B, kind, untracked: pill }), main], shows = () => [on(small("fix")), small("fix").disabled, pills("fix"), on(row("fix")), cmd()];
      // the note and its actions come with the answer, so only the left edges can stay: of the remotes' names and of the new ref's ids
      const lefts = () => [...$$(".zs-push-remote > span:last-child", rowOf("fix")), ...$$(".zs-cid", $(".zs-push-dest", rowOf("fix")))].map((x) => Math.round(x.getBoundingClientRect().left));
      open(refs, { preview: true, skeletons: true }); const early = lefts();
      open(refs); is("Push: " + pill + ", nothing moves sideways with the answer", lefts(), early);
      const off = [false, true, ["will not be pushed", pill], false, ["jj git push"]];
      is("Push: " + pill + ", its small checkbox is off and disabled, and says so", [shows(), small("fix").getAttribute("aria-label")], [off, "fix on origin, will not be pushed"]);
      await click(small("fix")); is("Push: " + pill + ", a click on it changes nothing", shows(), off);
    });
    await step("Push, a new ref of the preselection whose other remote is diverged", async () => {
      const shows = () => [on(small("fix")), small("fix").disabled, pills("fix")[0], on(row("fix")), cmd()];
      open([ref("fix", { ...fresh, tracked: true, inDefault: true }, { from: A, to: B, kind: "sideways", untracked: "diverged" }), main]);
      is("Push: the preselection creates it, so its small checkbox is on", shows(), [true, false, "will create a new bookmark", true, ["jj git push"]]);
      await click(small("fix")); is("Push: unticked, it is off and disabled", shows(), [false, true, "will not be pushed", false, ["jj git push --bookmark main"]]);
    });
    await step("Push, a ref of the preselection that another remote blocks by name", async () => {
      const diverged = { from: A, to: B, kind: "sideways", untracked: "diverged" }, behind = { from: A, to: B, kind: "backward", untracked: "behind" }, conflicted = { from: null, to: B, kind: "forward", refused: "conflicted" };
      const named = ["jj git push --bookmark main", "jj git push --remote origin --bookmark fix"], shows = () => [on(row("fix")), row("fix").disabled, pills("fix"), cmd()];
      for (const [what, origin, upstream, said] of [["new, diverged", { ...fresh, tracked: true, inDefault: true }, diverged, ["will create a new bookmark", "not sent"]], ["moved, behind", moved, behind, ["not sent"]], ["moved, conflicted", moved, conflicted, ["not sent"]]]) {
        const fix = ref("fix", origin, upstream), kept = [true, false, said, named];
        open([docs, fix, main]); is("Push: " + what + ", jj git push sends it to origin", shows(), [true, false, said, ["jj git push"]]);
        const before = places(); await click(row("docs")); is("Push: " + what + ", a tick in another row leaves it there", shows(), kept);
        is("Push: " + what + ", that moves no row", places(), before);
        await pick("upstream"); await pick("upstream"); is("Push: " + what + ", so does the other remote, off and on again", shows(), kept);
        await click(row("docs")); is("Push: " + what + ", the preselection again is jj git push", cmd(), ["jj git push"]);
        await click(row("fix")); is("Push: " + what + ", unticked it is blocked", [on(row("fix")), row("fix").disabled, cmd()], [false, true, ["jj git push --bookmark docs --bookmark main"]]);
        open([fix, main], { change: { id: "xsytzwlp", generated: "push-xsytzwlp", on: true } }); is("Push: " + what + ", @ leaves it there", shows(), [true, false, said, ["jj git push --bookmark main --change @", named[1]]]);
        open([{ ...docs, refused: "empty-description" }, fix, main]); is("Push: " + what + ", a refused row leaves it there", shows(), kept);
        open([docs, fix, main]); await pick("All"); await click(row("docs")); is("Push: " + what + ", All leaves it out, and so does a tick after it", [on(row("fix")), row("fix").disabled, cmd()], [false, true, [named[0]]]);
      }
      open([ref("fix", fresh, conflicted), main], { onBulk: undefined }); await pick("All"); is("Push: All leaves it out too where the owner keeps no mode", [on(row("fix")), cmd()], [false, [named[0]]]);
      const three = [...two, "backup"], at = (name, origin, upstream, backup) => ({ name, remotes: { origin, upstream, backup } });
      open([at("docs", moved, moved, moved), at("fix", moved, diverged, { ...moved, inDefault: false }), at("main", moved, moved, moved)], { remotes: three, defaultRemotes: three, remote: three });
      await click(row("docs")); is("Push: by hand it goes to every other remote that has it, as any row does", shows(), [true, false, ["not sent"], ["jj git push --bookmark main", "jj git push --remote origin --remote backup --bookmark fix"]]);
      await click(row("main")); await click(row("main")); await click(row("docs")); is("Push: the preselection again is jj git push, also with a third remote", cmd(), ["jj git push"]);
    });
    await step("Push, a remote that the mode leaves out", async () => {
      open([ref("main", moved, { ...moved, inDefault: false }), docs]); is("Push: not sent there", pills("main"), ["not sent"]);
      await click(row("docs")); is("Push: by hand the row goes there too", [pills("main"), cmd()], [[], ["jj git push --bookmark main"]]);
      open([ref("main", moved, { from: A, to: B, kind: "forward", untracked: "ahead" })]); await pick("Tracked");
      is("Push: Tracked leaves out a remote where the ref is not tracked", [pills("main"), cmd()], [["not sent"], ["jj git push --tracked"]]);
    });
    await step("Push, a ref that is conflicted on the remote", async () => {
      let ran; const split = { from: null, to: B, kind: "forward", refused: "conflicted" }, said = (n) => "upstream’s " + n + " moved two ways since your last fetch. Fetching brings it up to date.";
      const says = () => $$(".zs-push-what").map((w) => $$(".zs-push-sub, .zs-push-help, .zs-chip", w).map((x) => x.textContent));
      open([ref("fix", same, split), ref("v3", same, split, { type: "tag" })], { onFix: (c) => { ran = c; } });
      is("Push: untracked, one sentence and Fetch", says(), [[said("fix"), "Fetch"], [said("v3"), "Fetch"]]);
      await pick("Fetch"); is("Push: Fetch asks that remote, the row is not ticked", [ran, on(row("fix")), row("fix").disabled], ["jj git fetch --remote upstream", false, true]);
      open([ref("fix", same, { ...split, tracked: true })]); is("Push: tracked, jj's words above it", says(), [["Refused on upstream — fix@upstream is conflicted · jj git fetch", said("fix"), "Fetch"]]);
    });
    await step("Push, the tooltips of the modes", async () => {
      const mode = async (text) => (await tip($$(".zs-push-bk").find((b) => b.textContent === text)))[0];
      for (const [rows, word] of [[[main], "bookmark"], [[main, v2], "bookmark or tag"]]) {
        open(rows);
        is("Push: Tracked and All, " + word, [await mode("Tracked"), await mode("All")], ["Every " + word + " you track that has something to send, except the ones you deleted here — also those outside @’s history.", "Every " + word + " that has something to send, except the ones you deleted here — new ones too, jj tracks them."]);
      }
    });
    await step("Push, two pushes of which one failed", async () => {
      let again = 0; const told = (name, remote, status) => ({ ref: name, remote, status }), buttons = () => $$(".zs-push-btns button").map((b) => b.textContent);
      const shows = (ran, results) => { open([beta, docs, main], { state: "done", selected: ["beta", "main"], created: [], ran, results, onAgain: () => { again++; } }); return [pills("main"), pills("beta"), $(".zs-push-note-t").textContent, cmd()]; };
      is("Push: the second", shows({ pushes: 2, recorded: 1 }, [told("main", "origin", "pushed"), told("main", "upstream", "pushed"), told("beta", "origin", "lease")]),
        [["pushed", "pushed"], ["moved on origin"], "Pushed 2 of 3 — the rest stayed as they were on origin, upstream. Only the first push is recorded.", ["jj git push --bookmark main", "jj git push --remote origin --bookmark beta"]]);
      is("Push: Push again stands beside Done", buttons(), ["Push again", "Done"]); await pick("Push again"); is("Push: it pushes again", again, 1);
      is("Push: the first, so the second did not run", shows({ pushes: 1, recorded: 0 }, [told("main", "origin", "rejected"), told("main", "upstream", "unsent"), told("beta", "origin", "unsent")]),
        [["rejected", "not pushed"], ["not pushed"], "Pushed 0 of 3 — the rest stayed as they were on origin, upstream. Nothing was recorded.", ["jj git push --bookmark main"]]);
      open([main], { state: "done", results: [told("main", "origin", "pushed"), told("main", "upstream", "lease")] });
      is("Push: after one push there is only Done", [buttons(), $(".zs-push-note-t").textContent.endsWith(" The push is recorded, so Undo works as usual.")], [["Done"], true]);
    });
  }
  await step("Card label", () => {
    const says = (name, p, want) => is("Card label: " + name, label(p), want);
    says("the id with /n", { id: "xsytzwlpkmno", prefix: 3, offset: 1, subject: "fix: a" }, "fix: a, xsytzwlp/1, divergent");
    says("/0", { id: "xsytzwlp", offset: 0, subject: "fix: a", detailed: false }, "fix: a, xsytz/0, divergent");
    says("no /n", { id: "xsytzwlp", subject: "fix: a", detailed: false }, "fix: a, xsytz");
    says("a longer prefix", { id: "xsytzwlpkmno", prefix: 10, subject: "fix: a" }, "fix: a, xsytzwlpkm");
    says("the working copy without a description", { id: "ovknlmro", workingCopy: true }, "Working copy, no description, ovknl");
    says("immutable", { id: "vruxwmqv", immutable: true, subject: "Release" }, "Immutable, Release, vruxwmqv");
    for (const p of [{ id: "xsytzwlpkmno", prefix: 10, offset: 2 }, { id: "xsytzwlpkmno", prefix: 0, offset: 2, detailed: false }]) {
      const said = label(p).split(", ")[1];
      is("Card label: the id as shown", said, $(".zs-cid").textContent);
    }
    const base = { id: "kxwsnptm", subject: "feat: swipe gestures" }, said = "feat: swipe gestures, kxwsnptm";
    says("author and date", { ...base, author: "Ralph Stein", date: "40m", immutable: true }, "Immutable, " + said + ", Ralph, 40 minutes ago");
    says("compact too", { ...base, author: "Ralph Stein", date: "3h", detailed: false }, "feat: swipe gestures, kxwsn, Ralph, 3 hours ago");
    for (const [date, words] of [["1m", "1 minute ago"], ["1h", "1 hour ago"], ["1d", "1 day ago"], ["3d", "3 days ago"], ["now", "now"], ["Sep 19", "Sep 19"], ["Dec 29, 2025", "Dec 29, 2025"]]) says("date " + date, { ...base, date }, said + ", " + words);
    says("flags", { id: "kxwsnptm", offset: 1, empty: true, conflict: true, merge: true, date: "40m" }, "no description, kxwsnptm/1, 40 minutes ago, empty, conflict, merge, divergent");
    says("hidden", { ...base, offset: 2, hidden: true }, said + "/2, hidden");
    is("Card: a hidden commit's card still shows", [$(".zs-card").hasAttribute("hidden"), $(".zs-card").offsetHeight > 0], [false, true]);
    says("/0 is divergent too", { ...base, offset: 0 }, said + "/0, divergent");
    says("root", { id: "zzzzzzzz", root: true, immutable: true }, "root(), zzzzzzzz");
    says("workspaces", { ...base, workingCopy: true, workspaces: ["default", "docs", "ci"], ownWorkspace: "default" }, "Working copy of default, working copy of ci, docs, feat: swipe gestures, kxwsn");
    says("the working copy", { ...base, workingCopy: true }, "Working copy, feat: swipe gestures, kxwsn");
    says("the working copy of a workspace without a name", { ...base, workingCopy: true, workspaces: ["docs"] }, "Working copy, working copy of docs, feat: swipe gestures, kxwsn");
    says("nothing to add", base, said);
  });
  // a dialog keeps its presses to itself: a list in it must hear them all the same
  const items = [{ id: "a", label: "a" }, { id: "b", label: "b" }];
  for (const [name, control, opener] of [
    ["Select", () => h(Z.Select, { label: "Add to", value: "a", options: ["a", "b"] }), ".zs-select"],
    ["MenuButton", () => h(Z.MenuButton, { items }, "Squash"), ".zs-menubtn"],
    ["SplitButton", () => h(Z.SplitButton, { label: "Commit", items }), ".zs-splitbtn-chev"],
  ]) for (const [where, around, frame] of [["a ConfirmDialog", Z.ConfirmDialog, ".zs-alert"], ["a Dialog", Z.Dialog, ".zs-dialog"]]) await step(name + " in " + where, async () => {
    const press = async (el) => { for (const type of ["mousedown", "mouseup", "click"]) el.dispatchEvent(new MouseEvent(type, { bubbles: true, cancelable: true })); await wait(250); };
    let closed = 0;
    draw(around, { title: "Ignore out.log", onCancel: () => closed++, onClose: () => closed++, children: control() });
    await press($(opener));
    is(name + " in " + where + ": a press opens the list", $$(".zs-menu").length, 1);
    await press($(frame + "-title"));
    is(name + " in " + where + ": a press beside it closes only the list", [$$(".zs-menu").length, $$(frame).length, closed], [0, 1, 0]);
  });
  await step("ConfirmDialog's keys", () => {
    const did = [];
    const enter = (more) => { const e = new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true, ...more }); $('.zs-alert [data-k="cancel"]').dispatchEvent(e); did.push(e.defaultPrevented ? "taken" : "passed on"); };
    draw(Z.ConfirmDialog, { title: "Clear history?", onConfirm: () => did.push("confirm"), onCancel: () => did.push("cancel") });
    enter({ ctrlKey: true }); enter({ ctrlKey: true, metaKey: true }); enter({ metaKey: true }); enter();
    is("ConfirmDialog: ⌃↩, ⌃⌘↩, ⌘↩, ↩", did, ["passed on", "passed on", "confirm", "taken", "cancel", "taken"]);
  });
  await step("⌃↩", () => {
    const did = [], tell = (what) => () => did.push(what);
    for (const [name, type, props, q] of [
      ["a project's row", Z.ProjectRow, { name: "app", onDoubleClick: tell("did it") }, ".zs-proj"],
      ["a group's row", Z.ProjectRow, { kind: "group", name: "work", onToggle: tell("did it") }, ".zs-proj"],
      ["a group's name field", Z.ProjectRow, { kind: "group", editing: true, name: "work", onCommit: tell("did it"), onCancel: tell("cancelled") }, ".zs-proj input"],
      ["PushDialog", Z.PushDialog, { bookmarks: [{ name: "exp", tracked: true, from: "xyzrmwpo", to: "plkmnvxo", kind: "forward" }], selected: ["exp"], onPush: tell("did it") }, ".zs-push"],
      ["FileRow", Z.FileRow, { path: "a.txt", onClick: tell("did it") }, ".zs-file"],
      ["SplitDivider", Z.SplitDivider, { value: 100, defaultValue: 50, onChange: tell("did it") }, ".zs-split"],
      ["ResizeEdge", Z.ResizeEdge, { value: 100, min: 50, defaultValue: 60, onReset: tell("did it") }, ".zs-resize"],
      ["a remote's name field", Z.RemotesGroup, { initialForm: { mode: "rename", of: "origin", name: "fork", url: "", push: "" }, remotes: [{ name: "origin", url: "u" }], onRun: tell("did it") }, ".zs-rem-form input"],
    ]) {
      draw(type, props); did.length = 0;
      const passed = !taken("Enter", $(q), { ctrlKey: true }), before = [...did];
      is("⌃↩ passes " + name + ", ↩ acts", [passed, before, taken("Enter", $(q)), did], [true, [], true, ["did it"]]);
    }
    draw(Z.CopyId, { id: "tnrkslqw" });
    is("⌃↩ and ⌃Space pass CopyId, ↩ and Space do not", [["Enter", true], [" ", true], ["Enter"], [" "]].map(([k, ctrlKey]) => taken(k, $(".zs-copyid"), { ctrlKey })), [false, false, true, true]);
    draw(Z.Select, { value: "a", options: ["a", "b"] });
    const opens = (more) => { ReactDOM.flushSync(() => taken("Enter", $(".zs-select"), more)); return $$(".zs-menu").length; };
    is("⌃↩ passes Select, ↩ opens it", [opens({ ctrlKey: true }), opens()], [0, 1]);
    // a browser clicks a focused button in the keypress, which no keydown handler sees
    draw(Z.Button, { children: "Push" });
    const clicks = (ctrlKey) => $(".zs-btn").dispatchEvent(new KeyboardEvent("keypress", { key: "Enter", bubbles: true, cancelable: true, ctrlKey }));
    is("the browser clicks a focused button on ↩, not on ⌃↩", [clicks(false), clicks(true)], [true, false]);
  });
  await step("FileRow's keys", () => {
    const did = [], row = () => $(".zs-file");
    draw(Z.FileRow, { path: "a.txt", selectable: true, onClick: () => did.push("click"), onCheck: () => did.push("check") });
    is("FileRow: a held ↩ or Space does nothing more", [taken("Enter", row(), { repeat: true }), taken(" ", row(), { repeat: true }), did], [true, true, []]);
    is("FileRow: ↩, Space and ↓ pass with ⌘, ⌥ or ⇧", ["metaKey", "altKey", "shiftKey"].flatMap((m) => ["Enter", " ", "ArrowDown"].map((k) => taken(k, row(), { [m]: true }))), Array(9).fill(false));
  });
  await step("A project's row and its menu", () => {
    const got = [], more = (e) => got.push(e.currentTarget.className.split(" ")[0]), row = () => $(".zs-proj"), dots = () => $(".zs-proj-more");
    for (const kind of ["project", "group"]) {
      draw(Z.ProjectRow, { kind, name: "app", onMore: more });
      for (const [name, el] of [["the row", row()], ["its •••", dots()]]) {
        const opens = (k, o) => { got.length = 0; return [taken(k, el, o), ...got]; }, where = "ProjectRow, " + kind + ", " + name + ": ";
        is(where + "the context-menu key and ⇧F10 open the menu, for the row", [opens("ContextMenu"), opens("F10", { shiftKey: true })], [[true, "zs-proj"], [true, "zs-proj"]]);
        is(where + "a held key opens it once", [opens("ContextMenu", { repeat: true }), opens("F10", { shiftKey: true, repeat: true })], [[true], [true]]);
        is(where + "F10, ⌘⇧F10, ⌥⇧F10, ⌃⇧F10 open none", [opens("F10"), ...["metaKey", "altKey", "ctrlKey"].map((m) => opens("F10", { shiftKey: true, [m]: true }))], [[false], [false], [false], [false]]);
      }
    }
  });
};

const kit = async () => {
  const D = window.ZK_DATA, DIV = "tnrkslqw";
  let all = D.changes.map((c) => c.id);
  const pre = (id) => { let n = 1; while (all.some((x) => x !== id && x.startsWith(id.slice(0, n)))) n++; return n; };
  const want = (id, len = 8) => { const n = pre(id); return "*" + id.slice(0, n) + "*" + id.slice(n, len) + (id === DIV ? "*/1*" : ""); };
  // a commit id as the sample data has it, before any operation adds a commit
  const commits = D.changes.map((c) => c.commit), commitOf = (id) => D.changes.find((c) => c.id === id).commit;
  const preCommit = (c) => { let n = 1; while (commits.some((x) => x !== c && x.startsWith(c.slice(0, n)))) n++; return n; };
  const wantCommit = (id) => { const c = commitOf(id), n = preCommit(c); return "*" + c.slice(0, n) + "*" + c.slice(n, 8); };
  const clipboard = () => { const got = {}; Object.defineProperty(navigator, "clipboard", { configurable: true, value: { writeText: async (t) => { got.text = t; } } }); return got; };
  const idOf = (el) => all.find((a) => a.startsWith((el || { textContent: "?" }).textContent.slice(0, 8)));
  const hover = (type, el) => el.dispatchEvent(new MouseEvent(type, { bubbles: true, relatedTarget: document.body }));
  const card = (id) => $('[data-change="' + id + '"]');
  const run = async (text) => { menuRow(text).click(); await wait(500); };
  const type = async (text) => {
    const i = $(".zk-search input"); i.focus();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(i, text);
    i.dispatchEvent(new Event("input", { bubbles: true })); await wait(150);
  };
  const leaveSearch = async () => { await type(""); key("Escape", $(".zk-search input")); $(".zk-search input").blur(); await wait(100); };
  const undo = async () => { key("z", window, { metaKey: true }); await wait(500); };
  const openPush = async () => { $('[aria-label="Push…"]').click(); await wait(100); };
  const pushButton = (text) => $$(".zs-push-btns button").find((b) => b.textContent === text);
  const pick = async (text) => { $$(".zs-push-to button, .zs-push-bk").find((b) => b.textContent === text).click(); await null; };
  // the places that name a change only while something is done with it
  const peek = async (name, id) => { await settled(); hover("mouseover", card(id)); await wait(800); is(name, marks($(".zk-peek .zs-cid")), want(id)); hover("mouseout", card(id)); await wait(50); };
  const cardMenu = async (name, id) => { await menuOn(card(id)); is(name, marks($(".zk-menu .zs-cid")), want(id)); key("Escape"); await wait(100); };
  const ghost = async (name, id) => {
    const c = card(id), r = c.getBoundingClientRect();
    c.dispatchEvent(new PointerEvent("pointerdown", { bubbles: true, button: 0, clientX: r.left + 20, clientY: r.top + 20 }));
    window.dispatchEvent(new PointerEvent("pointermove", { clientX: 700, clientY: 500 })); await wait(50);
    is(name, marks($(".zk-ghost .zs-cid")), want(id)); key("Escape"); await wait(100);
  };

  await step("data", () => {
    is("data: every change has its shortest unique prefix", D.changes.filter((c) => c.prefix !== pre(c.id)).map((c) => c.id), []);
    is("data: every commit too", D.changes.filter((c) => c.commitPrefix !== preCommit(c.commit)).map((c) => c.commit), []);
    is("data: one divergent change", D.changes.filter((c) => c.offset != null).map((c) => c.id + "/" + c.offset), [DIV + "/1"]);
  });
  await step("cards", () => {
    const cards = $$(".zk-plane [data-change]");
    is("cards: there are some", cards.length > 10, true);
    cards.forEach((c) => is("card " + c.dataset.change, marks($(".zs-cid", c)), want(c.dataset.change, c.dataset.change === D.wc ? 5 : 8)));
    const said = (name, id, text) => is("card label: " + name, card(id).getAttribute("aria-label"), text);
    said("/n", DIV, "exp: drop legacy ChangeNotifier wrappers, tnrkslqw/1, Ralph, 40 minutes ago, divergent");
    said("conflict", "xyzrmwpo", "feat(onboarding): animated page indicator, xyzrmwpo, Ralph, 5 hours ago, conflict");
    said("@", D.wc, "Working copy, no description, ovknl, Ralph, now, empty");
    said("merge", "kxwsnptm", "merge: bring iOS keyboard fix into develop, kxwsnptm, Bob, 30 minutes ago, empty, merge");
    is("card: a merge without files says empty", ($(".zs-card-meta-t.em", card("kxwsnptm")) || {}).textContent, "empty");
  });
  await step("stack", async () => {
    const s = $$(".zk-plane .is-stack").find((x) => x.textContent.includes("exp: ")) || $(".zk-plane .is-stack");
    const ends = $$(".zs-cid .zs-cid", s);
    is("stack: two ends", ends.length, 2);
    ends.forEach((x) => is("stack end " + idOf(x), marks(x), want(idOf(x), 5)));
    await settled(); hover("mouseover", s); await wait(700);
    const rows = $$(".zk-stackpop .zs-cid");
    is("stack list: rows", rows.length >= 2, true);
    rows.forEach((x) => is("stack list " + idOf(x), marks(x), want(idOf(x))));
    hover("mouseout", s);
  });
  await step("peek", () => peek("peek", DIV));
  // two commits of the sample share seven characters: that prefix is all eight
  for (const [id, full] of [[DIV, DIV + "/1"], ["plkmnvxo", "plkmnvxo"]]) await step("the pointer in the peek " + id, async () => {
    const got = clipboard(), name = "peek " + id + ": ";
    await settled(); hover("mouseover", card(id)); await wait(800);
    is(name + "the commit id", marks($$(".zk-peek .zs-cid")[1]), wantCommit(id));
    hover("mouseout", card(id)); await wait(60); hover("mouseover", $(".zk-peek")); await wait(700);
    is(name + "it stays when the pointer moves into it", !!$(".zk-peek"), true);
    const [cid, git] = $$(".zk-peek .zs-copyid");
    cid.click(); await wait(20); is(name + "a click on the change id copies it", [got.text, $(".zs-copyid-tip", cid).textContent], [full, "Copied"]);
    git.click(); await wait(20); is(name + "a click on the commit id copies it", [got.text, $(".zs-copyid-tip", git).textContent], [commitOf(id), "Copied"]);
    await wait(300); is(name + "the clicks select nothing, the peek stays", [!!$(".zk-ins"), !!$(".zk-peek")], [false, true]);
    hover("mouseout", $(".zk-peek")); await wait(500); is(name + "it closes behind the pointer", !!$(".zk-peek"), false);
    hover("mouseover", card(id)); await wait(800); hover("mouseout", card(id)); hover("mouseover", $(".zk-peek")); await wait(60);
    $(".zk-scroll").dispatchEvent(new Event("scroll")); await wait(700); is(name + "a scroll closes it for good", !!$(".zk-peek"), false);
    hover("mouseover", card(id)); hover("mouseout", card(id)); await wait(300);
  });
  await step("bookmarks, tags", async () => {
    for (const [i, kind] of [[0, "Bookmarks"], [1, "Tags"]]) {
      const b = $$(".zk-rail .zs-ib")[i];
      const rows = (what, list, name) => {
        is(kind + what + ": rows", list.length > 0, true);
        list.forEach((r) => { const x = $(".zs-cid", r), id = idOf(x); is(kind + what + " " + name(r), x && marks(x), id && want(id)); });
      };
      hover("mouseover", b); await wait(300);
      rows(" preview", $$(".zk-callout .zk-bl-row"), (r) => $(".zk-bl-name", r).textContent);
      b.click(); await wait(100);
      rows("", $$(".zk-panel .zk-rt-leaf"), (r) => r.title);
      if (kind === "Bookmarks") is("Bookmarks: ⌃↩ passes a folder", taken("Enter", $(".zk-panel .zk-rt-dir"), { ctrlKey: true }), false);
      b.click(); await wait(100);
    }
  });
  await step("search", async () => {
    await type("exp/riverpod"); is("search: a bookmark's change", marks($(".zs-gs-pop .zs-cid")), want(DIV));
    await type("drop legacy"); is("search: a change", marks($(".zs-gs-pop .zs-cid")), want(DIV));
    const passes = () => !taken("Enter", $(".zk-search input"), { ctrlKey: true });
    is("search: ⌃↩ passes the field", passes(), true);
    $('[aria-label="Search menu"]').click(); await wait(150); is("search: ⌃↩ passes the open menu, which stays", [passes(), !!$("#zs-gs-menu")], [true, true]);
    await type(commitOf(DIV).slice(0, 6)); is("search: by commit id, its unique prefix", $$(".zs-gs-pop .zs-cid").slice(0, 2).map(marks), [want(DIV), wantCommit(DIV)]);
    await leaveSearch();
  });
  await step("card menu", () => cardMenu("card menu", DIV));
  await step("drag ghost", () => ghost("drag ghost", DIV));
  await step("push", async () => {
    await openPush();
    const names = () => $$(".zs-push-name").map((n) => n.textContent), early = names();
    is("push: opens at 560 × 640", [$('.zs-win[aria-label="Push"]').offsetWidth, $('.zs-win[aria-label="Push"]').offsetHeight], [560, Math.min(640, innerHeight - 64)]);
    is("push: the early rows have no checkbox", [early.length > 5, $$(".zs-push-row .zs-check").length], [true, 0]);
    const ticks = () => { const c = $$(".zs-push-row.is-preview .zs-check"); return [c.length, c.some((b) => b.getAttribute("aria-checked") === "true"), c.every((b) => b.disabled)]; };
    const cmd = () => $(".zs-push-cmd").textContent;
    for (let i = 0; i < 40 && !ticks()[0]; i++) await wait(50);
    is("push: the bare dry run ticks the early rows, disabled", [ticks(), cmd()], [[early.length, true, true], "jj git push"]);
    await pick("All"); is("push: All's dry run is out, the Skeletons are back", [ticks()[0], $$(".zs-push-place.is-check .zs-skel").length, cmd()], [0, early.length, "jj git push --all"]);
    await pick("As jj git push"); is("push: back to the bare push, its ticks at once", [ticks(), cmd()], [[early.length, true, true], "jj git push"]);
    await wait(2000);
    is("push: the dry run's rows, in the same order, by name", [names(), $$(".zs-push-row .zs-check").length], [[...early].sort(), early.length]);
    const row = $$(".zs-push-row").find((r) => r.textContent.includes("exp/riverpod-3"));
    is("push: a new bookmark's change", marks($(".zs-push-move .zs-cid", row)), want(DIV));
    const ids = $$(".zs-push .zs-cid");
    is("push: rows", ids.length > 5, true);
    is("push: a window of its own, the key one", [!!$('.zk-winlayer .zs-win[aria-label="Push"]:not(.is-inactive)'), !!$(".zs-scrim"), $(".zk-win").dataset.window], [true, false, "inactive"]);
    // the list scrolls in a window of a fixed height
    is("push: no id is covered", ids.filter((x) => { x.scrollIntoView({ block: "nearest", behavior: "instant" }); const r = x.getBoundingClientRect(); return !x.contains(document.elementFromPoint((r.left + r.right) / 2, (r.top + r.bottom) / 2)); }).map((x) => x.textContent), []);
    ids.forEach((x) => is("push " + idOf(x), marks(x), want(idOf(x))));
    await pick("upstream"); is("push: another remote starts the preview again", [$$(".zs-push-row.is-preview").length, ticks()[0], cmd()], [early.length, 0, "jj git push --remote origin --remote upstream"]);
    pushButton("Cancel").click(); await wait(100);
    is("push: closed, the project window is key", [!!$(".zs-push"), $(".zk-win").dataset.window], [false, undefined]);
    await openPush(); key("w", window, { metaKey: true }); await wait(100);
    is("push: ⌘W closes it alone", [!!$(".zs-push"), !!$(".zk-winlayer .zs-win"), $(".zk-win").dataset.window], [false, false, undefined]);
  });
  await step("settings", async () => {
    key(",", window, { metaKey: true }); await wait(100);
    const win = $('.zk-winlayer .zs-win[aria-label$="Settings"]'), w = win.getBoundingClientRect();
    const box = (q) => $(q, win).getBoundingClientRect(), tabs = () => { const r = box(".zs-win-hd .zs-seg"); return r.height > 0 && r.top >= w.top && r.bottom <= w.bottom; };
    // at the bottom edge also under a page lower than the window
    const footer = () => { const r = box(".zk-set-ft"); return r.height > 0 && Math.abs(w.bottom - r.bottom) <= 1; };
    const shows = (page, q) => is("settings: " + page + " at 620 × 740, with the tabs and the footer", [!!$(q, win), win.offsetWidth, win.offsetHeight, tabs(), footer()], [true, 620, Math.min(740, innerHeight - 64), true, true]);
    const click = async (q, text = "") => { $$(q, win).find((b) => b.textContent.includes(text)).click(); await wait(100); };
    shows("General", ".zk-set-bd"); await click(".zk-set-scope .zs-link"); shows("the user's Config file", ".zs-cfg");
    // in the least window: the editor's six lines, the buttons, and where a refused Save and Show lead
    win.style.height = "420px";
    const page = $(".zs-cfg-scroll", win), ed = $(".zs-cfg-text>textarea", win), rows = "a = 1\n".repeat(60);
    const inside = (q, ...views) => { const r = box(q); return views.every((v) => { const b = v.getBoundingClientRect(); return r.height > 0 && r.top >= b.top - 1 && r.bottom <= b.bottom + 1; }); };
    const onTop = (b) => { const r = b.getBoundingClientRect(); return b.contains(document.elementFromPoint((r.left + r.right) / 2, (r.top + r.bottom) / 2)); };
    const type = async (text) => { Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, "value").set.call(ed, text); ed.dispatchEvent(new Event("input", { bubbles: true })); await wait(50); };
    const save = $$(".zs-cfg-ft .zs-btn", win).find((b) => b.textContent === "Save"), heading = () => $(".zs-cfg-err b", win).textContent;
    const marked = () => [$$(".zs-cfg-mirror mark", win).length, $$(".zs-cfg-gut .is-error", win).length, $$(".zs-cfg-err .zs-btn", win).length];
    for (const [where, draft] of [["first", "a = git\n" + rows], ["last", rows + "a = git"]]) {
      const says = (what, got, want) => is("settings: a refused Save at 620 × 420, the spot on the " + where + " line: " + what, got, want);
      page.scrollTop = 0; ed.scrollTop = where === "first" ? 1e4 : 0;
      await type(draft); await click(".zs-cfg-ft .zs-btn", "Save");
      says("jj's message shows whole", inside(".zs-cfg-err", page), true);
      says("the editor keeps six lines", ed.offsetHeight >= 6 * parseFloat(getComputedStyle(ed).lineHeight) + 16, true);
      for (const end of [1e4, 0]) { page.scrollTop = end; says("Revert and Save at scroll " + end, [box(".zs-cfg-ft").bottom <= box(".zk-set-ft").top + 1, $$(".zs-cfg-ft .zs-btn", win).map(onTop)], [true, [true, true]]); }
      await click(".zs-cfg-err .zs-btn", "Show"); says("Show leads to it", [inside(".zs-cfg-mirror mark", page, ed), document.activeElement === ed, ed.selectionStart], [true, true, draft.indexOf("git")]);
      // the page's keys also work on its buttons, and the mark is the refused text's, so the next edit takes it
      key("[", save, { metaKey: true }); await wait(100); says("⌘[ on Save asks before the edits go", $$(".zs-alert-title", win).map((t) => t.textContent), ["Discard your edits to config.toml?"]);
      await click(".zs-alert .zs-btn", "Cancel");
      const said = heading(); await type("# moves the spot\n" + draft); says("an edit takes the mark and Show, the message stays", [marked(), heading()], [[0, 0, 0], said]);
      page.scrollTop = 0; key("s", save, { metaKey: true }); await wait(100); says("⌘S on Save has jj refuse again", [marked(), heading() === said, inside(".zs-cfg-err", page)], [[1, 1, 1], false, true]);
      await click(".zs-cfg-ft .zs-btn", "Revert");
    }
    win.style.height = "740px"; await click(".zs-setpage-back");
    await click(".zs-win-hd .zs-seg-btn:not(.is-on)"); shows("Project", ".zs-rem");
    await click("button.zs-setrow", "Immutable commits"); shows("Immutable commits", ".zs-setpage"); await click(".zs-setpage-back");
    await click(".zk-set-scope .zs-link"); shows("the project's Config file", ".zs-cfg"); await click(".zs-setpage-back");
    await click(".zs-win-hd .zs-seg-btn", "General"); key("w", window, { metaKey: true }); await wait(100);
    is("settings: ⌘W closes it", !!$(".zk-winlayer .zs-win"), false);
  });
  await step("inspector", async () => {
    const got = clipboard();
    key("Enter", card(DIV)); await wait(300);
    const [cid, git] = $$(".zk-ins-ids .zs-copyid"), c = D.changes.find((x) => x.id === DIV);
    is("inspector: the ids", [cid, git].map((x) => marks($(".zs-cid", x))), [want(DIV), wantCommit(DIV)]);
    is("inspector: its tooltip", cid.title, "Click to copy\ntnrkslqw/1");
    cid.click(); await wait(20); is("inspector: what is copied", got.text, "tnrkslqw/1");
    git.click(); await wait(20); is("inspector: the commit id", got.text, c.commit);
    is("inspector: the parent", marks($(".zk-ins-parents .zs-cid")), want(c.parents[0]));
    key("Enter", $(".zk-ins-title"), { ctrlKey: true }); await wait(50);
    is("inspector: ⌃↩ on the title opens no form", $$(".zk-desc-ft").length, 0);
    // a child of the divergent change: its parent has /n
    await menuOn(card(DIV)); await run("New change on top");
    const id = $(".zs-card.is-wc").dataset.change; all = [...all, id].filter((x) => card(x) || x !== D.wc);
    is("inspector: a divergent parent", marks($(".zk-ins-parents .zs-cid")), want(DIV));
    is("inspector: the jump to it", $(".zk-ins-jump").title, "Select parent tnrkslqw/1");
    await menuOn(card(DIV)); await run("Describe");
    is("a command keeps the plain id", $(".zk-desc-ft code").textContent.startsWith("jj describe -r tnrkslqw -m"), true);
    key("Enter", $(".zk-desc input"), { ctrlKey: true }); await wait(50);
    is("the describe form: ⌃↩ saves nothing", $$(".zk-desc-ft").length, 1);
    key("Escape"); await wait(50); key("Escape"); await wait(100);
    key("Enter", card("kxwsnptm")); await wait(300);
    is("inspector: a merge without files is empty", $$(".zk-ins-flags > *").map((f) => f.textContent), ["Empty", "Merge"]);
    key("Escape"); await wait(100);
    key("Enter", card(DIV), { ctrlKey: true }); await wait(100);
    is("inspector: ⌃↩ on a card does not open it", !!$(".zk-ins"), false);
  });
  for (const view of ["Flat list", "Tree"]) await step("the inspector's files, " + view, async () => {
    const says = (what, got, want) => is("files, " + view + ": " + what, got, want);
    const rows = () => $$(".zk-ch-files .zs-file"), label = (r) => (($(".zs-file-name", r) || {}).firstChild || {}).textContent, row = (text) => rows().find((r) => label(r) === text);
    const press = async (k) => { taken(k, document.activeElement); await wait(50); }, click = async (el) => { el.click(); await wait(50); };
    const show = (title) => click($('.zk-ch-view [title="' + title + '"]')), box = (text) => $(".zs-check", row(text)).getAttribute("aria-checked"), open = (text) => row(text).getAttribute("aria-expanded");
    // what Tab reaches in the list, the marked rows, the row with the focus, the file whose diff shows
    const stops = () => $$(".zk-ch-files *").filter((x) => x.tabIndex >= 0), now = () => [stops().map(label), $$(".zk-ch-files .is-sel").map(label), label(document.activeElement), $(".zk-ins-diff .zs-diff-file .n").textContent];
    const at = (name, file = name) => [[name], [name], name, file];
    key("Enter", card("plkmnvxo")); await wait(300); await show(view);
    says("the shown file is the one Tab stop", now().slice(0, 2), [["swipe_controller.dart"], ["swipe_controller.dart"]]);
    says("VoiceOver hears which row is current", $$('.zk-ch-files [aria-current="true"]').map(label), ["swipe_controller.dart"]);
    const names = rows().map(label), last = names[names.length - 1], walk = [];
    stops()[0].focus(); await wait(50);
    for (const _ of names) await press("ArrowUp");
    says("↑ ends at the first row", now().slice(0, 3), at(names[0]).slice(0, 3));
    let file = now()[3];
    for (const name of names) { if (name.endsWith(".dart")) file = name; walk.push(JSON.stringify(now()) === JSON.stringify(at(name, file)) ? name : now()); await press("ArrowDown"); }
    says("↓ makes row after row current, a file shows its diff", walk, names);
    says("↓ ends at the last row", now(), at(last));
    const was = [box(last)]; for (let i = 0; i < 2; i++) { await press(" "); was.push(box(last)); }
    says("Space picks the file and unpicks it", [was, now()], [["false", "true", "false"], at(last)]);
    const check = $(".zs-check", row(last));
    says("a press on the box takes no focus", check.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, cancelable: true })), false);
    await click(check); says("a click on the box picks", [box(last), check.getAttribute("aria-label").endsWith(last)], ["true", true]); await click(check);
    if (view === "Tree") {
      const dir = names[names.length - 2];
      await press("ArrowUp"); says("a folder's row is current, the diff stays", now(), at(dir, last));
      await press(" "); says("Space picks the folder's files", [box(dir), box(last)], ["true", "true"]); await press(" ");
      await press("Enter"); says("↩ closes the folder", [open(dir), rows().length, now()], ["false", names.length - 1, at(dir, last)]);
      await press("Enter"); says("↩ opens it", [open(dir), rows().length], ["true", names.length]);
      // the file picked in the flat list lies in a folder that is closed in the tree
      await press("Enter"); await show("Flat list"); await click(row(last)); await show("Tree");
      says("the closed folder of the shown file is the Tab stop", now().slice(0, 2), at(dir).slice(0, 2));
      await click(row(dir)); says("a click on a folder makes it current and opens it", [now().slice(0, 2), open(dir)], [at(dir).slice(0, 2), "true"]);
      await click(row(last)); says("a click on a file makes it current", now().slice(0, 2), at(last).slice(0, 2));
      for (const name of [dir, last]) {
        await menuOn(row(name)); says("a right-click on " + name + " makes it current", [$$(".zk-menu").length, now().slice(0, 2)], [1, at(name).slice(0, 2)]);
        document.body.dispatchEvent(new PointerEvent("pointerdown", { bubbles: true })); await wait(50);
      }
      // two folders lie above this file, only the deeper one is closed
      await click(row("platform")); await show("Flat list"); await click(row("haptics.dart")); await show("Tree");
      says("of two folders above the shown file the deeper one is the Tab stop", now().slice(0, 2), at("platform").slice(0, 2));
      await click(row("platform")); await show("Flat list");
    }
    key("Escape"); await wait(100); key("Enter", card("vruxwmqv")); await wait(300);
    rows()[0].focus(); await wait(50); const before = now(); await press(" ");
    says("Space on a row without a box does nothing", [$$(".zk-ch-files .zs-check").length, now()], [0, before]);
    key("Escape"); await wait(100);
  });
  await step("Projects", async () => {
    key("o", window, { metaKey: true, shiftKey: true }); await wait(150);
    const win = () => $('.zk-winlayer .zs-win[aria-label="Projects"]'), menu = () => $(".zk-menu .zs-menu"), project = $(".zk-tree .zs-proj.is-open"), group = $(".zk-tree .zs-proj.is-group");
    for (const [what, row] of [["a project", project], ["a group", group]]) for (const [on, el] of [["", row], ["'s •••", $(".zs-proj-more", row)]]) for (const [k, more] of [["ContextMenu"], ["F10", { shiftKey: true }]]) {
      const says = (s, got, want) => is("projects: " + k + " on " + what + on + ": " + s, got, want);
      el.focus(); taken(k, el, more); await wait(150);
      const r = row.getBoundingClientRect(), m = menu() && $(".zk-menu").getBoundingClientRect();
      says("the menu opens below the row, at its left edge", m && [m.left, m.top].map(Math.round), [r.left, Math.min(r.bottom + 4, innerHeight - 220)].map(Math.round));
      if (m) key("Escape", menu()); await wait(150);
      says("Esc closes it and gives the focus back", [!!menu(), document.activeElement === el], [false, true]);
      taken(k, el, { ...more, repeat: true }); await wait(100); says("still held, it opens none", !!menu(), false);
    }
    project.focus(); taken("ContextMenu", project); await wait(150); menuRow("Reveal in Finder").click(); await wait(400);
    is("projects: a picked row of the menu gives the focus back", [!!menu(), document.activeElement === project], [false, true]);
    project.focus(); taken("Enter", project, { ctrlKey: true }); await wait(100); is("projects: ⌃↩ opens none", !!win(), true);
    taken("Enter", project); await wait(150); is("projects: ↩ opens the project", !!win(), false);
  });
  await step("after an operation", async () => {
    // a new id that shares seven characters with the release's: both need all eight
    const a = "kmnopqrstuvwxyz", next = [..."vruxwmqw"].map((c) => (a.indexOf(c) + 0.5) / a.length), random = Math.random;
    Math.random = () => (next.length ? next.shift() : random());
    await menuOn(card("plkmnvxo")); await run("New change on top"); Math.random = random;
    const id = $(".zs-card.is-wc").dataset.change; is("the new id", id, "vruxwmqw");
    all = [...D.changes.map((c) => c.id), id].filter((x) => x !== D.wc);
    is("a prefix grows with a new id", marks($(".zs-cid", card("vruxwmqv"))), "*vruxwmqv*");
    is("the new change's own", marks($(".zs-cid", card(id))), "*vruxwmqw*");
  });
  await step("a twin of a tag", async () => {
    const b = $$(".zk-rail .zs-ib")[0]; b.click(); await wait(100);
    is("the warning names the tag's change", $(".zk-panel .zk-rt-warn").title.endsWith("on the tag’s commit, vruxwmqv."), true);
    b.click(); await wait(100);
  });
  await step("toast", async () => {
    await menuOn(card(DIV)); await run("Abandon");
    is("toast: a change that is gone keeps its name", marks($(".zk-toast .zs-cid")), want(DIV));
  });
  // the same places with a change whose prefix is not ChangeId's default
  await step("a prefix that is not 2", async () => {
    key("Escape"); await wait(50); await undo();
    all = [...new Set($$("[data-change]").map((c) => c.dataset.change).filter((id) => !id.startsWith("s:")).concat(D.changes.map((c) => c.id)))].filter((x) => x !== D.wc);
    // such changes sit in stacks: picking one in the search unfolds its stack
    let other;
    await type("uwqmpnrk"); key("Enter", $(".zk-search input")); await wait(900);
    for (const c of D.changes.filter((x) => pre(x.id) !== 2 && x.subject && card(x.id))) {
      await menuOn(card(c.id)); const can = !!menuRow("Abandon"); key("Escape"); await wait(60);
      if (can) { other = c; break; }
    }
    is("there is such a change", !!other && pre(other.id) !== 2, true);
    const id = other.id, w = want(id);
    await peek("other: peek", id);
    await type(other.subject.slice(0, 24)); is("other: search", $$(".zs-gs-pop .zs-cid").some((x) => marks(x) === w), true);
    await leaveSearch();
    await cardMenu("other: card menu", id);
    await ghost("other: drag ghost", id);
    await menuOn(card(id)); await run("Abandon"); is("other: toast", marks($$(".zk-toast .zs-cid").pop()), w);
    await undo();
  });
  await step("a copied id finds its change", async () => {
    await type(DIV + "/1"); is("search: an id with /n", marks($(".zs-gs-pop .zs-cid")), want(DIV));
    await leaveSearch();
  });
  await step("a push to its end", async () => {
    await openPush();
    const win = $(".zk-win"), down = async (el) => { el.dispatchEvent(new MouseEvent("mousedown", { bubbles: true })); await wait(50); };
    await down(win);
    is("push: the graph stays usable beside it", [win.dataset.window, !!$(".zs-push"), !!$('.zs-win[aria-label="Push"].is-inactive')], [undefined, true, true]);
    await down($(".zs-push")); is("push: a click makes it key again", win.dataset.window, "inactive");
    // All sends every row but the deleted ones
    const n = $$(".zs-push-row").filter((r) => !r.textContent.includes("delete on ")).length;
    await pick("All"); pushButton("Push").click(); await wait(1600);
    is("push: closed when done, the project window is key", [!!$(".zs-push"), win.dataset.window], [false, undefined]);
    is("push: the toast counts what the mode sent before its dry run answered", $$(".zk-toast").some((t) => t.textContent.includes("Pushed " + n + " bookmarks to origin")), true);
  });
  // the sample's clock is 14:00: 20 hours ago is yesterday, and the app counts everything before today in days
  for (const id of ["rsyntlvq", "sxmtvqno", "tqwmlnxz"]) await step("date " + id, async () => {
    await type(id); key("Enter", $(".zk-search input")); await wait(900);
    is("date: " + id, $(".zs-card-meta-t:not(.au)", card(id)).textContent, "1d"); await leaveSearch();
  });
};

const dropMenu = async () => {
  // A mouse as the browser reports it: each call moves it to the point, then presses or lets go. The events go to the
  // element under the point; entering another element sends out and over, and letting go clicks what both ends share.
  let under = null, pressed = null;
  const mouse = async (what, x, y) => {
    const el = document.elementFromPoint(x, y) || document.documentElement, was = under && under.isConnected ? under : null;
    const send = (E, type, to, button, relatedTarget) => to.dispatchEvent(new E(type, { bubbles: true, cancelable: true, composed: true, view: window, clientX: x, clientY: y, button, buttons: pressed ? 1 : 0, relatedTarget, pointerId: 1, pointerType: "mouse", isPrimary: true }));
    for (const [E, kind, none] of [[PointerEvent, "pointer", -1], [MouseEvent, "mouse", 0]]) {
      if (el !== was) { if (was) send(E, kind + "out", was, none, el); send(E, kind + "over", el, none, was); }
      send(E, kind + "move", el, none);
    }
    under = el;
    if (what !== "move") {
      const from = pressed;
      pressed = what === "down" ? el : null;
      send(PointerEvent, "pointer" + what, el, 0); send(MouseEvent, "mouse" + what, el, 0);
      if (from && from.isConnected) { let both = from; while (!both.contains(el)) both = both.parentElement; send(PointerEvent, "click", both, 0); }
    }
    await wait(10);
  };
  const check = (name, f) => step(name, f, () => pressed && mouse("up", 5, 5));
  const card = (id) => $('.zk-plane [data-change="' + id + '"]');
  const shown = () => $$(".zk-plane [data-change]");
  const wc = () => $(".zs-card.is-wc").dataset.change;
  const mid = (el) => { const r = el.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; };
  const toast = () => { const t = $$(".zk-toast .zs-toast").pop(); return t ? t.textContent : ""; };
  const toastSays = (name, said) => is(name, toast().includes(said) ? said : toast(), said);
  const undo = async () => { key("z", window, { metaKey: true }); await wait(500); $$('.zk-toast [aria-label="Dismiss"], .zk-toast [aria-label="Close"]').forEach((b) => b.click()); await wait(100); };
  const open = async (el, y = 420) => { const sc = $(".zk-scroll"), r = el.getBoundingClientRect(); sc.scrollTop += r.top - y; sc.scrollLeft += r.left - 620; await settled(); };
  // press el and rest on the target, y from the top, until its menu shows; gives the point there
  const rest = async (el, to, y) => {
    await open(card(to), y);
    let a = mid(el);
    // a card that scrolled out of the window cannot take the mouse: press it where it is, then scroll
    if (a[0] < 80 || a[0] > innerWidth - 10 || a[1] < 70 || a[1] > innerHeight - 10) { await open(el); a = mid(el); }
    await mouse("down", ...a); await mouse("move", a[0] + 8, a[1] + 8);
    await open(card(to), y);
    const b = mid(card(to));
    for (const left of [45, 30, 15, 0]) await mouse("move", b[0] - left, b[1]);
    await wait(800);
    return b;
  };
  // then go onto the row and let go there, or back on the card; gives the rows that were on
  const drop = async (el, to, label, back = false) => {
    const b = await rest(el, to);
    const row = $$(".zs-drop .zs-drop-item").find((x) => $(".zs-drop-l", x).textContent === label);
    if (!row) throw new Error("no row " + label + " in " + $$(".zs-drop-l").map((x) => x.textContent).join(", "));
    const r = mid(row); await mouse("move", ...r);
    if (!$(".zs-drop")) throw new Error("the menu closed on the way");
    await mouse("move", r[0] + 3, r[1]); await wait(60);
    const on = $$(".zs-drop .is-on .zs-drop-l").map((x) => x.textContent), cmd = $(".zs-drop-cmd").textContent;
    if (back) { await mouse("move", ...b); await wait(60); await mouse("up", ...b); } else await mouse("up", r[0] + 3, r[1]);
    await wait(700);
    return { on, cmd };
  };
  // the card a duplicate makes, found by its subject
  const copy = async (from, to, text) => {
    const before = shown().map((c) => c.dataset.change), { on } = await drop(card(from), to, "Duplicate here");
    return { on, made: shown().find((c) => !before.includes(c.dataset.change) && c.textContent.includes(text)) };
  };
  const inspect = async (id) => { key("Enter", card(id)); await wait(400); };
  const parents = () => $$(".zk-ins-parents .zs-cid").map((x) => x.textContent);
  const done = async (ops = 1) => { if ($(".zk-ins")) { $('.zk-ins [aria-label="Close"]').click(); await wait(300); } while (ops--) await undo(); };
  const pushOpens = async () => { $('[aria-label="Push…"]').click(); await wait(200); const n = $$(".zs-push-row").length; key("w", window, { metaKey: true }); await wait(200); return n > 5; };
  const mergeFlag = (id) => [!!$('.zs-card-flag[title="merge"]', card(id)), card(id).getAttribute("aria-label").includes(", merge")];
  const form = () => !!$(".zk-ins textarea, .zk-ins input");
  const dragFile = async (to, label, file = "haptics.dart") => { await open(card("plkmnvxo")); await inspect("plkmnvxo"); await wait(500); return drop($$(".zk-ins .zs-file").find((f) => f.title.includes(file)), to, label); };
  const run = async (id, text) => { await menuOn(card(id)); menuRow(text).click(); await wait(500); };
  const inspected = () => shown().map((c) => c.dataset.change).find((id) => $(".zk-ins") && $(".zk-ins .zs-cid").textContent.startsWith(id));
  const fileCount = () => ($(".zk-ins .zk-ch-meta") || {}).textContent;
  // the bookmarks the inspector shows, each with what it says of the remote
  const bookmarks = async (id) => { if (!card(id)) return "no card of its own"; await inspect(id); return $$(".zk-ins-bms .zs-bm").map((b) => b.title.split(" · ")[0]); };
  // a slow hand: steps of 2 px until `there` says so
  const slowly = async ([x, y], dx, dy, there) => { for (let i = 0; i < 300 && !there(x, y); i++) await mouse("move", x += dx, y += dy); return [x, y]; };
  const rowAt = (x, y) => { const row = (document.elementFromPoint(x, y) || document.body).closest(".zs-drop-item"); return row && $(".zs-drop-l", row).textContent; };

  await check("merge", async () => {
    const at = wc(), { on, cmd } = await drop(card(at), "srkvzmop", "New merge change");
    is("merge: the row under the pointer is on", on, ["New merge change"]);
    is("merge: its command", cmd, "jj new srkvzmop " + at);
    toastSays("merge: the toast", "Merged ovknl");
    is("merge: a closed inspector stays closed", !!$(".zk-ins"), false);
    const made = wc(); is("merge: @ is the new change", made !== at, true);
    is("merge: the empty @ it names stays", !!card(at), true);
    await inspect(made); is("merge: its parents", parents(), ["srkvzmop", "ovknlmro"]);
    is("merge: Push opens", await pushOpens(), true); await done();
  });
  await check("merge of two others", async () => {
    const at = wc();
    await inspect(at); await drop(card("mrplxqwv"), "srkvzmop", "New merge change");
    is("merge of two others: the empty @ goes, as after jj new", !!card(at), false);
    is("merge of two others: the inspector goes to the new change", parents(), ["srkvzmop", "mrplxqwv"]); await done();
  });
  await check("duplicate", async () => {
    const { on, made } = await copy("tnrkslqw", "srkvzmop", "drop legacy");
    is("duplicate: the row under the pointer is on", on, ["Duplicate here"]);
    toastSays("duplicate: the toast", "Duplicated tnrkslqw/1 onto srkvzmop");
    is("duplicate: a copy without /n", made && [$(".zs-cid", made).textContent === made.dataset.change, !!$(".zs-card-bm, .zs-bm", made)], [true, false]);
    is("duplicate: a commit of now", made && made.textContent.includes("now"), true);
    is("duplicate: the source keeps its /n", $(".zs-cid", card("tnrkslqw")).textContent, "tnrkslqw/1"); await done();
  });
  await check("duplicate of a tagged, immutable change", async () => {
    const { made } = await copy("vruxwmqv", "mrplxqwv", "Release v1.0.0");
    is("duplicate of a tagged change: the copy is mutable", made && made.classList.contains("is-immutable"), false);
    const b = $$(".zk-rail .zs-ib")[1]; b.click(); await wait(200);
    is("duplicate of a tagged change: each tag stays at one change", $$(".zk-panel .zk-rt-leaf").map((r) => r.title).filter((t, i, l) => l.indexOf(t) !== i), []);
    b.click(); await wait(100); await done();
  });
  await check("duplicate of a merge", async () => {
    const { made } = await copy("kxwsnptm", "mrplxqwv", "bring iOS");
    is("duplicate of a merge: one parent, so no merge flag", made && !!$('.zs-card-flag[title="merge"]', made), false); await done();
  });
  for (const [label, said] of [["Move here", "Moved tnrkslqw/1 onto srkvzmop"], ["Insert after", "Inserted tnrkslqw/1 after srkvzmop"], ["Insert before", "Inserted tnrkslqw/1 before srkvzmop"], ["Squash into this change", "Squashed tnrkslqw/1 into srkvzmop"]])
    await check(label, async () => {
      is(label + ": the row under the pointer is on", (await drop(card("tnrkslqw"), "srkvzmop", label)).on, [label]);
      toastSays(label + ": the toast", said);
      is(label + ": Push opens", await pushOpens(), true); await done();
    });
  await check("only this change", async () => {
    await drop(card("plkmnvxo"), "srkvzmop", "Move only this change");
    await inspect("ovknlmro"); is("only: its child keeps the old parent", parents(), ["xyzrmwpo"]); await done();
  });
  await check("back on the card", async () => {
    await drop(card("tnrkslqw"), "srkvzmop", "Insert after", true);
    toastSays("back on the card: the highlighted row runs", "Inserted tnrkslqw/1 after srkvzmop"); await done();
  });
  await check("a merge moved", async () => {
    await drop(card("kxwsnptm"), "mrplxqwv", "Insert after");
    is("a merge moved: one parent, so no merge flag", mergeFlag("kxwsnptm"), [false, false]); await done();
    is("a merge moved: undone", mergeFlag("kxwsnptm"), [true, true]);
  });
  await check("before a merge", async () => {
    await drop(card("tnrkslqw"), "kxwsnptm", "Insert before");
    is("before a merge: the moved change has both parents, the merge has one", [mergeFlag("tnrkslqw"), mergeFlag("kxwsnptm")], [[true, true], [false, false]]); await done();
  });
  await check("after, across a gap", async () => {
    await drop(card("tnrkslqw"), "kxwsnptm", "Insert after");
    await inspect("srkvzmop"); is("after, across a gap: the child goes on top of it", parents(), ["tnrkslqw/1", "potwkszn"]); await done();
  });
  await check("a file after, across a gap", async () => {
    await dragFile("kxwsnptm", "Into a new change after");
    await inspect("srkvzmop"); is("a file after, across a gap: the child goes on top of it", [parents().length, parents().includes("kxwsnptm"), parents()[1]], [2, false, "potwkszn"]); await done();
  });
  await check("what a copy keeps", async () => {
    const label = async (from, text) => (await copy(from, "srkvzmop", text)).made.getAttribute("aria-label");
    const said = await label("xyzrmwpo", "animated page");
    is("a copy keeps conflict and files", [said.includes("conflict"), said.includes("empty")], [true, false]); await done();
    is("a copy keeps the author", (await label("vruxwmqv", "Release v1.0.0")).includes(", Alice, now"), true); await done();
    await inspect((await copy("plkmnvxo", "srkvzmop", "swipe gestures")).made.dataset.change);
    is("a copy keeps the description and every file", [$(".zk-ins-top").textContent.includes("light haptic"), $(".zk-ch-meta").textContent], [true, "4"]); await done();
  });
  await check("merge while describing", async () => {
    await menuOn(card(wc())); menuRow("Describe").click(); await wait(400);
    is("merge while describing: the form is open", form(), true);
    await drop(card("mrplxqwv"), "srkvzmop", "New merge change");
    is("merge while describing: the merge opens without the form", [parents().length, form()], [2, false]); await done();
  });
  for (const label of ["Into a new change after", "Into a new change before"])
    await check(label, async () => {
      is(label + ": the row under the pointer is on", (await dragFile("srkvzmop", label)).on, [label]);
      toastSays(label + ": the toast", "into a new change " + label.split(" ").pop() + " srkvzmop"); await done();
    });
  // a card low in the window has its menu above, and the first row is the nearest there too
  for (const [to, y, place] of [["srkvzmop", 420, "below"], ["lpmxnvqr", 850, "above"]])
    await check("slowly to the menu " + place, async () => {
      const b = await rest(card("tnrkslqw"), to, y);
      is("slowly to the menu " + place + ": it is there", $(".zk-dropwrap").className, "zk-dropwrap is-" + place);
      const end = await slowly(b, 0, place === "below" ? 2 : -2, (x, y) => !$(".zs-drop") || rowAt(x, y));
      is("slowly to the menu " + place + ": it is open at its first row", rowAt(...end), "Move here");
      await mouse("up", ...end); await wait(700); await done();
    });
  await check("let go before the menu", async () => {
    await rest(card("tnrkslqw"), "srkvzmop");
    const m = $(".zk-dropwrap").getBoundingClientRect(), p = [m.left + m.width / 2, m.top - 4];
    await mouse("move", ...p); await mouse("up", ...p); await wait(700);
    toastSays("let go before the menu: the highlighted row runs, as on the card", "Moved tnrkslqw/1 onto srkvzmop"); await done();
  });
  for (const from of ["card", "gap"])
    await check("off to the side, from the " + from, async () => {
      let p = await rest(card("tnrkslqw"), "srkvzmop");
      const m = $(".zk-dropwrap").getBoundingClientRect(), out = (from === "card" ? card("srkvzmop").getBoundingClientRect() : m).right + 20;
      is("off to the side, from the " + from + ": the menu was open", !!$(".zs-drop"), true);
      if (from === "gap") { p = [p[0], m.top - 4]; await mouse("move", ...p); }
      p = await slowly(p, 2, 0, (x) => x > out);
      is("off to the side, from the " + from + ": it closes", !!$(".zs-drop"), false);
      await mouse("up", ...p); await wait(300);
      is("off to the side, from the " + from + ": nothing runs", toast(), "");
    });
  await check("a squash and its bookmarks", async () => {
    await drop(card("tnrkslqw"), "srkvzmop", "Squash into this change");
    is("squash: the parent gets the bookmark", await bookmarks("kzrmqvnt"), ["exp/riverpod-3 — local only"]); await done();
    await drop(card("vtxnbqrs"), "mrplxqwv", "Squash into this change");
    is("squash elsewhere: a pushed bookmark is now behind", await bookmarks("lpmxnvqr"), ["v1 — local only", "fix/ZAN-398_ios-keyboard-safe-area — behind origin"]); await done();
    await run("vtxnbqrs", "Squash into parent");
    is("squash into the parent: a pushed bookmark has diverged", await bookmarks("lpmxnvqr"), ["v1 — local only", "fix/ZAN-398_ios-keyboard-safe-area — diverged from origin"]); await done();
    await drop(card("plkmnvxo"), wc(), "Squash into this change");
    is("squash elsewhere: a bookmark one ahead is now in sync", await bookmarks("xyzrmwpo"), ["feature/ZAN-412_onboarding-swipe-gestures — in sync with origin", "review/ZAN-412-v2 — local only"]); await done();
    await run("plkmnvxo", "Squash into parent");
    is("squash into the parent: a bookmark one ahead has diverged", await bookmarks("xyzrmwpo"), ["feature/ZAN-412_onboarding-swipe-gestures — diverged from origin", "review/ZAN-412-v2 — local only"]); await done();
    await drop(card("kxwsnptm"), "srkvzmop", "Squash into this change");
    is("squash of a merge: the first parent gets the bookmark, one less ahead", [await bookmarks("jqntwrpx"), ($(".zk-ins-bms .zs-bm-state") || {}).textContent], [["develop — ahead of origin"], "↑1"]); await done();
    await drop(card("srkvzmop"), "mrplxqwv", "Squash into this change");
    is("squash, the parent behind a gap: it gets the bookmark", (await bookmarks("kxwsnptm")).includes("release/1.1.0-rc1 — local only"), true); await done();
  });
  await check("a squash and its description", async () => {
    const at = wc();
    await drop(card("plkmnvxo"), at, "Squash into this change"); await inspect(at);
    is("squash: the only description stays", [$(".zk-ins-subj").textContent, $(".zk-ins-top").textContent.includes("light haptic")], ["feat(onboarding): swipe gestures + haptic feedback", true]);
    is("squash: the files arrive", fileCount(), "4"); await done();
    await drop(card("tnrkslqw"), "srkvzmop", "Squash into this change"); await inspect("srkvzmop");
    is("squash: of two descriptions the target's stays", $(".zk-ins-subj").textContent, "release: bump to 1.1.0-rc1"); await done();
  });
  await check("a squash of @", async () => {
    const at = wc();
    await dragFile(at, "Move into this change"); await inspect("tnrkslqw"); await drop($(".zk-ins-bms .zs-bm"), at, "Move riverpod-3 here");
    await run(at, "Describe"); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call($(".zk-desc-fields input"), "wip");
    $(".zk-desc-fields input").dispatchEvent(new Event("input", { bubbles: true })); await wait(50);
    $$(".zk-desc-ft button").find((b) => b.textContent === "Save").click(); await wait(300);
    is("squash of @: it has a file and a description first", card(at).getAttribute("aria-label"), "Working copy, wip, ovknl, Ralph, now");
    await run(at, "Describe"); const open = form(); await run(at, "Squash into parent");
    is("squash of @: the inspector follows, its describe form closes", [open, form(), inspected() === wc()], [true, false, true]);
    is("squash of @: a new, empty one takes its place", [wc() !== at, !!card(at), card(wc()).getAttribute("aria-label").replace(wc().slice(0, 5), "id")], [true, false, "Working copy, no description, id, Ralph, now, empty"]);
    await inspect(wc()); is("squash of @: on the same parent", parents(), ["plkmnvxo"]);
    is("squash of @: the parent gets the bookmark", (await bookmarks("plkmnvxo")).includes("exp/riverpod-3 — local only"), true); await done(4);
  });
  // the merge's child is behind a gap and gets both parents for the one: a gap more
  for (const [id, want, flags, more] of [["plkmnvxo", ["xyzrmwpo"], "empty", 0], ["kxwsnptm", ["jqntwrpx", "vtxnbqrs"], "empty, merge", 1], ["srkvzmop", ["kxwsnptm", "potwkszn"], "empty", 0]])
    await check("abandon @ " + id, async () => {
      const gaps = () => parseInt($(".zk-gaps-btn").textContent, 10);
      await run(id, "Edit"); is("abandon @ " + id + ": it is @ first", wc(), id);
      const before = gaps(); await run(id, "Abandon"); const made = wc();
      is("abandon @ " + id + ": a new, empty one takes its place", [made !== id, !!card(id), card(made).getAttribute("aria-label").replace(made.slice(0, 5), "id")], [true, false, "Working copy, no description, id, Ralph, now, " + flags]);
      is("abandon @ " + id + ": a parent behind a gap stays behind it", gaps() - before, more);
      await inspect(made); is("abandon @ " + id + ": on all its parents", parents(), want); await done(2);
    });
  await check("the composer on @", async () => {
    await run("plkmnvxo", "Edit"); await inspect("plkmnvxo");
    const reads = () => { const b = $(".zk-comp-ft .zs-btn--primary"); return [$(".zk-comp .is-sel .zk-comp-l").textContent, b.textContent, b.disabled]; };
    $('.zk-ins [aria-label="Unpick all"]').click(); await wait(100);
    is("the composer on @: nothing picked commits everything", reads(), ["Everything", "Commit all", false]);
    $(".zs-diff-gut .zs-check").click(); await wait(100);
    is("the composer on @: a pick commits only itself", reads(), ["Picked", "Commit", false]); await done();
  });
  await check("every file moved", async () => {
    await inspect("tnrkslqw"); $('.zk-ins [aria-label="Pick all"]').click(); await wait(100);
    await drop($(".zk-ins .zs-file"), "mrplxqwv", "Move into this change");
    toastSays("every file moved: the toast names the move", "Moved 2 files into mrplxqwv");
    is("every file moved: the inspector shows the target with the files", [inspected(), fileCount()], ["mrplxqwv", "4"]);
    is("every file moved: the empty source goes, its parent gets the bookmark", [!!card("tnrkslqw"), await bookmarks("kzrmqvnt")], [false, ["exp/riverpod-3 — local only"]]); await done();
  });
  await check("the card menu's insert after, across a gap", async () => {
    await run("kxwsnptm", "Insert after"); const made = wc();
    await inspect("srkvzmop"); is("insert after, across a gap: the child goes on top of it", parents(), [made, "potwkszn"]); await done();
  });
  await check("the card menu's insert after, a direct child", async () => {
    await run("xyzrmwpo", "Insert after"); const made = wc();
    await inspect("plkmnvxo"); is("insert after: the direct child goes on top of it", parents(), [made]); await done();
  });
  await check("a split, across a gap", async () => {
    await dragFile("kxwsnptm", "Move into this change", "swipe_controller.dart");
    const before = shown().map((c) => c.dataset.change);
    await inspect("kxwsnptm"); $(".zs-diff-gut .zs-check").click(); await wait(100);
    $$(".zk-comp-ft button").find((b) => b.textContent === "Split").click(); await wait(500);
    const id = shown().map((c) => c.dataset.change).find((c) => !before.includes(c));
    await inspect(id); is("a split: the rest is on top of it", parents(), ["kxwsnptm"]);
    await inspect("srkvzmop"); is("a split, across a gap: the child goes on top of the rest", parents(), [id, "potwkszn"]); await done(2);
  });
  await check("an empty @ with a bookmark", async () => {
    const at = wc();
    await inspect("tnrkslqw"); await drop($(".zk-ins-bms .zs-bm"), at, "Move riverpod-3 here");
    await run("mrplxqwv", "New change on top");
    is("an empty @ with a bookmark stays when @ moves on", [wc() !== at, await bookmarks(at)], [true, ["exp/riverpod-3 — local only"]]); await done(2);
  });
};

const noPrefixes = async () => {
  is("the data brings no prefix", window.ZK_DATA.changes.some((c) => c.prefix != null), false);
  const all = window.ZK_DATA.changes, cards = $$("[data-change]").filter((c) => !c.dataset.change.startsWith("s:"));
  is("cards", cards.length > 3, true);
  const pre = (ids, id) => { let n = 1; while (ids.some((x) => x !== id && x.startsWith(id.slice(0, n)))) n++; return id.slice(0, n); };
  for (const c of cards.slice(0, 5)) await step(c.dataset.change, async () => {
    const id = c.dataset.change, own = pre(all.map((x) => x.id), id);
    is("card " + id, $(".zs-cid b", c).textContent, own);
    key("Enter", c); await wait(300);
    is("inspector " + id, $$(".zk-ins-ids .zs-copyid").map((x) => $("b", x).textContent), [own, pre(all.map((x) => x.commit), all.find((x) => x.id === id).commit)]);
  });
};

const run = async () => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const read = async (path) => { const r = await fetch(path, { cache: "no-store" }); if (!r.ok) throw new Error(path + ": " + r.status + " — is this the design-system-preview page?"); return r.text(); };
  // the server sends no cache headers: a query of this run's own makes the browser take each file from disk
  const now = "?" + Date.now(), first = "<script>(" + helpers + ")()</" + "script>";
  const css = "<style>" + (await read("/styles.css")).replace(/@import "([^"]+)"/g, '@import "/$1' + now + '"') + "</style>";
  const page = (await read("/ui_kits/desktop/index.html")).replace("<head>", () => '<head><base href="/ui_kits/desktop/">' + first)
    .replace('<link rel="stylesheet" href="../../styles.css"/>', () => css).replace(/ (src|href)="((?!https:)[^"]+\.(?:css|jsx?))"/g, ' $1="$2' + now + '"');
  const blank = '<!doctype html><meta charset="utf-8">' + first + css + '<div id="root"></div>' + page.match(/<script src="https:\/\/unpkg\.com\/react[^>]*><\/script>/g).join("") + '<script src="/_ds_bundle.js' + now + '"></' + "script>";
  const bare = page.replace(/<script src="data\.js[^>]*><\/script>/, (data) => data + "<script>ZK_DATA.changes.forEach((c) => { delete c.prefix; delete c.commitPrefix; });</" + "script>");
  const lines = [];
  let passed = 0;
  for (const [name, html, ready, group] of [["components", blank, "#root", components], ["kit", page, ".zk-plane [data-change]", kit], ["drop menu", page, ".zk-plane [data-change]", dropMenu], ["kit without prefixes", bare, ".zk-plane [data-change]", noPrefixes]]) {
    const frame = document.createElement("iframe");
    // the real pointer stays out of the checked page
    frame.style.cssText = "position:fixed;left:0;top:0;width:1600px;height:1000px;border:0;z-index:9;pointer-events:none";
    frame.srcdoc = html;
    document.body.append(frame);
    const w = frame.contentWindow, drawn = () => w.document.readyState === "complete" && w.document.querySelector(ready);
    for (let i = 0; i < 200 && !drawn(); i++) await wait(100);
    if (drawn()) {
      await wait(1000);
      try { await w.eval("(" + group + ")")(); } catch (e) { lines.push("FAIL " + name + " › stopped: " + e.message); }
    } else lines.push("FAIL " + name + " › the page did not draw within 20 s");
    const { ok, bad } = w.checks || { ok: 0, bad: [] };
    passed += ok; lines.push(...bad.map((b) => "FAIL " + name + " › " + b.replace(/\s*\n\s*/g, " ")));
    frame.remove();
  }
  return [...lines, "render checks: " + passed + " passed, " + lines.length + " failed"].join("\n");
};

if (!window.DS_RENDERING) {
  window.DS_RENDERING = true;
  const report = run().catch((e) => "FAIL " + e.message + "\nrender checks: 0 passed, 1 failed").finally(() => { window.DS_RENDERING = false; });
  window.DS_RENDER = () => Promise.race([report, new Promise((r) => setTimeout(r, 38000, "render checks: still running. Run `await DS_RENDER()` for the rest."))]);
}
return window.DS_RENDER();
})()
