import AppKit
import Combine
import SwiftUI

// What only a chip, a light or the strip shows draws that alone (iOSClient/ScreenNews.swift, Follows.swift).

setvbuf(stdout, nil, _IOLBF, 0)
var passes = 0, fails = 0
func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name, detail()) }
}

func outgoing(_ phase: OutgoingFiles.Phase, acked: UInt64 = 0, serial: Int = 1, names: [String] = ["a.mov"], total: UInt64 = 100, since: Double = 1) -> OutgoingFiles {
    OutgoingFiles(serial: serial, phase: phase, names: names, total: total, acked: acked, since: since)
}
func incoming(_ phase: IncomingFiles.Phase, written: UInt64 = 0) -> IncomingFiles {
    IncomingFiles(serial: 1, phase: phase, names: ["b.mov"], total: 100, written: written, since: 1, asked: true)
}

// MARK: Which part of each the screen goes by

let sending = outgoing(.sending, acked: 10)
check("a transfer to the Mac, further along: the same screen", OutgoingFiles.sameOnScreen(sending, outgoing(.sending, acked: 60)))
check("another phase, transfer, name, size or time: not", [outgoing(.finishing, acked: 10), outgoing(.sending, acked: 10, serial: 2), outgoing(.sending, acked: 10, names: ["c"]),
    outgoing(.sending, acked: 10, total: 200), outgoing(.sending, acked: 10, since: 2)].allSatisfy { !OutgoingFiles.sameOnScreen(sending, $0) })
var receiving = incoming(.receiving, written: 10)
check("one from the Mac, further along: the same", IncomingFiles.sameOnScreen(receiving, incoming(.receiving, written: 60)))
check("another phase: not", !IncomingFiles.sameOnScreen(receiving, incoming(.asking, written: 10)))
var elsewhere = receiving
elsewhere.inPicture = true
check("the Mac's panel in the picture now: not", !IncomingFiles.sameOnScreen(receiving, elsewhere))
var gone = receiving
gone.gone = ["b.mov"]
check("a kept file gone: not", !IncomingFiles.sameOnScreen(receiving, gone))
let clock = RecordingStatus(phase: .recording, seconds: 1, bytes: 5, minutesLeft: nil)
check("a recording's clock, size and room: the same screen", RecordingStatus.sameOnScreen(clock, RecordingStatus(phase: .recording, seconds: 2, bytes: 9, minutesLeft: 4)))
check("its phases and its count: not", !RecordingStatus.sameOnScreen(clock, RecordingStatus(phase: .finishing, seconds: 1, bytes: 5))
    && !RecordingStatus.sameOnScreen(RecordingStatus(phase: .counting(3)), RecordingStatus(phase: .counting(2))))
check("none and none: the same; one that comes or goes: not", OutgoingFiles?.sameOnScreen(nil, nil) && !OutgoingFiles?.sameOnScreen(nil, sending) && !OutgoingFiles?.sameOnScreen(sending, nil))
check("two there compared as they are", OutgoingFiles?.sameOnScreen(sending, outgoing(.sending, acked: 60)) && !OutgoingFiles?.sameOnScreen(sending, outgoing(.finishing)))

// MARK: What SwiftUI makes again

/// As StreamClient holds them.
final class Client: ObservableObject {
    @Told var fileOut: OutgoingFiles?
    @Told var fileIn: IncomingFiles?
    var phases = 0
    @Told var recording = RecordingStatus() { didSet { if recording.phase != oldValue.phase { phases += 1 } } }
    let windowPictures = News<[UInt32: Int]>([:])
    @Published var other = 0
}

final class Counts { var screen = 0, chip = 0, light = 0, strip = 0; var said = "", clock = "", pictures = "" }
let counts = Counts()

struct Chip: View {
    @ObservedObject var client: Client
    var body: some View {
        Follows(client.$fileOut) { out in Follows(client.$fileIn) { i in words(out, i) } }
    }
    func words(_ out: OutgoingFiles?, _ i: IncomingFiles?) -> Text {
        counts.chip += 1
        counts.said = "\(out.map { "\($0.acked)" } ?? "none") \(i.map { "\($0.written)" } ?? "none")"
        return Text(counts.said)
    }
}
struct Light: View {
    @ObservedObject var client: Client
    var body: some View {
        Follows(client.$recording) { r in words(r) }
    }
    func words(_ r: RecordingStatus) -> Text { counts.light += 1; counts.clock = "\(r.seconds ?? -1) \(r.bytes)"; return Text(counts.clock) }
}
struct Strip: View {
    @ObservedObject var client: Client
    var body: some View {
        Follows(client.windowPictures) { p in words(p) }
    }
    func words(_ p: [UInt32: Int]) -> Text { counts.strip += 1; counts.pictures = "\(p[1] ?? 0) \(p[2] ?? 0)"; return Text(counts.pictures) }
}
struct Screen: View {
    @ObservedObject var client: Client
    var body: some View {
        counts.screen += 1
        return VStack { Chip(client: client); Light(client: client); Strip(client: client); Text("\(client.other)") }
    }
}

let client = Client()
let host = NSHostingView(rootView: Screen(client: client))
host.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
// In a window that is never shown: SwiftUI draws in it when it is laid out.
let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: true)
window.contentView = host
func drawn() {
    for _ in 0..<3 {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.005))
        host.needsLayout = true
        host.layoutSubtreeIfNeeded()
    }
}
/// What `change` made SwiftUI make again.
func made(_ change: () -> Void) -> (screen: Int, chip: Int, light: Int, strip: Int) {
    drawn()
    let was = (counts.screen, counts.chip, counts.light, counts.strip)
    change()
    drawn()
    return (counts.screen - was.0, counts.chip - was.1, counts.light - was.2, counts.strip - was.3)
}

drawn()
check("drawn at all", counts.screen > 0 && counts.chip > 0 && counts.light > 0 && counts.strip > 0)
check("a value the screen shows makes the screen again", made { client.other = 1 }.screen > 0)
check("a transfer that begins makes the screen again", made { client.fileOut = outgoing(.sending) }.screen > 0)
var screen = 0, chip = 0
for step in 1...40 {
    let m = made { client.fileOut?.acked = UInt64(step) }
    screen += m.screen; chip += m.chip
}
check("40 steps of a file on its way: the screen never", screen == 0, "made \(screen) times")
check("and the chip at each", chip >= 40 && counts.said == "40 none", "\(chip), says \(counts.said)")
check("a transfer from the Mac that begins: the screen", made { client.fileIn = incoming(.receiving) }.screen > 0)
var m = made { client.fileIn = incoming(.receiving, written: 30) }
check("further along: the chip alone", m.screen == 0 && m.chip > 0 && counts.said == "40 30", "\(m), says \(counts.said)")
check("its end: the screen", made { client.fileIn = incoming(.done(["b.mov"]), written: 100) }.screen > 0)
check("and its going", made { client.fileIn = nil }.screen > 0 && counts.said == "40 none")
check("a recording that begins: the screen", made { client.recording.phase = .recording }.screen > 0)
m = made { client.recording.seconds = 7; client.recording.bytes = 9 }
check("its clock and size: the light alone", m.screen == 0 && m.chip == 0 && m.light > 0 && counts.clock == "7.0 9", "\(m), says \(counts.clock)")
check("read back from the client as it was set", client.recording == RecordingStatus(phase: .recording, seconds: 7, bytes: 9))
check("the property's own observer runs, once a phase", client.phases == 1)
check("its stop: the screen", made { client.recording = RecordingStatus() }.screen > 0 && client.phases == 2)
m = made { client.windowPictures.value[1] = 5 }
check("a window's new picture: the strip alone", m.screen == 0 && m.chip == 0 && m.strip > 0 && counts.pictures == "5 0", "\(m), says \(counts.pictures)")

// MARK: The icons of a session's start

var burst = Burst<String, Int>()
let firsts = (0..<119).map { burst.add($0, for: "app\($0)") }
check("119 icons at once: one look to come", firsts.filter { $0 }.count == 1 && firsts[0])
check("a larger one of the same app in its place, and no second look", !burst.add(500, for: "app3") && burst.waiting["app3"] == 500)
let all = burst.taken()
check("all of them told together", all.count == 119 && all["app3"] == 500 && all["app118"] == 118)
check("and none left behind", burst.waiting.isEmpty && burst.taken().isEmpty)
check("the next one is a first again", burst.add(1, for: "app1"))
check("within a tenth of a second", Burst<String, Int>.after > 0 && Burst<String, Int>.after <= 0.1)

print("screen-news: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
