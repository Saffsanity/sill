**Sill says where macOS 27 keeps Accessibility (2026-12-24, branch `macos-27-3-accessibility-place` from main at c325b0c).**

- **What was wrong.** On macOS 27 System Settings › Privacy & Security has the permission under another name: Device Control and
  Data Access on 27.0 to 27.2, System & App Protection Override from 27.3, where the list called Accessibility is only for
  assistive apps. Sill still named Accessibility: in the note a device shows in place of the menus, the CLI's two lines and the
  support page. Settings › Permissions' button opens the right list, but the row did not say what to do there.
- **What it is now.** `AccessibilityPlace` (pure) gives the list's name by macOS version. The note and the CLI's lines use it, and
  the row says where to go while it is not allowed, on 27.3 with the way there: +, Sill, Override System Protections (not Choose
  Apps, which is for control of picked apps only). Up to macOS 26 every word is as before.
- **What stays.** The permission: Sill posts input and moves windows, so it needs it. AXIsProcessTrusted, the
  `Privacy_Accessibility` link, the `tccutil` service, and the name Accessibility for the permission in Sill's own words. Nothing
  on the wire changes: the note is text, shown as it comes. The developer tools (PenProbe, VirtualDisplayProbe, the probes in
  Scripts) keep their old words.
- **Verified**: the release build; `menus` with the places and words as cases, and its five new mutants caught; run-all; the row's
  previews (`pane-permissions-accessibility-<allowed|macos26|macos270|macos273>`).
- **Untested**: a grant given to Sill itself on 27.3, and Choose Apps there. The names and the + menu were read on macOS 27.3
  (26C62); 27.0 to 27.2's name is from Apple's and Microsoft's documentation.
