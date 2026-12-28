# Changelog

Everything that changed in Keywink, newest first. The website builds [its changelog](https://keywink.nheer.io/changelog/) from this file.

## Next

Skins, more ways to open Keywink, and answers to more than 30 [requests and bug reports](https://github.com/niklas-heer/Keywink/blob/main/docs/upstream.md) from the original Leader Key.

### Skins

- **Change the whole look.** A skin can have any shape, size, and style. Amplitude is a music player from the nineties, Cable Car rides through the mountains, Phosphor is a green terminal, and Keycaps draws your keyboard.
- **Make your own.** Settings → General → Theme → Skins → Create a Skin copies a small starter you can edit. Keywink reloads it each time you save. [The guide](https://github.com/niklas-heer/Keywink/blob/main/docs/skins.md) explains the format.
- **Safe to share.** Skins contain HTML, CSS, images, and fonts. They cannot run scripts or reach the network.
- **The original look.** Leader Key's own themes have their own section in the menu, starting with its default, Mystery Box.

### New

- **Global shortcuts for anything.** Give any action or group its own shortcut with the More menu or `globalShortcut = "hyper+t"` in the configuration file.
- **Groups for the current app.** Link a group to an app, then open the right group with one shortcut wherever you are.
- **Open with a modifier.** Tap or hold Hyper or a right-hand ⌘, ⌥, ⌃, or ⇧ to open Keywink.
- **Show the guide later.** With a delay, shortcuts you know by heart run without the guide. Keywink can also close by itself after a pause.
- **Edit the file, see the change.** Keywink picks up edits to its configuration file. If the file has a mistake, Settings says so and the last version stays active.
- **Merge on import.** Add someone's shortcuts to yours instead of replacing them.
- **Shortcuts with several steps**, such as `cmd+k then cmd+s`, and a larger editor for long commands and texts.
- **Links in the background.** Choose for each link whether its app comes to the front.

### Fixed

- Actions start at once instead of waiting for the closing animation, and window managers no longer act on Keywink's own window.
- The next key works while you still hold the modifiers of the global shortcut.
- A `keywink://` link that launches Keywink now runs its keys.
- Opening Keywink again, from Spotlight for example, shows the guide. That helps when the menu bar icon is hidden.
- Commands run in your login shell, even when Keywink was started without one.
- The favicon setting for the cheatsheet works, and the first cheatsheet has the right size.

## 0.2.1 (2026-09-23)

Keywink updates itself. It checks GitHub Releases and offers to install new versions. **Check for Updates…** in the menu bar checks right away. Version 0.2.0 and older need one manual update to this version.

## 0.2.0 (2026-09-23)

### New

- **Text and Shortcut actions.** Type a snippet or press a key combination in the app you came from.
- **TOML and KDL.** Keep your configuration in the format you like and convert it in Settings.
- **Import any format**, including Leader Key's `config.json`.
- **Repeat last action** with a second global shortcut or `keywink://repeat`.
- **App toggle.** An application action can hide an app that is already in front.
- **Image icons** for actions and groups.

### Fixed

- Deleting or renaming a group releases its global shortcut.
- The first activation after launch never shows an empty guide.
- Sticky mode survives an action that brings another app to the front.

## 0.1.1 (2026-09-22)

The first release signed with a Developer ID and notarized by Apple. It opens right after the download.

## 0.1.0 (2026-09-19)

The first Keywink release, an independent fork of [Leader Key](https://github.com/mikker/LeaderKey) by Mikkel Malmberg and contributors.

- **Key Guide**, a compact list of the keys you can press next.
- **Hyper shortcuts** that jump straight into a group.
- **Usage statistics** that stay on your Mac.
- **Import** of a Leader Key configuration. The original file does not change.
