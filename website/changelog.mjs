// Turns CHANGELOG.md into the changelog page. It covers the Markdown that file uses:
// headings, paragraphs, lists, links, bold, and code.
const escape = (text) => text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/"/g, "&quot;");
const inline = (text) => escape(text)
  .replace(/`([^`]+)`/g, "<code>$1</code>")
  .replace(/\*\*(.+?)\*\*/g, "<strong>$1</strong>")
  .replace(/\[([^\]]+)\]\((https:[^)]+)\)/g, '<a href="$2">$1</a>');

/** Splits the file into versions: `## 0.3.0 (2026-12-28)`, or `## Next` before a release. */
export function parse(markdown) {
  return markdown.split(/^## /m).slice(1).map((section) => {
    const [title, ...lines] = section.split("\n");
    const match = /^(?:(\d+\.\d+\.\d+) \((\d{4}-\d{2}-\d{2})\)|Next)$/.exec(title.trim());
    if (!match) throw Error("CHANGELOG.md: unexpected heading " + title);
    return { version: match[1] ?? null, date: match[2] ?? null, body: lines.join("\n").trim() };
  });
}

function render(body) {
  const html = [];
  for (const block of body.split(/\n\s*\n/)) {
    const lines = block.split("\n");
    if (block.startsWith("### ")) html.push("<h3>" + inline(block.slice(4)) + "</h3>");
    else if (lines.every((line) => line.startsWith("- ")))
      html.push("<ul>" + lines.map((line) => "<li>" + inline(line.slice(2)) + "</li>").join("") + "</ul>");
    else html.push("<p>" + inline(lines.join(" ")) + "</p>");
  }
  return html.join("\n");
}

const day = new Intl.DateTimeFormat("en", { dateStyle: "long", timeZone: "UTC" });

export function changelog(entries) {
  return entries.map(({ version, date, body }) => {
    const id = version ? "v" + version : "next";
    const meta = version
      ? '<time datetime="' + date + '">' + day.format(new Date(date)) + "</time>"
        + ' <a href="https://github.com/niklas-heer/Keywink/releases/tag/v' + version + '">Download ↗</a>'
      : "Not released yet";
    return '<section class="release" id="' + id + '" aria-labelledby="' + id + '-title">\n<div><h2 id="' + id + '-title">'
      + (version ?? "Next version") + "</h2><p>" + meta + "</p></div>\n<div>" + render(body) + "</div>\n</section>";
  }).join("\n");
}
