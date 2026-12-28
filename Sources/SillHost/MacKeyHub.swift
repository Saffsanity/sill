import Foundation
import StreamProtocol

/// What the keys the Mac does itself need of the Mac but its windows and apps (kind 67; MacKeyPolicy). SystemMacKeys does
/// it, in Sill.app and on the command line's real host; RecordedMacKeys only says what it was asked, on every test host, so
/// no test changes this Mac's sound, disks, clipboard or sleep, or runs one of the person's shortcuts.
///
/// Each may take as long as macOS, a disk or a person does, and holds the main thread for none of it (MacKeyAway).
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
    func stayAwake(_ on: Bool) async -> Bool
    func eject() async -> Result<(gone: [String], busy: [String]), No>
    /// The person picks; the color's code is on the Mac's clipboard then.
    func pickColor() async -> Result<String, No>
    func canSleep() async -> Bool
    func sleep()
    /// Whether this macOS has the call that switches between light and dark, and the switch: nil once the Mac looks so.
    var switchesAppearance: Bool { get }
    func switchAppearance() async -> No?
    /// Opened; the process that shows it, when it is known.
    func open(_ place: MacPlace) async -> Result<Int32?, No>
    /// How Documents, Desktop and Downloads went last (MacFolders).
    var folders: MacFolderMemory { get }
    /// Sill quits.
    func quit()
}

struct MacMics: Equatable, Sendable {
    var muted: Bool
    var unmutable: [String] = []
}

/// The keys of the devices' key rows that this Mac does itself (kind 67): takes each ask, judges it (MacKeyPolicy.refusal,
/// when it comes and again when its turn does), has it done and answers that device. Main actor, the coordinator's. What
/// moves a window or an app is the coordinator's own (`moveWindow`, `switchApp`, `pressHotKey`, `openPanel`, `opened`).
///
/// A press is a line in the log when it is taken and one when it ends, so that whatever stands still names its key. One that
/// the Mac has not done within the key's time (MacKeyPolicy.within) is answered as that; it goes on, is not begun a second time
/// meanwhile, and its end is the log's (MacKeyErrands).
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
    /// Stage Manager, Quick Note.
    var pressHotKey: (MacKey) -> No? = { _ in No(.unknown) }
    /// MacPanel's keys, for the device of this name: done once the Mac shows it, with what there is to say of where.
    var openPanel: (MacKey, String) async -> Result<String?, No> = { _, _ in .failure(No(.unknown)) }
    var opened: (Int32?, String) async -> Void = { _, _ in }
    /// Stay Awake turned on from a device (its name) or off (nil), for the Mac's menu.
    var onStayAwake: (String?) -> Void = { _ in }
    /// A folder is being opened, or none is: until then no other is begun (Settings › Permissions' buttons).
    var onFolderOut: (Bool) -> Void = { _ in }
    private var folderOut = false
    var say: (String) -> Void = { print($0) }

    /// How long until a device hears that its shortcut runs, and from the answer to Sleep until the Mac sleeps. Checks say less.
    var shortcutAnswersAfter = MacKeyPolicy.Shortcuts.answersAfter
    var sleepsAfter = 1.0
    /// How long each key may take until its device hears that the Mac has not done it yet.
    var within: (MacKey) -> Double = MacKeyPolicy.within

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
    private let errands = MacKeyErrands()
    var switchesAppearance: Bool { doer.switchesAppearance }
    /// What the Mac still owes an end, by name.
    var out: Set<String> { errands.out }
    private var quitting = false
    /// The quick keys, one after the other in the order they came.
    private var turn: Task<Void, Never>?

    init(doer: MacKeyDoing) {
        self.doer = doer
        errands.changed = { [weak self] in
            guard let self, self.folderOut != self.errands.out.contains(MacOpening.folderErrand) else { return }
            self.folderOut.toggle()
            self.onFolderOut(self.folderOut)
        }
    }

    var folders: MacFolderMemory { doer.folders }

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
        case .shortcut, .pickColor, .ejectDisks, .open, .forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri:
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
        guard awakeBy != nil else { return }
        let off = { [weak self] (went: Bool) in
            guard let self, went, self.awakeBy != nil else { return }
            self.awake(nil)
            self.say("Stay Awake turned off at this Mac.")
            self.changed(.stayAwake, false, except: nil)
        }
        Task {
            if case .back(let went) = await errands.run(MacKey.stayAwake.rawValue, within: within(.stayAwake), { await self.doer.stayAwake(false) },
                                                        late: { went, _ in off(went) }) { off(went) }
        }
    }

    /// Settings › Permissions' Allow… and Try Again: one of the three folders opened as the Open key opens it, for macOS to ask
    /// while the person is at the Mac. Its lines in the log are the key's.
    func openHere(_ folder: MacFolders.Folder) async {
        guard !quitting else { return }
        let me = "this Mac's Settings", ask = MacKeyAsk(key: MacKey.open.rawValue, n: 0)
        say(MacKeyPolicy.taken(.open, device: me))
        let end = await inTime(.open, MacOpening.folderErrand, for: me) { await self.doer.open(folder.place) }
        guard !quitting else { return }
        var answer = MacKeyAnswer(key: ask.key, done: true)
        if case .failure(let why) = end { answer = no(ask, why) }
        say(MacKeyPolicy.line(ask, answer, device: me))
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
        if ask.look != true { say(MacKeyPolicy.taken(key, device: name)) }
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

    /// `work`, for as long as the key may take. `after`: what is still to do for one that was done later than that.
    private func inTime<T>(_ key: MacKey, _ name: String? = nil, for device: String, _ work: @escaping @MainActor () async -> Result<T, No>,
                           after: @escaping @MainActor (T) -> Void = { _ in }) async -> Result<T, No> {
        let end = await errands.run(name ?? key.rawValue, within: within(key), work) { [weak self] got, seconds in
            guard let self, !self.quitting else { return }
            var why: Why?
            switch got {
            case .success(let done): after(done)
            case .failure(let no): why = no.why
            }
            self.say(MacKeyPolicy.late(key, why, after: seconds, device: device))
        }
        switch end {
        case .back(let got): return got
        case .waiting: return .failure(No(.waiting))
        case .out: return .failure(No(.busy))
        }
    }

    private func inTime(_ key: MacKey, _ name: String? = nil, for device: String, _ work: @escaping @MainActor () async -> No?) async -> No? {
        let end: Result<Void, No> = await inTime(key, name, for: device, { await work().map { .failure($0) } ?? .success(()) })
        if case .failure(let why) = end { return why } else { return nil }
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
                // Done later than its time: its device hears how the key stands then, as the others do.
                let end: Result<Void, No> = await inTime(key, for: name, { await self.doer.stayAwake(on) ? .success(()) : .failure(No(.failed)) },
                                                         after: { self.awake(on ? name : nil); self.changed(key, on, except: nil) })
                switch end {
                case .success: awake(on ? name : nil); changed(key, on, except: id)
                case .failure(let why): failed = why
                }
            }
            a.on = awakeBy != nil
        case .switchApp: failed = await inTime(key, for: name) { await self.switchApp(name) }
        // One name for the four: two at once would move one window to two places.
        case .leftHalf, .rightHalf, .fill, .nextDisplay: failed = await inTime(key, "move a window", for: name) { await self.moveWindow(key) }
        case .stageManager, .quickNote: failed = pressHotKey(key)
        case .darkMode: failed = await inTime(key, for: name) { await self.doer.switchAppearance() }
        // One name for the five: a second one while the first is looked for would take the first one's window for its own.
        case .forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri:
            switch await inTime(key, "open something of macOS's", for: name, { await self.openPanel(key, name) }) {
            case .success(let words): a.say = words
            case .failure(let why): failed = why
            }
        case .open:
            guard let place = MacPlace.read(ask.with) else { failed = No(.notThat); break }
            switch await inTime(key, MacOpening.errand(place), for: name, { await self.doer.open(place) }) {
            case .success(let pid): await opened(pid, name)
            case .failure(let why): failed = why
            }
        case .ejectDisks:
            switch await inTime(key, for: name, { await self.doer.eject() }) {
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
        case .sleep: failed = await inTime(key, for: name) { await self.doer.canSleep() ? nil : No(.failed) }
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
        say(MacKeyPolicy.taken(.shortcut, device: name))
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
