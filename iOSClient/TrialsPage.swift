#if DEBUG
import Combine
import SwiftUI
import UIKit

// Trials (Trials.swift) on the screen, in DEBUG builds alone: its row over Settings' version line, its page, and what keeps
// the answers and hands them to Send Files. With no trials in the bundle there is no row, no page and nothing read again.

/// The trials of this build and what was said of them: read once, kept in Application Support/Trials at each answer. Main thread.
final class TrialsBoard: ObservableObject {
    static let shared = TrialsBoard()

    let book: Trials.Book?
    @Published private(set) var record: Trials.Record
    /// The page is up (HostSettingsPanel's sheet). DEBUG `-SillTrials` opens it at once, for a photo.
    @Published var shown: Bool
    /// The transfer whose end is waited for: its file's name, and what each record in it had counted.
    private var going: (name: String, counts: [String: Int])?
    private var watch: AnyCancellable?

    private init() {
        // `-SillTrials sample` (or `answered`): a made-up list for the harness, nothing kept and nothing sent. `page`: the bundle's own, open;
        // `note`: that with the cursor in the open trial's note a second later, as Fail puts it there.
        let asked = UserDefaults.standard.string(forKey: "SillTrials"), sample = asked == "page" || asked == "note" ? nil : asked
        let data = sample == nil ? Bundle.main.url(forResource: "Trials", withExtension: "json").flatMap { try? Data(contentsOf: $0) } : nil
        let book = sample == nil ? Trials.book(data) : TrialsSample.book
        self.book = book
        isSample = sample != nil
        shown = asked != nil && asked != "row"
        guard let book else { record = Trials.Record(tree: .init(name: "", commit: "", made: ""), total: 0); return }
        var record = Trials.Record(tree: book.tree, total: book.trials.count)
        if sample == nil, let kept = Self.read(Trials.recordName(book.tree)) {
            record = kept
            record.tree = book.tree
            record.total = book.trials.count
        }
        if let sample, sample != "sample" { TrialsSample.answer(&record) }
        self.record = record
    }

    private let isSample: Bool

    func say(_ verdict: Trials.Verdict, of trial: Trials.Trial) { record.say(verdict, of: trial, at: Date()); keep() }
    func note(_ text: String, of trial: Trials.Trial) { record.note(text, of: trial, at: Date()); keep() }

    // MARK: Kept on the device

    private static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Trials", isDirectory: true)
    }

    private static func read(_ name: String) -> Trials.Record? {
        folder.flatMap { Trials.record(try? Data(contentsOf: $0.appendingPathComponent(name))) }
    }

    private static func write(_ record: Trials.Record) {
        guard let folder, let data = Trials.encoded(record) else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent(Trials.recordName(record.tree)), options: .atomic)
        } catch {
            print("trials: an answer could not be kept: \(error.localizedDescription)")
        }
    }

    private func keep() { if !isSample { Self.write(record) } }

    /// Every record with something the Mac has not kept: this build's, and those of the builds before it.
    private var owed: [Trials.Record] {
        let names = Self.folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let earlier = names.sorted().filter { $0 != Trials.recordName(record.tree) }.compactMap(Self.read)
        return (earlier + [record]).filter(\.unsent)
    }

    // MARK: To the Mac

    private static func results(_ record: Trials.Record) -> Trials.Results {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?", build = info?["CFBundleVersion"] as? String ?? "?"
        return Trials.Results(record, device: model, system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
                              app: "\(version) (\(build))", saved: Date())
    }

    /// "iPhone19,4", as the Mac's log names it.
    private static let model: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    /// The page closed: what is owed goes as files with Send Files' own way, where the Mac takes files now; else it stays owed.
    /// They count as sent only once the Mac says it kept them.
    func send(_ client: StreamClient) {
        guard !isSample, going == nil, client.filesOffering == .yes else { return }
        var sources: [DeviceFiles.Source] = [], counts: [String: Int] = [:]
        for record in owed {
            let results = Self.results(record), name = Trials.resultsName(results)
            let folder = DeviceFiles.outbox.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let file = folder.appendingPathComponent(name)
            guard let data = Trials.encoded(results), (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
                  (try? data.write(to: file)) != nil else { continue }
            sources.append(DeviceFiles.Source(url: file, name: name, ownCopy: true, type: "public.json"))
            counts[Trials.recordName(record.tree)] = record.changes
        }
        guard let first = sources.first else { return }
        going = (first.name, counts)
        watch = client.$fileOut.$value.sink { [weak self] out in self?.heard(out) }
        client.sendFiles(sources)
        print("trials: sending \(sources.count) \(sources.count == 1 ? "file" : "files") of answers")
    }

    private func heard(_ out: OutgoingFiles?) {
        guard let going, let out, out.names.contains(going.name), out.isOver else { return }
        self.going = nil
        // Not from inside its own sink.
        DispatchQueue.main.async { self.watch = nil }
        guard case .done = out.phase else { return }
        for (name, count) in going.counts {
            if name == Trials.recordName(record.tree) {
                record.kept(count)
                keep()
            } else if var earlier = Self.read(name) {
                earlier.kept(count)
                Self.write(earlier)
            }
        }
        print("trials: the Mac kept the answers")
    }

    func copy() { StreamClient.copyFromSill(Trials.Copy.text(Self.results(record))) }
}

/// Trials over the version line on Settings' first screen, only in a build that has any.
struct TrialsRow: View {
    @ObservedObject private var board = TrialsBoard.shared
    var body: some View {
        if board.book != nil {
            Rows {
                Button { board.shown = true } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Trials.Copy.title).foregroundStyle(Palette.text)
                            Text(Trials.Copy.progress(board.record)).font(.footnote).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .rowFrame()
            }
            .padding(.bottom, 12)
        }
    }
}

/// The page as a sheet over the Settings pane: on the panel once, never in its rows, which are laid out twice.
struct TrialsSheet: ViewModifier {
    let client: StreamClient
    @ObservedObject private var board = TrialsBoard.shared
    func body(content: Content) -> some View {
        content.sheet(isPresented: $board.shown) {
            if let book = board.book { TrialsPage(client: client, board: board, book: book) }
        }
    }
}

/// The page: the tree on top, then each draft's trials, one open at a time with what to do, what failure looks like, a note
/// and Pass, Fail and Skip. It opens at the first trial still to do, so it goes on where it was left: a trial is done on
/// the stream, with this closed. Closing it, by Done or a swipe down, sends the answers. Dark as the app; nothing in it is animated.
struct TrialsPage: View {
    @ObservedObject var client: StreamClient
    @ObservedObject var board: TrialsBoard
    let book: Trials.Book
    @ObservedObject private var ownFields = OwnFieldBoard.shared
    @State private var open: String?
    @State private var placed = false
    @FocusState private var noting: String?
    @Environment(\.dismiss) private var dismiss

    private var mac: String { client.macName.isEmpty ? "the Mac" : client.macName }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(book.tree.name).font(.headline).foregroundStyle(Palette.text)
                            Text(Trials.Copy.treeLine(book.tree)).font(.footnote).foregroundStyle(Palette.muted)
                            if let line = Trials.Copy.macLine(book.tree) { Text(line).font(.footnote).foregroundStyle(Palette.muted) }
                            Text(Trials.Copy.progress(board.record)).foregroundStyle(Palette.text).padding(.top, 4)
                        }
                        .listRowBackground(Palette.control)
                    }
                    ForEach(Trials.groups(book.trials)) { group in
                        Section {
                            ForEach(group.trials) { trial in
                                row(trial, reader)
                                    .listRowBackground(Palette.control)
                                    .id(trial.id)
                            }
                        } header: {
                            Text(group.heading).textCase(nil).foregroundStyle(Palette.muted)
                        }
                    }
                    Section {
                        Button(Trials.Copy.copy, action: board.copy).listRowBackground(Palette.control)
                    } footer: {
                        Text(Trials.Copy.sending(board.record.unsent, sends: client.filesOffering == .yes, mac: mac, device: StreamClient.deviceWord))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .listStyle(.insetGrouped)
                // iOS ends a sheet's rows over its own keyboard alone.
                .modifier(ClearOfKeyboard(top: ownFields.top))
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .background(Palette.bar)
                .navigationTitle(Trials.Copy.title)
                .navigationBarTitleDisplayMode(.inline)
                // Laptop Keyboard's keys came over the note: its trial ends above them, Pass, Fail and Skip in reach.
                .onChange(of: ownFields.top) { _, top in
                    if top != nil, let noting { DispatchQueue.main.async { reader.scrollTo(noting, anchor: .bottom) } }
                }
                .onAppear {
                    guard !placed else { return }
                    placed = true
                    if UserDefaults.standard.string(forKey: "SillTrials") == "note" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { noting = open } }
                    open = Trials.next(book.trials, board.record)
                    if board.record.done > 0, let open { DispatchQueue.main.async { reader.scrollTo(open, anchor: .top) } }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
        .onDisappear {
            // Also when Settings went from under it (the connection ended): the next Settings doesn't open on it.
            board.shown = false
            board.send(client)
        }
    }

    @ViewBuilder private func row(_ trial: Trials.Trial, _ reader: ScrollViewProxy) -> some View {
        let answer = board.record.answer(trial), isOpen = open == trial.id
        VStack(alignment: .leading, spacing: 12) {
            Button { open = isOpen ? nil : trial.id } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    mark(answer?.verdict)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trial.title).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
                        if let time = trial.time { Text(time).font(.footnote).foregroundStyle(Palette.muted) }
                        if !isOpen, let note = answer?.note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Palette.accent).lineLimit(2) }
                    }
                    Spacer(minLength: 8)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(answer?.verdict.map(Trials.Copy.verdict) ?? Trials.Copy.notDone)
            if isOpen {
                if !trial.steps.isEmpty { Text(trial.steps).font(.subheadline).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(Trials.Copy.failure).font(.footnote.weight(.medium)).foregroundStyle(Palette.muted)
                    Text(trial.wrong.isEmpty ? Trials.Copy.noWrong : trial.wrong).font(.subheadline).foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField(Trials.Copy.note, text: Binding(get: { board.record.answer(trial)?.note ?? "" }, set: { board.note($0, of: trial) }), axis: .vertical)
                    .typedOnLaptopKeyboard()
                    .font(.subheadline)
                    .foregroundStyle(Palette.text)
                    .focused($noting, equals: trial.id)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.bar))
                HStack(spacing: 8) {
                    ForEach(Trials.Verdict.allCases, id: \.self) { v in
                        Button { say(v, of: trial, reader) } label: {
                            Text(Trials.Copy.verdict(v))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(answer?.verdict == v ? Palette.bar : Palette.text)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(answer?.verdict == v ? Self.color(v) : Palette.thumbTitleBar))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(answer?.verdict == v ? .isSelected : [])
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// Pass and Skip go on to the next trial still to do. Fail stays, with the note ready: what was seen is the point of it.
    private func say(_ v: Trials.Verdict, of trial: Trials.Trial, _ reader: ScrollViewProxy) {
        board.say(v, of: trial)
        guard board.record.answer(trial)?.verdict == v else { return }
        if v == .fail { noting = trial.id; return }
        noting = nil
        open = Trials.next(book.trials, board.record, after: trial.id)
        if let open { DispatchQueue.main.async { reader.scrollTo(open, anchor: .top) } }
    }

    @ViewBuilder private func mark(_ v: Trials.Verdict?) -> some View {
        let symbol: String = switch v {
        case .pass: "checkmark.circle.fill"
        case .fail: "xmark.circle.fill"
        case .skip: "minus.circle.fill"
        case nil: "circle"
        }
        Image(systemName: symbol).foregroundStyle(v.map(Self.color) ?? Palette.muted).accessibilityHidden(true)
    }

    private static func color(_ v: Trials.Verdict) -> Color {
        switch v {
        case .pass: return TestLook.good
        case .fail: return TestLook.poor
        case .skip: return Palette.barLabel
        }
    }
}

/// The harness's list (`-SillTrials sample`, `answered`, `row`): words of real drafts, never a real tree.
enum TrialsSample {
    static let book = Trials.Book(form: Trials.form, tree: .init(name: "sample-tree", commit: "0123456789", made: "December 28, 1:50 AM", mac: "0.7.1 (4580)"), trials: [
        .init(id: "770-a", draft: 770, about: "The laptop layout with the iPhone Duo open flat too", title: "Turn it on", time: "One minute",
              steps: "Settings › Keyboard and Dictation: turn on Laptop Keyboard, then Use When Open Flat right under it. Close Settings with the Duo open flat and upright.\nRight: the picture on the top half, the Mac keyboard and trackpad below.",
              wrong: "The window bar and the big trackpad, as before."),
        .init(id: "770-b", draft: 770, about: "The laptop layout with the iPhone Duo open flat too", title: "Fold it half way like a laptop, then open it again", time: "Half a minute",
              steps: "Right: nothing on the screen moves.", wrong: "Anything jumps or flashes."),
        .init(id: "771-a", draft: 771, about: "Force, Game, Siri, Alerts and Controls say when they really opened", title: "Force", time: nil,
              steps: "Press it once. You should see the Force Quit window with your open apps. Close it, don't quit anything.",
              wrong: "A line says your Mac didn't open it, or an app quits."),
        .init(id: "771-b", draft: 771, about: "Force, Game, Siri, Alerts and Controls say when they really opened", title: "Dark", time: nil,
              steps: "Press it, then again. The Mac goes dark or light, and back.", wrong: ""),
    ])

    static func answer(_ record: inout Trials.Record) {
        let now = Date(timeIntervalSince1970: 1_798_449_600)
        record.say(.pass, of: book.trials[0], at: now)
        record.say(.fail, of: book.trials[1], at: now)
        record.note("The key row flashed once as it opened, 4:20", of: book.trials[1], at: now)
    }
}
#endif
