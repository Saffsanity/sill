import SwiftUI
import UIKit

/// Keeps the closed iPhone Duo's way up to CoverTurning's rule: the app delegate asks `supported(for:)` whenever UIKit asks
/// it, for every screen of Sill alike (the stream, the connect screen, Settings, the tour, sheets), and UIKit is told to ask
/// again whenever the hinge or the switch changes (`keepsHingeDown`, at the app's root). On every other device the
/// answer is the Info.plist's own.
@MainActor
enum CoverTurningKeeper {
    /// The hinge as the app's root last read it (DuoPostureReader).
    private(set) static var hinge: DuoPosture.Hinge = .unknown
    /// The hinge has closed and the window has not been seen on the cover since (CoverTurning.allowed).
    private static var closing = false

    static var hingeDownOnly: Bool {
        UserDefaults.standard.object(forKey: CoverTurning.key) == nil ? CoverTurning.defaultOn
            : UserDefaults.standard.bool(forKey: CoverTurning.key)
    }

    static func supported(for window: UIWindow?) -> UIInterfaceOrientationMask {
        let ways = allowed(window)
        #if DEBUG
        log("asked", window: window, answer: ways)
        KeyboardRecorder.saw(window)        // AVKit's Picture in Picture window is asked about here, and listed by no scene
        #endif
        return UIInterfaceOrientationMask(rawValue: ways.rawValue)
    }

    private static func allowed(_ window: UIWindow?) -> CoverTurning.Ways {
        let standard = UIApplication.shared.supportedInterfaceOrientations(for: window)
        var early = closing
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "SillTurningLate") { early = false }      // the landing's turn alone, for its photo
        #endif
        return CoverTurning.allowed(.init(rawValue: standard.rawValue),
                                    hinge: CoverTurning.hinge(read: hinge, screen: window?.screen.bounds.size ?? .zero),
                                    innerLit: innerLit(window), closing: early, hingeDownOnly: hingeDownOnly)
    }

    /// The window shows the fold, in the way or not: only the inner screen has one.
    private static func innerLit(_ window: UIWindow?) -> Bool {
        guard #available(iOS 27.1, *), let window else { return false }
        return !window.reservedRegions(kind: .division, options: .includeInactive).isEmpty
    }

    static func changed(hinge now: DuoPosture.Hinge) {
        if now != hinge { closing = CoverTurning.closes(from: hinge, to: now) }
        hinge = now
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
        }
        settle()
    }

    /// After a change of the hinge, the switch or the window's size, once iOS has moved and turned the window (0.13 s in the
    /// simulator): a scene on the cover with the hinge at the top all the same is asked upright (CoverTurning.landing), once;
    /// the next turn of the device is iOS's again.
    static func settle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                guard let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first else { continue }
                let inner = innerLit(window)
                if !inner { closing = false }
                let way = CoverTurning.Ways(rawValue: 1 << UInt(scene.effectiveGeometry.interfaceOrientation.rawValue))
                guard let to = CoverTurning.landing(way, allowed: allowed(window), innerLit: inner) else { continue }
                #if DEBUG
                log("landing", window: window, answer: to)
                #endif
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: UIInterfaceOrientationMask(rawValue: to.rawValue)))
            }
        }
    }

    #if DEBUG
    static func log(_ why: String, window: UIWindow?, answer: CoverTurning.Ways?) {
        let scene = window?.windowScene
        let b = window?.bounds.size ?? .zero, s = scene?.screen.bounds.size ?? .zero
        print("turning: \(why): " + (answer.map { "answer \($0.rawValue), " } ?? "") + "hinge \(hinge.rawValue), "
              + "\(type(of: window)) \(Int(b.width))x\(Int(b.height)) on \(Int(s.width))x\(Int(s.height)), way "
              + "\(scene?.effectiveGeometry.interfaceOrientation.rawValue ?? 0), device \(UIDevice.current.orientation.rawValue), fold \(innerLit(window)), t \(String(format: "%.2f", CACurrentMediaTime()))")
        fflush(stdout)
    }
    #endif
}

extension View {
    /// The app's root, inside `readsDuoPosture()`: the hinge and the switch to CoverTurningKeeper.
    func keepsHingeDown() -> some View { modifier(KeepsHingeDown()) }
}

private struct KeepsHingeDown: ViewModifier {
    @Environment(\.duoEnvironment) private var duo
    @AppStorage(CoverTurning.key) private var hingeDownOnly = CoverTurning.defaultOn

    func body(content: Content) -> some View {
        content
            .onChange(of: duo.hinge, initial: true) { _, now in CoverTurningKeeper.changed(hinge: now) }
            .onChange(of: hingeDownOnly) { CoverTurningKeeper.changed(hinge: duo.hinge) }
            .onChange(of: duo.window?.size) { CoverTurningKeeper.settle() }     // the window moved to the cover
            #if DEBUG
            .overlay { TurningNote.shown }
            #endif
    }
}

#if DEBUG
/// `-SillTurningNote 1`: which way up iOS has the app, over everything, for the harness's photos (a screenshot follows the
/// interface, so both ways sideways look alike): UIKit's word for it, and a ring where iOS says the real camera is.
private struct TurningNote: View {
    @Environment(\.duoEnvironment) private var duo
    @State private var way: UIInterfaceOrientation = .unknown

    @ViewBuilder static var shown: some View {
        if UserDefaults.standard.bool(forKey: "SillTurningNote") { TurningNote() }
    }

    private var words: String {
        switch way {
        case .portrait: return "upright"
        case .portraitUpsideDown: return "upside down"
        case .landscapeRight: return "landscapeRight"
        case .landscapeLeft: return "landscapeLeft"
        default: return "unknown"
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { time in
            ZStack {
                Text("\(words), hinge \(duo.hinge.rawValue)")
                    .font(.footnote.monospaced()).padding(6).background(.yellow).foregroundStyle(.black)
                ForEach(Array((duo.windowOcclusions ?? []).enumerated()), id: \.offset) { _, r in
                    Rectangle().stroke(.red, lineWidth: 2).frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .onChange(of: time.date) {
                let window = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first
                let now = window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .unknown
                if now != way { way = now; CoverTurningKeeper.log("now", window: window, answer: nil) }
            }
        }
        .allowsHitTesting(false)
    }
}
#endif
