import Foundation
import Carbon.HIToolbox
import CoreGraphics

/// The Mac's keyboard layout as UnlockKeys needs it: which key types each character, with Shift, Option or both
/// at most, and no dead key (an accent that waits for the next key is left out). Read with Text Input Sources
/// on the main thread (the coordinator's), made again only when the layout's ID changes, as #258 (mrandika) does.
///
/// The layout read is this session's keyboard layout (TISCopyCurrentKeyboardLayoutInputSource: an input method's
/// own ASCII-capable layout when one is in use, as a password field types with). macOS's lock screen has its own
/// input menu and types with the layout it shows; whether that is always this session's is not known here (it
/// cannot be tried without locking a Mac) and is a step for Noah (docs/unlock-biometric-plan.md).
@MainActor
final class UnlockLayout {
    private var layoutID: String?
    private var table: [Character: UnlockKeys.Press] = [:]

    /// The table of the layout in use now.
    func current() -> [Character: UnlockKeys.Press] {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return [:] }
        let id = Self.string(source, kTISPropertyInputSourceID) ?? ""
        if id == layoutID { return table }
        layoutID = id
        table = Self.read(source)
        return table
    }

    /// Caps Lock on at the Mac, read from its HID state (no permission).
    static func capsLockOn() -> Bool {
        CGEventSource.flagsState(.hidSystemState).contains(.maskAlphaShift)
    }

    private static func read(_ source: TISInputSource) -> [Character: UnlockKeys.Press] {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var out: [Character: UnlockKeys.Press] = [:]
        data.withUnsafeBytes { buffer in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            for (shift, option) in [(false, false), (true, false), (false, true), (true, true)] {
                for code in UInt16(0)..<UInt16(127) where !UnlockKeys.keypad.contains(code) {
                    guard let character = character(code, shift: shift, option: option, layout: layout) else { continue }
                    let press = UnlockKeys.Press(virtualKey: code, shift: shift, option: option)
                    if UnlockKeys.better(press, than: out[character]) { out[character] = press }
                }
            }
        }
        return out
    }

    private static func character(_ code: UInt16, shift: Bool, option: Bool,
                                  layout: UnsafePointer<UCKeyboardLayout>) -> Character? {
        var dead: UInt32 = 0
        var length = 0
        var units = [UniChar](repeating: 0, count: 4)
        // UCKeyTranslate's modifier state: Carbon's shiftKey (0x200) and optionKey (0x800), shifted right by 8.
        let state: UInt32 = (shift ? 0x02 : 0) | (option ? 0x08 : 0)
        let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), state,
                                    UInt32(LMGetKbdType()), 0, &dead, units.count, &length, &units)
        guard status == noErr, dead == 0, length == 1 else { return nil }
        let string = String(utf16CodeUnits: units, count: length)
        guard string.count == 1, let character = string.first,
              let scalar = character.unicodeScalars.first, scalar.value >= 0x20, scalar.value != 0x7F else { return nil }
        return character
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }
}
