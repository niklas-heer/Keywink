// The gallery. Each skin runs in a frame with the same engine as the app.
const stage = document.querySelector("#skin-stage");
const frame = stage.querySelector("iframe");
const notice = document.querySelector("#skin-notice");
const buttons = [...document.querySelectorAll("[data-skin]")];

function fit() {
  const { width, height } = frame.dataset;
  if (!width) return;
  const scale = Math.min(1, stage.clientWidth / width, stage.clientHeight / height);
  frame.style.width = width + "px";
  frame.style.height = height + "px";
  frame.style.transform = "translate(-50%, -50%) scale(" + scale + ")";
}

function show(button) {
  if (button.getAttribute("aria-pressed") === "true" && frame.src) return;
  for (const other of buttons) other.setAttribute("aria-pressed", String(other === button));
  Object.assign(frame.dataset, { width: button.dataset.width, height: button.dataset.height });
  frame.title = button.textContent + " skin. Keyboard shortcuts work here.";
  frame.src = "/skins/" + button.dataset.skin + "/";
  notice.textContent = button.dataset.about;
  fit();
}

for (const button of buttons) button.onclick = () => show(button);
new ResizeObserver(fit).observe(stage);
addEventListener("message", (event) => {
  if (event.origin === location.origin && event.source === frame.contentWindow && typeof event.data.notice === "string")
    notice.textContent = event.data.notice;
});
// Load the first skin only when someone scrolls near it.
const observer = new IntersectionObserver(([entry]) => {
  if (!entry.isIntersecting) return;
  observer.disconnect();
  if (!frame.src) show(buttons[0]);
}, { rootMargin: "300px" });
observer.observe(stage);
stage.closest("section").classList.add("ready");
