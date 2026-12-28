// Fills a Keywink skin with the current keys. The app and the website share this file.
// Skins are HTML, CSS, and images only; this is the one script that runs. See docs/skins.md.
(() => {
  const root = document.documentElement;
  let templates = new Map();
  let send = () => {};
  let errorTimer;

  const bound = (scope, name) => scope.querySelectorAll(`[data-kw="${name}"]`);

  function fill(scope, values) {
    for (const [name, value] of Object.entries(values)) {
      const targets = [...bound(scope, name)];
      if (scope.matches?.(`[data-kw="${name}"]`)) targets.push(scope);
      for (const element of targets) {
        if (element.tagName === "IMG") {
          element.hidden = !value;
          if (value) element.src = value;
          else element.removeAttribute("src");
        } else {
          element.textContent = value ?? "";
          element.toggleAttribute("data-empty", !value);
        }
      }
    }
  }

  function describe(element, item, index) {
    if (item) {
      element.dataset.type = item.type;
      element.dataset.key = item.key;
      element.style.setProperty("--i", index);
      element.setAttribute("aria-label", `${item.key}: ${item.label}`);
    } else {
      delete element.dataset.type;
      delete element.dataset.key;
      element.removeAttribute("aria-label");
    }
    fill(element, {
      key: item?.glyph, label: item?.label, icon: item?.icon,
      detail: item?.detail, shortcut: item?.shortcut,
    });
  }

  function start(onMessage) {
    send = onMessage;
    templates = new Map();
    for (const list of bound(document, "items")) {
      const template = list.querySelector("template");
      const row = template?.content.firstElementChild;
      if (row) templates.set(list, row.cloneNode(true));
    }
    document.addEventListener("click", (event) => {
      const target = event.target.closest?.("[data-key], [data-kw=back], [data-kw=close]");
      if (!target) return;
      if (target.dataset.key) send({ choose: target.dataset.key });
      else send({ [target.dataset.kw]: true });
    });
  }

  function render(state) {
    clearTimeout(errorTimer);
    // Notice the closed state first, or the entrance would not play a second time.
    void root.offsetWidth;
    root.dataset.kwState = state.state;
    root.dataset.kwDepth = state.path.length;
    root.dataset.kwGroup = state.path.at(-1)?.key ?? "";
    root.dataset.kwLast = state.lastKey ?? "";
    root.style.setProperty("--count", state.items.length);

    // Lists first: their rows contain bindings of their own.
    for (const [list, row] of templates) {
      list.replaceChildren(...state.items.map((item, index) => {
        const element = row.cloneNode(true);
        describe(element, item, index);
        return element;
      }));
    }
    // Fixed keys, such as a drawing of a keyboard.
    const byKey = new Map(state.items.map((item, index) => [item.key, [item, index]]));
    for (const element of document.querySelectorAll("[data-kw-key]")) {
      describe(element, ...(byKey.get(element.dataset.kwKey) ?? [undefined, 0]));
    }
    fill(document, {
      path: state.path.map((group) => group.label).join(" / "),
      group: state.path.at(-1)?.label ?? "Keywink",
      sequence: state.sequence.join(" › "),
      count: String(state.items.length),
      app: state.app,
      "last-key": state.lastKey,
    });
    for (const button of bound(document, "back")) button.hidden = !state.path.length;
  }

  // Restart the skin's error animation even when wrong keys follow each other quickly.
  function reject() {
    clearTimeout(errorTimer);
    root.dataset.kwState = "open";
    void root.offsetWidth;
    root.dataset.kwState = "error";
    errorTimer = setTimeout(() => (root.dataset.kwState = "open"), 450);
  }

  function setState(state) {
    clearTimeout(errorTimer);
    root.dataset.kwState = state;
  }

  globalThis.KeywinkSkin = { start, render, reject, setState };
})();
