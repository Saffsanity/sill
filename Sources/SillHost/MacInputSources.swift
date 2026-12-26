import Carbon.HIToolbox
import Foundation

/// This Mac's input sources as InputSourceSwitch weighs them (issue #482), read with Text Input Sources at each
/// switch, on the main actor (its header: a UI application calls it on the main thread alone). Reading them asks for
/// no permission, and nor does selecting one. The first read in a process takes some 65 ms, later ones well under a
/// millisecond (measured on macOS 27.3).
///
/// Which source was selected before the one that is, macOS does not say, so the changes are noted as they come
/// (kTISNotifySelectedKeyboardInputSourceChanged, whoever makes them): the Mac's shortcut goes back to that one.
///
/// A synthetic host reads and changes nothing of the Mac's: it has the sources SILL_TEST_INPUT_SOURCES gives it
/// (TEST ONLY, InputSourceSwitch.testTable), whose selection it keeps to itself, or none.
@MainActor
final class MacInputSources {
    private enum Origin { case mac, test(MacInputSourceTable), none }
    private var origin: Origin
    /// The source selected now, as last seen, and the one before it.
    private var seen: String?
    private var previous: String?
    /// The last source seen that is not plain Latin.
    private var lastOther: String?
    private var observer: NSObjectProtocol?

    init() { origin = .none }

    /// Begins on the Mac's own sources, or on a test host's; what a test host says of it.
    func start(synthetic: Bool, environment env: [String: String]) -> String? {
        if synthetic {
            guard let raw = env["SILL_TEST_INPUT_SOURCES"], !raw.isEmpty else { return nil }
            guard let table = InputSourceSwitch.testTable(raw) else { return "SILL_TEST_INPUT_SOURCES ignored: it does not parse." }
            origin = .test(table)
            note(table.current, in: table.sources)
            return "TEST: input sources from SILL_TEST_INPUT_SOURCES, not this Mac's: " + table.sources.map(\.name).joined(separator: ", ") + "."
        }
        origin = .mac
        noteSelected()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.noteSelected() }
            }
        return nil
    }

    /// Everything a switch to `language` (none: the device's Caps Lock) is judged by, now; nil on a host with no
    /// input sources to speak of.
    func table(for language: String?) -> MacInputSourceTable? {
        switch origin {
        case .none: return nil
        case .test(var table):
            table.previous = previous
            table.lastOther = lastOther
            return table
        case .mac:
            noteSelected()
            var table = MacInputSourceTable(sources: Self.enabled().map(\.source), current: seen, previous: previous)
            table.lastLatin = Self.id(TISCopyCurrentASCIICapableKeyboardInputSource()?.takeRetainedValue())
            table.lastForLanguage = language.flatMap { Self.id(TISCopyInputSourceForLanguage($0 as CFString)?.takeRetainedValue()) }
            table.lastOther = lastOther
            table.shortcut = SymbolicHotKeys.read([InputSourceSwitch.hotKeyID])?[InputSourceSwitch.hotKeyID]
            return table
        }
    }

    /// This Mac's own Caps Lock switches its input source (System Settings › Keyboard › Input Sources: Use the Caps
    /// Lock key to switch to and from ABC), as HIToolbox reads the setting: macOS keeps no value for it until it is
    /// changed, so its own two getters are asked, looked up with `dlsym` as SymbolicHotKeys' are. False without them.
    var capsLockSwitches: Bool {
        switch origin {
        case .none: return false
        case .test(let table): return table.capsLockSwitches
        case .mac: return Self.romanSwitch.map { $0.enabled() != 0 && $0.allowed() != 0 } ?? false
        }
    }

    private typealias Getter = @convention(c) () -> UInt8
    private static let romanSwitch: (enabled: Getter, allowed: Getter)? = {
        guard let toolbox = dlopen("/System/Library/Frameworks/Carbon.framework/Frameworks/HIToolbox.framework/HIToolbox", RTLD_NOW),
              let enabled = dlsym(toolbox, "TISIsRomanSwitchEnabled"), let allowed = dlsym(toolbox, "TISIsRomanSwitchAllowed") else { return nil }
        return (unsafeBitCast(enabled, to: Getter.self), unsafeBitCast(allowed, to: Getter.self))
    }()

    /// Selects a source (InputSourceSwitch.Method.select). False when macOS refuses, or the source is gone.
    func select(_ id: String) -> Bool {
        switch origin {
        case .none: return false
        case .test: pretend(id); return true
        case .mac:
            guard let found = Self.enabled().first(where: { $0.source.id == id }) else { return false }
            return TISSelectInputSource(found.ref) == noErr
        }
    }

    /// A test host's shortcut: what the Mac's would have selected.
    func pretend(_ id: String) {
        guard case .test(var table) = origin else { return }
        table.current = id
        origin = .test(table)
        note(id, in: table.sources)
    }

    private func noteSelected() {
        guard case .mac = origin, let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(), let source = Self.read(current) else { return }
        note(source.id, in: [source])
    }

    private func note(_ id: String?, in sources: [MacInputSource]) {
        guard let id, id != seen else { return }
        previous = seen
        seen = id
        if let source = sources.first(where: { $0.id == id }), !source.plainLatin { lastOther = id }
    }

    /// The keyboard input sources turned on that can be selected, in the Mac's order.
    private static func enabled() -> [(ref: TISInputSource, source: MacInputSource)] {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any,
                      kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else { return [] }
        return list.compactMap { ref in read(ref).map { (ref, $0) } }
    }

    private static func read(_ ref: TISInputSource) -> MacInputSource? {
        guard let id = id(ref) else { return nil }
        let name: String = property(ref, kTISPropertyLocalizedName) ?? id
        let languages: [String] = property(ref, kTISPropertyInputSourceLanguages) ?? []
        let latin: Bool = property(ref, kTISPropertyInputSourceIsASCIICapable) ?? false
        let type: String? = property(ref, kTISPropertyInputSourceType)
        return MacInputSource(id: id, name: name, languages: languages, latin: latin, method: type != kTISTypeKeyboardLayout as String)
    }

    private static func id(_ ref: TISInputSource?) -> String? { ref.flatMap { property($0, kTISPropertyInputSourceID) } }

    private static func property<T>(_ ref: TISInputSource, _ key: CFString) -> T? {
        guard let raw = TISGetInputSourceProperty(ref, key) else { return nil }
        return Unmanaged<AnyObject>.fromOpaque(raw).takeUnretainedValue() as? T
    }
}
