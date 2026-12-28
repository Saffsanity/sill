import Foundation
import SillHostCore

/// Where AgentLink meets the app (docs/mcp-plan.md, issue #479): whether this program takes AI agents at all, and what
/// it reads of this Mac for their rules.
///
/// TEST ONLY so far. Sill.app takes no agent: it opens no socket, and its `--mcp` says so and ends, because what a
/// person must see first (the switch, the question, Stop) and Sill's own hands are not written yet. The bare
/// SillMenuBar binary does, on a test host (`--synthetic`) and with SILL_TEST_AGENT_DIR=<a folder of this user's> only,
/// and then with hands that touch nothing (AgentStandIn). SILL_TEST_AGENT_ANSWER is what the person answers: allow,
/// look, no, or anything else for no answer.
enum AgentHost {
    private static func variable(_ name: String) -> String? {
        guard !AppModel.bundled, let v = ProcessInfo.processInfo.environment[name], !v.isEmpty else { return nil }
        return v
    }

    /// The socket's folder, nil where this program has none.
    private static var folder: URL? { variable("SILL_TEST_AGENT_DIR").map { URL(fileURLWithPath: $0, isDirectory: true) } }

    /// `Sill --mcp`: runs until its input ends; otherwise returns at once and the app starts.
    static func runIfAsked(_ arguments: [String] = CommandLine.arguments) {
        guard AgentPolicy.mode(arguments) == .serve else { return }
        guard let folder else {
            FileHandle.standardError.write(Data((AgentPolicy.notHere + "\n").utf8))
            exit(1)
        }
        AgentCommand(folder: folder, version: AppModel.version).run()
    }

    /// TEST ONLY: this is the gate's own host (Scripts/agent-check), which has no icon in the menu bar.
    static var isGate: Bool { CommandLine.arguments.contains("--synthetic") && folder != nil }

    /// The running Sill's end, nil where it takes no agents.
    @MainActor
    static func server(for model: AppModel) -> AgentServer? {
        guard isGate, let folder else { return nil }
        let answer: AgentPolicy.Consent? = switch variable("SILL_TEST_AGENT_ANSWER") {
        case "allow": .allowed
        case "look": .lookOnly
        case "no": .declined
        default: nil
        }
        let log: @Sendable (String) -> Void = { print($0) }
        return AgentServer(folder: folder, around: .init(
            conditions: { [weak model] in conditions(model) },
            ask: { _, reply in if let answer { reply(answer) }; return {} },
            hands: AgentStandIn(log: log), log: log))
    }

    /// This Mac now. The lock is SessionLock's gate, which has a lock the moment a witness says so, after a look of its own
    /// each time: with no device connected nothing else looks once a second. The dark is the host's own word, on the main
    /// actor. A main thread that does not answer holds the agent up, and nothing is done. Never on the main thread.
    private static func conditions(_ model: AppModel?) -> AgentPolicy.Conditions {
        let dark: Bool? = DispatchQueue.main.sync { MainActor.assumeIsolated { model?.coordinator?.status.snapshot.privacyDark } }
        guard let dark else { return .nothingAllowed }
        // Read last: nothing waits between it and the step.
        return .init(switchOn: true, unlocked: SessionLock.shared.unlockedNow(), dark: dark)
    }
}
