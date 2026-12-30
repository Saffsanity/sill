import Foundation
import Network
import CryptoKit
import StreamProtocol

/// The Mac's side of the Sill Folder (docs/files-sync-plan.md §4), on FileHub's queue (`sill.files`), which carries
/// its files: a device's listing (`syncList`) is answered by the rules (SyncPolicy.macTakes), the Mac's own folder
/// listed (SyncDisk), the round planned (SyncPlanner, from the index of what this Mac and that device last agreed
/// on), the Mac's own steps done (a rename; a removal to the Trash, or a test host's own folder, where the version a
/// device's file replaces goes too), the index saved
/// (`‹index›/‹device›.json`), the device told its steps (`syncPlan`), and the files it lacks offered (FileHub's sync
/// offer). The device's files come back as its sync offer, taken only as the plan asked (`admit`). When a round's
/// transfers end, the device is asked to list again (`syncAsk`), unless the plan was the same as the last; the
/// folder is looked at every SyncPolicy.lookEvery seconds while a device syncs, and a change asks again.
///
/// Logs carry counts, never a name (SyncCopy). Threading: everything on `queue` (FileHub's); never the main actor.
package final class FolderSync {
    /// Where things are: the folder (~/Sill Folder, or a test host's), the index's folder, and where a removed file
    /// goes (nil: the Trash).
    package struct Places: Equatable {
        package var folder: URL
        package var index: URL
        package var removed: URL?

        /// ~/Sill Folder: in the home folder, which macOS's privacy rules do not guard (docs/files-sync-plan.md §2).
        package static var standard: Places {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? home.appendingPathComponent("Library/Application Support", isDirectory: true)
            return Places(folder: home.appendingPathComponent(SyncPolicy.folderName, isDirectory: true),
                          index: support.appendingPathComponent("Sill/Sync", isDirectory: true), removed: nil)
        }

        /// A test host's (SILL_TEST_SYNC_DIR): the index in `<dir>.index`, removed files in `<dir>.removed`.
        static func test(_ dir: URL) -> Places {
            let d = dir.standardizedFileURL
            return Places(folder: d, index: URL(fileURLWithPath: d.path + ".index", isDirectory: true),
                          removed: URL(fileURLWithPath: d.path + ".removed", isDirectory: true))
        }
    }

    /// One round with a device.
    private struct Round {
        /// The device's files the plan asked for.
        var pull: [SyncMove]
        /// Waiting for the device's files: its offer not come yet (`offered` false), or on its way.
        var pulling: Bool
        var offered = false
        /// The Mac's files on their way to it.
        var pushing = false
        /// Those files, in the order they go.
        var sent: [SyncMove] = []
        let started: Double
        /// The plan did something and was not the same as the last ones: ask for the next round at its end.
        let again: Bool
    }

    private struct Device {
        var round: Round?
        /// A listing came while a round ran, or the folder changed: ask at the round's end.
        var askAfter = false
        /// The last plans' signatures (SyncPolicy.stuck).
        var recent: [Int] = []
        /// The Mac's files it could not take, and the transfer that ended so: which file it was, its next listing says.
        var unfit = SyncUnfit()
        var stopped: (reason: String, sent: [SyncMove])?
        /// Its first round on this connection was logged.
        var logged = false
        /// The round's files to it waited for a person's transfer to it: ask once that one ends (`personDone`).
        var afterPerson = false
        /// It waited while the folder was read: its next listing is planned, whatever came or does not read since.
        var readFor = false
        /// When its last listing was taken (`listWait`), and the refusal the log last said of it, with when.
        var listedAt: Double?
        var refusal: (why: FileReason, at: Double)?
    }

    let queue: DispatchQueue
    private(set) var places: Places
    private(set) var disk: SyncDisk
    private var devices: [ObjectIdentifier: Device] = [:]
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var lastSignature: Int?
    private var timer: DispatchSourceTimer?
    private let testLog: Bool
    /// The folder's new files being read, a slice at a time, for the devices that wait for it (`readFirst`).
    private var reading: (ahead: SyncDisk.Ahead, depth: Int, waiting: Set<ObjectIdentifier>)?
    /// How long a slice reads, in seconds (one file at least). TEST ONLY: the file-hub check's own.
    var slice = 1.0
    /// A kind 49 to a device.
    var send: (FileTransfer, NWConnection) -> Void = { _, _ in }
    /// The Mac's files to a device (FileHub's sync offer); false when none was offered (a transfer of that
    /// device's runs, the files changed meanwhile).
    var push: ([SyncMove], NWConnection) -> Bool = { _, _ in false }
    /// Whether a person's transfer to a device runs (FileHub's): the folder's files to it wait their turn.
    var personSending: (ObjectIdentifier) -> Bool = { _ in false }

    init(queue: DispatchQueue, places: Places, testLog: Bool) {
        self.queue = queue
        self.places = places
        self.testLog = testLog
        disk = SyncDisk(folder: places.folder)
    }

    /// A new folder (a test host's, or none): every round forgotten.
    func configure(_ new: Places) {
        guard new != places else { return }
        places = new
        disk = SyncDisk(folder: new.folder)
        devices = [:]
        reading = nil
        lastSignature = nil
    }

    // MARK: A device's listing

    /// How long until a listing of device `id`'s may be taken (SyncPolicy.listWait): 0, now.
    func listWait(_ id: ObjectIdentifier, now: Double) -> Double { SyncPolicy.listWait(last: devices[id]?.listedAt, now: now) }

    /// The device's `syncList`: refused (a `syncPlan` with its reason) or planned, done on this side, and answered.
    func listed(_ t: FileTransfer, from c: NWConnection, peer: FileHub.Peer?, on: Bool, locked: Bool, now: Double) {
        let id = ObjectIdentifier(c)
        guard let peer else { return }
        var dev = devices[id] ?? Device()
        dev.listedAt = now
        devices[id] = dev
        if let why = SyncPolicy.macTakes(on: on, helloSync: peer.takesSync ? SyncPolicy.generation : nil,
                                         paired: peer.paired && peer.key != nil, locked: locked, roundRunning: dev.round != nil) {
            if why == .busy { dev.askAfter = true }
            // Only to a device that said it takes the sync's messages: any other is sent nothing.
            if peer.takesSync { send(.syncRefused(why), c) }
            if why != .busy, dev.refusal.map({ $0.why != why || now - $0.at >= SyncPolicy.refusalLineSpacing }) ?? true {
                dev.refusal = (why, now)
                print(SyncCopy.refusedLine(device: peer.name, why))
            }
            devices[id] = dev
            if testLog { print("Test sync: refused the listing of \(peer.name): \(why.rawValue)") }
            return
        }
        guard let entries = t.entries, let key = peer.key else { send(.syncRefused(.damaged), c); return }
        do { try disk.prepare() } catch {
            print("Sync: could not make the Sill Folder (\(error.localizedDescription)).")
            send(.syncRefused(.cantSave), c)
            return
        }
        // Folders inside it only with a device whose hello said it takes them and whose listing went that deep
        // (docs/files-sync-plan.md §11): any other round is the top level alone, as before them.
        let depth = SyncPolicy.roundDepth(hello: peer.takesFolders ? SyncPolicy.folders : SyncPolicy.generation, listed: t.depth)
        let waited = dev.readFor
        dev.readFor = false
        if let s = dev.stopped {
            dev.stopped = nil
            if dev.unfit.stopped(s.reason, sent: s.sent, device: entries, now: now) {
                print("Sync: \(SafeText.label(peer.name)) couldn’t take a file (\(FilesCopy.logReason(s.reason))): it waits, the others go.")
            }
        }
        // Kept at once: a listing that ends below without a plan (the folder not read now, more items than a listing holds) has
        // used its wait up all the same. Left as it was, every later listing passed the reading ahead over.
        devices[id] = dev
        guard waited || readFirst(id, depth: depth) else {
            connections[id] = c
            devices[id] = dev
            send(.syncRefused(.busy), c)
            return
        }
        let mine = disk.list(depth: depth)
        // The folder itself cannot be read now: what it holds is not known, so nothing is planned from it.
        guard !mine.unknown else {
            send(.syncRefused(.cantRead), c)
            print("Sync: the Sill Folder was not synced with \(SafeText.label(peer.name)): it can’t be read now.")
            return
        }
        // More items than a listing holds: which are listed would shift, so an item missing from it is not one deleted.
        // A file that is too big, and a file or folder that cannot be read now, is held back by name instead (the plan
        // leaves it alone).
        guard mine.complete else {
            send(.syncRefused(.tooMany), c)
            print("Sync: the Sill Folder was not synced with \(SafeText.label(peer.name)): it holds more than 1,000 items or "
                  + "\(SyncPolicy.maxFolders) folders.")
            return
        }
        if mine.unreadable > 0 {
            print("Sync: " + (mine.unreadable == 1 ? "1 item" : "\(mine.unreadable) items") + " in the Sill Folder can’t be read now, left out until "
                  + (mine.unreadable == 1 ? "it can." : "they can."))
        }
        var index = loadIndex(key)
        index.adopt(mac: disk.token(), device: t.folder.flatMap { SyncNames.validToken($0) ? $0 : nil })
        let plan = SyncPlanner.plan(base: index.base, mac: mine.entries, device: entries, device: peer.name,
                                    macHeld: mine.held, deviceHeld: t.held ?? [], depth: depth).sending { dev.unfit.sends($0, now: now) }
        // The Mac's own steps first, in order (folders made, renames, removals): each only if its item is still what the
        // plan saw.
        var done: [SyncStep] = []
        for s in plan.mac where disk.apply(s, away: removeAway) { done.append(s) }
        index.base = plan.base
        saveIndex(index, key)
        // A name that is a file on one side and a folder on the other is left out on both: counted with the Mac's. What the
        // Mac did itself goes with it: the device's own changes, there (SyncNotices.macSteps).
        send(.syncPlan(steps: plan.device, skipped: mine.skipped + plan.clashes + plan.waiting, unreadable: mine.unreadable, did: done), c)
        connections[id] = c
        let signature = SyncPolicy.signature(plan)
        let stuck = !plan.isEmpty && SyncPolicy.stuck(signature, recent: dev.recent)
        dev.recent = Array((dev.recent + [signature]).suffix(SyncPolicy.sameRounds))
        var round = Round(pull: plan.pull, pulling: !plan.pull.isEmpty, started: now, again: !plan.isEmpty && !stuck)
        if !plan.push.isEmpty {
            round.pushing = push(plan.push, c)
            round.sent = plan.push
            // A person's files to it go first: this round's wait, and the next round is asked for when they are done.
            if !round.pushing, personSending(id) { dev.afterPerson = true }
        }
        if !plan.isEmpty || !dev.logged { print(SyncCopy.roundLine(device: peer.name, plan: plan)) }
        dev.logged = true
        if testLog {
            print("Test sync: round with \(peer.name) (depth \(depth)): mac \(mine.entries.count) items, \(mine.folders) folders (\(mine.skipped) left out), device \(entries.count) "
                  + "(\(plan.skippedDevice) left out), \(plan.held) held back; \(plan.mac.count) Mac steps (\(done.count) done), \(plan.device.count) device steps, "
                  + "\(plan.push.count) to it (\(round.pushing ? "offered" : "none offered")), \(plan.pull.count) from it, \(plan.conflicts) both kept, "
                  + "\(plan.clashes) file-and-folder names, \(plan.later) later"
                  + "\(stuck ? ", the same plan again: no next round asked" : "")")
        }
        if round.pulling || round.pushing { dev.round = round } else {
            dev.round = nil
            if !dev.afterPerson, round.again || dev.askAfter { dev.askAfter = false; send(.syncAsk, c) }
        }
        devices[id] = dev
        lastSignature = disk.signature()
        startTimer()
    }

    /// Whether the folder's files are read, so that a listing of it is quick. The queue is every file transfer's: a person's,
    /// and the lock's stop of it, waited until 2026-12-25 for all of tens of gigabytes put into the folder at once, and a
    /// transfer without progress for 30 s ends. So they are read a slice at a time with the queue's other work between, and
    /// the device, told `busy` meanwhile (its line says Syncing), is asked to list again once they are.
    private func readFirst(_ id: ObjectIdentifier, depth: Int) -> Bool {
        if var r = reading {
            r.waiting.insert(id)
            r.depth = max(r.depth, depth)
            reading = r
            return false
        }
        var ahead = SyncDisk.Ahead()
        if disk.readAhead(&ahead, depth: depth, seconds: slice) { return true }
        reading = (ahead, depth, [id])
        print("Sync: reading the Sill Folder’s new files first.")
        queue.async { [weak self] in self?.readOn() }
        return false
    }

    /// The next slice, or the end: each device that waits is asked to list again.
    private func readOn() {
        guard var r = reading else { return }
        reading = nil
        r.waiting = r.waiting.filter { devices[$0] != nil }
        guard !r.waiting.isEmpty else { return }        // nobody waits any more: what is read stays read
        guard disk.readAhead(&r.ahead, depth: r.depth, seconds: slice) else {
            reading = r
            queue.async { [weak self] in self?.readOn() }
            return
        }
        for id in r.waiting {
            devices[id]?.readFor = true
            if let c = connections[id] { send(.syncAsk, c) }
        }
    }

    /// The device's sync offer: each file one the round asked for (SyncPolicy.admits), with its move; nil refuses it.
    func admit(_ o: FilePolicy.Offer, from id: ObjectIdentifier) -> [UInt32: SyncMove]? {
        guard var dev = devices[id], var r = dev.round, r.pulling, !r.offered, let moves = SyncPolicy.admits(o, pull: r.pull) else { return nil }
        r.offered = true
        dev.round = r
        devices[id] = dev
        return moves
    }

    /// A sync transfer of `id`'s ended, either way: completed (`reason` nil) or stopped. At the round's end the device
    /// is asked to list again, unless it stopped for the lock, the switch, the pairing or the connection.
    func ended(_ id: ObjectIdentifier, toDevice: Bool, reason: String?) {
        guard var dev = devices[id], var r = dev.round else { return }
        if toDevice { r.pushing = false } else { r.pulling = false }
        if toDevice, let reason { dev.stopped = (reason, r.sent) }
        if r.pushing || r.pulling { dev.round = r; devices[id] = dev; return }
        dev.round = nil
        let quiet = reason.map { [FileReason.locked, .off, .lost, .notPaired].map(\.rawValue).contains($0) } ?? false
        if !quiet, r.again || dev.askAfter, let c = connections[id] {
            dev.askAfter = false
            send(.syncAsk, c)
        }
        devices[id] = dev
    }

    /// A person's transfer to device `id` ended: a round whose files waited for it is asked for now (or at the end of
    /// the one running).
    func personDone(_ id: ObjectIdentifier) {
        guard var dev = devices[id], dev.afterPerson else { return }
        dev.afterPerson = false
        if dev.round == nil, let c = connections[id] { send(.syncAsk, c) } else { dev.askAfter = true }
        devices[id] = dev
    }

    /// A device left, or is no longer paired.
    func forget(_ id: ObjectIdentifier) {
        devices[id] = nil
        connections[id] = nil
        if devices.isEmpty { stopTimer() }
    }

    /// The switch went off: every round forgotten.
    func stopAll() {
        devices = [:]
        connections = [:]
        reading = nil
        stopTimer()
    }

    // MARK: The folder looked at

    private func startTimer() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + SyncPolicy.lookEvery, repeating: SyncPolicy.lookEvery, leeway: .seconds(1))
        t.setEventHandler { [weak self] in self?.look() }
        timer = t
        t.resume()
    }

    private func stopTimer() { timer?.cancel(); timer = nil }

    /// Every SyncPolicy.lookEvery seconds while a device syncs: a pull that never came ends its round; a change in
    /// the folder asks each device for a round (at once, or at the end of the one running).
    private func look() {
        let now = ProcessInfo.processInfo.systemUptime
        for (id, dev) in devices {
            if let r = dev.round, r.pulling, !r.offered, now - r.started >= SyncPolicy.pullWait { ended(id, toDevice: false, reason: nil) }
        }
        let signature = disk.signature()
        guard signature != lastSignature else { return }
        lastSignature = signature
        for (id, var dev) in devices {
            if dev.round != nil { dev.askAfter = true; devices[id] = dev }
            else if let c = connections[id] { send(.syncAsk, c) }
        }
    }

    // MARK: The index and the Trash

    private func indexURL(_ key: String) -> URL { places.index.appendingPathComponent("\(key).json", isDirectory: false) }

    private func loadIndex(_ key: String) -> SyncIndex {
        guard let data = try? Data(contentsOf: indexURL(key)), let index = Wire.decode(SyncIndex.self, from: data) else { return SyncIndex() }
        return index
    }

    private func saveIndex(_ index: SyncIndex, _ key: String) {
        do {
            try FileManager.default.createDirectory(at: places.index, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try Wire.encode(index).write(to: indexURL(key), options: [.atomic])
        } catch {
            print("Sync: could not save what this Mac and a device agreed on (\(error.localizedDescription)).")
        }
    }

    /// A removed file, or the version a device's replaces: to the Trash, or a test host's own folder (never the Trash of
    /// this Mac's person).
    var removeAway: (URL) throws -> Void {
        let removed = places.removed
        return { url in
            if let removed { try SyncDisk.moveAway(url, into: removed) }
            else { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
        }
    }

    /// The index's file name for a device: its key's fingerprint, as hexadecimal (never its name).
    static func key(fingerprint: Data?) -> String? {
        guard let fp = fingerprint, !fp.isEmpty else { return nil }
        return Data(SHA256.hash(data: fp)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}
