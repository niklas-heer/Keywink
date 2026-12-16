import { config, lookup } from "./shortcuts.mjs";

const one = (selector) => document.querySelector(selector);
const sent = new Set();

function count(action) {
  if (location.origin !== "https://keywink.nheer.io" ||
      document.visibilityState !== "visible" || navigator.doNotTrack === "1" ||
      navigator.globalPrivacyControl || navigator.webdriver || sent.has(action)) return;
  sent.add(action);
  fetch("/_events/" + action, {
    method: "POST", headers: { "X-Site-Event": "1" }, keepalive: true,
    credentials: "omit", referrerPolicy: "no-referrer", redirect: "error",
  }).catch(() => {});
}

document.addEventListener("visibilitychange", () => count("view"));
count("view");
for (const link of document.querySelectorAll("[data-event]"))
  link.onclick = () => count(link.dataset.event);

for (const button of document.querySelectorAll("[data-copy]")) {
  button.hidden = false;
  button.onclick = async () => {
    const command = button.previousElementSibling;
    try {
      await navigator.clipboard.writeText(command.textContent);
      one("#copy-status").textContent = "Copied the " + (button.dataset.copy === "install-mac" ? "macOS" : "Omarchy") + " command.";
      count(button.dataset.copy);
    } catch {
      const selection = getSelection();
      selection.selectAllChildren(command);
      one("#copy-status").textContent = "The command is selected. Use your device’s Copy action.";
    }
  };
}

const demo = one("#demo");
const screen = one(".screen");
const panel = one("#window");
const guide = one("#guide");
const first = one("#first");
const second = one("#second");
const notice = one("#notice");
const reopen = one("#reopen");
const back = one("#back");
const items = one("#items");
let path = "";
let root = config("mac");
const mac = () => demo.dataset.desktop === "mac";
const platform = () => mac() ? "macOS" : "Omarchy";
const names = { o: "Open", s: "Snippets" };
const pictures = { o: "⊞", s: "≡", d: "↓", p: "◎", ot: "›_", od: "▤", op: "◈", se: "@", sg: "✧", sr: "↩" };

function lesson(group) {
  const snippets = group === "s";
  const a = snippets ? "S" : "O";
  const b = snippets ? "E" : "T";
  first.textContent = a;
  first.setAttribute("aria-label", a + ", " + names[a.toLowerCase()] + " group");
  second.textContent = b;
  second.setAttribute("aria-label", b + ", " + (snippets ? "email address" : "open Terminal"));
  second.setAttribute("aria-disabled", String(path !== group || guide.hidden));
  first.classList.toggle("used", path === group && !guide.hidden);
  one("#prompt").textContent = snippets
    ? "Try S then E for an email address."
    : "Try O then T to open Terminal.";
}

function openGuide(group = "", focus = true) {
  path = group;
  const item = lookup(root, path);
  guide.hidden = false;
  panel.hidden = reopen.hidden = true;
  back.hidden = !path;
  one("#group").textContent = path ? "/ " + item.label : "";
  one("#active").textContent = "Finder";
  items.replaceChildren();
  for (const action of item.actions) {
    const row = document.createElement("button");
    row.dataset.key = action.key;
    row.setAttribute("aria-keyshortcuts", action.key);
    row.innerHTML = '<kbd></kbd><i aria-hidden="true"></i><span></span>';
    row.children[0].textContent = action.key;
    row.children[1].textContent = pictures[path + action.key];
    row.children[2].textContent = action.label;
    if (action.actions) row.insertAdjacentHTML("beforeend", '<b aria-hidden="true">›</b>');
    row.onclick = () => choose(action.key);
    items.append(row);
  }
  lesson(path || "o");
  notice.textContent = path
    ? item.label + " · Backspace goes up one level."
    : platform() + " · Pick a row or press its key.";
  if (focus) screen.focus({ preventScroll: true });
}

function dismiss() {
  path = "";
  panel.hidden = guide.hidden = true;
  reopen.hidden = false;
  one("#active").textContent = "Finder";
  lesson("o");
  notice.textContent = "Guide closed. Press Enter to open it.";
  reopen.focus({ preventScroll: true });
}

// Render only a local preview. Never navigate, run a command or copy a snippet.
function preview(action) {
  guide.hidden = true;
  panel.hidden = reopen.hidden = false;
  panel.dataset.type = action.type;
  panel.innerHTML = '<div class="titlebar"><span></span></div><div class="content"></div>';
  const content = panel.lastElementChild;
  const folders = {
    d: ["map.pdf", "cabin.jpg", "hike.gpx"],
    od: ["route.txt", "gear.pdf", "trip.md"],
    op: ["lake.png", "pines.jpg", "dawn.jpg"],
  };
  let title = action.label;
  let message = "Opened " + title;
  switch (action.type) {
    case "application":
      content.innerHTML = '<span>~</span> $ pwd<br><b></b><br><span>~</span> $ ▋';
      content.querySelector("b").textContent = mac() ? "/Users/robin" : "/home/robin";
      break;
    case "text":
      title = mac() ? "New message" : "Clipboard";
      message = mac() ? "Typed into the draft" : "Copied to the demo clipboard";
      content.innerHTML = '<small></small><strong></strong>';
      content.firstChild.textContent = mac() ? "New draft" : "Ready to paste";
      content.lastChild.textContent = action.value;
      break;
    case "folder":
      for (const name of folders[path]) {
        const file = document.createElement("span");
        file.textContent = name;
        content.append(file);
      }
      break;
    case "url":
      title = new URL(action.value).hostname;
      content.innerHTML = '<strong>Projects</strong><span>Keywink</span><span>Spokn</span><span>Slateyard</span>';
      break;
  }
  panel.querySelector(".titlebar span").textContent = title;
  one("#active").textContent = title;
  notice.textContent = [...path].join(" › ").toUpperCase() + " · " + message;
  lesson(path === "ot" ? "s" : "o");
  reopen.focus({ preventScroll: true });
  count("launch");
}

function choose(key) {
  const action = lookup(root, path + key);
  if (!action) {
    notice.textContent = "No shortcut here. Try " + [...items.children].map((row) => row.dataset.key.toUpperCase()).join(", ") + ".";
    return;
  }
  if (action.actions) openGuide(path + key);
  else {
    path += key;
    preview(action);
  }
}

first.onclick = () => openGuide(first.textContent.toLowerCase());
second.onclick = () => {
  if (second.getAttribute("aria-disabled") === "false") choose(second.textContent.toLowerCase());
  else {
    notice.textContent = "Start with " + first.textContent + " to enter the group.";
    first.focus({ preventScroll: true });
  }
};
back.onclick = () => openGuide(path.slice(0, -1));
one("#dismiss").onclick = dismiss;
one("#reset").onclick = reopen.onclick = () => openGuide();

for (const button of document.querySelectorAll("[data-os]")) {
  button.onclick = () => {
    if (demo.dataset.desktop === button.dataset.os) return;
    demo.dataset.desktop = button.dataset.os;
    root = config(demo.dataset.desktop);
    for (const tab of document.querySelectorAll("[data-os]"))
      tab.setAttribute("aria-pressed", String(tab === button));
    openGuide(guide.hidden ? "" : path);
    count("switch");
  };
}

demo.addEventListener("keydown", (event) => {
  if (event.altKey || event.metaKey || event.ctrlKey || event.isComposing || event.repeat) return;
  const key = event.key;
  if (key === "Escape") {
    dismiss();
  } else if (guide.hidden) {
    if (key === "Enter" && event.target === screen) openGuide();
    else if (!panel.hidden && /^[a-z]$/i.test(key) && lookup(root, key.toLowerCase())) {
      openGuide();
      choose(key.toLowerCase());
    } else return;
  } else if (key === "Backspace") {
    if (path) openGuide(path.slice(0, -1));
  } else if (key === "ArrowDown" || key === "ArrowUp") {
    const rows = [...items.children];
    const index = rows.indexOf(document.activeElement);
    const next = index < 0 ? (key === "ArrowDown" ? 0 : -1) : index + (key === "ArrowDown" ? 1 : -1);
    rows[(next + rows.length) % rows.length].focus({ preventScroll: true });
  } else if (/^[a-z]$/i.test(key)) {
    choose(key.toLowerCase());
  } else return;
  event.preventDefault();
});

openGuide("", false);
demo.classList.add("ready");
if (location.hash === "#demo") demo.focus({ preventScroll: true });
one("#try-snippet").onclick = () => {
  openGuide();
  lesson("s");
};
