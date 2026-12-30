// SourceChange (Sources/SillHost/SourceChange.swift) on its own: the Mac's log line each time the streamed source
// changes (#532, for #346).
//   swiftc -O Sources/SillHost/SourceChange.swift Tests/checks/source-change/main.swift -o .build/checks/source-change/check && .build/checks/source-change/check
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }

// MARK: - Names

check("a window: its app and title in quotes", SourceChange.name(window: "Google Chrome", title: "Meet – abc") == "\"Google Chrome — Meet – abc\"")
check("a window without a title: its app alone", SourceChange.name(window: "Zoom", title: "") == "\"Zoom\"")
check("a window without an app or title: \"a window\"", SourceChange.name(window: "", title: "") == "\"a window\"")
check("a window without an app: \"a window — title\"", SourceChange.name(window: "", title: "Notes") == "\"a window — Notes\"")
check("the Desktop", SourceChange.desktop == "the Desktop")
check("nothing", SourceChange.nothing == "nothing")

// MARK: - The line

let chrome = SourceChange.name(window: "Google Chrome", title: "Meet")
check("#346's line when the window only left the list",
      SourceChange.line(from: chrome, to: SourceChange.nothing, why: .leftList)
        == "Source: \"Google Chrome — Meet\" → nothing: the window left the Mac's window list, though it is still open.")
check("#346's line when a reconnect asked for the Desktop",
      SourceChange.line(from: SourceChange.nothing, to: SourceChange.desktop, why: .picked(device: "iPhone (iPhone16,1)", fromNothing: true))
        == "Source: nothing → the Desktop: iPhone (iPhone16,1) asked for it, as a device does by itself when nothing streams (a new connection, or the Mac stopped what it showed).")
check("a pick names its device",
      SourceChange.line(from: SourceChange.desktop, to: chrome, why: .picked(device: "iPad (iPad14,1)", fromNothing: false))
        == "Source: the Desktop → \"Google Chrome — Meet\": iPad (iPad14,1) picked it.")
check("a closed window", SourceChange.line(from: chrome, to: SourceChange.nothing, why: .windowClosed)
        == "Source: \"Google Chrome — Meet\" → nothing: the window closed.")
check("a start that failed names what was asked for",
      SourceChange.line(from: SourceChange.desktop, to: SourceChange.nothing, why: .couldNotStart(target: chrome))
        == "Source: the Desktop → nothing: \"Google Chrome — Meet\" could not start.")
check("a path with no reason is named", SourceChange.line(from: SourceChange.desktop, to: SourceChange.nothing, why: .other(caller: "enforceLock()"))
        == "Source: the Desktop → nothing: the host's own reason (enforceLock()).")

// MARK: - Every reason's words: each its own, none empty

let all: [SourceChange.Why] = [.picked(device: "D", fromNothing: false), .picked(device: "D", fromNothing: true), .commandLine, .launched,
                               .windowClosed, .leftList, .minimized, .tabMoved, .broughtForward(by: "A", device: "D"), .captureStopped, .captureBack, .encoderStopped, .lastDeviceLeft, .deviceBack,
                               .locked, .unlocked, .couldNotStart(target: "T"), .quitting, .other(caller: "f()")]
let words = all.map(SourceChange.words)
check("every reason has words", words.allSatisfy { !$0.isEmpty })
check("no two reasons share their words", Set(words).count == words.count)
check("no reason's words end in a full stop (the line adds it)", words.allSatisfy { !$0.hasSuffix(".") })
check("the expected words, reason by reason", words == [
    "D picked it",
    "D asked for it, as a device does by itself when nothing streams (a new connection, or the Mac stopped what it showed)",
    "picked on the command line",
    "an app opened from a device showed its window",
    "the window closed",
    "the window left the Mac's window list, though it is still open",
    "the window was minimized",
    "the window's tab moved to another window",
    "A brought it forward after D's input",
    "the capture stopped and could not be restarted",
    "the capture came back",
    "the encoder stopped answering",
    "the last device left",
    "a device connected as it was being stopped",
    "the Mac is locked",
    "the Mac unlocked",
    "T could not start",
    "Sill is quitting",
    "the host's own reason (f())",
])

// MARK: - Closed or only off the list

check("off the list, the window server still has it: left the list", SourceChange.gone(stillOpen: true) == .leftList)
check("off the list, the window server has it no more: closed", SourceChange.gone(stillOpen: false) == .windowClosed)

// MARK: - Which reason a change is logged with

let name: (String) -> String = { "<\($0)>" }
check("a path's own reason first, whatever the switch",
      SourceChange.why(set: .locked, selecting: ("w", .commandLine), now: "w", name: name) == .locked)
check("a path's own reason outside a switch", SourceChange.why(set: .locked, selecting: nil as (target: String, why: SourceChange.Why)?, now: "none", name: name) == .locked)
check("the switch's reason when the source is what it went to",
      SourceChange.why(set: nil, selecting: ("desktop", .picked(device: "D", fromNothing: true)), now: "desktop", name: name)
        == .picked(device: "D", fromNothing: true))
check("a start that failed: what it went to could not start, named",
      SourceChange.why(set: nil, selecting: ("w", .commandLine), now: "none", name: name) == .couldNotStart(target: "<w>"))
check("outside a switch with no reason: says so",
      SourceChange.why(set: nil, selecting: nil as (target: String, why: SourceChange.Why)?, now: "none", name: name) == .other(caller: "outside a switch"))

// MARK: - A device that connects while the last one's window is being stopped

check("a window streams again for it", SourceChange.streamsAgain(window: true, nothingStreams: true, devices: 1))
check("for more than one too", SourceChange.streamsAgain(window: true, nothingStreams: true, devices: 2))
check("nobody connected: it stays stopped", !SourceChange.streamsAgain(window: true, nothingStreams: true, devices: 0))
check("the Desktop, which a device asks for by itself, is left to it", !SourceChange.streamsAgain(window: false, nothingStreams: true, devices: 1))
check("something streams already: left alone", !SourceChange.streamsAgain(window: true, nothingStreams: false, devices: 1))

let coordinator = (try? String(contentsOfFile: CommandLine.arguments.dropFirst().first ?? "", encoding: .utf8)) ?? ""
let stop = coordinator.components(separatedBy: "    private func stopForNobody() async {\n").last?.components(separatedBy: "\n    }\n").first ?? ""
var place = stop.startIndex, inOrder = true
for step in ["guard catalog.clientCount == 0 else { return }", "let was = active", "await select(.none, why: .lastDeviceLeft)",
             "guard catalog.clientCount > 0 else { releaseHeadlessDisplayIfDone(); return }",
             "guard SourceChange.streamsAgain(window: Self.isWindow(was), nothingStreams: active == .none, devices: catalog.clientCount) else { return }",
             "guard active == .none, catalog.clientCount > 0 else { return }", "await select(was, why: .deviceBack)"] {
    if let found = stop.range(of: step, range: place..<stop.endIndex) { place = found.upperBound } else { inOrder = false; print("FAIL the coordinator's stop: \(step)") }
}
check("the coordinator counts the devices before the stop and again after it", inOrder)
check("nothing else stops the stream for want of a device", coordinator.components(separatedBy: "why: .lastDeviceLeft").count == 2)
check("both ways in go through it: the last device's leaving, and one that left during a switch",
      coordinator.contains("                } else {\n                    await self.stopForNobody()\n") && coordinator.contains("Task { @MainActor in await self.stopForNobody() }"))

print(fails == 0 ? "source-change: all \(passes) checks passed" : "source-change: \(fails) of \(passes + fails) checks FAILED")
exit(fails == 0 ? 0 : 1)
