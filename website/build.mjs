import { cpSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { changelog, parse } from "./changelog.mjs";
import { config } from "./public/shortcuts.mjs";

const at = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(at(path), "utf8");
rmSync(at("dist"), { recursive: true, force: true });
cpSync(at("public"), at("dist"), { recursive: true });
for (const file of ["icon.png", "key-guide-dark.png", "social.png"])
  cpSync(at("../docs/images/" + file), at("dist/" + file));
for (const desktop of ["mac", "linux"])
  writeFileSync(at("dist/keywink-" + desktop + ".json"), JSON.stringify(config(desktop), null, 2) + "\n");

// The changelog page. A version without an entry must not reach the site.
const entries = parse(read("../CHANGELOG.md"));
const current = /MARKETING_VERSION = ([\d.]+);/.exec(read("../Keywink.xcodeproj/project.pbxproj"))[1];
if (!entries.some(({ version }) => version === current))
  throw Error("CHANGELOG.md has no entry for the app's version " + current);
const themeIcon = '<svg width="20" height="20" viewBox="0 0 20 20" aria-hidden="true"><circle cx="10" cy="10" r="7.5" fill="none" stroke="currentColor" stroke-width="2"/><path d="M10 2.5a7.5 7.5 0 0 1 0 15z" fill="currentColor"/></svg>';
mkdirSync(at("dist/changelog"));
writeFileSync(at("dist/changelog/index.html"), read("changelog.html")
  .replace("<!--theme-icon-->", themeIcon).replace("<!--entries-->", () => changelog(entries)));

// Skins run with the app's own engine. The site forbids inline styles, so they move to the CSS.
cpSync(at("../Keywink/Skins/engine.js"), at("dist/skins/engine.js"));
const gallery = [];
for (const folder of readdirSync(at("../skins")).filter((name) => name.endsWith(".keywinkskin"))) {
  const source = "../skins/" + folder + "/";
  const skin = JSON.parse(read(source + "skin.json"));
  if (skin.name === "Starter") continue;
  const slug = skin.name.toLowerCase().replaceAll(" ", "-");
  cpSync(at(source), at("dist/skins/" + slug), { recursive: true });
  let css = read(source + "skin.css");
  let count = 0;
  const body = read(source + "skin.html").replace(/ style="([^"]*)"/g, (_, style) => {
    css += "\n[data-style=\"" + ++count + "\"] { " + style + " }";
    return ' data-style="' + count + '"';
  });
  rmSync(at("dist/skins/" + slug + "/skin.html"));
  writeFileSync(at("dist/skins/" + slug + "/skin.css"), css);
  writeFileSync(at("dist/skins/" + slug + "/index.html"), `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="robots" content="noindex">
<title>${skin.name} · Keywink skin</title>
<link rel="stylesheet" href="skin.css">
<script src="/skins/engine.js" defer></script>
<script type="module" src="/skins/frame.js"></script>
<body>${body}</body>
</html>
`);
  gallery.push({ ...skin, slug });
}
const order = ["Amplitude", "Cable Car", "Phosphor", "Keycaps"];
gallery.sort((a, b) => order.indexOf(a.name) - order.indexOf(b.name));
writeFileSync(at("dist/index.html"), read("public/index.html")
  .replace("<!--theme-icon-->", themeIcon)
  // Until the release that contains them is out, the gallery says so.
  .replace("<!--skins-note-->", entries[0].version ? "" : "Skins arrive with the next version. ")
  .replace("<!--skin-buttons-->", gallery.map((skin) =>
    `<button data-skin="${skin.slug}" data-width="${skin.width}" data-height="${skin.height}" data-about="${skin.description}" aria-pressed="false">${skin.name}</button>`).join("\n            ")));

// Both wallpapers share the silhouettes. At night the light shifts to blue.
const wallpaper = read("mountains.svg");
writeFileSync(at("dist/day.svg"), wallpaper.replace(/<g id="night">.*?<\/g>/s, ""));
writeFileSync(at("dist/night.svg"), wallpaper.replace(/<g id="day">.*?<\/g>/s, "")
  .replace("#b37dc1", "#467aab").replace("#f3b3bd", "#7dacc4")
  .replace("#805eb1", "#385790").replace("#51479c", "#274577")
  .replace("#323c7e", "#1a325e").replace("#252864", "#14254a")
  .replace("#191f4c", "#081428"));
console.log("Built Keywink in website/dist");
