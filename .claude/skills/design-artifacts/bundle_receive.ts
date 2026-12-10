// Receives one POST body from the Browser pane and writes it to the design system's _ds_bundle.js, then exits.
// The browser compiles the .jsx sources with Babel (no build tool is installed locally); this only moves the text to disk.
// Run in the foreground right after bundle_check.js with DS_FIX (its page timer keeps posting until this listens):
//   deno run --allow-net=127.0.0.1:8791 --allow-write=<abs path> .claude/skills/design-artifacts/bundle_receive.ts <abs path>
// It exits after one write, or after 3 minutes without one.
const target = Deno.args[0];
if (!target || !target.endsWith("/design_system/_ds_bundle.js")) {
  console.error("usage: ds_receive.ts <abs path to design_system/_ds_bundle.js>");
  Deno.exit(2);
}
const cors = { "access-control-allow-origin": "*", "access-control-allow-methods": "POST, OPTIONS", "access-control-allow-headers": "content-type" };
const ac = new AbortController();
const server = Deno.serve({ hostname: "127.0.0.1", port: 8791, signal: ac.signal, onListen: () => console.log("listening") }, async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return new Response("POST only", { status: 405, headers: cors });
  const text = await req.text();
  if (!text.startsWith("/* @ds-bundle: ") || text.toLowerCase().includes("</script") || text.includes("<!--")) {
    return new Response("refused: not a bundle, or holds </script or <!--", { status: 400, headers: cors });
  }
  await Deno.writeTextFile(target, text);
  console.log(`wrote ${text.length} chars to ${target}`);
  clearTimeout(timeout);
  setTimeout(() => ac.abort(), 100);
  return new Response("ok", { headers: cors });
});
const timeout = setTimeout(() => { console.error("timeout, nothing received"); ac.abort(); }, 180_000);
await server.finished;
