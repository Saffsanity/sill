import Foundation

/// The tools an AI agent gets from Sill for Mac (docs/mcp-plan.md §4, issue #479): each one's name, what it says to the
/// model, its arguments, and whether what a call sends is right. One list makes both the JSON Schema `tools/list`
/// gives and the check of a call's arguments, so the two cannot differ. Sill checks a call again on its own end: the
/// command that passed it on is not believed.
/// Pure: Foundation only, checked with swiftc (Tests/checks/agent-rules).
enum AgentTools {
    enum Name: String, CaseIterable, Sendable {
        case listWindows = "list_windows", look, read, wait, click, drag, scroll, type, press, menu, openApp = "open_app"
    }

    /// Whether a tool only looks, so Look Only allows it.
    static func onlyLooks(_ name: Name) -> Bool {
        switch name {
        case .listWindows, .look, .read, .wait: true
        case .click, .drag, .scroll, .type, .press, .menu, .openApp: false
        }
    }

    // MARK: Arguments

    enum Kind: Equatable, Sendable {
        /// Text of 1 to `most` characters.
        case text(most: Int)
        case choice([String])
        case whole(ClosedRange<Int>)
        case number(ClosedRange<Double>)
        case yesNo
        /// A list of texts, 1 to `most` of them.
        case texts(most: Int)
        case choices([String])
        case numbers(count: Int)
    }

    struct Argument: Equatable, Sendable {
        let name: String
        let kind: Kind
        let about: String
        var required = false
    }

    struct Tool: Equatable, Sendable {
        let name: Name
        let about: String
        let arguments: [Argument]
    }

    /// The most characters `type` takes in one call.
    static let longestText = 4_000
    /// The longest `wait`, in seconds.
    static let longestWait: Double = 30
    /// A pixel of a picture: `look` sends none larger (docs/mcp-plan.md §4).
    static let pixels: ClosedRange<Double> = 0...10_000
    private static let ids: ClosedRange<Int> = 1...Int(UInt32.max)

    private static let window = Argument(name: "window", kind: .whole(ids), about: "A window's id from list_windows.")
    private static let element = Argument(name: "element", kind: .text(most: 64), about: "An element's id from read, in place of view, x and y.")
    private static func view(_ required: Bool) -> Argument {
        Argument(name: "view", kind: .text(most: 64), about: "The view the position is in: the id look gave with its picture.", required: required)
    }
    private static func pixel(_ name: String, _ about: String, _ required: Bool) -> Argument {
        Argument(name: name, kind: .number(pixels), about: about, required: required)
    }
    private static let fromLeft = "Pixels from the picture's left edge.", fromTop = "Pixels from the picture's top edge."
    static let modifiers = ["cmd", "shift", "option", "control"]

    /// Every tool, always in this order (the protocol asks for one that stays).
    static let all: [Tool] = [
        Tool(name: .listWindows, about: "The windows open on this Mac: id, app, title, size, and which one is in front. Start here.", arguments: []),
        Tool(name: .look, about: "A picture of one window, or of the whole screen when no window is given. Gives the picture and a view id for click, drag and scroll. Use region to see small text.", arguments: [
            window,
            Argument(name: "region", kind: .numbers(count: 4), about: "Only this part, larger: x, y, width and height in the last picture's pixels."),
            Argument(name: "fine", kind: .yesNo, about: "A larger picture. Costs about three times as much."),
        ]),
        Tool(name: .read, about: "A window's controls and text, each with an id that click and type take. Cheaper and surer than a picture where the app describes them.", arguments: [
            Argument(name: window.name, kind: window.kind, about: window.about, required: true),
            Argument(name: "find", kind: .text(most: 200), about: "Only what contains this text."),
        ]),
        Tool(name: .wait, about: "Wait until a window's picture stops changing, or for some seconds.", arguments: [
            window,
            Argument(name: "seconds", kind: .number(0...longestWait), about: "At most this long."),
        ]),
        Tool(name: .click, about: "Click in a window. Give element, or view with x and y.", arguments: [
            element, view(false), pixel("x", fromLeft, false), pixel("y", fromTop, false),
            Argument(name: "button", kind: .choice(["left", "right"]), about: "left unless given."),
            Argument(name: "count", kind: .whole(1...3), about: "2 for a double click, 3 for a triple click."),
            Argument(name: "modifiers", kind: .choices(modifiers), about: "Keys held meanwhile."),
        ]),
        Tool(name: .drag, about: "Press at one place, move, and let go at another.", arguments: [
            view(true), pixel("x", fromLeft, true), pixel("y", fromTop, true),
            pixel("to_x", fromLeft, true), pixel("to_y", fromTop, true),
        ]),
        Tool(name: .scroll, about: "Scroll at a place.", arguments: [
            view(true), pixel("x", fromLeft, true), pixel("y", fromTop, true),
            Argument(name: "direction", kind: .choice(["up", "down", "left", "right"]), about: "Which way.", required: true),
            Argument(name: "pages", kind: .number(0.1...5), about: "How far, in window heights. 0.8 unless given."),
        ]),
        Tool(name: .type, about: "Type text where the insertion point is, or into element. Never into a password field.", arguments: [
            Argument(name: "text", kind: .text(most: longestText), about: "The text. A line break is a Return.", required: true),
            element,
        ]),
        Tool(name: .press, about: "Press a key or a shortcut, such as return, escape, cmd+s or cmd+shift+t.", arguments: [
            Argument(name: "keys", kind: .text(most: 64), about: "Keys joined with +. The + key itself is plus.", required: true),
        ]),
        Tool(name: .menu, about: "Choose from the front app's menu bar, or, for a path that ends at a menu, get the titles in it.", arguments: [
            Argument(name: "path", kind: .texts(most: 8), about: "Titles from the menu bar down, such as File, then Export as PDF…", required: true),
        ]),
        Tool(name: .openApp, about: "Open an app, or come back to it if it is open.", arguments: [
            Argument(name: "app", kind: .text(most: 200), about: "Its name or bundle identifier.", required: true),
        ]),
    ]

    static func tool(_ name: Name) -> Tool { all.first { $0.name == name }! }

    // MARK: The list for the model

    /// `tools/list`'s array.
    static var schemas: [[String: Any]] { all.map(schema) }

    static func schema(_ tool: Tool) -> [String: Any] {
        var input: [String: Any] = ["type": "object", "additionalProperties": false]
        if !tool.arguments.isEmpty {
            input["properties"] = Dictionary(uniqueKeysWithValues: tool.arguments.map { ($0.name, property($0)) })
        }
        let required = tool.arguments.filter(\.required).map(\.name)
        if !required.isEmpty { input["required"] = required }
        return ["name": tool.name.rawValue, "description": tool.about, "inputSchema": input,
                "annotations": ["readOnlyHint": onlyLooks(tool.name), "openWorldHint": true]]
    }

    private static func property(_ a: Argument) -> [String: Any] {
        var p: [String: Any] = ["description": a.about]
        switch a.kind {
        case .text(let most): p["type"] = "string"; p["minLength"] = 1; p["maxLength"] = most
        case .choice(let of): p["type"] = "string"; p["enum"] = of
        case .whole(let r): p["type"] = "integer"; p["minimum"] = r.lowerBound; p["maximum"] = r.upperBound
        case .number(let r): p["type"] = "number"; p["minimum"] = r.lowerBound; p["maximum"] = r.upperBound
        case .yesNo: p["type"] = "boolean"
        case .texts(let most): p["type"] = "array"; p["items"] = ["type": "string"]; p["minItems"] = 1; p["maxItems"] = most
        case .choices(let of): p["type"] = "array"; p["items"] = ["type": "string", "enum": of]; p["maxItems"] = of.count
        case .numbers(let count): p["type"] = "array"; p["items"] = ["type": "number"]; p["minItems"] = count; p["maxItems"] = count
        }
        return p
    }

    // MARK: A call's arguments

    /// What is wrong with a call's arguments, in one sentence the model can act on, or nil when they are right. It
    /// names an argument only by the tool's own names, never by what was sent.
    static func problem(_ name: Name, _ given: [String: Any]) -> String? {
        let tool = tool(name)
        let known = Set(tool.arguments.map(\.name))
        guard given.keys.allSatisfy(known.contains) else {
            return known.isEmpty ? "\(name.rawValue) takes no arguments."
                : "\(name.rawValue) takes only \(tool.arguments.map(\.name).joined(separator: ", "))."
        }
        for a in tool.arguments {
            guard let value = given[a.name] else {
                if a.required { return "\(name.rawValue) needs \(a.name)." }
                continue
            }
            if let want = wants(a.kind, value) { return "\(a.name) must be \(want)." }
        }
        switch name {
        case .click:
            let place = ["view", "x", "y"].filter { given[$0] != nil }
            if given["element"] != nil {
                if !place.isEmpty { return "Give click either element, or view with x and y, not both." }
            } else if place.count != 3 { return "Give click an element, or view with x and y." }
        case .press:
            if Keys(given["keys"] as? String ?? "") == nil { return "keys must be one key, with cmd, shift, option or control before it, such as cmd+shift+t." }
        case .type:
            if !typable(given["text"] as? String ?? "") { return "text can hold line breaks and tabs, but no other control characters." }
        case .look:
            if let r = given["region"] as? [NSNumber], r[2].doubleValue < 1 || r[3].doubleValue < 1 { return "region needs a width and height of at least 1." }
        default: break
        }
        return nil
    }

    /// What `value` should have been, or nil when it is that.
    private static func wants(_ kind: Kind, _ value: Any) -> String? {
        switch kind {
        case .text(let most):
            guard let s = value as? String, !s.isEmpty, s.count <= most else { return "text of 1 to \(most) characters" }
        case .choice(let of):
            guard let s = value as? String, of.contains(s) else { return "one of \(of.joined(separator: ", "))" }
        case .whole(let r):
            guard let n = number(value), n == n.rounded(), r.contains(whole(n)) else { return "a whole number from \(r.lowerBound) to \(r.upperBound)" }
        case .number(let r):
            guard let n = number(value), r.contains(n) else { return "a number from \(short(r.lowerBound)) to \(short(r.upperBound))" }
        case .yesNo:
            guard let n = value as? NSNumber, isBool(n) else { return "true or false" }
        case .texts(let most):
            guard let a = value as? [String], (1...most).contains(a.count), a.allSatisfy({ !$0.isEmpty && $0.count <= 200 }) else {
                return "a list of 1 to \(most) texts"
            }
        case .choices(let of):
            guard let a = value as? [String], a.allSatisfy(of.contains), Set(a).count == a.count else { return "a list of \(of.joined(separator: ", "))" }
        case .numbers(let count):
            guard let a = value as? [Any], a.count == count, a.allSatisfy({ number($0).map(pixels.contains) ?? false }) else {
                return "\(count) numbers from \(short(pixels.lowerBound)) to \(short(pixels.upperBound))"
            }
        }
        return nil
    }

    private static func isBool(_ n: NSNumber) -> Bool { CFGetTypeID(n) == CFBooleanGetTypeID() }
    private static func number(_ v: Any) -> Double? {
        guard let n = v as? NSNumber, !isBool(n), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }
    private static func whole(_ d: Double) -> Int { Int(exactly: d) ?? -1 }
    private static func short(_ d: Double) -> String { d == d.rounded() ? String(Int(d)) : String(d) }

    static func typable(_ s: String) -> Bool {
        s.unicodeScalars.allSatisfy { $0 == "\n" || $0 == "\t" || $0 == "\r" || $0.properties.generalCategory != .control }
    }

    // MARK: Keys

    /// "cmd+shift+t": the keys held and the one pressed.
    struct Keys: Equatable, Sendable {
        let modifiers: [String]
        let key: String

        static let named = ["return", "escape", "tab", "space", "delete", "forward_delete", "up", "down", "left", "right",
                            "home", "end", "page_up", "page_down", "plus"] + (1...20).map { "f\($0)" }

        /// Nil when it is not modifiers and then one key.
        init?(_ text: String) {
            var parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map(String.init)
            guard let last = parts.popLast(), parts.allSatisfy(AgentTools.modifiers.contains), Set(parts).count == parts.count else { return nil }
            let one = last.count == 1 && last.unicodeScalars.allSatisfy { $0.isASCII && $0.value > 0x20 && $0.value < 0x7F }
            guard one || Self.named.contains(last) else { return nil }
            modifiers = AgentTools.modifiers.filter(parts.contains)
            key = last
        }
    }
}
