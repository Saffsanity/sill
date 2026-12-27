**Game Mode's two keys, for a test build only (2026-12-26, branch `game-mode-key` from main at 8ac07f8).** Noah, 2026-12-20:
"Turn on game mode for the app when the virtual controller is active or a Bluetooth controller is connected. Otherwise,
keep it off". iOS offers no such control, only a key that makes the app eligible (docs/game-controller-plan.md §12). This
draft adds the key, so that a test build shows when iOS really turns Game Mode on. It waits for his yes.

- `LSSupportsGameMode` and `GCSupportsGameMode`, both true, in `iOSClient/Info.plist` and `iOSClient/Info-Debug.plist`.
  No code, no switch, no new words in the app.
- **Not for main as it stands.** main is what TestFlight and the App Store get, and Apple's forum says App Review rejects
  the key in an app that is not a game. The branch is for a test build put on his own devices from this Mac.
- §12 corrected: `LSSupportsGameMode` starts at iOS 18.6, not 26, and the App Review question has an answer.

### What was read on 2026-12-26

Opened and read:
- developer.apple.com/documentation/bundleresources/information-property-list/lssupportsgamemode : iOS and iPadOS 18.6,
  macOS 26; "Game Mode turns on automatically when you launch a game"; NO turns it off for the app.
- developer.apple.com/documentation/bundleresources/information-property-list/gcsupportsgamemode : iOS and iPadOS 18.0,
  deprecated at 18.6, "Use LSSupportsGameMode instead".
- support.apple.com/en-us/105118 : full screen turns it on, quitting turns it off; CPU, GPU and Bluetooth; Game Overlay's
  switch. It also says the Gaming Focus, a different thing, turns on by default when a wireless controller connects.
- developer.apple.com/videos/play/wwdc2025/209/ : full screen; less background activity; better Bluetooth latency.
- developer.apple.com/app-store/review/guidelines/ : no mention of Game Mode; 2.3.5 asks for the most fitting category.

Read only as a search engine quotes them, since the forum shows a check for robots to scripts (who wrote each answer was
not seen):
- developer.apple.com/forums/thread/782343 : eligible, no guarantee, and the App Review sentence. The sentence came up under
  the forum's Graphics and Games list, which quotes this thread.
- developer.apple.com/forums/thread/764575, /739387 (the Mac's: full screen and in front) and /757261 : the category decides;
  false keeps it off.
- developer.apple.com/forums/thread/805745 and /808612 : comes on from Xcode or TestFlight, not from the App Store.
- One developer's report in the same forum: it does not come on at every launch; five minutes closed between tries.

Not found: what iPadOS does with a windowed app; Apple's own words for the notice at the top of the screen (people describe
one of about two seconds); a person whose app was in fact refused for the key.

### Verified

- `plutil -lint` passes on both files; both keys read back as true in each; the two files still differ only in
  `NSBonjourServices`, as Info-Debug.plist's own comment asks.
- `Tests/checks/repo-rules`: 13 of 13. It has no mutants, and no other check reads these files.

### Not verified

- That iOS turns Game Mode on for Sill at all, and what it does to the stream, a Bluetooth mouse or the battery: only his
  devices can show it. The trial's steps are in the pull request.
- The keys inside a built app: no build was made here. They sit beside keys of the same file that reach the app.
