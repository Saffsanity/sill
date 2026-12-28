import SillHostCore

/// Every argument with two dashes that Sill.app's own program takes, all of them for Terminal and the tests: the table its
/// parsing and its `--help` read (CommandLineArguments.swift; `Tests/checks/cli-arguments`). macOS starts Sill with none:
/// Finder, `open`, the login item, an update and Sill's own reopening pass nothing; the run a crash starts ends before this
/// table is read (AfterCrash). What macOS and Xcode may add has one
/// dash (`-psn_…`, `-NSDocumentRevisionsDebugMode YES`, `-AppleLanguages`), as a saved setting for one run has
/// (`-requirePairing NO`, `-SillLogFile PATH`): those, and the words after them, are left alone. An unknown one with two
/// dashes was ignored until 2026-12-26, so `Sill --help` started a second Sill.
enum AppArgument: String, ArgumentName {
    case synthetic = "--synthetic"
    case pairCode = "--pair-code"
    case noQR = "--no-qr"
    case mcp = "--mcp"
    case encoderSelfTest = "--encoder-selftest"
    case menuSelfTest = "--menu-selftest"
    case virtualDisplaySelfTest = "--virtual-display-selftest"

    static let program = "Sill"
    static let about = """
        Usage: Sill [ARGUMENT ...]

        Sill for Mac, started from Terminal. Open it from Applications instead: it needs no arguments.
        """
    static let word: (name: String, help: String)? = nil
    static let leavesSingleDash = true
    static func refusal(words: [String], given: Set<AppArgument>) -> String? { nil }

    var value: ArgumentValue { self == .menuSelfTest ? .optional("APP") { _ in nil } : .none }
    var needs: AppArgument? { self == .noQR ? .pairCode : nil }
    var exits: Bool { self != .synthetic }

    var help: String {
        switch self {
        case .synthetic: "the Desktop is a moving test pattern, never the screen; no device's input is posted"
        case .pairCode: "show a pairing code here, from the Sill that is running (--pair-code --help says more)"
        case .noQR: "with --pair-code: without the QR code"
        case .mcp: "an AI agent's way in: not in this version, so it says so and ends"
        case .encoderSelfTest: "whether the video encoder answers: about 5 s"
        case .menuSelfTest: "the menus a device would get for APP, or for the app in front"
        case .virtualDisplaySelfTest: "make one display of Sill's own and remove it; a rate and a size may follow (60 800x830)"
        }
    }
}
