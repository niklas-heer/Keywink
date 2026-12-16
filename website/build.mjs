import { cpSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { config } from "./public/shortcuts.mjs";

const at = (path) => new URL(path, import.meta.url);
rmSync(at("dist"), { recursive: true, force: true });
cpSync(at("public"), at("dist"), { recursive: true });
for (const file of ["icon.png", "key-guide-dark.png"])
  cpSync(at("../docs/images/" + file), at("dist/" + file));
for (const desktop of ["mac", "linux"])
  writeFileSync(at("dist/keywink-" + desktop + ".json"), JSON.stringify(config(desktop), null, 2) + "\n");

// Both wallpapers share the silhouettes. At night the light shifts to blue.
const wallpaper = readFileSync(at("mountains.svg"), "utf8");
writeFileSync(at("dist/day.svg"), wallpaper.replace(/<g id="night">.*?<\/g>/s, ""));
writeFileSync(at("dist/night.svg"), wallpaper.replace(/<g id="day">.*?<\/g>/s, "")
  .replace("#b37dc1", "#467aab").replace("#f3b3bd", "#7dacc4")
  .replace("#805eb1", "#385790").replace("#51479c", "#274577")
  .replace("#323c7e", "#1a325e").replace("#252864", "#14254a")
  .replace("#191f4c", "#081428"));
console.log("Built Keywink in website/dist");
