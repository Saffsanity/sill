import CoreGraphics
import Foundation

/// TEST ONLY: `SILL_TEST_TEXT_FOCUS`, honoured only by a synthetic host: a made-up app of text fields on the test pattern,
/// in place of this Mac's own, whose focus a test host never reads. The fields, separated by ";", each a kind and its place
/// as fractions of the picture ("field 0.1,0.2,0.4,0.05"), and moves of the cursor the app makes by itself, "@S N" (at S
/// seconds from the start to the Nth field, 0 for none): `SILL_TEST_TEXT_FOCUS='field 0.1,0.1,0.4,0.05;password
/// 0.1,0.3,0.4,0.05;@6 1'`. A click in a field moves the cursor there 0.1 s later, one anywhere else takes it away, as an
/// app does; the rules, the server and the wire are the real ones (Scripts/focus-check/live.py). What a device types goes
/// into the field with the cursor `lag` later, as an app takes its keys, so a checked correction (CaretCheck) has a text to
/// be compared with; "+S word" is typed at the Mac itself, S seconds from the start. Pure.
struct TextFocusTestApp: Equatable {
    static let variable = "SILL_TEST_TEXT_FOCUS"

    enum Kind: String {
        case field, password
        /// A large text.
        case area
        /// A text that takes none.
        case readonly
        /// An app that says nothing of its contents, and shows its text cursor there.
        case silent
        /// A search field; a code editor's text; a field that turns "teh" into "the" by itself at the space after it, as a
        /// Mac app that corrects does.
        case search, code, mends
        /// An address bar: it finishes what is typed as `site` by itself and selects what it added, until something is deleted.
        case completes
    }

    struct Field: Equatable {
        let kind: Kind
        /// Fractions of the picture.
        let place: CGRect
    }

    struct Move: Equatable {
        let at: Double
        let to: Int
    }

    let fields: [Field]
    let moves: [Move]
    /// The picture, in the points its clicks come in.
    let picture: CGRect
    /// The clicks so far: where the cursor goes, and when.
    private var clicked: [Move] = []
    /// What was typed, and when: a click forgets it (another place).
    private var typed: [(at: Double, text: String)] = []
    static let lag = 0.05
    static let site = "hello.example"

    static func == (a: Self, b: Self) -> Bool {
        a.fields == b.fields && a.moves == b.moves && a.picture == b.picture && a.clicked == b.clicked && a.text(at: .infinity) == b.text(at: .infinity)
    }

    mutating func type(_ text: String, at: Double) { typed.append((at, text)) }

    /// What stands before the cursor at `at`.
    func text(at: Double) -> String { written(at: at).text }

    /// And what the field added behind it by itself and selected.
    func written(at: Double) -> (text: String, added: String) {
        let since = clicked.last?.at ?? 0
        var out = "", added = ""
        let kind = cursor(at: at).nonzero.map { fields[$0 - 1].kind }
        for (_, part) in typed.enumerated().sorted(by: { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) })
        where part.at + Self.lag <= at && part.at >= since - 0.1 {
            for c in part.text {
                guard c != "\u{8}" else {
                    if !added.isEmpty { added = "" } else if !out.isEmpty { out.removeLast() }
                    continue
                }
                out.append(c)
                if kind == .mends, out.hasSuffix("teh ") { out = String(out.dropLast(4)) + "the " }
                added = kind == .completes && Self.site.hasPrefix(out) ? String(Self.site.dropFirst(out.count)) : ""
            }
        }
        return (out, added)
    }

    /// The characters before the cursor, as TextFocusReader reads them.
    func before(_ count: Int, at: Double) -> CaretCheck.Read {
        guard let n = cursor(at: at).nonzero, ![.silent, .password, .readonly].contains(fields[n - 1].kind) else { return .unreadable }
        let now = written(at: at), text = String(now.text.suffix(count))
        return now.added.isEmpty ? .text(text) : .completed(text)
    }

    init?(_ raw: String, picture: CGRect) {
        var fields: [Field] = [], moves: [Move] = [], typed: [(at: Double, text: String)] = []
        for part in raw.split(separator: ";") {
            let words = part.split(separator: " ")
            guard words.count == 2 else { return nil }
            if words[0].hasPrefix("@") {
                guard let at = Double(words[0].dropFirst()), at >= 0, let to = Int(words[1]), to >= 0 else { return nil }
                moves.append(Move(at: at, to: to))
            } else if words[0].hasPrefix("+") {
                guard let at = Double(words[0].dropFirst()), at >= 0 else { return nil }
                typed.append((at, String(words[1])))
            } else {
                let n = words[1].split(separator: ",").compactMap { Double($0) }
                guard let kind = Kind(rawValue: String(words[0])), n.count == 4 else { return nil }
                fields.append(Field(kind: kind, place: CGRect(x: n[0], y: n[1], width: n[2], height: n[3])))
            }
        }
        guard !fields.isEmpty, moves.allSatisfy({ $0.to <= fields.count }) else { return nil }
        self.fields = fields
        self.moves = moves
        self.typed = typed
        self.picture = picture
    }

    /// The hook, and the line to print about it: nil and nil when it is not set, so every other output stays as it was.
    static func read(synthetic: Bool, picture: CGRect, environment: [String: String]) -> (app: TextFocusTestApp?, line: String?) {
        guard let raw = environment[variable], !raw.isEmpty else { return (nil, nil) }
        guard synthetic else { return (nil, "\(variable) ignored: only a --synthetic host takes it.") }
        guard let app = TextFocusTestApp(raw, picture: picture) else {
            return (nil, "\(variable)=\(raw.prefix(80)) ignored: fields (field, password, area, readonly, silent, search, code, mends or completes, then x,y,w,h), moves (@S N) and words typed at the Mac (+S word), separated by \";\".")
        }
        return (app, "Test text focus: \(app.fields.count) made-up field\(app.fields.count == 1 ? "" : "s") on the test pattern; nothing of this Mac's is read.")
    }

    private func frame(_ n: Int) -> CGRect {
        let p = fields[n - 1].place
        return CGRect(x: picture.minX + p.minX * picture.width, y: picture.minY + p.minY * picture.height,
                      width: p.width * picture.width, height: p.height * picture.height)
    }

    private func field(at place: CGPoint) -> Int { (1...fields.count).first { frame($0).contains(place) } ?? 0 }

    /// A click at `place`, `at` seconds from the start.
    mutating func click(at place: CGPoint, at: Double) { clicked.append(Move(at: at + 0.1, to: field(at: place))) }

    /// The field with the cursor at `at` (0: none): the latest of the app's own moves and the clicks'.
    func cursor(at: Double) -> Int {
        (moves + clicked).enumerated().filter { $0.element.at <= at }
            .max { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }?.element.to ?? 0
    }

    /// The look TextFocusReader would make then.
    func look(at: Double, click: CGPoint?, places: Bool = false) -> TextFocusLook {
        let there = click.map(field(at:)) ?? 0
        let now = cursor(at: at)
        var look = TextFocusLook(textCursor: there > 0)
        if places {
            look.details = .init(app: now > 0 && fields[now - 1].kind == .code ? "com.apple.dt.Xcode" : "com.example.fields",
                                 caretReadable: true, empty: text(at: at).isEmpty, inPage: false)
        }
        guard now > 0, fields[now - 1].kind != .silent else { return look }
        let kind = fields[now - 1].kind
        look.focus = .element(.init(role: [.field, .password, .search, .mends, .completes].contains(kind) ? "AXTextField" : "AXTextArea",
                                    subrole: kind == .password ? "AXSecureTextField" : kind == .search ? "AXSearchField" : nil,
                                    valueSettable: kind != .readonly, frame: frame(now)))
        if click != nil { look.under = there == now ? .field : .other }
        return look
    }
}

private extension Int {
    var nonzero: Int? { self == 0 ? nil : self }
}
