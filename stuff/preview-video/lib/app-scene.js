// The app scene of the Zanshin preview film: a repository's life.
//
// Two parts, one camera:
// - The flight (until T.landed): the graph lies on a plane, seen from low above. It starts with one change in
//   front; lines draw into the distance and new changes land at their ends while the camera flies over them.
//   Every change stands where the app shows it once all of them are there, so the flight ends in the app.
// - The app (from T.landed): the window appears around the graph. Reading a change, moving a stack, the
//   conflict, the fix, the release.
//
// The cards, the window and the inspectors are the design system's UI kit, captured as fixed states
// (kit/states.js). Everything on screen is drawn in render(t) from the film's time alone.
//
// To retime the scene, change the tables at the top (T, FLIGHT, STEPS, POSE, CURSOR). Times are film seconds;
// bar(n) is the start of the music's bar n (lib/film.js).
window.AppScene = (() => {
  const F = window.Film;
  const { bar } = F;
  const DUR = 55.8;

  // ---- when things happen ----------------------------------------------------------------------------------------
  const T = {
    appear: bar(3), // the first card: an empty working copy
    type: bar(4) + 0.1, // its description is typed
    land: bar(11) + 0.3, // the camera rises to look straight down
    landed: bar(11) + 1.9, // it has: the app's window stands around the graph
    review: bar(12), // click on a teammate's change: the inspector opens
    widen: bar(13), // the inspector's edge is dragged out
    split: bar(13, 3), // click: the diff side by side
    viewed: bar(14, 4), // click: the file is marked as viewed, its diff folds away
    next: bar(15, 2), // click: the next file
    reviewClose: bar(16) - 0.15,
    press: bar(16) + 0.45, // the button goes down on forecast's first change
    arrive: bar(16) + 1.35, // the ghost is over main
    menu: bar(16) + 1.6, // the drop menu opens
    drop: bar(17), // release on "Move here": the music's hit
    edit: bar(18, 3), // double-click: the working copy moves onto the conflicted change
    resolve: bar(19, 3), // the fix is in
    insClose: bar(20) - 0.4,
    clear: bar(20), // the conflict flags leave, one per half beat: the music's lift
    tag: bar(22), // the release tag lands
    out: bar(23), // the camera pulls back; the window tips over and sinks
  };

  // A new card needs a moment to land, so it starts LAND early and sits on its beat.
  const LAND = 0.1;
  // The flight: the repository's steps (kit/data-tidewatch.js), one change each. Six weeks pass: the first
  // changes land two beats apart, the second week's one beat apart, the rest half a beat apart.
  const FLIGHT = [[T.appear, "empty"], [bar(4), "a1"]];
  ["a2", "a3", "a4", "a5", "a6"].forEach((step, index) => FLIGHT.push([bar(5) + index * 2 * F.BEAT, step]));
  ["a7", "c1", "a8", "c2", "m1", "j1", "j2"].forEach((step, index) => FLIGHT.push([bar(7, 2) + index * F.BEAT, step]));
  ["n1", "a9", "n2", "m2", "a10", "j3", "a11", "n3", "fp", "f1", "f2", "u1", "f3", "d1", "u2", "d2", "b1", "b2"].forEach((step, index) =>
    FLIGHT.push([bar(8, 4.5) + index * 0.5 * F.BEAT, step]),
  );
  // The app: the steps after the landing.
  const STEPS = [
    [T.landed, "b2"],
    [T.drop, "rebased"],
    [T.edit, "edit"],
    [T.clear + 1.0, "resolved"],
    [bar(21) - LAND, "release"],
    [bar(21, 3) - LAND, "pushed"],
  ];

  // ---- the camera: [time, [look at x, look at y, zoom, tilt back°, turn°, screen y of that point], ease] --------
  // x and y are app coordinates. Flat (tilt 0, turn 0, screen y 540) the camera shows the app rectangle centred
  // on (x, y) at `zoom`; zoom 1 is the whole 1920×1080 app.
  const flat = (x, y, zoom) => [x, y, zoom, 0, 0, 540];
  // The flight's keys come from where the changes stand (flightKeys in build()); these are the app's.
  const APP_KEYS = [
    [T.landed, flat(519, 304, 1.85), "power3.inOut"],
    [T.review + 0.15, flat(519, 304, 1.85)],
    [T.review + 0.95, flat(1355, 386, 1.7), "power3.inOut"],
    [T.widen - 0.9, flat(1375, 404, 1.74), "none"],
    [T.widen - 0.1, flat(1206, 424, 1.34), "power2.inOut"],
    [T.split + 0.3, flat(1206, 424, 1.34)],
    [T.split + 1.2, flat(1400, 400, 1.8), "power3.inOut"],
    [T.viewed - 0.75, flat(1420, 440, 1.9), "none"],
    [T.viewed - 0.1, flat(1240, 400, 1.45), "power2.inOut"],
    [T.reviewClose - 0.5, flat(1240, 410, 1.5), "none"],
    [T.reviewClose + 0.45, flat(640, 360, 1.5), "power3.inOut"],
    [T.drop + 0.9, flat(640, 360, 1.5)],
    [T.drop + 1.7, flat(420, 250, 2.3), "power3.inOut"],
    [T.edit + 0.3, flat(420, 250, 2.3)],
    [T.edit + 1.0, flat(1385, 412, 1.78), "power3.inOut"],
    [T.insClose - 0.25, flat(1385, 430, 1.82), "none"],
    [T.clear - 0.1, flat(420, 250, 2.3), "power3.inOut"],
    [bar(21) - 0.7, flat(420, 250, 2.3)],
    [bar(21) - 0.05, flat(519, 304, 1.85), "power3.inOut"],
    [T.tag - 0.75, flat(519, 304, 1.85)],
    [T.tag - 0.1, flat(420, 250, 2.3), "power3.inOut"],
    [T.out - 0.1, flat(420, 256, 2.34), "none"],
    [T.out + 0.8, flat(960, 540, 1), "power3.inOut"],
  ];
  // The end: [tilt back°, scale, shift y, opacity].
  const FALL = F.track([
    [T.out + 0.75, [0, 1, 0, 1]],
    [T.out + 1.85, [64, 0.74, 150, 1], "power2.inOut"],
    [T.out + 2.4, [72, 0.6, 215, 0], "power1.in"],
  ]);

  // ---- the cursor, in app coordinates: straight moves with a slight arc; it holds between them -----------------
  const DRAG = [
    [516, 453],
    [368, 436],
    [368, 150],
    [262, 129],
  ];
  const ROW = window.ZK.drag.rows[0].rect;
  // The inspector: 800 wide when it opens, dragged out to WIDE for the side-by-side diff. Its left edge is the
  // handle; SPLIT and VIEWED are the two controls clicked in the wide inspector.
  const { wide: WIDE, split: SPLIT, viewed: VIEWED, next: NEXT } = window.ZK.spots;
  const edgeAt = (width) => 1920 - 12 - width;
  const WIDEN = 0.9; // how long the drag takes
  const CURSOR = [
    { from: T.review - 0.5, to: T.review - 0.08, at: [228, 236], ease: "power3.out", start: [640, 520] },
    { from: T.review + 0.3, to: T.review + 1.1, at: [1010, 560] },
    { from: T.widen - 0.7, to: T.widen - 0.12, at: [edgeAt(800), 600], ease: "power3.out" },
    { from: T.widen, to: T.widen + WIDEN, at: [edgeAt(WIDE), 600], ease: "power2.inOut", straight: true },
    { from: T.split - 0.55, to: T.split - 0.1, at: [SPLIT[0] + SPLIT[2] / 2, SPLIT[1] + SPLIT[3] / 2], ease: "power3.out" },
    { from: T.split + 0.35, to: T.split + 1.1, at: [1010, 640] },
    { from: T.viewed - 0.6, to: T.viewed - 0.1, at: [VIEWED[0] + 9, VIEWED[1] + VIEWED[3] / 2], ease: "power3.out" },
    { from: T.next - 0.6, to: T.next - 0.1, at: [NEXT[0] + 70, NEXT[1] + NEXT[3] / 2], ease: "power3.out" },
    { from: T.reviewClose - 0.6, to: T.reviewClose - 0.1, at: [1880, 104], ease: "power3.out" },
    { from: T.reviewClose + 0.1, to: T.press - 0.1, at: DRAG[0], ease: "power3.inOut" },
    { from: T.press + 0.06, to: T.arrive, drag: true },
    { from: T.menu + 0.2, to: T.drop - 0.15, at: [ROW[0] + ROW[2] * 0.45, ROW[1] + ROW[3] / 2], ease: "power2.inOut" },
    { from: T.drop + 0.25, to: T.drop + 0.85, at: [700, 420] },
    { from: T.edit - 0.7, to: T.edit - 0.2, at: [236, 346], ease: "power3.out" },
    { from: T.edit + 0.35, to: T.edit + 1.1, at: [1040, 590] },
    { from: T.insClose - 0.5, to: T.insClose - 0.08, at: [1880, 104], ease: "power3.out" },
    { from: T.insClose + 0.15, to: T.clear + 0.7, at: [1500, 1180], ease: "power2.in" },
  ];
  const CLICKS = [T.review, T.split, T.viewed, T.next, T.reviewClose, T.edit - 0.16, T.edit, T.insClose];
  const CURSOR_ON = [T.review - 0.5, T.clear + 0.7];

  // The drag: out of the card column, up the free channel beside it, onto the target from the side.
  function dragAt(u) {
    const [p0, p1, p2, p3] = DRAG;
    const mid = [(p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2];
    const bezier = (a, c, b, v) => [
      (1 - v) * (1 - v) * a[0] + 2 * (1 - v) * v * c[0] + v * v * b[0],
      (1 - v) * (1 - v) * a[1] + 2 * (1 - v) * v * c[1] + v * v * b[1],
    ];
    return u < 0.4 ? bezier(p0, p1, mid, u / 0.4) : bezier(mid, p2, p3, (u - 0.4) / 0.6);
  }
  function cursorAt(t) {
    let here = CURSOR[0].start;
    for (const move of CURSOR) {
      if (t < move.from) return here;
      const u = F.clamp01((t - move.from) / (move.to - move.from));
      if (move.drag) {
        here = dragAt(F.ease("power2.inOut")(u));
        if (u < 1) return here;
        continue;
      }
      const e = F.ease(move.ease || "power2.inOut")(u);
      const bend = move.straight ? 0 : Math.sin(Math.PI * e) * 0.06;
      const dx = move.at[0] - here[0];
      const dy = move.at[1] - here[1];
      if (u < 1) return [here[0] + dx * e - dy * bend, here[1] + dy * e + dx * bend];
      here = move.at;
    }
    return here;
  }

  function build() {
    const ZK = window.ZK;
    const $ = (id) => document.getElementById(id);
    const frame = $("app-frame");
    frame.innerHTML = ZK.chrome;
    const scroll = frame.querySelector(".zk-scroll");
    const fl = frame.querySelector(".zk-fl");
    const win = frame.querySelector(".zk-win");
    scroll.replaceChildren();
    frame.querySelector('[id$="zk-mini-slot"]').remove();
    frame.querySelector(".zk-at")?.remove();
    // The kit's Fetch button counts news on origin; in the film everything is fetched.
    fl.querySelector('button[aria-label^="Fetch"] .zs-badge')?.remove();
    const chrome = [...fl.querySelectorAll(".zk-lights, .zk-top, .zk-rail")];
    const count = fl.querySelector(".zk-n");

    const cardKey = (node) => node.dataset.change;
    const place = (node) => [parseFloat(node.style.left), parseFloat(node.style.top)];
    const ring = (node, tone) => {
      const mark = F.el(`<i class="app-ring${tone ? " is-" + tone : ""}"></i>`);
      node.appendChild(mark);
      return mark;
    };
    const cardsOf = (node) => new Map([...node.querySelectorAll(".zk-node")].map((card) => [cardKey(card), card]));
    // What a step changes on the cards that were there before it: a new bookmark, a new conflict flag, the
    // working copy's move. New cards come with a ring: gold for one's own, the moon's blue for others'.
    function compare(plane, before) {
      Object.assign(plane, { fresh: [], chips: [], flags: [], rings: [] });
      for (const [key, card] of plane.cards) {
        const old = before && before.cards.get(key);
        if (!old) {
          const other = card.querySelector(".au") && card.querySelector(".au").textContent !== "Mika";
          plane.fresh.push({ key, card, ring: ring(card, other ? "other" : "") });
          continue;
        }
        if (card.classList.contains("is-wc") && !old.classList.contains("is-wc")) plane.rings.push(ring(card, ""));
        const hadChips = new Set([...old.querySelectorAll(".zs-bm")].map((chip) => chip.textContent));
        card.querySelectorAll(".zs-bm").forEach((chip) => { if (!hadChips.has(chip.textContent)) plane.chips.push(chip); });
        const flag = card.querySelector(".zs-card-flag.is-conflict");
        if (flag && !old.querySelector(".zs-card-flag.is-conflict")) plane.flags.push({ flag, ring: ring(card, "conflict") });
      }
    }

    // ---- the app's graph at every step after the landing ---------------------------------------------------------
    const planes = STEPS.map(([at, step]) => {
      const node = F.el(ZK.planes[step]);
      const mini = F.el(ZK.minis[step]);
      mini.classList.remove("is-hidden");
      mini.style.visibility = "hidden";
      win.insertBefore(mini, fl);
      return { at, step, node, cards: cardsOf(node), mini, edges: node.querySelector(".zk-edges"), movers: [], oldEdges: null, shift: [0, 0] };
    });
    planes.forEach((plane, index) => {
      const before = planes[index - 1];
      compare(plane, before);
      if (!before) {
        // The flight has shown every card of the first step already.
        plane.fresh = [];
        return;
      }
      const shifts = new Map();
      for (const [key, card] of plane.cards) {
        const old = before.cards.get(key);
        if (!old) continue;
        const [x, y] = place(card);
        const [ox, oy] = place(old);
        if (ox !== x || oy !== y) plane.movers.push([card, ox - x, oy - y]);
        const shift = `${ox - x},${oy - y}`;
        shifts.set(shift, (shifts.get(shift) || 0) + 1);
      }
      plane.fresh.sort((a, b) => place(b.card)[1] - place(a.card)[1]);
      // While the cards glide, the lines of the step they come from travel with them and fade.
      const most = [...shifts.entries()].sort((a, b) => b[1] - a[1])[0];
      if (most) plane.shift = most[0].split(",").map(Number);
      plane.oldEdges = before.edges.cloneNode(true);
      plane.oldEdges.removeAttribute("id");
      plane.node.insertBefore(plane.oldEdges, plane.edges);
    });
    const planeOf = (step) => planes.find((plane) => plane.step === step);
    const first = planes[0];
    const rebased = planeOf("rebased");
    const edit = planeOf("edit");

    // ---- the flight: every change at its place in the first app step, the lines between them drawn anew --------
    const home = new Map([...first.cards].map(([key, card]) => [key, place(card)]));
    const worldCards = $("app-world-cards");
    const arrival = new Map();
    const flight = FLIGHT.map(([at, step]) => {
      const node = F.el(ZK.planes[step]);
      node.querySelector(".zk-edges").remove();
      node.style.width = node.style.height = "";
      const cards = cardsOf(node);
      for (const [key, card] of cards) {
        card.style.left = home.get(key)[0] + "px";
        card.style.top = home.get(key)[1] + "px";
      }
      const working = [...cards].find(([, card]) => card.classList.contains("is-wc"))[0];
      return { at, step, node, cards, working };
    });
    flight.forEach((plane, index) => {
      compare(plane, flight[index - 1]);
      plane.fresh.forEach((entry) => {
        entry.at = plane.at - LAND;
        arrival.set(entry.key, entry.at);
      });
    });
    // The first change of each week gets the week's number beside its row.
    const weeks = [];
    for (const [key] of [...arrival].sort((a, b) => a[1] - b[1])) {
      const week = ZK.weeks[key];
      if (weeks.some((entry) => entry.week === week)) continue;
      const label = F.el(`<i class="app-week" style="top: ${home.get(key)[1]}px">Week ${week}</i>`);
      $("app-weeks").appendChild(label);
      weeks.push({ week, key, label });
    }
    // On the plane every card throws a shadow.
    const shadows = new Map();
    for (const [key, [left, top]] of home) {
      const shadow = F.el(`<i class="app-shadow" style="left: ${left}px; top: ${top}px"></i>`);
      $("app-shadows").appendChild(shadow);
      shadows.set(key, shadow);
    }
    // The lines are the app's own (the first app step's): each runs from a parent's top to its child's bottom.
    const lines = $("app-lines");
    const parentOf = new Map();
    const under = (x, y, edge) => [...home].find(([, [left, top]]) => x >= left && x <= left + 240 && Math.abs(y - (top + edge)) < 2);
    const paths = [...first.edges.querySelectorAll("path")].map((source) => {
      const d = source.getAttribute("d");
      const numbers = d.match(/-?[\d.]+/g).map(Number);
      const parent = under(numbers[0], numbers[1], 0)[0];
      const child = under(numbers[numbers.length - 2], numbers[numbers.length - 1], 62)[0];
      // A merge has two parents; the one in its own column is the line the working copy's gold follows.
      if (!parentOf.has(child) || home.get(parent)[0] === home.get(child)[0]) parentOf.set(child, parent);
      const path = document.createElementNS("http://www.w3.org/2000/svg", "path");
      path.setAttribute("d", d);
      path.setAttribute("pathLength", "1");
      path.setAttribute("class", "zs-edge");
      lines.appendChild(path);
      return { path, child };
    });
    // The line to the working copy and the lines below it are gold, as in the app.
    flight.forEach((plane) => {
      plane.gold = new Set();
      for (let key = plane.working; key; key = parentOf.get(key)) plane.gold.add(key);
    });

    // ---- the camera -----------------------------------------------------------------------------------------------
    // The flight follows the graph's tip from a little behind: some time after a change has landed, the camera
    // looks at it, so the newest changes land in the distance, out of focus. The faster they come, the further
    // the camera hangs back and the more it sees. Between the keys it moves evenly; flightPose() rounds the
    // corners.
    function flightKeys() {
      const order = [...arrival].sort((a, b) => a[1] - b[1]);
      const centre = (key) => [home.get(key)[0] + 120, home.get(key)[1] + 31];
      const [, startY] = centre(order[0][0]);
      // The camera looks a little left of the trunk: the weeks are written there, and the branches go right.
      const TRUNK = 184;
      let lookX = TRUNK;
      const start = [lookX, startY, 3.3, 44, -15, 560];
      const keys = [[0, start], [order[1][1] - 0.2, start]];
      order.slice(1).forEach(([key, at], index) => {
        const gap = at - order[index][1];
        const far = F.ease("power1.inOut")(F.clamp01(index / 12));
        const [x, y] = centre(key);
        lookX = F.mix(lookX, TRUNK + (x - 220) * 0.45, 0.6);
        const pose = [lookX, y + 40, F.mix(3.2, 2.05, far), F.mix(49, 54, far), -17 + (lookX - TRUNK) * 0.06, F.mix(560, 575, far)];
        keys.push([at + LAND + (gap > 1 ? 0.7 : gap > 0.5 ? 0.8 : 0.95), pose, "none"]);
      });
      return keys.filter(([time]) => time < T.land);
    }
    // Between two keys the picture's shift and zoom change evenly, not the point looked at: a zoom out from the
    // app's corner then keeps the corner in the picture all the way. The track holds
    // [shift x, shift y, zoom, tilt, turn, screen y].
    const POSE = F.track(
      flightKeys().concat(APP_KEYS).map(([time, [x, y, zoom, tilt, turn, anchor], ease]) => [time, [960 - x * zoom, anchor - y * zoom, zoom, tilt, turn, anchor], ease]),
    );
    // The flight's path with its corners rounded: the mean of the pose over the 0.7 s around `t`. As the camera
    // rises for the landing it gives way to the pose itself.
    function flightPose(t) {
      const here = POSE(t);
      const round = 1 - F.ramp(t, T.land - 0.2, 0.6, "power1.inOut");
      if (round <= 0) return here;
      const sum = here.map(() => 0);
      for (let k = -3; k <= 3; k++) POSE(t + k * 0.117).forEach((value, index) => { sum[index] += value / 7; });
      return here.map((value, index) => F.mix(value, sum[index], round));
    }

    // The first description is typed into the card.
    const typed = flight.find((plane) => plane.step === "a1").cards.get("qpvuntsm").querySelector(".zs-card-subj");
    const typedText = typed.textContent;
    typed.innerHTML = '<span class="app-typed"></span><i class="app-caret"></i>';
    const typedSpan = typed.firstChild;
    const caret = typed.lastChild;

    // The conflict flags leave one by one, lowest change first, before the resolved step takes over.
    const cleared = ["kvnwlwlz", "mtzqmoqv", "skoxuusl"].map((key) => {
      const card = edit.cards.get(key);
      return { flag: card.querySelector(".zs-card-flag.is-conflict"), ring: ring(card, "clean") };
    });

    // The release tag, as the app's cards carry tags: a legend on the bottom edge.
    const tagged = planeOf("pushed").cards.get("tnoyqlsv");
    const tag = F.el(
      '<span class="zs-bm zs-card-tags app-tag" title="Tags: v1.0.0"><svg class="zs-icon" width="12" height="12" viewBox="0 0 16 16" aria-hidden="true">' +
        '<g fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M2.5 3.2v4.3c0 .3.1.6.35.8l5.6 5.6c.45.45 1.15.45 1.6 0l3.75-3.75c.45-.45.45-1.15 0-1.6l-5.6-5.6A1.1 1.1 0 0 0 7.4 2.5H3.2a.7.7 0 0 0-.7.7z"></path><circle cx="5.4" cy="5.4" r="1.05"></circle></g></svg>' +
        '<span class="zs-bm-main">v1.0.0</span></span>',
    );
    tagged.appendChild(tag);
    const tagRing = ring(tagged, "");

    // ---- the inspectors, the drag's ghost and its menu ---------------------------------------------------------
    const inspectors = {};
    for (const name of ["review", "reviewSplit", "reviewViewed", "reviewNext", "conflict", "resolved"]) {
      inspectors[name] = F.el(ZK.inspectors[name]);
      inspectors[name].style.visibility = "hidden";
      fl.appendChild(inspectors[name]);
    }
    // The file list takes a share of the inspector's width, so it grows while the edge is dragged out.
    const fileList = inspectors.review.querySelector(".zk-ins-files");
    const filesNarrow = parseFloat(fileList.style.flexBasis);
    const filesWide = parseFloat(inspectors.reviewSplit.querySelector(".zk-ins-files").style.flexBasis);
    const ghost = F.el(ZK.drag.ghost);
    const menu = F.el(ZK.drag.menu);
    ghost.style.visibility = "hidden";
    menu.style.visibility = "hidden";
    fl.append(menu, ghost);
    menu.querySelector(".zs-drop-cmd").textContent = "jj rebase -s kvnwlwlz -o xmquvpon";

    const reviewed = first.cards.get("ortmzqwk");
    const dragged = first.cards.get("kvnwlwlz");
    const target = first.cards.get("xmquvpon");
    const landed = place(rebased.cards.get("kvnwlwlz"));

    const cams = [$("app-cam-ground"), $("app-cam-world"), $("app-cam")];
    const fall = $("app-fall");
    const ground = $("app-ground");
    const world = $("app-cam-world");
    const grid = $("app-grid");
    const fog = $("app-fog");
    const flash = $("app-flash");
    const cursor = $("app-cursor");
    let shown = null;
    let flying = null;

    // A new card lands from above with a ring; a new bookmark pops on; a conflict flag slams on.
    function arrivals(plane, t, startOf) {
      plane.fresh.forEach((entry, order) => {
        const at = startOf(entry, order);
        const u = F.ramp(t, at, 0.36, "back.out(1.6)");
        entry.card.style.opacity = F.ramp(t, at, 0.12).toFixed(3);
        entry.card.style.transform = u < 1 ? `translateY(${((1 - u) * -26).toFixed(2)}px) scale(${(0.88 + 0.12 * u).toFixed(4)})` : "";
        entry.ring.style.opacity = (t < at ? 0 : F.pulse(t, at + 0.05, 0.9)).toFixed(3);
      });
      plane.rings.forEach((mark) => { mark.style.opacity = F.pulse(t, plane.at, 0.9).toFixed(3); });
      plane.chips.forEach((chip) => {
        const u = F.ramp(t, plane.at + 0.12, 0.3, "back.out(2)");
        chip.style.opacity = F.ramp(t, plane.at + 0.12, 0.1).toFixed(3);
        chip.style.transform = u < 1 ? `scale(${(0.6 + 0.4 * u).toFixed(4)})` : "";
      });
      plane.flags.forEach(({ flag, ring: mark }, order) => {
        const at = plane.at + 0.16 + order * 0.12;
        const u = F.ramp(t, at, 0.3, "back.out(2.2)");
        flag.style.opacity = F.ramp(t, at, 0.08).toFixed(3);
        flag.style.transform = `scale(${(3 - 2 * u).toFixed(4)})`;
        mark.style.opacity = (t < at ? 0 : F.pulse(t, at, 1.4)).toFixed(3);
      });
    }

    // ---- one frame ----------------------------------------------------------------------------------------------
    function render(t) {
      // The camera, with the hit's shake.
      const [shiftX, shiftY, zoomNow, tilt, turn, anchor] = flightPose(t);
      const hit = F.pulse(t, T.drop, 0.6);
      const zoom = zoomNow * (1 + 0.045 * hit);
      const cx = (960 - shiftX) / zoomNow + (Math.sin((t - T.drop) * 58) * 9 * hit) / zoom;
      const cy = (anchor - shiftY) / zoomNow + (Math.cos((t - T.drop) * 47) * 7 * hit) / zoom;
      const view =
        `translate(960px, ${anchor.toFixed(2)}px) rotateX(${tilt.toFixed(3)}deg) rotateZ(${turn.toFixed(3)}deg) ` +
        `scale(${zoom.toFixed(4)}) translate(${(-cx).toFixed(2)}px, ${(-cy).toFixed(2)}px)`;
      cams.forEach((cam) => { cam.style.transform = view; });
      // The graph's layer is laid out at twice its size and shown at half (app.html, #app-world): tilted, the
      // browser draws a layer at its own size and enlarges it, which would blur the cards' text.
      world.style.transform =
        `translate(960px, ${anchor.toFixed(2)}px) rotateX(${tilt.toFixed(3)}deg) rotateZ(${turn.toFixed(3)}deg) ` +
        `scale(${(zoom / 2).toFixed(4)}) translate(${(-2 * cx).toFixed(2)}px, ${(-2 * cy).toFixed(2)}px)`;
      const [back, scale, sink, alpha] = FALL(t);
      fall.style.transform = back ? `translateY(${sink.toFixed(2)}px) scale(${scale.toFixed(4)}) rotateX(${back.toFixed(3)}deg)` : "";
      fall.style.opacity = alpha.toFixed(3);
      ground.style.opacity = (1 - F.ramp(t, T.out + 0.7, 0.5, "power1.inOut")).toFixed(3);
      flash.style.opacity = (0.85 * F.pulse(t, T.drop, 0.9)).toFixed(3);
      // How much of a landscape the plane is: 1 in the flight, 0 seen from straight above.
      const depth = F.clamp01(tilt / 40);
      fog.style.opacity = depth.toFixed(3);
      grid.style.opacity = (0.9 * depth).toFixed(3);

      // ---- the flight ----
      const inFlight = t < T.landed;
      world.style.visibility = inFlight ? "visible" : "hidden";
      scroll.style.visibility = inFlight ? "hidden" : "visible";
      if (inFlight) {
        let index = 0;
        while (index + 1 < flight.length && t >= flight[index + 1].at - LAND) index++;
        const plane = flight[index];
        if (flying !== plane) {
          worldCards.replaceChildren(plane.node);
          flying = plane;
        }
        arrivals(plane, t, (entry) => entry.at);
        // How far before the point the camera looks at a change lies (behind it: negative), and how much of
        // it is left once the camera has flown over it.
        const angle = (turn * Math.PI) / 180;
        const aheadOf = (key) => -(home.get(key)[0] + 120 - cx) * Math.sin(angle) - (home.get(key)[1] + 31 - cy) * Math.cos(angle);
        const remains = (ahead) => 1 - depth * F.clamp01((-ahead - 250) / 150);
        // The lens: what lies where the camera looks is sharp; the changes in the distance and the ones passing
        // under the camera are out of focus. (A filter makes the browser draw an element small and enlarge it,
        // so what is in focus gets none.)
        const softAt = (ahead) => depth * (ahead > 0 ? 5 * F.clamp01((ahead - 150) / 420) : 7 * F.clamp01((-ahead - 130) / 170));
        const lens = (node, ahead) => {
          const soft = softAt(ahead);
          node.style.filter = soft > 0.15 ? `blur(${soft.toFixed(2)}px)` : "";
        };
        // A line draws toward the place where its change is about to land, in the colour it will have then.
        const next = flight[index + 1] || plane;
        for (const { path, child } of paths) {
          const at = arrival.get(child);
          const u = F.ramp(t, at - 0.44, 0.4, "power2.inOut");
          const ahead = aheadOf(child);
          path.style.strokeDasharray = "1 1";
          path.style.strokeDashoffset = (1 - u).toFixed(4);
          path.style.opacity = u > 0 ? remains(ahead).toFixed(3) : "0";
          path.classList.toggle("is-wc", (plane.cards.has(child) ? plane : next).gold.has(child));
          lens(path, ahead - 55);
        }
        // Each card throws a shadow on the plane.
        const fresh = new Set(plane.fresh.map((entry) => entry.card));
        for (const [key, card] of plane.cards) {
          const ahead = aheadOf(key);
          lens(card, ahead);
          if (!fresh.has(card)) card.style.opacity = remains(ahead).toFixed(3);
        }
        for (const { key, label } of weeks) {
          const ahead = aheadOf(key);
          label.style.opacity = (depth * F.ramp(t, arrival.get(key), 0.4) * remains(ahead)).toFixed(3);
          lens(label, ahead);
        }
        for (const [key, shadow] of shadows) {
          const there = plane.cards.has(key) ? F.ramp(t, arrival.get(key) + 0.1, 0.3) * remains(aheadOf(key)) : 0;
          shadow.style.opacity = (depth * there).toFixed(3);
        }
        if (plane.step === "a1") {
          const letters = Math.floor(F.clamp01((t - T.type) / 1.5) * typedText.length);
          typedSpan.textContent = typedText.slice(0, letters);
          caret.style.opacity = t < T.type + 1.9 && (letters < typedText.length || Math.floor(t * 3) % 2 === 0) ? "1" : "0";
        }
      }

      // ---- the app ----
      let index = 0;
      while (index + 1 < planes.length && t >= planes[index + 1].at) index++;
      const plane = planes[index];
      if (shown !== plane) {
        if (shown) shown.mini.style.visibility = "hidden";
        scroll.replaceChildren(plane.node);
        shown = plane;
        count.innerHTML = `<b>${plane.cards.size}</b> changes`;
      }
      // The window around the graph: it comes as the camera lands and leaves before the window sinks.
      const framed = F.ramp(t, T.landed - 0.7, 0.8, "power2.out") - F.ramp(t, T.out + 0.45, 0.4, "power2.in");
      chrome.forEach((node) => { node.style.opacity = framed.toFixed(3); });
      const inspecting = (t >= T.review && t < T.reviewClose + 0.2) || (t >= T.edit && t < T.insClose + 0.2);
      plane.mini.style.visibility = framed > 0 && !inspecting ? "visible" : "hidden";
      plane.mini.style.opacity = framed.toFixed(3);

      // Cards that were there glide to their new places; the old lines go with them.
      const rest = 1 - F.ramp(t, plane.at, 0.42, "expo.out");
      for (const [card, dx, dy] of plane.movers) {
        card.style.transform = rest > 0 ? `translate(${(dx * rest).toFixed(2)}px, ${(dy * rest).toFixed(2)}px)` : "";
      }
      if (plane.oldEdges) {
        plane.oldEdges.style.opacity = (1 - F.ramp(t, plane.at, 0.18)).toFixed(3);
        plane.oldEdges.style.transform = `translate(${(plane.shift[0] * rest).toFixed(2)}px, ${(plane.shift[1] * rest).toFixed(2)}px)`;
        plane.edges.style.opacity = F.ramp(t, plane.at + 0.1, 0.3).toFixed(3);
      }
      arrivals(plane, t, (entry, order) => plane.at + order * 0.1);

      if (plane === first) {
        reviewed.classList.toggle("is-sel", t >= T.review && t < T.reviewClose + 0.2);
        dragged.classList.toggle("is-drag-src", t >= T.press + 0.1);
        target.classList.toggle("is-drop", t >= T.arrive);
      }
      if (plane === edit) {
        edit.cards.get("kvnwlwlz").classList.toggle("is-sel", t >= T.edit && t < T.insClose + 0.2);
        cleared.forEach(({ flag, ring: mark }, order) => {
          const at = T.clear + order * 0.3;
          flag.style.opacity = (1 - F.ramp(t, at + 0.12, 0.14)).toFixed(3);
          flag.style.transform = `scale(${(1 - F.ramp(t, at, 0.26, "back.in(2)")).toFixed(4)})`;
          mark.style.opacity = (t < at ? 0 : F.pulse(t, at, 1.1)).toFixed(3);
        });
      }
      const stamp = F.ramp(t, T.tag, 0.3, "back.out(1.8)");
      tag.style.opacity = F.ramp(t, T.tag, 0.07).toFixed(3);
      tag.style.transform = `scale(${(2.4 - 1.4 * stamp).toFixed(4)})`;
      tagRing.style.opacity = (t < T.tag ? 0 : F.pulse(t, T.tag + 0.05, 1.3)).toFixed(3);

      // The inspector slides in from the right and leaves the same way.
      const slide = (node, open, close, fadeIn, fadeOut) => {
        const p = F.ramp(t, open, 0.26, "expo.out") - F.ramp(t, close, 0.2, "power2.in");
        const mixed = (fadeIn == null ? 1 : F.ramp(t, fadeIn, 0.4, "power1.inOut")) * (fadeOut == null ? 1 : 1 - F.ramp(t, fadeOut, 0.4, "power1.inOut"));
        node.style.visibility = p > 0 && mixed > 0 ? "visible" : "hidden";
        node.style.opacity = (p * mixed).toFixed(3);
        node.style.transform = p < 1 ? `translateX(${((1 - p) * 46).toFixed(2)}px)` : "";
      };
      // Reading a change: the inspector opens, its edge is dragged out, the diff goes side by side, the file is
      // marked as viewed, the next file opens. One inspector, four states of it.
      const widened = F.ramp(t, T.widen, WIDEN, "power2.inOut") - F.ramp(t, T.reviewClose + 0.3, 0.1);
      win.style.setProperty("--inspector-w", F.mix(800, WIDE, widened).toFixed(1) + "px");
      fileList.style.flexBasis = F.mix(filesNarrow, filesWide, widened).toFixed(1) + "px";
      const states = [inspectors.review, inspectors.reviewSplit, inspectors.reviewViewed, inspectors.reviewNext];
      const reviewing = states[[T.split, T.viewed, T.next].filter((at) => t >= at).length];
      for (const node of states) {
        if (node === reviewing) slide(node, T.review + 0.02, T.reviewClose);
        else node.style.visibility = "hidden";
      }
      // The conflict gives way to the fixed change in place: the same inspector, the file as it is now.
      slide(inspectors.conflict, T.edit + 0.05, T.insClose, null, T.resolve);
      slide(inspectors.resolved, T.edit + 0.05, T.insClose, T.resolve, null);

      // The pointer, the ghost of the dragged change and the drop menu.
      const [px, py] = cursorAt(t);
      const dragging = t >= T.press + 0.1 && t < T.drop;
      const fly = F.ramp(t, T.drop, 0.3, "power3.out");
      ghost.style.visibility = dragging || (t >= T.drop && fly < 1) ? "visible" : "hidden";
      ghost.style.left = (dragging ? px : F.mix(px, landed[0] + 20, fly)).toFixed(1) + "px";
      ghost.style.top = (dragging ? py : F.mix(py, landed[1] + 30, fly)).toFixed(1) + "px";
      ghost.style.opacity = dragging ? "1" : (1 - fly).toFixed(3);
      ghost.firstElementChild.classList.toggle("is-muted", t >= T.menu + 0.3);
      const menuIn = F.ramp(t, T.menu, 0.16, "power2.out") - F.ramp(t, T.drop, 0.1);
      menu.style.visibility = menuIn > 0 ? "visible" : "hidden";
      menu.style.opacity = menuIn.toFixed(3);

      // The pointer keeps its size on screen; a click presses it down for a moment.
      let press = 0;
      for (const at of CLICKS.concat([T.press])) {
        const since = t - at;
        if (since >= -0.06 && since < 0.24) press = since < 0 ? (since + 0.06) / 0.06 : 1 - F.ease("power2.out")(since / 0.24);
      }
      if ((t >= T.press && t < T.drop) || (t >= T.widen - 0.05 && t < T.widen + WIDEN)) press = Math.max(press, 0.6);
      const sx = 960 + (px - cx) * zoom;
      const sy = anchor + (py - cy) * zoom;
      cursor.style.transform = `translate(${sx.toFixed(2)}px, ${sy.toFixed(2)}px) scale(${(1 - 0.12 * press).toFixed(4)})`;
      cursor.style.opacity = (F.ramp(t, CURSOR_ON[0], 0.2) - F.ramp(t, CURSOR_ON[1] - 0.2, 0.2)).toFixed(3);
    }

    const tl = gsap.timeline({ paused: true });
    const clock = { t: 0 };
    tl.to(clock, { t: DUR, duration: DUR, ease: "none", onUpdate: () => render(clock.t) }, 0);
    render(0);
    return tl;
  }

  return { build, T, DUR };
})();
