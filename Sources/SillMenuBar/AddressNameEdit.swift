import Foundation
import StreamProtocol

/// The Address name field's editing (Settings › Remote Access › Internet; issue #511). The name was saved on Return alone:
/// Tab, another tab of Settings or the window's close left what was typed in the field, unsaved, and the next launch
/// forgot it. Now the field saves whenever it is left, a name that is no address stays in it with what is wrong with it,
/// and Esc puts the saved name back. And the row's own words (`needed`, `title`, `help`): where the router did not say its
/// internet address, they ask for it. Pure (Foundation and StreamProtocol's AddressParser), checked by
/// Tests/checks/address-name; the pane (RemoteAccessPane) says when the field is left and whether the router said.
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

    // MARK: The row's words

    /// Whether this field is the only way the devices get the address a port forward opens: the router was asked for its
    /// internet address and did not say (`routerSilent`, HostStatus.Router.noAnswer), and no name is saved. The row then
    /// asks for the address in so many words. Issue #511, its second half: with such a router an iPhone away from home had
    /// the Mac's own IPv6 address alone, which most routers let nothing in to, the port forward on the router's IPv4
    /// address was never dialed, and nothing on the Mac said that the address belongs in this field.
    static func needed(routerSilent: Bool, saved: String) -> Bool {
        routerSilent && saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The row's title: optional only while the devices have the address another way, or need none.
    static func title(needed: Bool) -> String { needed ? String(localized: "Address name") : String(localized: "Address name (optional)") }

    /// The words under the title.
    static func help(needed: Bool) -> String {
        needed
            ? String(localized: "Your router didn’t say its internet address, so your devices can’t learn it. Enter it here as the router’s settings show it, or the router’s dynamic DNS name. Add :port if the router forwards a different outside port.")
            : String(localized: "If your router has a dynamic DNS name, enter it so your devices keep finding this Mac when your internet address changes. Add :port if the router forwards a different outside port.")
    }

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
