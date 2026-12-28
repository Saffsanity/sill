import AppKit
import ApplicationServices
import Foundation
import IOKit.pwr_mgt
import os
import StreamProtocol

/// The keys the Mac does itself, done, each with Apple's public frameworks: the Shortcuts app's own command and `open`
/// (CommandRun), Core Audio (MacSound), a power assertion and IOKit's sleep, FileManager's unmount and NSColorSampler; but Dark
/// Mode, by a private one (MacAppearance). None
/// needs a permission of macOS's but Open, for a folder in Documents, Desktop or Downloads, about which macOS asks the person
/// once. Never made by a test host (RecordedMacKeys).
///
/// **Nothing here waits on the main thread**: a call that another process, a disk or a person has to answer is in `Calls` and
/// is made through MacKeyAway.run (Tests/checks/mac-keys reads this file for it). The color picker alone is AppKit's to show.
@MainActor
final class SystemMacKeys: MacKeyDoing {
    /// Sill.app's: where the microphones' levels wait while they are muted. Nil on the command line's host.
    private let defaults: UserDefaults?
    static let levelsKey = "macMicLevels"
    private var kept: MacKeyPolicy.Mics.Kept
    private let sound = MacSound()
    private var assertion: IOPMAssertionID?
    private var sampler: NSColorSampler?
    /// How the three folders macOS asks about went last, for Settings › Permissions.
    static let foldersKey = "openKeyFolders"
    let folders: MacFolderMemory

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        kept = defaults?.dictionary(forKey: Self.levelsKey) as? MacKeyPolicy.Mics.Kept ?? [:]
        folders = MacFolderMemory(kept: defaults?.dictionary(forKey: Self.foldersKey)) { defaults?.set($0, forKey: Self.foldersKey) }
    }

    // MARK: Dark Mode

    /// Looked up once, by its name, and never called but by a press (MacAppearance; docs/PRIVATE-CALLS.md).
    private let appearanceCall: (@convention(c) (Bool) -> Void)? = {
        guard let sky = dlopen(MacAppearance.library, RTLD_NOW), let call = dlsym(sky, MacAppearance.name) else { return nil }
        return unsafeBitCast(call, to: (@convention(c) (Bool) -> Void).self)
    }()
    var switchesAppearance: Bool { appearanceCall != nil }

    func switchAppearance() async -> No? {
        guard let call = appearanceCall else { return No(.unknown) }
        let appearance = MacAppearance(isDark: { NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua },
                                       set: { dark in await MacKeyAway.run { Calls.appearance(call, dark) } })
        let end = await appearance.flip()
        print(end.line)
        return end.no
    }

    // MARK: Shortcut

    func shortcuts() async -> Result<[MacKeyAnswer.Item], No> {
        let r = await CommandRun.shared.run(MacKeyPolicy.Shortcuts.command, MacKeyPolicy.Shortcuts.list, within: MacKeyPolicy.Shortcuts.listWithin)
        guard r.end == .exited(0) else { return .failure(No(.failed, "Your Mac couldn’t list your shortcuts.")) }
        return .success(MacKeyPolicy.Shortcuts.read(String(decoding: r.output, as: UTF8.self)))
    }

    func run(shortcut id: String) async -> No? {
        let r = await CommandRun.shared.run(MacKeyPolicy.Shortcuts.command, MacKeyPolicy.Shortcuts.run(id), within: MacKeyPolicy.Shortcuts.runWithin, most: 0)
        if r.end == .exited(0) { return nil }
        // The command says that a shortcut is not there and that one failed in the same way: the list tells them apart.
        if case .success(let all) = await shortcuts(), !all.contains(where: { $0.id == id }) { return No(.gone) }
        return No(.failed)
    }

    // MARK: Sound

    func output() async -> Result<String, No> {
        guard let (ports, now) = await sound.ask({ MacSound.outputs() }) else { return .failure(No(.failed)) }
        guard let port = ports.first(where: { $0.uid == now }) else { return .failure(No(.nothing)) }
        return .success(port.name)
    }

    func nextOutput() async -> Result<String, No> {
        guard let (ports, now) = await sound.ask({ MacSound.outputs() }) else { return .failure(No(.failed)) }
        guard let next = MacKeyPolicy.Sound.next(ports, now: now) else { return .failure(No(.nothing)) }
        guard await sound.ask({ MacSound.play(on: next.uid) }) == true else { return .failure(No(.failed)) }
        return .success(next.name)
    }

    func microphones() async -> Result<MacMics, No> {
        guard let mics = await sound.ask({ MacSound.microphones() }) else { return .failure(No(.failed)) }
        guard let muted = MacKeyPolicy.Mics.muted(mics) else { return .failure(No(.nothing)) }
        return .success(MacMics(muted: muted, unmutable: MacKeyPolicy.Mics.unmutable(mics)))
    }

    func mute(_ on: Bool) async -> Result<MacMics, No> {
        guard let mics = await sound.ask({ MacSound.microphones() }) else { return .failure(No(.failed)) }
        let plan = MacKeyPolicy.Mics.plan(mics, mute: on, kept: kept)
        // Kept before anything is silenced, so that a stop in the middle loses no level.
        if on { keep(plan.kept) }
        guard await sound.ask({ MacSound.take(plan.steps) }) == true else { return .failure(No(.failed)) }
        keep(plan.kept)
        return await microphones()
    }

    private func keep(_ next: MacKeyPolicy.Mics.Kept) {
        guard next != kept else { return }
        kept = next
        if next.isEmpty { defaults?.removeObject(forKey: Self.levelsKey) } else { defaults?.set(next, forKey: Self.levelsKey) }
    }

    // MARK: Stay Awake, Sleep

    /// The Mac does not sleep by itself; its display still does, which a device's session does not need on. macOS lets go of
    /// it by itself when Sill ends, however it ends.
    func stayAwake(_ on: Bool) async -> Bool {
        guard on != (assertion != nil) else { return true }
        if let held = assertion {
            assertion = nil
            return await MacKeyAway.run { Calls.letSleep(held) }
        }
        assertion = await MacKeyAway.run { Calls.keepAwake() }
        return assertion != nil
    }

    func canSleep() async -> Bool { await MacKeyAway.run { Calls.canSleep() } }

    func sleep() { Task { await MacKeyAway.run { Calls.sleep() } } }

    // MARK: Eject Disks

    func eject() async -> Result<(gone: [String], busy: [String]), No> {
        let disks = await MacKeyAway.run { MacKeyPolicy.Disks.toEject(Calls.mounted()) }
        var gone: [String] = [], busy: [String] = []
        for disk in disks {
            // A disk of several volumes goes with its first.
            let went = await MacKeyAway.run { !Calls.isMounted(disk.path) || Calls.eject(disk.path) }
            if went { gone.append(disk.name) } else { busy.append(disk.name) }
        }
        return .success((gone, busy))
    }

    // MARK: Pick Color, Open

    func pickColor() async -> Result<String, No> {
        let sampler = NSColorSampler()
        self.sampler = sampler
        defer { self.sampler = nil }
        guard let picked = await sampler.sample() else { return .failure(No(.cancelled)) }
        guard let color = picked.usingColorSpace(.sRGB) else { return .failure(No(.failed)) }
        let code = MacKeyPolicy.code(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
        guard await MacKeyAway.run({ Calls.copy(code) }) else { return .failure(No(.failed)) }
        return .success(code)
    }

    private let opening = MacOpening(isFolder: { Calls.isFolder($0) }, isPackage: { Calls.isPackage($0) },
                                     command: { await CommandRun.shared.run(MacOpening.path, $0, within: $1, most: 0).end },
                                     shower: { Calls.shower($0) })

    func open(_ place: MacPlace) async -> Result<Int32?, No> { await opening.open(place) { folders.saw($0, $1) } }

    /// Never waits: macOS lets go of the power assertion by itself as Sill ends.
    func quit() { CommandRun.shared.stopAll() }

    // MARK: The calls that wait

    /// Each comes back when what it asks has answered. Only ever through MacKeyAway.run.
    private enum Calls {
        static func appearance(_ call: @convention(c) (Bool) -> Void, _ dark: Bool) { call(dark) }
        static func keepAwake() -> IOPMAssertionID? {
            var id = IOPMAssertionID(kIOPMNullAssertionID)
            guard IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                              "Sill: Stay Awake, turned on from a device" as CFString, &id) == kIOReturnSuccess else { return nil }
            return id
        }
        static func letSleep(_ id: IOPMAssertionID) -> Bool { IOPMAssertionRelease(id) == kIOReturnSuccess }

        static func canSleep() -> Bool { IOPMSleepEnabled() != 0 }
        static func sleep() {
            let port = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))
            guard port != 0 else { return }
            defer { IOServiceClose(port) }
            let result = IOPMSleepSystem(port)
            if result != kIOReturnSuccess { print("Sleep: macOS did not take it (\(String(format: "0x%08x", UInt32(bitPattern: result)))).") }
        }

        private static let volumeKeys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeIsLocalKey, .volumeIsInternalKey,
                                                              .volumeIsEjectableKey, .volumeIsRemovableKey]
        static func mounted() -> [MacKeyPolicy.Disks.Disk] {
            (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(volumeKeys), options: [.skipHiddenVolumes]) ?? []).map { url in
                let v = try? url.resourceValues(forKeys: volumeKeys)
                return MacKeyPolicy.Disks.Disk(path: url.path, name: v?.volumeLocalizedName ?? url.lastPathComponent, local: v?.volumeIsLocal ?? false,
                                               internal: v?.volumeIsInternal, ejectable: v?.volumeIsEjectable ?? false, removable: v?.volumeIsRemovable ?? false)
            }
        }
        static func isMounted(_ path: String) -> Bool {
            (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []).contains { $0.path == path }
        }
        /// Whether it went; a disk that still writes takes as long as it writes.
        static func eject(_ path: String) -> Bool {
            let done = DispatchSemaphore(value: 0)
            let failed = OSAllocatedUnfairLock(initialState: true)
            FileManager.default.unmountVolume(at: URL(fileURLWithPath: path, isDirectory: true), options: [.allPartitionsAndEjectDisk, .withoutUI]) { error in
                failed.withLock { $0 = error != nil }
                done.signal()
            }
            done.wait()
            return !failed.withLock { $0 }
        }

        /// As HostClipboard, which has the clipboard on a queue of its own.
        static func copy(_ text: String) -> Bool {
            NSPasteboard.general.clearContents()
            return NSPasteboard.general.setString(text, forType: .string)
        }

        static func isFolder(_ path: String) -> Bool {
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
        }
        /// "You can safely call this method from any thread of your app" (NSWorkspace, isFilePackage(atPath:)).
        static func isPackage(_ path: String) -> Bool { NSWorkspace.shared.isFilePackage(atPath: path) }
        /// Finder, or the browser the Mac opens this address with.
        static func shower(_ place: MacPlace) -> Int32? {
            var app = MacOpening.finder
            if case .web(let url) = place {
                guard let browser = NSWorkspace.shared.urlForApplication(toOpen: url), let id = Bundle(url: browser)?.bundleIdentifier else { return nil }
                app = id
            }
            return NSRunningApplication.runningApplications(withBundleIdentifier: app).first?.processIdentifier
        }
    }
}

/// The window keys' talk with the app that has the window, through Accessibility. Every answer is that app's to give, a second
/// at most each, so StreamCoordinator has it done through MacKeyAway.run; a window of Sill's own only on the main thread.
enum MacKeyWindows {
    struct Which: Sendable {
        struct Window: Sendable {
            var id: CGWindowID
            var title: String
            var frame: CGRect
        }
        var pid: pid_t
        /// Nil: the one that has the keyboard.
        var window: Window?
    }

    /// The window put where `key` says among `areas` (each display's usable part). Nil once it is there.
    static func move(_ which: Which, _ key: MacKey, areas: [CGRect]) -> MacKeyPolicy.No? {
        let element: AXUIElement
        if let w = which.window {
            guard let app = AppElement.of(which.pid, timeout: 1.0),
                  let found = WindowSizer.axWindow(titled: w.title, id: w.id, frame: w.frame, in: app) else { return MacKeyPolicy.No(.failed) }
            element = found
        } else {
            guard let found = WindowSizer.focusedWindow(of: which.pid) else { return MacKeyPolicy.No(.nothing) }
            element = found
        }
        AXUIElementSetMessagingTimeout(element, 1.0)
        guard !WindowSizer.isFullScreen(element) else { return MacKeyPolicy.No(.stays) }
        guard let before = WindowSizer.frame(of: element) else { return MacKeyPolicy.No(.failed) }
        let goal: CGRect
        switch MacKeyPolicy.Windows.target(key, window: before, areas: areas) {
        case .success(let frame): goal = frame
        case .failure(let why): return why
        }
        _ = WindowSizer.move(element, to: goal)
        guard var got = WindowSizer.frame(of: element) else { return MacKeyPolicy.No(.failed) }
        if let area = WindowSizer.area(around: goal, in: areas), let corner = MacKeyPolicy.Windows.corner(after: got, area: area),
           WindowSizer.set(element, position: corner) == .success { got = WindowSizer.frame(of: element) ?? got }
        return MacKeyPolicy.Windows.went(from: before, to: got, asked: goal) ? nil : MacKeyPolicy.No(.failed)
    }
}

/// Every test host's: says in the log what it was asked, does nothing, and answers as a made-up Mac would, two shortcuts,
/// two speakers, one microphone and two disks, one of them in use. TEST ONLY, `SILL_TEST_KEY_HOLD="<seconds>"`: a folder is
/// opened that much later, its thread held meanwhile, as macOS holds it behind a question on the Mac's screen.
@MainActor
final class RecordedMacKeys: MacKeyDoing {
    private let holds = ProcessInfo.processInfo.environment["SILL_TEST_KEY_HOLD"].flatMap(Double.init).map { min(max($0, 0), 60) } ?? 0
    static let made = [MacKeyAnswer.Item(id: "11111111-2222-3333-4444-555555555555", name: "My Day"),
                       MacKeyAnswer.Item(id: "66666666-7777-8888-9999-AAAAAAAAAAAA", name: "Lights Off (All)")]
    static let speakers = ["MacBook Pro Speakers", "Studio Display"]
    let folders = MacFolderMemory()
    private var speaker = 0
    private var muted = false

    nonisolated private static func hold(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
    private func said(_ what: String) { print("Test key: would \(what).") }

    func shortcuts() async -> Result<[MacKeyAnswer.Item], No> { said("list the shortcuts"); return .success(Self.made) }
    func run(shortcut id: String) async -> No? {
        said("run the shortcut \(id)")
        return Self.made.contains { $0.id == id } ? nil : No(.gone)
    }
    func output() async -> Result<String, No> { .success(Self.speakers[speaker]) }
    func nextOutput() async -> Result<String, No> {
        speaker = (speaker + 1) % Self.speakers.count
        said("play on \(Self.speakers[speaker])")
        return .success(Self.speakers[speaker])
    }
    func microphones() async -> Result<MacMics, No> { .success(MacMics(muted: muted)) }
    func mute(_ on: Bool) async -> Result<MacMics, No> { muted = on; said(on ? "mute the microphones" : "unmute the microphones"); return .success(MacMics(muted: on)) }
    func stayAwake(_ on: Bool) async -> Bool { said(on ? "keep the Mac awake" : "let the Mac sleep again"); return true }
    func eject() async -> Result<(gone: [String], busy: [String]), No> { said("eject the disks"); return .success((["Photos"], ["Backup"])) }
    func pickColor() async -> Result<String, No> { said("show the color picker"); return .success("#3366FF") }
    func canSleep() async -> Bool { true }
    func sleep() { said("put the Mac to sleep") }
    let switchesAppearance = true
    func switchAppearance() async -> No? { said("switch between light and dark"); return nil }
    func open(_ place: MacPlace) async -> Result<Int32?, No> {
        switch place {
        case .web(let url): said("open the address \(url.absoluteString)")
        case .folder(let path):
            said("open the folder \(path)")
            let holds = holds
            if holds > 0 { await MacKeyAway.run { Self.hold(holds) } }
            folders.saw(MacOpening.full(path), .exited(0))
        }
        return .success(nil)
    }
    func quit() {}
}
