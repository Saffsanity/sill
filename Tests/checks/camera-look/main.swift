import Foundation
import Security

// Sill Camera's look at the program that asks to feed it (CameraFeedLook), on programs of this check's own (README.md).
typealias L = CameraFeedLook
typealias P = CameraFeedPolicy
let genuineID = "check.sill.genuine", strangerID = "check.sill.stranger"
let wanted = "identifier \"\(genuineID)\""
let team = "9B2KKVM937"        // any team: Sill's requirement is replaced by `wanted`, as nothing here is signed by a team
let fm = FileManager.default

/// What the look says of `pid`, as Sill Camera takes it at its connection: `version` the life of the pid it connected in.
func seen(_ pid: Int32, version: Int32?, pass: String?, folder: String) -> P.Seen {
    // As macOS 27.3's CoreMediaIO passes Sill on: with an empty token.
    L.seen(signingID: "unknown", pid: pid, team: team, connection: Data(count: 32), connected: version, passedOn: true, pass: pass, requirement: wanted, folder: folder)
}

// The check as its own child inside the sandbox: "look PID VERSION FOLDER [PASS]" or "opens FOLDER PASS…", one line out.
let args = CommandLine.arguments
if args.count >= 5, args[1] == "look" {
    let s = seen(Int32(args[2])!, version: Int32(args[3])!, pass: args.count > 5 ? args[5] : nil, folder: args[4])
    let again = L.running(L.token(pid: Int32(args[2])!, version: Int32(args[3])!), L.requirement(wanted)!)   // once the look is over
    print("\(P.sinkVerdict(P.look(s), feeder: nil, client: UUID())) process \(s.process ?? 1) file \(s.file.map(String.init) ?? "-") pass \(s.pass.map { "\($0)" } ?? "-") after \(again)")
    exit(0)
}
if args.count >= 4, args[1] == "opens" {
    print(args[3...].map { CameraFeedPass.opens(args[2], with: $0) ? "yes" : "no" }.joined(separator: " "))
    exit(0)
}

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
@discardableResult func run(_ path: String, _ arguments: [String]) -> (status: Int32, out: String) {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path); p.arguments = arguments; p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "\(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
}

// MARK: The programs

let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"] ?? NSTemporaryDirectory() + "camera-look-\(getpid())").resolvingSymlinksInPath()
let apps = scratch.appendingPathComponent("apps"), parts = scratch.appendingPathComponent("parts")
for d in [apps, parts] { try? fm.createDirectory(at: d, withIntermediateDirectories: true) }
/// Says it is ready, then waits; "exec PATH" makes it another program, the end of its input ends it.
let code = """
#include <stdio.h>
#include <string.h>
#include <unistd.h>
int main(void) {
    char line[4096];
    printf("%s\\n", WHO); fflush(stdout);
    while (fgets(line, sizeof line, stdin)) {
        line[strcspn(line, "\\n")] = 0;
        if (!strncmp(line, "exec ", 5)) execl(line + 5, line + 5, (char *)0);
    }
    return 0;
}
"""
let source = parts.appendingPathComponent("program.c")
try! Data(code.utf8).write(to: source)
func program(_ who: String, _ id: String) -> URL {
    let out = parts.appendingPathComponent(who)
    let made = run("/usr/bin/xcrun", ["clang", "-O1", "-DWHO=\"\(who)\"", "-o", out.path, source.path])
    let signed = run("/usr/bin/codesign", ["--force", "--sign", "-", "--identifier", id, out.path])
    if made.status != 0 || signed.status != 0 { print("FAIL: no program to look at (\(made.status), \(signed.status))"); exit(1) }
    return out
}
let genuine = program("genuine", genuineID), stranger = program("stranger", strangerID)
/// An app of the check's own: `name`.app with a genuine app's Info.plist and signature, whatever program it then holds.
@discardableResult func app(_ name: String, in folder: URL = apps, holding file: URL? = nil) -> URL {
    let a = folder.appendingPathComponent(name + ".app"), macOS = a.appendingPathComponent("Contents/MacOS")
    try? fm.removeItem(at: a)
    try! fm.createDirectory(at: macOS, withIntermediateDirectories: true)
    try! PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": genuineID, "CFBundleExecutable": "Program", "CFBundlePackageType": "APPL"], format: .xml, options: 0)
        .write(to: a.appendingPathComponent("Contents/Info.plist"))
    let exe = macOS.appendingPathComponent("Program")
    try! fm.copyItem(at: genuine, to: exe)
    if run("/usr/bin/codesign", ["--force", "--sign", "-", a.path]).status != 0 { print("FAIL: \(name) could not be signed"); exit(1) }
    if let file { try! fm.removeItem(at: exe); try! fm.copyItem(at: file, to: exe) }
    return a
}
func exe(_ a: URL) -> URL { a.appendingPathComponent("Contents/MacOS/Program") }
/// The genuine app's own program, signed with its bundle.
let kept = app("Kept", in: parts)

/// One of the programs, running, and the life of its pid as it was once it said it runs (as a client's is when it connects).
final class Client {
    let process = Process(), input = Pipe(), output = Pipe()
    let pid: Int32, version: Int32
    init(_ a: URL, says who: String) {
        process.executableURL = exe(a); process.standardInput = input; process.standardOutput = output
        try! process.run()
        pid = process.processIdentifier
        let said = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
        check(said == who + "\n", "\(a.lastPathComponent) runs the \(who) program (\(said.debugDescription))")
        version = L.version(of: pid) ?? -1
        check(version >= 0, "its life of pid \(pid)")
    }
    func tell(_ line: String) { input.fileHandleForWriting.write(Data((line + "\n").utf8)) }
    func next() -> String { String(decoding: output.fileHandleForReading.availableData, as: UTF8.self) }
    func end() { process.terminate(); process.waitUntilExit() }
}
/// What Sill Camera answers. These programs are not in the Applications folder, so one whose running code cannot be told is
/// refused as `elsewhere` here, where a Sill that cannot be told is `unchecked`; either way nobody is taken.
func verdict(_ s: P.Seen) -> P.SinkVerdict { P.sinkVerdict(P.look(s), feeder: nil, client: UUID()) }
let folder = apps.path + "/"
let want = L.requirement(wanted)!

/// The same look inside a camera extension's sandbox, by the check as a child of its own.
func sandboxed(_ arguments: [String]) -> String {
    run("/usr/bin/sandbox-exec", ["-D", "APPS=\(apps.path)", "-f", sandboxProfile, Bundle.main.executablePath!] + arguments).out
}
// module.py builds from a copy of main.swift, so the profile is found from the repository, whose .build holds this program.
let sandboxProfile: String = {
    var up = URL(fileURLWithPath: Bundle.main.executablePath!).deletingLastPathComponent()
    while up.path != "/" {
        let p = up.appendingPathComponent("Tests/checks/camera-look/like-an-extension.sb").path
        if fm.fileExists(atPath: p) { return p }
        up.deleteLastPathComponent()
    }
    return fm.currentDirectoryPath + "/Tests/checks/camera-look/like-an-extension.sb"
}()
let pass = CameraFeedPass.make(folder: folder).pass ?? ""
check(P.passAcceptable(pass), "a read pass for the check's apps (\(pass.count) characters)")

// MARK: Tokens

let t = L.token(pid: 0x01020304, version: 7)
check(t.count == 32 && L.pid(of: t) == 0x01020304 && [UInt8](t)[20..<24].elementsEqual([4, 3, 2, 1]) && [UInt8](t)[28] == 7, "a token: 32 bytes, the pid sixth, its version last")
check(L.pid(of: t.dropLast()) == nil && L.pid(of: Data()) == nil && L.pid(of: t + [0]) == nil, "nothing else is one")
check(L.empty(Data(count: 32)) && !L.empty(t) && !L.empty(Data(count: 31) + [1]), "an empty token: every word 0")
check(L.version(of: getpid()) != nil && L.version(of: 0x7FFF_FFF0) == nil && L.program(of: getpid()) != nil && L.program(of: 0x7FFF_FFF0) == nil,
      "a process there is has a life and a program; one there isn't, neither")
check(L.requirement("nonsense (") == nil, "a requirement that does not read")

// MARK: The genuine app, running

do {
    let a = app("Genuine"), c = Client(a, says: "genuine")
    let s = seen(c.pid, version: c.version, pass: nil, folder: folder)
    check(s.process == 0 && s.file == nil && P.look(s) == .sill && verdict(s) == .accept && s.token == .connected && s.path == exe(a).path, "the genuine program running: taken, by its running code (\(s))")
    check(verdict(seen(c.pid, version: c.version - 1, pass: nil, folder: folder)) == .refuse(.elsewhere), "another life of its pid: not this process")
    let unknown = seen(c.pid, version: nil, pass: nil, folder: folder)
    check(unknown.process == nil && unknown.token == nil && verdict(unknown) == .refuse(.elsewhere),
          "an empty token and no life known: refused, though its file is genuine and so is what has the pid now (\(unknown))")
    /// The look by the token CoreMediaIO holds, with the life it connected in known or not.
    func by(_ connection: Data?, connected: Int32?) -> P.Seen {
        L.seen(signingID: nil, pid: c.pid, team: team, connection: connection, connected: connected, pass: nil, requirement: wanted, folder: folder)
    }
    let its = L.token(pid: c.pid, version: c.version)
    let own = by(its, connected: nil), ownFirst = by(its, connected: c.version - 1)
    check(own.token == .connection && own.named == .client && verdict(own) == .accept && ownFirst.token == .connection && verdict(ownFirst) == .accept,
          "its own token: asked by that, whatever is known of its life (\(own), \(ownFirst))")
    let stale = by(L.token(pid: c.pid, version: c.version - 1), connected: c.version)
    check(stale.token == .connection && verdict(stale) == .refuse(.elsewhere), "its own token of another life: refused, never helped by the life known (\(stale))")
    let none = by(nil, connected: c.version), short = by(its.dropLast(), connected: c.version)
    check(none.named == P.Named.none && none.token == .connected && verdict(none) == .accept && short.named == P.Named.none, "no token held: its life since it connected (\(none), \(short.named!))")
    let other = by(L.token(pid: getpid(), version: L.version(of: getpid())!), connected: c.version)
    check(other.process == nil && other.token == nil && other.named == .another(getpid()) && verdict(other) == .refuse(.elsewhere),
          "another process's token: nobody asked, though its own life is known (\(other))")
    let noTeam = L.seen(signingID: nil, pid: c.pid, team: nil, connection: its, connected: c.version, pass: nil, folder: folder)
    check(noTeam.process == nil && verdict(noTeam) == .refuse(.unchecked), "a Sill Camera signed by no team looks at nobody")
    let sills = L.seen(signingID: nil, pid: c.pid, team: team, connection: its, connected: nil, pass: nil, folder: folder)
    check(sills.process == -67050 && verdict(sills) == .refuse(.notSill), "and by Sill's own requirement it is a stranger (\(sills))")
    // In the sandbox: only with the pass, and only while it is held.
    let with = sandboxed(["look", "\(c.pid)", "\(c.version)", folder, pass]), without = sandboxed(["look", "\(c.pid)", "\(c.version)", folder])
    check(with.hasPrefix("accept process 0 file - pass taken after ") && !with.hasSuffix("after 0"), "in the sandbox, with the pass: taken, and the folder shut again after (\(with))")
    check(without.hasPrefix("refuse(") && without.contains("elsewhere") && without.contains("pass none") && !without.contains("process 0 "), "without it: it can't be told, so never taken (\(without))")
    let rubbish = sandboxed(["look", "\(c.pid)", "\(c.version)", folder, "rubbish"])
    check(rubbish.contains("elsewhere") && rubbish.contains("pass refused(") && !rubbish.contains("process 0 "), "with rubbish for a pass: the same (\(rubbish))")
    c.end()
    check(verdict(seen(c.pid, version: c.version, pass: nil, folder: folder)) == .refuse(.unchecked), "it quit: nobody")
}

// MARK: A stranger's, plain

do {
    let a = app("Stranger", holding: stranger), c = Client(a, says: "stranger")
    let s = seen(c.pid, version: c.version, pass: nil, folder: folder)
    check(P.notSillStatuses.contains(s.process ?? 0) && verdict(s) == .refuse(.notSill), "a stranger's program in a copy of the genuine app: refused as one (\(s))")
    c.end()
}

// MARK: A stranger's with the genuine one in its place

/// The app at the stranger's path is genuine by now; the program that runs is still the stranger's.
func judge(_ c: Client, _ a: URL, _ what: String) {
    check(L.file(a.path, want) == 0, "\(what): the app at its path is genuine now, in every way (\(L.file(a.path, want)))")
    let s = seen(c.pid, version: c.version, pass: nil, folder: folder)
    check(s.process != 0 && verdict(s) != .accept, "\(what): refused by what runs (\(s))")
    let inside = sandboxed(["look", "\(c.pid)", "\(c.version)", folder, pass])
    check(inside.hasPrefix("refuse(") && !inside.contains("process 0 "), "\(what), in the sandbox: refused (\(inside))")
}
do {
    let a = app("Renamed", holding: stranger), c = Client(a, says: "stranger")
    let g = parts.appendingPathComponent("g"); try! fm.copyItem(at: exe(kept), to: g)
    check(rename(g.path, exe(a).path) == 0, "the genuine program renamed over the running stranger's")
    judge(c, a, "renamed over")
    let s = seen(c.pid, version: c.version, pass: nil, folder: folder)
    check(s.path == exe(a).path && s.file == 0 && P.look(s) == .changed && verdict(s) == .refuse(.changed), "and told as a Sill that was replaced (\(s))")
    c.end()
}
do {
    let a = app("Moved", holding: stranger), c = Client(a, says: "stranger")
    try! fm.moveItem(at: a, to: parts.appendingPathComponent("away.app")); app("Moved")
    judge(c, a, "its folder moved away and the genuine app put there")
    c.end()
}
do {
    let a = app("Removed", holding: stranger), c = Client(a, says: "stranger")
    try! fm.removeItem(at: a); app("Removed")
    judge(c, a, "its folder removed and the genuine app put there")
    c.end()
}
do {
    let a = app("Written", holding: stranger), c = Client(a, says: "stranger")
    let f = try! FileHandle(forWritingTo: exe(a)); let bytes = try! Data(contentsOf: exe(kept))
    try! f.truncate(atOffset: 0); f.write(bytes); try! f.close()
    judge(c, a, "the genuine program's bytes written into its own file")
    c.end()
}

// MARK: One that becomes the genuine program

do {
    let a = app("Becomes", holding: stranger), g = app("Target"), c = Client(a, says: "stranger")
    c.tell("exec \(exe(g).path)")
    check(c.next() == "genuine\n", "the same process, now the genuine program")
    let now = L.version(of: c.pid) ?? -1
    check(now != c.version, "in another life of its pid (\(c.version), \(now))")
    let s = seen(c.pid, version: c.version, pass: nil, folder: folder)
    check(s.process != 0 && verdict(s) == .refuse(.elsewhere), "asked by the token it connected with: nobody (\(s))")
    check(verdict(seen(c.pid, version: now, pass: nil, folder: folder)) == .accept, "asked afresh it is the genuine program, as it is")
    c.end()
}

// MARK: The pass

do {
    let another = CameraFeedPass.make(folder: parts.path + "/").pass ?? ""
    let said = sandboxed(["opens", folder, pass, pass, another, "rubbish", "", pass])
    check(said == "yes yes no no no yes", "in the sandbox a pass opens its own folder, again and again; another folder's, rubbish and nothing do not (\(said))")
}

try? fm.removeItem(at: scratch)
print("camera-look: \(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
