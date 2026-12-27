import Foundation

/// Quick launch, the part Sill's widgets and its Control Center button will share with the app (Noah, 2026-12-15: "Widgets:
/// yes for quick launch", "As well as control center button"; docs/steps/2026-12-25-widgets-groundwork.md): what a tap asks
/// for (`Request`), the one link that carries it (`link`, `request(from:pass:)`), and the shelf the app writes for them
/// (`Shelf`). There is no widget yet, so nothing makes a link and nothing is written (QuickOpenShelf.file).
///
/// Who may ask. Any app, and any web page, can open a `sill://` link, so a link by itself is worth nothing: it counts only
/// with the shelf's `pass`, 32 random bytes the app makes, which stand in the App Group's container and nowhere else. A
/// widget's tap opens its own app and no other, so the pass is never handed to anybody. Without it, or with another, the
/// link does nothing at all: no question, no word about whether that Mac is known. A control asks through an App Intent that
/// runs inside Sill, with a `Request` and no link.
///
/// What the shelf holds: the pass, and each saved Mac's ID, the name the connect screen shows, and the IDs and names of a few
/// of its apps. Never a key, a pin, an address, a password, a window's title or a picture.
///
/// Pure Foundation, for an extension to compile too; checked by Tests/checks/quick-open.
enum QuickOpen {
    /// What a tap opens on its Mac.
    enum Target: Hashable {
        /// The Desktop, as Sill starts on any Mac.
        case desktop
        /// The Mac's Virtual Desktop, while it has one (else the Desktop).
        case virtualDesktop
        /// The window this device watched last there (else another of its app's, else the Desktop).
        case lastWindow
        /// An app, by its bundle ID: its window, or the app opened.
        case app(String)
    }

    struct Request: Hashable {
        var macID: String
        var target: Target
    }

    // MARK: - The link

    /// `sill://open?mac=<Mac ID>&show=desktop|virtual|last|app[&app=<bundle ID>]&pass=<pass>`; nil for what `request` would
    /// not read back.
    static func link(_ request: Request, pass: String) -> URL? {
        guard isMacID(request.macID), isPass(pass) else { return nil }
        var parts = URLComponents()
        parts.scheme = "sill"
        parts.host = host
        var items = [URLQueryItem(name: "mac", value: request.macID)]
        switch request.target {
        case .desktop: items.append(URLQueryItem(name: "show", value: "desktop"))
        case .virtualDesktop: items.append(URLQueryItem(name: "show", value: "virtual"))
        case .lastWindow: items.append(URLQueryItem(name: "show", value: "last"))
        case .app(let id):
            guard isAppID(id) else { return nil }
            items += [URLQueryItem(name: "show", value: "app"), URLQueryItem(name: "app", value: id)]
        }
        parts.queryItems = items + [URLQueryItem(name: "pass", value: pass)]
        return parts.url
    }

    static let host = "open"

    /// Whether a link is of this kind at all, whoever made it: the app then never reads it as another (a pairing link).
    static func isLink(_ url: URL) -> Bool { url.scheme?.lowercased() == "sill" && url.host?.lowercased() == host }

    /// What a link asks for, only when it carries `pass`, this device's own (nil: there is none, and no link counts). Strict:
    /// each part once, nothing else in it, so a link is either one this app's widgets made or nothing.
    static func request(from url: URL, pass: String?) -> Request? {
        guard isLink(url), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil, parts.path.isEmpty,
              let items = parts.queryItems else { return nil }
        var values: [String: String] = [:]
        for item in items {
            guard let value = item.value, values.updateValue(value, forKey: item.name) == nil else { return nil }
        }
        guard let pass, isPass(pass), let given = values.removeValue(forKey: "pass"), same(given, pass) else { return nil }
        guard let mac = values.removeValue(forKey: "mac"), isMacID(mac), let show = values.removeValue(forKey: "show") else { return nil }
        let target: Target
        switch show {
        case "desktop": target = .desktop
        case "virtual": target = .virtualDesktop
        case "last": target = .lastWindow
        case "app":
            guard let id = values.removeValue(forKey: "app"), isAppID(id) else { return nil }
            target = .app(id)
        default: return nil
        }
        return values.isEmpty ? Request(macID: mac, target: target) : nil
    }

    /// Compared whole whatever the first difference, so the time it takes says nothing of the pass.
    static func same(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        return zip(x, y).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    /// 64 lower-case hexadecimal digits.
    static func newPass() -> String {
        var random = SystemRandomNumberGenerator()
        return (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &random)) }.joined()
    }

    static func isPass(_ text: String) -> Bool { text.utf8.count == 64 && text.utf8.allSatisfy(Set("0123456789abcdef".utf8).contains) }

    /// 16 characters of the Crockford alphabet, upper case: MacID.isWellFormed's shape, without StreamProtocol.
    static func isMacID(_ text: String) -> Bool {
        text.utf8.count == 16 && text.utf8.allSatisfy(Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ".utf8).contains)
    }

    /// A bundle ID as Apple writes them: letters, digits, hyphens, underscores and dots.
    static func isAppID(_ text: String) -> Bool {
        (1...155).contains(text.utf8.count)
            && text.utf8.allSatisfy(Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.".utf8).contains)
    }

    // MARK: - The shelf

    struct App: Codable, Hashable {
        var id: String
        var name: String
    }

    struct Mac: Codable, Hashable {
        var id: String
        var name: String
        var apps: [App]
    }

    struct Shelf: Codable, Equatable {
        var pass: String
        /// The saved Macs, in the order they were paired.
        var macs: [Mac]
        /// The Mac this device used last: what a widget opens until its Mac is chosen.
        var last: String?
    }

    static let macCap = 16, appCap = 8, nameLimit = 64

    /// The shelf, held to what it may hold, both as the app writes it and as it is read: each Mac and app once, well-formed
    /// IDs only, names on one line and cut, `last` one of the Macs.
    static func shelf(pass: String, macs: [Mac], last: String?) -> Shelf? {
        guard isPass(pass) else { return nil }
        var seen = Set<String>(), out: [Mac] = []
        for mac in macs where out.count < macCap && isMacID(mac.id) && seen.insert(mac.id).inserted {
            var ids = Set<String>(), apps: [App] = []
            for app in mac.apps where apps.count < appCap && isAppID(app.id) && ids.insert(app.id).inserted {
                apps.append(App(id: app.id, name: line(app.name) ?? app.id))
            }
            out.append(Mac(id: mac.id, name: line(mac.name) ?? "Mac", apps: apps))
        }
        return Shelf(pass: pass, macs: out, last: last.flatMap { id in out.contains { $0.id == id } ? id : nil })
    }

    /// One line, trimmed, at most `nameLimit` characters; nil when nothing is left.
    static func line(_ name: String) -> String? {
        let flat = name.components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return flat.isEmpty ? nil : String(flat.prefix(nameLimit))
    }

    static func encode(_ shelf: Shelf) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(shelf)
    }

    static func decode(_ data: Data?) -> Shelf? {
        guard let data, let read = try? JSONDecoder().decode(Shelf.self, from: data) else { return nil }
        return shelf(pass: read.pass, macs: read.macs, last: read.last)
    }
}
