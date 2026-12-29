import Foundation

/// The people Sill thanks (issue #154): its sponsors and its contributors, built into Sill for Mac (Settings › General,
/// Sponsors and Contributors…) and Sill for iPhone and iPad (Settings, Sponsors and Contributors) from this one file,
/// never fetched: no server, nothing asked of the network, so each release carries the list as it was when it was
/// built. The site's contribute page (`site/contribute.html`, its Sponsors and Contributors) says the same, and the
/// pure check `Tests/checks/thanks` fails while the two differ in a name, a GitHub account, a contribution, the
/// private sponsors' count or the month. Refreshed at each release with that page (docs/release-checklist.md, part 2).
///
/// This file lives in Sill for Mac's folder and is compiled into the iOS app too (its project names it as
/// `../Sources/SillMenuBar/Thanks.swift`). Pure: Foundation only.
enum Thanks {
    /// Someone by the name they show on GitHub, and their GitHub account, whose page a name opens.
    struct Person: Equatable, Sendable {
        let name: String
        let login: String
    }

    /// One thing a contributor brought, in the site's words, and its pull request.
    struct Work: Equatable, Sendable {
        let title: String
        let pull: Int
        init(_ title: String, pull: Int) {
            self.title = title
            self.pull = pull
        }
    }

    /// A contributor and what they brought, in the site's order.
    struct Contributor: Equatable, Sendable {
        let person: Person
        let work: [Work]
        init(_ person: Person, _ work: [Work]) {
            self.person = person
            self.work = work
        }
    }

    // MARK: The list (as site/contribute.html shows it; Tests/checks/thanks compares them)

    /// The month the list was last refreshed, as the site's "As of December 2026".
    static let asOf = "December 2026"

    /// How many sponsor privately: counted, never named.
    static let privateSponsors = 16

    /// The sponsors who make their sponsorship public on GitHub, by the name they show there, as the site orders them.
    static let sponsors: [Person] = [
        Person(name: "Aditya Dhumal", login: "addhumal"),
        Person(name: "Adrian", login: "adrianxsusec"),
        Person(name: "Ajit Krishna", login: "JitPackJoyride"),
        Person(name: "Anas Lakhani", login: "AnasLakhani"),
        Person(name: "Ben Diep", login: "bendiep"),
        Person(name: "bingcheng45", login: "bingcheng45"),
        Person(name: "BL4CK_TR4C3", login: "BL4CK-TR4C3"),
        Person(name: "Brandon Hull", login: "brandhull"),
        Person(name: "BrodyOS", login: "brodyos-dev"),
        Person(name: "Cyrus Li", login: "Anzide"),
        Person(name: "dau888", login: "dau888"),
        Person(name: "Druhin Tarafder", login: "Druhin13"),
        Person(name: "Erol", login: "LastDude05"),
        Person(name: "Forensic Intelligence", login: "ForensicIntelligence"),
        Person(name: "Gabriel Yu", login: "Gabriyuel"),
        Person(name: "Hanyhuh", login: "Hanyhuh"),
        Person(name: "happyblubby", login: "happyblubby"),
        Person(name: "hkilimci", login: "hkilimci"),
        Person(name: "Jay Dickson", login: "jaydickson02"),
        Person(name: "Jeffrey D. Parker", login: "jeffparker"),
        Person(name: "Josiah Henry", login: "Josiahhenry23"),
        Person(name: "Junior Brito", login: "juniorbrito0"),
        Person(name: "Marvin von Rappard", login: "marvinvr"),
        Person(name: "MattiaFerraioli", login: "MattiaFerraioli"),
        Person(name: "Oliver Pan", login: "fluid-design-io"),
        Person(name: "opt1cal", login: "opt1cal"),
        Person(name: "Phil Simon", login: "philsimon"),
        Person(name: "Richard Štefún", login: "richardstefun"),
        Person(name: "rudjermardjonovic", login: "rudjermardjonovic"),
        Person(name: "Simon Ulmer", login: "simxn-u"),
        Person(name: "Slop_Pusher", login: "Dirtpusher"),
        Person(name: "SpartanDavie", login: "SpartanDavie"),
        Person(name: "tjackson78", login: "tjackson78"),
        Person(name: "Vivek Nair", login: "viveknair1997"),
        Person(name: "わおん", login: "waonme"),
    ]

    /// Sill's maker, first among the contributors in both apps (Noah, 2026-12-21: "please add me to the top of the list
    /// of contributors", then "instead of writing all of that stuff, can you just write 'creator and maintainer of
    /// Sill'"): his name, his GitHub page (the repository's owner), and that line under it, no list of work. Not one of
    /// `contributors`, which the site's page lists and the check compares (the site has no line for him yet).
    static let maker = Person(name: "Noah Saffer", login: "Saffsanity")

    /// The contributors, each with what they brought, as the site orders them.
    static let contributors: [Contributor] = [
        Contributor(Person(name: "Aditya Dhumal", login: "addhumal"), [
            Work("the connect screen’s tiles and groups", pull: 117),
            Work("pinch to zoom", pull: 196),
            Work("saved Macs kept across a force-quit", pull: 224),
            Work("the keys above the iPhone Duo’s keyboard", pull: 220),
            Work("the waking click held back on a sleeping display", pull: 228),
            Work("your device kept awake while it streams", pull: 230),
            Work("macOS’s own windows kept out of the window strip", pull: 223),
            Work("a VPN message that names both ends", pull: 320),
            Work("the Desktop button stepping through your Mac’s screens", pull: 173),
            Work("a display of Sill’s own for a Mac with no screen", pull: 200),
            Work("the picture as a trackpad", pull: 222),
            Work("hold, then drag", pull: 292),
            Work("recording the stream", pull: 303),
            Work("files to your Mac", pull: 189),
            Work("images on the clipboard", pull: 300),
            Work("locking the Mac when you leave", pull: 184),
            Work("⌘ shortcuts from Sill on a Mac", pull: 263),
            Work("native tab switches followed", pull: 368),
            Work("a staged window’s sound", pull: 367),
            Work("streams held to the encoder’s size", pull: 295),
            Work("picture smoothing", pull: 107),
            Work("the trackpad’s speed setting", pull: 172),
            Work("pairing from the terminal for a Mac with no screen", pull: 187),
            Work("your iPhone or iPad’s camera on your Mac", pull: 193),
            Work("your own names for devices", pull: 199),
            Work("fixes from an audit", pull: 93),
        ]),
        Contributor(Person(name: "Nathan Lemma", login: "Code-Tomato"), [
            Work("the Mac’s sound on your device, Send Audio", pull: 94),
        ]),
        Contributor(Person(name: "Ilias Pavlidakis", login: "ipavlidakis"), [
            Work("Sill for Mac on Intel, one build for every Mac", pull: 88),
        ]),
        Contributor(Person(name: "Arfath Ahmed Syed", login: "ArfiArfath21"), [
            Work("Reverse Scrolling", pull: 159),
            Work("Aa’s Off", pull: 181),
            Work("a modifier key that stays on", pull: 276),
        ]),
        Contributor(Person(name: "MinoriKiriu", login: "cinminori"), [
            Work("Chinese input and dictation reaching the Mac", pull: 147),
        ]),
        Contributor(Person(name: "Andrew Gribben", login: "andrewgribben"), [
            Work("trackpad scrolling that sends each movement as it is", pull: 217),
        ]),
        Contributor(Person(name: "Antonio Calatrava", login: "acalatrava"), [
            Work("waking the Mac’s display for a stream", pull: 151),
        ]),
        Contributor(Person(name: "Hunter Ahlquist", login: "HunterAhlquist"), [
            Work("Apple Pencil strokes without a stray line back to where they began", pull: 335),
            Work("Apple Pencil pressure and tilt", pull: 175),
        ]),
        Contributor(Person(name: "scripsweave", login: "scripsweave"), [
            Work("pairing codes on a remote desktop, as an opt-in", pull: 157),
        ]),
        Contributor(Person(name: "grub-basket", login: "grub-basket"), [
            Work("Shift-Return and Shift-Tab reaching the Mac", pull: 110),
            Work("two of Sill’s icons", pull: 386),
            Work("the Apps drawer opening ready to search", pull: 454),
        ]),
        Contributor(Person(name: "Can", login: "eco-null"), [
            Work("saved remote destinations kept", pull: 142),
        ]),
        Contributor(Person(name: "Anubhav-Rai", login: "Anubhav-Rai"), [
            Work("the apps in a folder of their own, in the Apps list", pull: 136),
            Work("Send Audio kept as it was across an update", pull: 420),
        ]),
        Contributor(Person(name: "Ali Nasser", login: "itssali"), [
            Work("Remote Access listing Tailscale from the App Store", pull: 98),
        ]),
        Contributor(Person(name: "K Karthik", login: "K007-K"), [
            Work("the checks’ build script with paths that have spaces", pull: 153),
        ]),
        Contributor(Person(name: "Wangnov", login: "Wangnov"), [
            Work("a home link that can’t keep up no longer flooding every device with keyframes", pull: 443),
            Work("line breaks typed as Return", pull: 439),
            Work("line breaks in dictation that don’t send the message", pull: 440),
            Work("connecting and pairing that work the same in every language", pull: 317),
            Work("pairing and connecting in Simplified and Traditional Chinese", pull: 238),
        ]),
        Contributor(Person(name: "Muhammad Rizki Andika", login: "mrandika"), [
            Work("pinching the app on your Mac", pull: 261),
            Work("unlocking your Mac with Face ID or Touch ID", pull: 506),
            Work("typed text that follows your Mac’s keyboard layout", pull: 258),
        ]),
        Contributor(Person(name: "Bartosz Wiśniewski", login: "wedi-dev"), [
            Work("a zoomed picture that follows the trackpad’s pointer", pull: 327),
        ]),
        Contributor(Person(name: "tian", login: "oyyblin"), [
            Work("arrow keys on iPhone", pull: 315),
        ]),
        Contributor(Person(name: "Joannou Ng", login: "joannou"), [
            Work("the Windowsill icon", pull: 430),
        ]),
        Contributor(Person(name: "cubelikeplayDaniel", login: "cubelikeplayDaniel"), [
            Work("the Pencil’s stroke timing and smoothing", pull: 381),
        ]),
        Contributor(Person(name: "Kyle Parisi", login: "kyleparisi"), [
            Work("a virtual display fix for Intel Macs", pull: 87),
        ]),
        Contributor(Person(name: "Matt Van Horn", login: "mvanhorn"), [
            Work("a second copy of an app no longer streaming blank", pull: 350),
        ]),
        Contributor(Person(name: "Maddie Thomas", login: "TanookiStudios"), [
            Work("an even pointer speed on an upright monitor", pull: 520),
        ]),
        Contributor(Person(name: "Frank", login: "Frank05210000"), [
            Work("the first letters after switching the keyboard’s language", pull: 514),
        ]),
        Contributor(Person(name: "Jeremiah Ifeanyichukwu", login: "jeremiahAI"), [
            Work("a keyboard that follows your Mac’s text fields", pull: 500),
        ]),
        Contributor(Person(name: "sunlightcandy", login: "sunlightcandy"), [
            Work("windows that resize reliably after you turn your device", pull: 497),
        ]),
        Contributor(Person(name: "Ethan Liu", login: "lie5860"), [
            Work("clicks and scrolls that get through beside other input tools", pull: 483),
        ]),
        Contributor(Person(name: "dahda-app", login: "dahda-app"), [
            Work("staying connected through a trip to another app", pull: 448),
        ]),
        Contributor(Person(name: "Tiger Kaovilai", login: "kaovilai"), [
            Work("adding an address to a saved Mac without pairing again", pull: 446),
        ]),
        Contributor(Person(name: "conradwhitmore", login: "conradwhitmore"), [
            Work("the picture’s shape kept when a window can’t shrink", pull: 385),
        ]),
        Contributor(Person(name: "Likhith", login: "notlikki"), [
            Work("less memory held while recording", pull: 644),
            Work("stopping a capture that has only just started", pull: 646),
            Work("a recording’s last moments saved when it stops", pull: 777),
        ]),
        Contributor(Person(name: "Fabian Faraz Farid", login: "farazfarid"), [
            Work("the way to Accessibility on macOS 27", pull: 662),
        ]),
        Contributor(Person(name: "michael", login: "zrgo1"), [
            Work("a file you save while the Sill Folder updates it, kept", pull: 696),
        ]),
        Contributor(Person(name: "Asahi", login: "YoshiokaAsahi"), [
            Work("Sill in Japanese", pull: 474),
        ]),
        Contributor(Person(name: "zkkzkk", login: "zkkzkk"), [
            Work("Sill in Simplified Chinese", pull: 308),
        ]),
    ]

    // MARK: Rules

    /// The person's GitHub page, https://github.com/‹login›, for an account name GitHub allows (letters, digits and
    /// single hyphens inside, at most 39); nil for anything else, so a typo never opens a page it did not mean.
    static func profile(_ login: String) -> URL? {
        let parts = login.split(separator: "-", omittingEmptySubsequences: false)
        guard (1...39).contains(login.count), !parts.contains(where: \.isEmpty),
              login.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-" })
        else { return nil }
        return URL(string: "https://github.com/" + login)
    }

    /// A count in words as the site writes it: "one" to "ninety-nine", and digits from 100.
    static func words(_ n: Int) -> String {
        let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
                    "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
        let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
        guard n >= 0, n < 100 else { return String(n) }
        if n < 20 { return ones[n] }
        return tens[n / 10] + (n % 10 == 0 ? "" : "-" + ones[n % 10])
    }

    /// The language the app shows, of those it has, is English: true for an app with no translations, too.
    static var inEnglish: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("en") ?? true }

    /// A count inside a sentence that is translated: `words` in English, digits in any other language, since `words` knows
    /// English alone ("sixteen" stood in the Japanese; YoshiokaAsahi, about #711).
    static func count(_ n: Int, english: Bool) -> String { english ? words(n) : String(n) }

    /// Things in a list as the site joins them: "a", "a and b", "a, b and c".
    static func joined(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }

    /// What a contributor brought, as one line under their name: the site's words joined, its first letter a capital
    /// unless its first word already has one inside ("macOS", "iPhone").
    static func workLine(_ work: [Work]) -> String {
        let line = joined(work.map(\.title))
        guard let first = line.first, let word = line.split(separator: " ").first,
              !word.dropFirst().contains(where: \.isUppercase) else { return line }
        return first.uppercased() + line.dropFirst()
    }

    // MARK: Words (both apps)

    enum Copy {
        /// The row in each app's Settings that opens the page (the Mac's button adds "…").
        static let rowTitle = String(localized: "Sponsors and Contributors")
        /// Under the row.
        static let rowFootnote = String(localized: "Thank you to everyone who sponsors Sill or has added to its code.")
        /// The page's title.
        static let pageTitle = String(localized: "Thank You")
        /// The page's first line.
        static let intro = String(localized: "Sill is free and open source. These people help make it.")
        static let sponsorsHeader = String(localized: "Sponsors")
        static let contributorsHeader = String(localized: "Contributors")
        /// After the named sponsors: "And sixteen more who sponsor privately."; nothing when none do.
        /// The count is a word in English and digits in every other language (`count`).
        static func privateLine(_ n: Int, english: Bool = Thanks.inEnglish) -> String? {
            switch n {
            case ..<1: return nil
            case 1: return String(localized: "And one more who sponsors privately.")
            default: return String(localized: "And \(Thanks.count(n, english: english)) more who sponsor privately.")
            }
        }
        /// Under the sponsors.
        static func sponsorsFootnote(asOf: String) -> String {
            String(localized: "As of \(asOf). Sponsors who make their sponsorship public on GitHub are listed by the name they show there.")
        }
        /// Under the maker's name, first among the contributors (`Thanks.maker`).
        static let makerLine = String(localized: "Creator and maintainer of Sill")
        /// Under the contributors: the maker first, then the others.
        static let contributorsFootnote = String(localized: "Sill’s maker first, then code that came from other people. Each name opens the person’s GitHub page.")
    }
}
