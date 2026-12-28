+++
schema_version = 1
id = "01MAXDDMF630W2TAPEEQH75EY1"
title = "Follow tagged KeyboardShortcuts releases again"
date = "2026-12-28"
status = "accepted"
tags = ["dependencies"]
supersedes = ["01M2XHZ78DVSXTY5Z2SJHR9GV2"]
+++
* **Decision**: I will follow tagged KeyboardShortcuts releases again, starting with 3.1.0, and update every package to its newest release.
* **Context**: Keywink pinned an unreleased commit because the last tag lacked the recorder fix for newer macOS versions. The record said to return to tags once a release includes it. KeyboardShortcuts 3.1.0 does. It also adds events for shortcuts that are not stored under a name, which global shortcuts written in the configuration file need.
* **Consequences**: Swift Package Manager picks up compatible updates again. The isolated test suite and a separately signed copy of the app confirmed that shortcuts register at launch. Major updates still need a look at the release notes.
