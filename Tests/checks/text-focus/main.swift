import Foundation

var checks = 0
var failures = 0
func check(_ ok: Bool, _ name: String) {
    checks += 1
    if !ok { failures += 1 }
    print("\(ok ? "ok" : "FAIL"): \(name)")
}
let none = TextFocus(editable: false)
let text = TextFocus(editable: true)
let secure = TextFocus(editable: true, secure: true)
func focus(_ role: String?, _ subrole: String? = nil, settable: Bool = false,
           editable: Bool? = nil, belongs: Bool = true) -> TextFocus {
    TextFocusPolicy.focused(role: role, subrole: subrole, valueSettable: settable,
                            axEditable: editable, belongsToSource: belongs)
}
for role in ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"] {
    check(focus(role, settable: true) == text, "\(role) with a settable value is editable without optional AXEditable")
    check(focus(role, editable: true) == text, "\(role) saying AXEditable is editable though its value is not settable")
    check(focus(role) == none, "\(role) whose value cannot be set is read-only")
    check(focus(role, settable: true, editable: false) == none, "\(role) saying AXEditable false is read-only")
    check(focus(role, settable: true, belongs: false) == none, "\(role) in another app is none")
}
check(focus("AXGroup", "AXSearchField", settable: true) == text, "search subrole is editable")
check(focus(nil, "AXSecureTextField", settable: true) == secure, "secure subrole forces editable")
check(focus("AXTextField", "AXSecureTextField", settable: true) == secure, "secure text field")
check(focus("AXTextField", "AXSecureTextField") == none, "a read-only secure field is neither editable nor secure")
check(focus(nil, "AXSecureTextField", settable: true, belongs: false) == none, "other-app secure field is neither editable nor secure")
for role in ["AXButton", "AXGroup", "AXStaticText", "AXWebArea", "future-role"] {
    check(focus(role) == none, "\(role) alone is none")
    check(focus(role, settable: true) == none, "\(role) settable without AXEditable is none")
    check(focus(role, settable: true, editable: false) == none, "\(role) settable but not editable")
    check(focus(role, editable: true) == none, "\(role) editable but not settable")
    check(focus(role, settable: true, editable: true) == text, "\(role) settable and editable")
    check(focus(role, settable: true, editable: true, belongs: false) == none, "generic field in another app is none")
}
check(focus(nil) == none, "missing focus metadata")
for generation: Int? in [nil, -1, 0, 1, 2, Int.max] {
    check(TextFocusPolicy.takesTextFocus(Hello(textFocus: generation)) == ((generation ?? 0) >= 1),
          "opt-in \(generation.map(String.init) ?? "nil")")
}
var d = TextFocusDebouncer()
check(d.remaining(at: 0) == nil, "no pending observation")
check(d.sample(none, at: 0) == nil, "baseline waits")
check(d.sample(none, at: 0.119) == nil, "119 ms is too early")
check(d.sample(none, at: 0.120) == none, "120 ms sends baseline")
check(d.sample(none, at: 10) == nil && d.remaining(at: 10) == nil, "unchanged baseline never repeats")
check(d.sample(text, at: 11) == nil, "new text waits")
check(d.sample(secure, at: 11.1) == nil, "secure change restarts stability")
check(d.sample(secure, at: 11.21) == nil, "old deadline does not send new candidate")
check(d.sample(secure, at: 11.221) == secure, "secure candidate settles")
check(d.sample(secure, at: 12) == nil, "duplicate secure is silent")
check(d.sample(text, at: 13) == nil, "secure-only change waits")
check(d.sample(text, at: 13.121) == text, "secure-only change sends")
check(d.sample(none, at: 14) == nil, "focus loss waits")
check(d.sample(text, at: 14.05) == nil, "transient focus loss cancelled")
check(d.sample(text, at: 15) == nil && d.remaining(at: 15) == nil, "return to last state is silent")
check(d.sample(none, at: 16) == nil, "second loss waits")
check(d.sample(none, at: 16.121) == none, "stable focus loss sends none")
d = TextFocusDebouncer()
check(d.sample(none, at: 20) == nil && d.sample(none, at: 20.121) == none, "new lifetime resends baseline after withholding")
print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
