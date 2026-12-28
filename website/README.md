# Keywink website

[Try the Key Guide](https://keywink.nheer.io/#demo) on macOS and [Omarchy](https://github.com/niklas-heer/omarchy-keywink). The browser simulates both desktops. No shortcut opens a real app, runs a command or touches the clipboard. The Copy buttons under Get Keywink copy the installation commands.

Press O then T to open Terminal. Try S then E on each desktop. On macOS you see the email address in a draft. On Omarchy you see a copy notification. Backspace goes up one level, Escape closes the guide and Enter reopens it. Letter shortcuts work while the demo has focus. You can also tap the rows.

[The sample configuration](public/shortcuts.mjs) supplies the guide and both JSON downloads. Only the Terminal target differs. When adapting the shortcuts, keep a backup of your own config and check the paths first.

The gallery under Skins shows each [built-in skin](../skins) in a frame with the engine the app ships, fed by the same sample shortcuts. `build.mjs` writes one page per skin and moves inline styles to a stylesheet, because the content security policy blocks them.

[The changelog](https://keywink.nheer.io/changelog/) comes from [CHANGELOG.md](../CHANGELOG.md). While that file starts with `## Next`, the site says that skins arrive with the next version.

The site follows the system's light or dark setting. The button in the header switches it. A choice that differs from the system stays in the browser's local storage; switching back removes it.

## Build and test

Run these commands from the repository root with Node.js 24 or later and npm. The site has no runtime dependencies. The build copies the icon and the fallback screenshot from the macOS documentation and draws two wallpapers from [one SVG](mountains.svg).

```sh
mise run site
npm install --prefix website --no-save --package-lock=false playwright@1.63.0 axe-core@4.10.3
website/node_modules/.bin/playwright install chromium webkit
mise run test-site
```

The tests cover the downloads, Worker, keyboard and touch flows, desktop switching, skins, the changelog, light and dark mode, accessibility, clipboard failure and the counting rules. Local browser tests intercept all network requests. The live test blocks counting requests and reports any attempt to send one.

## Daily totals

The site sends an empty POST with one action name at most once per page load. The Worker accepts only these names from the site and calls a private counter. It sends no keys, text, file paths or visitor IDs. Local previews, browser automation, hidden pages, Do Not Track and Global Privacy Control skip counting. A failed count leaves the demo usable.

| Action | When it counts |
| --- | --- |
| `view` | The page becomes visible |
| `launch` | A shortcut opens a simulated result |
| `switch` | The visitor changes desktop |
| `install-mac` | The visitor copies the Homebrew command or opens the latest release |
| `install-linux` | The visitor copies the Omarchy command |
| `github` | The visitor follows the macOS repository link |
| `omarchy` | The visitor follows the plugin repository link |

## Publish

Deploy the private counter Worker with the KeywinkMetrics entry point first. Check the build and binding with a placeholder.

```sh
COUNTER_SERVICE=example-counters node website/deploy.mjs --dry-run
```

Sign in to Wrangler for the account that owns nheer.io. Set `COUNTER_SERVICE` to the private Worker name. The deploy task writes the service binding to the ignored `website/.wrangler/production.json` and attaches keywink.nheer.io.

```sh
mise run deploy-site
node website/browser.test.cjs --live
```

Check one ordinary visit in the private dashboard. To roll back a later update, restore the previous keywink Worker version and check the live demo again. Keep the counter available until all versions that call it have retired.
