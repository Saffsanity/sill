import StreamProtocol
import SwiftUI

// The Settings Tour on screen (SettingsTourPolicy, the rules and the words; HostSettingsPanel runs it): the offer at the top of
// Settings' first screen, what tells where the lit rows stand, and the layer over the pane, which is the stream screen's tour's own
// dim, ring and card (TourOverlay). In the pane, never a sheet or a popover, as everything of Settings is.

// MARK: - What is kept

/// `Sill.settingsTour` and `Sill.setupSkipped`, this device's own, never sent. Read as Settings opens and as the tour starts.
///
/// DEBUG: no offer comes by itself but with `-SillSettingsTour offer` (shown whatever is stored, nothing written) or `saved` (as a
/// Release build does it), so no harness photo of Settings has it. A card's name (SettingsTourTopic's, or `start` for the first)
/// starts the tour there as Settings opens; `-SillSetupSkipped touch,icon` says which questions were passed over; and `-SillTourMac
/// new|old`, in both tours, is a Mac that has all of 0.8's or none.
enum SettingsTourStore {
    /// Whether Settings, opening now on its first screen or at a row, has the offer.
    @MainActor static func offers(_ client: StreamClient, firstScreen: Bool) -> Bool {
        #if DEBUG
        switch word {
        case "offer"?: return firstScreen
        case "saved"?: break
        default: return false
        }
        #endif
        let settled = SettingsTourPolicy.settled(macSettings: client.settings.host != nil,
                                                 connectedFor: client.connectedAt.map { Date().timeIntervalSince($0) })
        return SettingsTourPolicy.offers(stored: number(SettingsTourPolicy.key), setup: number(SetupPolicy.key), settled: settled, firstScreen: firstScreen)
    }

    static func keep(_ event: SettingsTourPolicy.Event) {
        #if DEBUG
        guard word == nil || word == "saved", UserDefaults.standard.string(forKey: "SillLayout") == nil else { return }
        #endif
        let kept = SettingsTourPolicy.kept(number(SettingsTourPolicy.key), after: event)
        if kept != number(SettingsTourPolicy.key) { UserDefaults.standard.set(kept, forKey: SettingsTourPolicy.key) }
    }

    static var skipped: [SetupPage] {
        #if DEBUG
        if let said = UserDefaults.standard.string(forKey: "SillSetupSkipped") { return SetupSkips.read(said.split(separator: ",").map(String.init)) }
        #endif
        return SetupSkips.read(UserDefaults.standard.stringArray(forKey: SetupSkips.key))
    }

    static func keep(skipped: [SetupPage]) {
        let names = skipped.map(\.rawValue)
        guard names != UserDefaults.standard.stringArray(forKey: SetupSkips.key) ?? [] else { return }
        UserDefaults.standard.set(names, forKey: SetupSkips.key)
    }

    private static func number(_ key: String) -> Int? { UserDefaults.standard.object(forKey: key) as? Int }

    #if DEBUG
    private static var word: String? { UserDefaults.standard.string(forKey: "SillSettingsTour") }
    /// The card a harness photo starts at; nil: the tour starts by nobody but the person.
    static var harnessStart: SettingsTourTopic? {
        guard let word, word != "offer", word != "saved" else { return nil }
        return SettingsTourTopic(rawValue: word) ?? .favorites
    }
    #endif
}

extension StreamClient {
    /// What this Mac takes of this device and gives it, for the tours' words: the same questions Settings' rows ask.
    @MainActor var tourMac: TourMac {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "SillTourMac") {
        case "new"?: return TourMac(camera: true, microphone: true, getFiles: true, games: true, runsKeys: true)
        case "old"?: return TourMac(older: true)
        default: break
        }
        #endif
        let camera = CameraPolicy.row(hostCamera: hostCamera, hostVersion: hostVersion, locked: macLocked)
        return TourMac(camera: camera == .enabled || camera == .disabled, microphone: hostMicrophone != nil, getFiles: filesGetting != .hidden,
                       games: hostGamepads != nil, runsKeys: macKeys.offers(.shortcut), older: camera == .updateMac)
    }
}

// MARK: - The offer

/// At the top of Settings' first screen, under the search field, in the list's own room, so it covers nothing: a question, what the
/// tour is, Not Now and Show Me. On a low screen (`oneLine`) the question and the two buttons on one line.
struct SettingsTourOffer: View {
    let oneLine: Bool
    let notNow: () -> Void
    let showMe: () -> Void
    @ScaledMetric(relativeTo: .body) private var air: CGFloat = 12

    var body: some View {
        Group {
            if oneLine {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: air) {
                        question.lineLimit(1).fixedSize()
                        Spacer(minLength: 0)
                        buttons
                    }
                    // A longer language, or larger text: the question on two lines beside the buttons, then over them.
                    HStack(spacing: air) {
                        question.frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
                        buttons
                    }
                    stacked
                }
                .padding(.vertical, 2)
            } else {
                stacked.padding(.top, 12).padding(.bottom, 6)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.controlOpen))
        .padding(.bottom, 12)
        .accessibilityElement(children: .contain)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 2) {
            question
            if !oneLine {
                Text(SettingsTourPolicy.Copy.offer)
                    .font(.footnote)
                    .foregroundStyle(Palette.barLabel)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 6)
            }
            ViewThatFits(in: .horizontal) {
                buttons
                VStack(alignment: .trailing, spacing: 0) { show; no }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var question: some View {
        Text(SettingsTourPolicy.Copy.question)
            .font(oneLine ? .subheadline.weight(.semibold) : .body.weight(.semibold))
            .foregroundStyle(Palette.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View { HStack(spacing: 4) { no; show } }

    private var no: some View {
        Button(action: notNow) {
            Text(SettingsTourPolicy.Copy.notNow)
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 34 pt to the eye, 44 to the finger.
    private var show: some View {
        Button(action: showMe) {
            Text(SettingsTourPolicy.Copy.showMe)
                .fontWeight(.semibold)
                .foregroundStyle(Color.black)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.accent))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Where the lit rows are

/// Each lit row's frame on the stream screen, what its scroll view shows of it.
struct SettingsTourFrames: PreferenceKey {
    static let defaultValue: [SettingsTourTarget: CGRect] = [:]
    static func reduce(value: inout [SettingsTourTarget: CGRect], nextValue: () -> [SettingsTourTarget: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

private struct SettingsTourLightsKey: EnvironmentKey { static let defaultValue: [SettingsTourTarget] = [] }
extension EnvironmentValues {
    /// What the card on screen lights; empty while there is none, and then no row measures itself.
    var settingsTourLights: [SettingsTourTarget] {
        get { self[SettingsTourLightsKey.self] }
        set { self[SettingsTourLightsKey.self] = newValue }
    }
}

struct SettingsTourMark: ViewModifier {
    let target: SettingsTourTarget
    @Environment(\.settingsTourLights) private var lights

    func body(content: Content) -> some View {
        content.background {
            if lights.contains(target) {
                GeometryReader { g in
                    let own = CGRect(origin: .zero, size: g.size)
                    let seen = g.bounds(of: .scrollView).map(own.intersection) ?? own
                    let at = g.frame(in: .named(TourSpace.name)).origin
                    Color.clear.preference(key: SettingsTourFrames.self, value: seen.isNull ? [:] : [target: seen.offsetBy(dx: at.x, dy: at.y)])
                }
            }
        }
    }
}

// MARK: - The layer

/// The tour over the pane: the dim with the lit rows cut out of it and ringed, and the card beside them. It takes every touch; a tap
/// outside the card draws the eye to Next. Nothing of it moves at rest.
struct SettingsTourOverlay: View {
    let run: SettingsTourRun
    let copy: TourCopy
    let targets: [SettingsTourTarget]
    let frames: [SettingsTourTarget: CGRect]
    /// The part of the screen the card has, by where the lit rows are.
    let room: (CGRect?) -> SettingsTourPolicy.Room
    let screen: CGSize
    let next: () -> Void
    let back: () -> Void
    let skip: () -> Void
    let setUp: () -> Void
    let device: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var card: TourCardReport?
    @State private var nudges = 0

    var body: some View {
        // What is lit is a row's cards, not the air under a group's last line.
        let rows = targets.compactMap { frames[$0] }.map { CGRect(x: $0.minX, y: $0.minY, width: $0.width, height: max(0, $0.height - SettingsTourPolicy.under)) }
        let room = room(rows.first), lit = SettingsTourPolicy.lit(rows, room: room)
        let width = SettingsTourPolicy.width(room, height: screen.height, accessibilityText: typeSize.isAccessibilitySize)
        let geometry = TourGeometry(screen: screen, layout: .portrait, stream: .zero, bottomInset: 0, targets: lit, isStream: false, width: width, settings: room)
        let cut = card?.coversTargets == true ? nil : lit?.insetBy(dx: -TourPolicy.cutoutOutset, dy: -TourPolicy.cutoutOutset)
        GeometryReader { here in
            let origin = here.frame(in: .named(TourSpace.name)).origin
            ZStack(alignment: .topLeading) {
                TourDim(cutout: cut, radius: 16, card: card?.frame, step: run.at.rawValue, nudge: { nudges += 1 })
                    // The first card's hole opens where it is; from then on it travels, or under Reduce Motion fades into the next.
                    .id(cut == nil ? "none" : reduceMotion ? run.at.rawValue : "dim")
                    .transition(.opacity.lettingGo)
                TourCardLayout {
                    TourCard(copy: copy, place: TourCardPlace(step: run.at.rawValue, index: run.index, count: run.count), geometry: geometry,
                             shadow: card?.shades == false, nudges: nudges, next: next, back: back, aside: aside)
                        .layoutValue(key: TourGeometryKey.self, value: geometry)
                        .id(reduceMotion ? run.at.rawValue : "card")
                        .transition(.opacity.lettingGo)
                }
            }
            .frame(width: screen.width, height: screen.height)
            .offset(x: -origin.x, y: -origin.y)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.1), value: lit)
        }
        .onPreferenceChange(TourCardReportKey.self) { report in
            card = report
            #if DEBUG
            if let r = report { print("settings tour: \(run.at.rawValue) (\(run.index + 1) of \(run.count)): " + TourOverlay.describe(r, screen: screen, layout: .portrait)) }
            #endif
        }
        // Esc is Skip, or Done on the last card.
        .background(EscapeKey(action: run.isLast ? next : skip))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { if run.isLast { next() } else { skip() } }
        .accessibilityAction(.magicTap) { next() }
    }

    /// Skip; on the card of the questions passed over, which is always the last, Set Up Sill.
    private var aside: TourCardAside? {
        if run.at == .skipped { return TourCardAside(title: SettingsTourPolicy.Copy.setUp, hint: SettingsTourPolicy.Copy.setUpHint(device: device), act: setUp) }
        return run.isLast ? nil : TourCardAside(title: TourPolicy.skipTitle, hint: SettingsTourPolicy.Copy.skipHint, act: skip)
    }
}
