import Foundation
import IOKit.ps
import notify
import StreamProtocol

/// The Mac's battery for its devices (`WindowList.macBattery`, StreamProtocol's MacBattery.swift; the iPhone Duo's Mac
/// Battery style around its cover's camera, docs/steps/2026-12-20-duo-corner.md). Read from IOKit's power sources,
/// which need no permission and change nothing; read again only when macOS posts that a power source changed (its
/// notify names, on a utility queue: no timer, no run loop, so the CLI's dispatchMain serves it as the app does), and
/// handed on only when the word changed (a whole percent, charging starting or stopping, the battery coming or going, the
/// Mac's Low Power Mode, which Foundation tells of the same way).
///
/// TEST ONLY: on a test host SILL_TEST_BATTERY says the battery instead, this Mac's never read: "57", "57,charging",
/// "57,lowpower", "57,charging,lowpower", "none" (a Mac without one) or "unknown" (nothing sent, as a host before it), and several separated by ";" are each
/// said 2 s after the one before (`testSteps`), so a gate sees the list sent again for a change and not for a repeat.
final class MacBatteryWatch {
    /// What a reading said last, and whether there has been one. Only on `queue`.
    private var last: MacBattery?
    private var read = false
    private var tokens: [Int32] = []
    private var powerMode: NSObjectProtocol?
    private let queue = DispatchQueue(label: "sill.battery", qos: .utility)
    private let changed: (MacBattery?) -> Void
    /// The test host's steps, or nil for this Mac's own battery.
    private let steps: [MacBattery?]?
    /// The line a test host prints at start under SILL_TEST_BATTERY; nil otherwise.
    let testLine: String?
    /// Seconds between the test host's steps (Tests/checks/camera-corner takes them faster).
    private let stepSeconds: Double

    /// `changed` gets each new word, the first included, on a background queue.
    init(testHost: Bool, environment: [String: String], stepSeconds: Double = 2, changed: @escaping (MacBattery?) -> Void) {
        self.changed = changed
        self.stepSeconds = stepSeconds
        if testHost, let raw = environment["SILL_TEST_BATTERY"], !raw.isEmpty {
            let steps = Self.testSteps(raw)
            self.steps = steps
            testLine = steps == nil
                ? "SILL_TEST_BATTERY=\(raw) ignored: \"57\", \"57,charging\", \"57,lowpower\", \"none\" or \"unknown\", several separated by \";\"."
                : "TEST: the Mac's battery as SILL_TEST_BATTERY=\(raw) says, a step every 2 s, never this Mac's."
        } else {
            steps = nil
            testLine = nil
        }
    }

    /// SILL_TEST_BATTERY's steps; nil when any does not parse.
    static func testSteps(_ raw: String) -> [MacBattery?]? {
        var steps: [MacBattery?] = []
        for part in raw.split(separator: ";") {
            guard let step = MacBattery.test(String(part)) else { return nil }
            steps.append(step)
        }
        return steps.isEmpty ? nil : steps
    }

    /// Reads now, then on every change macOS posts (or the test host's steps).
    func start() {
        if let steps {
            for (i, step) in steps.enumerated() {
                queue.asyncAfter(deadline: .now() + Double(i) * stepSeconds) { [self] in take(step) }
            }
            return
        }
        queue.async { [self] in take(Self.current()) }
        // The percent, the source (battery or power adapter) and any other change of a power source: each one read
        // again, and only a changed word goes on.
        // (IOKit's kIOPSNotifyPercentChange, kIOPSNotifyPowerSource and kIOPSNotifyAnyPowerSource, which Swift does not import.)
        for name in ["com.apple.system.powersources.percent", "com.apple.system.powersources.source", "com.apple.system.powersources"] {
            var token: Int32 = 0
            let status = notify_register_dispatch(name, &token, queue) { [weak self] _ in
                guard let self else { return }
                self.take(Self.current())
            }
            if status == UInt32(NOTIFY_STATUS_OK) { tokens.append(token) }
        }
        // Low Power Mode on or off (System Settings, or macOS by itself): told by Foundation, on a queue of its own.
        powerMode = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.queue.async { self.take(Self.current()) }
        }
    }

    func stop() {
        for token in tokens { notify_cancel(token) }
        tokens = []
        if let powerMode { NotificationCenter.default.removeObserver(powerMode) }
        powerMode = nil
    }

    deinit { stop() }

    /// On `queue`: hands on a word that differs from the last.
    private func take(_ word: MacBattery?) {
        guard !read || word != last else { return }
        read = true
        last = word
        changed(word)
    }

    /// This Mac's internal battery now (IOKit's power sources: no permission), `noBattery` without one.
    static func current() -> MacBattery {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return .noBattery }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            return MacBattery.reading(present: d[kIOPSIsPresentKey] as? Bool ?? false,
                                      current: d[kIOPSCurrentCapacityKey] as? Int,
                                      maximum: d[kIOPSMaxCapacityKey] as? Int,
                                      charging: onPower(d),
                                      lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        }
        return .noBattery
    }

    /// Whether the bolt shows, from a power source's description: the battery charging, or the Mac on power at all (a
    /// full battery held on its charger says charged, not charging; Noah, 2026-12-20: "Mac is at 100 and charging but no
    /// charging icon shown").
    static func onPower(_ description: [String: Any]) -> Bool {
        description[kIOPSIsChargingKey] as? Bool == true || description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
    }
}
