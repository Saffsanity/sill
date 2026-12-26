import Foundation

// Checks AgentPolicy, AgentTools, MCPFront and AgentWire (Sources/SillMenuBar): see README.md. Both ends running for
// real are Tests/checks/agent-link's.

typealias P = AgentPolicy
typealias T = AgentTools
var failures = 0, checks = 0
func check(_ what: String, _ ok: Bool, _ got: @autoclosure () -> String = "") {
    checks += 1
    if ok { print("ok: \(what)") } else { failures += 1; print("FAIL: \(what) \(got())") }
}
func check<V: Equatable>(_ what: String, _ got: V, _ want: V) { check(what, got == want, "got \(got), want \(want)") }

// MARK: The rules

let fine = P.Conditions(switchOn: true, unlocked: true, dark: false)
let edit = P.Target(app: "com.apple.TextEdit")

check("let in", P.admit(sameUser: true, isSill: true, conditions: fine, busy: false), nil)
check("another user", P.admit(sameUser: false, isSill: true, conditions: fine, busy: false), .notSill)
check("another program, whatever else is so", P.admit(sameUser: true, isSill: false, conditions: .nothingAllowed, busy: true), .notSill)
check("the switch off", P.admit(sameUser: true, isSill: true, conditions: .init(switchOn: false, unlocked: true, dark: false), busy: false), .off)
check("a second agent", P.admit(sameUser: true, isSill: true, conditions: fine, busy: true), .busy)

let lookers: Set<T.Name> = [.listWindows, .look, .read, .wait]
for t in T.Name.allCases {
    let n = t.rawValue
    check("\(n): only looks", T.onlyLooks(t), lookers.contains(t))
    // Whatever the person said, and wherever it lands.
    for consent in [P.Consent.notAsked, .allowed, .lookOnly, .declined] {
        func both(_ stopped: Bool, _ c: P.Conditions) -> [P.Refusal?] {
            [P.before(t, consent: consent, stopped: stopped, conditions: c),
             P.mayTouch(t, consent: consent, stopped: stopped, conditions: c, target: edit),
             P.mayTell(consent: consent, stopped: stopped, conditions: c, tool: t)]
        }
        check("\(n), \(consent): off", both(false, .init(switchOn: false, unlocked: true, dark: false)), [.off, .off, .off])
        check("\(n), \(consent): locked", both(false, .init(switchOn: true, unlocked: false, dark: false)), [.locked, .locked, .locked])
        check("\(n), \(consent): dark", both(false, .init(switchOn: true, unlocked: true, dark: true)), [.dark, .dark, .dark])
        check("\(n), \(consent): stopped", both(true, fine), [.stopped, .stopped, .stopped])
    }
    check("\(n): before the question", P.before(t, consent: .notAsked, stopped: false, conditions: fine), nil)
    check("\(n): touches nothing before the answer", P.mayTouch(t, consent: .notAsked, stopped: false, conditions: fine, target: edit), .declined)
    check("\(n): declined", P.before(t, consent: .declined, stopped: false, conditions: fine), .declined)
    check("\(n): look only", P.before(t, consent: .lookOnly, stopped: false, conditions: fine), lookers.contains(t) ? nil : .lookOnly)
    func at(_ target: P.Target?) -> P.Refusal? { P.mayTouch(t, consent: .allowed, stopped: false, conditions: fine, target: target) }
    check("\(n): an ordinary app", at(edit), nil)
    check("\(n): nowhere known", at(nil), .unknownPlace)
    check("\(n): an app with no identifier", at(.init(app: nil)), .unknownPlace)
    check("\(n): an app with an empty identifier", at(.init(app: "")), .unknownPlace)
    check("\(n): this very process", at(.init(app: nil, isSill: true)), .sill)
    check("\(n): Sill, in any case", at(.init(app: "Me.Saffer.Sill.Mac")), .sill)
    check("\(n): Passwords", at(.init(app: "com.apple.Passwords")), .passwords)
    check("\(n): Passwords' menu bar item", at(.init(app: "com.apple.Passwords.MenuBarExtra")), .passwords)
    check("\(n): Keychain Access", at(.init(app: "com.apple.keychainaccess")), .passwords)
    for app in ["com.apple.SecurityAgent", "com.apple.LocalAuthentication.UIAgent", "com.apple.UserNotificationCenter",
                "com.apple.accessibility.universalAccessAuthWarn", "com.apple.loginwindow"] {
        check("\(n): \(app)", at(.init(app: app)), lookers.contains(t) ? nil : .securityQuestion)
    }
    let types = t == .type || t == .press
    check("\(n): a password field", at(.init(app: "com.apple.Safari", passwordField: true)), types ? .passwordField : nil)
    check("\(n): secure input", at(.init(app: "com.apple.Safari", secureInput: true)), types ? .passwordField : nil)
}
check("an app that only begins alike is not Sill", P.isSill("me.saffer.sillier"), false)
check("nor Passwords", P.isPasswords("com.apple.passwordsafe"), false)

check("allow", P.answered(.allowed).consent, .allowed)
check("allow: no refusal", P.answered(.allowed).refusal, nil)
check("look only", P.answered(.lookOnly).consent, .lookOnly)
check("look only: no refusal", P.answered(.lookOnly).refusal, nil)
check("don't allow", P.answered(.declined).consent, .declined)
check("don't allow: refused", P.answered(.declined).refusal, .declined)
check("no answer: refused", P.answered(nil).refusal, .noAnswer)
check("no answer: may be asked again later", P.answered(nil).consent, .notAsked)
check("asked at first", P.mayAsk(lastNo: nil, now: 5), true)
check("not within a minute of a no", P.mayAsk(lastNo: 5, now: 64.9), false)
check("after it, yes", P.mayAsk(lastNo: 5, now: 65), true)
check("45 seconds to answer", P.answerWait, 45)
check("the command outwaits the question and the longest wait", P.replyWait > P.answerWait + T.longestWait)

var pace = P.Pace()
check("ten steps in a second", (0..<10).allSatisfy { _ in pace.take(.click, now: 100) })
check("not eleven", pace.take(.click, now: 100.99), false)
check("again a second later", pace.take(.click, now: 101))
var pictures = P.Pace()
check("three pictures in a second", (0..<3).allSatisfy { _ in pictures.take(.look, now: 100) })
check("not four", pictures.take(.look, now: 100.5), false)
check("but a click", pictures.take(.click, now: 100.5))

check("every refusal says something, each its own", Set(P.Refusal.allCases.map(\.sentence)).count, P.Refusal.allCases.count)
check("a refused way in ends the connection", P.Refusal.allCases.filter(\.ends), [.off, .notSill, .busy, .starting, .notRunning])

typealias L = P.Log
check("a name is cut to one harmless line", L.name("Good\nAI agents: “x”: done\u{1B}[31m"), "“GoodAI agents x done31m”")
check("a long name is cut", L.name(String(repeating: "a", count: 99)).count, 42)
check("no name", L.name("\n"), "an app that gives no name")
check("a step", L.step(.type, letters: 5, app: "com.apple.TextEdit", refusal: nil, failed: false, pid: 7), "AI agents: pid 7: type (5 characters) in com.apple.TextEdit: done")
check("a refused step", L.step(.click, letters: nil, app: nil, refusal: .locked, failed: true, pid: 7), "AI agents: pid 7: click: refused, locked")
check("a step that could not", L.step(.menu, letters: nil, app: "a.b", refusal: nil, failed: true, pid: 7), "AI agents: pid 7: menu in a.b: could not")
check("the answers", [L.answer(.allowed, nil, pid: 1), L.answer(.lookOnly, nil, pid: 1), L.answer(.declined, .declined, pid: 1), L.answer(.notAsked, .noAnswer, pid: 1)],
      ["AI agents: pid 1: allowed", "AI agents: pid 1: may look only", "AI agents: pid 1: not allowed", "AI agents: pid 1: no answer, so not allowed"])

check("--mcp is the command", P.mode(["Sill", "--mcp"]), .serve)
check("without it the app", P.mode(["Sill"]), .app)
check("the program's own name is no flag", P.mode(["--mcp"]), .app)

// MARK: The tools

check("eleven tools, each once", Set(T.all.map(\.name)).count == 11 && T.all.count == 11)
let valid = T.schemas.allSatisfy { JSONSerialization.isValidJSONObject($0) }
check("the schemas are JSON", valid)
for s in T.schemas {
    let input = s["inputSchema"] as! [String: Any], name = s["name"] as! String
    let props = input["properties"] as? [String: [String: Any]] ?? [:]
    check("\(name): an object that takes nothing else", input["type"] as? String == "object" && input["additionalProperties"] as? Bool == false)
    check("\(name): what is required exists", (input["required"] as? [String] ?? []).allSatisfy { props[$0] != nil })
    check("\(name): everything is described", props.values.allSatisfy { !(($0["description"] as? String) ?? "").isEmpty && $0["type"] != nil })
    check("\(name): says whether it only looks", (s["annotations"] as? [String: Any])?["readOnlyHint"] as? Bool, lookers.contains(T.Name(rawValue: name)!))
}
/// The problem with arguments as they come off a line.
func problem(_ t: T.Name, _ json: String) -> String? { T.problem(t, try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]) }
let right: [(T.Name, String)] = [
    (.listWindows, "{}"), (.look, "{}"), (.look, #"{"window":4,"region":[0,0,10,10],"fine":true}"#), (.read, #"{"window":4,"find":"OK"}"#),
    (.wait, #"{"seconds":30}"#), (.wait, #"{"seconds":0}"#), (.click, #"{"element":"e1"}"#),
    (.click, #"{"view":"v1","x":0,"y":2.5,"button":"right","count":2,"modifiers":["cmd","shift"]}"#),
    (.drag, #"{"view":"v","x":1,"y":1,"to_x":2,"to_y":2}"#), (.scroll, #"{"view":"v","x":1,"y":1,"direction":"down","pages":0.5}"#),
    (.type, #"{"text":"a\nb\tc é 日本 👩‍👩‍👧"}"#), (.press, #"{"keys":"cmd+shift+t"}"#), (.press, #"{"keys":"Return"}"#), (.press, #"{"keys":"cmd+plus"}"#),
    (.menu, #"{"path":["File","Export…"]}"#), (.openApp, #"{"app":"TextEdit"}"#),
]
for (t, json) in right { check("\(t.rawValue) takes \(json)", problem(t, json), nil) }
let wrong: [(T.Name, String, String)] = [
    (.listWindows, #"{"a":1}"#, "list_windows takes no arguments."),
    (.read, "{}", "read needs window."),
    (.read, #"{"window":4,"secret words":1}"#, "read takes only window, find."),
    (.read, #"{"window":"4"}"#, "window must be a whole number from 1 to 4294967295."),
    (.read, #"{"window":0}"#, "window must be a whole number from 1 to 4294967295."),
    (.read, #"{"window":1.5}"#, "window must be a whole number from 1 to 4294967295."),
    (.read, #"{"window":true}"#, "window must be a whole number from 1 to 4294967295."),
    (.read, #"{"window":1e300}"#, "window must be a whole number from 1 to 4294967295."),
    (.look, #"{"fine":1}"#, "fine must be true or false."),
    (.look, #"{"region":[0,0,10]}"#, "region must be 4 numbers from 0 to 10000."),
    (.look, #"{"region":[0,0,10,-1]}"#, "region must be 4 numbers from 0 to 10000."),
    (.look, #"{"region":[0,0,0,5]}"#, "region needs a width and height of at least 1."),
    (.wait, #"{"seconds":31}"#, "seconds must be a number from 0 to 30."),
    (.click, "{}", "Give click an element, or view with x and y."),
    (.click, #"{"view":"v","x":1}"#, "Give click an element, or view with x and y."),
    (.click, #"{"element":"e","x":1}"#, "Give click either element, or view with x and y, not both."),
    (.click, #"{"element":"e","button":"middle"}"#, "button must be one of left, right."),
    (.click, #"{"element":"e","count":4}"#, "count must be a whole number from 1 to 3."),
    (.click, #"{"element":"e","modifiers":["cmd","cmd"]}"#, "modifiers must be a list of cmd, shift, option, control."),
    (.click, #"{"element":""}"#, "element must be text of 1 to 64 characters."),
    (.click, #"{"view":"v","x":1,"y":-1}"#, "y must be a number from 0 to 10000."),
    (.scroll, #"{"view":"v","x":1,"y":1,"direction":"down","pages":9}"#, "pages must be a number from 0.1 to 5."),
    (.type, #"{"text":""}"#, "text must be text of 1 to 4000 characters."),
    (.type, "{\"text\":\"\(String(repeating: "a", count: 4001))\"}", "text must be text of 1 to 4000 characters."),
    (.type, #"{"text":"a\u001b[31m"}"#, "text can hold line breaks and tabs, but no other control characters."),
    (.menu, #"{"path":[]}"#, "path must be a list of 1 to 8 texts."),
    (.menu, #"{"path":["File",3]}"#, "path must be a list of 1 to 8 texts."),
]
for (t, json, want) in wrong { check("\(t.rawValue) refuses \(json.prefix(60))", problem(t, json), want) }
for keys in ["", "+", "cmd+", "cmd", "hyper+a", "cmd+cmd+a", "a+cmd", "ab", "é", " "] {
    check("press refuses “\(keys)”", T.problem(.press, ["keys": keys]) != nil)
}
check("keys: in one order, lower case", T.Keys("Shift+CMD+T"), T.Keys("cmd+shift+t"))
check("keys: held and pressed", T.Keys("option+f5").map { $0.modifiers + [$0.key] }, ["option", "f5"])

// MARK: The protocol

let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{},"io.modelcontextprotocol/clientInfo":{"name":"App","version":"3"}}"#
var front = MCPFront(version: "9.9")
/// What a line gets back, as JSON; "call", "give up" and "nothing" for the others.
func send(_ line: String) -> [String: Any] {
    switch front.take(Data(line.utf8)) {
    case .nothing: return ["step": "nothing"]
    case .giveUp(let n): return ["step": "give up", "number": n]
    case .call(let c): return ["step": "call", "number": c.number, "tool": c.tool.rawValue, "client": c.client.name, "arguments": c.arguments]
    case .say(let d):
        check("one line", d.filter { $0 == 0x0A }.count == 1 && d.last == 0x0A)
        return (try! JSONSerialization.jsonObject(with: d)) as! [String: Any]
    }
}
func code(_ m: [String: Any]) -> Int? { (m["error"] as? [String: Any])?["code"] as? Int }
func result(_ m: [String: Any]) -> [String: Any] { m["result"] as? [String: Any] ?? [:] }

check("not JSON", code(send("{nope")), -32700)
check("not JSON: no id", send("{nope")["id"] == nil)
check("several messages in a line", code(send("[]")), -32600)
check("no method", code(send(#"{"jsonrpc":"2.0","id":1}"#)), -32600)
check("no version of JSON-RPC", code(send(#"{"id":1,"method":"ping"}"#)), -32600)
for id in ["null", "true", "1.5", "{}"] { check("an id of \(id)", code(send("{\"jsonrpc\":\"2.0\",\"id\":\(id),\"method\":\"ping\"}")), -32600) }
check("an answer to nothing", send(#"{"jsonrpc":"2.0","id":1,"result":{}}"#)["step"] as? String, "nothing")
check("a notification", send(#"{"jsonrpc":"2.0","method":"tools/list"}"#)["step"] as? String, "nothing")
check("before any version", code(send(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#)), -32602)
check("a call before any version", code(send(#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_windows"}}"#)), -32602)
check("params that are no object", code(send(#"{"jsonrpc":"2.0","id":1,"method":"ping","params":[]}"#)), -32602)

let discovered = send("{\"jsonrpc\":\"2.0\",\"id\":\"d\",\"method\":\"server/discover\",\"params\":{\(meta)}}")
check("discover: its id", discovered["id"] as? String, "d")
check("discover: complete", result(discovered)["resultType"] as? String, "complete")
check("discover: the versions", result(discovered)["supportedVersions"] as? [String], ["2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"])
check("discover: tools", (result(discovered)["capabilities"] as? [String: Any])?["tools"] != nil)
check("discover: how long it holds, and for whom", result(discovered)["ttlMs"] as? Int == 300_000 && result(discovered)["cacheScope"] as? String == "private")
check("discover: who", ((result(discovered)["_meta"] as? [String: Any])?["io.modelcontextprotocol/serverInfo"] as? [String: Any])?["version"] as? String, "9.9")
let future = send(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2030-01-01","io.modelcontextprotocol/clientCapabilities":{}}}}"#)
check("a version not known", code(future), -32022)
let data = (future["error"] as? [String: Any])?["data"] as? [String: Any]
check("and which are", (data?["supported"] as? [String])?.first == "2026-07-28" && data?["requested"] as? String == "2030-01-01")
check("no capabilities said", code(send(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}"#)), -32602)
let listed = result(send("{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\",\"params\":{\(meta)}}"))
check("tools/list, now", (listed["tools"] as? [Any])?.count == 11 && listed["resultType"] as? String == "complete" && listed["ttlMs"] != nil && listed["cacheScope"] != nil)
check("no initialize in this era", code(send("{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"initialize\",\"params\":{\(meta)}}")), -32601)
check("no ping either", code(send("{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"ping\",\"params\":{\(meta)}}")), -32601)
check("a method not known", code(send("{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"resources/list\",\"params\":{\(meta)}}")), -32601)
func toolCall(_ id: String, _ rest: String) -> [String: Any] { send("{\"jsonrpc\":\"2.0\",\"id\":\(id),\"method\":\"tools/call\",\"params\":{\(meta),\(rest)}}") }
check("a tool not known", code(toolCall("3", #""name":"shell""#)), -32602)
check("arguments that are no object", code(toolCall("3", #""name":"look","arguments":[1]"#)), -32602)
let mistaken = toolCall("3", #""name":"read","arguments":{}"#)
check("the model's mistake is a result it can read", result(mistaken)["isError"] as? Bool, true)
check("and says what", ((result(mistaken)["content"] as? [[String: Any]])?.first)?["text"] as? String, "read needs window.")

let one = toolCall("3", #""name":"read","arguments":{"window":4}"#)
check("a call", one["step"] as? String == "call" && one["tool"] as? String == "read" && one["client"] as? String == "App")
check("with its arguments", (one["arguments"] as? [String: Any])?["window"] as? Int, 4)
check("the same id twice at once", code(toolCall("3", #""name":"look""#)), -32600)
let text = toolCall("\"3\"", #""name":"look""#)
check("3 and \"3\" are two ids", text["step"] as? String, "call")
func said(_ d: Data?) -> [String: Any]? { d.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } }
let done = said(front.finish(one["number"] as! Int, .init(content: [.text("two\nlines"), .picture(Data([1, 2, 3]), type: "image/jpeg")])))
check("its answer has its id", done?["id"] as? Int, 3)
let content = result(done ?? [:])["content"] as? [[String: Any]]
check("text and picture", content?[0]["text"] as? String == "two\nlines" && content?[1]["type"] as? String == "image" && content?[1]["data"] as? String == "AQID" && content?[1]["mimeType"] as? String == "image/jpeg")
check("no error, complete", result(done ?? [:])["isError"] as? Bool == false && result(done ?? [:])["resultType"] as? String == "complete")
check("answered once", front.finish(one["number"] as! Int, .error("x")) == nil)
let givenUp = send(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":"3"}}"#)
check("given up: Sill is told", givenUp["step"] as? String == "give up" && givenUp["number"] as? Int == text["number"] as? Int)
check("and it is never answered", front.finish(text["number"] as! Int, .error("x")) == nil)
check("giving up what isn't there", send(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":99}}"#)["step"] as? String, "nothing")
let many = (0..<17).map { toolCall("\(100 + $0)", #""name":"look""#) }
check("sixteen wait at once", many.filter { $0["step"] as? String == "call" }.count, 16)
check("the next is told to slow down", result(many[16])["isError"] as? Bool, true)

front = MCPFront(version: "9.9")
func initialize(_ v: String) -> [String: Any] {
    result(send("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"\(v)\",\"capabilities\":{},\"clientInfo\":{\"name\":\"Old\",\"version\":\"1\"}}}"))
}
for v in MCPFront.legacy { check("initialize with \(v)", initialize(v)["protocolVersion"] as? String, v) }
let old = initialize("1999-01-01")
check("one not known gets the newest of that era", old["protocolVersion"] as? String, "2025-11-25")
check("it says who and what", (old["serverInfo"] as? [String: Any])?["name"] as? String == "Sill" && (old["capabilities"] as? [String: Any])?["tools"] != nil && old["resultType"] == nil)
check("ping", send(#"{"jsonrpc":"2.0","id":2,"method":"ping"}"#)["result"] != nil)
let oldList = result(send(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
check("tools/list, then: nothing of the new era in it", (oldList["tools"] as? [Any])?.count == 11 && oldList["resultType"] == nil && oldList["ttlMs"] == nil)
check("no discover then", code(send(#"{"jsonrpc":"2.0","id":2,"method":"server/discover"}"#)), -32601)
let oldCall = send(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_windows"}}"#)
check("a call then, arguments left out", oldCall["step"] as? String == "call" && oldCall["client"] as? String == "Old")
check("and its answer", result(said(front.finish(oldCall["number"] as! Int, .error("no"))) ?? [:])["resultType"] == nil)

// MARK: Between the command and Sill

check("a hello that takes it", AgentWire.readHello(AgentWire.hello(nil)), nil)
for r in P.Refusal.allCases { check("a hello that says \(r)", AgentWire.readHello(AgentWire.hello(r)), r) }
for bad in ["", "{}", "[]", #"{"ready":false}"#, #"{"refused":"later"}"#] { check("a hello of “\(bad)” is no", AgentWire.readHello(Data(bad.utf8)), .notRunning) }
func readBack(_ d: Data) -> String {
    switch AgentWire.readCall(d) {
    case .call(let n, let t, let a, let c): "call \(n) \(t.rawValue) \(a.keys.sorted()) \(c)"
    case .giveUp(let n): "give up \(n)"
    case .unreadable(let n): "unreadable \(n.map(String.init) ?? "-")"
    }
}
check("a call there and back", readBack(AgentWire.call(.init(number: 7, tool: .read, arguments: ["window": 4], client: .init(name: "App", version: "1")))), "call 7 read [\"window\"] App")
check("giving up", readBack(AgentWire.giveUp(7)), "give up 7")
check("arguments are checked again", readBack(Data(#"{"call":7,"tool":"read","arguments":{}}"#.utf8)), "unreadable 7")
check("a tool not known", readBack(Data(#"{"call":7,"tool":"shell","arguments":{}}"#.utf8)), "unreadable 7")
check("nonsense", readBack(Data("x".utf8)), "unreadable -")
let a = MCPFront.Answer(content: [.picture(Data([9, 8]), type: "image/jpeg"), .text("view")], isError: true)
check("an answer there and back", AgentWire.readAnswer(AgentWire.answer(7, a))?.answer, a)
check("with its number", AgentWire.readAnswer(AgentWire.answer(7, a))?.number, 7)
check("half an answer is none", AgentWire.readAnswer(Data(#"{"answer":7,"error":false,"content":[{"picture":"AQID"}]}"#.utf8)) == nil)

print("agent-rules: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
