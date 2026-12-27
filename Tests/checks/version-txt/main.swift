// VersionTXT (Sources/StreamProtocol/VersionTXT.swift) on its own: the Mac's version of Sill in its Bonjour TXT record
// (`v`, #496), as a Mac says it and a device shows it.
//   swiftc -O Sources/StreamProtocol/VersionTXT.swift Tests/checks/version-txt/main.swift -o .build/checks/version-txt/check && .build/checks/version-txt/check
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }

// MARK: - What a Mac says

check("the key is v", VersionTXT.key == "v")
check("a release: its version", VersionTXT.value(version: "0.7.1", build: "1712", nightly: false) == "0.7.1")
check("a nightly: its build too", VersionTXT.value(version: "0.7.1", build: "1712", nightly: true) == "0.7.1 (1712)")
check("a nightly without a build: its version", VersionTXT.value(version: "0.7.1", build: nil, nightly: true) == "0.7.1")
check("a nightly whose build is not digits: its version", VersionTXT.value(version: "0.7.1", build: "unbundled", nightly: true) == "0.7.1")
check("the bare binary's \"dev\": none", VersionTXT.value(version: "dev", build: "unbundled", nightly: false) == nil)
check("no version: none", VersionTXT.value(version: nil, build: "1712", nightly: true) == nil)
check("an empty version: none", VersionTXT.value(version: "", build: nil, nightly: false) == nil)
check("two parts and four", VersionTXT.value(version: "1.0", build: nil, nightly: false) == "1.0"
      && VersionTXT.value(version: "10.12.3.4", build: nil, nightly: false) == "10.12.3.4")
check("one part, or five: none", VersionTXT.value(version: "1", build: nil, nightly: false) == nil
      && VersionTXT.value(version: "1.2.3.4.5", build: nil, nightly: false) == nil)
check("a part of five digits: none", VersionTXT.value(version: "0.10000.0", build: nil, nightly: false) == nil)
check("a build of ten digits: left out", VersionTXT.value(version: "0.7.1", build: "1234567890", nightly: true) == "0.7.1")

// MARK: - What a device shows

check("a release's value shown", VersionTXT.shown("0.7.1") == "0.7.1")
check("a nightly's value shown", VersionTXT.shown("0.7.1 (1712)") == "0.7.1 (1712)")
check("none: nothing", VersionTXT.shown(nil) == nil)
for bad in ["", "dev", "0.7.1 beta", "0.7.1  (1712)", "0.7.1 (1712", "0.7.1 1712)", "0.7.1 ()", "0.7.1 (17a2)", "v0.7.1", "0.7.1.",
            ".8.0", "0..8", "0.7.1 (1712) x", "0.８.0", "٠.8.0", "-1.0", "+1.0", "0.7.1\n", " 0.7.1", "Update now at evil.example",
            "0.7.1 (12345678901)", "1.2.3.4.5"] {
    check("a value not in the form shown as nothing: \(bad.debugDescription)", VersionTXT.shown(bad) == nil)
}
// Every value a Mac says is shown as it is.
var rng = SystemRandomNumberGenerator()
var roundTrips = true
for _ in 0..<5_000 {
    let parts = (0..<Int.random(in: 2...4, using: &rng)).map { _ in String(Int.random(in: 0...9999, using: &rng)) }
    let build = Bool.random(using: &rng) ? String(Int.random(in: 1...999_999_999, using: &rng)) : nil
    let v = VersionTXT.value(version: parts.joined(separator: "."), build: build, nightly: Bool.random(using: &rng))
    if v == nil || VersionTXT.shown(v) != v { roundTrips = false }
}
check("5,000 random versions: each says a value and the device shows it as it is", roundTrips)

// MARK: - The row's words

check("beside a route's word: \"Wi‑Fi · 0.7.1\"", VersionTXT.beside("Wi\u{2011}Fi", version: "0.7.1", saysRoute: true) == "Wi\u{2011}Fi · 0.7.1")
check("a nightly's beside Wired", VersionTXT.beside("Wired", version: "0.7.1 (1712)", saysRoute: true) == "Wired · 0.7.1 (1712)")
check("no version: the word alone", VersionTXT.beside("Wi\u{2011}Fi", version: nil, saysRoute: true) == "Wi\u{2011}Fi")
check("never beside Not paired", VersionTXT.beside("Not paired", version: "0.7.1", saysRoute: false) == "Not paired")
check("VoiceOver: \", Sill 0.7.1\"", VersionTXT.spoken(version: "0.7.1", saysRoute: true) == ", Sill 0.7.1")
check("VoiceOver: nothing without a version", VersionTXT.spoken(version: nil, saysRoute: true) == "")
check("VoiceOver: nothing beside Not paired", VersionTXT.spoken(version: "0.7.1", saysRoute: false) == "")

print(fails == 0 ? "version-txt: all \(passes) checks passed" : "version-txt: \(fails) of \(passes + fails) checks FAILED")
exit(fails == 0 ? 0 : 1)
