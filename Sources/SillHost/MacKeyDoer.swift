import AppKit
import Foundation
import IOKit.pwr_mgt
import StreamProtocol

/// The keys the Mac does itself, done, each with Apple's public frameworks and none of them asking macOS for a permission:
/// the Shortcuts app's own command (CommandRun), Core Audio (MacSound), a power assertion and IOKit's sleep, FileManager's
/// unmount, NSColorSampler, and NSWorkspace for a folder or an address. Never made by a test host (RecordedMacKeys).
@MainActor
final class SystemMacKeys: MacKeyDoing {
    /// Sill.app's: where the microphones' levels wait while they are muted. Nil on the command line's host.
    private let defaults: UserDefaults?
    static let levelsKey = "macMicLevels"
    private var kept: MacKeyPolicy.Mics.Kept
    private let sound = MacSound()
    private var assertion: IOPMAssertionID?
    private var sampler: NSColorSampler?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        kept = defaults?.dictionary(forKey: Self.levelsKey) as? MacKeyPolicy.Mics.Kept ?? [:]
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
    func stayAwake(_ on: Bool) -> Bool {
        if let assertion {
            guard !on else { return true }
            self.assertion = nil
            return IOPMAssertionRelease(assertion) == kIOReturnSuccess
        }
        guard on else { return true }
        var id = IOPMAssertionID(kIOPMNullAssertionID)
        guard IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          "Sill: Stay Awake, turned on from a device" as CFString, &id) == kIOReturnSuccess else { return false }
        assertion = id
        return true
    }

    var canSleep: Bool { IOPMSleepEnabled() != 0 }

    func sleep() {
        let port = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))
        guard port != 0 else { return }
        defer { IOServiceClose(port) }
        let result = IOPMSleepSystem(port)
        if result != kIOReturnSuccess { print("Sleep: macOS did not take it (\(String(format: "0x%08x", UInt32(bitPattern: result)))).") }
    }

    // MARK: Eject Disks

    func eject() async -> Result<(gone: [String], busy: [String]), No> {
        let disks = await Task.detached { MacKeyPolicy.Disks.toEject(Self.mounted()) }.value
        var gone: [String] = [], busy: [String] = []
        for disk in disks {
            // A disk of several volumes goes with its first.
            guard await Task.detached(operation: { Self.isMounted(disk.path) }).value else { gone.append(disk.name); continue }
            let error: Error? = await withCheckedContinuation { c in
                FileManager.default.unmountVolume(at: URL(fileURLWithPath: disk.path, isDirectory: true),
                                                  options: [.allPartitionsAndEjectDisk, .withoutUI]) { c.resume(returning: $0) }
            }
            if error == nil { gone.append(disk.name) } else { busy.append(disk.name) }
        }
        return .success((gone, busy))
    }

    nonisolated private static let volumeKeys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeIsLocalKey, .volumeIsInternalKey,
                                                                      .volumeIsEjectableKey, .volumeIsRemovableKey]

    nonisolated private static func mounted() -> [MacKeyPolicy.Disks.Disk] {
        (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(volumeKeys), options: [.skipHiddenVolumes]) ?? []).map { url in
            let v = try? url.resourceValues(forKeys: volumeKeys)
            return MacKeyPolicy.Disks.Disk(path: url.path, name: v?.volumeLocalizedName ?? url.lastPathComponent, local: v?.volumeIsLocal ?? false,
                                           internal: v?.volumeIsInternal, ejectable: v?.volumeIsEjectable ?? false, removable: v?.volumeIsRemovable ?? false)
        }
    }

    nonisolated private static func isMounted(_ path: String) -> Bool {
        (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []).contains { $0.path == path }
    }

    // MARK: Pick Color, Open

    func pickColor() async -> Result<String, No> {
        let sampler = NSColorSampler()
        self.sampler = sampler
        defer { self.sampler = nil }
        guard let picked = await sampler.sample() else { return .failure(No(.cancelled)) }
        guard let color = picked.usingColorSpace(.sRGB) else { return .failure(No(.failed)) }
        let code = MacKeyPolicy.code(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(code, forType: .string) else { return .failure(No(.failed)) }
        return .success(code)
    }

    func open(_ place: MacPlace) async -> Result<Int32?, No> {
        switch place {
        case .web(let url):
            do {
                return .success(try await NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()).processIdentifier)
            } catch { return .failure(No(.failed)) }
        case .folder(let typed):
            let path = URL(fileURLWithPath: (typed as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL.path
            // Off the main thread: a folder on a server that left may not answer.
            let isFolder = await Task.detached { () -> Bool in
                var directory: ObjCBool = false
                return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
            }.value
            guard isFolder else { return .failure(No(.gone)) }
            // An app, or a document that is a folder underneath, is shown where it is and never opened.
            guard !NSWorkspace.shared.isFilePackage(atPath: path) else { return .failure(No(.notThat)) }
            guard NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path) else { return .failure(No(.failed)) }
            return .success(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier)
        }
    }

    func quit() {
        CommandRun.shared.stopAll()
        _ = stayAwake(false)
    }
}

/// Every test host's: says in the log what it was asked, does nothing, and answers as a made-up Mac would, two shortcuts,
/// two speakers, one microphone and two disks, one of them in use.
@MainActor
final class RecordedMacKeys: MacKeyDoing {
    static let made = [MacKeyAnswer.Item(id: "11111111-2222-3333-4444-555555555555", name: "My Day"),
                       MacKeyAnswer.Item(id: "66666666-7777-8888-9999-AAAAAAAAAAAA", name: "Lights Off (All)")]
    static let speakers = ["MacBook Pro Speakers", "Studio Display"]
    private var speaker = 0
    private var muted = false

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
    func stayAwake(_ on: Bool) -> Bool { said(on ? "keep the Mac awake" : "let the Mac sleep again"); return true }
    func eject() async -> Result<(gone: [String], busy: [String]), No> { said("eject the disks"); return .success((["Photos"], ["Backup"])) }
    func pickColor() async -> Result<String, No> { said("show the color picker"); return .success("#3366FF") }
    var canSleep: Bool { true }
    func sleep() { said("put the Mac to sleep") }
    func open(_ place: MacPlace) async -> Result<Int32?, No> {
        switch place {
        case .web(let url): said("open the address \(url.absoluteString)")
        case .folder(let path): said("open the folder \(path)")
        }
        return .success(nil)
    }
    func quit() {}
}
