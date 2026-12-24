**Mac text focus for opted-in devices (2026-12-09, branch `text-focus`).**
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
- Verified: `swift build -c release` and the whole `Tests/checks/run-all.sh` pass; the text-focus
  check's 9 mutants and lock-policy's 2 new ones are caught.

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
