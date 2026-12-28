<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/header-dark.png">
    <img alt="Keywink. Open apps and run commands by letter." src="docs/images/header-light.png">
  </picture>
</p>

<p align="center">
  <a href="https://keywink.nheer.io/#demo">Try it in your browser</a> ·
  <a href="https://keywink.nheer.io/#skins">See the skins</a> ·
  <a href="#install">Install</a> ·
  <a href="https://keywink.nheer.io/changelog/">What’s new</a>
</p>

Press one shortcut on your Mac, then a letter or two. `O` then `M` opens Messages. Keywink opens apps, links, and folders, runs commands, types text, and presses shortcuts for you. A small guide shows which key does what, so you don't have to memorize anything.

```sh
brew install --cask niklas-heer/tap/keywink
```

Keywink is free, open source, and needs macOS 13 or later.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/key-guide-dark.png">
    <img alt="Keywink's Key Guide showing a root group of shortcuts" src="docs/images/key-guide-light.png" width="440">
  </picture>
</p>

Keywink is an independent fork of [Leader Key](https://github.com/mikker/LeaderKey) by Mikkel Malmberg and contributors. It keeps their history and [MIT license](LICENSE), and it can run beside Leader Key.

This page describes the current source code. The [changelog](CHANGELOG.md) lists what the latest release has and what comes with the next one.

## Why Keywink

- **One letter after the other.** Nest groups as deep as you like. The guide follows you down, and Backspace takes you up one level.
- **Any look you want.** Pick a [skin](#skins), make your own, or go back to the original Leader Key themes.
- **Global shortcuts for anything.** Give a group or an action its own shortcut, such as Hyper+G. The guide shows **✦** for Hyper (Control–Option–Shift–Command).
- **Groups for the app you are in.** One shortcut opens the group that belongs to the current app.
- **Text and shortcut actions.** Type a snippet or press a key combination in the app you came from.
- **Repeat and toggle.** A shortcut repeats the last action. An application action can hide the app that is already in front.
- **A configuration you can read.** Use JSON, TOML, or KDL. Edit it in Settings or in your own editor; Keywink picks up the change.
- **Usage statistics that stay on your Mac.** See which shortcuts you use from which app, and sort the guide by frequency if you like.
- **Automation** through `keywink://` URLs.

## Install

Run `brew install --cask niklas-heer/tap/keywink` or download the latest `Keywink-<version>.zip` from [Releases](https://github.com/niklas-heer/Keywink/releases), unzip it, and move `Keywink.app` to Applications. Keywink runs as a menu bar item.

Releases are signed with a Developer ID certificate and notarized by Apple, so the app opens without extra steps. Verify downloads against the `.sha256` file attached to each release. Keywink checks GitHub Releases for updates and offers to install them; **Check for Updates…** in the menu bar runs the check right away.

Keywink requires macOS 13 Ventura or later and runs natively on Apple Silicon and Intel.

## Quick start

1. Click the Keywink menu bar item and choose **Settings…**.
2. Under **General**, record the shortcut that opens the launcher.
3. Add actions and groups in the configuration editor. Each item gets a single key.
4. Press your shortcut, then the keys. **Escape** closes the guide.

**Settings → General → Repeat last action** records a second shortcut that runs the previous action again without opening the guide. **Settings → Advanced → Hide an app that is already in front** turns application actions into toggles.

Actions can be applications, URLs, folders, shell commands, typed text, or key shortcuts sent to the app you were in.

**Settings → Opening** changes how Keywink opens and closes. You can tap or hold Hyper or a right-hand modifier instead of pressing a shortcut, show the guide only after a delay, or close it after a pause.

## Text and shortcut actions

A **Text** action types its value into the frontmost app, so a snippet like a sign-off or an email address is one key sequence away. A **Shortcut** action presses a key combination there instead, for example `cmd+shift+4` for a screenshot or `⌘⇧T` to reopen a tab. Modifiers are `cmd`, `shift`, `alt`/`opt`, `ctrl`, `fn`, and `hyper`; keys are letters, digits, punctuation, `space`, `return`, `tab`, `escape`, `backspace`, `delete` (forward), arrows, and `f1` to `f12`. Glyphs such as `⌘⇧4` work too. Write `then` between steps to press several in a row: `cmd+k then cmd+s`.

Both actions need the Accessibility permission. macOS asks the first time one runs; afterwards allow Keywink under **System Settings → Privacy & Security → Accessibility**. Keywink closes its guide before sending input, so these actions always end sticky mode.

## Key Guide

<p align="center">
  <img alt="Key Guide inside a group, with the path in the header" src="docs/images/key-guide-group-dark.png" width="440">
</p>

The guide sits in the middle of the active display and keeps a steady width and center while its height follows the current group, up to ten rows before scrolling. The header shows the path to the current group on the left and the key sequence that reaches it on the right, where **›** means "then".

- **Backspace** or the back arrow moves up one level. At the root it does nothing.
- **Escape** hides the guide.
- Labels that start with an emoji use it as the icon. The icon menu also offers app icons, SF Symbols, and image files (PNG, JPEG, ICNS).

## Skins

A skin changes the whole window: its shape, its size, and everything in it. Choose one under **Settings → General → Theme**, or [try them in your browser](https://keywink.nheer.io/#skins).

| | |
| --- | --- |
| ![Amplitude, a brushed aluminum music player with a playlist of keys](skins/Amplitude.keywinkskin/preview.png)<br>**Amplitude** | ![Cable Car, a gondola in front of mountains](skins/Cable%20Car.keywinkskin/preview.png)<br>**Cable Car** |
| ![Phosphor, a green terminal](skins/Phosphor.keywinkskin/preview.png)<br>**Phosphor** | ![Keycaps, a keyboard with the used keys labeled](skins/Keycaps.keywinkskin/preview.png)<br>**Keycaps** |

**To make your own**, click **Skins** beside the theme and choose **Create a Skin…**. You get a folder with a small starter. Change the CSS, and Keywink reloads the skin each time you save. The [skin guide](docs/skins.md) explains the format. Skins cannot run scripts or reach the network, so you can share them as a ZIP file.

**For the original look**, choose one of the **Leader Key originals** in the same menu. Mystery Box is Leader Key's default.

## Global shortcuts and app groups

Open the **More** menu of an action or group and choose **Global Shortcut…**. For example, bind Hyper+G to an applications group, release Hyper, and press `T` for Terminal. A group shortcut always opens its group from the top, even when another group is open.

**Belongs to App…** in a group's More menu links the group to an app. Record **Settings → General → Open the current app's group**, and that one shortcut opens the right group wherever you are.

If Raycast or another utility supplies Hyper, keep it running and match its **Include Shift** setting. Avoid a combination another launcher already owns.

## Usage statistics

**Settings → Statistics** shows launcher opens, group views, and action selections grouped by the app you were in when Keywink opened. Window titles, document contents, commands, and URLs are never recorded.

- **Track usage** pauses counting when turned off. **Reset statistics** clears history.
- **Rank via frequency** is off by default. When on, Key Guide orders siblings by how often you use them from the current app, falling back to overall counts. Ties keep configured order, keys never change, and the JSON file is never reordered.

Counts follow key paths, so reassigning a key inherits that path's history until reset.

## Configuration file

Keywink stores its configuration as `config.json` under `~/Library/Application Support/Keywink/` (change the directory under **Settings → Advanced**). The editor saves every change. You can also edit the file yourself, and Keywink picks up the change when you save. If the file has a mistake, Settings says so and the last version stays active.

Prefer comments and less punctuation? Switch **Settings → Advanced → Format** to TOML or KDL. Keywink rewrites the configuration as `config.toml` or `config.kdl`, keeps the previous file as a backup, and uses the new file from then on. Switch back the same way.

TOML keeps the JSON structure with the same field names:

```toml
type = "group"

[[actions]]
key = "o"
type = "group"
label = "Open"

  [[actions.actions]]
  key = "s"
  type = "application"
  value = "/Applications/Safari.app"

[[actions]]
key = "e"
type = "text"
label = "Email"
value = "hello@example.com"
```

[KDL](https://kdl.dev) is the most compact: one node per item, where the node name is the action type, the first value the key, the second the target, and `label=` and `icon=` are optional. Groups nest their items in braces. Comments, `/-` to disable a node, raw strings (`#"..."#`), and multi-line strings all work.

```kdl
group "o" label="Open" {
    application "s" "/Applications/Safari.app"
    url "g" "https://google.com" label="Google"
    shortcut "4" "cmd+shift+4" label="Screenshot"
}
text "e" "hello@example.com" label="Email" icon="~/icons/mail.png"
```

Three optional fields work in every format:

| Field | On | Meaning |
| --- | --- | --- |
| `globalShortcut` | actions and groups | A shortcut that works everywhere, such as `"hyper+t"` |
| `app` | groups | The bundle identifier of the app the group belongs to, such as `"com.apple.Safari"` |
| `activate` | links | `false` opens the link without bringing its app to the front |

## Import a configuration

Choose **Settings → General → Import configuration…** and select a JSON, TOML, or KDL file. Then choose **Replace** or **Merge**. Replace backs up your configuration first. Merge adds the new shortcuts to yours and keeps your own where both use the same key. The file can have a different format than yours, and it is left untouched.

This is also how you move from Leader Key: its `config.json` lives under `~/Library/Application Support/Leader Key/`, and the panel opens there when that folder exists. Only the configuration is imported. Record your activation shortcut and preferences in Keywink, and update any `leaderkey://` automation URLs to `keywink://`. Do not give both apps the same global shortcut.

## Automation

```sh
open 'keywink://activate'
open 'keywink://hide'
open 'keywink://reset'
open 'keywink://repeat'
open 'keywink://settings'
open 'keywink://about'
open 'keywink://config-reload'
open 'keywink://config-reveal'
open 'keywink://current-app'
open 'keywink://navigate?keys=a,b,c'
open 'keywink://navigate?keys=a,b,c&execute=false'
```

`open -g` keeps your current app in front. Unknown commands show the guide. Keywink does not handle Leader Key's URL scheme.

Command actions reach further than Keywink itself. `shortcuts run "Name"` runs one of your Apple Shortcuts, and a Shortcut action with `ctrl+fn+f` fills the screen with the current window on macOS 15 or later.

## Compared to Leader Key

Leader Key is the original by Mikkel Malmberg. Keywink adds the Key Guide, skins, text and shortcut actions, TOML and KDL, usage statistics, and automatic updates.

It also goes through Leader Key's open issues and pull requests. [The list](docs/upstream.md) shows what Keywink does about each one. If you need something from it that is missing, [open an issue](https://github.com/niklas-heer/Keywink/issues).

On GNOME, [QuantumKey](https://stampe.nu/work/quantum-key) by NRaabjerg reads the same `config.json`. On Omarchy, there is [Keywink for Omarchy](https://github.com/niklas-heer/omarchy-keywink). Keywink is not affiliated with Leader Key or QuantumKey.

## Development

Install Xcode with the macOS SDK, complete its first-launch setup, and install [mise](https://mise.jdx.dev/). Xcode provides Swift and the formatter; Swift Package Manager dependencies are locked in the project. No Homebrew packages are required.

```sh
mise trust
mise run build     # unsigned Debug build
mise run test      # isolated test suite
mise run check     # strict lint, script syntax, and tests (what CI runs)
mise run format    # rewrite Swift sources in place
mise run snapshots # render the settings, themes, and skins to build/snapshots/*.png
mise run update    # update the Swift packages
```

Tests use temporary configuration directories and a process-private preferences domain, so they never touch your real configuration. See [AGENTS.md](AGENTS.md) for the architecture and coding guidelines, and [RELEASE.md](RELEASE.md) for signing, notarization, and packaging.

## Releases and updates

Builds are published on [GitHub Releases](https://github.com/niklas-heer/Keywink/releases) and described in the [changelog](CHANGELOG.md). Keywink checks for updates itself since version 0.2.1.

## Contributing

Issues and pull requests are welcome in [Keywink's issue tracker](https://github.com/niklas-heer/Keywink/issues). The [decision records](decisions/) explain the fork baseline and the choices made since; new significant choices get a record too. Upstream fixes are reviewed against a focused command-launcher scope.

## License

MIT. See [LICENSE](LICENSE).
