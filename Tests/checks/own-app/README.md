# `own-app`

**Checks:** Sill for Mac never opens, moves or asks itself for a device (`OwnApp`, `SillItself`; 2026-12-27, a tap on Sill in a widget crashed it): Sill by its bundle ID in either case, and this process under any other, is refused, no other app is, the CLI's too; the Desktop shows after an ask to bring it and where nothing streams, and no picture is taken away; with a stand-in for macOS's call, its own process never reaches Accessibility while every other app does, once, over 5,000 random pairs; nobody is asked for the text focus while Sill is in front or has the keyboard, nor what lies under a click where a window of its own is, in front or behind. `rules.py`, from the sources: an app's Accessibility element is made in one place, which asks `OwnApp` first; the system-wide one is the text focus reader's and the menu bar's (EmptyMenuBar), each behind the same rule; a launch and a bring are refused before anything is opened, looked for or waited for; the Apps list leaves Sill out; Sill.app's one call to itself stays on the main thread

**Compiles:** `Sources/StreamProtocol/SillItself.swift`, `Sources/SillHost/OwnApp.swift` (`module.txt`, `-package-name sill`)

A new file that needs an app's element takes it from `AppElement.of`; `rules.py` fails otherwise.
