**Use the Mac's Pointer: an iPad's mouse or trackpad shows the Mac's pointer over the picture (2026-12-29, branch `mouse-mac-cursor` from main at 4bb0e6e5).**
Issue #424 (guittare): with a mouse connected, the pointer stays iPadOS's whatever the Mac's app shows (Illustrator's tools).
Noah: "Using the Mac's shape there is a good idea; I'll keep this open for it."

- **What:** a switch, Use the Mac's Pointer, off unless turned on, last in Settings › Touch and Trackpad on an iPad. This
  iPad's own, never sent; nothing on the wire: the shape is kind 14's, which every device gets already.
- **How:** the one pointer sprite stands in for iPadOS's pointer over the picture (`PointerPresence.Origin.mouse`), and a
  `UIPointerInteraction` hides iPadOS's there. A custom `UIPointerShape` was no way: it is a path in one colour, never an image.
- **iPadOS's pointer is hidden only while the sprite stands in for it** (`InputOverlayView.mouseShown`). Whatever clears the
  sprite (typing, a hardware key, a finger, the letterbox, leaving the picture) brings iPadOS's back at once, and so does
  nothing streaming or a locked Mac's cover, where the sprite can't be seen (`MousePointer.standsIn`; the review found both
  left no pointer at all). A scroll or a pinch of the same mouse or trackpad keeps the sprite.
- **Known and left:** when the Mac's own mouse takes the pointer off the streamed window, neither shows until the iPad's
  mouse moves. A finger on Sill's trackpad while the mouse rests: the trackpad's pointer alone shows.
- **An iPad alone:** an iPhone's mouse is AssistiveTouch's, a finger to every app. On a Mac the pointer is the Mac's.
- **The issue's other line,** a first Magic Mouse that doesn't scroll, is not touched: Noah asked whether it scrolls in Safari.
- **Verified:** `pointer-presence`, `settings-menus`, `settings-favorites`, `lost-input`, `wire-registry`, `localization`; the
  iOS app builds.
- **Untested, for an iPad with a mouse, and it needs one before it ships:** that iPadOS hides its pointer as asked, in Direct
  Touch and in Trackpad mode (the pad lies over the input view there); how far the sprite trails the hand, as iPadOS draws
  its own pointer ahead of the app; a click and a drag, where the hover may end; a zoomed picture. The new words are English
  in every language until someone translates them.
