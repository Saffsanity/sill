import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
p = "Sources/SillHost/TextFocusPolicy.swift"
h = "Sources/SillHost/TextFocusTestHook.swift"
mutants = [
    ("other app leaks", p, "guard belongsToSource else", "guard true else"),
    ("settable alone", p, "valueSettable && axEditable == true", "valueSettable"),
    ("editable alone", p, "valueSettable && axEditable == true", "axEditable == true"),
    ("read-only text role editable", p, "let takesText = axEditable != false && (valueSettable || axEditable == true)", "let takesText = true"),
    ("AXEditable false ignored", p, "let takesText = axEditable != false && ", "let takesText = "),
    ("secure ignored", p, 'subrole == "AXSecureTextField"', 'subrole == "never-secure"'),
    ("old device opted in", p, "(hello.textFocus ?? 0)", "(hello.textFocus ?? 1)"),
    ("future opt-in refused", p, ">= TextFocus.generation", "== TextFocus.generation"),
    ("debounce too short", p, "let delay = 0.120", "let delay = 0.100"),
    ("repeated states sent", p, "guard value != lastSent,", "guard true,"),
    ("candidate does not restart", p, "candidate = value; since = now", "candidate = value; since = 0"),
    # The state of a look.
    ("an editable page missed", p, ' || (role == "AXWebArea" && valueSettable)', ""),
    ("a hung app's silence taken as no field", p, "        case .noAnswer:\n            return nil\n", "        case .noAnswer:\n            return TextFocus(editable: false)\n"),
    ("a silent app always a field", p, "let takes = assumed || look.terminal", "let takes = true"),
    ("a silent terminal none", p, "let takes = assumed || look.terminal", "let takes = assumed"),
    ("secure input alone a field", p, "return TextFocus(editable: takes, secure: takes && look.secureInput)", "return TextFocus(editable: takes || look.secureInput, secure: look.secureInput)"),
    ("Terminal's text read-only", p, '            if look.terminal, e.role == "AXTextArea" { return TextFocus(editable: true, secure: look.secureInput) }\n', ""),
    ("a password at a terminal's prompt is text", p, "return TextFocus(editable: true, secure: look.secureInput) }", "return TextFocus(editable: true) }"),
    ("every element of a terminal's a field", p, 'if look.terminal, e.role == "AXTextArea" {', "if look.terminal {"),
    # A click.
    ("a button in a field is the field", p, "        if controls.contains(role) { return .control }\n        if isField { return .field }\n", "        if isField { return .field }\n        if controls.contains(role) { return .control }\n"),
    ("a link anywhere is no control", p, 'return role == "AXLink" ? .control : .other', "return .other"),
    ("a click on a control counts", p, "        case .control: return false\n", "        case .control: return true\n"),
    ("the app's own word ignored", p, "        case .field: return true\n", "        case .field: break\n"),
    ("a silent app judged at once", p, "guard look.textCursor, last || look.terminal else", "guard look.textCursor else"),
    ("a silent app without the text cursor", p, "guard look.textCursor, last || look.terminal else", "guard last || look.terminal else"),
    ("a large text by its frame alone", p, 'return look.textCursor || (e.role != "AXTextArea" && e.role != "AXWebArea")', "return true"),
    ("a field only with the text cursor", p, 'return look.textCursor || (e.role != "AXTextArea" && e.role != "AXWebArea")', "return look.textCursor"),
    ("any place counts", p, "        guard frame.insetBy(dx: -slop, dy: -slop).contains(click) else { return false }\n", ""),
    ("no finger's width", p, "static let slop: CGFloat = 12", "static let slop: CGFloat = 0"),
    ("a hidden text area without the text cursor", p, "frame.height >= least.height else { return look.textCursor }", "frame.height >= least.height else { return true }"),
    ("a hidden text area by its frame", p, "static let least = CGSize(width: 24, height: 10)", "static let least = CGSize(width: 0, height: 0)"),
    ("the first look at once", p, "static let looks: [Double] = [0.08, 0.16,", "static let looks: [Double] = [0, 0.16,"),
    ("a field for the log", p, "case .element(let e) = look.focus, state(look, assumed: false)?.editable != true else", "case .element(let e) = look.focus else"),
    ("any click for the log", p, "guard look.textCursor, case .element(let e) = look.focus, state", "guard case .element(let e) = look.focus, state"),
    # The clicks.
    ("a drag is a click", p, "hypot(place.x - from.x, place.y - from.y) <= Self.slop else", "true else"),
    ("a click where it was let go", p, "            return from\n", "            return place\n"),
    ("a device that left finishes its click", p, "    mutating func left(_ device: Device) { down[device] = nil }", "    mutating func left(_ device: Device) {}"),
    # The tracker.
    ("a look before the click judges it", p, "if let c = click, c.place == place,", "if let c = click,"),
    ("a look the app cannot have had the click for", p, ", now - c.at >= TextFocusPolicy.looks[0] - 0.001 {", " {"),
    ("the state waits after a tap", p, "let news = debounce.settle(focus)", "let news = false"),
    ("a silent app forgotten at once", p, "if look.focus == .unnamed, !look.terminal { assumed = app }", ""),
    ("a silent app's click elsewhere changes nothing", p, "                click = nil\n                assumed = nil\n", "                click = nil\n"),
    ("a silent app's cursor kept for another app", p, "        if app != assumed { assumed = nil }\n", ""),
    ("a known silent app given its time again", p, "let last = assumed != nil || now", "let last = now"),
    ("a click judged for ever", p, "                click = nil\n                assumed = nil\n", "                assumed = nil\n"),
    ("a device that left is told a tap", p, "    mutating func left(_ device: Device) { if click?.device == device { click = nil } }", "    mutating func left(_ device: Device) {}"),
    ("another source keeps the last one's", p, "        self = Self()\n", "        click = nil\n"),
    ("the log told again and again", p, "        missed = nil\n        if look.focus", "        if look.focus"),
    # The hook.
    ("the hook on a real host", h, "guard synthetic else { return (nil,", "guard true else { return (nil,"),
]
sys.exit(0 if module.mutate("text-focus", mutants, sys.argv[1]) else 1)
