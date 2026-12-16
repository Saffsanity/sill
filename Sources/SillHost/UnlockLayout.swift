import CoreGraphics

/// What the unlock reads of this Mac's keyboard besides the layout: Caps Lock. The layout's table is typed text's
/// (LayoutKeys), read by the injector's one LayoutReader (`InputInjector.layoutTable`), so a password and typed text
/// go out with the same keys (#556's audit, "One table for typed text and the unlock's password").
///
/// macOS's lock screen has its own input menu and types with the layout it shows; whether that is always this
/// session's is not known here (it cannot be tried without locking a Mac) and is a step for Noah
/// (docs/unlock-biometric-plan.md).
enum UnlockLayout {
    /// Caps Lock on at the Mac, read from its HID state (no permission).
    static func capsLockOn() -> Bool {
        CGEventSource.flagsState(.hidSystemState).contains(.maskAlphaShift)
    }
}
