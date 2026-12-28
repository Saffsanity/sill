**Each iPhone and iPad drawn with its own front (2026-12-27, branch `device-symbols` from main at 6c51dac).**Noah, on seeing the setup's new
drawing of the closed Duo: "You did a great job with the new duo in the setup. Make sure you look at all of the other device types and ensure that they are
accurate as well." The setup's pictures are mended on `first-run`, the Macs on `mac-kind`; this is what was already on main.

- **What was wrong:** Sill for Mac's menu, Connection Test and the tour's Settings card drew every iPhone with a Dynamic Island and every iPad without a Home
  button: an iPhone SE, an iPhone 14, an iPhone Duo and a 9th generation iPad all looked like something else.
- **Built:** `DeviceSymbol` (StreamProtocol, both sides): the front of each model that runs iOS 17 or later, by its identifier (Xcode's device files), and Apple's own
  symbol for it (`iphone.gen1` to `.gen3`, `iphone.duo`, `ipad.gen1`, `.gen2`). `DeviceNames.symbol` asks it on the Mac, `ConnectionTestPage` and `TourPolicy` on the
  device. A model it does not know is Apple's plain iPhone or iPad. On an open Duo the tour's row shows the open Duo upright, which is what it asks for.
- **Limit:** Apple has the Duo's symbol from iOS and macOS 27.2 on; before, the Duo is the plain iPhone, as it was.
- **Left alone:** the Devices tab's picture in Settings on the Mac (an iPad and an iPhone, any), the app icons (drawn devices, each as Noah picked it) and the Desktop
  button's picture, which stands for the Desktop.
- **Verified:** `Tests/checks/names` (every such model by name, and that later ones fall back) and `Tests/checks/tour`; the changed files type-check for the iPhone and iPad.
- **Not verified:** photos, queued (next/device-drawings in the handoff).
