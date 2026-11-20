// Captures the app states the film shows from the design system's desktop UI kit, with kit/data-tidewatch.js as
// its data. kit/README.md says how to run it.
//
// This is a function for a scripted browser (Playwright's `page`): the film's tooling runs it through the
// Playwright MCP server (`browser_run_code_unsafe` with this file), then saves `window.__zkCapture` of the page
// as kit/states/story.json. The server has no file access, so the two paths below are written out in full.
async (page) => {
  const KIT = "http://127.0.0.1:8767/ui_kits/desktop/index.html";
  const DATA = "/Users/ralph.bergmann/development/projects/privat/Zanshin/stuff/preview-video/kit/data-tidewatch.js";
  const PARK = [1500, 960]; // empty canvas: nothing is hovered there
  const WIDE = 1320; // the inspector's width once the film has dragged it open for the side-by-side diff

  await page.setViewportSize({ width: 1920, height: 1080 });
  await page.unroute("**/ui_kits/desktop/data.js*").catch(() => {});
  await page.route("**/ui_kits/desktop/data.js*", (route) => route.fulfill({ path: DATA, contentType: "application/javascript" }));

  // The kit starts every load in the Free layout with grouped stacks; the film shows Compact, every change a card.
  async function open(step, inspectorWidth = 800) {
    await page.goto(`${KIT}?tw=${step}`);
    await page.evaluate((width) => {
      localStorage.setItem("zk-inspector-w", String(width));
      localStorage.setItem("zk-panel-w", "340");
    }, inspectorWidth);
    await page.goto(`${KIT}?tw=${step}`);
    await page.waitForSelector(".zk-node");
    await page.getByRole("button", { name: "View options" }).click();
    await page.getByRole("radio", { name: "Compact" }).click();
    await page.getByRole("switch", { name: "Group stacks" }).click();
    await page.keyboard.press("Escape");
    await page.mouse.move(...PARK);
    await page.waitForTimeout(450);
  }
  const html = (selector) => page.evaluate((s) => document.querySelector(s)?.outerHTML ?? null, selector);
  const centre = (id) => page.evaluate((change) => {
    const box = document.querySelector(`[data-change="${change}"]`).getBoundingClientRect();
    return [box.left + box.width / 2, box.top + box.height / 2];
  }, id);
  async function inspect(id, file) {
    await page.mouse.click(...(await centre(id)));
    await page.waitForSelector(".zk-ins");
    if (file) await page.locator(".zk-ch-files .zs-file", { hasText: file }).click();
    await page.mouse.move(...PARK);
    await page.waitForTimeout(450);
    return html(".zk-ins");
  }

  const out = { planes: {}, minis: {}, inspectors: {}, drag: {} };
  const steps = await (async () => {
    await open("empty");
    out.weeks = await page.evaluate(() => window.ZK_WEEKS);
    return page.evaluate(() => window.ZK_STEPS);
  })();

  for (const step of steps) {
    await open(step);
    out.planes[step] = await html(".zk-plane");
    out.minis[step] = await html(".zk-mini");

    if (step === "b2") {
      // The window around the graph, taken once: every rule of every style sheet, and the frame without a graph.
      Object.assign(out, await page.evaluate(() => {
        const rules = [];
        const walk = (sheet) => {
          for (const rule of sheet.cssRules) {
            if (rule instanceof CSSImportRule) walk(rule.styleSheet);
            else if (!(rule instanceof CSSFontFaceRule)) rules.push(rule.cssText.replace(/\s*\n\s*/g, " "));
          }
        };
        [...document.styleSheets].forEach(walk);
        const root = document.getElementById("root").cloneNode(true);
        root.querySelector(".zk-plane").replaceWith(Object.assign(document.createElement("div"), { id: "zk-plane-slot" }));
        root.querySelector(".zk-mini").replaceWith(Object.assign(document.createElement("div"), { id: "zk-mini-slot" }));
        return {
          css: rules.join("\n"),
          chrome: root.innerHTML,
          htmlAttrs: [...document.documentElement.attributes].map((a) => `${a.name}="${a.value}"`),
          bodyClass: document.body.className,
        };
      }));

      // Reading a teammate's change.
      out.inspectors.review = await inspect("ortmzqwk");
      out.resize = await html(".zs-resize.is-left");

      // The same change in a wide inspector: its diff side by side, the file marked as viewed, then the next
      // file. `spots` are the controls the film's pointer clicks: [left, top, width, height].
      await open(step, WIDE);
      await inspect("ortmzqwk");
      const spot = (locator) => locator.boundingBox().then((box) => [box.x, box.y, box.width, box.height]);
      const sideBySide = page.locator(".zk-ins").getByRole("radio", { name: "Side by side" });
      const viewed = page.locator(".zk-ins .zs-diff").getByRole("checkbox", { name: /viewed/i });
      const nextFile = page.locator(".zk-ch-files .zs-file", { hasText: "config.rs" });
      out.spots = { wide: WIDE, split: await spot(sideBySide), viewed: await spot(viewed), next: await spot(nextFile) };
      const shot = async (control) => {
        await control.click();
        await page.mouse.move(...PARK);
        await page.waitForTimeout(300);
        return html(".zk-ins");
      };
      out.inspectors.reviewSplit = await shot(sideBySide);
      out.inspectors.reviewViewed = await shot(viewed);
      out.inspectors.reviewNext = await shot(nextFile);

      // Dragging forecast's first change onto main: beside the columns, then onto the card from the side.
      await open(step);
      const from = await centre("kvnwlwlz");
      const to = await centre("xmquvpon");
      await page.mouse.move(...from);
      await page.mouse.down();
      const path = [[from[0] - 60, from[1] - 30], [from[0] - 148, from[1] - 60], [from[0] - 148, to[1] + 70], [to[0] + 90, to[1] + 20], [to[0] + 40, to[1] + 6]];
      for (const [x, y] of path) await page.mouse.move(x, y, { steps: 8 });
      await page.waitForSelector(".zk-dropwrap");
      await page.waitForTimeout(500);
      out.drag = await page.evaluate(() => {
        const rect = (el) => { const b = el.getBoundingClientRect(); return [b.left, b.top, b.width, b.height]; };
        const ghost = document.querySelector(".zk-ghost");
        const menu = document.querySelector(".zk-dropwrap");
        return {
          ghost: ghost.outerHTML, ghostRect: rect(ghost), menu: menu.outerHTML, menuRect: rect(menu),
          rows: [...menu.querySelectorAll(".zs-drop-item")].map((row) => ({ text: row.textContent.trim(), rect: rect(row), on: row.classList.contains("is-on") })),
          marks: [...document.querySelectorAll(".zk-node")].filter((n) => /is-drop|is-drag|is-lift/.test(n.className)).map((n) => [n.dataset.change, n.className]),
        };
      });
      // Releasing on the first row moves the changes; the kit answers with its toast.
      const first = out.drag.rows[0].rect;
      await page.mouse.move(first[0] + first[2] / 2, first[1] + first[3] / 2, { steps: 6 });
      await page.mouse.up();
      await page.waitForSelector(".zk-toast");
      await page.mouse.move(...PARK);
      await page.waitForTimeout(300);
      out.toast = await html(".zk-toast");
    }
    if (step === "edit") {
      out.inspectors.conflict = await inspect("kvnwlwlz", "tide_table.rs");
    }
    if (step === "resolved") {
      out.inspectors.resolved = await inspect("kvnwlwlz", "tide_table.rs");
    }
  }

  await page.evaluate((capture) => { window.__zkCapture = capture; }, out);
  return Object.fromEntries(Object.entries(out).map(([key, value]) => [key, typeof value === "string" ? value.length : value && typeof value === "object" ? Object.keys(value) : value]));
}
