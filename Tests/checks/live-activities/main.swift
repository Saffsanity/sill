import Foundation

// LiveActivityPolicy.swift (iOSClient): Sill's Live Activities (docs/live-activities-plan.md).
typealias L = LiveActivities
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1 } else { fails += 1; print("FAIL", name) } }

// MARK: The switch and the ticks (Noah, 2026-12-26: "by default enable them all. Enable live activities by default.")

func choice(_ stored: [String: Any]) -> L.Choice { L.choice { stored[$0] } }
let fresh = choice([:])
check("on, with every kind ticked, until the person says otherwise", fresh == L.Choice() && fresh.on && L.Kind.allCases.allSatisfy(fresh.wants))
check("the keys, which keep a choice through every update", L.key == "Sill.liveActivities" && L.Kind.allCases.allSatisfy { L.tickKey($0) == "Sill.liveActivity.\($0.rawValue)" })
for kind in L.Kind.allCases {
    let one = choice([L.tickKey(kind): false])
    check("\(kind) unticked: that one alone goes", one.on && L.Kind.allCases.allSatisfy { one.wants($0) == ($0 != kind) })
    check("\(kind) ticked again", choice([L.tickKey(kind): true]) == fresh)
    let off = choice([L.key: false, L.tickKey(kind): false])
    check("the switch off: none, and the ticks are kept", L.Kind.allCases.allSatisfy { !off.wants($0) } && off.unticked == [kind])
}
check("a launch argument's words", !choice([L.key: "0"]).on && choice([L.key: "1"]).on && choice([L.tickKey(.files): "NO"]).unticked == [.files])

// MARK: Which kinds a device has

check("files need iOS 26, and are first", !L.kinds(system: 25, onMac: false).contains(.files) && L.kinds(system: 26, onMac: false) == L.Kind.allCases
      && L.kinds(system: 27, onMac: false).first == .files)
check("none in the iPad app on a Mac", L.kinds(system: 27, onMac: true).isEmpty)

// MARK: Files on their way

let sending = L.Transfer(out: true, files: 3, moved: 1_218_000_000, total: 2_900_000_000)
let coming = L.Transfer(out: false, files: 1, moved: 0, total: 5_000_000, waits: nil, byPerson: false)
check("asked for: a transfer the person began, wanted, with Sill in front", L.asks(wanted: true, transfers: [sending], inBackground: false))
check("not unticked, not in the background (iOS starts none there), not with nothing on its way",
      !L.asks(wanted: false, transfers: [sending], inBackground: false) && !L.asks(wanted: true, transfers: [sending], inBackground: true)
      && !L.asks(wanted: true, transfers: [], inBackground: false))
check("files nobody here asked for do not begin one, but go along with one that does", !L.asks(wanted: true, transfers: [coming], inBackground: false)
      && L.asks(wanted: true, transfers: [coming, sending], inBackground: false))
check("at iOS's 30 seconds a transfer stops as before, unless its card carries it", L.stopsAtLimit(carried: false) && !L.stopsAtLimit(carried: true))
check("carried files keep the session, and nothing carried keeps none", L.keepsSession(filesCarried: true) && !L.keepsSession(filesCarried: false))

func words(_ t: [L.Transfer], _ mac: String = "MacBook Pro") -> L.Words { L.words(t, mac: mac)! }
check("the mockup's words", words([sending]) == L.Words(title: "Sending 3 files to MacBook Pro", detail: "42% · 1.2 GB of 2.9 GB", moved: 1_218_000_000, total: 2_900_000_000))
check("one file from the Mac", words([coming]).title == "Receiving 1 file from MacBook Pro" && words([coming]).detail == "0% · 0 bytes of 5.0 MB")
let both = words([sending, L.Transfer(out: false, files: 2, moved: 50, total: 100_000_000)])
check("both ways at once: one card", both.title == "5 files on their way" && both.total == 3_000_000_000 && both.moved == 1_218_000_050 && both.detail.hasPrefix("40% · "))
let two = words([sending, sending])
check("two the same way are counted together", two.title == "Sending 6 files to MacBook Pro")
let waiting = L.Transfer(out: true, files: 3, moved: 0, total: 0, waits: "Waiting for MacBook Pro…")
check("before the first byte it says what it waits for, over an empty bar", words([waiting]).detail == "Waiting for MacBook Pro…" && words([waiting]).total == 1 && words([waiting]).moved == 0)
check("and once bytes go, how far", words([L.Transfer(out: true, files: 1, moved: 5, total: 10, waits: "Waiting…")]).detail == "50% · 5 bytes of 10 bytes")
check("a Mac with no name yet", words([sending], "").title == "Sending 3 files to your Mac")
check("nothing on its way has no words", L.words([], mac: "Mac") == nil)
check("never 100% before it is", words([L.Transfer(out: true, files: 1, moved: 999, total: 1000)]).detail.hasPrefix("99% "))
check("never past the end", words([L.Transfer(out: true, files: 1, moved: 12, total: 10)]) == L.Words(title: "Sending 1 file to MacBook Pro", detail: "100% · 10 bytes of 10 bytes", moved: 10, total: 10))
check("sizes as Finder counts", L.size(1, of: 999) == "1 byte of 999 bytes" && L.size(1_000, of: 12_340_000) == "1.0 KB of 12 MB" && L.size(9_960_000, of: 2_000_000_000_000) == "10 MB of 2.0 TB")

var next = words([sending])
check("told at once at first", L.tells(next, last: nil, at: 100, now: 100))
check("the same words are never told twice", !L.tells(next, last: next, at: 0, now: 100))
next.detail = "43%"
check("then once a second at most", !L.tells(next, last: words([sending]), at: 100, now: 100.9) && L.tells(next, last: words([sending]), at: 100, now: 101))
check("but a new title at once", L.tells(both, last: next, at: 100, now: 100.1))

// MARK: Words in Settings

check("the names", L.Copy.title == "Live Activities" && L.Kind.allCases.map(L.Copy.name) == ["Files on Their Way"])
check("the files' sentence", L.Copy.line(.files) == "Files and photos you send or get go on to the end after you leave Sill, and you see how far they are.")
for kind in L.Kind.allCases {
    check("\(kind): one plain sentence or two, no file's name promised", L.Copy.line(kind).hasSuffix(".") && L.Copy.line(kind).filter { $0 == "." }.count <= 2)
}
check("under it on an iPhone", L.Copy.footnote(on: true, device: "iPhone", kinds: L.Kind.allCases)
      == "See on your Lock Screen, and in the Dynamic Island if your iPhone has one, what goes on after you leave Sill. Each one uses battery only while it goes on.")
check("an iPad has no island", L.Copy.footnote(on: true, device: "iPad", kinds: L.Kind.allCases)
      == "See on your Lock Screen what goes on after you leave Sill. Each one uses battery only while it goes on.")
check("off: what happens then", L.Copy.footnote(on: false, device: "iPhone", kinds: [.files]) == "Turned off, files stop about 30 seconds after you leave Sill.")
check("VoiceOver hears a tick as a switch", L.Copy.spoken(ticked: true) == "On" && L.Copy.spoken(ticked: false) == "Off")

print("live-activities: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
