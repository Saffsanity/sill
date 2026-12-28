import Foundation
import StreamProtocol

/// How a key the Mac does itself waits on the rest of macOS without Sill waiting with it (2026-12-27: the Open key asked
/// LaunchServices for the Documents folder on the main thread, macOS put a question on the Mac's screen that nobody saw,
/// and Sill stood still until its own watch opened it again, twice; docs/steps/2026-12-27-key-row-mac-keys.md).
///
/// Three pieces, every key's:
/// - **`MacKeyAway.run`**: a call that comes back only when another process, a disk, a server or a person has answered, on a
///   thread of its own. SystemMacKeys makes every such call through it, or through Apple's own commands (CommandRun).
/// - **`MacKeyErrands`**: what is out now. One that is not back within its time is answered as that, goes on by itself, is
///   never started a second time while it is out, and is told once when it does come back.
/// - **`MacOpening`**: the Open key's steps, with the calls themselves handed in, so that the check brings its own.
///
/// Pure (Foundation). Tests/checks/mac-keys.
enum MacKeyAway {
    /// `body` on a thread of its own, awaited without holding the caller's. Not on Swift's shared threads, of which there are as
    /// many as cores: one that never comes back would take one from all of Sill. At most one is out for each errand.
    static func run<T>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { (c: CheckedContinuation<T, Never>) in
            Thread.detachNewThread { c.resume(returning: body()) }
        }
    }
}

/// What the keys have asked of the Mac and not heard the end of. Main actor, MacKeyHub's.
@MainActor
final class MacKeyErrands {
    enum End<T> {
        case back(T)
        /// Not back in its time; it goes on.
        case waiting
        /// The one before it, of the same name, is still out: this one was not begun.
        case out
    }

    /// The names of those that are out.
    private(set) var out: Set<String> = [] { didSet { changed() } }
    var changed: () -> Void = {}

    /// Has `work` done and waits for it at most `seconds`. `late`: what it came to, and how many seconds after it began, for
    /// one that came back after that; told once, and never for one that was answered in time.
    func run<T>(_ name: String, within seconds: Double, _ work: @escaping @MainActor () async -> T,
                late: @escaping @MainActor (T, Double) -> Void) async -> End<T> {
        guard out.insert(name).inserted else { return .out }
        let began = ContinuousClock.now
        return await withCheckedContinuation { (c: CheckedContinuation<End<T>, Never>) in
            // Both on the main actor, one after the other: the first to come settles it.
            var settled = false
            let limit = Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                guard !settled else { return }
                settled = true
                c.resume(returning: .waiting)
            }
            Task { @MainActor in
                let got = await work()
                self.out.remove(name)
                guard !settled else { return late(got, (ContinuousClock.now - began) / .seconds(1)) }
                settled = true
                limit.cancel()
                c.resume(returning: .back(got))
            }
        }
    }
}

/// The Open key: a folder in Finder, or a web address in the Mac's browser, each by Apple's own `open` command (its man page).
///
/// Not by NSWorkspace in this process, on whatever thread: what it asks of LaunchServices comes back only when macOS has its
/// answer, and for a folder in Documents, Desktop or Downloads that is a person's, once, to whether Sill may use it. The
/// command waits in a process of its own, which can be ended, and holds nothing of Sill's meanwhile. macOS asks in Sill's name
/// all the same, and what the person says counts for Sill.
struct MacOpening: Sendable {
    typealias No = MacKeyPolicy.No
    /// A folder is there; it is an app, or a document that is a folder underneath. Each may wait on a disk or a server.
    var isFolder: @Sendable (String) -> Bool
    var isPackage: @Sendable (String) -> Bool
    /// The command run to its end with these, within so many seconds.
    var command: @Sendable ([String], Double) async -> CommandRun.End
    /// The process that shows it now, when it is known.
    var shower: @Sendable (MacPlace) -> Int32?

    static let path = "/usr/bin/open"
    static let finder = "com.apple.finder"
    /// How long the command may wait for the person at the Mac before it is ended; the key can be pressed again then.
    static let commandWithin = 120.0

    /// A path from what the person typed: absolute, so that nothing of it is read as an option of the command.
    static func full(_ typed: String) -> String {
        URL(fileURLWithPath: (typed as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL.path
    }

    static func arguments(_ place: MacPlace) -> [String] {
        switch place {
        // Always http or https (MacPlace.read): "in the form of a URL", which the command opens as one.
        case .web(let url): return [url.absoluteString]
        case .folder(let typed): return ["-b", finder, full(typed)]
        }
    }

    /// A folder that waits for an answer keeps no address from being opened.
    static func errand(_ place: MacPlace) -> String {
        if case .web = place { return "open an address" } else { return folderErrand }
    }
    static let folderErrand = "open a folder"

    /// `saw`: how the command ended for a folder, by its whole path (MacFolderMemory).
    func open(_ place: MacPlace, saw: @MainActor (String, CommandRun.End) -> Void = { _, _ in }) async -> Result<Int32?, No> {
        if case .folder(let typed) = place {
            let path = Self.full(typed), isFolder = isFolder, isPackage = isPackage
            guard await MacKeyAway.run({ isFolder(path) }) else { return .failure(No(.gone)) }
            // An app, or a document that is a folder underneath, is shown where it is and never opened.
            guard await !MacKeyAway.run({ isPackage(path) }) else { return .failure(No(.notThat)) }
        }
        let end = await command(Self.arguments(place), Self.commandWithin)
        if case .folder(let typed) = place { await saw(Self.full(typed), end) }
        guard end == .exited(0) else {
            if case .folder = place { return .failure(No(.failed, MacKeyPolicy.folderNotOpened)) }
            return .failure(No(.failed))
        }
        let shower = shower
        return .success(await MacKeyAway.run { shower(place) })
    }
}
