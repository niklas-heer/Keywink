# Leader Key's open issues and pull requests

Keywink is a fork of [Leader Key](https://github.com/mikker/LeaderKey). This page lists every issue and pull request that was open there on December 28, 2026, and what Keywink does about it. Thank you to everyone who wrote one.

Something missing or wrong? [Tell us](https://github.com/niklas-heer/Keywink/issues).

## New in the next version

| Leader Key | What Keywink does |
| --- | --- |
| [#277](https://github.com/mikker/LeaderKey/issues/277), [PR #292](https://github.com/mikker/LeaderKey/pull/292) | Skins can change the whole window. Phosphor is monospaced, and [you can make your own](skins.md). |
| [#281](https://github.com/mikker/LeaderKey/issues/281) | An action can have its own global shortcut, so it does not have to share the one that opens Keywink. |
| [#188](https://github.com/mikker/LeaderKey/issues/188), [#125](https://github.com/mikker/LeaderKey/issues/125), [#203](https://github.com/mikker/LeaderKey/issues/203) | Every action and group can have a global shortcut, set in the More menu or with `globalShortcut` in the file. |
| [#105](https://github.com/mikker/LeaderKey/issues/105) | Link a group to an app. One shortcut opens the group of the current app. |
| [#10](https://github.com/mikker/LeaderKey/issues/10), [#66](https://github.com/mikker/LeaderKey/issues/66), [#123](https://github.com/mikker/LeaderKey/issues/123), [#228](https://github.com/mikker/LeaderKey/issues/228) | Tap or hold Hyper or a right-hand modifier to open Keywink. Left and right modifiers are told apart. |
| [#284](https://github.com/mikker/LeaderKey/issues/284) | The next key works while you still hold the modifiers of the global shortcut. |
| [#237](https://github.com/mikker/LeaderKey/issues/237) | The guide can wait before it shows, so shortcuts you know run without it. |
| [#115](https://github.com/mikker/LeaderKey/issues/115) | Keywink can close by itself after a pause. |
| [#320](https://github.com/mikker/LeaderKey/issues/320) | Keywink picks up edits to the configuration file. |
| [#141](https://github.com/mikker/LeaderKey/issues/141) | Import can merge shortcuts into yours. Any JSON, TOML, or KDL file works as a snippet. |
| [#316](https://github.com/mikker/LeaderKey/issues/316) | A Shortcut action can press several combinations in a row, such as `cmd+k then cmd+s`. |
| [#318](https://github.com/mikker/LeaderKey/issues/318), [#231](https://github.com/mikker/LeaderKey/issues/231), [#42](https://github.com/mikker/LeaderKey/issues/42) | Actions start at once instead of waiting for the closing animation. |
| [#220](https://github.com/mikker/LeaderKey/issues/220) | Links to other apps can bring the app to the front, set per action. |
| [#288](https://github.com/mikker/LeaderKey/issues/288) | A URL that launches Keywink now runs, instead of only starting the app. |
| [#243](https://github.com/mikker/LeaderKey/issues/243) | Opening the app again, from Spotlight or a launcher, shows the guide. |
| [#187](https://github.com/mikker/LeaderKey/issues/187) | `keywink://hide` closes the guide, and focus returns to the app you were in. |
| [#225](https://github.com/mikker/LeaderKey/issues/225) | Commands run in your login shell, fish included. |
| [#150](https://github.com/mikker/LeaderKey/issues/150) | The English layout setting covers ⌘ shortcuts such as ⌘,. |
| [#213](https://github.com/mikker/LeaderKey/issues/213), [#119](https://github.com/mikker/LeaderKey/issues/119) | Skins have any width and show what you choose. |
| [#307](https://github.com/mikker/LeaderKey/issues/307), [#247](https://github.com/mikker/LeaderKey/issues/247), [#186](https://github.com/mikker/LeaderKey/issues/186) | The rewritten editor opens links, commands, and texts in a prompt with room for long ones. The settings window itself keeps a fixed size. |
| [#37](https://github.com/mikker/LeaderKey/issues/37) | Items without a key stay out of the guide, and Settings marks them until you finish them. |

## Already in Keywink

| Leader Key | What Keywink does |
| --- | --- |
| [#304](https://github.com/mikker/LeaderKey/issues/304), [PR #313](https://github.com/mikker/LeaderKey/pull/313) | Tests use private preferences and temporary folders, so they never touch your data. |
| [#289](https://github.com/mikker/LeaderKey/issues/289), [#290](https://github.com/mikker/LeaderKey/issues/290) | Deleting or renaming a group releases its global shortcut. |
| [#321](https://github.com/mikker/LeaderKey/issues/321) | The configuration loads before the global shortcut works, so the first guide is never empty. |
| [#223](https://github.com/mikker/LeaderKey/issues/223) | Sticky mode survives an action that brings another app to the front. |
| [#163](https://github.com/mikker/LeaderKey/issues/163) | **Repeat last action** has its own shortcut and `keywink://repeat`. |
| [#96](https://github.com/mikker/LeaderKey/issues/96), [#189](https://github.com/mikker/LeaderKey/issues/189) | An application action can hide the app when it is already in front. |
| [#322](https://github.com/mikker/LeaderKey/issues/322), [#316](https://github.com/mikker/LeaderKey/issues/316), [#7](https://github.com/mikker/LeaderKey/issues/7) | **Text** and **Shortcut** actions type into the app you came from. |
| [PR #300](https://github.com/mikker/LeaderKey/pull/300) | Icons can be image files. |
| [#68](https://github.com/mikker/LeaderKey/issues/68), [PR #303](https://github.com/mikker/LeaderKey/pull/303) | The configuration can be TOML or KDL. |
| [PR #298](https://github.com/mikker/LeaderKey/pull/298) | Usage statistics, kept on your Mac. |
| [#325](https://github.com/mikker/LeaderKey/issues/325), [PR #326](https://github.com/mikker/LeaderKey/pull/326) | Recording shortcuts works on macOS 27. |
| [#262](https://github.com/mikker/LeaderKey/issues/262), [#259](https://github.com/mikker/LeaderKey/issues/259), [#204](https://github.com/mikker/LeaderKey/issues/204), [#185](https://github.com/mikker/LeaderKey/issues/185) | Uppercase keys, groups that stay open while you edit, sorting, and the guide on the screen with the mouse. |
| [#245](https://github.com/mikker/LeaderKey/issues/245), [#194](https://github.com/mikker/LeaderKey/issues/194), [#103](https://github.com/mikker/LeaderKey/issues/103), [#271](https://github.com/mikker/LeaderKey/issues/271) | Global shortcuts for groups, quick typing, keys that act when pressed, and other keyboard layouts. |
| [#38](https://github.com/mikker/LeaderKey/issues/38), [#18](https://github.com/mikker/LeaderKey/issues/18), [#273](https://github.com/mikker/LeaderKey/issues/273), [#161](https://github.com/mikker/LeaderKey/issues/161), [#156](https://github.com/mikker/LeaderKey/issues/156) | Reordering and duplicating, automatic saving, closing the settings without quitting, and the activation shortcut in General. |
| [#184](https://github.com/mikker/LeaderKey/issues/184) | Key Guide shows the path in the middle of the screen. The Breadcrumbs theme is still there. |
| [#250](https://github.com/mikker/LeaderKey/issues/250), [#216](https://github.com/mikker/LeaderKey/issues/216) | The editor was rewritten and saves each change. A damaged file is kept and reported, never replaced. |
| [#323](https://github.com/mikker/LeaderKey/issues/323) | Keywink is maintained. |

## Not seen in Keywink

| Leader Key | Report |
| --- | --- |
| [#232](https://github.com/mikker/LeaderKey/issues/232), [#242](https://github.com/mikker/LeaderKey/issues/242), [#260](https://github.com/mikker/LeaderKey/issues/260), [#261](https://github.com/mikker/LeaderKey/issues/261) | Drawing bugs on macOS 26 in the original themes. All six draw correctly on macOS 27. |
| [#275](https://github.com/mikker/LeaderKey/issues/275) | The app does not start on macOS 26. Keywink starts on macOS 27. |
| [#49](https://github.com/mikker/LeaderKey/issues/49) | High CPU use in Leader Key 1.6.0. |

## Possible with an action

| Leader Key | How |
| --- | --- |
| [#263](https://github.com/mikker/LeaderKey/issues/263) | Trigger a menu item: give it a keyboard shortcut in System Settings → Keyboard, then press that with a Shortcut action. |
| [#294](https://github.com/mikker/LeaderKey/issues/294) | Toggle VoiceOver: a Shortcut action with `cmd+f5`. Not tested yet. |

## Left out

| Leader Key | Reason |
| --- | --- |
| [#302](https://github.com/mikker/LeaderKey/issues/302) | Groups filled by a script. They would run code each time the guide opens, and a slow script would block typing. |
| [#240](https://github.com/mikker/LeaderKey/issues/240) | Moving the pointer to the opened window. That is a job for a window manager. |
| [#132](https://github.com/mikker/LeaderKey/issues/132) | Vim notation for keys. The current notation already covers every shortcut. |
| [#50](https://github.com/mikker/LeaderKey/issues/50) | `<leader>` inside sequences. Global shortcuts per action cover most of it. |
| [#235](https://github.com/mikker/LeaderKey/issues/235) | Passing unknown keys on to the app. A typo would then type into your document. |
| [#130](https://github.com/mikker/LeaderKey/issues/130) | A longer saving animation. Keywink saves on its own and has none. |
