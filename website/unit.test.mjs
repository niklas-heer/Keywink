import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import test from "node:test";
import { fileURLToPath } from "node:url";
import worker from "./worker.mjs";
import { changelog, parse } from "./changelog.mjs";
import { config, lookup } from "./public/shortcuts.mjs";
const at = (path) => fileURLToPath(new URL(path, import.meta.url));

test("only fixed, empty, same-origin POSTs reach the private counters", async () => {
  const origin = "https://keywink.nheer.io";
  const calls = [];
  const limits = [];
  const env = {
    COUNTERS: { record: async (action) => calls.push(action) > 0 },
    EVENT_LIMIT: { limit: async ({ key }) => ({ success: limits.push(key) > 0 }) },
  };
  const send = async (action, headers = {}, options = {}) =>
    (
      await worker.fetch(
        new Request((options.origin ?? origin) + "/_events/" + action, {
          method: "POST",
          headers: { Origin: origin, "Sec-Fetch-Site": "same-origin", "X-Site-Event": "1", ...headers },
          ...options,
        }),
        env,
      )
    ).status;
  for (const headers of [
    { DNT: "1" },
    { "Sec-GPC": "1" },
    { Origin: "https://example.org" },
    { "Sec-Fetch-Site": "same-site" },
    { "User-Agent": "HeadlessChrome" },
    { "User-Agent": "Googlebot/2.1" },
    { "X-Site-Event": "0" },
  ])
    assert.equal(await send("view", headers), 204);
  assert.equal(await send("launch", {}, { body: "private text" }), 204);
  assert.equal(await send("view", {}, { origin: "https://keywink.example.workers.dev" }), 204);
  assert.equal(await send("view?task=test"), 404);
  for (const action of ["other", "edit/1", "", "constructor"]) assert.equal(await send(action), 404);
  assert.equal(await send("view", {}, { method: "GET" }), 405);
  assert.deepEqual([calls, limits], [[], []]);
  const actions = ["view", "launch", "switch", "install-mac", "install-linux", "github", "omarchy"];
  for (const action of actions) assert.equal(await send(action), 204);
  assert.deepEqual([calls, limits], [actions, actions]);
  env.EVENT_LIMIT.limit = async () => ({ success: false });
  assert.equal(await send("view"), 204);
  assert.deepEqual(calls, actions);
  env.EVENT_LIMIT.limit = async () => {
    throw Error("unavailable");
  };
  assert.equal(await send("view"), 503);
});

test("the production configuration needs a Worker name and keeps it out of Git", () => {
  const file = at(".wrangler/production.json");
  const kept = existsSync(file) ? readFileSync(file) : null;
  const configure = (name) => spawnSync(process.execPath, [at("config.mjs")], { env: { ...process.env, COUNTER_SERVICE: name } }).status;
  try {
    assert.notEqual(configure(""), 0);
    assert.notEqual(configure("https://example.org"), 0);
    assert.equal(configure("example-counters"), 0);
    const config = JSON.parse(readFileSync(file, "utf8"));
    assert.deepEqual(config.services, [{ binding: "COUNTERS", service: "example-counters", entrypoint: "KeywinkMetrics" }]);
    assert.equal(config.name, "keywink");
    assert.equal(config.main, "../worker.mjs");
    assert.equal(config.assets.directory, "../dist");
    assert.deepEqual(config.ratelimits, [{ name: "EVENT_LIMIT", namespace_id: "16122082", simple: { limit: 120, period: 60 } }]);
    assert.deepEqual([config.workers_dev, config.preview_urls], [false, false]);
    assert.deepEqual(config.routes, [{ pattern: "keywink.nheer.io", custom_domain: true }]);
    assert.equal(spawnSync("git", ["check-ignore", "-q", file], { cwd: at("..") }).status, 0);
  } finally {
    if (kept) writeFileSync(file, kept, { mode: 0o600 });
    else rmSync(file, { force: true });
  }
});

test("both downloads map the same keys to the same actions", () => {
  const paths = {
    ot: "Terminal", od: "Documents", op: "Pictures", se: "Email address",
    sg: "Greeting", sr: "Reply", d: "Downloads", p: "Projects",
  };
  for (const desktop of ["mac", "linux"]) {
    const file = JSON.parse(readFileSync(at("dist/keywink-" + desktop + ".json"), "utf8"));
    assert.deepEqual(file, config(desktop));
    for (const [path, name] of Object.entries(paths))
      assert.equal(lookup(file, path).label, name);
    assert.equal(lookup(file, "ot").value,
      desktop === "mac" ? "/System/Applications/Utilities/Terminal.app" : "xdg-terminal-exec");
    assert.equal(lookup(file, "se").value, "hello@example.com");
    for (const path of ["x", "otx", "so", "toString"]) assert.equal(lookup(file, path), undefined);
  }
  const linux = config("linux");
  lookup(linux, "ot").value = lookup(config("mac"), "ot").value;
  assert.deepEqual(linux, config("mac"));
});

test("the changelog renders safely and refuses unknown headings", () => {
  const entries = parse("# Changelog\n\n## Next\n\nSoon.\n\n## 1.2.3 (2026-01-02)\n\n### New\n\n- **Bold** `a < b`\n- [Link](https://example.com/)\n");
  assert.deepEqual(entries.map(({ version, date }) => [version, date]), [[null, null], ["1.2.3", "2026-01-02"]]);
  const html = changelog(entries);
  assert.match(html, /Next version<\/h2><p>Not released yet/);
  assert.match(html, /<time datetime="2026-01-02">January 2, 2026<\/time>/);
  assert.match(html, /<li><strong>Bold<\/strong> <code>a &lt; b<\/code><\/li><li><a href="https:\/\/example.com\/">Link<\/a><\/li>/);
  assert.throws(() => parse("## Someday\n"), /unexpected heading/);
  assert.throws(() => parse("## 1.2.3\n"), /unexpected heading/);
});

test("the site runs the app's own skin engine", () => {
  assert.equal(readFileSync(at("dist/skins/engine.js"), "utf8"), readFileSync(at("../Keywink/Skins/engine.js"), "utf8"));
  for (const skin of ["amplitude", "cable-car", "keycaps", "phosphor"]) {
    const page = readFileSync(at("dist/skins/" + skin + "/index.html"), "utf8");
    assert.doesNotMatch(page, / style=| on[a-z]+=/, "the content security policy would block it");
  }
});
