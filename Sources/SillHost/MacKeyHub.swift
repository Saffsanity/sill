import Foundation
import StreamProtocol

/// What the keys the Mac does itself need of the Mac but its windows and apps (kind 67; MacKeyPolicy). SystemMacKeys does
/// it, in Sill.app and on the command line's real host; RecordedMacKeys only says what it was asked, on every test host, so
/// no test changes this Mac's sound, disks, clipboard or sleep, or runs one of the person's shortcuts.
@MainActor
protocol MacKeyDoing: AnyObject {
    typealias No = MacKeyPolicy.No
    func shortcuts() async -> Result<[MacKeyAnswer.Item], No>
    /// Runs it to its end.
    func run(shortcut id: String) async -> No?
    /// The name of what plays now.
    func output() async -> Result<String, No>
    /// The next one chosen; its name.
    func nextOutput() async -> Result<String, No>
    /// Whether the Mac's microphones are muted, and the names of those that cannot be.
    func microphones() async -> Result<MacMics, No>
    func mute(_ on: Bool) async -> Result<MacMics, No>
    func stayAwake(_ on: Bool) -> Bool
    func eject() async -> Result<(gone: [String], busy: [String]), No>
    /// The person picks; the color's code is on the Mac's clipboard then.
    func pickColor() async -> Result<String, No>
    var canSleep: Bool { get }
    func sleep()
    /// Opened; the process that shows it, when it is known.
    func open(_ place: MacPlace) async -> Result<Int32?, No>
    /// Sill quits.
    func quit()
}

struct MacMics: Equatable, Sendable {
    var muted: Bool
    var unmutable: [String] = []
}

/// The keys of the devices' key rows that this Mac does itself (kind 67): takes each ask, judges it (MacKeyPolicy.refusal,
/// when it comes and again when its turn does), has it done and answers that device. Main actor, the coordinator's. What
/// moves a window or an app is the coordinator's own (`moveWindow`, `switchApp`, `pressHotKey`, `opened`).
@MainActor
final class MacKeyHub {
    typealias Why = MacKeyAnswer.Why
    typealias No = MacKeyPolicy.No

    /// This Mac and a device, as an ask is judged by them. Nil from `standing` for a device that left.
    struct Standing {
        var offered: [String]?
        var paired: Bool
        var locked: Bool
        var shortcuts: Bool
        var dark = false
        var silenced = false
    }

    private let doer: MacKeyDoing
    var standing: (ObjectIdentifier) -> Standing? = { _ in nil }
    var send: (MacKeyAnswer, ObjectIdentifier) -> Void = { _, _ in }
    var moveWindow: (MacKey) async -> No? = { _ in No(.unknown) }
    /// These two with the device's name, for the log's line of what streams then.
    var switchApp: (String) async -> No? = { _ in No(.unknown) }
    /// Stage Manager, Quick Note, Notification Center, Control Center.
    var pressHotKey: (MacKey) -> No? = { _ in No(.unknown) }
    var opened: (Int32?, String) async -> Void = { _, _ in }
    /// Stay Awake turned on from a device (its name) or off (nil), for the Mac's menu.
    var onStayAwake: (String?) -> Void = { _ in }
    var say: (String) -> Void = { print($0) }

    /// How long until a device hears that its shortcut runs, and from the answer to Sleep until the Mac sleeps. Checks say less.
    var shortcutAnswersAfter = MacKeyPolicy.Shortcuts.answersAfter
    var sleepsAfter = 1.0

    private(set) var awakeBy: String?
    private var recent: [ObjectIdentifier: [Double]] = [:]
    private var refused = 0
    private var refusedSaidAt = -Double.infinity
    /// Who hears of a toggle's change: whoever asked about it or pressed it on this connection.
    private var watching: [MacKey: Set<ObjectIdentifier>] = [:]
    private var runs: Set<String> = []
    /// The list being read now: whoever asks meanwhile waits for the same one.
    private var listing: Task<Result<[MacKeyAnswer.Item], No>, Never>?
    private var picking = false
    private var ejecting = false
    private var quitting = false
    /// The quick keys, one after the other in the order they came.
    private var turn: Task<Void, Never>?

    init(doer: MacKeyDoing) { self.doer = doer }

    // MARK: Asks

    func asked(_ ask: MacKeyAsk, by id: ObjectIdentifier, name: String, at now: Double) {
        guard !quitting, let s = standing(id) else { return }
        let last = (recent[id] ?? []).filter { now >= $0 && now - $0 < 1 }
        if let why = refusal(ask, s, recent: last.count) {
            if last.count >= MacKeyPolicy.perSecond { overflow(at: now) }
            else {
                recent[id] = last + [now]
                say(MacKeyPolicy.line(ask, MacKeyAnswer(key: ask.key, why: why), device: name))
            }
            send(no(ask, No(why)), id)
            return
        }
        recent[id] = last + [now]
        guard let key = MacKey(rawValue: ask.key) else { return }
        if key.isToggle { watching[key, default: []].insert(id) }
        switch key {
        // Slow ones, each by itself: nothing else waits for them.
        case .shortcut where ask.look != true: run(ask, by: id, name: name)
        case .shortcut, .pickColor, .ejectDisks, .open:
            Task { await self.answer(ask, key, by: id, name: name) }
        default:
            let before = turn
            turn = Task {
                await before?.value
                await self.answer(ask, key, by: id, name: name)
            }
        }
    }

    /// An ask that came while this Mac was locked, which the lock refused (LockPolicy): said to the device.
    func refusedWhileLocked(_ ask: MacKeyAsk, by id: ObjectIdentifier) { send(no(ask, No(.locked)), id) }

    /// The device left.
    func left(_ id: ObjectIdentifier) {
        recent[id] = nil
        for key in watching.keys { watching[key]?.remove(id) }
    }

    /// Stay Awake turned off at the Mac, in Sill's menu.
    func endStayAwake() {
        guard awakeBy != nil, doer.stayAwake(false) else { return }
        awake(nil)
        say("Stay Awake turned off at this Mac.")
        changed(.stayAwake, false, except: nil)
    }

    func quit() {
        quitting = true
        doer.quit()
    }

    // MARK: Answers

    private func refusal(_ ask: MacKeyAsk, _ s: Standing, recent: Int = 0) -> Why? {
        MacKeyPolicy.refusal(ask, offered: s.offered, paired: s.paired, locked: s.locked, shortcuts: s.shortcuts, recent: recent,
                             dark: s.dark, silenced: s.silenced)
    }

    private func no(_ ask: MacKeyAsk, _ no: No) -> MacKeyAnswer {
        MacKeyAnswer(key: ask.key, n: ask.n, done: ask.look == true ? nil : false, why: no.why,
                     say: no.say ?? MacKeyPolicy.words(no.why, MacKey(rawValue: ask.key)))
    }

    private func answer(_ ask: MacKeyAsk, _ key: MacKey, by id: ObjectIdentifier, name: String) async {
        // Its turn came later than the ask: judged again, as it stands now.
        guard !quitting, let s = standing(id) else { return }
        if let why = refusal(ask, s) { finish(ask, no(ask, No(why)), by: id, name: name); return }
        let answer = ask.look == true ? await looked(ask, key) : await pressed(ask, key, by: id, name: name)
        finish(ask, answer, by: id, name: name)
        if key == .sleep, answer.done == true { await fallAsleep(id, name: name) }
    }

    /// Sends the answer, or that the Mac is locked if it locked meanwhile: nothing of it goes to a device then.
    private func finish(_ ask: MacKeyAsk, _ answer: MacKeyAnswer, by id: ObjectIdentifier, name: String) {
        say(MacKeyPolicy.line(ask, answer, device: name))
        guard let s = standing(id), s.paired else { return }
        send(s.locked ? no(ask, No(.locked)) : answer, id)
    }

    private func overflow(at now: Double) {
        refused += 1
        guard now - refusedSaidAt >= 10 else { return }
        refusedSaidAt = now
        say(MacKeyPolicy.dropped(refused))
        refused = 0
    }

    private func looked(_ ask: MacKeyAsk, _ key: MacKey) async -> MacKeyAnswer {
        var a = MacKeyAnswer(key: ask.key, n: ask.n)
        switch key {
        case .shortcut:
            let reading = listing ?? Task { await self.doer.shortcuts() }
            listing = reading
            let list = await reading.value
            if listing == reading { listing = nil }
            switch list {
            case .success(let items):
                let clean = MacKeyAnswer.clean(items)
                a.items = clean.items
                a.more = clean.more ? true : nil
            case .failure(let why): return no(ask, why)
            }
        case .soundOutput:
            switch await doer.output() {
            case .success(let playing): a.say = playing
            case .failure(let why): return no(ask, why)
            }
        case .muteMic:
            switch await doer.microphones() {
            case .success(let mics): a.on = mics.muted; a.say = mics.muted ? MacKeyPolicy.stillHears(mics.unmutable) : nil
            case .failure(let why): return no(ask, why)
            }
        case .stayAwake: a.on = awakeBy != nil
        default: break          // nothing to say of the others: they are offered, and that is all
        }
        return a
    }

    private func pressed(_ ask: MacKeyAsk, _ key: MacKey, by id: ObjectIdentifier, name: String) async -> MacKeyAnswer {
        var a = MacKeyAnswer(key: ask.key, n: ask.n, done: true)
        var failed: No?
        switch key {
        case .shortcut: return no(ask, No(.unknown))        // `run`'s
        case .soundOutput:
            switch await doer.nextOutput() {
            case .success(let playing): a.say = playing
            case .failure(let why): failed = why
            }
        case .muteMic:
            switch await doer.microphones() {
            case .failure(let why): failed = why
            case .success(let now):
                switch await doer.mute(MacKeyPolicy.turned(ask, from: now.muted)) {
                case .success(let mics):
                    a.on = mics.muted
                    a.say = mics.muted ? MacKeyPolicy.stillHears(mics.unmutable) : nil
                    if mics.muted != now.muted { changed(key, mics.muted, except: id) }
                case .failure(let why): failed = why
                }
            }
        case .stayAwake:
            let on = MacKeyPolicy.turned(ask, from: awakeBy != nil)
            if on != (awakeBy != nil) {
                if doer.stayAwake(on) { awake(on ? name : nil); changed(key, on, except: id) } else { failed = No(.failed) }
            }
            a.on = awakeBy != nil
        case .switchApp: failed = await switchApp(name)
        case .leftHalf, .rightHalf, .fill, .nextDisplay: failed = await moveWindow(key)
        case .stageManager, .quickNote, .notificationCenter, .controlCenter: failed = pressHotKey(key)
        case .open:
            guard let place = MacPlace.read(ask.with) else { failed = No(.notThat); break }
            switch await doer.open(place) {
            case .success(let pid): await opened(pid, name)
            case .failure(let why): failed = why
            }
        case .ejectDisks:
            guard !ejecting else { failed = No(.busy); break }
            ejecting = true
            defer { ejecting = false }
            switch await doer.eject() {
            case .success(let e):
                a.say = MacKeyPolicy.ejected(e.gone, busy: e.busy)
                if e.gone.isEmpty, e.busy.isEmpty { failed = No(.nothing) } else if !e.busy.isEmpty { failed = No(.failed, a.say) }
            case .failure(let why): failed = why
            }
        case .pickColor:
            guard !picking else { failed = No(.busy); break }
            picking = true
            defer { picking = false }
            switch await doer.pickColor() {
            case .success(let code): a.say = code
            case .failure(let why): failed = why
            }
        case .sleep: if !doer.canSleep { failed = No(.failed) }
        }
        return failed.map { no(ask, $0) } ?? a
    }

    /// A shortcut: the device hears of its end, or after `shortcutAnswersAfter` seconds that it runs; what becomes of it
    /// after that is a line in the log.
    private func run(_ ask: MacKeyAsk, by id: ObjectIdentifier, name: String) {
        guard let shortcut = MacKeyPolicy.Shortcuts.identifier(ask.with) else { finish(ask, no(ask, No(.notThat)), by: id, name: name); return }
        guard !runs.contains(shortcut), runs.count < MacKeyPolicy.Shortcuts.atOnce else {
            let say = runs.contains(shortcut) ? nil : "Your Mac is already running \(MacKeyPolicy.Shortcuts.atOnce) of your shortcuts."
            finish(ask, no(ask, No(.busy, say)), by: id, name: name)
            return
        }
        runs.insert(shortcut)
        var answered = false
        Task {
            try? await Task.sleep(for: .seconds(self.shortcutAnswersAfter))
            guard !answered else { return }
            answered = true
            self.finish(ask, MacKeyAnswer(key: ask.key, n: ask.n, done: true), by: id, name: name)
        }
        Task {
            let failed = await self.doer.run(shortcut: shortcut)
            self.runs.remove(shortcut)
            if !answered {
                answered = true
                self.finish(ask, failed.map { self.no(ask, $0) } ?? MacKeyAnswer(key: ask.key, n: ask.n, done: true), by: id, name: name)
            } else if failed != nil {
                self.say("Key from \(name): the shortcut stopped before it was done.")
            }
        }
    }

    /// The Mac sleeps a second after its answer went, so the device hears it; not if it locked or the device was removed
    /// meanwhile.
    private func fallAsleep(_ id: ObjectIdentifier, name: String) async {
        try? await Task.sleep(for: .seconds(sleepsAfter))
        guard !quitting, let s = standing(id), s.paired, !s.locked else { return }
        doer.sleep()
    }

    private func awake(_ by: String?) {
        awakeBy = by
        onStayAwake(by)
    }

    private func changed(_ key: MacKey, _ on: Bool, except id: ObjectIdentifier?) {
        for other in watching[key] ?? [] where other != id {
            guard let s = standing(other), s.paired, !s.locked else { continue }
            send(MacKeyAnswer(key: key.rawValue, on: on), other)
        }
    }
}
