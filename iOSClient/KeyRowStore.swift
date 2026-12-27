import Combine
import Foundation

/// The key rows this device keeps (KeyRowLayout), one for each of its screens, never sent anywhere: a device's keys are its own
/// (Noah, 2026-12-27: "I am totally cool with the settings being independent on devices"). None saved for a screen is the row as
/// Sill draws it by itself (PhoneKeyRow), untouched: nothing is saved before a person changes something, and Reset Key Row takes
/// it away again. Every change can be undone while Sill runs.
///
/// Read by the key rows on the stream screen and by the editor in Settings, on the main thread; what they draw changes only as a
/// layout does. Foundation and Combine only (Tests/checks/key-row-layout).
final class KeyRowStore: ObservableObject {
    static let shared = KeyRowStore(.standard)

    typealias Slot = KeyRowLayout.Slot
    @Published private(set) var layouts: [Slot: KeyRowLayout] = [:]
    @Published private(set) var past: [[Slot: KeyRowLayout]] = []
    static let mostPast = 60

    private let defaults: UserDefaults
    /// The screens whose saved layout this Sill cannot read: kept as it is until the person makes another for that screen.
    private var unread: Set<Slot> = []

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        for slot in Slot.allCases {
            guard let data = defaults.data(forKey: Self.key(slot)) else { continue }
            if let saved = try? JSONDecoder().decode(KeyRowLayout.self, from: data) { layouts[slot] = saved } else { unread.insert(slot) }
        }
    }

    static func key(_ slot: Slot) -> String { "Sill.keyRow." + slot.rawValue }

    /// What the Mac this device streams from says it does for a key (KeyRowKey.Need.mac): nothing yet. The Mac's side of those keys
    /// is a draft of its own; the one that joins the two says it here.
    static let macDoes: Set<String> = []

    /// `layout` for `slot` from now on; nil, Sill's own row.
    func set(_ layout: KeyRowLayout?, for slot: Slot) {
        guard layouts[slot] != layout else { return }
        remember()
        layouts[slot] = layout
        save()
    }

    func undo() {
        guard let last = past.popLast() else { return }
        layouts = last
        save()
    }

    /// One of Settings' switches that change the row (Arrow Keys, Function Keys, Sound Key), turned: Sill's own row reads the
    /// switch itself, and in a row of one's own the switch puts those keys in, or takes them out.
    /// Arrow Keys is the phone's row's alone: the halves have the arrows whatever it says.
    func turn(_ keys: [String], on: Bool, in slots: [Slot] = Slot.allCases) {
        var changed = layouts
        for slot in slots { changed[slot] = layouts[slot]?.with(keys, on: on) }
        guard changed != layouts else { return }
        remember()
        layouts = changed
        save()
    }

    /// Whether the row of `slot` has all the keys a switch adds; nil where it is Sill's own, and the switch says.
    func has(_ keys: [String], in slot: Slot) -> Bool? {
        layouts[slot].map { layout in keys.allSatisfy { key in layout.all.contains { $0.key == key } } }
    }

    private func remember() {
        past.append(layouts)
        if past.count > Self.mostPast { past.removeFirst() }
    }

    private func save() {
        for slot in Slot.allCases {
            if let layout = layouts[slot], let data = try? JSONEncoder().encode(layout) {
                defaults.set(data, forKey: Self.key(slot))
                unread.remove(slot)
            } else if !unread.contains(slot) { defaults.removeObject(forKey: Self.key(slot)) }
        }
    }

    #if DEBUG
    /// A layout for a photo or a mockup, never saved.
    func show(_ layout: KeyRowLayout, for slot: Slot) { layouts[slot] = layout }
    #endif
}
