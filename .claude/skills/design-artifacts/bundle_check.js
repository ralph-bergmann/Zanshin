// Paste into the Browser pane's javascript_tool on the design-system-preview page (http://localhost:8767/).
// Compiles every source file the bundle carries with Babel 7.29.0 (the version the design prototype loads) the way the
// bundle was built — imports dropped, imported names read from __ds_scope, `export` removed and the exports assigned to
// __ds_scope — and compares each result with its block in _ds_bundle.js after a whitespace/escape-neutral re-print.
// It also compares each source's sha256 (first 12 hex digits) with its `sourceHashes` entry in the header (line 1).
// Set window.DS_FIX = true before running to replace every differing block and stale hash, and to POST the new bundle
// to bundle_receive.ts (127.0.0.1:8791). The POST retries from a page timer for 3 minutes, so the check returns at once
// and the receiver can be started after it; window.DS_POST holds the outcome.
await (async () => {
if (typeof Babel === 'undefined') {
  await new Promise((res, rej) => { const s = document.createElement('script'); s.src = 'https://unpkg.com/@babel/standalone@7.29.0/babel.min.js'; s.integrity = 'sha384-m08KidiNqLdpJqLq95G/LEi8Qvjl/xUYll3QILypMoQ65QorJ9Lvtp2RXYGBFj1y'; s.crossOrigin = 'anonymous'; s.onload = res; s.onerror = rej; document.head.appendChild(s); });
}
const bundleText = await (await fetch('/_ds_bundle.js', { cache: 'no-store' })).text();
const blockRe = /\n\/\/ ([^\n]+)\ntry \{ \(\(\) => \{\n([\s\S]*?)\n\}\)\(\); \} catch \(e\) \{ __ds_ns\.__errors\.push\(\{ path: "([^"]+)"/g;
const blocks = {}; let bm;
while ((bm = blockRe.exec(bundleText))) blocks[bm[1]] = bm[2];
function dsPlugin({ types: t }) {
  return { visitor: { Program: { enter(path, state) {
    state.file.metadata.exportsList = [];
    for (const p of path.get('body')) {
      if (p.isImportDeclaration()) {
        if (p.node.source.value !== 'react') for (const sp of p.get('specifiers')) {
          const imported = sp.node.imported ? sp.node.imported.name : sp.node.local.name;
          for (const r of p.scope.getBinding(sp.node.local.name).referencePaths) {
            if (r.isJSXIdentifier()) r.replaceWith(t.jsxMemberExpression(t.jsxIdentifier('__ds_scope'), t.jsxIdentifier(imported)));
            else r.replaceWith(t.memberExpression(t.identifier('__ds_scope'), t.identifier(imported)));
          }
        }
        p.remove();
      } else if (p.isExportNamedDeclaration() && p.node.declaration) {
        const d = p.node.declaration;
        if (d.id) state.file.metadata.exportsList.push(d.id.name);
        else for (const v of d.declarations) state.file.metadata.exportsList.push(v.id.name);
        p.replaceWith(d);
      }
    }
  } } } };
}
const compile = (src, path) => {
  const r = Babel.transform(src, { filename: path, presets: [['react', {}]], plugins: [dsPlugin], sourceType: 'module' });
  const ex = r.metadata.exportsList;
  return r.code + (ex.length ? '\nObject.assign(__ds_scope, { ' + ex.join(', ') + ' });' : '');
};
function stripRaw() { return { visitor: { StringLiteral(p) { delete p.node.extra; }, NumericLiteral(p) { delete p.node.extra; }, ArrowFunctionExpression(p) { if (p.node.extra) delete p.node.extra.parenthesized; } } }; }
const reprint = (code) => Babel.transform(code, { plugins: [stripRaw], compact: true, comments: true, parserOpts: { allowReturnOutsideFunction: true }, generatorOpts: { jsescOption: { minimal: true } } }).code;
const headerLine = bundleText.slice(0, bundleText.indexOf('\n'));
const hashes = JSON.parse(headerLine.replace(/^\/\* @ds-bundle: /, '').replace(/ \*\/$/, '')).sourceHashes || {};
const sha12 = async (text) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))]
  .map((x) => x.toString(16).padStart(2, '0')).join('').slice(0, 12);
const report = []; let next = bundleText; let differing = 0; let stale = 0;
for (const p of Object.keys(blocks)) {
  const src = await (await fetch('/' + p, { cache: 'no-store' })).text();
  const h = await sha12(src);
  if (hashes[p] !== h) {
    stale++;
    report.push('STALE HASH ' + p + ' (header ' + hashes[p] + ', source ' + h + ')');
    if (window.DS_FIX) next = next.replace('"' + p + '":"' + hashes[p] + '"', () => '"' + p + '":"' + h + '"');
  }
  const c = compile(src, p);
  const b = blocks[p];
  if (c === b) { report.push('identical  ' + p); continue; }
  if (reprint(c) === reprint(b)) { report.push('equivalent ' + p + ' (whitespace or string escapes only)'); continue; }
  differing++;
  report.push('DIFFERS    ' + p);
  if (window.DS_FIX) next = next.replace('\n// ' + p + '\ntry { (() => {\n' + b + '\n})(); }', () => '\n// ' + p + '\ntry { (() => {\n' + c + '\n})(); }');
}
if (window.DS_FIX && next !== bundleText) {
  window.DS_POST = 'pending: start bundle_receive.ts';
  let tries = 0;
  const post = async () => {
    try {
      const r = await fetch('http://127.0.0.1:8791/', { method: 'POST', body: next });
      window.DS_POST = r.status + ' ' + await r.text();
    } catch {
      if (++tries < 180) setTimeout(post, 1000); else window.DS_POST = 'not posted: no receiver within 3 minutes';
    }
  };
  post();
  report.push('POST: retrying from a page timer, see window.DS_POST');
}
report.push('blocks ' + Object.keys(blocks).length + ', differing ' + differing + ', stale hashes ' + stale);
return report.join('\n');
})()
