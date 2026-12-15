import Foundation

/// Finding a setting by typing (Noah, 2026-12-25: "a search menu pops up. You search for the thing you want to favorite, you click
/// it"; docs/settings-pane-plan.md, "Favorites"): what is looked at, in which order what matches stands, and which words of it are
/// marked. One rule for every place Settings is searched in.
///
/// Every word typed must begin a word of the setting: of its name, else of its choices and the everyday words people have for it
/// (`everyday`), else of its menu's name, else, from three letters on, of the notes under it. It stands as high as the worst
/// of its words does; within that, settings keep their menus' order. The Mac's own name is no word of any setting's; the words it is
/// given have that name between two marks (`naming`), so it is known by its place, whatever the Mac is called.
///
/// Pure (Foundation), so Tests/checks/settings-favorites compiles it with SettingsMenus.swift and SettingsFavorites.swift.
struct SettingsSearch {
    typealias Setting = SettingsMenus.Setting

    /// A setting in words, as they are shown now but for the marks round the Mac's name (`naming`); `shown`, its name as it is read.
    struct Entry: Equatable {
        let setting: Setting
        let title: String
        var choices: [String] = []
        /// The sentences under its row that are about it.
        var notes: [String] = []
        var shown: String { SettingsSearch.shown(title) }
    }

    /// Where a word was found, the best first.
    enum Place: Int, Comparable {
        case title, plain, menu, note
        static func < (a: Place, b: Place) -> Bool { a.rawValue < b.rawValue }
    }

    struct Hit: Equatable {
        let entry: Entry
        let place: Place
        /// The sentence that matched, where only a note did.
        let line: String?
        var setting: Setting { entry.setting }
    }

    /// A menu's name over what of it matched; nil, the first screen's own.
    struct Group: Equatable {
        let menu: SettingsMenus.Page?
        let hits: [Hit]
    }

    private struct Indexed {
        let entry: Entry
        let title, plain, menu: [String]
        let lines: [(text: String, words: [String])]
    }
    private let all: [Indexed]
    let entries: [Entry]

    init(_ entries: [Entry]) {
        self.entries = entries
        func without(_ text: String, _ instead: String) -> String {
            var out = "", at = text.startIndex
            for name in Self.names(in: text) {
                out += text[at..<name.lowerBound] + instead
                at = name.upperBound
            }
            return out + text[at...]
        }
        all = entries.map { e in
            Indexed(entry: e, title: Self.words(without(e.title, "the Mac")),
                    plain: Self.words(([Self.everyday[e.setting] ?? ""] + e.choices.map { without($0, "the Mac") }).joined(separator: " ")),
                    menu: Self.words(e.setting.menu?.title ?? ""),
                    lines: e.notes.flatMap(Self.sentences).map { ($0, Self.words(without($0, " "))) })
        }
    }

    // MARK: - The rule

    /// What matches, the best first.
    func hits(_ typed: String) -> [Hit] {
        let words = Self.words(typed)
        guard !words.isEmpty else { return [] }
        let found = all.enumerated().compactMap { i, it in Self.hit(it, words).map { (at: i, hit: $0) } }
        return found.sorted { ($0.hit.place, $0.at) < ($1.hit.place, $1.at) }.map(\.hit)
    }

    /// The same under their menus' names: first a menu whose own name was typed or whose best setting matches by name.
    func groups(_ typed: String) -> [Group] {
        let words = Self.words(typed)
        var menus: [SettingsMenus.Page?] = [], of: [SettingsMenus.Page?: [Hit]] = [:]
        for hit in hits(typed) {
            if of[hit.setting.menu] == nil { menus.append(hit.setting.menu) }
            of[hit.setting.menu, default: []].append(hit)
        }
        func rank(_ menu: SettingsMenus.Page?) -> (Int, Int) {
            let named = menu.map { Self.all(words, begin: Self.words($0.title)) } ?? false
            return (named ? 0 : of[menu]?.first?.place.rawValue ?? 0, menu.flatMap(SettingsMenus.Page.allCases.firstIndex) ?? -1)
        }
        return menus.sorted { rank($0) < rank($1) }.map { Group(menu: $0, hits: of[$0] ?? []) }
    }

    private static func hit(_ it: Indexed, _ typed: [String]) -> Hit? {
        var worst = Place.title, line: String?
        for word in typed {
            func begins(_ words: [String]) -> Bool { words.contains { $0.hasPrefix(word) } }
            let place: Place
            if begins(it.title) { place = .title } else if begins(it.plain) { place = .plain } else if begins(it.menu) { place = .menu } else if word.count > 2, let found = it.lines.first(where: { begins($0.words) }) {
                place = .note
                line = line ?? found.text
            } else {
                return nil
            }
            worst = max(worst, place)
        }
        return Hit(entry: it.entry, place: worst, line: line)
    }

    private static func all(_ typed: [String], begin words: [String]) -> Bool {
        !typed.isEmpty && typed.allSatisfy { w in words.contains { $0.hasPrefix(w) } }
    }

    // MARK: - Words

    /// A text's words as they are compared: small letters without accents, an apostrophe no break ("whats new").
    static func words(_ text: String) -> [String] {
        plain(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func plain(_ text: String) -> String {
        text.filter { $0 != "’" && $0 != "'" }.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }

    // Round the Mac's name in the words a search looks through: two characters of Unicode's private use, no letters, never drawn.
    private static let opens: Character = "\u{E000}", closes: Character = "\u{E001}"

    /// The Mac's name as the panel puts it into those words, so that the search knows it by where it stands. By its letters alone a Mac
    /// called "Desktop" was taken out of "Virtual Desktop", which was then found by neither word nor marked.
    static func naming(_ mac: String) -> String { "\(opens)\(mac)\(closes)" }

    /// Those words as a person reads them.
    static func shown(_ text: some StringProtocol) -> String { String(text.filter { $0 != opens && $0 != closes }) }

    /// Where the Mac's name stands in `text`, its marks with it; to an end of a text that was cut within it.
    static func names(in text: String) -> [Range<String.Index>] {
        var out: [Range<String.Index>] = [], from: String.Index?
        for i in text.indices {
            if text[i] == opens { from = i }
            if text[i] == closes { out.append((from ?? text.startIndex)..<text.index(after: i)); from = nil }
        }
        return from.map { out + [$0..<text.endIndex] } ?? out
    }

    /// A note's sentences, each with its stop; a stop in the Mac's name ends none.
    static func sentences(_ text: String) -> [String] {
        var out: [String] = [], now = ""
        for word in text.split(separator: " ", omittingEmptySubsequences: true) {
            now += (now.isEmpty ? "" : " ") + word
            if let last = word.last, ".!?".contains(last), now.lastIndex(of: opens) ?? now.startIndex <= now.lastIndex(of: closes) ?? now.startIndex { out.append(now); now = "" }
        }
        return now.isEmpty ? out : out + [now]
    }

    /// Of a group's note, the sentences about `setting`: those that name it, and for the group's first setting those that name none
    /// of the others. `titles`: the group's settings' names, the first one's first.
    static func about(_ title: String, in note: String, titles: [String]) -> [String] {
        sentences(note).filter { sentence in
            // The longest name wins: "Paste on ‹Mac› Right Away" is not "Paste on ‹Mac›".
            let named = titles.filter { sentence.contains($0) }.max { $0.count < $1.count }
            return (named ?? titles.first) == title
        }
    }

    /// Where the words typed stand in `text`, to be marked: the letters typed of each word that begins with them, the Mac's name
    /// left out.
    static func marks(_ text: String, _ typed: String) -> [Range<String.Index>] {
        let words = words(typed)
        guard !words.isEmpty else { return [] }
        let names = Self.names(in: text)
        var out: [Range<String.Index>] = [], at = text.startIndex
        while at < text.endIndex {
            guard text[at].isLetter || text[at].isNumber else { at = text.index(after: at); continue }
            var end = at
            while end < text.endIndex, text[end].isLetter || text[end].isNumber || text[end] == "’" || text[end] == "'" { end = text.index(after: end) }
            let word = plain(String(text[at..<end]))
            if !names.contains(where: { $0.overlaps(at..<end) }),
               let most = words.filter({ word.hasPrefix($0) }).map(\.count).max() {
                // As many letters of the word itself, its apostrophes in between.
                var stop = at, left = most
                while stop < end, left > 0 { left -= plain(String(text[stop])).count; stop = text.index(after: stop) }
                out.append(at..<stop)
            }
            at = end
        }
        return out
    }

    /// A long sentence for one line, begun near the first word that was found and ended at a whole one.
    static func excerpt(_ line: String, _ typed: String) -> String {
        var text = line
        if let first = marks(line, typed).first?.lowerBound, shown(line[..<first]).count > 34 {
            let from = line.index(first, offsetBy: -26)
            if let space = line[from..<first].firstIndex(of: " ") { text = "… " + line[line.index(after: space)...] }
        }
        let over = shown(text).count - longest
        guard over > 0 else { return text }
        let cut = text.prefix(text.count - over - 1)
        var short = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)
        while let last = short.last, ",.:;".contains(last) { short.removeLast() }
        return short + " …"
    }
    static let longest = 62

    // MARK: - Its keyboard

    /// Whether the search still has the keyboard after a turn or a fold. One list and two pages have a field each: as one takes the
    /// other's place the focus goes with the old one, and the new one is given it. A fold lays the pane out more than once on its way
    /// (flat, half open, closed), and the next layout can come before the field of the one before it has the keyboard, so one lost
    /// within `fold` was lost to the fold.
    struct Keyboard: Equatable {
        static let fold = 1.0
        private var has = false
        private var lostAt: Double?

        init() {}

        /// The field has it now, or not any more.
        mutating func changed(_ now: Bool, at time: Double) {
            if has, !now { lostAt = time }
            has = now
        }

        /// The person went elsewhere: it is not for the next layout's field.
        mutating func putAway() { has = false; lostAt = nil }

        /// Another layout's field takes the place of the last one's at `time`: whether the keyboard is for it.
        func comesBack(at time: Double) -> Bool { has || lostAt.map { time - $0 <= Self.fold } ?? false }
    }

    // MARK: - The everyday words

    /// Words people type for a setting that its name does not have.
    static let everyday: [Setting: String] = [
        .quality: "bitrate bandwidth data mbps sharp blurry compression", .resolution: "sharp blurry pixels size 4k",
        .frameRate: "fps hz hertz refresh smooth 120 60", .fullScreen: "fullscreen hide controls bar",
        .virtualDisplay: "screen monitor covered window", .fillPicture: "window size", .virtualDesktop: "screen monitor space",
        .virtualDesktopApps: "launch window screen monitor", .hdr: "colour hdr brightness highlights",
        .prioritizeSpeed: "latency lag delay fast performance", .startOnVirtual: "screen monitor connect",
        .bringWindows: "app window move", .fillDesktop: "window size maximize",
        .smoothing: "scaling sharp blurry pixels interpolation", .evenMotion: "stutter judder frame pacing smooth",
        .largerPicture: "bigger size thumbnails", .startInFullScreen: "fullscreen hide controls", .shake: "fullscreen gesture",
        .pictureInPicture: "pip floating small window video", .statsForNerds: "statistics fps latency ping figures debug overlay",
        .sendAudio: "sound volume music speaker hear", .mute: "sound volume silence quiet audio",
        .camera: "webcam video facetime zoom", .cameraPosition: "webcam selfie switch flip", .cameraMirror: "webcam flip selfie reverse",
        .microphone: "mic voice dictation input",
        .touchMode: "mouse pointer cursor click tap finger", .trackpadSpeed: "mouse pointer cursor sensitivity tracking faster slower",
        .holdThenDrag: "mouse click drag select right long press", .reverseScrolling: "mouse natural scroll direction invert wheel",
        .followPointer: "mouse cursor zoom pan", .thumbnailHold: "thumbnail long press close minimize delay",
        .gestures: "swipe mission control app expose spaces show desktop spread", .pinch: "zoom magnify gesture",
        .rotate: "turn gesture two fingers",
        .textFields: "typing type automatic", .suggestions: "predictive autocomplete spelling typo typing words", .hideThumbnails: "keyboard windows", .clipboard: "copy paste pasteboard",
        .pasteRightAway: "copy clipboard", .paste: "copy clipboard", .clipboardImages: "copy paste clipboard photos pictures",
        .laptopKeyboard: "duo ipad fold hinge typing trackpad mac keys fn", .laptopFlat: "duo laptop keyboard layout unfolded upright",
        .creaseStrip: "duo fold hinge strip icons buttons apps windows",
        .swipeToType: "duo fold glide words gesture experimental", .wordSuggestions: "duo fold predictive autocomplete typing autocorrect",
        .soundKey: "mute volume speaker quiet button row",
        .arrowScrub: "arrow keys space bar spacebar keyboard text cursor",
        .keyRow: "customize arrange order width wide pin preset shortcut snippet toolbar buttons keyboard",
        .arrowKeys: "cursor keyboard", .functionKeys: "f1 f12 fn keyboard", .standardFunctionKeys: "f1 f12 fn keyboard",
        .appsKeyboard: "search apps typing", .holdToLock: "sticky keys command option control shift keyboard",
        .dictatedLineBreaks: "voice return enter newline chat", .macKeyCommands: "command keyboard",
        .optionAsCommand: "command cmd alt swap keyboard modifier", .capsLock: "capital hyper language input source keyboard",
        .gameController: "gamepad joystick xbox playstation play", .touchController: "gamepad joystick play games buttons",
        .controllerTrackpad: "gamepad joystick mouse pointer cursor middle", .combineControllers: "gamepad joystick merge player one two",
        .pencil: "stylus draw tablet", .pencilIgnoresFingers: "stylus palm rejection", .pencilSmoothing: "stylus draw stabilize",
        .pencilOutline: "stylus hover cursor",
        .sendFiles: "upload transfer share document", .sendPhotos: "upload transfer pictures images videos",
        .getFiles: "download transfer document", .askBeforeReceiving: "download transfer", .savePhotos: "pictures images library",
        .syncFolder: "files share", .syncNotices: "notifications folder files", .syncOwnNotices: "notifications folder files",
        .recording: "record screen video capture", .recordSound: "audio video capture",
        .connectionTest: "speed wifi network latency ping lag slow", .directWireless: "awdl airdrop wifi network",
        .pairDevice: "remote code vpn internet", .highFrameRateAway: "fps 120 cellular data remote", .name: "device rename",
        .keepInBackground: "battery disconnect app switch", .liveActivities: "lock screen dynamic island background microphone files progress", .unlock: "password lock fingerprint face security login",
        .appIcon: "logo home screen", .cameraCorner: "cover ring dots animation dynamic island", .hingeDown: "rotate rotation landscape",
        .hideAa: "text size font", .language: "english japanese translation locale region", .tour: "help how tutorial guide", .settingsTour: "help how tutorial guide tips", .whatsNew: "help changes update release", .tips: "donate support money sponsor coffee",
        .setUpAgain: "first time setup start over begin wizard help",
        .thanks: "thanks credits donate",
    ]
}
