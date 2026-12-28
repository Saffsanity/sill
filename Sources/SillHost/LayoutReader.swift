import Foundation
import Carbon.HIToolbox
import StreamProtocol

/// The Mac's keyboard layout as LayoutKeys' table, and whether an input method is in use, read with Text Input
/// Sources on the main actor (Sill.app's main thread runs the run loop that keeps them current; the CLI has none,
/// so its reading may lag a change of input source: a developer tool). Read once per text a device sends; the
/// table is made again only when the layout's ID changes (the first read in a process takes about 50 ms, later
/// ones well under a millisecond: docs/steps/2026-12-15-typed-keys.md).
///
/// The layout is TISCopyCurrentKeyboardLayoutInputSource's: the plain layout in use, or an input method's own
/// ASCII-capable layout, which is what a password field types with while an input method is selected.
@MainActor
final class LayoutReader {
    private var layoutID: String?
    private var layout = CombinationKeys.Layout()

    /// The table of the layout in use now.
    func current() -> [Character: LayoutKeys.Press] { whole().typed }

    /// The same with what its keys are while ⌘ is down, for a combination named by its character (CombinationKeys).
    func whole() -> CombinationKeys.Layout {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return CombinationKeys.Layout() }
        let id = Self.string(source, kTISPropertyInputSourceID) ?? ""
        if id == layoutID { return layout }
        layoutID = id
        layout = Self.read(source)
        return layout
    }

    // MARK: The legends (KeyLegends, issue #403)

    private var legendsID: String?
    private var legends: KeyLegends?
    /// TEST ONLY (`SILL_TEST_LAYOUT`, a synthetic host): the installed layout with this input source ID in place of the one in
    /// use, read and never selected.
    private var testLayoutID: String?

    /// What the layout in use types with each key that a device's own keyboard draws, or nil for a US keyboard's: read again
    /// only when the layout's ID changes. An input method's is its own ASCII-capable layout, whose keys it composes from.
    func keyLegends() -> KeyLegends? {
        guard let source = testLayoutID.flatMap(Self.installed) ?? TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return nil }
        let id = Self.string(source, kTISPropertyInputSourceID) ?? ""
        if id == legendsID { return legends }
        legendsID = id
        legends = Self.readLegends(source)
        return legends
    }

    /// TEST ONLY: see `testLayoutID`; the line it says, nil without the variable.
    func startTest(synthetic: Bool, environment env: [String: String]) -> String? {
        guard let id = env["SILL_TEST_LAYOUT"], !id.isEmpty else { return nil }
        guard synthetic else { return "SILL_TEST_LAYOUT ignored: only a --synthetic host takes it." }
        guard Self.installed(id) != nil else { return "SILL_TEST_LAYOUT ignored: this Mac has no layout \(id)." }
        testLayoutID = id
        return "TEST: the caps of a device's keyboard as the layout \(id) types them, not this Mac's own."
    }

    private static func installed(_ id: String) -> TISInputSource? {
        let wanted = [kTISPropertyInputSourceID as String: id] as CFDictionary
        return (TISCreateInputSourceList(wanted, true)?.takeRetainedValue() as? [TISInputSource])?.first
    }

    private static func readLegends(_ source: TISInputSource) -> KeyLegends? {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        let kind = UInt32(LMGetKbdType())
        return data.withUnsafeBytes { buffer -> KeyLegends? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            return KeyLegends.read { usage, shift in
                guard let key = KeyStrokes.virtualKeys[usage] else { return nil }
                var dead: UInt32 = 0, length = 0
                var units = [UniChar](repeating: 0, count: 4)
                // A dead key's accent as itself: it is what stands on the key.
                let status = UCKeyTranslate(layout, key, UInt16(kUCKeyActionDown), shift ? 0x02 : 0, kind,
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, units.count, &length, &units)
                guard status == noErr, length > 0 else { return nil }
                return String(utf16CodeUnits: units, count: length)
            }
        }
    }

    /// An input method is the Mac's input source now: the selected keyboard input source is not a plain layout.
    func inputMethod() -> Bool {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let type = Self.string(source, kTISPropertyInputSourceType) else { return false }
        return type != (kTISTypeKeyboardLayout as String)
    }

    private static func read(_ source: TISInputSource) -> CombinationKeys.Layout {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return CombinationKeys.Layout() }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        let kind = UInt32(LMGetKbdType())
        return data.withUnsafeBytes { buffer -> CombinationKeys.Layout in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return CombinationKeys.Layout() }
            return CombinationKeys.Layout { key, shift, option, command in
                var dead: UInt32 = 0
                var length = 0
                var units = [UniChar](repeating: 0, count: 4)
                // UCKeyTranslate's modifier state: Carbon's cmdKey (0x100), shiftKey (0x200) and optionKey (0x800), shifted right by 8.
                let state: UInt32 = (command ? 0x01 : 0) | (shift ? 0x02 : 0) | (option ? 0x08 : 0)
                let status = UCKeyTranslate(layout, key, UInt16(kUCKeyActionDown), state, kind, 0,
                                            &dead, units.count, &length, &units)
                // A dead key types nothing and leaves its state set: left out, whatever it would make.
                guard status == noErr, dead == 0, length > 0 else { return nil }
                return String(utf16CodeUnits: units, count: length)
            }
        }
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }
}
