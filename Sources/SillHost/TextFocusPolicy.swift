import StreamProtocol

/// Accessibility's text-entry rules, without AppKit or AX, so the wire decision is checked alone.
enum TextFocusPolicy {
    static func focused(role: String?, subrole: String?, valueSettable: Bool,
                        axEditable: Bool?, belongsToSource: Bool) -> TextFocus {
        guard belongsToSource else { return TextFocus(editable: false) }
        let secure = subrole == "AXSecureTextField"
        let textRole = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role ?? "")
        // A text role still has to take text: a read-only field (an aria-readonly input, a read-only
        // NSTextView) keeps its role but says AXEditable false or that its value cannot be set.
        let takesText = axEditable != false && (valueSettable || axEditable == true)
        let editable = takesText && (secure || textRole || subrole == "AXSearchField" || (valueSettable && axEditable == true))
        return TextFocus(editable: editable, secure: secure)
    }

    static func takesTextFocus(_ hello: Hello) -> Bool { (hello.textFocus ?? 0) >= TextFocus.generation }
}

/// Monotonic seconds supplied by the caller. A new observation must remain stable for 120 ms.
/// A fresh lifetime sends its baseline once, including false, to clear a device's pre-lock state.
struct TextFocusDebouncer {
    static let delay = 0.120
    private var candidate: TextFocus?
    private var since = 0.0
    private(set) var lastSent: TextFocus?

    mutating func sample(_ value: TextFocus, at now: Double) -> TextFocus? {
        if candidate != value { candidate = value; since = now }
        guard value != lastSent, now - since >= Self.delay else { return nil }
        lastSent = value
        return value
    }

    func remaining(at now: Double) -> Double? {
        guard candidate != nil, candidate != lastSent else { return nil }
        return max(0, Self.delay - (now - since))
    }
}
