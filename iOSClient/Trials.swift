#if DEBUG
import Foundation

/// What Trials knows (2026-12-28; Noah, of seven tools: "Work on all 7 of these suggestions."): the things to try by hand
/// in a test build, and what came of each. In DEBUG builds alone: this whole file is inside `#if DEBUG`, and the project's
/// Release configuration leaves it, TrialsPage.swift and Trials.json out (`EXCLUDED_SOURCE_FILE_NAMES`), so no build people
/// get has any of it; Tests/checks/trials holds both, and Scripts/release-ios.sh refuses an app with the list in it.
///
/// The list is Trials.json in the app's bundle. The one in the repository is empty, and an empty list shows nothing:
/// `Scripts/trials.py make` writes a real one into an assembled test tree before it is built, from the agents' hand-backs
/// and the drafts' own "Only you can do these". The answers are kept on the device as they are given, one record for each
/// tree, and go to the Mac as an ordinary file with Sill's own Send Files (TrialsPage), where `Scripts/trials.py read`
/// prints them. Nothing here is on the wire: no kind, no field.
///
/// In English alone, like the rest of what only a DEBUG build shows (docs/steps/2026-12-28-trials-screen.md).
///
/// Pure (Foundation), so Tests/checks/trials compiles it alone.
enum Trials {
    /// The form of both files. A list or a record in a later form is not read rather than read wrong.
    static let form = 1

    /// The tree a build was made from, shown on top of the page and written in every answer file.
    struct Tree: Codable, Equatable {
        /// Its branch ("test-all-1227g") and its commit, short.
        var name: String
        var commit: String
        /// When the list was made for it, in words as they are shown ("December 28, 1:50 AM").
        var made: String
        /// The Sill for Mac that goes with it, if its number was given ("0.7.1 (4580)").
        var mac: String?
    }

    struct Trial: Codable, Equatable, Identifiable {
        /// The draft's number and a short digest of the trial's words: the same trial keeps it from tree to tree.
        var id: String
        /// The pull request it belongs to, if it has one, and what that does in plain words: the group's heading.
        var draft: Int?
        var about: String
        var title: String
        /// How long it takes, as it was written ("One minute").
        var time: String?
        /// What to do, and what to see when it is right; a line for each step.
        var steps: String
        /// What failure looks like. Empty when nobody wrote it: the page then says so.
        var wrong: String
    }

    struct Book: Codable, Equatable {
        var form: Int
        var tree: Tree
        var trials: [Trial]
    }

    enum Verdict: String, Codable, CaseIterable {
        case pass, fail, skip
    }

    /// What was said of one trial. It carries the trial's own words, so a file of answers reads without the list.
    struct Answer: Codable, Equatable {
        var id: String
        var draft: Int?
        var title: String
        /// Nil: a note alone, on a trial still to do.
        var verdict: Verdict?
        var note: String
        var at: Date
    }

    /// The answers for one tree, as the device keeps them.
    struct Record: Codable, Equatable {
        var form: Int
        var tree: Tree
        /// How many trials the tree's list has.
        var total: Int
        var answers: [Answer]
        /// Counts every change; `sent` is the count the Mac last kept. More changes than that: something is still to send.
        var changes: Int
        var sent: Int

        init(tree: Tree, total: Int) {
            form = Trials.form
            self.tree = tree
            self.total = total
            answers = []
            changes = 0
            sent = 0
        }

        var unsent: Bool { changes > sent }

        /// The Mac kept a file made when `changes` was `count`. What was said since is still to send.
        mutating func kept(_ count: Int) { sent = max(sent, min(count, changes)) }

        func answer(_ trial: Trial) -> Answer? { answers.first { $0.id == trial.id } }

        /// Pass, Fail or Skip tapped: the same one again takes it back. The note stays either way.
        mutating func say(_ verdict: Verdict, of trial: Trial, at now: Date) {
            let was = answer(trial)
            put(was?.verdict == verdict ? nil : verdict, was?.note ?? "", trial, now)
        }

        mutating func note(_ text: String, of trial: Trial, at now: Date) {
            let was = answer(trial)
            guard text != was?.note ?? "" else { return }
            put(was?.verdict, text, trial, now)
        }

        /// An answer with neither a verdict nor a note is none.
        private mutating func put(_ verdict: Verdict?, _ note: String, _ trial: Trial, _ now: Date) {
            changes += 1
            let blank = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let new = verdict == nil && blank ? nil
                : Answer(id: trial.id, draft: trial.draft, title: trial.title, verdict: verdict, note: note, at: now)
            if let i = answers.firstIndex(where: { $0.id == trial.id }) {
                if let new { answers[i] = new } else { answers.remove(at: i) }
            } else if let new {
                answers.append(new)
            }
        }

        func count(_ verdict: Verdict) -> Int { answers.filter { $0.verdict == verdict }.count }
        var done: Int { answers.filter { $0.verdict != nil }.count }
    }

    /// What goes to the Mac: a record with the device and the app it was said on.
    struct Results: Codable, Equatable {
        var form: Int
        var tree: Tree
        /// The device's model as iOS names it ("iPhone19,4"), its system, the app's version and build, and when the file was made.
        var device: String
        var system: String
        var app: String
        var saved: Date
        var total: Int
        var answers: [Answer]

        init(_ record: Record, device: String, system: String, app: String, saved: Date) {
            form = Trials.form
            tree = record.tree
            self.device = device
            self.system = system
            self.app = app
            self.saved = saved
            total = record.total
            answers = record.answers
        }
    }

    // MARK: - The list

    /// The list in the bundle, or nil where there is nothing to show: no file, one that is not a list, one in another form,
    /// or one with no trials (the repository's own).
    static func book(_ data: Data?) -> Book? {
        guard let data, let book = try? coder.decode(Book.self, from: data), book.form == form, !book.trials.isEmpty,
              Set(book.trials.map(\.id)).count == book.trials.count else { return nil }
        return book
    }

    /// The trials of one draft, under its heading.
    struct Group: Equatable, Identifiable {
        var id: String
        var heading: String
        var trials: [Trial]
    }

    /// The list by draft, each where its first trial stands, its trials in their order.
    static func groups(_ trials: [Trial]) -> [Group] {
        var out: [Group] = []
        for t in trials {
            let id = t.draft.map(String.init) ?? t.about
            if let i = out.firstIndex(where: { $0.id == id }) {
                out[i].trials.append(t)
            } else {
                // The words first, the number after them (Noah, 2026-12-25).
                let heading = [t.about, t.draft.map { "#\($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                out.append(Group(id: id, heading: heading, trials: [t]))
            }
        }
        return out
    }

    /// The trial to open: the first one still to do after `last` as the page shows them, or from the top again; none when
    /// all are done.
    static func next(_ trials: [Trial], _ record: Record, after last: String? = nil) -> String? {
        let shown = groups(trials).flatMap(\.trials)
        let from = last.flatMap { l in shown.firstIndex { $0.id == l } }.map { $0 + 1 } ?? 0
        return (shown[from...] + shown[..<from]).first { record.answer($0)?.verdict == nil }?.id
    }

    // MARK: - The files

    /// A record as it is stored, one file for each tree.
    static func recordName(_ tree: Tree) -> String { plain(tree.commit) + ".json" }
    static func record(_ data: Data?) -> Record? {
        guard let data, let record = try? coder.decode(Record.self, from: data), record.form == form else { return nil }
        return record
    }

    /// The name of a file of answers: the tree, the device and the second, so no two are the same and none has a character
    /// a file's name can't hold ("Sill Trials f0924a0d6 iPhone19,4 2026-12-28 04.20.13.json").
    static func resultsName(_ results: Results, zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return "\(resultsPrefix) \(plain(results.tree.commit)) \(plain(results.device)) \(f.string(from: results.saved)).json"
    }
    static let resultsPrefix = "Sill Trials"

    static func encoded<T: Encodable>(_ value: T) -> Data? {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return try? e.encode(value)
    }

    private static var coder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// Letters, digits, spaces, dots, commas and dashes of `s`, at most 40 of them, never a dot first; "unknown" for none.
    static func plain(_ s: String) -> String {
        let ok = s.unicodeScalars.filter { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || " .,-_".unicodeScalars.contains($0)) }
        let cut = String(String.UnicodeScalarView(ok)).trimmingCharacters(in: CharacterSet(charactersIn: " .")).prefix(40)
        let out = String(cut).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return out.isEmpty ? "unknown" : out
    }

    // MARK: - The words

    enum Copy {
        static let title = "Trials"
        static let noWrong = "Nobody wrote down what failure looks like here. Say what you saw in the note."
        static let note = "Note: what you saw, and when"
        static let copy = "Copy Answers"
        static let failure = "What failure looks like"
        static let notDone = "Not done"

        static func verdict(_ v: Verdict) -> String {
            switch v {
            case .pass: return "Pass"
            case .fail: return "Fail"
            case .skip: return "Skip"
            }
        }

        /// "Nothing answered yet, 8 to try", "3 of 8 done, 1 failed", "All 8 done".
        static func progress(_ r: Record) -> String {
            let failed = r.count(.fail)
            let tail = failed > 0 ? ", \(failed) failed" : ""
            if r.done == 0 { return "Nothing answered yet, \(r.total) to try" }
            if r.done >= r.total { return "All \(r.total) done" + tail }
            return "\(r.done) of \(r.total) done" + tail
        }

        static func treeLine(_ t: Tree) -> String { "\(t.commit), made \(t.made)" }
        static func macLine(_ t: Tree) -> String? { t.mac.map { "Goes with Sill for Mac \($0)" } }

        /// Where the answers stand, at the page's foot. `sends`: the Mac takes files from this device now.
        static func sending(_ unsent: Bool, sends: Bool, mac: String, device: String) -> String {
            if !unsent { return "Your answers go to \(mac) as a file when you close this page." }
            return sends ? "Close this page and your answers go to \(mac) as a file."
                : "\(mac) isn’t taking files from this \(device) right now. Your answers stay here, and go the next time you close this page while it does."
        }

        /// All of it as text, for Copy Answers.
        static func text(_ r: Results) -> String {
            var lines = ["Trials: \(r.tree.name) \(r.tree.commit), \(r.device), \(r.system), Sill \(r.app)"]
            for a in r.answers {
                let draft = a.draft.map { " (#\($0))" } ?? ""
                let note = a.note.trimmingCharacters(in: .whitespacesAndNewlines)
                lines.append("\(a.verdict.map(verdict) ?? "Note"): \(a.title)\(draft)" + (note.isEmpty ? "" : ": \(note)"))
            }
            lines.append("\(max(0, r.total - r.answers.filter { $0.verdict != nil }.count)) not answered")
            return lines.joined(separator: "\n")
        }
    }
}
#endif
