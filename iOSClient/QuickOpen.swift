import Foundation

/// Quick launch, the part Sill's widgets and its Control Center button share with the app (Noah, 2026-12-15: "Widgets:
/// yes for quick launch", "As well as control center button"; docs/steps/2026-12-25-widgets-build.md): what a tap asks
/// for (`Request`), the one link that carries it (`link`, `request(from:pass:)`), and the shelf the app writes for them
/// (`Shelf`). What the widgets make of the shelf is QuickWidget's.
///
/// Who may ask. Any app, and any web page, can open a `sill://` link, so a link by itself is worth nothing: it counts only
/// with the shelf's `pass`, 32 random bytes the app makes, which stand in the App Group's container and nowhere else. A
/// widget's tap opens its own app and no other, so the pass is never handed to anybody. Without it, or with another, the
/// link does nothing at all: no question, no word about whether that Mac is known. A control asks through an App Intent that
/// runs inside Sill, with a `Request` and no link.
///
/// What the shelf holds: the pass, and each saved Mac's ID, the name the connect screen shows, what kind of Mac it is, and
/// the IDs, names and icons of a few of its apps. Never a key, a pin, an address, a password, a window's title or a picture
/// of the Mac's screen.
///
/// Pure Foundation, for the extension to compile too; checked by Tests/checks/quick-open.
enum QuickOpen {
    /// What a tap opens on its Mac.
    enum Target: Hashable {
        /// The Desktop, as Sill starts on any Mac; from the Virtual Desktop, the Mac's main display.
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
        switch opening(request.target) {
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
            target = opening(.app(id))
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

    /// Sill for Mac's own bundle ID (StreamProtocol's SillItself, which the extension does not have). It is no app to open from a
    /// device: Sill is what sends the picture, and its windows are left out of it. On 2026-12-27 a tap on it in a widget had Sill
    /// for Mac move a window of its own and crash.
    static let sillItself = "me.saffer.sill.mac"
    static func isSill(_ app: String) -> Bool { app.lowercased() == sillItself }

    /// What is asked for in place of `target`: Sill itself, which a widget from before may still hold, is its Mac's Desktop.
    static func opening(_ target: Target) -> Target {
        if case .app(let id) = target, isSill(id) { return .desktop }
        return target
    }

    // MARK: - The shelf

    struct App: Codable, Hashable {
        var id: String
        var name: String
        /// Its icon's file beside the shelf, named by what is in it (`isIcon`), so another icon is another name.
        var icon: String?
    }

    struct Mac: Codable, Hashable {
        var id: String
        var name: String
        /// What kind of Mac it is, in MacKind's words (SavedMac.kind): the shape drawn for it (MacIcon).
        var kind: String?
        /// The apps starred on it, in the person's order, and the ones watched there, the latest first.
        var favorites: [App] = []
        var recent: [App] = []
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
            out.append(Mac(id: mac.id, name: line(mac.name) ?? "Mac", kind: mac.kind.flatMap { isKind($0) ? $0 : nil },
                           favorites: held(mac.favorites), recent: held(mac.recent)))
        }
        return Shelf(pass: pass, macs: out, last: last.flatMap { id in out.contains { $0.id == id } ? id : nil })
    }

    /// One of a Mac's lists of apps: each once, at most `appCap`, never Sill itself.
    private static func held(_ apps: [App]) -> [App] {
        var ids = Set<String>(), out: [App] = []
        for app in apps where out.count < appCap && isAppID(app.id) && !isSill(app.id) && ids.insert(app.id).inserted {
            out.append(App(id: app.id, name: line(app.name) ?? app.id, icon: app.icon.flatMap { isIcon($0) ? $0 : nil }))
        }
        return out
    }

    /// An icon's name: 32 lower-case hexadecimal digits, so it is never a path out of its folder.
    static func isIcon(_ name: String) -> Bool { name.utf8.count == 32 && name.utf8.allSatisfy(Set("0123456789abcdef".utf8).contains) }

    /// MacKind.clean's shape, without StreamProtocol.
    static func isKind(_ word: String) -> Bool {
        (1...24).contains(word.utf8.count) && word.utf8.allSatisfy(Set("abcdefghijklmnopqrstuvwxyz0123456789".utf8).contains)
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

    /// Everything the widgets draw from, and nothing else (not the pass): they are told to draw again only when it changed.
    static func face(_ shelf: Shelf) -> Data? {
        var shown = shelf
        shown.pass = ""
        return encode(shown)
    }

    // MARK: - Where it is

    static let group = "group.me.saffer.sill"

    /// The shelf's folder in the App Group's container; nil without the App Group.
    static let folder: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
        .appendingPathComponent("QuickOpen", isDirectory: true)
    static let file: URL? = folder?.appendingPathComponent("shelf.json")
    static func iconFile(_ icon: String) -> URL? {
        isIcon(icon) ? folder?.appendingPathComponent("icons", isDirectory: true).appendingPathComponent(icon + ".png") : nil
    }

    enum Read { case none, unreadable, data(Data) }

    /// A file that is there and cannot be read (the device was not unlocked yet since it started) is not one that is missing:
    /// nothing is written over it, and no widget says that there is no Mac.
    static func read(_ file: URL) -> Read {
        guard FileManager.default.fileExists(atPath: file.path) else { return .none }
        return (try? Data(contentsOf: file)).map(Read.data) ?? .unreadable
    }
}
