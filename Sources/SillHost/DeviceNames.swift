import Foundation
import StreamProtocol

/// What the Mac calls each device (docs/names-plan.md, "DeviceNames"): a paired device by the Mac's own name
/// for it while its person renamed it here, else by the name the device gave itself, else by its model
/// description ("iPad (iPad15,7)"), as before names; an unpaired session by its model description alone. A
/// device's own name is taken only from a key on this Mac's trust list. Pure (Foundation and StreamProtocol):
/// Tests/checks/names.
package enum DeviceNames {
    /// A record's name is the Mac's own (Rename in Settings › Devices). A record from before names reads as
    /// renamed exactly when its model is gone: 0.6.x's rename dropped it, and a device's own name must never
    /// replace a name the Mac's person chose.
    package static func isRenamed(_ d: PairedDevice) -> Bool { d.renamed ?? (d.model == nil) }

    /// The Devices pane's title, the card's and the header's: the Mac's name for it while renamed, else its own
    /// name, else "iPad (iPad15,7)" as before.
    package static func shown(_ d: PairedDevice) -> String {
        if isRenamed(d), !d.name.isEmpty { return d.name }
        if let own = NameRules.own(d.ownName) { return own }
        return d.displayName
    }

    /// What a hello or a stats report says of the device's own name.
    package enum Heard: Equatable {
        /// Nothing: no `name` key (an older device, or a session not pinned to this Mac's key), or a key not on
        /// the trust list. The record keeps what it has.
        case silent
        /// Its own name now, nil for none ("" on the wire, or only "iPad").
        case named(String?)
    }

    /// A device's own name as heard in its hello or its stats: taken only while its key is on the trust list
    /// (`paired`); from a plain door, an unpaired key at an open door or a test client without a paired
    /// identity, nothing.
    package static func heard(_ raw: String?, paired: Bool) -> Heard {
        guard paired, let raw else { return .silent }
        return .named(NameRules.own(raw))
    }

    /// "iPad" from "iPad15,7", "iPhone" from "iPhone16,1": the word a record falls back to when its device
    /// drops its own name or the Mac's person uses the device's name and it has none.
    package static func word(model: String?) -> String {
        let id = model ?? ""
        for w in ["iPhone", "iPad", "iPod", "RealityDevice"] where id.hasPrefix(w) { return w == "RealityDevice" ? "Apple Vision Pro" : w }
        return "Device"
    }

    /// The record after its device named itself `own` (nil: it gives no name now) in a session of its key.
    /// Renamed, its `name` stays the Mac's; otherwise `name` follows, so an older Sill reading the list shows
    /// the same. A record from before names is judged once (`renamed` written) before its model is filled in
    /// from the session (`modelID`), which 0.6.x's rename had dropped.
    package static func hearing(_ d: PairedDevice, own: String?, modelID: String?) -> PairedDevice {
        var n = d
        if n.renamed == nil { n.renamed = isRenamed(d) }
        n.ownName = NameRules.own(own)
        if n.model == nil, let id = modelID.map(NameRules.clean), !id.isEmpty { n.model = id }
        if n.renamed != true { n.name = n.ownName ?? word(model: n.model) }
        return n
    }

    /// Rename in Settings › Devices: the Mac's own name for the device, kept with its model; nil for a name
    /// empty after cleaning (refused, as before), and for the name the device already shows by itself (Return pressed in
    /// the field with nothing typed): taken as a rename, it kept the name here when the device later changed its own.
    package static func renaming(_ d: PairedDevice, to raw: String) -> PairedDevice? {
        let clean = NameRules.clean(raw)
        guard !clean.isEmpty else { return nil }
        if !isRenamed(d), clean == NameRules.clean(shown(d)) { return nil }
        var n = d
        n.name = clean
        n.renamed = true
        return n
    }

    /// Use “‹own›”: the Mac's name for it gone, the device's own name (else its word) shown again.
    package static func usingOwn(_ d: PairedDevice) -> PairedDevice {
        var n = d
        n.renamed = false
        n.name = NameRules.own(d.ownName) ?? word(model: d.model)
        return n
    }

    /// A pairing of a key (`new`, made from its request): the same key's record (`old`) keeps the Mac's name
    /// for it while renamed, and the iPhone or iPad it runs on over the cable; the request's name is the device's
    /// own name now. A new key is a new record, as before.
    package static func repaired(old: PairedDevice?, new: PairedDevice) -> PairedDevice {
        var n = new
        n.ownName = NameRules.own(new.name)
        n.cableDevice = old?.cableDevice ?? new.cableDevice
        if let old, isRenamed(old) {
            n.name = old.name
            n.renamed = true
        } else {
            n.renamed = false
        }
        return n
    }

    /// The detail line's start for a renamed device whose own name differs: "Calls itself “Noah’s iPad”"; nil
    /// otherwise.
    package static func callsItself(_ d: PairedDevice) -> String? {
        guard isRenamed(d), let own = NameRules.own(d.ownName), own != d.name else { return nil }
        return String(localized: "Calls itself \u{201C}\(own)\u{201D}")
    }

    /// The Use “‹own›” item's words, or nil when there is nothing to go back to.
    package static func useOwnTitle(_ d: PairedDevice) -> String? {
        guard isRenamed(d) else { return nil }
        if let own = NameRules.own(d.ownName) { return String(localized: "Use \u{201C}\(own)\u{201D}") }
        return String(localized: "Use the Device\u{2019}s Name")
    }

    /// Two devices that would read alike: each gets its model, then its key's first characters
    /// ("iPad · iPad15,7 · 5KD2Q7"), so two iPads that give no name are told apart (#118). `items` in display
    /// order; the result by id.
    package struct Item: Equatable {
        package var id: String, title: String, model: String?, key: String
        package init(id: String, title: String, model: String?, key: String) {
            self.id = id; self.title = title; self.model = model; self.key = key
        }
    }
    package static func distinct(_ items: [Item]) -> [String: String] {
        var out: [String: String] = [:]
        let byTitle = Dictionary(grouping: items, by: { $0.title })
        for item in items {
            guard (byTitle[item.title]?.count ?? 0) > 1 else { out[item.id] = item.title; continue }
            var t = item.title
            if let m = item.model, !m.isEmpty, !t.contains(m) { t += " \u{00B7} \(m)" }
            let sameAfterModel = byTitle[item.title]!.filter { other in other.model == item.model }.count > 1
            if sameAfterModel { t += " \u{00B7} \(item.key)" }
            out[item.id] = t
        }
        return out
    }

    // MARK: A pairing ask

    /// The device a pairing ask is from, as Sill's menu writes it: the name it gives itself in quotes ("“Den”"), as the
    /// Devices pane quotes a device's own name, else its model's word bare ("iPad").
    package static func asker(own: String, model: String?) -> String {
        if let n = NameRules.own(own) { return "\u{201C}\(n)\u{201D}" }
        let w = word(model: model)
        if w != "Device" { return w }
        let plain = NameRules.clean(own)
        return plain.isEmpty ? w : plain
    }

    /// The menu's ask: "“Den” Wants to Pair", "iPad Wants to Pair".
    package static func askTitle(_ asker: String) -> String { String(localized: "\(asker) Wants to Pair") }

    /// Its line while this Mac is locked: "…tap it on “Den” again.", "…tap it on the iPad again."
    package static func askLockedLine(_ asker: String) -> String {
        String(localized: "Unlock this Mac, then tap it on \(asker.hasPrefix("\u{201C}") ? asker : String(localized: "the \(asker)")) again.")
    }

    // MARK: The card and the header

    /// The card's name for a session: a paired key's shown name, else the device's model description, else nil
    /// (its address shows).
    package static func card(paired: PairedDevice?, model: String?) -> String? {
        if let paired { return shown(paired) }
        let m = model.map { SafeText.label($0) } ?? ""
        return m.isEmpty ? nil : m
    }

    /// The header's short name: "iPad" from the model description "iPad (iPad14,1)", a chosen name whole
    /// ("Noah (work)" stays).
    package static func short(_ name: String, model: String?) -> String {
        guard name == model else { return name }
        let cut = name.components(separatedBy: " (").first ?? name
        return cut.isEmpty ? name : cut
    }

    /// The short name of a device known by one string alone (a transfer's, a target's for files, the camera's): "iPad" from
    /// the model description "iPad (iPad14,1)" or "iPad (iPad16,6 simulator)", every other name whole. Until 2026-12-25 each
    /// was cut at its first " (", so "iPad (Noah)" and "iPad (work)" were both "iPad" in the menu that sends them files.
    package static func short(_ name: String) -> String {
        guard name.hasSuffix(")"), let open = name.range(of: " ("), open.lowerBound > name.startIndex else { return name }
        let word = name[..<open.lowerBound], inside = name[open.upperBound...]
        guard inside.hasPrefix(word), inside.dropFirst(word.count).first.map({ $0.isASCII && $0.isNumber }) == true else { return name }
        return String(word)
    }

    /// The card's symbol, from the model, never from a name: "iphone" or "ipad".
    package static func symbol(model: String?, name: String) -> String {
        (model ?? name).localizedCaseInsensitiveContains("iphone") ? "iphone" : "ipad"
    }

    // MARK: Writing the trust list

    /// How often a device's change of its own name counts, in seconds: it names itself in every report, so a name that
    /// came too soon counts with a later one, and a device that sends another each time neither fills the log nor has the
    /// list told to every other device each second (the security review of 2026-12-21, finding 10).
    package static let hearEvery: Double = 10
    package static func hearsChange(last: Double?, now: Double) -> Bool {
        last.map { now < $0 || now - $0 >= hearEvery } ?? true
    }

    /// A device that changes its name often costs one keychain write a minute at most: the record changes in
    /// memory at once, and is written this long after the last write of its key (0: now).
    package static let writeEvery: Double = 60
    package static func writeDelay(lastWrite: Double?, now: Double) -> Double {
        guard let lastWrite else { return 0 }
        return max(0, writeEvery - (now - lastWrite))
    }
}

/// The words of the Mac's own name for Sill (Settings › General's Name; docs/names-plan.md, "The words"). Pure:
/// Tests/checks/names.
package enum MacNameWords {
    /// Under the field: what the name is for, who sees it, and what an empty field means.
    package static func footnote(computer: String) -> String {
        String(localized: "Your iPhone and iPad list this Mac by this name, and anyone on your network with Sill can see it. Leave it empty to use this Mac\u{2019}s name, \u{201C}\(computer)\u{201D}.")
    }

    /// When the network registered the wanted name with a number (another device has it, so mDNS added
    /// " (2)"): one line; nil while they agree, nothing is registered, or the name registered is another one: the old name,
    /// for the moment a rename takes to reach the network, which is no other device's doing.
    package static func clash(wanted: String, registered: String?) -> String? {
        guard let registered, registered != wanted, numbered(registered, of: wanted) else { return nil }
        return String(localized: "Another device on your network uses \u{201C}\(wanted)\u{201D}, so this Mac shows as \u{201C}\(registered)\u{201D}.")
    }

    /// Whether `name` is `wanted` with a number, "Kitchen (2)" of "Kitchen": a wanted name near Bonjour's 63 bytes is cut to
    /// make room for the number.
    private static func numbered(_ name: String, of wanted: String) -> Bool {
        guard name.hasSuffix(")"), let open = name.range(of: " (", options: .backwards) else { return false }
        let number = name[open.upperBound...].dropLast(), base = name[..<open.lowerBound]
        guard !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        return base == wanted || (wanted.utf8.count > 56 && !base.isEmpty && wanted.hasPrefix(base))
    }
}
