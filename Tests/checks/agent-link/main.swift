import Darwin
import Foundation

// Both ends of an AI agent's way into this Mac, for real (Sources/SillMenuBar/AgentLink.swift). This program is Sill's
// end; started with --mcp it is the command. See run.sh and README.md.

let folderKey = "SILL_CHECK_AGENT_FOLDER"
if AgentPolicy.mode(CommandLine.arguments) == .serve {
    AgentCommand(folder: URL(fileURLWithPath: ProcessInfo.processInfo.environment[folderKey]!), version: "check").run()
}
setvbuf(stdout, nil, _IOLBF, 0)
signal(SIGPIPE, SIG_IGN)

var failures = 0, checks = 0
func check(_ what: String, _ ok: Bool, _ got: @autoclosure () -> String = "") {
    checks += 1
    if ok { print("ok: \(what)") } else { failures += 1; print("FAIL: \(what) \(got())") }
}
func check<T: Equatable>(_ what: String, _ got: T, _ want: T) { check(what, got == want, "got \(got), want \(want)") }

/// What the test sets and the server reads, from any thread.
final class World: @unchecked Sendable {
    private let lock = NSLock()
    private func locked<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }
    private var _conditions = AgentPolicy.Conditions(switchOn: true, unlocked: true, dark: false)
    private var _answer: AgentPolicy.Consent? = .allowed, _lines: [String] = [], _asked = 0, _withdrawn = 0
    var conditions: AgentPolicy.Conditions { get { locked { _conditions } } set { locked { _conditions = newValue } } }
    var answer: AgentPolicy.Consent? { get { locked { _answer } } set { locked { _answer = newValue } } }
    var asked: Int { locked { _asked } }
    var withdrawn: Int { locked { _withdrawn } }
    var lines: [String] { locked { _lines } }
    func log(_ s: String) { locked { _lines.append(s) } }
    func ask() { locked { _asked += 1 } }
    func withdraw() { locked { _withdrawn += 1 } }
}

func until(_ seconds: Double = 3, _ f: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end { if f() { return true }; usleep(10_000) }
    return f()
}

/// One Sill, in a folder of its own (its quiet time after a no is its own too).
final class Sill {
    let world = World(), folder: URL, server: AgentServer
    var socket: String { folder.appendingPathComponent(AgentPolicy.socketName).path }
    init(start: Bool = true) {
        // Short: a socket's path has 104 bytes.
        folder = URL(fileURLWithPath: "/tmp/sill-agent-\(getpid())-\(UInt32.random(in: 0...99_999))")
        let w = world
        server = AgentServer(folder: folder, around: .init(
            conditions: { w.conditions },
            ask: { _, reply in w.ask(); if let a = w.answer { DispatchQueue.global().async { reply(a) } }; return { w.withdraw() } },
            hands: AgentStandIn(log: { w.log($0) }), log: { w.log($0) }, answerWait: 0.6))
        if start { server.start() }
    }
    func end() { server.stop(); try? FileManager.default.removeItem(at: folder) }
}

/// An AI app: starts the command and talks to it.
final class App {
    let process = Process(), input = Pipe(), output = Pipe()
    let reader: LocalSocket.LineReader
    private var next = 1
    private var early: [Int: [String: Any]] = [:]
    init(_ folder: URL) {
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        process.arguments = ["--mcp"]
        process.environment = [folderKey: folder.path]
        process.standardInput = input
        process.standardOutput = output
        try! process.run()
        reader = LocalSocket.LineReader(fd: output.fileHandleForReading.fileDescriptor, limit: 1 << 24)
    }
    func say(_ m: [String: Any]) { _ = LocalSocket.send(input.fileHandleForWriting.fileDescriptor, MCPFront.line(m)) }
    func hear(_ seconds: Double = 5) -> [String: Any]? {
        guard case .line(let l) = reader.next(timeout: seconds) else { return nil }
        return (try? JSONSerialization.jsonObject(with: l)) as? [String: Any]
    }
    func hear(id: Int, _ seconds: Double = 5) -> [String: Any]? {
        if let m = early.removeValue(forKey: id) { return m }
        while let m = hear(seconds) {
            if m["id"] as? Int == id { return m }
            if let other = m["id"] as? Int { early[other] = m }
        }
        return nil
    }
    @discardableResult func ask(_ method: String, _ params: [String: Any] = [:]) -> Int {
        var params = params
        params["_meta"] = ["io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": [String: Any](),
                           "io.modelcontextprotocol/clientInfo": ["name": "Check\nApp", "version": "1"]]
        let id = next; next += 1
        say(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
        return id
    }
    @discardableResult func start(_ tool: String, _ arguments: [String: Any] = [:]) -> Int { ask("tools/call", ["name": tool, "arguments": arguments]) }
    func text(_ m: [String: Any]?) -> String {
        guard let r = m?["result"] as? [String: Any], let c = r["content"] as? [[String: Any]] else { return "nothing: \(m ?? [:])" }
        return c.compactMap { $0["text"] as? String }.joined()
    }
    func call(_ tool: String, _ arguments: [String: Any] = [:]) -> String { text(hear(id: start(tool, arguments))) }
    func quit() { try? input.fileHandleForWriting.close(); process.waitUntilExit() }
}
typealias R = AgentPolicy.Refusal

// The protocol, with nobody asked until a step.
do {
    let sill = Sill(), app = App(sill.folder)
    let found = app.hear(id: app.ask("server/discover"))?["result"] as? [String: Any]
    check("server/discover answers", found?["resultType"] as? String, "complete")
    let tools = (app.hear(id: app.ask("tools/list"))?["result"] as? [String: Any])?["tools"] as? [[String: Any]]
    check("eleven tools", tools?.count, 11)
    check("nobody is asked, and Sill not dialled, before a step", sill.world.asked == 0 && !sill.world.lines.contains { $0.contains("connected") })
    let list = app.call("list_windows")
    check("the windows, without Sill's, Passwords' and nobody's", list, "11 com.apple.TextEdit Shopping\n14 com.apple.SecurityAgent Password")
    check("asked once", sill.world.asked, 1)
    check("a click is done", app.call("click", ["element": "11.ok"]), "Done.")
    check("not asked again", sill.world.asked, 1)
    check("a click on Sill is refused", app.call("click", ["element": "13.ok"]), R.sill.sentence)
    check("a look at Sill is refused", app.call("look", ["window": 13]), R.sill.sentence)
    check("a look at Passwords is refused", app.call("look", ["window": 12]), R.passwords.sentence)
    check("a click on macOS's question is refused", app.call("click", ["element": "14.ok"]), R.securityQuestion.sentence)
    check("opening Passwords is refused", app.call("open_app", ["app": "com.apple.Passwords"]), R.passwords.sentence)
    usleep(1_100_000)   // the pace
    check("typing a password is refused", app.call("type", ["text": "hunter2", "element": "11.password"]), R.passwordField.sentence)
    check("typing elsewhere is done", app.call("type", ["text": "milk and eggs", "element": "11.ok"]), "Done.")
    check("a place Sill can't name is refused", app.call("click", ["element": "99.ok"]), R.unknownPlace.sentence)
    let picture = app.hear(id: app.start("look", ["window": 11]))?["result"] as? [String: Any]
    let image = (picture?["content"] as? [[String: Any]])?.first
    check("a picture comes across whole", Data(base64Encoded: image?["data"] as? String ?? "")?.count, 200_000)
    let log = sill.world.lines.joined(separator: "\n")
    check("the log counts what was typed", log.contains("type (13 characters) in com.apple.TextEdit: done"), log)
    check("the log never holds it, nor a title", !log.contains("milk") && !log.contains("hunter2") && !log.contains("Shopping"), log)
    check("the AI app's name is one line in quotes", log.contains("“CheckApp”"), log)
    app.quit()
    check("the command ends with its input", app.process.terminationStatus, 0)
    check("and Sill lets it go", until { sill.world.lines.contains { $0.contains("left after") } })
    sill.end()
}

// The older era.
do {
    let sill = Sill(), app = App(sill.folder)
    app.say(["jsonrpc": "2.0", "id": 100, "method": "initialize", "params": ["protocolVersion": "2025-06-18", "capabilities": [String: Any](), "clientInfo": ["name": "Old", "version": "1"]]])
    check("initialize agrees on the asked version", (app.hear(id: 100)?["result"] as? [String: Any])?["protocolVersion"] as? String, "2025-06-18")
    app.say(["jsonrpc": "2.0", "method": "notifications/initialized"])
    app.say(["jsonrpc": "2.0", "id": 101, "method": "tools/call", "params": ["name": "click", "arguments": ["element": "11.ok"]]])
    check("and then a step is done", app.text(app.hear(id: 101)), "Done.")
    _ = LocalSocket.send(app.input.fileHandleForWriting.fileDescriptor, Data(repeating: 0x61, count: MCPFront.longestLine + 10) + Data("\n".utf8))
    check("a line too long is refused, and the next one read", app.hear()?["error"] != nil && app.call("click", ["element": "11.ok"]) == "Done.")
    app.quit(); sill.end()
}

// The person's answers.
do {
    let sill = Sill(), app = App(sill.folder)
    sill.world.answer = .lookOnly
    check("look only: a look", app.call("read", ["window": 11]).contains("button OK"))
    check("look only: no click", app.call("click", ["element": "11.ok"]), R.lookOnly.sentence)
    app.quit(); sill.end()
}
do {
    let sill = Sill(), app = App(sill.folder)
    sill.world.answer = .declined
    check("don't allow: refused", app.call("list_windows"), R.declined.sentence)
    check("don't allow: for the connection", app.call("list_windows"), R.declined.sentence)
    check("asked once", sill.world.asked, 1)
    app.quit()
    check("gone", until { sill.world.lines.contains { $0.contains("left after") } })
    let again = App(sill.folder)
    sill.world.answer = .allowed
    check("coming straight back is not asked about", again.call("list_windows"), R.askedLately.sentence)
    check("still asked once", sill.world.asked, 1)
    again.quit(); sill.end()
}
do {
    let sill = Sill(), app = App(sill.folder)
    sill.world.answer = nil
    check("no answer is a no", app.call("click", ["element": "11.ok"]), R.noAnswer.sentence)
    check("the question is taken away", sill.world.withdrawn, 1)
    check("and not put again at once", app.call("click", ["element": "11.ok"]), R.askedLately.sentence)
    check("nothing was done", !sill.world.lines.contains { $0.contains("would click") })
    app.quit(); sill.end()
}
do {
    let sill = Sill(), app = App(sill.folder)
    sill.world.answer = nil
    let id = app.start("list_windows")
    check("the question is up", until { sill.world.asked == 1 })
    app.say(["jsonrpc": "2.0", "method": "notifications/cancelled", "params": ["requestId": id]])
    check("given up: the question goes", until { sill.world.withdrawn == 1 })
    check("and is not put again at once", app.call("list_windows"), R.askedLately.sentence)
    app.quit(); sill.end()
}

// What ends a step under way.
func midway(_ what: String, _ want: R, _ change: (Sill) -> Void) {
    let sill = Sill(), app = App(sill.folder)
    let id = app.start("wait", ["window": 11, "seconds": 20])
    _ = until { sill.world.asked == 1 }
    usleep(150_000)
    let began = Date()
    change(sill)
    check("\(what) ends a step under way", app.text(app.hear(id: id)), want.sentence)
    check("\(what): within a second", Date().timeIntervalSince(began) < 1)
    app.quit(); sill.end()
}
midway("a lock", .locked) { $0.world.conditions.unlocked = false }
midway("a dark screen", .dark) { $0.world.conditions.dark = true }
midway("the switch", .off) { $0.world.conditions.switchOn = false }
midway("Stop", .stopped) { $0.server.stopAgent() }
do {
    let sill = Sill(), app = App(sill.folder)
    check("done before Stop", app.call("click", ["element": "11.ok"]), "Done.")
    sill.server.stopAgent()
    check("Stop holds for the connection", app.call("click", ["element": "11.ok"]), R.stopped.sentence)
    app.quit()
    _ = until { sill.world.lines.contains { $0.contains("left after") } }
    let again = App(sill.folder)
    check("and coming straight back is not asked about", again.call("click", ["element": "11.ok"]), R.askedLately.sentence)
    again.quit(); sill.end()
}
do {
    let sill = Sill(), app = App(sill.folder)
    sill.world.conditions.unlocked = false
    check("a locked Mac refuses", app.call("list_windows"), R.locked.sentence)
    check("and asks nobody", sill.world.asked, 0)
    app.quit(); sill.end()
}

// A call given up.
do {
    let sill = Sill(), app = App(sill.folder)
    _ = app.call("list_windows")
    let id = app.start("wait", ["window": 11, "seconds": 20])
    usleep(100_000)
    app.say(["jsonrpc": "2.0", "method": "notifications/cancelled", "params": ["requestId": id]])
    let next = app.start("click", ["element": "11.ok"])
    let first = app.hear(3)
    check("a call given up is never answered, and the next goes on", first?["id"] as? Int, next)
    app.quit(); sill.end()
}

// One at a time, and the pace.
do {
    let sill = Sill(), one = App(sill.folder), two = App(sill.folder)
    check("the first agent", one.call("click", ["element": "11.ok"]), "Done.")
    check("a second one waits its turn", two.call("click", ["element": "11.ok"]), R.busy.sentence)
    one.quit()
    _ = until { sill.world.lines.contains { $0.contains("left after") } }
    check("and has it once the first left, asked about anew", two.call("click", ["element": "11.ok"]) == "Done." && sill.world.asked == 2)
    usleep(1_100_000)
    let ids = (0..<14).map { _ in two.start("click", ["element": "11.ok"]) }
    let answers = ids.map { two.text(two.hear(id: $0)) }
    check("ten steps a second", answers.filter { $0 == "Done." }.count, 10)
    check("the rest are told to wait", answers.filter { $0 == R.tooFast.sentence }.count, 4)
    two.quit(); sill.end()
}

// Who is at the other end.
func run(_ path: String, _ arguments: [String], input: String? = nil) -> (Process, Pipe) {
    let p = Process(), out = Pipe(), i = Pipe()
    p.executableURL = URL(fileURLWithPath: path); p.arguments = arguments
    p.standardOutput = out; p.standardInput = i; p.standardError = FileHandle.nullDevice
    try! p.run()
    if let input { i.fileHandleForWriting.write(Data(input.utf8)) }
    return (p, out)
}
do {
    let sill = Sill()
    let (nc, out) = run("/usr/bin/nc", ["-U", sill.socket], input: "{\"call\":1,\"tool\":\"list_windows\",\"arguments\":{}}\n")
    let reader = LocalSocket.LineReader(fd: out.fileHandleForReading.fileDescriptor)
    var said = ""
    if case .line(let l) = reader.next(timeout: 3) { said = String(decoding: l, as: UTF8.self) }
    check("another program of this user is refused", said, "{\"refused\":\"notSill\"}")
    if case .line(let l) = reader.next(timeout: 0.5) { check("and told nothing more", false, String(decoding: l, as: UTF8.self)) } else { check("and told nothing more", true) }
    check("and nobody is asked", sill.world.asked, 0)
    nc.terminate()
    var st = stat()
    check("the folder is this user's alone", lstat(sill.folder.path, &st) == 0 && st.st_mode & 0o777 == 0o700)
    check("the socket too", lstat(sill.socket, &st) == 0 && st.st_mode & 0o777 == 0o600)
    sill.server.stop()
    check("stopped: no socket", lstat(sill.socket, &st) != 0)
    let app = App(sill.folder)
    check("and the command says so", app.call("list_windows"), R.notRunning.sentence)
    sill.server.start()
    check("on again: the same command goes on", app.call("list_windows").contains("TextEdit"))
    app.quit(); sill.end()
}
do {
    let sill = Sill(start: false)
    _ = LocalSocket.privateFolder(sill.folder)
    let (nc, out) = run("/usr/bin/nc", ["-lU", sill.socket], input: "{\"ready\":true}\n")
    _ = until { FileManager.default.fileExists(atPath: sill.socket) }
    let app = App(sill.folder)
    check("a program that listens in Sill's place is refused by the command", app.call("type", ["text": "secret"]), R.notSill.sentence)
    nc.terminate(); nc.waitUntilExit()
    check("and is sent nothing", out.fileHandleForReading.readDataToEndOfFile().count, 0)
    app.quit(); sill.end()
}

print("agent-link: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
