// The invented "tidewatch" repository in the UI kit's data format (design_system/ui_kits/desktop/data.js).
//
// The film tells the repository's life, six weeks of it, so this file holds every step. `?tw=<step>` on the
// kit's page gives the repository as it stands at that step (window.ZK_STEPS lists them in order); without it,
// the last one. Nothing here comes from a real project: the names, the code and the people are made up.
(() => {
  const ME = "Mika Aalto";
  const JONAS = "Jonas Lindqvist";
  const NOOR = "Noor Haddad";
  const H = 60, D = 1440;

  // ---- the diffs the film opens ---------------------------------------------------------------------------
  const backoff = {
    path: "src/station.rs", status: "M", hunks: [
      { oldStart: 42, newStart: 42, ctx: "impl Station", lines: [
        "     pub async fn connect(&mut self) -> Result<()> {",
        "-        self.link = Some(Link::open(&self.port).await?);",
        "-        Ok(())",
        "+        let mut delay = Duration::from_millis(250);",
        "+        loop {",
        "+            match Link::open(&self.port).await {",
        "+                Ok(link) => return self.attach(link),",
        "+                Err(_) if delay < MAX_DELAY => {",
        "+                    sleep(delay).await;",
        "+                    delay *= 2;",
        "+                }",
        "+                Err(err) => return Err(err.into()),",
        "+            }",
        "+        }",
        "     }",
      ] },
    ],
  };
  const backoffConst = {
    path: "src/config.rs", status: "M", hunks: [
      { oldStart: 8, newStart: 8, ctx: "", lines: [
        " pub const BAUD: u32 = 4_800;",
        "+/// The longest wait between two tries.",
        "+pub const MAX_DELAY: Duration = Duration::from_secs(8);",
      ] },
    ],
  };
  const forecastFile = {
    path: "src/forecast.rs", status: "A", hunks: [
      { oldStart: 0, newStart: 1, ctx: "", lines: [
        "+//! Tide heights from harmonic constituents.",
        "+",
        "+pub struct Harmonics {",
        "+    constituents: Vec<Constituent>,",
        "+}",
        "+",
        "+impl Harmonics {",
        "+    pub fn height(&self, hour: f64) -> f64 {",
        "+        self.constituents.iter().map(|c| c.at(hour)).sum()",
        "+    }",
        "+}",
      ] },
    ],
  };
  const tideClean = (line) => ({
    path: "src/tide_table.rs", status: "M", hunks: [
      { oldStart: 21, newStart: 21, ctx: "impl TideTable", lines: [
        "     /// Water level in metres at the given UTC hour.",
        "     pub fn height_at(&self, utc_hour: u32) -> f64 {",
        "         let hour = local_hour(utc_hour, self.station.utc_offset);",
        ...line,
        "     }",
        " }",
      ] },
    ],
  });
  const tideBefore = tideClean(["-        self.readings.interpolate(hour)", "+        self.harmonics.height(hour)"]);
  const tideResolved = tideClean(["-        self.readings.interpolate(hour) - self.datum.mllw", "+        self.harmonics.height(hour){+ - self.datum.mllw+}"]);
  // The conflict as jj writes it into the file, shown as the app shows it: the markers are part of the change.
  const tideConflict = {
    path: "src/tide_table.rs", status: "M", hunks: [
      { oldStart: 21, newStart: 21, ctx: "impl TideTable", lines: [
        "     /// Water level in metres at the given UTC hour.",
        "     pub fn height_at(&self, utc_hour: u32) -> f64 {",
        "         let hour = local_hour(utc_hour, self.station.utc_offset);",
        "+<<<<<<< conflict 1 of 1",
        "+%%%%%%% diff from: xkyvqrnz 0e5d9c3a \"tide table: interpolate gaps\"",
        "+\\\\\\\\\\\\\\        to: xmquvpon 8bd186d6 \"station: log dropped sentences\"",
        "+-        self.readings.interpolate(hour)",
        "-        self.readings.interpolate(hour)",
        "++        self.readings.interpolate(hour) - self.datum.mllw",
        "++++++++ kvnwlwlz 835c8655 \"forecast: harmonic tide model\"",
        "+        self.harmonics.height(hour)",
        "+>>>>>>> conflict 1 of 1 ends",
        "     }",
        " }",
      ] },
    ],
  };

  // ---- the story: one row per step, in the order the changes arrive ---------------------------------------
  // [step, day, hour, change]. `parents` name steps. Lane 0 is the trunk; a line of work beside it has its own.
  const STORY = [
    // Week 1: one person, one idea.
    ["a1", 0, 9, { id: "qpvuntsm", commit: "3f1c9a20", parents: [], subject: "sketch: read a tide gauge", stat: [["A", "src/main.rs", 6, 0], ["A", "Cargo.toml", 4, 0]] }],
    ["a2", 0, 10, { id: "kkmpptxz", commit: "9be4d1c7", parents: ["a1"], subject: "parse NMEA level sentences", stat: [["A", "src/station.rs", 6, 0]] }],
    ["a3", 1, 9, { id: "rlvkpnrz", commit: "51a07e3d", parents: ["a2"], subject: "tide table per station", stat: [["A", "src/tide_table.rs", 6, 0]] }],
    ["a4", 2, 9, { id: "zsuskuln", commit: "c2d86b94", parents: ["a3"], subject: "http api: /tides", stat: [["A", "src/api.rs", 6, 0], ["M", "src/main.rs", 3, 1]] }],
    ["a5", 3, 9, { id: "royxmykx", commit: "7d468413", parents: ["a4"], subject: "docs: quickstart", stat: [["A", "docs/quickstart.md", 5, 0]] }],
    ["a6", 5, 9, { id: "yostqsxw", commit: "e19f0a55", parents: ["a5"], subject: "station: pick by name", stat: [["M", "src/station.rs", 5, 1]] }],
    // Week 2: a first line of work beside the trunk, merged back.
    ["a7", 8, 9, { id: "vruxwmqv", commit: "4ab2c6f8", parents: ["a6"], subject: "ci: build and test", stat: [["A", ".github/workflows/ci.yml", 5, 0]] }],
    ["c1", 9, 9, { id: "umzkpsry", commit: "2d7e41b0", parents: ["a7"], subject: "charts: tide chart in the terminal", lane: 1, stat: [["A", "src/chart.rs", 6, 0]] }],
    ["a8", 10, 9, { id: "ysnlwqtk", commit: "86c0f3a9", parents: ["a7"], subject: "api: errors as json", stat: [["M", "src/api.rs", 5, 2]] }],
    ["c2", 10, 15, { id: "wqlrvnxm", commit: "1f95ad73", parents: ["c1"], subject: "charts: mark high and low water", lane: 1, stat: [["M", "src/chart.rs", 5, 0]] }],
    ["m1", 11, 9, { id: "ltxpzkmo", commit: "70b3e8d4", parents: ["a8", "c2"], subject: "merge charts", merge: true, files: [] }],
    // Week 3: others join.
    ["j1", 14, 9, { id: "nzwtyqlr", commit: "a4e6195c", parents: ["m1"], subject: "stations: Baltic harbour list", author: JONAS, stat: [["A", "data/stations.toml", 5, 0]] }],
    ["j2", 15, 9, { id: "pqkrmxvs", commit: "39d2b7e6", parents: ["j1"], subject: "stations: validate ids", author: JONAS, stat: [["M", "src/station.rs", 4, 1]] }],
    ["n1", 16, 9, { id: "svyzolkw", commit: "c08f5a12", parents: ["j2"], subject: "serial: read timeouts", author: NOOR, lane: 1, stat: [["M", "src/serial.rs", 5, 0]] }],
    ["a9", 17, 9, { id: "twqsnvxp", commit: "5b71e0cd", parents: ["j2"], subject: "tide table: leap days", stat: [["M", "src/tide_table.rs", 3, 1]] }],
    ["n2", 17, 14, { id: "uymtxwrq", commit: "e7a9340f", parents: ["n1"], subject: "serial: 9600 baud option", author: NOOR, lane: 1, stat: [["M", "src/serial.rs", 3, 0], ["M", "src/config.rs", 2, 0]] }],
    ["m2", 18, 9, { id: "oxlvqzsn", commit: "14c6d9b8", parents: ["a9", "n2"], subject: "merge serial", author: NOOR, merge: true, files: [] }],
    // Week 4.
    ["a10", 21, 9, { id: "zkrwpmuy", commit: "6fd0a2e1", parents: ["m2"], subject: "cli: --station flag", stat: [["M", "src/main.rs", 5, 1]] }],
    ["j3", 23, 9, { id: "rnsvkyqx", commit: "b25c7f04", parents: ["a10"], subject: "ci: clippy and fmt", author: JONAS, stat: [["M", ".github/workflows/ci.yml", 3, 0]] }],
    ["a11", 25, 9, { id: "wwtznqpl", commit: "93e18ba7", parents: ["j3"], subject: "api: /stations", stat: [["M", "src/api.rs", 6, 0]] }],
    // Week 5: two lines of work fork off the trunk's tip.
    ["n3", 28, 9, { id: "mlqxkrvt", commit: "d6a4c05e", parents: ["a11"], subject: "docs: wiring the gauge", author: NOOR, stat: [["A", "docs/wiring.md", 5, 0]] }],
    ["fp", 30, 9, { id: "xkyvqrnz", commit: "0e5d9c3a", parents: ["n3"], subject: "tide table: interpolate gaps", stat: [["M", "src/tide_table.rs", 5, 2]] }],
    ["f1", 31, 9, { id: "kvnwlwlz", commit: "835c8655", parents: ["fp"], subject: "forecast: harmonic tide model", lane: 1, files: [forecastFile, tideBefore] }],
    ["f2", 32, 9, { id: "mtzqmoqv", commit: "320844cd", parents: ["f1"], subject: "forecast: /forecast endpoint", lane: 1, stat: [["M", "src/api.rs", 5, 0]] }],
    // Week 6.
    ["u1", 35, 9, { id: "wpnlqorn", commit: "91ce9654", parents: ["fp"], subject: "units: metres or feet", lane: 2, stat: [["A", "src/units.rs", 6, 0]] }],
    ["f3", 35, 17, { id: "skoxuusl", commit: "e32c8883", parents: ["f2"], subject: "forecast: cache per station", lane: 1, bookmarks: [{ name: "forecast", state: "local" }], stat: [["M", "src/forecast.rs", 6, 0]] }],
    ["d1", 36, 9, { id: "nvxryqms", commit: "4204f15f", parents: ["fp"], subject: "datum: mean lower low water", author: JONAS, stat: [["A", "src/datum.rs", 6, 0], ["M", "src/tide_table.rs", 2, 1]] }],
    ["u2", 36, 15, { id: "xznxytkn", commit: "b07d3e19", parents: ["u1"], subject: "units: ?unit= on the api", lane: 2, bookmarks: [{ name: "units", state: "local" }], stat: [["M", "src/api.rs", 4, 1]] }],
    ["d2", 37, 9, { id: "pzsxstzt", commit: "6c5e90ab", parents: ["d1"], subject: "datum: per-station offsets", author: JONAS, stat: [["M", "src/datum.rs", 5, 0]] }],
    ["b1", 38, 9, { id: "ortmzqwk", commit: "c7874d05", parents: ["d2"], subject: "station: reconnect with backoff", author: NOOR, files: [backoff, backoffConst] }],
    ["b2", 39, 9, { id: "xmquvpon", commit: "8bd186d6", parents: ["b1"], subject: "station: log dropped sentences", author: NOOR, stat: [["M", "src/station.rs", 4, 0]] }],
  ];
  // After the last arrival: forecast moved onto main (jj keeps the conflict inside the changes), the working
  // copy on the first conflicted change, the fix, the release, the push.
  const LATER = [["rebased", 41, 10], ["edit", 41, 10.05], ["resolved", 41, 10.5], ["release", 42, 9], ["pushed", 42, 10]];

  const STEPS = ["empty", ...STORY.map((row) => row[0]), ...LATER.map((row) => row[0])];
  const asked = new URLSearchParams(location.search).get("tw");
  const step = asked == null ? STEPS.length - 1 : Math.max(0, STEPS.indexOf(asked));
  const at = (name) => step >= STEPS.indexOf(name);
  const minutes = (day, hour) => day * D + hour * H;
  const later = LATER.find((row) => row[0] === STEPS[step]);
  // The empty repository shows its first change too: an empty working copy without a description.
  const arrived = STORY.filter((row, index) => at(row[0]) || index === 0);
  const now = later ? minutes(later[1], later[2]) : minutes(arrived[arrived.length - 1][1], arrived[arrived.length - 1][2]);
  const age = (born) => {
    const m = Math.max(0, Math.round(now - born));
    const date = m < 1 ? "now" : m < H ? m + "m" : m < D ? Math.floor(m / H) + "h" : m < 14 * D ? Math.floor(m / D) + "d" : Math.floor(m / (7 * D)) + "w";
    return { date, t: m };
  };

  const rebased = at("rebased");
  const resolved = at("resolved");
  const idOf = Object.fromEntries(STORY.map((row) => [row[0], row[3].id]));
  const all = arrived.map(([key, day, hour, change]) => {
    const c = Object.assign({ gapParents: [], bookmarks: [], author: ME, description: "", files: null, lane: 0 }, change);
    c.parents = change.parents.map((parent) => idOf[parent]);
    c.bookmarks = (change.bookmarks || []).slice();
    Object.assign(c, age(minutes(day, hour)));
    if (key === "a1" && step === 0) Object.assign(c, { subject: "", commit: "e8a0b1f6", files: [], stat: null });
    if (rebased && /^f[123]$/.test(key)) {
      // The three forecast changes sit on main now; jj rewrote them, and the first carries the conflict.
      const n = Number(key[1]) - 1;
      Object.assign(c, { lane: 0, conflict: !resolved, commit: (resolved ? ["5e07c2aa", "0c94be71", "b3d1f8e2"] : ["a31ce915", "ff589f83", "1ae44497"])[n] }, age(minutes(41, resolved ? 10.5 : 10)));
      if (key === "f1") Object.assign(c, { parents: [idOf.b2], files: [forecastFile, resolved ? tideResolved : tideConflict] });
    }
    return c;
  });
  if (at("release")) all.push(Object.assign({ gapParents: [], bookmarks: [], author: ME, description: "", lane: 0, files: null }, { id: "tnoyqlsv", commit: "d94e17c3", parents: [idOf.f3], subject: "release: 1.0.0", stat: [["M", "Cargo.toml", 1, 1], ["A", "CHANGELOG.md", 5, 0]] }, age(minutes(42, 9))));
  if (at("pushed")) all.push(Object.assign({ gapParents: [], bookmarks: [], author: ME, description: "", lane: 0 }, { id: "lylxulpl", commit: "0b6a52ee", parents: ["tnoyqlsv"], subject: "", files: [] }, age(minutes(42, 10))));

  // The working copy is the newest change of one's own; main is where the last push or fetch left it: the
  // trunk's newest change, or the one below while that one is still the working copy.
  const mine = arrived.filter((row) => (row[3].author || ME) === ME);
  const wc = at("pushed") ? "lylxulpl" : at("release") ? "tnoyqlsv" : at("edit") ? idOf.f1 : mine[mine.length - 1][3].id;
  const trunk = arrived.filter((row) => !row[3].lane).map((row) => row[3].id);
  const mainAt = at("pushed") ? "tnoyqlsv" : !at("a6") ? null : trunk[trunk.length - 1] === wc ? trunk[trunk.length - 2] : trunk[trunk.length - 1];
  all.forEach((c) => { if (c.id === mainAt) c.bookmarks = [{ name: "main", state: "synced" }, ...c.bookmarks]; });

  // Diffs for changes that only list file stats: a few plausible Rust or text lines per file.
  function genFile([status, path, a]) {
    const text = /\.(md|toml|yml)$/.test(path);
    const pool = text
      ? ["# tidewatch", "", "Tide heights for your station.", "1. Plug in the level sensor.", "2. `STATION=Hanko cargo run`"]
      : ["pub fn next_hours(table: &TideTable, from: u32, count: u32) -> Forecast {", "    let hours = (0..count).map(|h| table.height_at(from + h)).collect();", "    Forecast { hours }", "}", "", "/// One cached forecast per station, dropped after an hour."];
    const lines = Array.from({ length: Math.min(a, pool.length) }, (_, i) => "+" + pool[i]);
    return { path, status, hunks: [{ oldStart: status === "A" ? 0 : 12, newStart: status === "A" ? 1 : 12, ctx: "", lines }] };
  }
  let hseq = 0;
  all.forEach((c) => {
    if (!c.files) c.files = (c.stat || []).map(genFile);
    c.files = c.files.map((file) => ({ ...file, hunks: file.hunks.map((hunk) => ({ ...hunk, id: "h" + (++hseq) })) }));
    delete c.stat;
  });

  const HOME_TREE = [
    { id: "p_tidewatch", kind: "project", name: "tidewatch", path: "~/code/tidewatch", status: "dirty", branch: "main", ahead: 0, behind: 0, lastOpened: "now" },
  ];
  const REVSETS = [
    { id: "default", cmd: "jj log", desc: "Default revset — your mutable changes plus trunk context" },
    { id: "all", cmd: "jj log -r 'all()'", desc: "Every visible commit, incl. immutable history and untracked remotes" },
  ];
  const OPS = [{ cmd: "git init --colocate", when: "now" }];
  const pad = (n) => String(n).padStart(2, "0");
  const clock = new Date(2026, 9, 5, 0, Math.round(now));
  const iso = `${clock.getFullYear()}-${pad(clock.getMonth() + 1)}-${pad(clock.getDate())}T${pad(clock.getHours())}:${pad(clock.getMinutes())}`;

  window.ZK_STEPS = STEPS;
  // What the film needs to know about the story besides the cards: the week each change belongs to.
  window.ZK_WEEKS = Object.fromEntries(STORY.map((row) => [row[3].id, Math.floor(row[1] / 7) + 1]));
  window.ZK_DATA = { me: ME, email: "mika@tidewatch.example", now: iso, changes: all, wc, HOME_TREE, activeProjectId: "p_tidewatch", REVSETS, CONFIGS: [], OPS, opCount: step + 1 };
})();
