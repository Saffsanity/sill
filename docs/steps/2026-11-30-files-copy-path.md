**Files: Copy Path on saved transfers relaying into Paste on ‹Mac› (2026-11-30, branch `feat/files-copy-path` from `files` at 52b94ec).**
When sending files or photos from iPhone/iPad to a Mac to reference in a coding agent, terminal, or chat prompt, `FileChip` showed `"Saved in Downloads › Sill"` for 6 seconds with no way to copy the saved POSIX path(s), requiring the person to inspect `~/Downloads/Sill` on the Mac or type filenames by hand.

- **Wire & pure path formatting (`Sources/StreamProtocol/Files.swift`, `FilePolicy.swift`, `Sources/SillHost/FileHub.swift`):**
  - Adds optional `folder: String?` on `FileTransfer.done` (kind 49 JSON, backward-compatible when omitted) populated from `FileStore.destination.path` (`~/Downloads/Sill` or a custom folder chosen in Settings › General).
  - Adds `FilePolicy.shellFormatPaths(_:)`: clean UTF-8 absolute paths without whitespace or shell metacharacters stay unquoted (`/Users/me/Downloads/Sill/合同.pdf`); paths containing spaces, parentheses, newlines, or shell metacharacters are POSIX single-quoted with embedded `'` escaped as `'\''`; multiple paths join with spaces; relative or NUL-bearing paths return `nil`.
- **Chip action & native `ClipboardChip` relay (`iOSClient/FileChip.swift`, `FilesCopy+Device.swift`, `StreamClient+Files.swift`, `StreamClient.swift`):**
  - When a completed non-drop transfer reports `folder` and `kept`, `FileChip.result` offers `Copy Path` (`Copy Paths` for multiple files) plus a `Dismiss` (`✕`) button and extends the result chip's lifetime to 12 s (indefinite while VoiceOver runs).
  - Tapping `Copy Path` writes the formatted path(s) to the local iOS pasteboard (`localOnly`, `ClipboardPolicy.deviceExpiry`) and sends them to the Mac pasteboard (`kind 32`) when `Share Clipboard` is on, without firing premature `⌘V`.
  - When Sill's native `ClipboardChip` (`Paste on ‹Mac›`) is eligible (`ClipboardPolicy.offersChip`), `copySavedFilePaths()` dismisses the `Saved` chip and calls `lookAtClipboard(why:)` so the person can focus any Mac input field and tap Sill's existing `Paste` button (`⌘V`) in one step; when clipboard sync is off, it flashes a 1.5 s `"Path copied."` confirmation and announces it to VoiceOver.
- **Verified:**
  - `Tests/checks/files/run.sh` and `--mutants`, `Tests/checks/file-hub/run.sh` and `--mutants`, and `Tests/checks/repo-rules/run.sh`.
  - `swift build` and unsigned iOS Simulator `xcodebuild` (`CODE_SIGNING_ALLOWED=NO`).
  - Live on-device verification on iPhone Duo (`iPhone19,4`, iOS 27.2.1) in both full-screen and landscape split-keyboard layouts.
