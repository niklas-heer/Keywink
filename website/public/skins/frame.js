// Drives one skin with the sample shortcuts. engine.js is the file the app ships.
import { config, lookup } from "/shortcuts.mjs";

const skin = globalThis.KeywinkSkin;
const root = config("mac");
const kinds = { group: "Group", application: "Application", url: "Link", folder: "Folder", text: "Text" };
let path = "";
let timer;

// A frame is only see-through while both pages use the same color scheme.
function theme() {
  document.documentElement.style.colorScheme = parent.document.documentElement.dataset.theme ?? "light";
}
theme();
parent.addEventListener("themechange", theme);

const tell = (notice) => parent.postMessage({ notice }, location.origin);

function draw() {
  clearTimeout(timer);
  const groups = [...path].map((key, index) => ({ key, label: lookup(root, path.slice(0, index + 1)).label }));
  skin.render({
    state: "open", path: groups, sequence: ["✦ W", ...path], lastKey: path.at(-1) ?? null, app: "Finder",
    items: lookup(root, path).actions.map((item) => ({
      key: item.key, glyph: item.key, label: item.label, type: item.type, detail: kinds[item.type],
    })),
  });
}

function close(notice) {
  skin.setState("closing");
  tell(notice);
  path = "";
  clearTimeout(timer);
  timer = setTimeout(() => { skin.setState("closed"); draw(); }, 1100);
}

function press(key) {
  const item = lookup(root, path + key);
  if (!item) {
    skin.reject();
    tell("No shortcut on " + key.toUpperCase() + ".");
  } else if (item.actions) {
    path += key;
    draw();
    tell(item.label + " · Backspace goes up one level.");
  } else {
    close([...path, key].join(" › ").toUpperCase() + " · " + item.label);
  }
}

function back() {
  path = path.slice(0, -1);
  draw();
}

skin.start((message) => {
  if (message.choose) press(message.choose);
  else if (message.back) back();
  else close("Closed.");
});
addEventListener("keydown", (event) => {
  if (event.altKey || event.metaKey || event.ctrlKey || event.repeat) return;
  if (event.key === "Backspace") back();
  else if (event.key === "Escape") close("Closed.");
  else if (/^[a-z]$/i.test(event.key)) press(event.key.toLowerCase());
  else return;
  event.preventDefault();
});
draw();
document.documentElement.dataset.ready = "";
