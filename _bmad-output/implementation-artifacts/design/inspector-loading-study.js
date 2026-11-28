/* Inspector loading study (2026-11-28): the skeleton the inspector shows while `jj show` reads a big change.
   Ralph chose the skeleton (A) over the Nami waves (B, C) the same day; this page now shows A only, following the
   file list (flat / tree) and the diff layout (unified / side by side), in a wide and a narrow inspector. */
(function () {
  const DELAY_SKELETON = 150; // --delay-skeleton
  const INDENT = 14; // the tree's indent per level (inspector_file_row.dart)

  const BOARDS = [
    { title: 'Wide inspector', text: 'Files beside the diff.', narrow: false },
    { title: 'Narrow inspector', text: 'Files above the diff.', narrow: true },
  ];

  // Loaded content
  const FLAT = ['main.dart', 'router.dart', 'api.dart', 'client.dart', 'theme.dart', 'CHANGELOG.md', 'pubspec.lock', 'release.sh'];
  const TREE = [[0, 'packages', 1], [1, 'app/lib', 1], [2, 'main.dart'], [2, 'router.dart'], [1, 'core/lib', 1], [2, 'api.dart'], [2, 'client.dart'], [1, 'ui/lib', 1], [2, 'theme.dart'], [0, 'docs', 1], [1, 'CHANGELOG.md'], [0, 'pubspec.lock']];
  const CODE = [
    ['', '  final router = GoRouter('], ['', '    initialLocation: \'/\','], ['rem', '    routes: legacyRoutes,'], ['add', '    routes: <RouteBase>['], ['add', '      ShellRoute(builder: _shell, routes: appRoutes),'], ['add', '    ],'], ['', '    errorBuilder: _notFound,'], ['', '  );'], ['', ''], ['', '  Widget _shell(BuildContext context, GoRouterState state, Widget child) {'], ['rem', '    return Scaffold(body: child);'], ['add', '    return AppShell(location: state.uri.path, child: child);'], ['', '  }'],
  ];

  // Skeleton shapes: [depth, width %, folder?]
  const SK_FLAT = [62, 44, 71, 38, 55, 48, 66, 41, 58, 35, 69, 50].map((w) => [0, w, false]);
  const SK_TREE = [[0, 34, true], [1, 28, true], [2, 52, false], [2, 44, false], [2, 60, false], [1, 30, true], [2, 48, false], [2, 38, false], [1, 26, true], [2, 56, false], [0, 22, true], [1, 46, false]];
  // [indent, width %]; null = blank line between hunks
  const SK_LINES = [[0, 54], [1, 38], [1, 46], [1, 62], [2, 70], [1, 22], [1, 40], [0, 12], null, [0, 76], [1, 44], [1, 60], [0, 8], null, [0, 50], [1, 66]];
  // side by side: [left, right]; a side null = empty (added / removed only)
  const SK_PAIRS = [[[0, 54], [0, 54]], [[1, 38], [1, 38]], [[1, 46], [1, 58]], [null, [1, 62]], [null, [2, 70]], [[1, 22], [1, 22]], [[1, 40], [1, 40]], [[0, 12], [0, 12]], null, [[0, 76], [0, 76]], [[1, 44], null], [null, [1, 60]], [[0, 8], [0, 8]], null, [[0, 50], [0, 50]], [[1, 66], [1, 66]]];

  const S = { tree: false, sbs: false };
  const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
  const bar = (style) => '<span class="ild-skel" style="' + style + '"></span>';

  function head() {
    const h = el('div', 'ild-head');
    h.appendChild(el('div', 'ild-subj', 'Merged PR 11274: Main'));
    h.appendChild(el('div', 'ild-ids', '<span><b>qz</b>kmnvtr</span><span><b>7c</b>41e0a9</span><span>Ralph Bergmann · 2 hours ago</span>'));
    h.appendChild(el('div', 'ild-acts', '<span>Edit</span><span>New</span><span>Squash</span><span>Describe</span>'));
    return h;
  }

  function skeletonFiles() {
    const f = el('div', 'ild-files');
    f.appendChild(el('div', 'ild-fhead', '<b>Changes</b>' + bar('width:54px;align-self:center')));
    (S.tree ? SK_TREE : SK_FLAT).forEach(([depth, w, folder]) => {
      const r = el('div', 'ild-srow');
      r.style.paddingLeft = 8 + depth * INDENT + 'px';
      // A folder row: its glyph and a shorter name, no stat on the right; a file row keeps the stat.
      r.innerHTML = bar(folder ? 'width:14px;height:12px;border-radius:3px' : '') + '<span class="ild-mid">' + bar('width:' + w + '%') + '</span>' + (folder ? '' : bar('width:30px'));
      f.appendChild(r);
    });
    return f;
  }
  const codeBar = (ln) => ln ? bar('width:16px;margin:0 12px') + bar('margin-left:' + ln[0] * 16 + 'px;width:' + ln[1] + '%') : '';
  function skeletonDiff() {
    const d = el('div', 'ild-diff');
    d.appendChild(el('div', 'ild-dhead', bar('width:42%')));
    const code = el('div', 'ild-code' + (S.sbs ? ' sbs' : ''));
    if (S.sbs) {
      SK_PAIRS.forEach((pair) => {
        const r = el('div', 'ild-pair');
        r.appendChild(el('div', 'ild-sln', pair ? codeBar(pair[0]) : ''));
        r.appendChild(el('div', 'ild-sln', pair ? codeBar(pair[1]) : ''));
        code.appendChild(r);
      });
    } else {
      SK_LINES.forEach((ln) => code.appendChild(el('div', 'ild-sln', codeBar(ln))));
    }
    d.appendChild(code);
    return d;
  }

  const folderGlyph = '<svg width="14" height="14" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><path d="M2 4.5h4l1.5 1.5H14v6.5H2z"/></svg>';
  function loadedFiles() {
    const f = el('div', 'ild-files');
    f.appendChild(el('div', 'ild-fhead', '<b>Changes</b><span>1460 files</span>'));
    if (S.tree) {
      TREE.forEach(([depth, name, folder]) => { const r = el('div', 'ild-row' + (name === 'router.dart' ? ' on' : ''), (folder ? folderGlyph : '<i></i>') + name); r.style.paddingLeft = 8 + depth * INDENT + 'px'; f.appendChild(r); });
    } else {
      FLAT.forEach((p, i) => f.appendChild(el('div', 'ild-row' + (i === 1 ? ' on' : ''), '<i></i>' + p)));
    }
    return f;
  }
  const esc = (t) => t.replace(/</g, '&lt;');
  function loadedDiff() {
    const d = el('div', 'ild-diff');
    d.appendChild(el('div', 'ild-dhead', 'packages/app/lib/src/router.dart'));
    const code = el('div', 'ild-code' + (S.sbs ? ' sbs' : ''));
    if (S.sbs) {
      let l = 41, r = 41;
      for (let i = 0; i < CODE.length; i++) {
        const [k, t] = CODE[i];
        const row = el('div', 'ild-pair');
        if (k === 'rem' && CODE[i + 1] && CODE[i + 1][0] === 'add') {
          row.appendChild(el('div', 'ild-ln rem', '<em>' + l++ + '</em>' + esc(t)));
          row.appendChild(el('div', 'ild-ln add', '<em>' + r++ + '</em>' + esc(CODE[i + 1][1]))); i++;
        } else if (k === 'add') {
          row.appendChild(el('div', 'ild-ln'));
          row.appendChild(el('div', 'ild-ln add', '<em>' + r++ + '</em>' + esc(t)));
        } else {
          row.appendChild(el('div', 'ild-ln', '<em>' + l++ + '</em>' + esc(t)));
          row.appendChild(el('div', 'ild-ln', '<em>' + r++ + '</em>' + esc(t)));
        }
        code.appendChild(row);
      }
    } else {
      let n = 41; CODE.forEach(([k, t]) => code.appendChild(el('div', 'ild-ln' + (k ? ' ' + k : ''), '<em>' + (k === 'rem' ? '' : n++) + '</em>' + esc(t))));
    }
    d.appendChild(code);
    return d;
  }

  const split = (files, diff) => { const s = el('div', 'ild-split'); s.appendChild(files); s.appendChild(el('div', 'ild-divider')); s.appendChild(diff); return s; };

  const timers = [];
  function run() {
    timers.splice(0).forEach(clearTimeout);
    const dur = +document.getElementById('ild-dur').value;
    const root = document.getElementById('ild-boards'); root.innerHTML = '';
    BOARDS.forEach((board) => {
      const b = el('div', 'ild-board' + (board.narrow ? ' is-narrow' : ''));
      b.appendChild(el('div', 'ild-cap', '<b>' + board.title + '</b>' + board.text));
      const ins = el('div', 'isd-ins ild-wait'); ins.appendChild(head());
      const body = split(skeletonFiles(), skeletonDiff()); ins.appendChild(body); b.appendChild(ins); root.appendChild(b);
      timers.push(setTimeout(() => ins.classList.remove('ild-wait'), DELAY_SKELETON));
      timers.push(setTimeout(() => body.replaceWith(split(loadedFiles(), loadedDiff())), dur));
    });
  }

  const toggle = (id, key) => document.getElementById(id).addEventListener('click', (e) => { S[key] = !S[key]; e.target.setAttribute('aria-pressed', String(S[key])); run(); });
  toggle('ild-tree', 'tree');
  toggle('ild-sbs', 'sbs');
  document.getElementById('ild-replay').addEventListener('click', run);
  document.getElementById('ild-dur').addEventListener('change', run);
  document.getElementById('ild-theme').addEventListener('click', (e) => {
    const light = document.documentElement.dataset.theme !== 'light';
    document.documentElement.dataset.theme = light ? 'light' : 'dark'; e.target.textContent = light ? 'Night' : 'Paper'; run();
  });
  document.getElementById('ild-motion').addEventListener('click', (e) => {
    const on = document.documentElement.classList.toggle('reduce'); e.target.setAttribute('aria-pressed', String(on));
  });
  run();
})();
