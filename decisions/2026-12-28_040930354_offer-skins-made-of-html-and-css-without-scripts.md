+++
schema_version = 1
id = "01MAXDDMFJWN1J4BVE1NKD2JCY"
title = "Offer skins made of HTML and CSS without scripts"
date = "2026-12-28"
status = "accepted"
tags = ["design", "skins"]
+++
* **Decision**: I will let people restyle Keywink with skins: folders of HTML, CSS, images, and fonts that Keywink shows in a transparent WebKit window. A skin runs no scripts and has no network. One small engine that Keywink ships fills in the keys, and the website uses the same file. Leader Key's own themes stay available under "Leader Key originals", with Mystery Box as its default look.
* **Context**: Niklas wanted what Winamp offered: any look, made by anyone, with fun examples and the original look kept as a choice. Alternatives were a color and font theme file (safe but far too limited), a layout language of our own (a lot to build, document, and learn), and native plug-ins (unlimited, but they run foreign code with Keywink's permissions, including Accessibility). HTML and CSS are widely known, have no practical visual limits, and can be isolated.
* **Consequences**: The binding attributes in `docs/skins.md` are a public contract; changing them breaks other people's skins. Isolation has three layers: page scripts are off, a content security policy allows only the skin's own files, and elements such as `<script>` or `<link>` are refused with an explanation. Installed skins may not contain links to other files. A skin uses one WebKit process, so its first frame takes longer and it needs more memory than Key Guide, which stays native and the default. Keyboard input never goes through the skin, so a broken skin cannot block shortcuts.
