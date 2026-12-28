import SwiftUI

// Feeds DuoPosture (the pure rules, DuoPosture.swift) from iOS 27.1's foldable APIs, and hands the
// layouts what they need (docs/iphone-duo-plan.md). Nothing here runs before iOS 27.1, and on a
// device without a hinge iOS 27.1 reports none: the environment then says `unknown`, and every layout
// is what it was.
//
// - The hinge: `View.onHingeChange` at the app's root (SillApp, `readsDuoPosture()`), into the
//   environment as `\.duoEnvironment`. Its change is what redraws the screens that read it.
// - The fold: each screen reads it from its own GeometryReader (`DuoPosture.read`), as
//   `GeometryProxy.reservedRegions(kind: .division, options: .includeInactive)` gives it: in that
//   reader's own space. The stream screen hands it to its layouts and overlays as `\.duoFold`.
//   Before the hinge's first report the fold alone says which display this is and whether it is
//   folded (DuoPosture.hinge(reported:regionActive:)), so the first layout is already the pose's.
// - The stream screen hides the status bar on the inner display in every pose
//   (DuoPosture.hidesStatusBar, `duoStatusBar`); every other screen keeps it.
//
// DEBUG: the harness's `-SillHinge closed|half|flat` stands in for all of it (ContentView's
// LayoutHarness): a hinge, and a fold given in the fake display's named space.

/// What the app's root knows of the hinge, for the screens below it.
struct DuoEnvironment: Equatable {
    var hinge: DuoPosture.Hinge = .unknown
    /// Where the fold comes from: iOS's reserved regions, or the harness's stand-in (in the fake
    /// display's space, `DuoPosture.displaySpace`; nil for none, as on the cover).
    var source: Source = .reservedRegions
    /// The harness's stand-in for the occlusions iOS reports (`DuoPosture.standInOcclusions`, in the fake
    /// display's space; nil: nothing read). Only with `source` a stand-in.
    var occlusions: [CGRect]? = nil
    /// What iOS reports as occluded, read once over the whole window at the app's root (`readsDuoPosture`), in the
    /// window's space (`.global`), and the window's frame there; nil before iOS 27.1 and before the first reading. On the
    /// real iPhone Duo (iOS 27.3) a view gets only the regions inside its own frame: the stream screen, inside the safe
    /// area, read none of the camera's column beside it (docs/steps/2026-12-20-duo-real.md), so every screen takes them
    /// from here instead (`DuoPosture.occlusions`).
    var windowOcclusions: [CGRect]? = nil
    /// The window's frame in that space (the harness: its fake display, in the display's space).
    var window: CGRect? = nil
    /// The inner display's camera in that space, in use or not (SystemDots.innerCamera); read only while the Duo is open.
    var innerCamera: CGRect? = nil
    /// The Dynamic Island of an iPhone that has one, at rest, in that space, as iOS reports it (CameraIsland.now); nil on every
    /// other device, before iOS 27.1 and where iOS reports none.
    var island: CameraIsland? = nil

    enum Source: Equatable {
        case reservedRegions
        case standIn(CGRect?)
    }
}

private struct DuoEnvironmentKey: EnvironmentKey {
    static let defaultValue = DuoEnvironment()
}

private struct DuoFoldKey: EnvironmentKey {
    static let defaultValue: FoldInfo = .inferred
}

private struct DuoFoldBandKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

private struct DuoBentFoldKey: EnvironmentKey {
    static let defaultValue: FoldInfo = .inferred
}

extension EnvironmentValues {
    /// The hinge, from the app's root (`readsDuoPosture`) or the harness.
    var duoEnvironment: DuoEnvironment {
        get { self[DuoEnvironmentKey.self] }
        set { self[DuoEnvironmentKey.self] = newValue }
    }

    /// The fold across the stream screen, in its own space (StreamScreen sets it for its layouts and
    /// overlays, which share that space).
    var duoFold: FoldInfo {
        get { self[DuoFoldKey.self] }
        set { self[DuoFoldKey.self] = newValue }
    }

    /// Where the fold lies across the stream screen, in the way or not (DuoPosture.foldBand): only the keyboard's rule
    /// reads it (DuoPane.reportsLaptopPage); the layouts go by `duoFold`.
    var duoFoldBand: CGRect? {
        get { self[DuoFoldBandKey.self] }
        set { self[DuoFoldBandKey.self] = newValue }
    }

    /// `duoFold`, but for the Duo open flat and laid out as half folded like a laptop (LaptopFlat): there no fold is in the
    /// way (DuoPosture.bentInfo). What iOS says of its own keyboard goes by the display itself, so its rule reads this one.
    var duoBentFold: FoldInfo {
        get { self[DuoBentFoldKey.self] }
        set { self[DuoBentFoldKey.self] = newValue }
    }
}

extension View {
    /// The app's root: the Duo's hinge into the environment. Nothing at all before iOS 27.1.
    func readsDuoPosture() -> some View { modifier(DuoPostureReader()) }

    /// The stream screen's status bar (DuoPosture.hidesStatusBar): hidden on the inner display in
    /// every pose, so the picture keeps the 82 pt above the fold upright and the 84 pt strip's
    /// width sideways; shown everywhere else, as before. In a background, so that hiding and
    /// showing it never rebuilds the screen's views; off the Duo it adds nothing.
    func duoStatusBar(_ posture: DuoPosture, size: CGSize) -> some View {
        background {
            if DuoPosture.hidesStatusBar(posture.pose(size)) {
                Color.clear.statusBarHidden(true)
            }
        }
    }

    /// The stream screen's fold for everything under it, and, in DEBUG, one console line each time
    /// the posture changes ("duo: stream screen: book, the fold x 455.5–495.5 in the way, 951×669").
    func duoFold(_ posture: DuoPosture, size: CGSize, screen: String) -> some View {
        modifier(DuoFoldSetter(fold: posture.info(in: size), bent: posture.bentInfo(in: size), band: posture.foldBand(in: size), line: posture.describe(size),
                               screen: screen, known: posture.hinge != .unknown))
    }

    /// The same console line for a screen that keeps its fold to itself (the connect screen).
    func duoLog(_ posture: DuoPosture, size: CGSize, screen: String) -> some View {
        modifier(DuoLogger(line: posture.describe(size), screen: screen, known: posture.hinge != .unknown))
    }
}

private struct DuoPostureReader: ViewModifier {
    @State private var hinge: DuoPosture.Hinge = .unknown
    /// The window's occlusions and frame, in the window's space (DuoEnvironment.windowOcclusions).
    @State private var window: WindowReading? = nil
    /// The Dynamic Island (DuoEnvironment.island), the window it was read in, and its measure at rest, kept across launches.
    @State private var island: CameraIsland? = nil
    @State private var islandSize: CGSize? = nil
    @AppStorage(CameraIsland.key) private var islandAtRest = ""

    struct WindowReading: Equatable {
        var occlusions: [CGRect]
        var frame: CGRect
        var camera: CGRect?
        /// The regions as the island is read from them (an iPhone's; empty elsewhere).
        var regions: [CameraIsland.Region]
    }

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content
                .environment(\.duoEnvironment, DuoEnvironment(hinge: hinge, windowOcclusions: window?.occlusions, window: window?.frame,
                                                                innerCamera: window?.camera, island: island))
                // Over the whole window: what iOS reports as occluded, wherever it is (a reader inside the safe area gets
                // nothing of what lies outside it on the device).
                .background {
                    GeometryReader { geo in
                        let frame = geo.frame(in: .global)
                        let camera = SystemDots.innerCamera(geo.reservedRegions(kind: .occlusion, options: .includeInactive).map(\.frame), size: geo.size)
                        let occluded = geo.reservedRegions(kind: .occlusion)
                        let now = WindowReading(occlusions: occluded.map { $0.frame.offsetBy(dx: frame.minX, dy: frame.minY) },
                                                frame: frame, camera: camera?.offsetBy(dx: frame.minX, dy: frame.minY),
                                                regions: DuoLayout.phoneArrangement ? occluded.map { CameraIsland.Region($0) } : [])
                        Color.clear.onChange(of: now, initial: true) { _, now in
                            window = now
                            readIsland(now)
                        }
                    }
                    .ignoresSafeArea()
                }
                .onHingeChange { _, new in
                    let now = DuoPosture.Hinge(new)
                    guard now != hinge else { return }      // it repeats itself while it settles
                    #if DEBUG
                    print("duo: hinge \(now.rawValue)" + (new.hinge.map { String(format: " %.1f°", $0.angle.degrees) } ?? ""))
                    #endif
                    if now != .unknown { CameraCornerStart.settle() }
                    hinge = now
                }
        } else {
            content
        }
    }

    /// The island from what iOS reports now; its measure at rest kept whenever it is a new one.
    private func readIsland(_ now: WindowReading) {
        let model = ClientStatsReporter.hardwareIdentifier.components(separatedBy: " ")[0]
        let kept = CameraIsland.rest(islandAtRest, model: model)
        let read = CameraIsland.now(now.regions, size: now.frame.size, kept: kept, last: island, lastSize: islandSize)
        #if DEBUG
        if read.island != island { print("island: \(read.island.map(\.line) ?? "none")") }
        #endif
        if read.island != island { island = read.island }
        if islandSize != now.frame.size { islandSize = now.frame.size }
        if let rest = read.rest, rest != kept { islandAtRest = CameraIsland.stored(rest, model: model) }
    }
}

@available(iOS 27.1, *)
extension CameraIsland.Region {
    init(_ region: ReservedRegion) {
        self.init(frame: region.frame, top: region.margins.top, leading: region.margins.leading,
                  bottom: region.margins.bottom, trailing: region.margins.trailing)
    }
}

@available(iOS 27.1, *)
extension DuoPosture.Hinge {
    init(_ context: DeviceHingeContext) {
        guard let hinge = context.hinge else { self = .unknown; return }
        // A struct of statics, not an enum: anything else it may say later counts as partly open.
        if hinge.status == .closed {
            self = .closed
        } else if hinge.status == .fullyOpen {
            self = .fullyOpen
        } else {
            self = .partiallyOpen
        }
    }
}

extension DuoEnvironment {
    /// The environment under the stream screen, for what reads the hinge itself (the link's line, the window lights):
    /// the hinge its layouts take (`laidOut`, DuoPosture.forLayout: open flat in Full Screen on the inner display) where
    /// it is not the one read (`read`); else unchanged.
    func laidOut(_ laidOut: DuoPosture, read: DuoPosture) -> DuoEnvironment {
        guard laidOut.hinge != read.hinge else { return self }
        var now = self
        now.hinge = laidOut.hinge
        return now
    }
}

extension DuoPosture {
    /// The posture as the view `geo` measures sees it: the hinge from the environment (before its
    /// first report, from the fold: `hinge(reported:regionActive:)`), the fold in that view's own
    /// space (the reserved region's frame, as iOS 27.1 gives it to a GeometryProxy; or the harness's
    /// stand-in, moved into that space). `unknown` before iOS 27.1, on a device without a hinge, and
    /// in the harness without `-SillHinge`.
    static func read(_ geo: GeometryProxy, _ environment: DuoEnvironment) -> DuoPosture {
        switch environment.source {
        case .standIn(let fold):
            guard environment.hinge != .unknown else { return .unknown }
            let origin = geo.frame(in: .named(displaySpace)).origin
            return DuoPosture(hinge: environment.hinge, fold: fold?.offsetBy(dx: -origin.x, dy: -origin.y))
        case .reservedRegions:
            if #available(iOS 27.1, *) {
                let region = geo.reservedRegions(kind: .division, options: .includeInactive).first
                let hinge = hinge(reported: environment.hinge, regionActive: region?.isActive)
                guard hinge != .unknown else { return .unknown }
                return DuoPosture(hinge: hinge, fold: region?.frame)
            }
            return .unknown
        }
    }
}

extension DuoPosture {
    /// What iOS 27.1 reports as occluded on this screen (the camera, the status bar's box), in the space of the
    /// view `geo` measures, active ones only: `GeometryProxy.reservedRegions(kind: .occlusion)`, which gives
    /// them in that view's own space, not clipped to it (docs/iphone-duo-plan.md, the probe); or the harness's
    /// stand-in, moved into that space. Nil where nothing can be read (before iOS 27.1).
    static func occlusions(_ geo: GeometryProxy, _ environment: DuoEnvironment) -> [CGRect]? {
        switch environment.source {
        case .standIn:
            let origin = geo.frame(in: .named(displaySpace)).origin
            return environment.occlusions?.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }
        case .reservedRegions:
            if let window = environment.windowOcclusions {
                let origin = geo.frame(in: .global).origin
                return window.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }
            }
            if #available(iOS 27.1, *) {
                return geo.reservedRegions(kind: .occlusion).map(\.frame)
            }
            return nil
        }
    }

    /// The Dynamic Island (DuoEnvironment.island) in the space of the view `geo` measures, which covers the window.
    static func island(_ geo: GeometryProxy, _ environment: DuoEnvironment) -> CameraIsland? {
        guard var island = environment.island else { return nil }
        let origin = screen(geo, environment).origin
        island.frame = island.frame.offsetBy(dx: origin.x, dy: origin.y)
        return island
    }

    /// The screen (the window) in the space of the view `geo` measures: the app root's reading of the window, or the
    /// harness's fake display (`window`, in its space); else the view's own frame grown by its safe area.
    static func screen(_ geo: GeometryProxy, _ environment: DuoEnvironment) -> CGRect {
        let origin: CGPoint
        switch environment.source {
        case .standIn: origin = geo.frame(in: .named(displaySpace)).origin
        case .reservedRegions: origin = geo.frame(in: .global).origin
        }
        if let window = environment.window { return window.offsetBy(dx: -origin.x, dy: -origin.y) }
        let e = geo.safeAreaInsets
        return CGRect(x: -e.leading, y: -e.top, width: geo.size.width + e.leading + e.trailing, height: geo.size.height + e.top + e.bottom)
    }
}

private struct DuoFoldSetter: ViewModifier {
    let fold: FoldInfo
    let bent: FoldInfo
    let band: CGRect?
    let line: String
    let screen: String
    let known: Bool

    func body(content: Content) -> some View {
        content
            .environment(\.duoFold, fold)
            .environment(\.duoBentFold, bent)
            .environment(\.duoFoldBand, band)
            .modifier(DuoLogger(line: line, screen: screen, known: known))
    }
}

private struct DuoLogger: ViewModifier {
    let line: String
    let screen: String
    let known: Bool

    func body(content: Content) -> some View {
        #if DEBUG
        content.onChange(of: line, initial: true) { _, now in
            if known { print("duo: \(screen): \(now)") }
        }
        #else
        content
        #endif
    }
}

// MARK: - What the layouts ask

extension BarMetrics {
    /// This bar in the book pose (DuoPosture.bookBar): the right group's buttons and gaps as they
    /// clear the fold, the strip's width so that it ends short of it (nil: as before). Unchanged
    /// anywhere else. `spotlightBeside`: Spotlight is in the bar beside both Menus and Aa (DuoPosture.spotlightPlace puts it
    /// there only where the group keeps its size; DEBUG `-SillSpotlightPlace bar` anywhere).
    func clearing(_ fold: FoldInfo, width: CGFloat, spotlightBeside: Bool = false) -> (bar: BarMetrics, stripWidth: CGFloat?) {
        // Menus, Aa, Keyboard, Desktop and Settings: Menus counted whether or not it shows, so the
        // bar never moves when the Mac's menus come and go (Spotlight takes its room while it does not show). Aa too
        // (AaButton): the buttons keep their size as it comes and goes, and Spotlight takes its room.
        let book = DuoPosture.bookBar(width: width, fold: fold, padding: padding, gap: gap, buttonWidth: buttonWidth,
                                      compactButtonWidth: BarMetrics.compact.buttonWidth, buttons: spotlightBeside ? 6 : 5)
        guard book.stripWidth != nil else { return (self, nil) }
        let bar = BarMetrics(height: height, padding: padding, gap: book.gap,
                             buttonWidth: book.buttonWidth, buttonHeight: buttonHeight, buttonSpacing: buttonSpacing,
                             thumbWidth: thumbWidth, thumbHeight: thumbHeight, thumbRadius: thumbRadius,
                             thumbSpacing: thumbSpacing, thumbPad: thumbPad, thumbFade: thumbFade,
                             showsTextSize: showsTextSize)
        return (bar, book.stripWidth)
    }

    /// This bar in a row `width` wide less its padding, with `buttons` buttons (DuoPosture.barRoom): itself where it holds them
    /// and a whole thumbnail, else its buttons and gaps as they fit, and whether it has thumbnails at all. `aaLeft`: Aa is not in
    /// the bar and nothing has its place, so the others stay as they stand beside it (`barRoom(withoutAa:)`).
    func holding(buttons: Int, width: CGFloat, aaLeft: Bool = false) -> (bar: BarMetrics, thumbnails: Bool) {
        let room = aaLeft
            ? DuoPosture.barRoom(withoutAa: buttons, width: width, buttonWidth: buttonWidth, gap: gap, thumbWidth: thumbWidth)
            : DuoPosture.barRoom(width: width, buttons: buttons, buttonWidth: buttonWidth, gap: gap, thumbWidth: thumbWidth)
        guard room.buttonWidth != buttonWidth || room.gap != gap else { return (self, room.strip != nil) }
        let bar = BarMetrics(height: height, padding: padding, gap: room.gap,
                             buttonWidth: room.buttonWidth, buttonHeight: buttonHeight, buttonSpacing: buttonSpacing,
                             thumbWidth: thumbWidth, thumbHeight: thumbHeight, thumbRadius: thumbRadius,
                             thumbSpacing: thumbSpacing, thumbPad: thumbPad, thumbFade: thumbFade,
                             showsTextSize: showsTextSize)
        return (bar, room.strip != nil)
    }
}

extension PortraitMetrics {
    /// The halves' controls but the trackpad: the bar, the key row, their gaps and paddings.
    var controlsHeight: CGFloat { padTop + barHeight + 2 * rowGap + keyBlockHeight + padBottom }
}

extension StreamClient {
    /// The Duo open flat, upright: the picture pane's shape (DuoPosture.paneAspect): the picture's own, but where the Mac
    /// gives the picture the pane's (DuoPane.macFitsPicture: a window with Aa set or on Sill's display, the Virtual
    /// Desktop).
    func duoPaneAspect(textScale: Double?) -> CGFloat {
        let streaming: DuoPane.Streaming
        switch active {
        case .none: streaming = .nothing
        case .window: streaming = .window(scaled: textScale != nil, onVirtualDisplay: settings.host?.stream?.onVirtualDisplay == true)
        case .desktop: streaming = .desktop(virtual: hostDesktopVirtual != nil && hostDesktopVirtual == hostDesktopDisplay,
                                            matchesDevice: settings.host?.virtualDesktopState?.matchesDevice)
        }
        return DuoPosture.paneAspect(video: videoSize, fitsWindowToPane: DuoPane.macFitsPicture(streaming))
    }
}

// MARK: - DEBUG: what the device reports on the cover

extension DuoPosture {
    /// DEBUG: everything iOS reports to the view `geo` measures, for the console ("duo: cover: …"): its size and where it
    /// sits in the window, its safe area, and every reserved region of each kind, active or not, with its frame (in that
    /// view's space) and margins. What the cover's rules (PhonePortraitLayout.Column, CoverSide, CameraCorner.placement)
    /// read on the real iPhone Duo, which the simulator's numbers were not (docs/steps/2026-12-20-duo-real.md).
    static func coverReport(_ geo: GeometryProxy, _ posture: DuoPosture) -> String {
        func n(_ v: CGFloat) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", Double(v)) }
        func r(_ c: CGRect) -> String { "(\(n(c.minX)),\(n(c.minY)) \(n(c.width))×\(n(c.height)))" }
        func e(_ i: EdgeInsets) -> String { "t\(n(i.top)) l\(n(i.leading)) b\(n(i.bottom)) r\(n(i.trailing))" }
        let global = geo.frame(in: .global)
        var words = "\(posture.pose(geo.size).rawValue), hinge \(posture.hinge.rawValue), \(n(geo.size.width))×\(n(geo.size.height))"
            + " at \(r(global)) in the window, safe area \(e(geo.safeAreaInsets))"
        if #available(iOS 27.1, *) {
            for (name, kind) in [("occlusion", ReservedRegion.Kind.occlusion), ("division", ReservedRegion.Kind.division)] {
                let regions = geo.reservedRegions(kind: kind, options: .includeInactive)
                if regions.isEmpty { words += "; \(name): none" }
                for region in regions {
                    words += "; \(name) \(region.isActive ? "active" : "inactive") \(r(region.frame)) margins \(e(region.margins))"
                }
            }
        } else {
            words += "; regions: unreadable before iOS 27.1"
        }
        return words
    }
}

extension View {
    /// DEBUG: one console line "duo: cover: <screen>: …" each time what it says changes (DuoPosture.coverReport, and
    /// what the screen decides from it, `extra`), on a device with a hinge or one that reports a reserved region. Nothing
    /// in Release.
    @ViewBuilder func duoCoverLog(_ line: @autoclosure () -> String, screen: String, known: Bool) -> some View {
        #if DEBUG
        modifier(DuoCoverLogger(line: line(), screen: screen, known: known))
        #else
        self
        #endif
    }
}

#if DEBUG
private struct DuoCoverLogger: ViewModifier {
    let line: String
    let screen: String
    let known: Bool

    func body(content: Content) -> some View {
        content.onChange(of: line, initial: true) { _, now in
            if known || now.contains(" active ") || now.contains(" inactive ") { print("duo: cover: \(screen): \(now)") }
        }
    }
}
#endif
