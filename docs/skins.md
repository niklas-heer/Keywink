# Make your own skin

A skin draws Keywink's whole window: any shape, any size, any style. It is a folder with a few plain web files. Keywink fills in the keys and does the rest.

1. Open **Settings → General**, click **Skins** beside the theme, and choose **Create a Skin…**. Keywink copies a small starter skin to your skins folder and switches to it.
2. Edit `skin.css` in any text editor. Keywink reloads the skin each time you save.
3. To share it, compress the folder and send the ZIP. Others choose **Install a Skin…** from the same menu.

Skins contain HTML, CSS, images, and fonts. They cannot run scripts or reach the network, and they never see what your shortcuts do beyond the names shown in the guide.

The built-in skins are good examples to borrow from: [Amplitude](../skins/Amplitude.keywinkskin), [Cable Car](../skins/Cable%20Car.keywinkskin), [Phosphor](../skins/Phosphor.keywinkskin), [Keycaps](../skins/Keycaps.keywinkskin), and [Starter](../skins/Starter.keywinkskin). You can [try them in your browser](https://keywink.nheer.io/#skins).

## Files

A skin is a folder whose name ends in `.keywinkskin`:

| File | Purpose |
| --- | --- |
| `skin.json` | Name and window settings. Required. |
| `skin.css` | The look. Required. |
| `skin.html` | Your own markup for the page body. Optional; without it you style [the default markup](../Keywink/Skins/default.html). |
| `preview.png` | A picture for the settings. Optional. |
| Anything else | Images and fonts, referenced by relative path: `url(wood.png)`. |

```json
{
  "name": "Phosphor",
  "author": "You",
  "description": "A green terminal from 1983.",
  "width": 560,
  "height": 420,
  "position": "center",
  "closeDuration": 150
}
```

Your skins live in `~/Library/Application Support/Keywink/Skins`. If Keywink cannot use one, the settings say why. `skin.html` holds only the content of the page: Keywink refuses `<script>`, `<link>`, `<meta>`, `<base>`, `<iframe>`, `<object>`, `<embed>`, and `<form>`.

`width` and `height` set the size of the window in points. The window itself is invisible: only what you draw shows, so leave room for shadows and glows. Keywink shrinks a skin that does not fit the screen. `position` is `center`, `top`, `bottom`, `left`, `right`, or a corner such as `bottom-right`. `closeDuration` is how many milliseconds your closing animation needs, at most 400. It plays when the guide is dismissed. When an action runs, the window disappears at once.

## Bindings

Add `data-kw` to an element and Keywink fills it in.

| Binding | Content |
| --- | --- |
| `items` | The list of keys. Put one row in a `<template>` inside it; Keywink repeats it. |
| `key`, `label`, `icon`, `shortcut` | Inside a row: the key, its name, its icon (on an `<img>`), and its global shortcut. |
| `detail` | Inside a row: the kind of action, such as "Application". |
| `group` | Name of the open group, or "Keywink" at the top. |
| `path` | Names of all open groups, separated by slashes. |
| `sequence` | The keys pressed so far. |
| `count` | Number of keys in the open group. |
| `app` | Name of the app you came from. |
| `last-key` | The key pressed last. |
| `back`, `close` | Makes the element a button that goes up one level or closes the guide. |

An element whose text is empty has the attribute `data-empty`.

For a fixed drawing, such as a keyboard, use `data-kw-key="q"` instead of a list. The element gets the item for that key, or no `data-type` when the key is free:

```html
<div data-kw-key="q"><kbd>Q</kbd><span data-kw="label"></span></div>
```

## Styling

| Selector or variable | Meaning |
| --- | --- |
| `[data-kw-state="open"]` on `:root` | The guide is showing. |
| `[data-kw-state="closing"]` | It is being dismissed. Animate it away. |
| `[data-kw-state="error"]` | A key without a shortcut was pressed. Set for about half a second. |
| `[data-kw-state="reloaded"]` | The configuration was reloaded. |
| `[data-kw-depth="1"]` on `:root` | How many groups deep you are. |
| `[data-type="group"]` on an item | Also `application`, `url`, `command`, `folder`, `text`, and `shortcut`. |
| `[data-key="o"]` on an item | One particular key. |
| `var(--i)` on an item | Its position, from 0. Good for staggered animations. |
| `var(--count)` on `:root` | Number of items. |

`prefers-color-scheme` follows the appearance of macOS, and `prefers-reduced-motion` its motion setting. Please respect the second one. Let long lists scroll, because groups can hold more keys than fit.

## Work in a browser

A browser's developer tools make layout work easier. In a copy of this repository, put your skin in `skins/`, serve the repository with `python3 -m http.server`, and open `http://localhost:8000/docs/skins/preview.html?skin=Name`.
