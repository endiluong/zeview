#!/usr/bin/env node
// Check that headless Chromium actually draws frames on this machine.
//
// Usage (from the project folder, so its own Playwright is used):
//   node zeview-browser-check.cjs [--args "--disable-gpu --disable-software-rasterizer"]
//
// Launches Chromium three times with the given args and waits for one
// requestAnimationFrame callback in each. Under WSL, Chromium can install
// and start fine yet never fire a frame, which makes every Playwright click
// hang waiting for the element to be "stable". Prints one line:
//   frames=3/3 args="..."   and exits 0 when every launch drew a frame.
"use strict";

function loadPlaywright() {
  for (const name of ["playwright", "@playwright/test", "playwright-core"]) {
    try {
      return require(require.resolve(name, { paths: [process.cwd()] }));
    } catch (_) {}
  }
  try {
    return require("playwright");
  } catch (_) {}
  console.error("zeview-browser-check: Playwright not found from " + process.cwd() + ". Run `npm i -D playwright` or `npx playwright install chromium` in the project first.");
  process.exit(2);
}

async function main() {
  const i = process.argv.indexOf("--args");
  const argString = i > 0 ? process.argv[i + 1] || "" : "";
  const args = argString.split(/\s+/).filter(Boolean);
  const { chromium } = loadPlaywright();
  let ok = 0;
  const tries = 3;
  for (let n = 0; n < tries; n++) {
    let browser;
    try {
      browser = await chromium.launch({ headless: true, args });
      const page = await browser.newPage();
      await page.setContent("<p>zeview frame check</p>");
      const drew = await Promise.race([
        page.evaluate(() => new Promise((r) => requestAnimationFrame(() => r(true)))),
        new Promise((r) => setTimeout(() => r(false), 5000)),
      ]);
      if (drew) ok++;
    } catch (e) {
      console.error("launch " + (n + 1) + " failed: " + e.message.split("\n")[0]);
    } finally {
      if (browser) await browser.close().catch(() => {});
    }
  }
  console.log("frames=" + ok + "/" + tries + ' args="' + args.join(" ") + '"');
  process.exit(ok === tries ? 0 : 1);
}

main();
