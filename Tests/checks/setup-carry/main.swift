// The first-time setup's answer for a Mac (SetupCarry), both sides, with the host's whitelist (DeviceSettings). Built by ../module.py
// with the files module.txt lists. The Mac below is Sill for Mac's own handling in small: HostSettings' saved keys, the coordinator's order.
import CoreGraphics
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name, detail()) }
}
typealias S = SetupCarry

func state(unchosen: [String]?, on: Bool?, paired: Bool? = true, available: Bool? = true) -> HostSettingsState {
    var s = HostSettingsState(settings: StreamSettings(maxFPS: 60, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true, directWireless: false,
                                                       sendAudio: true, virtualDesktop: on, virtualDesktopApps: true),
                              persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, sessionPaired: paired)
    s.virtualDesktopState = available.map { VirtualDesktopState(available: $0, shown: false) }
    s.unchosen = unchosen
    return s
}
let open = ["virtualDesktop"]
func step(_ own: Bool?, settled: Bool = false, sent: Bool = false, _ s: HostSettingsState) -> S.Step { S.step(own: own, settled: settled, sent: sent, state: s) }

// MARK: The device

check("nobody chose there: the answer goes, whichever it is", step(true, state(unchosen: open, on: false)) == .send && step(false, state(unchosen: open, on: false)) == .send)
check("nothing was picked (Not Now, or no setup): nothing, ever", [state(unchosen: open, on: false), state(unchosen: [], on: false), state(unchosen: nil, on: false)].allSatisfy { step(nil, $0) == .wait })
check("a Mac asked before: nothing", step(true, settled: true, state(unchosen: open, on: false)) == .wait && step(true, settled: true, state(unchosen: [], on: false)) == .wait)
check("sent on this connection: not again", step(true, sent: true, state(unchosen: open, on: false)) == .wait)
check("an older Mac: sent nothing, told nothing, not settled", [true, false].allSatisfy { step($0, state(unchosen: nil, on: false)) == .wait && step($0, state(unchosen: nil, on: true)) == .wait })
check("a Mac without the setting at all: the same", step(true, state(unchosen: [], on: nil)) == .wait && step(true, state(unchosen: nil, on: nil)) == .wait)
check("not paired yet, or a Mac that does not say: it waits", [false, nil].allSatisfy { step(true, state(unchosen: open, on: false, paired: $0)) == .wait && step(true, state(unchosen: [], on: false, paired: $0)) == .wait })
check("a Mac that cannot make the desktop now: it waits", [false, nil].allSatisfy { step(true, state(unchosen: open, on: false, available: $0)) == .wait })
check("the Mac's own screens need nothing made", step(false, state(unchosen: open, on: false, available: false)) == .send)
check("somebody chose none there: said once, to who asked for one", step(true, state(unchosen: [], on: false)) == .notice)
check("somebody chose what the person picked, or the Virtual Desktop where they did not: settled, nothing said", step(true, state(unchosen: [], on: true)) == .settle
      && step(false, state(unchosen: [], on: false)) == .settle && step(false, state(unchosen: [], on: true)) == .settle)
check("another setting nobody chose is no business of this one", step(true, state(unchosen: ["later"], on: false)) == .notice)
let sent = S.change(own: true, token: 7)
check("the answer: marked, one field, its token", sent.firstSetup == true && sent.virtualDesktop == true && sent.token == 7 && S.change(own: false, token: 8).virtualDesktop == false)
check("on the wire", { let text = String(decoding: Wire.encode(sent), as: UTF8.self); return text.contains(#""firstSetup":true"#) && text.contains(#""virtualDesktop":true"#) && Wire.decode(HostSettingsChange.self, from: Data(text.utf8)) == sent }())
check("the first ask for the Desktop waits for A Virtual Desktop alone, at a Mac not asked before", S.holds(own: true, settled: false) && !S.holds(own: false, settled: false) && !S.holds(own: nil, settled: false) && !S.holds(own: true, settled: true))
check("one second at the most, three for the Mac to show it", S.holdsFor == 1 && S.showsWithin == 3)

// MARK: The Mac

check("a control's change is as it was", S.taken(HostSettingsChange(token: 3, maxFPS: 60, virtualDesktop: true), unchosen: []).change == HostSettingsChange(token: 3, maxFPS: 60, virtualDesktop: true)
      && S.taken(HostSettingsChange(virtualDesktop: false), unchosen: nil).change.virtualDesktop == false)
check("an answer nobody's choice stands against is taken, on or off", [true, false].allSatisfy { S.taken(S.change(own: $0, token: 1), unchosen: open).change.virtualDesktop == $0 && S.taken(S.change(own: $0, token: 1), unchosen: open).kept.isEmpty })
check("a choice made here stays, and is named", [[], ["later"], nil].allSatisfy { (u: [String]?) in let t = S.taken(S.change(own: true, token: 1), unchosen: u); return t.change.virtualDesktop == nil && t.change.isEmpty && t.kept == open })
var greedy = HostSettingsChange(token: 9, maxFPS: 30, bitrate: 4_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: false, directWireless: true, sendAudio: false, virtualDesktop: true, virtualDesktopApps: false)
greedy.fillPicture = false; greedy.hdr = "pq"; greedy.firstSetup = true
let only = S.taken(greedy, unchosen: ["virtualDesktop", "directWireless", "requirePairing", "remoteAccess", "sendAudio"]).change
check("nothing else can come this way, whatever is unchosen: no Direct Wireless, nothing of who reaches the Mac", only == S.change(own: true, token: 9), "\(only)")
check("what travels so", S.carried == ["virtualDesktop"])
check("then the whitelist, as every change: a paired session alone, on only where it can be made", {
    func accepted(_ own: Bool, paired: Bool, can: Bool) -> Bool? {
        DeviceSettings.accepted(S.taken(S.change(own: own, token: 1), unchosen: open).change, virtualDisplayAvailable: true, virtualDesktopAvailable: can, fromRemote: false, paired: paired).0.virtualDesktop
    }
    return accepted(true, paired: true, can: true) == true && accepted(true, paired: false, can: true) == nil && accepted(true, paired: true, can: false) == nil
        && accepted(false, paired: true, can: false) == false && accepted(false, paired: false, can: true) == nil
}())
check("the mark goes on to Sill.app, which writes the answer down", DeviceSettings.accepted(S.change(own: false, token: 1), virtualDisplayAvailable: true, virtualDesktopAvailable: true, fromRemote: false, paired: true).0.firstSetup == true
      && DeviceSettings.accepted(HostSettingsChange(virtualDesktop: true), virtualDisplayAvailable: true, virtualDesktopAvailable: true, fromRemote: false, paired: true).0.firstSetup == nil)
check("an answer alone is no empty change; a mark alone is", !S.change(own: false, token: 1).isEmpty && { var c = HostSettingsChange(token: 1); c.firstSetup = true; return c.isEmpty }())
check("shown at once to the device it came from, never over another's stream", S.shows(firstSetup: true, others: 0) && !S.shows(firstSetup: true, others: 1) && S.shows(firstSetup: false, others: 3))
check("unchosen: what the app never saved", S.unchosen(saved: []) == open && S.unchosen(saved: ["sendAudioSettled", "maxFPS", "bitrate"]) == open && S.unchosen(saved: ["virtualDesktop"]).isEmpty)

// MARK: Stories: devices and Macs together

/// A Mac: what its app saved, and its Virtual Desktop.
struct Mac {
    var saved: Set<String> = [], on = false, old = false, able = true
    var unchosen: [String]? { old ? nil : S.unchosen(saved: saved) }
    var says: HostSettingsState { state(unchosen: unchosen, on: on, available: able) }
    mutating func choose(_ v: Bool) { saved.insert("virtualDesktop"); on = v }
    /// A change from a paired device, as the coordinator and Sill.app take it.
    mutating func take(_ c: HostSettingsChange) {
        let ok = DeviceSettings.accepted(S.taken(c, unchosen: unchosen).change, virtualDisplayAvailable: true, virtualDesktopAvailable: able, fromRemote: false, paired: true).0
        if let v = ok.virtualDesktop { choose(v) }
    }
}
struct Device {
    var own: Bool?, settled: Set<Int> = [], notices: [Int] = []
    /// One connection to Mac `n`: the Mac's states until nothing more goes out. The person closes a notice.
    mutating func connect(_ n: Int, _ mac: inout Mac) {
        var sent = false
        for _ in 0..<4 {
            switch S.step(own: own, settled: settled.contains(n), sent: sent, state: mac.says) {
            case .send: sent = true; mac.take(S.change(own: own!, token: 1))
            case .settle: settled.insert(n)
            case .notice: notices.append(n); settled.insert(n)
            case .wait: break
            }
        }
    }
}
var phone = Device(own: true), mini = Mac(), book = Mac()
phone.connect(1, &mini)
check("a new person, a new Mac: the Virtual Desktop is on, and nothing is said", mini.on && mini.saved == ["virtualDesktop"] && phone.settled == [1] && phone.notices.isEmpty)
phone.connect(2, &book)
check("a second Mac paired later: the same", book.on && phone.settled == [1, 2])
mini.choose(false)
phone.connect(1, &mini)
check("turned off there afterwards: it stays off, and nothing is said", !mini.on && phone.notices.isEmpty)
var pad = Device(own: false), shared = Mac()
pad.connect(1, &shared)
check("the Mac's own screens picked: recorded, though nothing changed", !shared.on && shared.saved == ["virtualDesktop"] && pad.settled == [1])
var second = Device(own: true)
second.connect(1, &shared)
check("so a second new device never turns it round, and is told once", !shared.on && second.notices == [1])
second.connect(1, &shared)
check("only once", second.notices == [1])
var chosen = Mac(); chosen.choose(true)
var quiet = Device(own: false); quiet.connect(1, &chosen)
check("the Mac's Virtual Desktop is never turned off by a setup", chosen.on && quiet.notices.isEmpty && quiet.settled == [1])
var older = Mac(old: true), waiting = Device(own: true)
waiting.connect(1, &older)
check("an older Mac keeps what it has, is told nothing, and is not settled", !older.on && older.saved.isEmpty && waiting.settled.isEmpty && waiting.notices.isEmpty)
older.old = false
waiting.connect(1, &older)
check("updated, it takes the answer at the next connection", older.on && waiting.settled == [1])
var updatedChosen = Mac(old: true); updatedChosen.choose(false)
var late = Device(own: true); late.connect(1, &updatedChosen); updatedChosen.old = false; late.connect(1, &updatedChosen)
check("updated, but somebody had chosen: kept, said once", !updatedChosen.on && late.notices == [1])
var barred = Mac(able: false), patient = Device(own: true)
patient.connect(1, &barred)
check("before Screen Recording is allowed it waits", !barred.on && barred.saved.isEmpty && patient.settled.isEmpty)
barred.able = true
patient.connect(1, &barred)
check("and goes once it is", barred.on && patient.settled == [1])
var used = Device(own: nil), any = Mac()
used.connect(1, &any)
check("someone who never saw the setup changes nothing", !any.on && any.saved.isEmpty && used.settled.isEmpty && used.notices.isEmpty)
// Two at once: both saw nobody's choice; the first to arrive counts.
var race = Mac(); let seen = race.says
check("two devices at once see the same", S.step(own: true, settled: false, sent: false, state: seen) == .send && S.step(own: false, settled: false, sent: false, state: seen) == .send)
race.take(S.change(own: false, token: 1)); race.take(S.change(own: true, token: 1))
check("the first counts", !race.on)

print("setup-carry: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
