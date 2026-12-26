import Foundation

/// What `Sill --mcp` and the running Sill say to each other (docs/mcp-plan.md §2): one JSON object a line. Sill speaks
/// first, a hello that takes the command or says why not. Then the command sends calls and gives calls up, and Sill
/// answers each call by its number. Both ends are the same program, mostly the same build; an end that meets a line it
/// can't read treats it as a call it can't do, never as one it can.
/// Pure: Foundation only, checked with swiftc (Tests/checks/agent-rules).
enum AgentWire {
    /// The longest line Sill takes, and the longest the command does (a picture's).
    static let longestCall = 512 * 1024, longestAnswer = 16 * 1024 * 1024

    enum FromCommand {
        case call(number: Int, tool: AgentTools.Name, arguments: [String: Any], client: String)
        case giveUp(Int)
        /// Its number, when it has one, so that it can be told.
        case unreadable(Int?)
    }

    static func hello(_ refusal: AgentPolicy.Refusal?) -> Data { MCPFront.line(refusal.map { ["refused": $0.rawValue] } ?? ["ready": true]) }

    /// Nil when Sill takes the command, else why not.
    static func readHello(_ line: Data) -> AgentPolicy.Refusal? {
        guard let m = object(line) else { return .notRunning }
        if let r = m["refused"] as? String { return AgentPolicy.Refusal(rawValue: r) ?? .notRunning }
        return m["ready"] as? Bool == true ? nil : .notRunning
    }

    static func call(_ c: MCPFront.Call) -> Data {
        MCPFront.line(["call": c.number, "tool": c.tool.rawValue, "arguments": c.arguments, "client": c.client.name])
    }
    static func giveUp(_ number: Int) -> Data { MCPFront.line(["giveUp": number]) }

    /// Reads a line of the command's, its arguments checked again.
    static func readCall(_ line: Data) -> FromCommand {
        guard let m = object(line) else { return .unreadable(nil) }
        if let n = m["giveUp"] as? Int { return .giveUp(n) }
        guard let n = m["call"] as? Int else { return .unreadable(nil) }
        guard let tool = (m["tool"] as? String).flatMap(AgentTools.Name.init), let arguments = m["arguments"] as? [String: Any],
              AgentTools.problem(tool, arguments) == nil else { return .unreadable(n) }
        return .call(number: n, tool: tool, arguments: arguments, client: m["client"] as? String ?? "")
    }

    static func answer(_ number: Int, _ a: MCPFront.Answer) -> Data {
        MCPFront.line(["answer": number, "error": a.isError, "content": a.content.map { c -> [String: Any] in
            switch c {
            case .text(let t): ["text": t]
            case .picture(let d, let type): ["picture": d.base64EncodedString(), "type": type]
            }
        }])
    }

    static func readAnswer(_ line: Data) -> (number: Int, answer: MCPFront.Answer)? {
        guard let m = object(line), let n = m["answer"] as? Int, let isError = m["error"] as? Bool, let items = m["content"] as? [[String: Any]] else { return nil }
        var content: [MCPFront.Content] = []
        for i in items {
            if let t = i["text"] as? String { content.append(.text(t)); continue }
            guard let p = i["picture"] as? String, let d = Data(base64Encoded: p), let type = i["type"] as? String else { return nil }
            content.append(.picture(d, type: type))
        }
        return (n, MCPFront.Answer(content: content, isError: isError))
    }

    private static func object(_ line: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] }
}
