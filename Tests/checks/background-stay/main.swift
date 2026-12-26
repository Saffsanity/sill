// BackgroundStay (iOSClient/BackgroundStay.swift): Stay Connected in the Background's default and choices, when iOS is
// asked for time, the words. The switch is read as StreamClient reads it (`object(forKey:)`), in memory only.
//   Tests/checks/background-stay/run.sh
import Foundation

typealias B = BackgroundStay

// A child run: the switch as UserDefaults hands it back with the launch argument this run was given.
if CommandLine.arguments.dropFirst().first == "--child" {
    print(B.on(stored: UserDefaults.standard.object(forKey: B.key)))
    exit(0)
}

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what)") }
}

check(B.key == "Sill.keepInBackground", "the key every build since the switch has used")
check(B.defaultOn && B.on(stored: nil), "never set: on")
check(B.on(stored: true) && !B.on(stored: false), "a choice made by hand is kept, on and off")
check(B.on(stored: NSNumber(value: true)) && !B.on(stored: NSNumber(value: false)) && !B.on(stored: NSNumber(value: 0)), "as UserDefaults stores it")
check(B.on(stored: "1") && B.on(stored: "YES") && B.on(stored: "true") && !B.on(stored: "0") && !B.on(stored: "NO"), "a launch argument's string")

// What the panel's switch writes, read back through UserDefaults itself, in a suite of its own.
let suite = "sill.check.background-stay.\(ProcessInfo.processInfo.processIdentifier)"
let defaults = UserDefaults(suiteName: suite)!
check(B.on(stored: defaults.object(forKey: B.key)), "UserDefaults, never set: on")
defaults.set(false, forKey: B.key)
check(!B.on(stored: defaults.object(forKey: B.key)), "UserDefaults, turned off by hand: off")
defaults.set(true, forKey: B.key)
check(B.on(stored: defaults.object(forKey: B.key)), "UserDefaults, turned on by hand: on")
defaults.removePersistentDomain(forName: suite)

for (value, expected) in [("0", "false"), ("1", "true"), ("NO", "false")] {
    let child = Process(), pipe = Pipe()
    child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    child.arguments = ["--child", "-" + B.key, value]
    child.standardOutput = pipe
    try! child.run()
    let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    child.waitUntilExit()
    check(said == expected, "-Sill.keepInBackground \(value): \(said)")
}

// Every case of the ask: only with the switch on, a session, nothing keeping Sill running and none asked for yet.
for bits in 0..<16 {
    let on = bits & 1 != 0, connected = bits & 2 != 0, runs = bits & 4 != 0, asked = bits & 8 != 0
    check(B.asks(switchOn: on, connected: connected, runsAnyway: runs, asked: asked) == (bits == 3),
          "asks: switch \(on), session \(connected), runs anyway \(runs), asked \(asked)")
}

check(B.settle >= 2 && B.settle <= 5, "the picture stops soon after Sill is left, never at a glance away")
check(B.title == "Stay Connected in the Background", "the title")
let words = B.footnote(mac: "Studio")
check(words.contains("Studio keeps your session") && words.contains("about 30 seconds at most"), "the footnote says that the Mac keeps the session, and for how long")
check(words.contains("the session ends") && words.contains("connects again"), "…what happens then")
check(words.contains("battery") && words.contains("cellular data"), "…and what it costs")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
