import Foundation
import StreamProtocol

/// The Address name field's editing (Settings › Remote Access › Internet; issue #511). The name was saved on Return alone:
/// Tab, another tab of Settings or the window's close left what was typed in the field, unsaved, and the next launch
/// forgot it. Now the field saves whenever it is left, a name that is no address stays in it with what is wrong with it,
/// and Esc puts the saved name back. Pure (Foundation and StreamProtocol's AddressParser), checked by
/// Tests/checks/address-name; the pane (RemoteAccessPane) says when the field is left.
struct AddressNameEdit: Equatable {
    /// What was typed and not saved; nil while the field shows the saved name.
    private(set) var typed: String?
    /// What is wrong with it, once the field was left.
    private(set) var problem: String?

    /// What the field shows.
    func shown(saved: String) -> String { typed ?? saved }

    /// The field's text changed. The same text again (AppKit hands it over as the editing ends) changes nothing, so what
    /// is wrong with it stays said.
    mutating func type(_ text: String, saved: String) {
        guard text != shown(saved: saved) else { return }
        typed = text
        problem = nil
    }

    /// Return, or the field left (the keyboard went elsewhere, the pane or the window closed): the name to save, without
    /// the spaces around it; nil when there is nothing new to save. An empty one is saved too: no address name.
    mutating func leave(saved: String) -> String? {
        guard let text = typed else { return nil }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        problem = Self.problem(name)
        guard problem == nil else { return nil }
        typed = nil
        return name == saved ? nil : name
    }

    /// Esc: the saved name again.
    mutating func cancel() { typed = nil; problem = nil }

    /// What is wrong with a name, in the pane's words; nil for a good one, and for none.
    static func problem(_ name: String) -> String? {
        guard !name.isEmpty else { return nil }
        switch AddressParser.parse(name) {
        case .success: return nil
        case .failure(.zone): return String(localized: "Remove the part after %: it only works on this network.")
        case .failure: return String(localized: "That doesn’t look like an address. Try home.example.net, or home.example.net:17455.")
        }
    }
}
