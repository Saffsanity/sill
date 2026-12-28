import StreamProtocol
import SwiftUI
import UIKit

/// Connection Test's two pages in Settings (docs/connection-test-plan.md): the test (Start Test; the steps as they run, with
/// Stop; the answer, the way drawn between the two, what to do, each part, Copy Results), and All Figures behind it. Its words
/// are ConnectionTest.Words'. HostSettingsPanel puts each group on the page its layout has for it (`Group`).
struct ConnectionTestRows: View {
    enum Group { case top, parts, more, figuresFirst, figuresRest }

    let group: Group
    @ObservedObject var tester: ConnectionTester
    /// "iPhone" or "iPad", the Mac's name, and the symbol of its kind (MacIcon).
    let device: String
    let mac: String
    let macSymbol: String
    /// The Frame Rates its Mac takes from this device (SettingsChoices.frameRates).
    let frameRates: [Int]
    /// The qualities it takes (SettingsChoices.qualities).
    let qualities: [QualityPreset]
    /// Opens All Figures.
    let openFigures: () -> Void
    /// All Figures is open: on two pages side by side it is beside this row, which is marked.
    var figuresOpen = false
    /// A test is about to start.
    var starts: () -> Void = {}

    @State private var asksCellular = false
    @State private var copied = false

    private typealias Test = ConnectionTest
    private typealias Words = ConnectionTest.Words
    private var viewer: Test.Viewer {
        var v = Test.Viewer.device(device, mac: mac, frameRates: frameRates)
        v.qualities = qualities
        return v
    }

    var body: some View {
        if let live = tester.live {
            running(live)
        } else if let r = tester.report {
            result(r)
        } else {
            begin
        }
    }

    // MARK: Before the first test

    @ViewBuilder private var begin: some View {
        if group == .top {
            TestCard { startButton(Words.start) }
            TestNote(text: Words.startNote(away: tester.away, older: !tester.macTakesPart, mac: mac))
        }
    }

    private func startButton(_ title: String) -> some View {
        TestButton(title: title, symbol: "gauge.with.dots.needle.33percent") {
            if tester.cellular, tester.macTakesPart { asksCellular = true } else { start() }
        }
        .confirmationDialog(Words.cellularTitle, isPresented: $asksCellular, titleVisibility: .visible) {
            Button(Words.cellularGo) { start() }
            Button("Cancel", role: .cancel) {}
        } message: { Text(Words.cellularNote) }
    }

    private func start() {
        copied = false
        starts()
        tester.start()
    }

    // MARK: While it runs

    @ViewBuilder private func running(_ live: ConnectionTester.Live) -> some View {
        switch group {
        case .top:
            TestCard {
                // Twice a second while the page shows, and no more often: the line below it glides.
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let gone = ProcessInfo.processInfo.systemUptime - live.began
                    VStack(alignment: .leading, spacing: 10) {
                        AdaptiveLine {
                            Text(Words.testing).font(.headline).foregroundStyle(Palette.text)
                        } trailing: {
                            Text(Words.seconds(left: live.seconds - gone)).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.muted)
                        }
                        ProgressView(value: min(1, max(0, gone / live.seconds))).tint(Palette.accent)
                            .accessibilityHidden(true)
                    }
                    .padding(14)
                }
            }
            .padding(.bottom, 12)
        case .parts:
            TestCard {
                ForEach(live.steps, id: \.self) { step in
                    if step != live.steps.first { TestDivider(leading: 46) }
                    stepRow(step, live)
                }
            }
            .padding(.bottom, 12)
        case .more:
            TestCard { TestButton(title: Words.stop, symbol: "xmark.circle") { tester.stop() } }
            if tester.macTakesPart { TestNote(text: Words.runningNote(mac: mac)) }
        case .figuresFirst, .figuresRest: EmptyView()
        }
    }

    private func stepRow(_ step: Words.Running, _ live: ConnectionTester.Live) -> some View {
        let now = step == live.step, done = (live.steps.firstIndex(of: step) ?? 0) < (live.steps.firstIndex(of: live.step) ?? 0)
        let figure = now && !live.curve.isEmpty ? Words.rate(live.curve[live.curve.count - 1]) : live.said[step]
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    if now { ProgressView().controlSize(.small).tint(Palette.accent) }
                    else { Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? TestLook.good : Palette.muted.opacity(0.5)) }
                }
                .frame(width: 20)
                .accessibilityHidden(true)
                AdaptiveLine {
                    Text(Words.running(step, viewer)).foregroundStyle(now || done ? Palette.text : Palette.muted)
                } trailing: {
                    if let figure { Text(figure).font(.subheadline.monospacedDigit()).foregroundStyle(now ? Palette.text : Palette.muted) }
                }
            }
            if now, live.curve.count > 1 { TestCurve(values: live.curve).frame(height: 34) }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 14)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(now ? .updatesFrequently : [])
    }

    // MARK: The result

    @ViewBuilder private func result(_ r: Test.Report) -> some View {
        switch group {
        case .top:
            TestCard { answer(r) }
                .padding(.bottom, 12)
            let todo = Words.advice(r, viewer)
            if !todo.isEmpty {
                TestHeading(text: Words.whatToDo)
                TestCard {
                    ForEach(todo, id: \.self) { line in
                        if line != todo.first { TestDivider() }
                        Text(line)
                            .foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 14)
                    }
                }
                .padding(.bottom, 12)
            }
        case .parts:
            TestCard {
                ForEach(Test.Part.allCases, id: \.self) { p in
                    if p != Test.Part.allCases.first { TestDivider() }
                    VStack(alignment: .leading, spacing: 3) {
                        AdaptiveLine {
                            Text(Words.part(p, viewer)).foregroundStyle(Palette.text)
                        } trailing: { TestVerdict(verdict: Test.verdict(p, r), of: p) }
                        Text(Words.line(p, r, viewer))
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.bottom, 12)
        case .more:
            TestCard {
                Button(action: openFigures) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Words.allFigures).foregroundStyle(Palette.text)
                            Text(Words.allFiguresNote).font(.footnote).foregroundStyle(Palette.muted)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .modifier(OpenRow(open: figuresOpen))
            }
            .padding(.bottom, 12)
            TestCard {
                TestButton(title: copied ? Words.copied : Words.copy, symbol: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = Words.copyText(r, when: Self.stamp(r), frameRates: frameRates, qualities: qualities)
                    copied = true
                    UIAccessibility.post(notification: .announcement, argument: Words.copied)
                }
                TestDivider()
                startButton(Words.again)
            }
            TestNote(text: Words.copyNote)
            TestNote(text: Self.when(r), top: 0)
        case .figuresFirst: figures(r, first: true)
        case .figuresRest: figures(r, first: false)
        }
    }

    private func answer(_ r: Test.Report) -> some View {
        let overall = Test.overall(r)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: TestLook.symbol(overall?.verdict)).foregroundStyle(TestLook.colour(overall?.verdict)).accessibilityHidden(true)
                Text(Words.headline(r)).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
            }
            .font(.title3.weight(.semibold))
            Text(Words.answer(r, viewer)).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
            if let way = Words.way(r) {
                TestWay(way: way, device: viewer.device, mac: viewer.mac, deviceSymbol: DeviceSymbol.name(model: ClientStatsReporter.hardwareIdentifier, word: device), macSymbol: macSymbol).padding(.top, 6)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The machines on one part of a page, what is between them on the other (around the Duo's fold); one after another elsewhere.
    @ViewBuilder private func figures(_ r: Test.Report, first: Bool) -> some View {
        let machines: Set<Test.Part> = [.device, .mac]
        ForEach(Words.figures(r, viewer).filter { machines.contains($0.part) == first }, id: \.part) { s in
            AdaptiveLine {
                Text(s.title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
            } trailing: { TestVerdict(verdict: s.verdict, of: s.part) }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            TestCard {
                VStack(spacing: 0) {
                    ForEach(s.rows, id: \.name) { row in
                        AdaptiveLine {
                            Text(row.name).foregroundStyle(Palette.muted)
                        } trailing: { Text(row.value).monospacedDigit().foregroundStyle(Palette.text) }
                            .font(.subheadline)
                            .padding(.vertical, 6)
                            .modifier(FoldMark(.line))
                            .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            .padding(.bottom, 12)
        }
    }

    /// "2026-12-23 09:12:40 -0500", for the copied text.
    private static func stamp(_ r: Test.Report) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f.string(from: Date(timeIntervalSince1970: r.at))
    }

    /// "Tested today at 9:12."
    private static func when(_ r: Test.Report) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium; f.timeStyle = .short; f.doesRelativeDateFormatting = true
        return String(localized: "Tested: \(f.string(from: Date(timeIntervalSince1970: r.at))).")
    }
}

// MARK: - Its parts

enum TestLook {
    static let good = Color(hex: 0x32D74B), fair = Color(hex: 0xFFB340), poor = Color(hex: 0xFF6961)
    static func colour(_ v: ConnectionTest.Verdict?) -> Color {
        switch v {
        case .good: return good
        case .fair: return fair
        case .poor: return poor
        case nil: return Palette.muted
        }
    }
    /// A shape of its own for each, so the colour is never all that says it.
    static func symbol(_ v: ConnectionTest.Verdict?) -> String {
        switch v {
        case .good: return "checkmark.circle.fill"
        case .fair: return "exclamationmark.triangle.fill"
        case .poor: return "xmark.octagon.fill"
        case nil: return "minus.circle.fill"
        }
    }
}

private struct TestVerdict: View {
    let verdict: ConnectionTest.Verdict?
    /// The part it stands beside; nil: the whole connection.
    var of: ConnectionTest.Part?
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: TestLook.symbol(verdict)).font(.footnote).accessibilityHidden(true)
            Text(ConnectionTest.Words.word(verdict, of: of))
        }
        .foregroundStyle(TestLook.colour(verdict))
        .fixedSize()
    }
}

/// The device, the router or the internet, and the Mac, with a line for each leg.
private struct TestWay: View {
    let way: ConnectionTest.Words.Way
    let device: String, mac: String, deviceSymbol: String, macSymbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            node(deviceSymbol, device)
            ForEach(Array(way.legs.enumerated()), id: \.offset) { i, leg in
                line(leg)
                if i == 0, way.legs.count > 1 {
                    node(way.middle == .internet ? "globe" : "wifi.router.fill", way.middle == .internet ? String(localized: "Internet") : String(localized: "Router"))
                }
            }
            node(macSymbol, mac)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)       // every word of it is in the parts under it
    }

    private func node(_ symbol: String, _ name: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Palette.barLabel).frame(height: 26)
            Text(name).font(.caption2).foregroundStyle(Palette.barLabel).lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(width: 62)
    }

    private func line(_ leg: ConnectionTest.Words.Way.Leg) -> some View {
        VStack(spacing: 3) {
            Text(leg.words).font(.caption2.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Capsule().frame(height: 3)
        }
        .foregroundStyle(TestLook.colour(leg.verdict))
        .frame(maxWidth: .infinity)
    }
}

/// The speed as it runs, from zero to its highest.
private struct TestCurve: View {
    let values: [Double]
    var body: some View {
        GeometryReader { geo in
            let top = max(values.max() ?? 1, 1), step = geo.size.width / CGFloat(max(40, values.count - 1))
            Path { p in
                for (i, v) in values.enumerated() {
                    let at = CGPoint(x: CGFloat(i) * step, y: geo.size.height * (1 - CGFloat(v / top) * 0.95))
                    if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
                }
            }
            .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

private struct TestCard<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
            .modifier(FoldMark(.row))
    }
}

private struct TestDivider: View {
    var leading: CGFloat = 14
    var body: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5).padding(.leading, leading).modifier(FoldMark(.line)) }
}

private struct TestHeading: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote.weight(.medium)).foregroundStyle(Palette.muted)
            .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct TestNote: View {
    let text: String
    var top: CGFloat = 6
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(FoldMark(.row))
            .padding(.horizontal, 14).padding(.top, top).padding(.bottom, 12)
    }
}

private struct TestButton: View {
    let title: String, symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                Image(systemName: symbol).accessibilityHidden(true)
            }
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }
}

/// Words and a figure on one line, or the figure under the words where they need the width (large type, the cover).
private struct AdaptiveLine<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                leading().lineLimit(1)
                Spacer(minLength: 8)
                trailing().lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                leading().fixedSize(horizontal: false, vertical: true)
                trailing().fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
