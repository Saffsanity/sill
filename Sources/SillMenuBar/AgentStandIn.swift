import Foundation

/// TEST ONLY: hands that look at nothing and touch nothing. They have made-up windows, and say in the log what they
/// would have done, so the door, the question and every rule can be tried with no screen, no permission and no event
/// (Tests/checks/agent-link, and a bare `SillMenuBar --synthetic` host with SILL_TEST_AGENT_DIR). Sill.app never uses
/// them: until Sill's own hands are written (docs/mcp-plan.md §6, steps 2 and 3) it takes no agent at all.
struct AgentStandIn: AgentHands {
    struct Window { let id: Int, app: String, title: String }
    static let windows = [
        Window(id: 11, app: "com.apple.TextEdit", title: "Shopping"),
        Window(id: 12, app: "com.apple.Passwords", title: "Passwords"),
        Window(id: 13, app: "me.saffer.sill.mac", title: "Settings"),
        Window(id: 14, app: "com.apple.SecurityAgent", title: "Password"),
        Window(id: 15, app: "", title: "Nobody’s"),
    ]
    let log: @Sendable (String) -> Void

    /// The window an element or a view of this stand-in belongs to: its id is "11.ok", "11.password" or "11.view".
    private static func window(_ arguments: [String: Any]) -> (Window, part: String)? {
        if let n = arguments["window"] as? Int { return windows.first { $0.id == n }.map { ($0, "") } }
        guard let id = (arguments["element"] ?? arguments["view"]) as? String, let dot = id.firstIndex(of: "."),
              let w = windows.first(where: { String($0.id) == id[..<dot] }) else { return nil }
        return (w, String(id[id.index(after: dot)...]))
    }

    func perform(_ tool: AgentTools.Name, _ arguments: [String: Any], may: (AgentPolicy.Target?) -> AgentPolicy.Refusal?) -> AgentOutcome {
        func text(_ s: String) -> AgentOutcome { .answered(.init(content: [.text(s)])) }
        if tool == .listWindows {
            // Each window is asked about, and one that may not be seen is in no list.
            let seen = Self.windows.filter { may(.init(app: $0.app)) == nil }
            // The last word on the whole list, with a place that is fine: a lock or a stop meanwhile ends it.
            if let no = may(.init(app: "com.apple.TextEdit")) { return .refused(no) }
            return text(seen.map { "\($0.id) \($0.app) \($0.title)" }.joined(separator: "\n"))
        }
        var target: AgentPolicy.Target?
        if tool == .openApp { target = .init(app: arguments["app"] as? String) }
        else if let (w, part) = Self.window(arguments) { target = .init(app: w.app, passwordField: part == "password") }
        else if arguments["element"] == nil, arguments["view"] == nil, arguments["window"] == nil { target = .init(app: "com.apple.TextEdit") }
        if tool == .wait {
            let end = Date().addingTimeInterval(arguments["seconds"] as? Double ?? 1)
            repeat {
                if let no = may(target) { return .refused(no) }
                Thread.sleep(forTimeInterval: 0.02)
            } while Date() < end
            return text("The picture stopped changing.")
        }
        if let no = may(target) { return .refused(no) }
        switch tool {
        case .look: return .answered(.init(content: [.picture(Data(repeating: 0xA5, count: 200_000), type: "image/jpeg"), .text("view 11.view, 800 x 600")]))
        case .read: return text("11.ok button OK\n11.password password field")
        default:
            log("\(AgentPolicy.Log.start) (stand-in) would \(tool.rawValue)")
            return text("Done.")
        }
    }
}
