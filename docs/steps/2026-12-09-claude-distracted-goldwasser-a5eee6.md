**Mac text focus for opted-in devices (2026-12-09, branch `claude/distracted-goldwasser-a5eee6`).**
- Kind 64 `textFocus` carries `editable` and `secure`; the optional hello field `textFocus >= 1`
  opts in, only the connection's first hello counts. Nil, zero and negative generations get none.
  `TextFocus` stays in Compatibility.swift; iOS links StreamProtocol as a package product, so no
  pbxproj entries are needed. Missing secure reads false, and secure always implies editable.
- `TextFocusPolicy` classifies AX roles/subroles and generic settable + AXEditable fields, checks
  source ownership and the hello, and debounces monotonic observations for 120 ms. Its pure check
  covers changes, transient focus, secure-only changes, baseline/reset and future generations.
- `TextFocusWatcher` follows the Desktop's frontmost app or the streamed window's owner PID (only
  while frontmost). AX focus/window notifications use the main run loop's common modes; state and
  reads are on the main actor, like CursorShapeWatcher. Callbacks hop with Task, never assumeIsolated.
  A 500 ms dispatch timer also works under the CLI's dispatchMain, where AX notifications may not.
  Each application/element has a 0.25 s AX messaging timeout; no text value is read. Accessibility
  denied stays false and logs once. Synthetic hosts do not inspect real focus.
- Lock gating follows `lockAllowed.pointer` and both LockPolicy withholding lists, including the
  off-console view. The network queue rechecks the gate and each connection's opt-in. No kind 64,
  even a false reset, goes while withheld. Stop resets current/candidate state; resuming publishes
  a fresh stable baseline. Joining sends current state even when false; per-connection deduplication
  prevents the hello and catalog paths from repeating it. Log-only lines preserve CLI stdout.
- Updated the audio/pacing harness source lists for StreamServer's new pure policy dependency,
  and the display-wake and pointer-control checks' exhaustive wire-kind tables for 64 (no device activity).
- Not verified live: AX behavior in AppKit, Safari and Electron, actual soft-keyboard transitions,
  foreground/source switches, Accessibility revocation, and lock/unlock with devices connected.
  No host or hardware encoder was run; /Applications/Sill.app was not touched; nothing was pushed.
- Verified: the release build through SwiftPM's native backend; compatibility (308 assertions), text-focus
  (67 assertions), all nine focus mutants, both added lock-policy mutants, display-wake (327 assertions),
  and repo-rules (13 rules). The 14 checks in the helper-build-script batch all passed.
- Environment: plain `swift build -c release` first failed because the compiler's module cache was outside
  the writable roots; with local caches it hit SwiftPM's nested sandbox, and with `--disable-sandbox`
  the default swiftbuild backend hit a dSYM-generation permission denial. The native backend passed.
  New sources produced no warnings. No workspace sandbox was disabled.
- Commit blocked: `git add` could not create
  `/Users/Jeremiah/Code/sill/.git/worktrees/distracted-goldwasser-a5eee6/index.lock` (Operation not permitted).
  The Git metadata is outside the writable roots. No files were staged and no commit was made.
  Intended commit: `feat: send text focus to opted-in devices`.

Commands (all build/check output redirected to `.build/text-focus-*.log`, only tails shown):

```sh
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFT_MODULECACHE_PATH="$PWD/.build/module-cache"
swift build -c release --disable-sandbox --build-system native
Tests/checks/run-all.sh compatibility text-focus repo-rules
Tests/checks/text-focus/run.sh --mutants
Tests/checks/run-all.sh ask-limits cable-link clipboard darken device-files display-wake door-policy fence file-hub file-store files home-model home-records home-txt lock-policy message-reader pointer-control privacy protocol viewport-bounds
Tests/checks/run-all.sh addresses device-gate goodbye key-repeat key-strokes menu-state menus pairing-address pen pinch-gestures pointer-watch remote-rules update-install update-policy
Tests/checks/run-all.sh display-wake
Tests/checks/repo-rules/run.sh
bash -n Scripts/audio/build.sh Scripts/pacing/build.sh Tests/checks/text-focus/run.sh
```

The two new lock mutants were run separately using `module.mutate("lock-policy", selected, root)`,
selecting the two entries whose names contain `text focus`; 2 of 2 caught. Existing lock mutant
replacement patterns were checked to match exactly once. Changed Python scripts parse.

Final results: 28 distinct check suites passed; 9 environment-sensitive suites remain failed.
The related batch exited 10 because it also included display-wake's old exhaustive kind count;
that assertion was updated for kind 64 and its separate rerun passed all 327 checks. Pointer-control's
exhaustive kind table was updated before its run and passed all 165 checks. Lock-policy passed all
1,653 assertions; privacy passed all 295.

Remaining failures (not fixed or skipped):
- `device-files`, `fence`, `message-reader`: loopback listener creation is blocked. A direct Python
  bind to 127.0.0.1 returned EPERM. Device-files passed its 13 ledger assertions, then hit its 200 s
  watchdog; fence's listener modes timed out, and message-reader stopped with "no listener".
- `fence`'s TLS modes, `home-model`, `home-records`, `protocol`: test P-256 identities could not be
  created. The home checks report missing keys/identities; protocol traps during its force-unwrapped
  key/certificate setup. The TLS/certificate portion was not verified.
- `file-store` (51/53), `file-hub` (65/80): Foundation's
  `volumeAvailableCapacityForImportantUsage` returns 0 here (reproduced directly), although `df`
  reports about 90 GiB available. The unchanged capacity policy therefore refuses ordinary offers
  with noRoom, and the downstream transfer assertions fail.
- `files`: seven media-classification assertions fail. A direct UniformTypeIdentifiers probe resolves
  png and mov to undeclared dynamic types here, so the unchanged media rule does not recognize them.

The other related checks passed: ask-limits, cable-link, clipboard, darken, door-policy, home-txt,
lock-policy, pointer-control, privacy and viewport-bounds. All 14 helper-script checks passed, as did
compatibility, text-focus and repo-rules. The focused mutants caught 9/9 and the added lock mutants
2/2. Final `git diff --check` is clean. Logs are under `.build/text-focus-*.log`; full per-check logs
are under `.build/checks/<name>/run.log`.

Those nine failed only inside the build agent's sandbox. Outside it, `swift build -c release` and the
whole `Tests/checks/run-all.sh` passed (every check, 2026-12-09).

## Review fixes (2026-12-09)

A second review found four things, fixed before the live run:
- No owner-pid check on the focused element: a web field's element can come from a WebKit helper
  process with another pid, and the app's own focused element is the source's anyway.
- A poll that finds the lock gate closed reads nothing and reports none, but keeps the watcher
  running: a lock that settles back before `lockChanged` runs may never call `textFocusFollow` again.
- Not while the lock's placeholder streams (`placeholderStreams`): the app behind it is not what the
  device sees.
- A source change forgets the old source's state, so a device joining in the next 120 ms is not told
  the previous window's field.

## Live (2026-12-09)

`.build/release/SillHost --remote=7465` (a throwaway identity, beside the installed Sill.app),
paired from a Galaxy Tab S11 Ultra running the Android client with `textFocus` 1 in its hello, the
Desktop streaming. The tablet's `dumpsys input_method` `mInputShown`: a new TextEdit document → true;
Finder in front → false; TextEdit again → true; a new Safari window (its address bar focused) → true;
Finder → false. Screenshots and a screen recording were kept outside the repository.

Not verified: web-page fields (an `<input>` in Safari's content, contenteditable editors), Chromium and
Electron apps (they build their web tree only once asked, `AXManualAccessibility`), password fields'
`secure`, a streamed window rather than the Desktop, and Sill.app (the run was the CLI).
