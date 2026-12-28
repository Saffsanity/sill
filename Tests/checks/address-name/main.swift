// AddressNameEdit (Sources/SillMenuBar/AddressNameEdit.swift), the Address name field's editing and its row's words (issue #511), compiled with
// StreamProtocol as one module (../module.py); and RemoteAccessPane.swift, which says when the field is left, read as text.
import Foundation

var failures = 0, passes = 0
func check(_ what: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") } }
typealias E = AddressNameEdit

var e = E()
check("untouched: the saved name shows, and leaving saves nothing", e.shown(saved: "home.example.net") == "home.example.net" && e.leave(saved: "home.example.net") == nil && e.problem == nil)
e.type("h", saved: ""); e.type("home.example.org", saved: "")
check("typing shows what is typed, not yet saved", e.shown(saved: "") == "home.example.org" && e.typed == "home.example.org")
check("the field left: saved", e.leave(saved: "") == "home.example.org")
check("…once: left again, nothing more to save, and the saved name shows", e.leave(saved: "home.example.org") == nil && e.shown(saved: "home.example.org") == "home.example.org" && e.typed == nil)
e.type("  home.example.net \n", saved: "home.example.org")
check("without the spaces around it", e.leave(saved: "home.example.org") == "home.example.net")
e.type(" home.example.net ", saved: "home.example.net")
check("the saved name with spaces is nothing new", e.leave(saved: "home.example.net") == nil && e.shown(saved: "home.example.net") == "home.example.net")
e.type("", saved: "home.example.net")
check("emptied: no name, saved as such", e.shown(saved: "home.example.net") == "" && e.leave(saved: "home.example.net") == "")
e.type("   ", saved: "home.example.net")
check("spaces alone: no name", e.leave(saved: "home.example.net") == "")

e = E()
e.type("not an address", saved: "home.example.net")
check("no address: not saved, and it says so", e.leave(saved: "home.example.net") == nil && e.problem == "That doesn’t look like an address. Try home.example.net, or home.example.net:17455.")
check("…and stays in the field to be mended", e.shown(saved: "home.example.net") == "not an address")
e.type("not an address", saved: "home.example.net")
check("the same text handed over again as the editing ends leaves the words", e.problem != nil)
check("left again it is no more an address", e.leave(saved: "home.example.net") == nil && e.problem != nil)
e.type("home.example.or", saved: "home.example.net")
check("another letter takes the words away", e.problem == nil)
check("mended: saved", e.leave(saved: "home.example.net") == "home.example.or" && e.problem == nil)
e.type("bad bad", saved: "a.b"); _ = e.leave(saved: "a.b"); e.cancel()
check("Esc: the saved name again, nothing wrong, nothing to save", e.shown(saved: "a.b") == "a.b" && e.problem == nil && e.leave(saved: "a.b") == nil)

check("a bare IPv4 address, an IPv6 one, a name, a name with a port and one name's label are fine",
      ["203.0.113.7", "203.0.113.7:17455", "2001:db8::7", "[2001:db8::7]:17455", "home.example.net", "home.example.net:17455"].allSatisfy { E.problem($0) == nil })
check("an address with a zone: only on this network", E.problem("fe80::1%en0") == "Remove the part after %: it only works on this network.")
check("no name is none to complain of", E.problem("") == nil)
check("a port that is none, a web address and two words are no address", ["home.example.net:99999", "https://home.example.net/x", "two words"].allSatisfy { E.problem($0) != nil })

// MARK: The row's words (issue #511, its second half: a router that did not say its internet address)

let usual = "If your router has a dynamic DNS name, enter it so your devices keep finding this Mac when your internet address changes. Add :port if the router forwards a different outside port."
let asking = "Your router didn’t say its internet address, so your devices can’t learn it. Enter it here as the router’s settings show it, or the router’s dynamic DNS name. Add :port if the router forwards a different outside port."
check("the router said its address, or was not asked: the row is as it was",
      !E.needed(routerSilent: false, saved: "") && !E.needed(routerSilent: false, saved: "home.example.net")
      && E.title(needed: false) == "Address name (optional)" && E.help(needed: false) == usual)
check("the router did not say and no name is saved: the row asks for the address, and is not called optional",
      E.needed(routerSilent: true, saved: "") && E.title(needed: true) == "Address name" && E.help(needed: true) == asking)
check("spaces alone are no saved name", E.needed(routerSilent: true, saved: "  \n"))
check("a name is saved: the devices have a way, and the row is as it was",
      !E.needed(routerSilent: true, saved: "203.0.113.7") && !E.needed(routerSilent: true, saved: " home.example.net "))
check("what the row asks for is taken: the address as a router's settings show it", E.problem("203.0.113.7") == nil)

// MARK: The pane, read as text

let pane: String = {
    let path = ProcessInfo.processInfo.environment["SILL_CHECK_PANE"] ?? "Sources/SillMenuBar/RemoteAccessPane.swift"
    guard let t = try? String(contentsOfFile: path, encoding: .utf8) else { print("FAIL cannot read \(path)"); exit(1) }
    return t
}()
let row: String = {
    guard let r = pane.range(of: "    @ViewBuilder private var addressNameRow: some View {") else { return "" }
    let rest = pane[r.lowerBound...]
    return String(rest[..<(rest.range(of: "\n    }\n")?.upperBound ?? rest.endIndex)])
}()
check("the pane: the field shows and takes what the edit says", row.contains("Binding(get: { name.shown(saved: addressName) }, set: { name.type($0, saved: addressName) })"))
check("the pane: the field has a box of its own", row.contains(".textFieldStyle(.roundedBorder)"))
check("the pane: saved on Return", row.contains(".onSubmit { saveAddressName() }"))
check("the pane: saved when the keyboard leaves it", row.contains(".focused($nameFocused)") && row.contains(".onChange(of: nameFocused) { _, now in if !now { saveAddressName() } }"))
check("the pane: saved when the row goes (the internet switch off)", row.contains(".onDisappear { saveAddressName() }"))
check("the pane: Esc puts the saved name back", row.contains(".onExitCommand { name.cancel(); nameFocused = false }"))
check("the pane: saved when Settings shows another tab or closes", pane.contains(".onChange(of: shown) { _, now in if !now { saveAddressName() } }") && pane.contains("shown: model.visibleSettingsTab == .remoteAccess)"))
check("the pane: what is wrong is said under it", row.contains("if let problem = name.problem { Warning(problem) }"))
check("the pane: what the edit gives is what is saved", pane.contains("if let new = name.leave(saved: addressName) { actions.setAddressName(new) }"))
check("the pane: the row's title and the words under it are the rule's", row.contains("Text(AddressNameEdit.title(needed: nameNeeded))") && row.contains("Text(AddressNameEdit.help(needed: nameNeeded))"))
check("the pane: the rule is asked with the router's own word and the saved name",
      pane.contains("private var nameNeeded: Bool { AddressNameEdit.needed(routerSilent: status.router == .noAnswer, saved: addressName) }"))
check("the pane: the router's row still says where its address is found", pane.contains("Text(\"Your router didn’t say. You’ll find the address in its settings.\")"))

print(failures == 0 ? "ALL PASS (\(passes))" : "\(failures) FAILED of \(passes + failures)")
exit(failures == 0 ? 0 : 1)
