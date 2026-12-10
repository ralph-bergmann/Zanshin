// Paste into the Browser pane's javascript_tool on the design-system-preview page (http://localhost:8767/).
// Compiles every source file the bundle carries with Babel 7.29.0 (the version the design prototype loads) the way the
// bundle was built — imports dropped, imported names read from __ds_scope, `export` removed and the exports assigned to
// __ds_scope — and compares each result with its block in _ds_bundle.js after a whitespace/escape-neutral re-print.
// Set window.DS_FIX = true before running to replace every differing block with its compiled source and POST the new
// bundle to bundle_receive.ts (127.0.0.1:8791), which must be listening by then.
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
const report = []; let next = bundleText; let differing = 0;
for (const p of Object.keys(blocks)) {
  const c = compile(await (await fetch('/' + p, { cache: 'no-store' })).text(), p);
  const b = blocks[p];
  if (c === b) { report.push('identical  ' + p); continue; }
  if (reprint(c) === reprint(b)) { report.push('equivalent ' + p + ' (whitespace or string escapes only)'); continue; }
  differing++;
  report.push('DIFFERS    ' + p);
  if (window.DS_FIX) next = next.replace('\n// ' + p + '\ntry { (() => {\n' + b + '\n})(); }', () => '\n// ' + p + '\ntry { (() => {\n' + c + '\n})(); }');
}
report.push('blocks ' + Object.keys(blocks).length + ', differing ' + differing);
if (window.DS_FIX && next !== bundleText) {
  let posted = 'not posted';
  for (let i = 0; i < 60; i++) { try { const r = await fetch('http://127.0.0.1:8791/', { method: 'POST', body: next }); posted = r.status + ' ' + await r.text(); break; } catch { await new Promise((r) => setTimeout(r, 1000)); } }
  report.push('POST: ' + posted);
}
return report.join('\n');
})()
