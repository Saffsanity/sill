# `trackpad-pointer`

**Checks:** where the input of a device that is only the Mac's trackpad lands (kind 65, `TrackpadOnly`; issue #551): a movement (`InputEvent.nudge`) from the Mac's own pointer, by fractions of the main display's width, the one the device is told, on whichever display it is; every other event at the pointer whatever place it carries, its other values kept; the place remembered while the pointer reads late, and over a slow stroke whose steps are under a pixel, and given up when the Mac's own mouse moved it or the clock went back; onto a display beside this one at that display's scale, and held along an edge or past a corner with nothing there; a movement that is no number, one too long, a pointer on no display, a display with no size, no display at all

**Compiles:** `Sources/StreamProtocol`, `Sources/SillHost/TrackpadPointer.swift`
