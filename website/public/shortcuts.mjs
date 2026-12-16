// The same shortcuts populate the Key Guide and both example files.
// Only Terminal needs a different launch target.
export function config(desktop) {
  return {
    type: "group",
    actions: [
      {
        key: "o", label: "Open", type: "group",
        actions: [
          { key: "t", label: "Terminal", type: "application",
            value: desktop === "mac" ? "/System/Applications/Utilities/Terminal.app" : "xdg-terminal-exec" },
          { key: "d", label: "Documents", type: "folder", value: "~/Documents" },
          { key: "p", label: "Pictures", type: "folder", value: "~/Pictures" },
        ],
      },
      {
        key: "s", label: "Snippets", type: "group",
        actions: [
          { key: "e", label: "Email address", type: "text", value: "hello@example.com" },
          { key: "g", label: "Greeting", type: "text", value: "Hello, Robin!" },
          { key: "r", label: "Reply", type: "text", value: "See you at the trailhead." },
        ],
      },
      { key: "d", label: "Downloads", type: "folder", value: "~/Downloads" },
      { key: "p", label: "Projects", type: "url", value: "https://nheer.io/?v=1" },
    ],
  };
}

export function lookup(root, path) {
  let item = root;
  for (const key of path) item = item?.actions?.find((entry) => entry.key === key);
  return item;
}
