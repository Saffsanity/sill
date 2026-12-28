// The app a window is listed under (ShownApp; Noah, 2026-12-25), compiled with CatalogWindows as one module (module.txt,
// ../module.py).
import Foundation

var passes = 0, fails = 0
func check(_ what: @autoclosure () -> String, _ ok: Bool, line: Int = #line) {
    if ok { passes += 1 } else { fails += 1; if fails <= 40 { print("FAIL \(what()) (line \(line))") } }
}
typealias S = ShownApp
func own(_ o: S.Owner) -> S.Identity { S.Identity(name: o.name, bundleID: o.bundleID) }

// Steam, as this Mac has it (its Info.plists and lsappinfo, 2026-12-25).
let steam = "/Users/me/Library/Application Support/Steam/Steam.AppBundle/Steam"
let helperPath = steam + "/Contents/Frameworks/Steam Helper.app"
let disk: [String: S.Bundle] = [
    steam: .init(isApp: true, bundleID: "com.valvesoftware.steam", name: "Steam"),
    "/Applications/Browser.app": .init(isApp: true, bundleID: "org.example.browser", name: "Browser"),
    "/Applications/Browser.app/Contents/Frameworks/Browser Framework.framework": .init(isApp: false, bundleID: "org.example.browser.framework", name: "Browser Framework"),
    "/Applications/Xcode.app": .init(isApp: true, bundleID: "com.apple.dt.Xcode", name: "Xcode"),
    "/Applications/Outer.app": .init(isApp: true, bundleID: "org.example.outer", name: "Outer"),
    "/Applications/Outer.app/Contents/Library/Inner.app": .init(isApp: true, bundleID: "org.example.inner", name: "Inner"),
    "/Applications/Plug.app/Contents/PlugIns/Its.appex": .init(isApp: false, bundleID: "org.example.plug.its", name: "Its"),
    "/Applications/Plug.app": .init(isApp: true, bundleID: "org.example.plug", name: "Plug"),
    "/opt/kit/Kit.framework": .init(isApp: false, bundleID: "org.example.kit", name: "Kit"),
    "/Applications/NoID.app": .init(isApp: true, bundleID: "", name: "NoID"),
    "/Applications/NoName.app": .init(isApp: true, bundleID: "org.example.noname", name: ""),
    "/System/Library/CoreServices/Dock.app": .init(isApp: true, bundleID: "com.apple.dock", name: "Dock"),
]
var read: [String] = []
func at(_ p: String) -> S.Bundle? { read.append(p); return disk[p] }
func shown(_ name: String, _ id: String, _ path: String?, regular: Bool = false) -> S.Identity {
    S.identity(of: .init(name: name, bundleID: id, bundlePath: path, regular: regular), bundle: at)
}

let s = shown("Steam Helper", "com.valvesoftware.steam.helper", helperPath)
check("Steam's helper is Steam: \(s)", s == .init(name: "Steam", bundleID: "com.valvesoftware.steam", enclosing: steam))
check("its bundle lies in one other", S.enclosing(helperPath) == [steam])
check("Steam itself is itself, though its directory lies in \"Steam.AppBundle\"", shown("Steam", "com.valvesoftware.steam", steam, regular: true)
      == .init(name: "Steam", bundleID: "com.valvesoftware.steam") && S.enclosing(steam).isEmpty)
let overlay = shown("gameoverlayui", "com.valvesoftware.steam", steam)
check("the overlay, an agent of Steam's own bundle, is in no other's", overlay == .init(name: "gameoverlayui", bundleID: "com.valvesoftware.steam"))

// A browser's helper, two "Contents" up past a framework: that is no app.
let deep = "/Applications/Browser.app/Contents/Frameworks/Browser Framework.framework/Contents/Helpers/Browser Helper.app"
check("nearest first", S.enclosing(deep) == ["/Applications/Browser.app/Contents/Frameworks/Browser Framework.framework", "/Applications/Browser.app"])
check("past a framework to the app", shown("Browser Helper", "org.example.browser.helper", deep)
      == .init(name: "Browser", bundleID: "org.example.browser", enclosing: "/Applications/Browser.app"))
check("past an app extension to the app", shown("X", "x", "/Applications/Plug.app/Contents/PlugIns/Its.appex/Contents/X.app").name == "Plug")
read = []
let inner = shown("Tool", "org.example.tool", "/Applications/Outer.app/Contents/Library/Inner.app/Contents/Helpers/Tool.app")
check("an app inside an app: the nearest: \(inner)", inner == .init(name: "Inner", bundleID: "org.example.inner", enclosing: "/Applications/Outer.app/Contents/Library/Inner.app"))
check("and no other bundle is read then", read == ["/Applications/Outer.app/Contents/Library/Inner.app"])
check("a login item, a menu bar app inside its app", shown("Inner", "org.example.inner", "/Applications/Outer.app/Contents/Library/Inner.app").name == "Outer")

// Itself.
let simulator = "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app"
read = []
check("an app with a place in the Dock inside another's bundle", shown("Simulator", "com.apple.iphonesimulator", simulator, regular: true)
      == .init(name: "Simulator", bundleID: "com.apple.iphonesimulator") && read.isEmpty)
check("the same with none is the enclosing app's", shown("Simulator", "com.apple.iphonesimulator", simulator).name == "Xcode")
for (what, path) in [("in no other's bundle", "/Applications/Agent.app"), ("in a folder in Applications", "/Applications/Suite/Agent.app"),
                     ("in a folder called Contents at the root", "/Contents/Agent.app"), ("in a framework alone", "/opt/kit/Kit.framework/Contents/Agent.app"),
                     ("in what is no bundle", "/Users/me/Contents/Agent.app"), ("in an app with no identifier", "/Applications/NoID.app/Contents/Agent.app"),
                     ("in an app with no name", "/Applications/NoName.app/Contents/Agent.app"),
                     ("in the Dock, macOS's own interface", "/System/Library/CoreServices/Dock.app/Contents/XPCServices/Agent.xpc"),
                     ("nowhere", ""), ("at the root", "/")] {
    check("an agent \(what) is itself", shown("Agent", "org.example.agent", path) == .init(name: "Agent", bundleID: "org.example.agent"))
}
check("a process with no bundle is itself", shown("tool", "", nil) == .init(name: "tool", bundleID: ""))
check("no \"Contents\" at the root, nor as the bundle's own name", S.enclosing("/Contents/A.app").isEmpty && S.enclosing("/Contents/Tools/A.app").isEmpty && S.enclosing("/A.app/Contents").isEmpty)
check("a slash at the end is no part", S.enclosing(helperPath + "/") == [steam])

// The app in use while one is in front (the Apps list's Last Used).
func used(_ id: String, _ path: String?, regular: Bool = false) -> String? { S.used(.init(name: "n", bundleID: id, bundlePath: path, regular: regular), bundle: at) }
check("Steam's helper in front: Steam is in use", used("com.valvesoftware.steam.helper", helperPath) == "com.valvesoftware.steam")
check("an app with a place in the Dock: itself, inside another's bundle too", used("com.apple.iphonesimulator", simulator, regular: true) == "com.apple.iphonesimulator"
      && used("com.valvesoftware.steam", steam, regular: true) == "com.valvesoftware.steam")
check("an agent in no app's bundle: none, as before", used("org.example.agent", "/Applications/Agent.app") == nil && used("com.valvesoftware.steam", steam) == nil)
check("one with no identifier: none", used("", "/Applications/A.app", regular: true) == nil && used("", nil) == nil)

// Its name from its Info.plist.
check("the display name first", S.name(display: "Visual", bundle: "Code", path: "/A.app") == "Visual")
check("else the bundle's", S.name(display: nil, bundle: "Steam", path: "/x/S") == "Steam" && S.name(display: "", bundle: "Steam", path: "/x/S") == "Steam")
check("else the directory's", S.name(display: nil, bundle: nil, path: "/x/My App.app") == "My App" && S.name(display: nil, bundle: "", path: "/x/Steam") == "Steam")

// Which process is the app, and which are asked for its windows.
check("the one with a place in the Dock", S.lead([false, true]) == 1 && S.lead([true, false]) == 0 && S.lead([false, true, true]) == 1)
check("an app with none: the first", S.lead([false, false]) == 0)
check("none runs", S.lead([]) == nil)
check("its own first, then its helper's", S.processes(own: 46126, owners: [46143]) == [46126, 46143])
check("once each, in the list's order", S.processes(own: 5, owners: [9, 5, 7, 9]) == [5, 9, 7])
check("only the helper runs", S.processes(own: nil, owners: [9]) == [9])
check("an app that draws its own", S.processes(own: 5, owners: [5]) == [5] && S.processes(own: 5, owners: []) == [5])

// Which copy is opened again.
check("Steam: not the directory macOS calls corrupt", S.opens(running: steam, known: ["/Applications/Steam.app", nil]) == "/Applications/Steam.app")
check("the one the Apps list knows", S.opens(running: steam, known: [nil, "/Volumes/X/Steam.app"]) == "/Volumes/X/Steam.app")
check("not another directory without .app", S.opens(running: steam, known: [steam, "/Applications/Steam.app"]) == "/Applications/Steam.app")
check("an app's own bundle before any other copy", S.opens(running: "/Users/me/Notes.app", known: ["/Applications/Notes.app"]) == "/Users/me/Notes.app"
      && S.opens(running: "/Users/me/Notes.app/", known: ["/Applications/Notes.app"]) == "/Users/me/Notes.app/")
check("none known: as it runs", S.opens(running: steam, known: [nil, nil]) == steam && S.opens(running: nil, known: [nil]) == nil)

check("Sill.log names it once", S.line(owner: .init(name: "Steam Helper", bundleID: "h", bundlePath: helperPath, regular: false), as: s)
      == "Catalog: Steam Helper's windows are listed as Steam's (com.valvesoftware.steam): it is a helper inside that app, with no place in the Dock.")

// Random paths, against the rule read a second way: walk up from the bundle, one directory at a time.
struct RNG: RandomNumberGenerator {
    var x: UInt64
    mutating func next() -> UInt64 { x &+= 0x9E37_79B9_7F4A_7C15; var z = x; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
var rng = RNG(x: 1225)
var listedElsewhere = 0
for _ in 0..<20_000 {
    let parts = (0..<Int.random(in: 1...8, using: &rng)).map { _ in ["Contents", "Contents", "A.app", "B.app", "K.framework", "Steam", "Library"].randomElement(using: &rng)! }
    let path = "/" + parts.joined(separator: "/")
    var bundles: [String: S.Bundle] = [:]
    for i in 1...parts.count {
        let p = "/" + parts[..<i].joined(separator: "/")
        guard Int.random(in: 0..<5, using: &rng) > 0 else { continue }
        bundles[p] = .init(isApp: !p.hasSuffix(".framework"), bundleID: Int.random(in: 0..<12, using: &rng) == 0 ? "com.apple.Dock" : "id" + p, name: "n" + p)
    }
    let regular = Int.random(in: 0..<4, using: &rng) == 0
    let owner = S.Owner(name: "own", bundleID: "own.id", bundlePath: path, regular: regular)
    var expected = own(owner)
    var up = (path as NSString).deletingLastPathComponent          // the directory the bundle is in
    while !regular, up != "/" {
        let above = (up as NSString).deletingLastPathComponent
        if (up as NSString).lastPathComponent == "Contents", above != "/", let b = bundles[above], b.isApp {
            if b.bundleID != "com.apple.Dock" { expected = .init(name: b.name, bundleID: b.bundleID, enclosing: above) }
            break
        }
        up = above
    }
    let got = S.identity(of: owner) { bundles[$0] }
    if got.enclosing != nil { listedElsewhere += 1 }
    check("\(path), regular \(regular): \(got), not \(expected)", got == expected)
}
check("the random paths have helpers among them: \(listedElsewhere)", listedElsewhere > 2_000)

// The repository: the list, its icons and the picks of an app go by it.
let root = CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath
func text(_ path: String) -> String { (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? "" }
let catalog = text("Sources/SillHost/WindowCatalog.swift"), coordinator = text("Sources/SillHost/StreamCoordinator.swift")
if catalog.isEmpty || coordinator.isEmpty {
    print("FAIL the repository's sources were not found under \(root)"); fails += 1
} else {
    check("the window list names the app a window is listed under", catalog.contains("appName: app?.name ?? \"\"") && catalog.contains("bundleID: app?.bundleID ?? \"\"")
          && catalog.contains("ShownApp.identity(of: owner, bundle: Self.bundle(at:))"))
    check("its icon goes under the same identifier", catalog.contains("let id = shown.bundleID"))
    check("an app picked is asked by each process that draws its windows", coordinator.components(separatedBy: "catalog.processes(of: bundleID, own:").count == 4)
    check("no pick takes the first process with an identifier for the app",
          !coordinator.contains("runningApplications(withBundleIdentifier: bundleID).first"))
    let dates = text("Sources/SillHost/AppDatesReader.swift")
    check("Last Used goes by it, as an app comes to the front and while one is there", dates.contains("guard let id = app.flatMap(used) else { return }")
          && coordinator.contains("appDates.watch(WindowCatalog.used)") && coordinator.contains(".flatMap { WindowCatalog.used($0) ?? $0.bundleIdentifier }")
          && catalog.contains("ShownApp.used(ShownApp.Owner("))
    check("a helper's menus are named as its app's", coordinator.contains("if let its = catalog.helps(pid) { return MenuMirror.Target(pid: pid, app: its.name, bundleID: its.bundleID, window: window) }")
          && !coordinator.contains("Self.menuTarget("))
    check("an app asked for a window is opened by a copy macOS opens", coordinator.contains("ShownApp.opens(running: running.bundleURL?.path, known: known)")
          && !coordinator.contains("guard let url = running.bundleURL"))
}

print("shown-app: \(passes) checks passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
