# The private calls Sill for Mac leans on

Calls of macOS's that Apple does not publish. Each is looked up by its name as Sill runs (`dlsym`), never linked, so a macOS without one still
starts Sill and only what needs it goes. A new one is Noah's decision, and gets a line here.

| What for | The call | Where | Without it |
|---|---|---|---|
| **Dark Mode key** | `SLSSetAppearanceThemeLegacy` (SkyLight) | `MacAppearance.swift`, `MacKeyDoer.swift` | No device is offered the key |
| macOS's own keyboard shortcuts, read | `CGSGetSymbolicHotKeyValue`, `CGSIsSymbolicHotKeyEnabled` (SkyLight) | `SymbolicHotKeys.swift` | The shortcuts macOS comes with are used |
| Desktops and full screen, read; a window's app brought forward | `SLSCopyManagedDisplaySpaces` and others | `SpaceReader.swift` | See the file |
| Locking the Mac | `SACLockScreenImmediate` (login) | `ScreenLocker.swift` | See the file |
| Hiding the pointer while the screen is dark | `PointerCalls` | `PrivacyCurtain.swift` | See the file |
| A permission's state, read without asking | `TCCAccessPreflight`, `TCCAccessRequest` (TCC) | `SpeakerTap.swift`, `RemovableVolumesAccess.swift` | See the files |
| Caps Lock as the input source's switch, read | `TISIsRomanSwitchEnabled`, `TISIsRomanSwitchAllowed` | `MacInputSources.swift` | It counts as off |
| Sill's own display | `CGVirtualDisplay` and its settings (CoreGraphics; Objective-C classes) | `VirtualDisplay.swift` | No Virtual Desktop |

## Dark Mode

**Why a private call.** Noah, 2026-12-27: "I think you can use the private call for now, and if it breaks in a future version, we should have
tooling that checks that and figure out a new solution." The published way is an Apple event to System Events, for which macOS asks the person a
permission (Automation), and the key row's keys ask for none. A shortcut of the person's own (Shortcuts, "Set Appearance") does it too.

**How to tell that it broke.**

- **The check** `Tests/checks/private-calls` looks the name up on the Mac it runs on, and never calls it. GitHub runs it with every pure check, so it
  fails the day the runner's macOS drops or renames the call. A beta of the next macOS: run it there by hand.
- **Sill.log**, at Sill's start: "Dark Mode: macOS 28.0 has no SLSSetAppearanceThemeLegacy, so no device is offered the Dark Mode key."
- **Sill.log**, at a press: "… was found and asked for dark, but the Mac is still light." The call is there and does nothing. The device says that this version
  of macOS doesn't let Sill switch anymore. No check can see this one: it takes a press.

**Then**: look for what System Settings › Appearance calls on that macOS, else take the key out (`MacKeyPolicy.offered`), or ask Noah about the
permission.
