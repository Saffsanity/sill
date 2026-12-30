// WindowViewports (Sources/SillHost/WindowViewports.swift): see run.sh. argument: StreamCoordinator.swift, read as text.
import Foundation

var fails = 0, passes = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passes += 1 } else { fails += 1; if fails < 20 { print("FAIL \(what)") } }
}
let all: (String) -> Bool = { _ in true }

// MARK: What a person sees: a window on an iPad, an iPhone that comes and goes

var w = WindowViewports<String>()
check(w.leads == nil, "nobody yet")
w.sent("iPad")
w.sent("iPhone")
check(w.leads == "iPhone", "the last that sent one leads")
check(w.left("iPhone", looks: all) == "iPad" && w.leads == "iPad", "the iPhone left: the iPad's again, which sends nothing by itself")
check(w.left("iPad", looks: all) == nil && w.leads == nil, "the last one left: nobody's")

w.sent("a"); w.sent("b"); w.sent("c"); w.sent("a")
check(w.left("b", looks: all) == nil && w.leads == "a", "another one leaving changes nothing")
check(w.left("a", looks: all) == "c", "the one that sent its last, not the one that came last")
w.sent("a"); w.sent("b")                                                        // c, a, b
check(w.left("b", looks: { $0 != "a" }) == "c", "one nobody looks at is passed over")
check(w.left("c", looks: { _ in false }) == "a", "and taken when there is no other")
check(w.left("x", looks: all) == nil && w.leads == "a", "one that never sent any")
check(WindowViewports<String>.line(now: "iPad mini") == "Viewport: the device the window was sized for left; sized for iPad mini now.", "the line")

// MARK: Random comings and goings, against the time each sent its last

var rng = SystemRandomNumberGenerator()
for _ in 0..<20_000 {
    var it = WindowViewports<Int>(), at: [Int: Int] = [:], away: Set<Int> = [], leads: Int?
    for t in 1...12 {
        let id = Int.random(in: 0..<4, using: &rng)
        switch Int.random(in: 0..<4, using: &rng) {
        case 0, 1:
            it.sent(id); at[id] = t; leads = id
        case 2:
            if away.remove(id) == nil { away.insert(id) }
        default:
            at[id] = nil
            let stay = at.filter { !away.contains($0.key) }.isEmpty ? at : at.filter { !away.contains($0.key) }
            let wants = leads == id ? stay.max { $0.value < $1.value }?.key : nil
            let got = it.left(id, looks: { !away.contains($0) })
            check(got == wants, "random: \(id) left, \(got.map(String.init) ?? "nobody") leads, wanted \(wants.map(String.init) ?? "nobody")")
            if leads == id { leads = wants }
        }
        check(it.leads == leads, "random: leads")
    }
}

// MARK: The coordinator goes by it

let text = (try? String(contentsOfFile: CommandLine.arguments.dropFirst().first ?? "", encoding: .utf8)) ?? ""
func between(_ a: String, _ b: String) -> String {
    guard let from = text.range(of: a), let to = text[from.upperBound...].range(of: b) else { check(false, "found: \(a)"); return "" }
    return String(text[from.upperBound..<to.lowerBound])
}
func inOrder(_ part: String, _ pieces: [String]) -> Bool {
    var from = part.startIndex
    for p in pieces { guard let r = part.range(of: p, range: from..<part.endIndex) else { return false }; from = r.upperBound }
    return true
}
check(text.contains("viewport = v; windowViewports.sent(id)\n"), "a viewport a device sends counts")
let leaves = between("server.onClientDisconnected = {", "server.onPictureTaken = {")
check(inOrder(leaves, ["self.unwatched.remove(ObjectIdentifier(connection))", "self.viewports[id] = nil", "self.windowViewports.left(id, looks: { self.asks($0) })",
                       "if let next { self.viewport = next }", "await self.viewportPassed(from: sizedFor, to: next, of: nextID)",
                       "self.streamRate(for: self.active) != self.fps"]), "a device that leaves passes the window on, before the rate is judged")
check(text.contains("if count == 0 { self.viewports = [:]; self.windowViewports = WindowViewports();"), "the last device's leaving forgets them all")
let passed = between("private func viewportPassed(", "\n    }\n")
check(inOrder(passed, ["guard case .window = active, resized || before?.scale != now.scale else { return }",
                       "if TextScale.endsFit(from: before?.scale, to: now.scale), restoreFits(keeping: nil) { await catalog.refreshWindows() }",
                       "if switching {\n            viewportArrivedWhileSwitching = true", "return",
                       "await applyViewportToActiveWindow(retryStage: resized)"]), "only a window's, put back where no text size is left, at the end of a change under way")

print(fails == 0 ? "window-viewports: all \(passes) checks passed" : "window-viewports: \(fails) of \(passes + fails) checks FAILED")
exit(fails == 0 ? 0 : 1)
