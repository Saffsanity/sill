import Foundation
import SillHostCore

/// Sill.app's two ends of opening itself again after a crash (Reopener's `afterCrash`, `armForCrash`), called from
/// main.swift: `Sill --after-crash …`, which a crash starts and which ends before anything of the app is made, and the
/// watch on this Sill's own crash. Sill.app only: the bare binary does neither.
enum AfterCrash {
    static func runIfAsked(_ arguments: [String] = CommandLine.arguments) {
        guard arguments.dropFirst().first == Reopener.afterCrashWord else { return }
        guard AppModel.bundled else { exit(2) }
        // An update that proves itself is its watcher's (as for a stuck Sill, AppModel.start). Another Sill: a process of
        // this program that nobody but macOS started, so neither this one nor a `--pair-code` in Terminal.
        exit(Reopener.afterCrash(arguments, updating: { UpdateInstaller.readNote(AppUpdater.pendingNote) != nil }, open: {
            let executable = Bundle.main.executableURL?.lastPathComponent ?? "Sill"
            return UpdateInstaller.processesRunning(from: Bundle.main.bundleURL, executable: executable, excluding: getpid())
                .contains { $0.uid == getuid() && ProcessLife.parent(of: $0.pid) == 1 }
        }) ? 0 : 1)
    }

    static func arm() {
        if AppModel.bundled { Reopener.armForCrash() }
    }
}
