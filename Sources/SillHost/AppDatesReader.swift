import AppKit
import CoreServices
import Foundation
import StreamProtocol

// The Mac's side of kind 63 (AppDates.swift): when each app of the Apps list was last used and last updated. Nothing here
// runs on a timer, and nothing looks through the apps but a device's ask.

/// When each app was last in front, as Sill for Mac saw it itself. macOS keeps a last-used date for few apps (17 of 120 on
/// the Mac this was written on, 2026-12-23), so the newer of the two counts. Only the newest time of each app, and only on
/// this Mac: a device gets it when it sorts by Last Used.
///
/// Pure, with the reading below; Tests/checks/app-dates.
struct AppUseRecord: Equatable {
    /// UserDefaults of Sill.app: bundle identifier → seconds since 1970.
    static let key = "appsLastUsed"
    /// The newest this many are kept.
    static let limit = 400
    /// Written no more often than this, as an app comes to the front, and as Sill quits. No timer: an app that comes to
    /// the front meanwhile is written with the next one.
    static let saveEvery: Double = 300

    private(set) var dates: [String: Double]
    private var savedAt: Double?
    private var changed = false

    /// What was stored, less anything that is no date and any date still to come (the clock was wrong).
    init(stored: [String: Any]? = nil, now: Double) {
        dates = (stored ?? [:]).compactMapValues { $0 as? Double }.filter { $0.value > 0 && $0.value <= now }
    }

    /// `id` is in front, or was until now.
    mutating func note(_ id: String?, at now: Double) {
        guard let id, !id.isEmpty else { return }
        dates[id] = now.rounded(.down)
        changed = true
        guard dates.count > Self.limit, let oldest = dates.min(by: { $0.value < $1.value })?.key else { return }
        dates[oldest] = nil
    }

    /// What to write now, if anything is due. `quitting`: whatever is not written yet.
    mutating func toSave(at now: Double, quitting: Bool = false) -> [String: Double]? {
        guard changed, quitting || savedAt.map({ now - $0 >= Self.saveEvery || now < $0 }) ?? true else { return nil }
        changed = false
        savedAt = now
        return dates
    }
}

/// Reads the dates off the disk and from Spotlight's index. Any thread.
enum AppDatesReader {
    /// An answer this young goes out again as it is (`fresh`): a list opened twice reads once.
    static let keeps: Double = 2

    static func fresh(readAt: Double?, now: Double) -> Bool {
        readAt.map { now >= $0 && now - $0 < keeps } ?? false
    }

    /// `places`: where each app of the list is. `noted`: AppUseRecord's dates. `front`: the app in front now.
    static func read(_ of: String, places: [String: String], noted: [String: Double], front: String?, now: Double,
                     macOS: (String) -> Date? = lastUsed) -> AppDates {
        var answer = AppDates(of: of, dates: [:])
        if of == AppDates.used {
            for (id, path) in places {
                let own = noted[id], theirs = macOS(path)?.timeIntervalSince1970
                guard let newest = [own, theirs, id == front ? now : nil].compactMap({ $0 }).max() else { continue }
                answer.dates[id] = min(newest, now).rounded(.down)
            }
        } else {
            var system: [String] = []
            for (id, path) in places {
                let app = URL(fileURLWithPath: path).resolvingSymlinksInPath()
                if app.path.hasPrefix("/System/") { system.append(id) }
                if let at = putHere(app) { answer.dates[id] = min(at, now).rounded(.down) }
            }
            answer.system = system.sorted()
        }
        return answer
    }

    /// macOS's own last-used date (Spotlight's index, which Finder shows as Last opened): no permission needed.
    static func lastUsed(_ path: String) -> Date? {
        guard let item = MDItemCreate(nil, path as CFString) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    /// When the app's files were last put on this Mac: the time macOS last changed its Info.plist's own entry on the disk
    /// (its change time), which every install and every update sets and no app can choose. Not the file's modification
    /// date, which is the day its maker built it (1979 for some), and not Spotlight's date added, which reads as today for
    /// apps that never changed. An iPhone app's Info.plist is inside the app it wraps; an app without one goes by its folder.
    static func putHere(_ app: URL) -> Double? {
        for file in ["Contents/Info.plist", "WrappedBundle/Info.plist", ""] {
            var info = stat()
            guard stat(file.isEmpty ? app.path : app.appendingPathComponent(file).path, &info) == 0 else { continue }
            return Double(info.st_ctimespec.tv_sec)
        }
        return nil
    }
}

/// Notes the apps that come to the front and answers the devices' asks: the coordinator's, on the main actor. Reads on a
/// queue of its own.
@MainActor
final class AppDatesHub {
    /// Sill.app's defaults; nil on every other host, which keeps nothing.
    private let defaults: UserDefaults?
    private var record: AppUseRecord
    private var observers: [NSObjectProtocol] = []
    private var last: [String: (answer: AppDates, at: Double)] = [:]
    /// Who waits for the read under way of each date: one answer each, however often it asked.
    private var waiting: [String: [ObjectIdentifier: (AppDates) -> Void]] = [:]
    nonisolated private static let queue = DispatchQueue(label: "me.saffer.sill.app-dates", qos: .userInitiated)

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        record = AppUseRecord(stored: defaults?.dictionary(forKey: AppUseRecord.key), now: Date().timeIntervalSince1970)
    }

    /// Under the AppKit loop (Sill.app; the CLI's dispatchMain never delivers these): macOS says when an app comes to the
    /// front and when it leaves it. One entry in a dictionary each, nothing read. `used`: the app in use while that one is in
    /// front, by its bundle identifier; nil for an agent, which has no place in the Dock (WindowCatalog.used: ShownApp).
    func watch(_ used: @escaping (NSRunningApplication) -> String?) {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let id = app.flatMap(used) else { return }
                Task { @MainActor in self?.used(id) }
            })
        }
    }

    private func used(_ id: String) {
        let now = Date().timeIntervalSince1970
        record.note(id, at: now)
        if let defaults, let dates = record.toSave(at: now) { defaults.set(dates, forKey: AppUseRecord.key) }
    }

    /// Sill quits: what is not written yet.
    func quit() {
        if let defaults, let dates = record.toSave(at: Date().timeIntervalSince1970, quitting: true) { defaults.set(dates, forKey: AppUseRecord.key) }
    }

    /// A device's ask: answered from the last read while it is fresh, with the read under way, or with a new one.
    func asked(_ of: String, by device: ObjectIdentifier, places: [String: String], front: String?, answer: @escaping (AppDates) -> Void) {
        let now = Date().timeIntervalSince1970
        if waiting[of] != nil { waiting[of]?[device] = answer; return }
        if let last = last[of], AppDatesReader.fresh(readAt: last.at, now: now) { answer(last.answer); return }
        waiting[of] = [device: answer]
        let noted = record.dates
        Self.queue.async { [weak self] in
            let read = AppDatesReader.read(of, places: places, noted: noted, front: front, now: now)
            let ms = Int((Date().timeIntervalSince1970 - now) * 1000)
            Task { @MainActor in
                guard let self else { return }
                print("App dates (\(of)): \(read.dates.count) of \(places.count) apps, read in \(ms) ms for a device's Apps list")
                self.last[of] = (read, Date().timeIntervalSince1970)
                for (_, send) in self.waiting.removeValue(forKey: of) ?? [:] { send(read) }
            }
        }
    }
}
