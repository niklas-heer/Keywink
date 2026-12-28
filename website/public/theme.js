// Runs before the page paints. The site follows the system until someone picks the other look,
// and follows it again once they pick the one the system uses.
(() => {
  const system = matchMedia("(prefers-color-scheme: dark)");
  const root = document.documentElement;
  let choice = null;
  try { choice = localStorage.getItem("theme"); } catch { /* Storage can be blocked. */ }
  if (choice !== "dark" && choice !== "light") choice = null;

  function apply() {
    root.dataset.theme = choice ?? (system.matches ? "dark" : "light");
    dispatchEvent(new Event("themechange"));
    const button = document.querySelector("#theme");
    if (!button) return;
    button.hidden = false;
    button.setAttribute("aria-pressed", String(root.dataset.theme === "dark"));
  }

  system.addEventListener("change", apply);
  document.addEventListener("DOMContentLoaded", () => {
    const button = document.querySelector("#theme");
    if (button) button.onclick = () => {
      const next = root.dataset.theme === "dark" ? "light" : "dark";
      choice = next === (system.matches ? "dark" : "light") ? null : next;
      try {
        if (choice) localStorage.setItem("theme", choice);
        else localStorage.removeItem("theme");
      } catch { /* The choice then lasts for this page. */ }
      apply();
    };
    apply();
  });
  apply();
})();
