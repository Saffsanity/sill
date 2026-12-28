import Darwin
import Foundation

/// An AI agent's two ends on this Mac (docs/mcp-plan.md §2, issue #479): `AgentCommand` is `Sill --mcp`, which an AI
/// app starts and talks to on stdin and stdout (MCPFront); `AgentServer` is the running Sill's, behind a socket file
/// only this user can reach (LocalSocket). The command holds no permission and decides nothing: Sill asks the person,
/// checks every step (AgentPolicy) and has the hands (`AgentHands`) do it.
/// Foundation and LocalSocket alone, no AppModel, so Tests/checks/agent-link runs both ends for real.

// MARK: The hands

/// What looks and acts for an agent. `may` must be asked right before each look at a window and each event, with where
/// it lands; anything but nil ends the step there, with that refusal.
protocol AgentHands: Sendable {
    func perform(_ tool: AgentTools.Name, _ arguments: [String: Any], may: (AgentPolicy.Target?) -> AgentPolicy.Refusal?) -> AgentOutcome
}

enum AgentOutcome: Sendable {
    /// Done, or could not be (an answer that is an error), in the app named.
    case answered(MCPFront.Answer)
    case refused(AgentPolicy.Refusal)
}

// MARK: The command

/// `Sill --mcp`. Stdout carries the protocol and nothing else.
final class AgentCommand: @unchecked Sendable {
    private let socket: String
    private let lock = NSLock()
    private var front: MCPFront                 // under `lock`
    private var given: [Int: Int32] = [:]       // under `lock`: a call's number, and the connection it went over
    private let output = NSLock()
    /// Dials and sends, in the calls' order.
    private let sender = DispatchQueue(label: "me.saffer.sill.agent-command")
    private var fd: Int32 = -1                  // on `sender`

    init(folder: URL, version: String) {
        socket = folder.appendingPathComponent(AgentPolicy.socketName).path
        front = MCPFront(version: version)
    }

    /// Until the AI app closes stdin, which ends the command and, with it, the connection to Sill.
    func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        let input = LocalSocket.LineReader(fd: 0, limit: MCPFront.longestLine)
        while true {
            switch input.next(timeout: nil) {
            case .closed, .timedOut: exit(0)
            case .tooLong: say(locked { front.tooLong() })
            case .line(let line):
                if line.allSatisfy({ $0 == 0x20 || $0 == 0x0D || $0 == 0x09 }) { continue }
                switch locked({ front.take(line) }) {
                case .nothing: break
                case .say(let d): say(d)
                case .call(let c): sender.async { self.pass(c) }
                case .giveUp(let n): sender.async { if self.fd >= 0 { _ = LocalSocket.send(self.fd, AgentWire.giveUp(n)) } }
                }
            }
        }
    }

    private func locked<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }

    private func say(_ d: Data) {
        output.lock(); defer { output.unlock() }
        if !LocalSocket.send(1, d) { exit(0) }   // the AI app is gone
    }

    private func finish(_ number: Int, _ a: MCPFront.Answer) {
        let line = locked { () -> Data? in given[number] = nil; return front.finish(number, a) }
        if let line { say(line) }
    }

    /// On `sender`.
    private func pass(_ c: MCPFront.Call) {
        // Sill itself is asked who it is before each step: what an agent types goes to nobody else.
        if fd >= 0, !LocalSocket.peerIsThisProgram(fd) { shutdown(fd, SHUT_RDWR); fd = -1 }
        if fd < 0, let no = dial() { finish(c.number, .error(no.sentence)); return }
        locked { given[c.number] = fd }
        guard LocalSocket.send(fd, AgentWire.call(c)) else {
            shutdown(fd, SHUT_RDWR)
            fd = -1
            finish(c.number, .error(AgentPolicy.Refusal.noReply.sentence))
            return
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + AgentPolicy.replyWait) { [weak self] in
            self?.finish(c.number, .error(AgentPolicy.Refusal.noReply.sentence))
        }
    }

    /// On `sender`: a connection to Sill, or why there is none.
    private func dial() -> AgentPolicy.Refusal? {
        guard let new = LocalSocket.dial(socket) else { return .notRunning }
        guard let p = LocalSocket.peer(new), p.uid == getuid(), LocalSocket.peerIsThisProgram(new) else { close(new); return .notSill }
        let reader = LocalSocket.LineReader(fd: new, limit: AgentWire.longestAnswer)
        guard case .line(let hello) = reader.next(timeout: 5) else { close(new); return .notRunning }
        if let no = AgentWire.readHello(hello) { close(new); return no }
        fd = new
        Thread.detachNewThread { [weak self] in self?.listen(new, reader) }
        return nil
    }

    /// A thread for each connection: Sill's answers, until it closes. The descriptor is closed by `sender` alone, once
    /// it no longer uses it, so its number can't come to mean another file under it.
    private func listen(_ connection: Int32, _ reader: LocalSocket.LineReader) {
        reading: while true {
            switch reader.next(timeout: nil) {
            case .line(let l): if let a = AgentWire.readAnswer(l) { finish(a.number, a.answer) }
            case .tooLong: continue
            case .closed, .timedOut: break reading
            }
        }
        sender.async {
            if self.fd == connection { self.fd = -1 }
            let left = self.locked { self.given.filter { $0.value == connection }.map(\.key) }
            for n in left.sorted() { self.finish(n, .error(AgentPolicy.Refusal.noReply.sentence)) }
            close(connection)
        }
    }
}

// MARK: Sill's end

/// The running Sill's side: one agent at a time, its steps one after the other.
final class AgentServer: @unchecked Sendable {
    /// What the person is asked: what the AI app calls itself (only its word), and the command's process.
    struct Question: Sendable { let client: String, pid: pid_t }

    /// What the server needs of the app around it, each called on a thread of the server's own.
    struct Surroundings: Sendable {
        /// This Mac now, read each time.
        var conditions: @Sendable () -> AgentPolicy.Conditions
        /// Asks the person; the answer comes on any thread, once. Gives back what takes the question away again.
        var ask: @Sendable (Question, @escaping @Sendable (AgentPolicy.Consent) -> Void) -> (@Sendable () -> Void)
        var hands: any AgentHands
        var log: @Sendable (String) -> Void
        /// Seconds the person has to answer.
        var answerWait = AgentPolicy.answerWait
    }

    private let folder: URL
    private let around: Surroundings
    private let queue = DispatchQueue(label: "me.saffer.sill.agents")
    private var source: DispatchSourceRead?
    private var path: String?
    private let lock = NSLock()
    private var current: Session?       // under `lock`
    private var lastNo: Double?         // under `lock`

    init(folder: URL, around: Surroundings) { self.folder = folder; self.around = around }

    static func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9 }

    /// Listens; its one line in the log says where, or why not.
    func start() {
        guard source == nil else { return }
        if let why = LocalSocket.privateFolder(folder) { around.log(AgentPolicy.Log.cannotListen(why)); return }
        let path = folder.appendingPathComponent(AgentPolicy.socketName).path
        let (fd, why) = LocalSocket.listener(at: path)
        if let why { around.log(AgentPolicy.Log.cannotListen(why)); return }
        self.path = path
        let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        s.setEventHandler { [weak self] in
            guard let client = LocalSocket.accepted(fd) else { return }
            guard let self else { close(client); return }
            Thread.detachNewThread { self.serve(client) }
        }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
        around.log(AgentPolicy.Log.listening(path))
    }

    /// The switch off, or Sill quitting: no socket, and the agent that is there stops and is let go.
    func stop() {
        source?.cancel()
        source = nil
        if let path { unlink(path) }
        path = nil
        let s = locked { current }
        s?.stop()
        s?.hangUp()
    }

    /// The person's Stop: from the next event on nothing more is done for this agent. Any thread, and never waits.
    func stopAgent() {
        guard let s = locked({ current }), s.stop() else { return }
        locked { lastNo = Self.now() }   // coming straight back is not a way to be asked about at once
        around.log(AgentPolicy.Log.stopped(pid: s.pid))
    }

    private func locked<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }

    // MARK: One agent

    /// What the reading thread, the working queue and Stop share of one connection.
    private final class Session: @unchecked Sendable {
        let fd: Int32, pid: pid_t
        private let lock = NSLock()
        private var _consent = AgentPolicy.Consent.notAsked, _stopped = false, _gone = false, _closed = false
        private var waiting: Set<Int> = [], givenUp: Set<Int> = []
        init(fd: Int32, pid: pid_t) { self.fd = fd; self.pid = pid }
        private func locked<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }

        var consent: AgentPolicy.Consent { get { locked { _consent } } set { locked { _consent = newValue } } }
        var stopped: Bool { locked { _stopped } }
        var gone: Bool { locked { _gone } }
        @discardableResult func stop() -> Bool { locked { defer { _stopped = true }; return !_stopped } }
        func leave() { locked { _gone = true } }
        /// Ends the reading thread's wait. Not once the descriptor is closed, when its number may be another file's.
        func hangUp() { locked { if !_closed { shutdown(fd, SHUT_RDWR) } } }
        func closed() { locked { _closed = true } }
        /// False when too many wait already, or one with this number does.
        func add(_ n: Int) -> Bool { locked { waiting.count < AgentPolicy.mostWaiting && waiting.insert(n).inserted } }
        func giveUp(_ n: Int) { locked { if waiting.contains(n) { givenUp.insert(n) } } }
        func isGivenUp(_ n: Int) -> Bool { locked { givenUp.contains(n) || _gone } }
        func done(_ n: Int) { locked { waiting.remove(n); givenUp.remove(n) } }
    }

    private func serve(_ fd: Int32) {
        defer { close(fd) }
        // An agent that stops reading must not hold a step's thread for good.
        var patience = timeval(tv_sec: 10, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))
        guard let peer = LocalSocket.peer(fd) else { return }
        guard peer.uid == getuid() else { around.log(AgentPolicy.Log.otherUser(peer.uid)); return }
        let isSill = LocalSocket.peerIsThisProgram(fd)
        let conditions = around.conditions()
        let session = Session(fd: fd, pid: peer.pid)
        let refusal = locked { () -> AgentPolicy.Refusal? in
            let no = AgentPolicy.admit(sameUser: true, isSill: isSill, conditions: conditions, busy: current != nil)
            if no == nil { current = session }
            return no
        }
        if let refusal {
            around.log(AgentPolicy.Log.refused(refusal, pid: peer.pid))
            _ = LocalSocket.send(fd, AgentWire.hello(refusal))
            return
        }
        around.log(AgentPolicy.Log.connected(pid: peer.pid))
        let work = DispatchQueue(label: "me.saffer.sill.agent-steps")
        var steps = 0
        var pace = AgentPolicy.Pace()
        if LocalSocket.send(fd, AgentWire.hello(nil)) {
            let reader = LocalSocket.LineReader(fd: fd, limit: AgentWire.longestCall)
            reading: while true {
                switch reader.next(timeout: AgentPolicy.unusedFor) {
                case .closed, .timedOut: break reading
                case .tooLong: continue
                case .line(let line):
                    switch AgentWire.readCall(line) {
                    case .giveUp(let n): session.giveUp(n)
                    case .unreadable(nil): continue
                    case .unreadable(let n?): work.async { self.tell(session, n, .badCall) }
                    case .call(let n, let tool, let arguments, let client):
                        guard pace.take(tool, now: Self.now()), session.add(n) else {
                            around.log(AgentPolicy.Log.step(tool, letters: nil, app: nil, refusal: .tooFast, failed: false, pid: peer.pid))
                            work.async { self.tell(session, n, .tooFast) }
                            continue
                        }
                        steps += 1
                        let box = Arguments(value: arguments)
                        work.async { self.step(session, n, tool, box.value, client: client) }
                    }
                }
            }
        }
        // It left (or was let go): the step under way ends at its next look, and only then may another agent come.
        session.leave()
        work.sync {}
        around.log(AgentPolicy.Log.left(pid: peer.pid, steps: steps))
        locked { if current === session { current = nil } }
        session.closed()
    }

    private struct Arguments: @unchecked Sendable { let value: [String: Any] }

    private func tell(_ s: Session, _ n: Int, _ r: AgentPolicy.Refusal) {
        _ = LocalSocket.send(s.fd, AgentWire.answer(n, .error(r.sentence)))
    }

    /// One step, on the connection's working queue.
    private func step(_ s: Session, _ n: Int, _ tool: AgentTools.Name, _ arguments: [String: Any], client: String) {
        defer { s.done(n) }
        var app: String?
        let outcome = decide(s, n, tool, arguments, client: client, app: &app)
        let answer: MCPFront.Answer, refusal: AgentPolicy.Refusal?
        switch outcome {
        case .answered(let a): (answer, refusal) = (a, nil)
        case .refused(let r): (answer, refusal) = (.error(r.sentence), r)
        }
        around.log(AgentPolicy.Log.step(tool, letters: tool == .type ? (arguments["text"] as? String)?.count : nil, app: app,
                                        refusal: refusal, failed: answer.isError, pid: s.pid))
        if !s.isGivenUp(n) { _ = LocalSocket.send(s.fd, AgentWire.answer(n, answer)) }
        if refusal?.ends == true { s.hangUp() }
    }

    private func decide(_ s: Session, _ n: Int, _ tool: AgentTools.Name, _ arguments: [String: Any], client: String, app: inout String?) -> AgentOutcome {
        guard !s.isGivenUp(n) else { return .refused(.gaveUp) }
        guard LocalSocket.peerIsThisProgram(s.fd) else { return .refused(.notSill) }
        if let no = AgentPolicy.before(tool, consent: s.consent, stopped: s.stopped, conditions: around.conditions()) { return .refused(no) }
        if s.consent == .notAsked, let no = ask(s, n, client) { return .refused(no) }
        var seen: String?
        let outcome = around.hands.perform(tool, arguments) { target in
            if s.isGivenUp(n) { return .gaveUp }
            seen = target?.app
            return AgentPolicy.mayTouch(tool, consent: s.consent, stopped: s.stopped, conditions: around.conditions(), target: target)
        }
        app = seen.map { String($0.filter { $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) }.prefix(100)) }
        if case .answered = outcome,
           let no = AgentPolicy.mayTell(consent: s.consent, stopped: s.stopped, conditions: around.conditions(), tool: tool) { return .refused(no) }
        return outcome
    }

    /// Asks the person, and waits for the answer, the end of the time for it, Stop, or the agent's leaving.
    private func ask(_ s: Session, _ n: Int, _ client: String) -> AgentPolicy.Refusal? {
        guard AgentPolicy.mayAsk(lastNo: locked { lastNo }, now: Self.now()) else { return .askedLately }
        around.log(AgentPolicy.Log.asking(client, pid: s.pid))
        let said = Said()
        let withdraw = around.ask(Question(client: client, pid: s.pid)) { said.set($0) }
        let end = Self.now() + around.answerWait
        var left: AgentPolicy.Refusal?
        while said.answer == nil, Self.now() < end {
            if s.stopped { left = .stopped; break }
            if s.isGivenUp(n) { left = .gaveUp; break }
            // The Mac locked, went dark or had its switch turned off meanwhile: the question goes too.
            if let no = AgentPolicy.before(.look, consent: .notAsked, stopped: false, conditions: around.conditions()) { left = no; break }
            said.wait(0.25)
        }
        let answer = said.close()
        withdraw()
        if let left {
            // Taken back by the agent, it counts as asked, or a question could be flashed at the person again and again.
            if left == .gaveUp || left == .stopped { locked { lastNo = Self.now() } }
            return left
        }
        let (consent, refusal) = AgentPolicy.answered(answer)
        s.consent = consent
        if refusal != nil { locked { lastNo = Self.now() } }
        around.log(AgentPolicy.Log.answer(consent, refusal, pid: s.pid))
        return refusal
    }

    /// The person's answer: the first one, and none after the question was taken away.
    private final class Said: @unchecked Sendable {
        private let condition = NSCondition()
        private var value: AgentPolicy.Consent?, closed = false
        var answer: AgentPolicy.Consent? { condition.lock(); defer { condition.unlock() }; return value }
        func set(_ c: AgentPolicy.Consent) {
            condition.lock(); defer { condition.unlock() }
            guard value == nil, !closed else { return }
            value = c
            condition.signal()
        }
        func wait(_ seconds: Double) {
            condition.lock(); defer { condition.unlock() }
            if value == nil { _ = condition.wait(until: Date().addingTimeInterval(seconds)) }
        }
        func close() -> AgentPolicy.Consent? { condition.lock(); defer { condition.unlock() }; closed = true; return value }
    }
}
