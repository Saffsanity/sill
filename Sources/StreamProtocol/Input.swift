import Foundation

/// Client → host input. Positions are fractions of the streamed video frame (0…1 across its width
/// and height), whatever size the client draws it at; the host maps them onto the source's screen
/// rectangle. That keeps the client ignorant of Mac geometry and survives window moves.
public enum PointerAction: String, Codable {
    case move       // cursor only (Pencil hover, finger position)
    case leftDown
    case leftUp
    case rightDown
    case rightUp
}

public enum InputEvent: Codable, Hashable {
    case pointer(PointerAction, x: Double, y: Double)

    /// Scroll with the cursor at (x, y). dx/dy are fractions of the frame the content should move,
    /// natural-scrolling sign: positive dy means the content moves down (finger dragged down, or up
    /// while the device's Reverse Scrolling turns its fingers' scrolls around: `ScrollDirection`).
    case scroll(x: Double, y: Double, dx: Double, dy: Double)

    /// Text from the software keyboard. "\n", "\r", "\r\n", "\t" and "\u{8}" (backspace) are
    /// delivered as the matching keys; everything else is typed as Unicode.
    case text(String)

    /// Scroll gesture boundaries, so the Mac sees a trackpad-like gesture (rubber-banding, and
    /// momentum after the fingers lift) rather than a bare wheel. Sent around `.scroll` deltas:
    /// began → deltas… → ended, then optionally momentumBegan → deltas… → momentumEnded, with the
    /// client generating the decaying momentum deltas itself.
    case scrollGesture(ScrollPhase, x: Double, y: Double)

    /// A key by USB HID usage (UIKeyboardHIDUsage.rawValue on iOS) with UIKeyModifierFlags bits,
    /// which are the same bit positions as CGEventFlags for shift/control/option/command.
    case key(hidUsage: UInt16, down: Bool, modifiers: UInt64)

    /// A two-finger pinch, as the Mac's trackpad makes one (the magnify gesture that zooms Maps,
    /// Preview, Safari, Photos): `began` → `changed`… → `ended`, every event of one pinch at one place,
    /// where it began (the point between the fingers on the picture, or the pointer for a trackpad's).
    /// `amount` is the change since the last event as a fraction of the size (+0.05 spreads the content
    /// 5 % larger, -0.05 pinches it 5 % smaller), the unit of `NSEvent.magnification`. A device sends it
    /// only to a host whose window list says `pinch` 1 or more (`Pinch.generation`), and only while its
    /// own Pinch is Zoom on ‹Mac›: an older host cannot decode the case and would drop the message.
    /// Issue #260, PR #261 (mrandika).
    case magnify(PinchPhase, x: Double, y: Double, amount: Double)

    /// Two fingers turning, as the Mac's trackpad makes the rotate gesture (Preview, Photos, Maps):
    /// `began` → `changed`… → `ended`, at one place as a pinch is, and open beside it when one hand
    /// pinches and turns at once. `degrees` is the turn since the last event, counterclockwise positive
    /// as the Mac shows it (`NSEvent.rotation`'s unit and sign; a device's y runs down, so its own angle
    /// turns the other way). Under the same `pinch` as `magnify`, and only while the device's Rotate on
    /// ‹Mac› is on as well. The review of #261, 2026-11-18.
    case rotate(PinchPhase, x: Double, y: Double, degrees: Double)

    /// The device's hardware keyboard switched to `language` (a tag: "zh-Hans", "en-US"; Caps Lock or ⌃Space, which
    /// iPadOS keeps for itself), so the Mac selects the input source that types what comes next as the device means it;
    /// with no language, the device's Caps Lock was pressed as the Mac's own, to and from its Latin source. A device
    /// sends it only to a host whose window list says `inputSource` 1 or more (`InputSource.generation`): an older host
    /// cannot decode the case and would drop the message. Issue #482 (InputSource).
    case inputSource(language: String?)

    /// One press, down and up, of a key of an Apple keyboard's function row as its icon says: brightness, Mission Control,
    /// Spotlight, dictation, Do Not Disturb, the media keys, the volume (`SpecialKey`, by its name; issue #297), with the
    /// modifiers the device holds. A name the host does not know presses nothing there. A device sends it only to a host whose
    /// window list says `specialKeys` 1 or more (`SpecialKey.generation`): an older host cannot decode the case and would drop
    /// the message, so it gets the plain F1 to F12 (`key`).
    case specialKey(name: String, modifiers: UInt64)

    /// Relative pointer movement from a device that is only the Mac's trackpad (`TrackpadOnly`, issue #551):
    /// `dx` and `dy` are fractions of the width of the Mac's main display (`HostSettingsState.pointerDisplayWidth`),
    /// whichever display the pointer is on, positive dx right and positive dy down. Sent only to a host whose window list says `trackpad` 1 or more while Trackpad Only is on:
    /// an older host cannot decode the case and would drop the message.
    case nudge(dx: Double, dy: Double)
}

/// Where a two-finger pinch or turn is (`InputEvent.magnify`, `.rotate`): NSEvent's phases of a gesture.
public enum PinchPhase: String, Codable, Sendable {
    case began, changed, ended
}

public enum Pinch {
    /// `WindowList.pinch` from a host that takes `InputEvent.magnify` and `InputEvent.rotate`.
    public static let generation = 1
}

public enum ScrollPhase: String, Codable {
    case began, ended, momentumBegan, momentumEnded
}
