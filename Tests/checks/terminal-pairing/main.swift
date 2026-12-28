import Foundation

// Checks TerminalPairing (Sources/SillMenuBar/TerminalPairing.swift): the rules and words of pairing from the
// terminal (issue #180). The socket, Open Directory and the code signatures are TerminalPairingLink's and are tried
// on a loopback test host (docs/BUILD-AND-RUN.md); what decides is here, pure.

typealias TP = TerminalPairing
var failures = 0
var checks = 0
func check<T: Equatable>(_ desc: String, _ got: T, _ want: T) {
    checks += 1
    if got == want { print("ok: \(desc)"); return }
    failures += 1
    print("FAIL: \(desc): got \(got), want \(want)")
}

// Which launch is the command.
check("no flag: the app starts", TP.mode(["Sill"]), .app)
check("the flag as the program's name is no flag", TP.mode(["--pair-code"]), .app)
check("--pair-code: the command, with its QR code", TP.mode(["Sill", "--pair-code"]), .pair(qr: true))
check("--pair-code --no-qr: without it", TP.mode(["Sill", "--pair-code", "--no-qr"]), .pair(qr: false))
check("--no-qr alone is not the command (AppArgument refuses it)", TP.mode(["Sill", "--no-qr"]), .app)
check("--pair-code --help: its help", TP.mode(["Sill", "--pair-code", "--help"]), .help)
check("-h before the flag: its help", TP.mode(["Sill", "-h", "--pair-code"]), .help)
check("--help alone is not the command (AppArgument prints its list)", TP.mode(["Sill", "--help"]), .app)
check("the app's own arguments with no flag", TP.mode(["Sill", "--synthetic", "-SillLogFile", "/tmp/x"]), .app)

// The messages.
let ready = TP.Reply()
check("ready is an empty object", String(decoding: TP.encodeLine(ready), as: UTF8.self), "{}\n")
let offer = TP.Reply(code: "482913557208", link: "sill://pair?v=1", expiresIn: 300)
check("an offer round-trips", TP.decodeReply(TP.encodeLine(offer).dropLast()), offer)
let named = TP.Reply(code: "482913557208", link: "sill://pair?v=1", expiresIn: 300, mac: "Kitchen")
check("an offer carries the name devices list this Mac by", TP.decodeReply(TP.encodeLine(named).dropLast()), named)
check("one without it still reads", TP.decodeReply(TP.encodeLine(offer).dropLast())?.mac, nil)
let refusal = TP.Reply(refused: .wrongPassword, triesLeft: 2)
check("a refusal round-trips", TP.decodeReply(TP.encodeLine(refusal).dropLast()), refusal)
check("an ending round-trips", TP.decodeReply(TP.encodeLine(TP.Reply(ended: .paired, device: "iPad")).dropLast()),
      TP.Reply(ended: .paired, device: "iPad"))
check("a request round-trips", TP.decodeRequest(TP.encodeLine(TP.Request(password: "pw")).dropLast()), TP.Request(password: "pw"))
check("each message is one line", TP.encodeLine(offer).filter { $0 == 0x0A }.count, 1)
check("not JSON is no reply", TP.decodeReply(Data("hello".utf8)), nil)
check("a reason this command does not know is no reply", TP.decodeReply(Data(#"{"refused":"later"}"#.utf8)), nil)
check("a request without a password is none", TP.decodeRequest(Data("{}".utf8)), nil)

// Wrong passwords: three in a row shut the door for 10 minutes.
var tries = TP.Tries()
check("open at first", tries.shut(now: 0), nil)
check("first wrong: 2 left", tries.wrongPassword(now: 1), 2)
check("second wrong: 1 left", tries.wrongPassword(now: 2), 1)
check("still open after two", tries.shut(now: 2), nil)
check("third wrong: shut", tries.wrongPassword(now: 3), 0)
check("shut for 10 minutes", tries.shut(now: 3), 600)
check("shut a second before", tries.shut(now: 602), 1)
check("open again after 10 minutes", tries.shut(now: 603), nil)
check("a wrong one after the door opened counts from one", tries.wrongPassword(now: 604), 2)
tries.rightPassword()
check("a right password starts the count again", tries.wrongPassword(now: 605), 2)
var t2 = TP.Tries()
_ = t2.wrongPassword(now: 0); _ = t2.wrongPassword(now: 0)
t2.rightPassword()
_ = t2.wrongPassword(now: 1); _ = t2.wrongPassword(now: 1)
check("two, a right one, two more: still open", t2.shut(now: 1), nil)
check("the shut door is constant", TP.shutFor, 600)
check("three tries", TP.maxWrongPasswords, 3)

// Sill's checks before a password, in order.
func before(sameUser: Bool = true, isSill: Bool = true, switchOn: Bool = true, shut: Double? = nil, busy: Bool = false,
            started: Bool = true, identityOK: Bool = true) -> TP.Refusal? {
    TP.refusalBeforePassword(sameUser: sameUser, isSill: isSill, switchOn: switchOn, shutFor: shut, busy: busy,
                             started: started, identityOK: identityOK)
}
check("all well: a password is taken", before(), nil)
check("another user: refused", before(sameUser: false), .notSill)
check("not Sill's program: refused", before(isSill: false), .notSill)
check("not Sill, even with the switch off: notSill first", before(isSill: false, switchOn: false), .notSill)
check("the switch off: off", before(switchOn: false), .off)
check("the switch off wins over a shut door", before(switchOn: false, shut: 5), .off)
check("shut: shut", before(shut: 5), .shut)
check("shut wins over busy", before(shut: 5, busy: true), .shut)
check("another terminal: busy", before(busy: true), .busy)
check("busy wins over starting", before(busy: true, started: false), .busy)
check("Sill starting: starting", before(started: false), .starting)
check("no identity: unavailable", before(identityOK: false), .unavailable)

// The code's end, from the window's state.
func end(_ s: TP.WindowSeen) -> String {
    guard let e = TP.ending(s) else { return "waiting" }
    return e.0.rawValue + (e.device.map { " " + $0 } ?? "")
}
check("open: still waiting", end(.open), "waiting")
check("paired: the device's name", end(.paired("Noah’s iPhone")), "paired Noah’s iPhone")
check("expired", end(.expired), "expired")
check("five wrong codes", end(.stopped), "stopped")
check("closed on the Mac: cancelled", end(.closed), "cancelled")

// The terminal leaving.
check("it opened the window and left before the end: the window closes",
      TP.closesWindowWhenTerminalLeaves(windowWasOpen: false, ended: false), true)
check("a window that was open already stays (the Mac's user's, or a device's)",
      TP.closesWindowWhenTerminalLeaves(windowWasOpen: true, ended: false), false)
check("after its end nothing closes", TP.closesWindowWhenTerminalLeaves(windowWasOpen: false, ended: true), false)

// The words.
check("the code grouped", TP.grouped("482913557208"), "4829 1355 7208")
check("not 12 digits stays as it is", TP.grouped("48291355720"), "48291355720")
check("letters stay as they are", TP.grouped("48291355720a"), "48291355720a")
check("5 minutes", TP.minutes(300), "5 minutes")
check("1 minute", TP.minutes(60), "1 minute")
check("4 minutes 40 rounds to 5", TP.minutes(280), "5 minutes")
check("45 seconds", TP.minutes(45), "45 seconds")
check("1 second", TP.minutes(1), "1 second")
check("0 seconds says 1 second", TP.minutes(0), "1 second")
check("the offer's lines", TP.offerLines(code: "482913557208", expiresIn: 300, mac: "Mac mini"), [
    "Code: 4829 1355 7208",
    "Works once, for 5 minutes.",
    "",
    "On the iPhone or iPad, open Sill and tap Mac mini (away from home, tap Add a Mac…), then scan the QR code, or tap Enter Code Instead and type the code.",
    "",
    "Waiting for the iPhone or iPad… Press Control-C to stop; the code then stops working.",
])
check("off", TP.refusalLine(.init(refused: .off)), "Pairing from the terminal is off. Turn on Pair from the terminal in Sill's Settings › Devices.")
check("wrong, 2 left", TP.refusalLine(.init(refused: .wrongPassword, triesLeft: 2)), "That password isn't right. 2 more tries.")
check("wrong, 1 left", TP.refusalLine(.init(refused: .wrongPassword, triesLeft: 1)), "That password isn't right. One more try, then wait 10 minutes.")
check("wrong, the door shut", TP.refusalLine(.init(refused: .wrongPassword, triesLeft: 0)), "That password isn't right. Try again in 10 minutes.")
check("shut, 9 minutes left", TP.refusalLine(.init(refused: .shut, wait: 540)), "Too many wrong passwords. Try again in 9 minutes.")
check("shut, 30 s left", TP.refusalLine(.init(refused: .shut, wait: 30)), "Too many wrong passwords. Try again in 30 seconds.")
check("not Sill", TP.refusalLine(.init(refused: .notSill)), "Pairing stopped: what answered isn't Sill.")
check("busy", TP.refusalLine(.init(refused: .busy)), "Another terminal is pairing a device now. Try again when it's done.")
check("starting", TP.refusalLine(.init(refused: .starting)), "Sill is still starting. Try again in a moment.")
check("unavailable, with why", TP.refusalLine(.init(refused: .unavailable, detail: "the key couldn’t be read")),
      "Sill can't pair devices now: the key couldn’t be read.")
check("no code", TP.refusalLine(.init(refused: .noCode)), "Sill didn't show a code. Try again.")
check("paired", TP.endLine(.paired, device: "iPad"), "Paired iPad. It stays paired, also after a restart; remove it in Sill's Settings › Devices.")
check("expired", TP.endLine(.expired, device: nil), "The code ran out. Run this again for a new one.")
check("stopped", TP.endLine(.stopped, device: nil), "Pairing stopped after 5 wrong codes. Run this again for a new one.")
check("cancelled", TP.endLine(.cancelled, device: nil), "The pairing window was closed on the Mac; the code no longer works.")
check("not running", TP.notRunning, "Sill isn't running. Open it first (open -a Sill), then try again.")
check("the prompt names the user", TP.passwordPrompt(user: "noah"), "Sill needs your Mac password to show a pairing code.\nPassword for noah: ")
let help = TP.help(program: "/Applications/Sill.app/Contents/MacOS/Sill")
check("the help's usage line", help.contains("Usage: /Applications/Sill.app/Contents/MacOS/Sill --pair-code [--no-qr]"), true)
check("the help says the password, the 5 minutes, Control-C and the switch",
      ["Mac password", "5 minutes", "Control-C", "Pair from the terminal"].allSatisfy(help.contains), true)
check("the toggle", TP.toggle, "Pair from the terminal")
check("the footnote names the command, kept on one line, and the password",
      TP.footnote.contains("Sill\u{00A0}\u{2011}\u{2011}pair\u{2011}code") && TP.footnote.contains("this Mac’s password"), true)

// The log: what happened, never a code (no run of 4 digits: a pid has at most 5, a code 12 grouped by 4).
let logs = [TP.Log.asked(pid: 4242), TP.Log.wrongPassword(pid: 4242, left: 2), TP.Log.wrongPassword(pid: 4242, left: 1),
            TP.Log.wrongPassword(pid: 4242, left: 0), TP.Log.refused(.off, pid: 4242), TP.Log.shown(pid: 4242),
            TP.Log.ended(.paired, pid: 4242), TP.Log.left(pid: 4242, closed: true), TP.Log.left(pid: 4242, closed: false),
            TP.Log.otherUser(uid: 502), TP.Log.switchLine(on: true), TP.Log.switchLine(on: false)]
check("every log line starts the same way", logs.allSatisfy { $0.hasPrefix("Pairing from the terminal") }, true)
check("a wrong password, 2 left", TP.Log.wrongPassword(pid: 7, left: 2), "Pairing from the terminal: a wrong password from process 7 (2 tries left).")
check("a wrong password, 1 left", TP.Log.wrongPassword(pid: 7, left: 1), "Pairing from the terminal: a wrong password from process 7 (1 try left).")
check("the door shut", TP.Log.wrongPassword(pid: 7, left: 0), "Pairing from the terminal: a wrong password from process 7; refused for 10 minutes.")
check("the terminal left and its window closed", TP.Log.left(pid: 7, closed: true), "Pairing from the terminal: process 7 left; the pairing window it opened closed.")
check("the terminal left", TP.Log.left(pid: 7, closed: false), "Pairing from the terminal: process 7 left.")

// The QR code as text: two rows a line, a quiet zone, dark on light.
let one = [[true]]
check("one module, no quiet zone", TP.qrLines(one, quiet: 0), ["▀"])
check("one module in a quiet zone of 1", TP.qrLines(one, quiet: 1), [" ▄ ", "   "])
let two = [[true, false], [false, true]]
check("a diagonal", TP.qrLines(two, quiet: 0), ["▀▄"])
let three = [[true, true, false], [true, false, false], [false, false, true]]
check("three rows: the last line's lower half empty", TP.qrLines(three, quiet: 0), ["█▀ ", "  ▀"])
check("a ragged matrix is nothing", TP.qrLines([[true], [true, false]]), [])
check("an empty matrix is nothing", TP.qrLines([]), [])
let big = (0..<21).map { r in (0..<21).map { c in (r * 7 + c * 3) % 5 == 0 } }
let lines = TP.qrLines(big)
check("21 modules with the quiet zone of 2: 25 wide", lines.allSatisfy { $0.count == 25 }, true)
check("…and 13 lines", lines.count, 13)
check("the quiet zone's first line is blank", lines.first, String(repeating: " ", count: 25))

print(failures == 0 ? "PASS: \(checks) checks" : "FAIL: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
