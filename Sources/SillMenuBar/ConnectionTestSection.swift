import AppKit
import SillHostCore
import StreamProtocol
import SwiftUI

/// Settings › Devices › Connection Test (docs/connection-test-plan.md): Test This Mac…, its link, its way to the router and the
/// internet with no device needed, and the last test a device ran with this Mac, whose result the device sent here. Nothing runs
/// until a button is pressed. The words are ConnectionTest.Words', the device's own.
struct ConnectionTestSection: View {
    let last: ConnectionTestNote?
    /// Nil where the host does not run.
    let testThisMac: () async -> ConnectionTest.Report?
    /// This Mac's radio leaves its Wi-Fi for moments now, and a device feels it (HostStatusSnapshot.radioLeaves).
    var radioLeaves = false
    var now: Date?

    private struct Shown: Identifiable { let id = UUID(); let note: ConnectionTestNote }
    @State private var shown: Shown?
    @State private var testing = false

    var body: some View {
        Section {
            LabeledContent {
                HStack(spacing: 8) {
                    if testing { ProgressView().controlSize(.small) }
                    Button("Test This Mac…") {
                        testing = true
                        Task { @MainActor in
                            let report = await testThisMac()
                            testing = false
                            if let report { shown = Shown(note: ConnectionTestNote(report: report, device: "")) }
                        }
                    }
                    .disabled(testing)
                }
            } label: {
                Text("This Mac")
                Text("Its link, its way to the router and the internet")
            }
            if radioLeaves { Warning(ConnectionTest.Words.radioLeaves(String(localized: "This Mac"))) }
            if let last {
                LabeledContent {
                    HStack(spacing: 8) {
                        TestVerdictLabel(verdict: ConnectionTest.overall(last.report)?.verdict)
                        Button("Show…") { shown = Shown(note: last) }
                    }
                } label: {
                    Text("With \(last.device)")
                    Text(Self.when(last.report, now: now ?? Date()))
                }
            }
        } header: {
            Text("Connection Test")
        } footer: {
            Footnote(String(localized: "To test a device with this Mac, start on the device: Settings › Connection and Security › Connection Test."))
        }
        .sheet(item: $shown) { s in ConnectionTestResult(note: s.note, now: now) { shown = nil } }
    }

    /// "Today at 9:12 AM".
    static func when(_ r: ConnectionTest.Report, now: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium; f.timeStyle = .short; f.doesRelativeDateFormatting = true
        return f.string(from: Date(timeIntervalSince1970: r.at))
    }
}

/// A verdict's sign and word, in colours that read on a window in both appearances.
struct TestVerdictLabel: View {
    let verdict: ConnectionTest.Verdict?
    /// The part it stands beside; nil: the whole connection.
    var of: ConnectionTest.Part?
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: Self.symbol(verdict)).accessibilityHidden(true)
            Text(ConnectionTest.Words.word(verdict, of: of))
        }
        .foregroundStyle(Self.colour(verdict))
        .fixedSize()
    }

    static func symbol(_ v: ConnectionTest.Verdict?) -> String {
        switch v {
        case .good: return "checkmark.circle.fill"
        case .fair: return "exclamationmark.triangle.fill"
        case .poor: return "xmark.octagon.fill"
        case nil: return "minus.circle.fill"
        }
    }
    static func colour(_ v: ConnectionTest.Verdict?) -> Color {
        switch v {
        case .good: return .green
        case .fair: return .orange
        case .poor: return .red
        case nil: return .secondary
        }
    }
}

/// The result in a sheet: the answer, what to do, each part, and every figure behind All Figures.
struct ConnectionTestResult: View {
    let note: ConnectionTestNote
    var now: Date?
    let done: () -> Void
    @State var figures = false
    @State private var copied = false

    private typealias Words = ConnectionTest.Words
    private var report: ConnectionTest.Report { note.report }
    private var viewer: ConnectionTest.Viewer { .mac(device: note.device, kind: ConnectionTest.Viewer.kind(ofModel: report.device.model), frameRates: rates) }
    /// What the tested device's own Frame Rate row has.
    private var rates: [Int] { SettingsChoices.even(SettingsChoices.maxFPS, screen: nil, phone: ConnectionTest.Viewer.kind(ofModel: report.device.model) == "iPhone") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Words.title).font(.title3.weight(.semibold))
                Text([report.macAlone == true ? String(localized: "This Mac alone") : String(localized: "With \(note.device)"), ConnectionTestSection.when(report, now: now ?? Date())].joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { if figures { all } else { summary } }
            }
            .scrollBounceBehavior(.basedOnSize)
            HStack {
                Button(copied ? Words.copied : Words.copy) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Words.copyText(report, when: Self.stamp(report), frameRates: rates), forType: .string)
                    copied = true
                }
                .help(Words.copyNote)
                Button(figures ? String(localized: "Back to the Result") : "\(Words.allFigures)…") { figures.toggle() }
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: figures ? 560 : 500)
    }

    @ViewBuilder private var summary: some View {
        let overall = ConnectionTest.overall(report)
        card {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: TestVerdictLabel.symbol(overall?.verdict)).foregroundStyle(TestVerdictLabel.colour(overall?.verdict)).accessibilityHidden(true)
                    Text(Words.headline(report))
                }
                .font(.title3.weight(.semibold))
                Text(Words.answer(report, viewer)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
        }
        let todo = Words.advice(report, viewer)
        if !todo.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(Words.whatToDo).font(.headline)
                card {
                    ForEach(todo, id: \.self) { line in
                        if line != todo.first { Divider().padding(.leading, 12) }
                        Text(line).fixedSize(horizontal: false, vertical: true).padding(12)
                    }
                }
            }
        }
        let parts: [ConnectionTest.Part] = report.macAlone == true ? [.mac, .internet] : ConnectionTest.Part.allCases
        card {
            ForEach(parts, id: \.self) { p in
                if p != parts.first { Divider().padding(.leading, 12) }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Words.part(p, viewer))
                        Text(Words.line(p, report, viewer)).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    TestVerdictLabel(verdict: ConnectionTest.verdict(p, report), of: p)
                }
                .padding(12)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private var all: some View {
        ForEach(Words.figures(report, viewer), id: \.part) { s in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(s.title).font(.headline)
                    Spacer()
                    TestVerdictLabel(verdict: s.verdict, of: s.part)
                }
                card {
                    VStack(spacing: 6) {
                        ForEach(s.rows, id: \.name) { row in
                            HStack(alignment: .firstTextBaseline) {
                                Text(row.name).foregroundStyle(.secondary)
                                Spacer(minLength: 12)
                                Text(row.value).monospacedDigit().multilineTextAlignment(.trailing).textSelection(.enabled)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .quaternarySystemFill)))
    }

    private static func stamp(_ r: ConnectionTest.Report) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f.string(from: Date(timeIntervalSince1970: r.at))
    }
}

extension ConnectionTestNote {
    /// For the previews and `-SillRenderPreviews`: a good test and one with a weak spot, every figure made up.
    static func sample(weak: Bool, at: Date) -> ConnectionTestNote {
        var r = ConnectionTest.Report(at: at.timeIntervalSince1970)
        func trips(_ a: Double, _ b: Double, _ c: Double, _ n: Int = 20) -> ConnectionTest.Trips { .init(middle: a, most: b, worst: c, jitter: 0.8, sent: n, lost: 0) }
        r.device.link = "wifi"; r.device.wifi = 6; r.device.quality = "good"; r.device.router = trips(3.1, 5, 8); r.device.online = true
        r.device.model = "iPhone19,4"; r.device.system = "27.2"; r.device.app = "0.8.0 (1)"; r.device.heat = "normal"; r.device.lowPower = false
        var m = ConnectionTest.Side()
        m.link = weak ? "wifi" : "ethernet"; m.router = weak ? trips(22, 90, 140) : trips(0.8, 1, 1.4); m.directWireless = weak; m.firewall = "allows"
        if weak { m.band = "5"; m.wifi = 6; m.channel = 36; m.width = 80; m.rate = 72; m.signal = -78; m.noise = -92 } else { m.speed = 1000; m.wifiOn = true }
        m.lowPower = false; m.heat = "normal"; m.online = true; m.model = "Mac16,10"; m.system = "27.3"; m.app = "0.8.0 (41)"
        r.mac = m
        r.between.trips = weak ? trips(26, 90, 148, 50) : trips(4.2, 6, 9.1, 50); r.between.busy = weak ? trips(27, 88, 148, 40) : trips(5, 9, 11.7, 40)
        r.between.down = weak ? 61 : 412; r.between.up = weak ? 48 : 365; r.between.resent = weak ? 2.4 : 0.1
        r.picture.width = 2804; r.picture.height = 1700; r.picture.fps = 120; r.picture.mbps = 80; r.picture.bitrate = 40_000_000
        r.picture.sent = 120; r.picture.shown = weak ? 91 : 119.9; r.picture.encodeMs = 3.1; r.picture.encodeMaxMs = 5.6
        r.picture.toScreen = weak ? 58 : 19; r.picture.give = 2; r.picture.lead = 8
        r.picture.encoded = 120; r.picture.arrived = r.picture.shown
        return ConnectionTestNote(report: r, device: "Kitchen iPhone")
    }
}
