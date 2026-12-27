import CoreGraphics
import Foundation

/// TEST ONLY: `SILL_TEST_TEXT_FOCUS`, honoured only by a synthetic host: a made-up app of text fields on the test pattern,
/// in place of this Mac's own, whose focus a test host never reads. The fields, separated by ";", each a kind and its place
/// as fractions of the picture ("field 0.1,0.2,0.4,0.05"), and moves of the cursor the app makes by itself, "@S N" (at S
/// seconds from the start to the Nth field, 0 for none): `SILL_TEST_TEXT_FOCUS='field 0.1,0.1,0.4,0.05;password
/// 0.1,0.3,0.4,0.05;@6 1'`. A click in a field moves the cursor there 0.1 s later, one anywhere else takes it away, as an
/// app does; the rules, the server and the wire are the real ones (Scripts/focus-check/live.py). Pure.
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

    init?(_ raw: String, picture: CGRect) {
        var fields: [Field] = [], moves: [Move] = []
        for part in raw.split(separator: ";") {
            let words = part.split(separator: " ")
            guard words.count == 2 else { return nil }
            if words[0].hasPrefix("@") {
                guard let at = Double(words[0].dropFirst()), at >= 0, let to = Int(words[1]), to >= 0 else { return nil }
                moves.append(Move(at: at, to: to))
            } else {
                let n = words[1].split(separator: ",").compactMap { Double($0) }
                guard let kind = Kind(rawValue: String(words[0])), n.count == 4 else { return nil }
                fields.append(Field(kind: kind, place: CGRect(x: n[0], y: n[1], width: n[2], height: n[3])))
            }
        }
        guard !fields.isEmpty, moves.allSatisfy({ $0.to <= fields.count }) else { return nil }
        self.fields = fields
        self.moves = moves
        self.picture = picture
    }

    /// The hook, and the line to print about it: nil and nil when it is not set, so every other output stays as it was.
    static func read(synthetic: Bool, picture: CGRect, environment: [String: String]) -> (app: TextFocusTestApp?, line: String?) {
        guard let raw = environment[variable], !raw.isEmpty else { return (nil, nil) }
        guard synthetic else { return (nil, "\(variable) ignored: only a --synthetic host takes it.") }
        guard let app = TextFocusTestApp(raw, picture: picture) else {
            return (nil, "\(variable)=\(raw.prefix(80)) ignored: fields (field, password, area, readonly or silent, then x,y,w,h) and moves (@S N), separated by \";\".")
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
    func look(at: Double, click: CGPoint?) -> TextFocusLook {
        let there = click.map(field(at:)) ?? 0
        let now = cursor(at: at)
        var look = TextFocusLook(textCursor: there > 0)
        guard now > 0, fields[now - 1].kind != .silent else { return look }
        let kind = fields[now - 1].kind
        look.focus = .element(.init(role: kind == .field || kind == .password ? "AXTextField" : "AXTextArea",
                                    subrole: kind == .password ? "AXSecureTextField" : nil,
                                    valueSettable: kind != .readonly, frame: frame(now)))
        if click != nil { look.under = there == now ? .field : .other }
        return look
    }
}
