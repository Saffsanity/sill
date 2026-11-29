// AppIconChoice (iOSClient/AppIconChoice.swift) on its own, and the build's wiring of the icons it names: the
// Home Screen icon of Sill for iPhone and iPad, the person's choice in Settings beside the version (Noah,
// 2026-11-18; docs/app-icons-plan.md).
//   - The choices: the original first, the primary icon and what a new install shows; ten alternates, each with
//     its name, in Settings' order; their names, previews (a Default and a Dark one each) and ids each its own.
//   - The categories (Noah, 2026-11-18: "categories that you scroll through"): Sill, Community, Devices, Retro,
//     Playful, in that order, each with its icons and none empty; every icon in one, Settings' order the
//     project's; the original alone in the first; the community's exactly the icons credited to an author.
//   - The words: each title (none a category's word), each credit by its author's login, VoiceOver's, the
//     categories' words, the group's title, the footnote (the device's word, the way back while a Mac is
//     connected, never "always"), each tile's hint, the refusal.
//   - Which icon shows: no name, each alternate's name, and names this build does not ship (a later icon's, the
//     primary's own name, an empty one, a raw value, another case): the original for every unknown one.
//   - What a tap asks: every choice from every name, nothing when that very icon is set, the original clearing
//     an unknown name; a round trip for each choice; whether the group shows.
//   - The wiring, read from the repository (or from the folder given as the first argument, which the
//     mutants use): the project's icon names in both configurations (the primary, the alternates exactly), each
//     icon's document as a resource and no asset catalog icon set of its name, each document's icon.json and
//     every layer it names, every document in Packaging a choice's, each choice's two previews (288 pixels
//     square, 8 bits a channel) and no preview of an icon that is not a choice, and Sill for Mac's icon the
//     original.
//   swiftc -O iOSClient/AppIconChoice.swift Tests/checks/app-icon/main.swift -o .build/checks/app-icon/check && .build/checks/app-icon/check
import Foundation

typealias C = AppIconChoice
typealias K = AppIconChoice.Category

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath
func path(_ p: String) -> String { (root as NSString).appendingPathComponent(p) }
func read(_ p: String) -> String? { try? String(contentsOfFile: path(p), encoding: .utf8) }
func exists(_ p: String) -> Bool { FileManager.default.fileExists(atPath: path(p)) }

// MARK: - The choices

let order: [C] = [.original, .community, .community2, .windowsill, .ipadDesktop, .laptopFold, .glassPhone, .retroBlue,
                  .retroSunshine, .houseplant, .pointAndTouch]
check("eleven choices in Settings' order: the original, the community's three, then Sill's own by category",
      C.allCases == order)
check("a new install shows the original (the standard)", C.standard == .original)
check("the original is the primary icon, AppIcon: no alternate name, so setAlternateIconName(nil) brings it back",
      C.original.iconName == "AppIcon" && C.original.alternateIconName == nil)
let names: [C: String] = [
    .community: "AppIconCommunity", .community2: "AppIconCommunity2", .windowsill: "AppIconWindowsill",
    .ipadDesktop: "AppIconIPadDesktop", .laptopFold: "AppIconLaptopFold", .glassPhone: "AppIconGlassPhone",
    .retroBlue: "AppIconRetroBlue", .retroSunshine: "AppIconRetroSunshine", .houseplant: "AppIconHouseplant",
    .pointAndTouch: "AppIconPointAndTouch",
]
for (choice, name) in names.sorted(by: { order.firstIndex(of: $0.key)! < order.firstIndex(of: $1.key)! }) {
    check("\(choice.rawValue) is the alternate \(name)", choice.iconName == name && choice.alternateIconName == name)
}
check("the alternates are exactly the ten, in Settings' order: what the project must list",
      C.alternateIconNames == order.dropFirst().map { names[$0]! })
check("every choice but the standard has an alternate name, and only the standard has none",
      C.allCases.allSatisfy { ($0 == C.standard) == ($0.alternateIconName == nil) })
check("each choice's icon name, previews, id and title its own",
      Set(C.allCases.map(\.iconName)).count == C.allCases.count
      && Set(C.allCases.flatMap { [$0.previewImageName(dark: false), $0.previewImageName(dark: true)] }).count == 2 * C.allCases.count
      && Set(C.allCases.map(\.id)).count == C.allCases.count && Set(C.allCases.map(\.title)).count == C.allCases.count)
check("the previews: the icon's name, then Preview (its Default look) or PreviewDark (its Dark look)",
      C.allCases.allSatisfy { $0.previewImageName(dark: false) == $0.iconName + "Preview" && $0.previewImageName(dark: true) == $0.iconName + "PreviewDark" })
check("the original's previews: AppIconPreview and AppIconPreviewDark",
      C.original.previewImageName(dark: false) == "AppIconPreview" && C.original.previewImageName(dark: true) == "AppIconPreviewDark")
check("a choice's id is its raw value (original, community, windowsill, retroBlue, …)",
      C.original.id == "original" && C.community.id == "community" && C.windowsill.id == "windowsill" && C.retroBlue.id == "retroBlue"
      && C.allCases.allSatisfy { C(rawValue: $0.id) == $0 })
check("no alternate is named as the primary, so no name means two icons", !C.alternateIconNames.contains(C.standard.iconName))
check("no two icon names differ only in case (one folder each on a Mac's disk, which ignores case)",
      Set(C.allCases.map { $0.iconName.lowercased() }).count == C.allCases.count)

// MARK: - The categories

check("five categories in order: Sill, Community, Devices, Retro, Playful", K.allCases == [.sill, .community, .devices, .retro, .playful])
check("the categories' words", K.allCases.map(\.title) == ["Sill", "Community", "Devices", "Retro", "Playful"])
check("a category's id is its raw value", K.allCases.allSatisfy { K(rawValue: $0.id) == $0 })
let members: [K: [C]] = [
    .sill: [.original], .community: [.community, .community2, .windowsill], .devices: [.ipadDesktop, .laptopFold, .glassPhone],
    .retro: [.retroBlue, .retroSunshine], .playful: [.houseplant, .pointAndTouch],
]
for k in K.allCases {
    check("\(k.title): \(members[k]!.map(\.title).joined(separator: ", "))", k.choices == members[k]!)
}
check("no category is empty", K.allCases.allSatisfy { !$0.choices.isEmpty })
check("every choice in exactly one category, and Settings' order (category by category) the project's",
      K.allCases.flatMap(\.choices) == C.allCases && C.allCases.allSatisfy { c in K.allCases.filter { $0.choices.contains(c) } == [c.category] })
check("the original alone in the first category, first in Settings: the way back is the first icon",
      K.allCases.first?.choices == [C.standard] && C.standard.category == .sill)
check("Community holds exactly the icons credited to an author, and nothing of Sill's own",
      Set(K.community.choices) == Set(C.allCases.filter { $0.author != nil }))

// MARK: - The words

let titles: [C: String] = [
    .original: "Original", .community: "Lifted", .community2: "Mac in Hand", .windowsill: "Windowsill",
    .ipadDesktop: "iPad Desktop", .laptopFold: "Laptop Fold", .glassPhone: "Glass Phone", .retroBlue: "Sill Blue",
    .retroSunshine: "Sunshine", .houseplant: "Houseplant", .pointAndTouch: "Point and Touch",
]
check("the titles: \(order.map { titles[$0]! }.joined(separator: ", "))", C.allCases.allSatisfy { $0.title == titles[$0] })
check("no icon is called by a category's word (a Community icon called Community)",
      Set(C.allCases.map { $0.title.lowercased() }).isDisjoint(with: K.allCases.map { $0.title.lowercased() }))
check("grub-basket's two designs credited to grub-basket, joannou's to joannou, by login",
      C.community.author == "grub-basket" && C.community2.author == "grub-basket" && C.windowsill.author == "joannou")
check("Sill's own credited to no one", [C.original, .ipadDesktop, .laptopFold, .glassPhone, .retroBlue, .retroSunshine, .houseplant,
                                       .pointAndTouch].allSatisfy { $0.author == nil && $0.credit == nil })
check("the credits under the titles: \"by grub-basket\", \"by joannou\"",
      C.community.credit == "by grub-basket" && C.community2.credit == "by grub-basket" && C.windowsill.credit == "by joannou")
check("VoiceOver: \"Original icon\", \"Lifted icon, by grub-basket\", \"Windowsill icon, by joannou\", \"Sunshine icon\"",
      C.original.spoken == "Original icon" && C.community.spoken == "Lifted icon, by grub-basket"
      && C.windowsill.spoken == "Windowsill icon, by joannou" && C.retroSunshine.spoken == "Sunshine icon")
check("the group's title: App Icon", C.Copy.title == "App Icon")
check("the footnote, on an iPad: what it changes and the way back",
      C.Copy.footnote(device: "iPad")
        == "The icon Sill shows on this iPad’s Home Screen. You can switch back to Original here whenever you’re connected to a Mac.")
check("the footnote, on an iPhone: its own device's word", C.Copy.footnote(device: "iPhone").contains("this iPhone’s Home Screen")
      && !C.Copy.footnote(device: "iPhone").contains("iPad"))
check("the footnote names the standard's title as the way back", C.Copy.footnote(device: "iPad").contains("switch back to \(C.standard.title) here"))
check("the footnote says the way back needs a Mac connected (Settings is a session's), and never promises it always",
      C.Copy.footnote(device: "iPad").hasSuffix("whenever you’re connected to a Mac.")
      && !C.Copy.footnote(device: "iPad").lowercased().contains("always"))
check("a tile's hint: what choosing it does; the one set, that it is Sill's icon now",
      C.Copy.hint(selected: false) == "Changes Sill’s icon on the Home Screen to this one." && C.Copy.hint(selected: true) == "Sill’s icon now.")
check("the refusal's words", C.Copy.failed == "Sill’s icon didn’t change. Try again in a moment.")
check("the words use typographic apostrophes, never a straight one",
      ([C.Copy.footnote(device: "iPad"), C.Copy.hint(selected: false), C.Copy.hint(selected: true), C.Copy.failed]
        + C.allCases.flatMap { [$0.title, $0.spoken, $0.credit ?? ""] } + K.allCases.map(\.title)).allSatisfy { !$0.contains("'") })

// MARK: - Which icon shows

check("no alternate name: the original", C.current(alternateIconName: nil) == .original)
for choice in C.allCases where choice != C.standard {
    check("\(choice.iconName): \(choice.title)", C.current(alternateIconName: choice.iconName) == choice)
}
for unknown in ["AppIconPride", "AppIcon", "", "appiconcommunity", "AppIconCommunity ", "community", "original", "AppIconCommunityPreview",
                "appiconwindowsill", "AppIconWindowSill", "windowsill", "AppIconWindowsillPreview", "AppIconCommunity3", "AppIconRetro",
                "AppIconRetroBluePreviewDark", "retroBlue", "AppIconIpadDesktop", "AppIconHouseplant\n"] {
    check("a name this build does not ship (\(unknown.debugDescription)): the original, which iOS shows then",
          C.current(alternateIconName: unknown) == .original)
}

// MARK: - What a tap asks

func word(_ n: String?) -> String { n.map { "\"\($0)\"" } ?? "nil" }
for choice in C.allCases {
    check("round trip: \(choice.title)'s own name reads as \(choice.title), and tapping it asks nothing",
          C.current(alternateIconName: choice.alternateIconName) == choice && C.request(choice, from: choice.alternateIconName) == .none)
    for other in C.allCases where other != choice {
        check("\(choice.title) tapped while \(other.title) shows: set \(word(choice.alternateIconName))",
              C.request(choice, from: other.alternateIconName) == .set(choice.alternateIconName))
    }
    let expected: C.Request = choice == C.standard ? .set(nil) : .set(choice.alternateIconName)
    check("\(choice.title) tapped while an unknown name is set: set \(word(choice.alternateIconName))",
          C.request(choice, from: "AppIconPride") == expected)
}
check("Original tapped with no name set: nothing (no call, no alert)", C.request(.original, from: nil) == .none)
check("Lifted tapped with no name set: set \"AppIconCommunity\"", C.request(.community, from: nil) == .set("AppIconCommunity"))
check("Original from an unknown name clears it (set nil), though it reads as the original already",
      C.current(alternateIconName: "AppIconPride") == .original && C.request(.original, from: "AppIconPride") == .set(nil))

// MARK: - Whether the group shows

check("where iOS can change the icon: shown", C.offered(supportsAlternateIcons: true))
check("where it cannot (no alternate in the bundle, an extension): hidden", !C.offered(supportsAlternateIcons: false))

// MARK: - The wiring

let pbxprojPath = "iOSClient/Sill.xcodeproj/project.pbxproj"
let pbx = read(pbxprojPath) ?? ""
check("the project file reads", !pbx.isEmpty)

/// Every build configuration block (`… = { isa = XCBuildConfiguration; … };`) that names an app icon.
let configs: [String] = {
    var out: [String] = []
    var rest = Substring(pbx)
    while let start = rest.range(of: "isa = XCBuildConfiguration;") {
        let tail = rest[start.upperBound...]
        guard let end = tail.range(of: "\n\t\t};") else { break }
        let block = String(tail[..<end.lowerBound])
        if block.contains("ASSETCATALOG_COMPILER_APPICON_NAME") { out.append(block) }
        rest = tail[end.upperBound...]
    }
    return out
}()
/// A build setting's value in a block: its words, quotes taken off ("A B" or A).
func setting(_ key: String, in block: String) -> [String]? {
    guard let line = block.split(separator: "\n").first(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix(key + " = ") }) else { return nil }
    var value = line.trimmingCharacters(in: .whitespaces).dropFirst(key.count + 3)
    if value.hasSuffix(";") { value = value.dropLast() }
    return value.replacingOccurrences(of: "\"", with: "").split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
}
check("the app target's two configurations (Debug and Release) name its icons", configs.count == 2)
for (i, block) in configs.enumerated() {
    check("configuration \(i + 1): the primary icon is \(C.standard.iconName)",
          setting("ASSETCATALOG_COMPILER_APPICON_NAME", in: block) == [C.standard.iconName])
    check("configuration \(i + 1): the alternates are exactly the choices' ten, in order",
          setting("ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES", in: block) == C.alternateIconNames)
    check("configuration \(i + 1): not every icon set at once (only the named alternates ship)",
          setting("ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS", in: block) != ["YES"])
}
let resourcesPhase: String = {
    guard let r = pbx.range(of: "isa = PBXResourcesBuildPhase;"), let e = pbx[r.upperBound...].range(of: "};") else { return "" }
    return String(pbx[r.upperBound..<e.lowerBound])
}()

/// A PNG's width, height and bits a channel, from its header (IHDR), or nil.
func pngHeader(_ p: String) -> (width: Int, height: Int, depth: Int)? {
    guard let d = FileManager.default.contents(atPath: path(p)), d.count > 25,
          d.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { return nil }
    let b = [UInt8](d.prefix(26))
    func be(_ i: Int) -> Int { Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) }
    return (be(16), be(20), Int(b[24]))
}

for choice in C.allCases {
    let doc = "Packaging/\(choice.iconName).icon"
    let ref = pbx.split(separator: "\n").first { $0.contains("/* \(choice.iconName).icon */ = {isa = PBXFileReference;") }.map(String.init) ?? ""
    check("\(doc) is in the project as an Icon Composer document at ../\(doc)",
          ref.contains("lastKnownFileType = folder.iconcomposer.icon;") && ref.contains("path = ../\(doc);") && ref.contains("sourceTree = SOURCE_ROOT;"))
    check("\(doc) is one of the app's resources", resourcesPhase.contains("/* \(choice.iconName).icon in Resources */"))
    check("no asset catalog icon set takes \(choice.iconName)'s name from its document",
          !exists("iOSClient/Assets.xcassets/\(choice.iconName).appiconset"))
    let json = (try? Data(contentsOf: URL(fileURLWithPath: path("\(doc)/icon.json"))))
        .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    check("\(doc)/icon.json reads as an Icon Composer document (its groups)", (json?["groups"] as? [[String: Any]])?.isEmpty == false)
    let layers = ((json?["groups"] as? [[String: Any]]) ?? []).flatMap { ($0["layers"] as? [[String: Any]]) ?? [] }
    let images = layers.compactMap { $0["image-name"] as? String }
    check("\(doc): every layer names its picture (\(images.count) of \(layers.count))", !layers.isEmpty && images.count == layers.count)
    for image in images {
        check("\(doc): its layer \(image) is in Assets", exists("\(doc)/Assets/\(image)"))
    }
    for dark in [false, true] {
        let set = "iOSClient/Assets.xcassets/\(choice.previewImageName(dark: dark)).imageset"
        let contents = (try? Data(contentsOf: URL(fileURLWithPath: path("\(set)/Contents.json"))))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let files = ((contents?["images"] as? [[String: Any]]) ?? []).compactMap { $0["filename"] as? String }
        check("\(set): one picture, and it is there", files.count == 1 && files.allSatisfy { exists("\(set)/\($0)") && $0.hasSuffix(".png") })
        let header = files.first.flatMap { pngHeader("\(set)/\($0)") }
        check("\(set): its picture 288 pixels square (96 pt at 3x), 8 bits a channel",
              header.map { $0.width == 288 && $0.height == 288 && $0.depth == 8 } ?? false)
    }
}
let documents = ((try? FileManager.default.contentsOfDirectory(atPath: path("Packaging"))) ?? []).filter { $0.hasSuffix(".icon") }
check("every Icon Composer document in Packaging is a choice's (\(documents.count) of \(C.allCases.count)), none shipped unseen or left behind",
      Set(documents) == Set(C.allCases.map { "\($0.iconName).icon" }))
let previewSets = ((try? FileManager.default.contentsOfDirectory(atPath: path("iOSClient/Assets.xcassets"))) ?? [])
    .filter { $0.hasPrefix("AppIcon") && $0.hasSuffix(".imageset") }
check("every icon preview in the asset catalog is a choice's (\(previewSets.count) of \(2 * C.allCases.count))",
      Set(previewSets) == Set(C.allCases.flatMap { [$0.previewImageName(dark: false) + ".imageset", $0.previewImageName(dark: true) + ".imageset"] }))
let macInfo = read("Packaging/Info.plist") ?? ""
check("Sill for Mac's icon is the original (Packaging/Info.plist's CFBundleIconName is AppIcon)",
      macInfo.range(of: "<key>CFBundleIconName</key>\\s*<string>\(C.standard.iconName)</string>", options: .regularExpression) != nil)
check("Scripts/make-app.sh compiles the original's document for Sill for Mac, and no alternate",
      (read("Scripts/make-app.sh") ?? "").contains("[ -d Packaging/\(C.standard.iconName).icon ]")
      && C.alternateIconNames.allSatisfy { !(read("Scripts/make-app.sh") ?? "").contains("doc=\"$PWD/Packaging/\($0).icon\"") })

print("app-icon: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
