import Foundation

/// Sill Camera's rules (docs/camera-plan.md §6.4), as one reducer: Sill Camera, the Core Media I/O camera extension
/// (Sources/SillCameraExtension), pushes in what happens (Sill.app starting or stopping its feed into the sink stream,
/// what Sill.app says to show, a frame from the sink, an app choosing a format or starting and stopping the source
/// stream, a client leaving, the feed's timer) and carries out what comes back (send this frame now, send the newest
/// frame again, send the placeholder with these words, refuse this feeder). Pure: Foundation alone, no CoreMediaIO,
/// checked with swiftc (Tests/checks/camera-feed). Its own library target (`CameraFeed`), because Sill.app's sink
/// (docs/camera-plan.md §7, step 8) writes the state and reads the demand in the same encodings, and an executable
/// target cannot be imported.
///
/// - The formats: NV12 (`420v`, what VideoToolbox's decoder makes on the Mac) at 1280×720, then 1920×1080, 15 to
///   30 frames a second.
/// - The feeder: only Sill for Mac, one at a time, the first keeping it until it stops or leaves; what it says to show
///   and its frames count only while it feeds, and when it goes both go. Sill is known by the code that RUNS (`look`,
///   docs/camera-plan.md §23): the very process at the other end of the client's connection, by that connection's audit
///   token (its pid and which life of that pid, so a process that quit, or became another program, is not it), whose code
///   the kernel vouches for, checked against Sill's requirement (identifier `me.saffer.sill.mac`, Apple's anchor, this
///   Sill Camera's own team). That look reads the program's file too, with the pass Sill for Mac hands over first
///   (CameraFeedPass). Never by a file alone, which can be put in the place of the program that runs (the security review
///   of 2026-12-21), nor by CoreMediaIO's signing identifier, which on macOS 27 is the system's "preference domain" for
///   the process, else the last part of its program's path, else "unknown" (Sill's own, on 2026-11-29). Whom it takes and
///   whom it refused, by pid, go into the demand Sill reads (since `v` 2), so Sill for Mac never waits without a word
///   (docs/camera-plan.md §17, V6; §20).
/// - What the feeder says to show comes through its own feed, in a small buffer of its own (`wordsLuma`), since `v` 3:
///   only the client whose code was checked can put anything there. Until then it was a property of Sill Camera's device,
///   which any program on the Mac could write.
/// - Each tick of the source stream, while an app runs it: a frame from the feeder goes out as it arrives, and is sent
///   again at the app's rate while it is under a second old, so apps see a steady stream; then the placeholder, whose
///   words come from what Sill.app said ("Open Sill on this Mac and turn on…" while nothing feeds). Only a device state names a
///   device; every other placeholder names nobody (another user on the Mac's screen sees "isn’t available"). They say what
///   to do: a pause by its reason, a device that sends nothing for `quietAfter`, and pictures that come and cannot be shown
///   (`trouble`), which until 2026-12-22 read "Waiting for ‹name›’s camera…" for ever (docs/camera-plan.md §24).
/// - What the apps see now, the device's picture or words, and why its pictures are not shown, go into the demand (`shows`,
///   `why`), so Sill's log can say in one line why no picture shows.
/// - The demand Sill.app reads: whether an app runs Sill Camera, the size and rate it chose, and the apps that run
///   it (by CoreMediaIO's identifier and pid; Sill.app names them); since `v` 2 also the feeding Sill's pid and the last
///   refusal (a pid and its reason); `v` 3 says it takes the words through the feed.
package struct CameraFeedPolicy {
    // MARK: The constants

    package struct Format: Equatable, Hashable, Codable {
        package let width: Int
        package let height: Int
        package init(width: Int, height: Int) { self.width = width; self.height = height }
    }

    /// The formats apps see, in this order: 1280×720 first (what an app that does not choose gets), then 1920×1080.
    package static let formats = [Format(width: 1280, height: 720), Format(width: 1920, height: 1080)]
    /// NV12, video range (`420v`): what the Mac's decoder makes, so nothing converts between a device and an app.
    package static let pixelFormat: UInt32 = 0x3432_3076
    package static let fpsRange = 15...30
    package static let defaultFps = 30
    /// The newest frame stands in for this long after it came; then the placeholder.
    package static let frameLifetime: Double = 1
    /// The feed's timer, while an app runs the source stream.
    package static let tickInterval: Double = 1.0 / 60
    /// How many frames the sink's queue holds: Sill.app drops a frame rather than queue more.
    package static let sinkQueueSize = 2
    /// What Sill.app writes: at most this many bytes, a device's name at most this many characters.
    package static let stateCap = 4096
    package static let nameCap = 40
    /// The one feeder Sill Camera takes: Sill for Mac's signing identifier, in the requirement its code must meet.
    package static let sillIdentifier = "me.saffer.sill.mac"
    /// Where Sill Camera may read a client's program to check it. The camera extension's sandbox reads nothing of
    /// /Applications by itself: Sill for Mac hands it a read pass for this folder and nothing else (CameraFeedPass,
    /// which says why it is no longer an entitlement), taken for the length of one check.
    package static let readableFolder = "/Applications/"
    /// The pass's kind (the sandbox extension class every app sandbox honours for reading), and the longest pass Sill
    /// Camera keeps (one for `readableFolder` is under 200 bytes).
    package static let passClass = "com.apple.app-sandbox.read"
    package static let passCap = 1024
    /// Whether `text` may be a pass: something, no longer than the cap, with no control character in it. What it opens
    /// is the system's to say when it is taken.
    package static func passAcceptable(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.count <= passCap && !text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }
    /// The demand's version: 3 since Sill Camera takes what to show through the feed alone and knows Sill by the code that
    /// runs (2026-12-21); 2 since it says whom it takes and whom it refused (2026-11-29); none before that, when it refused
    /// every Sill (its CoreMediaIO identifier was "unknown"). No public build carries one below 3, and Sill feeds none.
    package static let demandVersion = 3
    /// The apps that may stand in a demand, and the length of each one's identifier.
    package static let appsCap = 16
    package static let appIDCap = 128

    /// The frame rate a frame duration means (an app's choice), inside `fpsRange`; anything that is not a duration
    /// means the default.
    package static func fps(frameDuration seconds: Double) -> Int {
        guard seconds.isFinite, seconds > 0 else { return defaultFps }
        let rate = (1 / seconds).rounded()     // a duration too short to divide by is infinite: capped below
        return min(max(Int(min(rate, 1000)), fpsRange.lowerBound), fpsRange.upperBound)
    }

    // MARK: What Sill.app says to show (its words, through its feed)

    /// What Sill.app says Sill Camera shows while no frame is live (CameraHostPolicy.Feed, with the Mac's switch).
    package enum Show: Equatable {
        /// The Mac's Use iPhone and iPad cameras is off.
        case off
        /// Not ready, locked, or another user on the Mac's screen: names nobody.
        case unavailable
        /// Nobody holds the camera: "Turn on Share Camera…".
        case waiting
        /// The holder's name, whether it paused its camera, and why (one of CameraFormat's pauses, as the device said it).
        case device(name: String, paused: Bool, why: String? = nil)
    }

    private struct ShowJSON: Codable {
        var show: String
        var name: String?
        var paused: Bool?
        var why: String?
    }

    /// The state as Sill.app writes it: a small JSON object, `{"show":"device","name":"iPad","paused":true}`.
    package static func encode(_ show: Show) -> String {
        let j: ShowJSON
        switch show {
        case .off: j = ShowJSON(show: "off")
        case .unavailable: j = ShowJSON(show: "unavailable")
        case .waiting: j = ShowJSON(show: "waiting")
        case .device(let name, let paused, let why): j = ShowJSON(show: "device", name: cleanName(name), paused: paused, why: paused ? why : nil)
        }
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return (try? e.encode(j)).flatMap { String(data: $0, encoding: .utf8) } ?? "{\"show\":\"unavailable\"}"
    }

    /// The state Sill.app wrote, or nil (not ours: too long, not JSON, an unknown word, a device without a name).
    package static func decode(_ text: String) -> Show? {
        guard text.utf8.count <= stateCap, let data = text.data(using: .utf8),
              let j = try? JSONDecoder().decode(ShowJSON.self, from: data) else { return nil }
        switch j.show {
        case "off": return .off
        case "unavailable": return .unavailable
        case "waiting": return .waiting
        case "device":
            guard let raw = j.name else { return nil }
            let name = cleanName(raw)
            return name.isEmpty ? nil : .device(name: name, paused: j.paused ?? false, why: j.paused == true ? j.why.map(word) : nil)
        default: return nil
        }
    }

    /// A word one side says and the other compares or logs, never draws: printable ASCII, at most `wordCap` characters.
    package static let wordCap = 32
    package static func word(_ raw: String) -> String {
        String(String.UnicodeScalarView(raw.unicodeScalars.filter { $0.value >= 0x20 && $0.value < 0x7F }.prefix(wordCap)))
    }

    /// A device's name as the placeholder draws it: control characters and line breaks as spaces, runs of spaces as
    /// one, trimmed, at most `nameCap` characters (Sill.app cleans it too, SafeText; this is the extension's own
    /// guard, since it draws the name into every app's picture).
    package static func cleanName(_ raw: String) -> String {
        var out = ""
        var lastSpace = true
        for ch in raw {
            // CharacterSet.controlCharacters is Unicode's Cc and Cf, so it already holds the format characters (a
            // right-to-left override, a zero width space): the last clause says so for the reader, and is no mutant.
            let isControl = ch.unicodeScalars.contains {
                CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)
                    || $0.properties.generalCategory == .format
            }
            if isControl || ch.isWhitespace {
                if !lastSpace { out.append(" ") }
                lastSpace = true
            } else {
                out.append(ch)
                lastSpace = false
            }
            if out.count > nameCap + 1 { break }
        }
        let trimmed = out.trimmingCharacters(in: .whitespaces)
        return trimmed.count > nameCap ? String(trimmed.prefix(nameCap)).trimmingCharacters(in: .whitespaces) : trimmed
    }

    /// The buffer Sill's words travel in, through the sink stream like a frame: NV12 (`pixelFormat`), of a size no app's
    /// picture has, so neither is ever taken for the other; the words in its luma.
    package static let wordsSize = Format(width: 256, height: 32)
    private static let wordsMark = Array("SillSays".utf8)

    package static func isWords(width: Int, height: Int, pixelFormat: UInt32) -> Bool {
        pixelFormat == Self.pixelFormat && width == wordsSize.width && height == wordsSize.height
    }

    /// `text` (a state, `encode`) as a words buffer's luma, row after row with nothing between: a mark, the text's length
    /// in two bytes, the text, zeros. Nil for no text or one over `stateCap`.
    package static func wordsLuma(_ text: String) -> [UInt8]? {
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty, bytes.count <= stateCap else { return nil }
        let head = wordsMark + [UInt8(bytes.count >> 8), UInt8(bytes.count & 0xFF)] + bytes
        return head + [UInt8](repeating: 0, count: wordsSize.width * wordsSize.height - head.count)
    }

    /// The text in a words buffer's luma; nil when it is not one `wordsLuma` makes.
    package static func text(luma: [UInt8]) -> String? {
        let at = wordsMark.count + 2
        guard luma.count == wordsSize.width * wordsSize.height, Array(luma[..<wordsMark.count]) == wordsMark else { return nil }
        let count = Int(luma[wordsMark.count]) << 8 | Int(luma[wordsMark.count + 1])
        guard (1...stateCap).contains(count) else { return nil }
        return String(bytes: luma[at..<(at + count)], encoding: .utf8)
    }

    // MARK: What Sill Camera says back (the `demand` property, read by Sill.app)

    /// An app running Sill Camera: its signing identifier (nil when CoreMediaIO gives none) and pid.
    package struct App: Equatable, Codable {
        package var id: String?
        package var pid: Int32
        package init(id: String?, pid: Int32) {
            self.id = id.map { String($0.unicodeScalars.filter { $0.isASCII && $0.value > 0x20 && $0.value < 0x7F }.prefix(CameraFeedPolicy.appIDCap)) }
            self.pid = pid
        }
    }

    /// Whether an app runs Sill Camera now, the size and rate it chose, and the apps that run it; and since `v` 2, which
    /// Sill feeds it and the last client it refused. Every later field is optional: left out when nil, skipped by an
    /// older Sill for Mac's reader, nil from an older Sill Camera.
    package struct Demand: Equatable, Codable {
        package var running: Bool
        package var width: Int
        package var height: Int
        package var fps: Int
        package var apps: [App]
        /// The pid of the Sill that feeds Sill Camera now; nil while none does.
        package var feeder: Int32?
        /// The last client refused and why; nil again once a Sill feeds it.
        package var refused: Refused?
        /// `demandVersion` from a Sill Camera that says the two above; nil from an older one.
        package var v: Int?
        /// True once the feeding Sill's words have come through its feed (`said`), so Sill knows they arrive; else nil.
        package var told: Bool?
        /// What the apps that run it see now (`Shows`); nil while none runs, or nothing has gone out yet.
        package var shows: String?
        /// Why the device's pictures, which come, are not shown (`Trouble.word`); nil while they are, or none come.
        package var why: String?
    }

    /// What an app that runs Sill Camera sees.
    package enum Shows: String, Equatable { case picture, words }

    /// Why pictures that come are not shown.
    package enum Trouble: Equatable {
        /// Not of the size the apps take, or not in NV12.
        case size, format
        /// Sill's word that the device's camera is live has not come.
        case notLive
        /// CoreMedia or CoreVideo made no sample of them: its status.
        case status(Int32)

        package var word: String {
            switch self {
            case .size: return "size"
            case .format: return "format"
            case .notLive: return "notLive"
            case .status(let s): return "status \(s)"
            }
        }
    }

    /// A refusal as the demand says it: the client's pid and the reason, a `Refusal`'s raw value (a string, so a later
    /// reason never makes an older Sill for Mac's whole demand unreadable).
    package struct Refused: Equatable, Codable {
        package var pid: Int32
        package var reason: String
        package init(pid: Int32, reason: String) { self.pid = pid; self.reason = reason }
    }

    package static func encode(_ demand: Demand) -> String {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return (try? e.encode(demand)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// The demand Sill.app reads, or nil when it is not one Sill Camera could have written (a format it does not
    /// offer, a rate outside the range, too many apps).
    package static func decodeDemand(_ text: String) -> Demand? {
        guard text.utf8.count <= stateCap, let data = text.data(using: .utf8),
              let d = try? JSONDecoder().decode(Demand.self, from: data),
              formats.contains(Format(width: d.width, height: d.height)), fpsRange.contains(d.fps),
              d.apps.count <= appsCap else { return nil }
        var clean = d
        clean.apps = d.apps.map { App(id: $0.id, pid: $0.pid) }
        clean.refused = d.refused.map { Refused(pid: $0.pid, reason: String($0.reason.prefix(32))) }
        clean.shows = d.shows.flatMap(Shows.init(rawValue:))?.rawValue
        clean.why = d.why.map(word)
        return clean
    }

    // MARK: The feeder

    /// What Sill Camera saw of a client asking to feed it (SillCameraProvider gathers it as the client asks to start
    /// the sink stream; `look` decides). Statuses are the Security framework's OSStatus values.
    package struct Seen: Equatable {
        /// CoreMediaIO's signing identifier as it gave it, logged and never taken as proof (see the type's comment).
        package var signingID: String?
        package var pid: Int32
        /// This Sill Camera's own team, from its own signature; nil for a build signed by no team.
        package var team: String?
        /// What the audit token CoreMediaIO holds for the client names; nil when it was not looked at.
        package var named: Named?
        /// Whether CoreMediaIO says it passed the client on (its class's `isToProxy`); nil when it does not say. Logged,
        /// never proof.
        package var passedOn: Bool?
        /// The audit token the running code was asked by; nil when none could be had.
        package var token: Token?
        /// The client's running code, asked by that token and checked against Sill's requirement; nil when not tried. The
        /// one proof there is.
        package var process: Int32?
        /// The client's program (proc_pidpath); nil when it could not be read.
        package var path: String?
        /// Its app as it is on disk, at `bundlePath(of: path)`, checked against Sill's requirement, once the running code
        /// did not answer for itself; nil when not tried. Never proof: it only tells the reasons for a refusal apart.
        package var file: Int32?
        /// The read pass the looks ran with. Logged, never proof.
        package var pass: Pass?
        package init(signingID: String?, pid: Int32, team: String?, named: Named? = nil, passedOn: Bool? = nil, token: Token? = nil,
                     process: Int32? = nil, path: String? = nil, file: Int32? = nil, pass: Pass? = nil) {
            self.signingID = signingID; self.pid = pid; self.team = team; self.named = named; self.passedOn = passedOn
            self.token = token; self.process = process; self.path = path; self.file = file; self.pass = pass
        }
    }

    /// An audit token names one process for one life: its pid and the version of that pid, which the kernel raises when a
    /// process starts or becomes another program. A look by one that is no longer so finds nothing.
    package enum Token: Equatable {
        /// The client's connection's own.
        case connection
        /// Made of the client's pid and its version as the client connected, where CoreMediaIO gives none (`Named.empty`,
        /// `Named.none`).
        case connected
    }

    /// What the audit token CoreMediaIO holds for a client names (docs/camera-plan.md §23.4).
    package enum Named: Equatable {
        /// The client itself: the token of its own connection.
        case client
        /// Nothing: every word of it is 0. So is the token of each client that macOS 27.3's CoreMediaIO passes on to a camera
        /// extension from the service that stands before it: its message names the client by pid alone.
        case empty
        /// Another process, or one that cannot be: two statements of CoreMediaIO's that do not agree.
        case another(Int32)
        /// There is no token to read: a macOS whose CoreMediaIO holds none.
        case none
    }

    /// `pid`: the process the token names, nil without one; `empty`: every word of it is 0; `client`: the client's own pid.
    package static func named(pid: Int32?, empty: Bool, client: Int32) -> Named {
        guard let pid else { return .none }
        if empty { return .empty }
        return pid == client && pid > 0 ? .client : .another(pid)
    }

    /// The token the client's running code is asked by. Its connection's own when it names the client. With none, or an
    /// empty one, the client's life as it connected (`lifeKnown`): that names one process as well, and a process that took
    /// the pid since, or became another program, is not it. Never the life the pid has as the client asks to feed: whoever
    /// has the pid by then would answer for the client. And nobody is asked where the token names another process.
    package static func token(_ named: Named, lifeKnown: Bool) -> Token? {
        switch named {
        case .client: return .connection
        case .empty, .none: return lifeKnown ? .connected : nil
        case .another: return nil
        }
    }

    /// The read pass the looks ran with (CameraFeedPass).
    package enum Pass: Equatable {
        /// Sill for Mac's pass was taken for the look.
        case taken
        /// Nobody had handed Sill Camera a pass.
        case none
        /// The system refused the pass: its errno (0 when this macOS has no such call).
        case refused(Int32)

        /// For the log's line, after a look that could not tell.
        var words: String {
            switch self {
            case .taken: return "read with Sill's pass"
            case .none: return "no read pass had come from Sill"
            case .refused(let e): return e == 0 ? "this macOS takes no read pass" : "macOS refused the read pass (errno \(e))"
            }
        }
    }

    /// What `Seen` proves.
    package enum Look: Equatable {
        /// The code that runs is Sill's.
        case sill
        /// The code that runs was looked at, and it is not Sill's: another app, another team, unsigned or changed.
        case notSill
        /// The code that runs is not the program at its path, though that program is Sill's: Sill was replaced while it was
        /// open, or a program put Sill's in its own place.
        case changed
        /// It could not be told.
        case unknown(Unknown)
    }

    package enum Unknown: Equatable {
        /// This Sill Camera is signed by no team (a development build): there is nothing to check Sill against.
        case noTeam
        /// The client's program could not be named (it quit, or the system said nothing).
        case noPath
        /// Its program is not in the Applications folder, the only place Sill Camera may read.
        case elsewhere
        /// The system refused or failed the look: this status (the running code's, else the file's).
        case status(Int32)
    }

    /// Why a client was refused, as the demand says it (`Refused.reason`) and Sill for Mac words it.
    package enum Refusal: String, Equatable, CaseIterable {
        /// Its code is not Sill's.
        case notSill
        /// The code that runs is not Sill's program at its path: Sill was replaced since it was opened.
        case changed
        /// Its program is not in the Applications folder, where Sill Camera looks for Sill.
        case elsewhere
        /// It could not be told whether this is Sill.
        case unchecked
        /// Another Sill feeds Sill Camera now.
        case busy
    }

    package enum SinkVerdict: Equatable {
        case accept
        case refuse(Refusal)
    }

    /// Sill's requirement as Sill Camera checks a client against it: Sill for Mac's identifier, a certificate Apple
    /// issued, and this Sill Camera's own team; nil when `team` is not a team (ten capital letters and digits), so
    /// nothing else can ever be written into it.
    package static func requirement(team: String) -> String? {
        guard team.unicodeScalars.count == 10,
              team.unicodeScalars.allSatisfy({ ("A"..."Z").contains($0) || ("0"..."9").contains($0) }) else { return nil }
        return "identifier \"\(sillIdentifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
    }

    /// The statuses that say the code was looked at and is not Sill's (unsigned, its signature or resources changed,
    /// its Info.plist changed, another identifier or team, an untrusted signer), as against those that say it could
    /// not be looked at (refused by the sandbox, not found, gone). Either way the client is refused; this decides only
    /// the reason. CSCommon.h's values.
    package static let notSillStatuses: Set<Int32> = [
        -67062,     // errSecCSUnsigned
        -67061,     // errSecCSSignatureFailed
        -67057,     // errSecCSResourcesNotSealed
        -67056,     // errSecCSResourcesNotFound
        -67055,     // errSecCSResourcesInvalid
        -67054,     // errSecCSBadResource
        -67050,     // errSecCSReqFailed
        -67045,     // errSecCSSignatureInvalid
        -67030,     // errSecCSInfoPlistFailed
        -67010,     // errSecCSBadMainExecutable
        -66998,     // errSecCSInvalidTeamIdentifier
        -66997,     // errSecCSBadTeamIdentifier
        -66996,     // errSecCSSignatureUntrusted
    ]

    /// The statuses that say the code that runs is not the program now at its path: another file is there since it started
    /// (another signature, or a program laid out otherwise).
    package static let replacedStatuses: Set<Int32> = [
        -67049,     // errSecCSBadObjectFormat
        -67034,     // errSecCSStaticCodeChanged
    ]

    /// The app a client's program belongs to, the one whose file Sill Camera checks: "/Applications/Sill.app" for
    /// "/Applications/Sill.app/Contents/MacOS/Sill"; nil for a program that is not an app's main executable.
    package static func bundlePath(of path: String) -> String? {
        guard let r = path.range(of: ".app/Contents/MacOS/"), !path[r.upperBound...].isEmpty,
              !path[r.upperBound...].contains("/") else { return nil }
        return String(path[..<path.index(r.lowerBound, offsetBy: 4)])
    }

    /// Whether Sill Camera may read `path` to check it: an app's main executable in the Applications folder, no "..".
    package static func fileLookable(_ path: String, in folder: String = readableFolder) -> Bool {
        path.hasPrefix(folder) && !path.split(separator: "/").contains("..") && bundlePath(of: path) != nil
    }

    /// What `s` proves: Sill only by the code that runs. Its program's file and path only tell the refusals apart, and
    /// CoreMediaIO's identifier nothing at all.
    package static func look(_ s: Seen) -> Look {
        guard let team = s.team, requirement(team: team) != nil else { return .unknown(.noTeam) }
        if let p = s.process {
            if p == 0 { return .sill }
            if notSillStatuses.contains(p) || replacedStatuses.contains(p) { return s.file == 0 ? .changed : .notSill }
        }
        guard let path = s.path, !path.isEmpty else { return .unknown(.noPath) }
        guard fileLookable(path) else { return .unknown(.elsewhere) }
        if let f = s.file, notSillStatuses.contains(f) { return .notSill }
        return .unknown(.status(s.process ?? s.file ?? 0))
    }

    /// Whether a client may feed Sill Camera: Sill by its code, and nobody else feeding.
    package static func sinkVerdict(_ look: Look, feeder: UUID?, client: UUID) -> SinkVerdict {
        switch look {
        case .notSill: return .refuse(.notSill)
        case .changed: return .refuse(.changed)
        case .unknown(.elsewhere): return .refuse(.elsewhere)
        case .unknown: return .refuse(.unchecked)
        case .sill:
            if let f = feeder, f != client { return .refuse(.busy) }
            return .accept
        }
    }

    /// The log's line for a client that asked to feed Sill Camera: the verdict, what proved it, what CoreMediaIO named
    /// it. A program outside the Applications folder is not named (its path may hold a person's name), and
    /// CoreMediaIO's identifier is cleaned (it may be the last part of any program's path).
    package static func line(_ s: Seen, verdict: SinkVerdict, feederPid: Int32? = nil) -> String {
        func status(_ v: Int32?) -> String { v.map { "status \($0)" } ?? "not tried" }
        let program = s.path.map { $0.hasPrefix(readableFolder) && !$0.split(separator: "/").contains("..") ? $0 : "a program outside \(readableFolder)" } ?? "a program it could not name"
        let named = s.signingID.map { "\"" + String($0.unicodeScalars.filter { $0.isASCII && $0.value >= 0x20 && $0.value < 0x7F && $0 != "\"" }.prefix(appIDCap).map(Character.init)) + "\"" } ?? "nothing"
        let what: String
        switch look(s) {
        case .sill: what = "the code that runs is Sill's, signed by team \(s.team ?? "?"), asked by \(s.token == .connected ? "its pid since it connected" : "its connection's audit token")"
        case .notSill: what = "it isn't Sill: its running code \(status(s.process)), its program \(program) \(status(s.file))"
        case .changed: what = "its program, \(program), is Sill's, but the code that runs isn't that program (\(status(s.process))): Sill was replaced while it was open, or this isn't Sill"
        case .unknown(.noTeam): what = "this Sill Camera is signed by no team, so it can't check who this is"
        case .unknown(.noPath): what = "it couldn't be told whether this is Sill: its program could not be named; its running code \(status(s.process))"
        case .unknown(.elsewhere): what = "its program, \(program), is outside \(readableFolder), where Sill Camera looks for Sill; its running code \(status(s.process))"
        case .unknown(.status): what = "it couldn't be told whether this is Sill: its running code \(status(s.process)), its program \(program) \(status(s.file))" + (s.pass.map { " (\($0.words))" } ?? "")
        }
        let token = tokenWords(s)
        switch verdict {
        case .accept:
            return "Sill Camera: fed by Sill (pid \(s.pid)): \(what). CoreMediaIO named it \(named).\(token)"
        case .refuse(let r):
            let busy = r == .busy ? "; another Sill\(feederPid.map { " (pid \($0))" } ?? "") feeds it" : ""
            return "Sill Camera: refused a feed from pid \(s.pid) (\(r.rawValue)): \(what)\(busy). CoreMediaIO named it \(named).\(token)"
        }
    }

    /// The line's last sentence where the client's own token did not answer: what came instead, and what was asked. Empty
    /// where it did, and for a Sill Camera signed by no team, which asks nobody.
    private static func tokenWords(_ s: Seen) -> String {
        guard s.team.flatMap(requirement(team:)) != nil, let named = s.named else { return "" }
        let came: String
        switch named {
        case .client: return ""
        case .another(let pid): return " Its connection's audit token names pid \(pid), not pid \(s.pid), so nobody was asked."
        case .none: came = "This macOS gives no audit token of its connection"
        case .empty:
            came = "Its connection's audit token is empty" + (s.passedOn.map { $0 ? ", as CoreMediaIO passed it on" : ", though CoreMediaIO didn't pass it on" } ?? "")
        }
        return " \(came); " + (s.token == .connected ? "its life since it connected was asked." : "its life since it connected isn't known, so nobody was asked.")
    }

    // MARK: The words

    /// The placeholder: "Sill Camera" over one line, at the format apps take now.
    package struct Placeholder: Equatable {
        package let title: String
        package let line: String
        package let format: Format
    }

    package enum Copy {
        package static let title = "Sill Camera"
        /// Nothing feeds Sill Camera: Sill is not running, or its Use iPhone and iPad cameras is off (Sill for Mac then
        /// does not feed it at all, docs/camera-plan.md §18 Q19, so this one line says both).
        package static let noSill = "Open Sill on this Mac and turn on Use iPhone and iPad cameras in its Settings."
        package static let off = "Turn on Use iPhone and iPad cameras in Sill’s Settings on this Mac."
        package static let unavailable = "Sill Camera isn’t available right now."
        package static let waiting = "Turn on Share Camera in Sill on your iPhone or iPad."
        /// Two sentences stand on two lines (Placeholder.draw): the second is what to do.
        package static func starting(_ name: String) -> String { "Waiting for \(name)’s camera…" }
        package static func quiet(_ name: String) -> String { "No picture is coming from \(name).\nTurn Share Camera off and on there." }
        package static func cannotShow(_ name: String) -> String { "Sill Camera can’t show \(name)’s picture.\nQuit Sill on this Mac and open it again." }
        /// A pause by its reason (CameraFormat's words: StreamProtocol, which Sill Camera does not link).
        package static func paused(_ name: String, _ why: String? = nil) -> String {
            switch why {
            // No app used it until this moment: the device is only being asked.
            case "waiting": return starting(name)
            case "background": return "\(name)’s camera is paused.\nOpen Sill there and keep it in front."
            case "multitasking": return "\(name)’s camera is paused.\nGive Sill the whole screen there."
            case "busy": return "\(name)’s camera is paused.\nAnother app there is using it."
            case "thermal": return "\(name)’s camera is paused while it cools down."
            case "denied": return "Sill isn’t allowed to use the camera on \(name).\nAllow it in Settings there."
            case "unavailable": return "\(name) has no camera Sill can use."
            default: return "\(name)’s camera is paused."
            }
        }
    }

    // MARK: The state

    /// The sink client feeding Sill Camera (Sill.app), by its client ID, and its pid (the demand's `feeder`).
    package private(set) var feeder: UUID?
    package private(set) var feederPid: Int32?
    /// The last client refused, for the demand; nil again once a Sill feeds Sill Camera.
    package private(set) var refused: Refused?
    /// What the feeder last said to show; nil until it says something.
    package private(set) var show: Show?
    package private(set) var formatIndex = 0
    package private(set) var fps = CameraFeedPolicy.defaultFps
    /// How many times apps started the source stream and have not stopped it: it runs while any does.
    package private(set) var starts = 0
    package private(set) var apps: [App] = []
    /// When the newest frame from the feeder came, and whether it went out yet.
    package private(set) var frameAt: Double?
    package private(set) var frameSent = true
    /// When anything last went out, and the placeholder that last went out.
    package private(set) var lastSentAt: Double?
    package private(set) var placeholderSent: Placeholder?
    /// What went out last, for the demand; nil while no app runs the stream.
    package private(set) var shows: Shows?
    /// Why the device's pictures are not shown though they come: said after `troubleAfter` of them in a row (one that
    /// crossed a change of size or state on its way is no trouble), at once when no sample could be made of one.
    package private(set) var trouble: Trouble?
    package static let troubleAfter = 15
    private var unshown = 0
    /// Since when an app has seen words in place of a camera that is said to be live, and whether that is `quietAfter` or more.
    private var waitingSince: Double?
    package private(set) var quiet = false
    package static let quietAfter: Double = 5

    package init() {}

    package var format: Format { Self.formats[formatIndex] }

    /// An app runs the source stream.
    package var running: Bool { starts > 0 }

    package var demand: Demand {
        Demand(running: running, width: format.width, height: format.height, fps: fps, apps: running ? apps : [],
               feeder: feederPid, refused: refused, v: Self.demandVersion, told: show == nil ? nil : true,
               shows: running ? shows?.rawValue : nil, why: running ? trouble?.word : nil)
    }

    /// How long Sill Camera waits before it asks the feeder again when it had nothing. While an app runs the stream, 5 ms:
    /// a frame waits no longer than that. While none does there are only Sill's words to hear, so four times a second; an
    /// app that starts the stream is asked for at once (SillCameraProvider). Until 2026-12-22 it asked 200 times a second
    /// all day: 3% of a processor on Noah's Mac, and Sill's answers besides.
    package var pollWait: Double { running ? 0.005 : 0.25 }
    /// An ask the feeder has not answered in this long is asked again: each ask follows the last one's answer, so one lost
    /// answer would leave the words up for good.
    package static let askWait: Double = 2

    /// What the placeholder says now.
    package var placeholder: Placeholder {
        let line: String
        if feeder == nil {
            line = Copy.noSill
        } else {
            switch show {
            case .none, .unavailable: line = Copy.unavailable
            case .off: line = Copy.off
            case .waiting: line = Copy.waiting
            case .device(let name, true, let why): line = Copy.paused(name, why)
            case .device(let name, false, _): line = trouble != nil ? Copy.cannotShow(name) : quiet ? Copy.quiet(name) : Copy.starting(name)
            }
        }
        return Placeholder(title: Copy.title, line: line, format: format)
    }

    // MARK: The events

    /// A client asks to start the sink stream (CoreMediaIO's authorizedToStartStream for the sink), and `seen` is what
    /// Sill Camera saw of it. A new feeder starts from nothing: while nobody feeds, nothing is said and no frame is kept
    /// (`sinkStop`). Whom it takes and whom it refused go into the demand.
    package mutating func sinkStart(client: UUID, seen: Seen) -> SinkVerdict {
        let v = Self.sinkVerdict(Self.look(seen), feeder: feeder, client: client)
        switch v {
        case .accept:
            feeder = client
            feederPid = seen.pid
            refused = nil
        case .refuse(let r):
            refused = Refused(pid: seen.pid, reason: r.rawValue)
        }
        return v
    }

    /// The sink stream stopped, or that client left: if it fed Sill Camera, what it said and its frames go with it.
    package mutating func sinkStop(client: UUID) {
        guard feeder == client else { return }
        feeder = nil
        feederPid = nil
        show = nil
        frameAt = nil
        frameSent = true
        afresh()
    }

    /// Another state, another feeder, or no app any more: what went wrong before is over, and so is the wait.
    private mutating func afresh() {
        unshown = 0
        trouble = nil
        waitingSince = nil
        quiet = false
    }

    /// A client left (its connection to Sill Camera closed): it no longer feeds or runs it.
    package mutating func clientLeft(_ client: UUID, pid: Int32) {
        sinkStop(client: client)
        apps.removeAll { $0.pid == pid }
    }

    /// What to show, said by `client` through its feed (`text(luma:)`): taken only from the feeder and when it reads.
    /// Anything but the same device's live camera retires the newest frame, so a lock, another user, a pause or another
    /// device never shows the last picture again. Returns whether it was taken.
    @discardableResult
    package mutating func said(_ text: String, by client: UUID) -> Bool {
        guard client == feeder, let s = Self.decode(text) else { return false }
        var keep = false
        if case .device(let name, false, _) = s, case .device(let before, false, _)? = show { keep = name == before }
        show = s
        if !keep {
            frameAt = nil
            frameSent = true
            afresh()
        }
        return true
    }

    /// An app chose a format (the source stream's active format index). Returns whether it is one Sill Camera
    /// offers; a new size retires the newest frame (it is of the old size).
    @discardableResult
    package mutating func formatChosen(_ index: Int) -> Bool {
        guard Self.formats.indices.contains(index) else { return false }
        if index != formatIndex {
            formatIndex = index
            frameAt = nil
            frameSent = true
        }
        return true
    }

    /// An app chose a frame duration.
    package mutating func frameDurationChosen(seconds: Double) {
        fps = Self.fps(frameDuration: seconds)
    }

    /// An app started the source stream. CoreMediaIO may say so once for each app that runs it (Apple's own camera
    /// extension template counts them), so the stream runs until as many stops came.
    package mutating func sourceStarted() {
        starts += 1
    }

    /// An app stopped it: the last stop ends the run, and with it the apps and what went out; a stop too many
    /// changes nothing.
    package mutating func sourceStopped() {
        starts = max(0, starts - 1)
        if starts == 0 { apps = []; lastSentAt = nil; placeholderSent = nil; shows = nil; afresh() }
    }

    /// The apps that run the source stream now (CoreMediaIO's streaming clients). Returns whether they changed.
    @discardableResult
    package mutating func appsNow(_ now: [App]) -> Bool {
        let list = Array(now.prefix(Self.appsCap))
        guard list != apps else { return false }
        apps = list
        return true
    }

    package enum FrameVerdict: Equatable {
        /// Send it now.
        case send
        /// Kept as the newest, sent at the next tick or not at all (more are queued behind it, or no app runs the
        /// stream now).
        case kept
        case notFeeder
        /// Sill.app does not say a device's camera is live now (nothing said yet, off, unavailable, waiting, or
        /// paused): a frame that crossed its state on the way is never shown.
        case notLive
        case wrongSize
        case wrongFormat
    }

    /// A frame from the sink: only the feeder's, while it says a device's camera is live, of the format apps take
    /// now, in NV12. `more`: CoreMediaIO says more frames wait behind it, so only the last of them goes (latency
    /// first).
    package mutating func frame(from client: UUID, width: Int, height: Int, pixelFormat: UInt32, more: Bool,
                                at now: Double) -> FrameVerdict {
        guard client == feeder else { return .notFeeder }
        guard case .device(_, false, _)? = show else { return refuse(.notLive, for: .notLive) }
        guard pixelFormat == Self.pixelFormat else { return refuse(.wrongFormat, for: .format) }
        guard width == format.width, height == format.height else { return refuse(.wrongSize, for: .size) }
        unshown = 0
        waitingSince = nil
        quiet = false
        frameAt = now
        guard running, !more else {
            frameSent = false
            return .kept
        }
        frameSent = true
        lastSentAt = now
        placeholderSent = nil
        return .send
    }

    private mutating func refuse(_ verdict: FrameVerdict, for why: Trouble) -> FrameVerdict {
        unshown += 1
        if unshown >= Self.troubleAfter { trouble = why }
        return verdict
    }

    /// The picture that was to go out went. Returns whether the demand changed with it.
    package mutating func pictureSent() -> Bool {
        defer { shows = .picture; trouble = nil }
        return shows != .picture || trouble != nil
    }

    /// The words that were to go out went. Returns whether the demand changed with it.
    package mutating func wordsSent() -> Bool {
        defer { shows = .words }
        return shows != .words
    }

    /// No sample could be made of the picture that was to go out: it is retired, so the words come back, and they and the
    /// demand say so. Returns whether that is new.
    package mutating func unsendable(_ status: Int32) -> Bool {
        frameAt = nil
        frameSent = true
        lastSentAt = nil
        defer { trouble = .status(status) }
        return trouble != .status(status)
    }

    package enum Send: Equatable {
        /// The newest frame (again, or for the first time if it was kept).
        case frame
        case placeholder(Placeholder)
    }

    /// The feed's timer: what goes out now, if anything. While an app runs the stream, something goes out at least
    /// once a frame duration (with half a tick of slack): the newest frame while it is under `frameLifetime` old,
    /// else the placeholder, at once when its words or size change.
    package mutating func tick(at now: Double) -> Send? {
        guard running else { return nil }
        let due = lastSentAt.map { now - $0 >= 1 / Double(fps) - Self.tickInterval / 2 } ?? true
        if feeder != nil, let at = frameAt, now - at < Self.frameLifetime {
            guard !frameSent || due else { return nil }
            frameSent = true
            lastSentAt = now
            placeholderSent = nil
            return .frame
        }
        if case .device(_, false, _)? = show, trouble == nil {
            if waitingSince == nil { waitingSince = now }
            quiet = now - (waitingSince ?? now) >= Self.quietAfter
        }
        let p = placeholder
        guard due || p != placeholderSent else { return nil }
        lastSentAt = now
        placeholderSent = p
        return .placeholder(p)
    }
}
