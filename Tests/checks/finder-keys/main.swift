// FinderKeys (Sources/SillHost/FinderKeys.swift): see run.sh. arguments: StreamCoordinator.swift and KeyRowKeys.swift, read as text.
import Foundation

var fails = 0, passes = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passes += 1 } else { fails += 1; print("FAIL \(what)") }
}
typealias K = FinderKeys<String>
let shift: UInt64 = 1 << 17, control: UInt64 = 1 << 18, option: UInt64 = 1 << 19, command: UInt64 = 1 << 20, caps: UInt64 = 1 << 16
let both = shift | command
func opened(_ at: Double = 0) -> K { var k = K(); k.opened("com.apple.finder", by: "iPad", at: at); return k }
func takes(_ character: String, _ modifiers: UInt64, from: String = "iPad", at: Double = 0.8) -> Bool {
    var k = opened(); return k.takes(character, modifiers, from: from, at: at)
}

check(takes("r", both) && takes(".", both), "AirDrop's and Hidden Files' shortcuts, 0.8 s after Finder was opened")
check(takes("r", both | caps), "with Caps Lock on")
check(!takes("n", both) && !takes("g", both), "another letter is the app's in front")
check(!takes("r", command) && !takes("r", shift) && !takes("r", 0), "so is one of the two alone")
check(!takes("r", both | option) && !takes("r", both | control), "or with a third")
check(!takes("r", both, from: "iPhone"), "another device's")
check(takes("r", both, at: 2.9) && !takes("r", both, at: 3), "within 3 s")
var k = opened()
check(k.takes("r", both, from: "iPad", at: 0.8) && !k.takes("r", both, from: "iPad", at: 0.9), "once: the next is the person's own")
k = opened()
check(!k.takes("c", command, from: "iPad", at: 0.5) && k.takes(".", both, from: "iPad", at: 0.8), "another shortcut in between ends nothing")
k = opened(); k.opened("com.apple.Safari", by: "iPad", at: 0.4)
check(!k.takes("r", both, from: "iPad", at: 0.8), "another app opened after Finder: it is for that one")
k = opened(); k.opened("com.apple.Safari", by: "iPhone", at: 0.4)
check(k.takes("r", both, from: "iPad", at: 0.8), "by another device: still Finder's")
k = K()
check(!k.takes("r", both, from: "iPad", at: 0.8), "Finder not opened: the app's in front")

let arguments = Array(CommandLine.arguments.dropFirst())
func read(_ n: Int) -> String { arguments.count > n ? (try? String(contentsOfFile: arguments[n], encoding: .utf8)) ?? "" : "" }
let host = read(0), device = read(1)

// MARK: What the device sends

check(device.contains(".finder(usage(\".\"), [.shift, .command])") && device.contains(".finder(usage(\"r\"), [.shift, .command])")
      && device.components(separatedBy: ".finder(usage(").count == 3, "the key row's two keys, and no third")
check(device.contains("static let finder = \"\(K.finder)\""), "Finder's own name")
let step = device.range(of: "finderStep = ").flatMap { Double(device[$0.upperBound...].prefix { $0.isNumber || $0 == "." }) }
check(step.map { $0 + 1 < K.within } == true, "the time it waits leaves a second for a slow connection")

// MARK: The coordinator goes by it

func part(_ first: String, _ last: String) -> String {
    guard let from = host.range(of: first), let to = host[from.upperBound...].range(of: last) else { check(false, "found: \(first)"); return "" }
    return String(host[from.upperBound..<to.lowerBound])
}
func inOrder(_ text: String, _ pieces: [String]) -> Bool {
    var from = text.startIndex
    for p in pieces { guard let r = text.range(of: p, range: from..<text.endIndex) else { return false }; from = r.upperBound }
    return true
}
let input = part("        case .input:\n            // It does not decode", "        case .pen:")
check(inOrder(input, ["if !synthetic, lockAllowed.actsOnWindows, case .combination(let character, let modifiers) = event,",
                      "finderKeys.takes(character, modifiers, from: device, at: CFAbsoluteTimeGetCurrent())", "await pressInFinder(event, from: device)\n                return",
                      "currentSourceRect()", "raiseIfInteracting(event, from: device)"]), "taken before what streams is looked at or brought forward")
check(inOrder(part("        case .launchApp:", "        case .bringToDesktop:"),
              ["finderKeys.opened(req.bundleID, by: ObjectIdentifier(connection), at: CFAbsoluteTimeGetCurrent())", "launchOnVirtualDesktop(", "launchAsBefore("]),
      "Finder opened is noted, whichever way it opens")
let press = part("private func pressInFinder(", "\n    }\n")
check(inOrder(press, ["came = Self.activePID(trustAppKit: appKitLoop) == finder", "if !came { _ = await MacKeyAway.run { Self.bringForward(pid: finder) } }",
                      "while !came, CFAbsoluteTimeGetCurrent() < end {", "came = Self.activePID(trustAppKit: appKitLoop) == finder",
                      "guard lockAllowed.actsOnWindows, !left else {", "guard came else { LostInputs.count(.finderLate, from: device); return }",
                      "injector.apply(event, in: .null, from: device)"]), "Finder comes forward first, and the shortcut is pressed only then")

print(fails == 0 ? "finder-keys: all \(passes) checks passed" : "finder-keys: \(fails) of \(passes + fails) checks FAILED")
exit(fails == 0 ? 0 : 1)
