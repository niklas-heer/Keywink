const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { chromium, webkit } = require("playwright");

const origin = "https://keywink.nheer.io";
const live = process.argv.includes("--live");
const policy = fs.readFileSync(path.join(__dirname, "public/_headers"), "utf8")
  .match(/Content-Security-Policy: (.*)/)[1];
const errors = [];

async function open(browser, options, mode, address = "/#demo") {
  const page = await browser.newPage({ reducedMotion: "reduce", ...options });
  page.setDefaultTimeout(5000);
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("request", (r) => {
    const url = new URL(r.url());
    if (url.origin !== origin || url.pathname.startsWith("/_events/")) errors.push(url.pathname);
  });
  if (live) {
    await page.route("**/_events/**", route => route.abort());
  } else {
    // All non-static requests are errors, including any real counter calls.
    await page.route("**/*", (route) => {
      const url = new URL(route.request().url());
      if (url.origin !== origin || url.pathname.startsWith("/_events/")) return route.abort();
      const file = path.join(__dirname, "dist", url.pathname.replace(/\/$/, "/index.html"));
      return route.fulfill({ path: file, headers: { "content-security-policy": policy } });
    });
  }
  if (mode) await page.addInitScript((mode) => {
    Object.defineProperties(navigator, {
      webdriver: { value: mode === "automated" },
      doNotTrack: { value: mode === "dnt" ? "1" : "0" },
      globalPrivacyControl: { value: mode === "gpc" },
    });
    if (mode === "hidden") Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true });
    window.sent = [];
    window.fetch = (url, init) => {
      window.sent.push([url, init]);
      return Promise.reject(Error("Offline"));
    };
    document.addEventListener("click", (e) => { if (e.target.closest("a")) e.preventDefault(); });
  }, mode);
  const response = await page.goto(origin + address);
  assert.equal(response.status(), 200);
  assert.equal(response.headers()["content-security-policy"], policy);
  if (live) {
    assert.equal(response.headers()["referrer-policy"], "no-referrer");
    assert.equal(response.headers()["x-frame-options"], undefined);
    assert.equal(response.headers()["set-cookie"], undefined);
  }
  if (address === "/#demo") await page.waitForSelector("[data-key=o]");
  return page;
}

async function accessibility(page) {
  await page.evaluate(fs.readFileSync(require.resolve("axe-core/axe.min.js"), "utf8"));
  const issues = await page.evaluate(async () =>
    (await window.axe.run()).violations.map((v) => [v.id, v.nodes.map((n) => n.target)]));
  assert.deepEqual(issues, []);
}

async function desktop(browser) {
  const page = await open(browser, { viewport: { width: 1440, height: 900 } });
  assert.equal(await page.locator("link[rel=canonical]").getAttribute("href"), origin + "/");
  for (const href of ["https://nheer.io/?v=1", "https://github.com/niklas-heer/Keywink",
    "https://github.com/niklas-heer/omarchy-keywink", "https://github.com/niklas-heer/Keywink/releases/latest"])
    assert.ok(await page.locator('a[href="' + href + '"]').count(), href);
  assert.equal(await page.locator("#items button").count(), 4);
  await accessibility(page);
  assert.equal(await page.locator("#demo").evaluate(el => getComputedStyle(el).outlineStyle), "none");
  await page.keyboard.type("ot");
  assert.match(await page.innerText("#window"), /Terminal/);
  await page.keyboard.press("Enter");
  await page.keyboard.press("o");
  assert.match(await page.innerText("#group"), /Open/);
  await page.keyboard.press("x");
  assert.match(await page.innerText("#notice"), /No shortcut/);
  await page.keyboard.press("Backspace");
  assert.equal(await page.locator("#items button").count(), 4);
  for (const key of ["ArrowDown", "Enter", "ArrowDown", "Enter"]) await page.keyboard.press(key);
  assert.match(await page.innerText("#window"), /\/Users\/robin/);
  await accessibility(page);
  await page.keyboard.type("se");
  assert.match(await page.innerText("#window"), /New draft\s+hello@example.com/);
  await page.keyboard.press("Enter");
  await page.keyboard.press("Escape");
  assert.ok(await page.isHidden("#guide"));
  await page.keyboard.press("Enter");
  assert.ok(await page.isVisible("#guide"));
  await page.keyboard.press("s");
  await page.click("[data-os=linux]");
  assert.match(await page.innerText("#group"), /Snippets/);
  await accessibility(page);
  await page.keyboard.press("e");
  assert.match(await page.innerText("#window"), /Ready to paste\s+hello@example.com/);
  await accessibility(page);
  await page.click("#reset");
  await page.focus("header .brand");
  await page.keyboard.press("o");
  assert.equal(await page.innerText("#group"), "");
  await page.focus(".screen");
  for (const [path, result] of Object.entries({
    d: "map.pdf", p: "nheer.io", ot: "/home/robin", od: "gear.pdf",
    op: "lake.png", sg: "Hello, Robin!", sr: "See you at the trailhead.",
  })) {
    await page.keyboard.type(path);
    assert.ok((await page.innerText("#window")).includes(result), path);
    await page.click("#reopen");
  }
  await page.click("#try-snippet");
  await page.keyboard.type("se");
  assert.match(await page.innerText("#window"), /hello@example.com/);
  for (const width of [320, 360, 390, 430, 541, 744, 800, 801, 960, 1024, 1440, 1920]) {
    await page.setViewportSize({ width, height: 900 });
    for (const target of ["#reset", "[data-key=s]", "[data-key=e]", "[data-os=mac]",
      "#first", "#second", "[data-os=linux]"]) {
      await page.click(target);
      const overflow = await page.evaluate(() => Array.from(document.querySelectorAll(
        "body, .intro, .screen, .stage, #guide, #window, .command, .example, .installs, .split, footer",
      )).filter((el) => el.scrollWidth > el.clientWidth + 1).map((el) => el.id || el.className || el.nodeName));
      assert.deepEqual(overflow, [], width + " " + target + " " + overflow);
    }
  }
  if (live) {
    assert.equal((await page.request.get(origin + "/unknown-page/")).status(), 404);
    for (const os of ["mac", "linux"]) {
      const file = "keywink-" + os + ".json";
      const response = await page.request.get(origin + "/" + file);
      assert.deepEqual(await response.json(), JSON.parse(fs.readFileSync(path.join(__dirname, "dist", file))));
    }
  }
  assert.deepEqual(await page.context().cookies(), []);
  await page.close();
}

async function themes(browser) {
  const theme = (page) => page.evaluate(() => document.documentElement.dataset.theme);
  const paper = (page) => page.evaluate(() => getComputedStyle(document.documentElement).backgroundColor);
  for (const system of ["light", "dark"]) {
    const other = system === "light" ? "dark" : "light";
    for (const address of ["/#demo", "/changelog/"]) {
      const page = await open(browser, { colorScheme: system, viewport: { width: 1280, height: 900 } }, undefined, address);
      assert.equal(await theme(page), system);
      const first = await paper(page);
      await accessibility(page);
      await page.click("#theme");
      assert.equal(await theme(page), other);
      assert.notEqual(await paper(page), first);
      await accessibility(page);
      await page.reload();
      assert.equal(await theme(page), other, "the choice is remembered");
      await page.click("#theme");
      assert.equal(await page.evaluate(() => localStorage.length), 0, "back to following the system");
      await page.emulateMedia({ colorScheme: other });
      await page.waitForFunction((other) => document.documentElement.dataset.theme === other, other);
      await page.close();
    }
  }
}

async function changelog(browser) {
  const page = await open(browser, { viewport: { width: 1280, height: 900 } }, undefined, "/changelog/");
  assert.ok(await page.locator("#v0\\.1\\.0 a[href$='/releases/tag/v0.1.0']").count());
  assert.ok(await page.locator(".release li strong").count() > 10);
  assert.doesNotMatch(await page.innerText("main"), /\*\*|`|\]\(/);
  for (const width of [320, 390, 800, 1280]) {
    await page.setViewportSize({ width, height: 900 });
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), "changelog " + width);
  }
  await page.close();
}

async function skins(browser) {
  const page = await open(browser, { viewport: { width: 1280, height: 900 } });
  await page.locator("#skins").scrollIntoViewIfNeeded();
  const frame = page.frameLocator("#skin-stage iframe");
  const notice = (text) => page.locator("#skin-notice", { hasText: text }).waitFor();
  const names = await page.locator("[data-skin]").allInnerTexts();
  assert.deepEqual(names, ["Amplitude", "Cable Car", "Phosphor", "Keycaps"]);
  for (const name of names) {
    const slug = name.toLowerCase().replace(" ", "-");
    await page.click('[data-skin="' + slug + '"]');
    await page.waitForFunction((slug) => {
      const page = document.querySelector("#skin-stage iframe").contentDocument;
      return page?.location.pathname === "/skins/" + slug + "/" && page.documentElement?.dataset.ready !== undefined;
    }, slug);
    await frame.locator('[data-key="o"]').first().click();
    await notice("Open · Backspace");
    await page.keyboard.press("t");
    await notice("O › T · Terminal");
    await frame.locator('[data-key="s"]').first().waitFor();
    await page.keyboard.press("x");
    await notice("No shortcut on X");
    for (const width of [320, 390, 800, 1280]) {
      await page.setViewportSize({ width, height: 900 });
      await page.waitForFunction((width) => {
        const stage = document.querySelector("#skin-stage").getBoundingClientRect();
        const skin = document.querySelector("#skin-stage iframe").getBoundingClientRect();
        return innerWidth === width && document.documentElement.scrollWidth <= innerWidth
          && skin.width <= stage.width + 1 && skin.height <= stage.height + 1;
      }, width).catch(() => assert.fail(name + " does not fit at " + width));
    }
  }
  await page.close();
}

async function touch(browser) {
  const page = await open(browser, { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
  await page.tap("#first");
  await page.tap("#second");
  assert.match(await page.innerText("#window"), /Terminal/);
  await page.tap("#first");
  await page.tap("#second");
  assert.match(await page.innerText("#window"), /New draft/);
  await page.tap("[data-os=linux]");
  await page.tap("[data-key=o]");
  await page.tap("#back");
  await page.tap("[data-key=s]");
  await page.tap("[data-key=e]");
  assert.match(await page.innerText("#window"), /Clipboard/);
  await page.tap("#reopen");
  await page.tap("#dismiss");
  assert.ok(await page.isHidden("#guide"));
  await page.tap("#reset");
  assert.ok(await page.isVisible("#guide"));
  await page.close();
}

async function privacy(browser) {
  for (const mode of ["normal", "automated", "dnt", "gpc", "hidden"]) {
    const page = await open(browser, {}, mode);
    if (mode === "hidden") {
      assert.deepEqual(await page.evaluate(() => window.sent), []);
      await page.evaluate(() => {
        delete document.visibilityState;
        document.dispatchEvent(new Event("visibilitychange"));
      });
    }
    await page.evaluate(() => Object.defineProperty(navigator, "clipboard",
      { value: { writeText: async (value) => { window.copiedCommand = value; } } }));
    for (const desktop of ["linux", "mac"]) {
      await page.click("[data-key=s]");
      await page.click("[data-key=e]");
      await page.click("[data-os=" + desktop + "]");
    }
    assert.equal(await page.evaluate(() => window.copiedCommand), undefined);
    for (const os of ["mac", "linux"]) {
      const button = "[data-copy=install-" + os + "]";
      await page.click(button);
      assert.equal(await page.evaluate(() => window.copiedCommand),
        await page.locator(button).evaluate(el => el.previousElementSibling.textContent));
    }
    await page.evaluate(() => { navigator.clipboard.writeText = async () => { throw Error("blocked"); }; });
    await page.click("[data-copy=install-mac]");
    assert.equal(await page.evaluate(() => getSelection().toString()), await page.locator(".command code").first().textContent());
    for (const event of ["install-mac", "github", "omarchy"]) await page.click("[data-event=" + event + "]");
    const expected = ["normal", "hidden"].includes(mode)
      ? ["view", "launch", "switch", "install-mac", "install-linux", "github", "omarchy"] : [];
    assert.deepEqual(await page.evaluate(() => window.sent), expected.map((name) => ["/_events/" + name, {
      method: "POST", headers: { "X-Site-Event": "1" }, keepalive: true,
      credentials: "omit", referrerPolicy: "no-referrer", redirect: "error",
    }]));
    await page.close();
  }
}

async function check(engine) {
  const browser = await engine.launch();
  try {
    const checks = [touch, skins];
    if (engine === chromium) checks.push(desktop, themes, changelog, ...(live ? [] : [privacy]));
    await Promise.all(checks.map((run) => run(browser)));
  } finally { await browser.close(); }
  console.log(engine.name(), live ? "live" : "local", "passed");
}

Promise.all([chromium, webkit].map(check))
  .then(() => assert.deepEqual(errors, []))
  .catch((e) => { console.error(e); process.exitCode = 1; });
