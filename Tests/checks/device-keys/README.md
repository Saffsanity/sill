# `device-keys`

**Checks:** a key typed on a device never acts on Sill for Mac itself. In a process with no window that posts nothing to the Mac, key events made as `InputInjector` makes them go through AppKit's own queue to Sill's real main menu: without the guard a device's ⌘Q quits Sill and its ⌘, opens Settings; with it none of ⌘Q ⌘W ⌘M ⌘, does anything, while the same keys from the Mac's keyboard, and another app's, still do. What is held back while a menu of Sill's own is open (keys and text, never the up of a key that is down, nothing at a locked Mac), read from the real run loop's mode; the lines, each said once; and that the injector, Sill.app and the text focus use the rule.

**Compiles:** `Sources/SillHost/DeviceKeys.swift`, `Sources/SillMenuBar/DeviceKeyGuard.swift`, `Sources/SillMenuBar/MainMenu.swift` and StreamProtocol as one module, with DarkenPolicy's tag copied from its file (build.sh)
