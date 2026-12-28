import Foundation

/// The TEST ONLY variables that bear on who gets in or what pairing needs
/// (docs/home-pairing-plan.md §4.3). Each is read where it acts, and honoured only on a test host
/// (DoorPolicy.isTestHost: one that does not advertise and is not Sill.app's own code, by its
/// signature and bundle wherever it runs from): any process of this user can start Sill.app's own
/// executable, or a copy of it, with an environment, and it then runs with Sill's Screen Recording
/// and Accessibility grants. Anywhere else each one set is ignored with one line, here. The
/// encoder's variables and the test tone's (SyntheticAudio: only a synthetic host has the tone) let
/// nobody in and are not among them; SILL_TEST_REMOTE_DIR is read, and refused, where the identity
/// store is chosen (the CLI and the app).
enum TestHooks {
    static let doorAndPairing = [
        "SILL_TEST_SERVICE_TYPE", "SILL_TEST_SWAP_FAIL", "SILL_TEST_REGISTRATION", "SILL_TEST_PEER_TO_PEER_INTERFACE", "SILL_TEST_ORIGIN",
        "SILL_TEST_REMOTE_ORIGIN", "SILL_TEST_STALLS",
        "SILL_TEST_LOOPBACK", "SILL_TEST_BACKOFF_SECONDS", "SILL_TEST_PAIRING_TTL", "SILL_TEST_NO_ROUTER",
        "SILL_TEST_CABLE_INTERFACE", "SILL_TEST_CABLE_ANSWER", "SILL_TEST_LOCKED", "SILL_TEST_ASK_FROM_THIS_MAC", "SILL_TEST_ASK_QUIET",
        // SessionLock's (LockPolicy, docs/locked-mac-plan.md): the file (1 screen locked, 2 off console),
        // the screen's lock state from a notify name of the test's own, notifications delivered on cue,
        // and each look's witnesses printed.
        "SILL_TEST_LOCKED_FILE", "SILL_TEST_LOCK_NOTIFY", "SILL_TEST_LOCK_NOTE", "SILL_TEST_LOCK_IGNORE_MAC", "SILL_TEST_LOCK_LOG",
        // The CLI's (main.swift): "0" turns Require pairing off at --pairing's TLS home door.
        "SILL_TEST_REQUIRE_PAIRING",
        // The device gate's (DeviceGate): a floor above "0" refuses devices.
        "SILL_TEST_MIN_DEVICE_VERSION", "SILL_TEST_GOODBYE",
        // The main queue's watch (MainWatchPolicy): its times, the main queue held once, and a test host that starts itself
        // again when it is stuck (Reopener).
        "SILL_TEST_MAIN_WATCH", "SILL_TEST_MAIN_STALL", "SILL_TEST_REOPEN",
        // Lock this Mac when the last device leaves (PrivacyPolicy.testHooks): the wait, the displays a password could
        // be typed at, and a lock call that answers as on a macOS without it. A test host locks nothing anyway.
        "SILL_TEST_PRIVACY_GRACE", "SILL_TEST_PRIVACY_DISPLAYS", "SILL_TEST_PRIVACY_NO_SYMBOL",
        // Darken this Mac's screen (DarkenPolicy.testHooks): the Mac's own input from a file, the dry curtain's lines
        // stamped, and the main thread stopped once for the watchdog's dry run. A test host draws nothing, watches
        // nothing and never quits for the watchdog anyway.
        "SILL_TEST_PRIVACY_INPUT", "SILL_TEST_PRIVACY_LOG", "SILL_TEST_PRIVACY_STALL",
        // Files' (FileHub, docs/files-plan.md §7.6): the folder, each decision logged, the free space the rule reads.
        "SILL_TEST_FILES_DIR", "SILL_TEST_FILES_LOG", "SILL_TEST_FILES_FREE",
        // The Mac's Ethernet as the Bonjour record says it to devices (EthernetOffer.testScript).
        "SILL_TEST_ETHERNET",
        // And the Mac's files to a device: a pick answered with these files (no Open panel), after so many seconds and with
        // the Desktop shown for it as for the panel, what streams as though (PickPanel.testView); files offered on cue.
        "SILL_TEST_FILES_PICK", "SILL_TEST_FILES_PICK_WAIT", "SILL_TEST_FILES_PICK_VIEW", "SILL_TEST_FILES_OFFER",
        // The Sill Folder's (FolderSync, docs/files-sync-plan.md §7): on, in this folder, its index and removed files beside it.
        "SILL_TEST_SYNC_DIR",
    ]

    /// One line for each such variable set on a host that does not honour them; nothing on a test
    /// host, and nothing when none is set (so every existing output stays as it was).
    static func reportIgnored(testHost: Bool, environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard !testHost else { return }
        for name in doorAndPairing where !(environment[name] ?? "").isEmpty {
            print("\(name) ignored: only a test host takes it (one that does not advertise and is not Sill.app itself).")
        }
    }
}
