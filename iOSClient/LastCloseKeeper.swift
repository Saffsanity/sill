import MetricKit
import Network
import os
import StreamProtocol
import UIKit

/// Keeps `LastClose`'s few words about this run of Sill, reads the last run's at launch, and takes iOS's own report of a
/// crash (MetricKit hands it over soon after the next launch; the Simulator has none). Everything stays on this device, in
/// UserDefaults, written only when one of its facts changes: nothing runs at rest. One for the app, whatever windows it has.
/// Main thread, but where said.
final class LastCloseKeeper: NSObject, MXMetricManagerSubscriber {
    static let shared = LastCloseKeeper()

    private static let runKey = "Sill.thisRun", keptKey = "Sill.lastClose", exitsKey = "Sill.iOSExits"
    private var run: LastClose.Run?
    /// The run before this one, for a report of iOS's that is about it.
    private var last: LastClose.Run?
    private var kept: LastClose.Record?
    private var exits: String?

    /// From SillApp's init, once: the last run is read before this one writes over it.
    func start() {
        guard run == nil else { return }
        let store = UserDefaults.standard
        last = Self.read(Self.runKey)
        kept = LastClose.kept(last, before: Self.read(Self.keptKey))
        Self.write(kept, Self.keptKey)
        exits = store.string(forKey: Self.exitsKey)
        run = LastClose.Run(app: VersionLabel.shown?.text ?? "Sill", system: Self.system, pid: ProcessInfo.processInfo.processIdentifier, now: now)
        keep()
        #if DEBUG
        print("last close: \(kept.map { LastClose.story($0, when: Self.when) } ?? "none")")
        #endif
        let center = NotificationCenter.default
        func on(_ name: Notification.Name, _ change: @escaping (inout LastClose.Run, Double) -> Bool) {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.change(change) }
        }
        on(UIApplication.didBecomeActiveNotification) { $0.moved(to: .front, now: $1) }
        on(UIApplication.willResignActiveNotification) { $0.moved(to: .leaving, now: $1) }
        on(UIApplication.didEnterBackgroundNotification) { $0.moved(to: .background, now: $1) }
        on(UIApplication.willEnterForegroundNotification) { $0.moved(to: .leaving, now: $1) }
        on(UIApplication.willTerminateNotification) { run, _ in run.quit = true; return true }
        on(UIApplication.didReceiveMemoryWarningNotification) { $0.memoryWarning(leftMB: Self.leftMB, now: $1); return true }
        MXMetricManager.shared.add(self)
    }

    // MARK: What the run does (StreamClient)

    func dials(_ on: Bool) { change { $0.dials(on, now: $1) } }

    func connected(_ route: SessionRoute) {
        let way: LastClose.Way
        switch route {
        case .network, .direct: way = .home
        case .remote(.vpn): way = .vpn
        case .remote(.internet): way = .internet
        case .remote(.address): way = .address
        }
        lost = nil
        change { $0.connected(way, now: $1); return true }
        guard var r = kept, LastClose.tells(r) else { return }
        pendingNote = LastClose.note(r)
        r.told = true
        kept = r
        Self.write(kept, Self.keptKey)
    }

    /// The line for the Mac's log, once (StreamClient.noteForMac, which says it to a paired Mac alone).
    private var pendingNote: String?
    func takeNote() -> String? { defer { pendingNote = nil }; return pendingNote }

    func picture() { change { $0.picture(now: $1) } }
    /// The session ended, or a dial did. `how` nil: what was said just before (`lost`), else only that it closed.
    func ended(_ how: String? = nil) {
        let words = how ?? lost ?? "its connection closed"
        lost = nil
        change { run, now in
            let dialed = run.dials(false, now: now), ended = run.ended(words, now: now)
            return dialed || ended
        }
    }
    /// Why the connection counts as lost, before the session's end is decided (a move may carry it on). Any thread.
    func lost(_ why: String) { DispatchQueue.main.async { self.lost = why } }
    private var lost: String?

    /// The device's network changed. Any thread (NWPathMonitor's).
    func network(_ path: NWPath) {
        func kind(_ t: NWInterface.InterfaceType) -> LastClose.Link.Kind? {
            switch t {
            case .wifi: return .wifi
            case .cellular: return .cellular
            case .wiredEthernet: return .wired
            case .other: return .tunnel
            default: return nil
            }
        }
        let uses = [NWInterface.InterfaceType.wifi, .wiredEthernet, .cellular, .other].filter { path.usesInterfaceType($0) }.compactMap(kind)
        let net = LastClose.Net(link: .of(online: path.status == .satisfied, uses: uses, available: path.availableInterfaces.compactMap { kind($0.type) }),
                                vpn: uses.contains(.tunnel), lowData: path.isConstrained)
        DispatchQueue.main.async { self.change { $0.network(net, now: $1) } }
    }

    // MARK: Read by the person

    /// What "Copy Details for Support" copies.
    var details: String {
        LastClose.details(app: VersionLabel.shown?.text ?? "Sill", device: "\(ClientStatsReporter.hardwareIdentifier), \(Self.system)",
                          now: run, kept: kept, exits: exits, when: Self.when)
    }

    // MARK: iOS's reports. On a queue of MetricKit's.

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }.map { d in
            LastClose.Crash(pid: d.metaData.pid, type: d.exceptionType?.intValue, code: d.exceptionCode?.intValue, signal: d.signal?.intValue,
                            termination: d.terminationReason,
                            exception: d.exceptionReason.map { "\($0.exceptionName): \($0.composedMessage)" }, stacks: d.callStackTree.jsonRepresentation())
        }
        guard !crashes.isEmpty else { return }
        DispatchQueue.main.async {
            for c in crashes {
                guard let r = LastClose.reported(c, kept: self.kept, last: self.last) else { continue }
                self.kept = r
                Self.write(r, Self.keptKey)
            }
        }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        guard let last = payloads.last, let m = last.applicationExitMetrics else { return }
        let f = m.foregroundExitData, b = m.backgroundExitData
        let words = LastClose.exits([
            ("for a crash", Int(f.cumulativeBadAccessExitCount + f.cumulativeAbnormalExitCount + f.cumulativeIllegalInstructionExitCount)),
            ("for memory", Int(f.cumulativeMemoryResourceLimitExitCount)),
            ("for being stuck", Int(f.cumulativeAppWatchdogExitCount)),
            ("in the background for a crash", Int(b.cumulativeBadAccessExitCount + b.cumulativeAbnormalExitCount + b.cumulativeIllegalInstructionExitCount)),
            ("in the background for memory", Int(b.cumulativeMemoryResourceLimitExitCount)),
            ("in the background for being stuck", Int(b.cumulativeAppWatchdogExitCount)),
            ("in the background for work past its time", Int(b.cumulativeBackgroundTaskAssertionTimeoutExitCount)),
        ])
        DispatchQueue.main.async {
            self.exits = words
            UserDefaults.standard.set(words, forKey: Self.exitsKey)
        }
    }

    // MARK: -

    private var now: Double { Date().timeIntervalSince1970 }

    private func change(_ change: (inout LastClose.Run, Double) -> Bool) {
        guard var r = run, change(&r, now) else { return }
        run = r
        keep()
    }

    private func keep() { Self.write(run, Self.runKey) }

    private static func read<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func write<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static let system = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"

    private static func when(_ t: Double) -> String { Date(timeIntervalSince1970: t).formatted(date: .abbreviated, time: .shortened) }

    /// The memory iOS still lets Sill take, in MB.
    private static var leftMB: Int? { Int(os_proc_available_memory() / 1_048_576) }
}
