import Foundation
import CoreGraphics
// CoverTurning (iOSClient/CoverTurning.swift) with DuoPosture.swift: the closed iPhone Duo sideways only with the hinge at
// the bottom. usage: check IOSCLIENT (the folder, whose sources the wiring is read from)
var failures = 0, checks = 0
func check(_ what: String, _ ok: Bool, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}
typealias T = CoverTurning
typealias Hinge = DuoPosture.Hinge

// MARK: - Which way is which

// UIKit's own bits (UIInterfaceOrientation.h: portrait 1, upside down 2, landscapeRight 3, landscapeLeft 4; a mask is 1 << it).
check("UIInterfaceOrientationMask's bits", T.Ways.upright.rawValue == 2 && T.Ways.upsideDown.rawValue == 4
      && T.Ways.hingeDown.rawValue == 8 && T.Ways.hingeUp.rawValue == 16)
// The cover upright, 466×678: the lens as the real Duo and the simulator report it, its centre (418.2, 47.8), and the hinge
// down the left edge (Apple's model of the Duo in Xcode 27.1, in cm: the hinge at x 0, the cover from 0.23 to 7.97, its lens
// at 7.18). A quarter turn to the left (landscapeRight) and to the right (landscapeLeft), as the interface then sees them.
let cover = CGSize(width: 466, height: 678)
let lens = CGPoint(x: 418.2, y: 47.8), hinge = CGPoint(x: 0, y: 339)
func turnedLeft(_ p: CGPoint) -> CGPoint { CGPoint(x: p.y, y: cover.width - p.x) }
func turnedRight(_ p: CGPoint) -> CGPoint { CGPoint(x: cover.height - p.y, y: p.x) }
check("the model's lens is where iOS says it is", abs((7.18 - 0.23) / (7.97 - 0.23) * 466 - lens.x) < 1)
check("turned left: the camera at the top left, as iOS reports it there (its box (0, 0, 84×82)), the hinge at the bottom",
      CGRect(x: 0, y: 0, width: 84, height: 82).contains(turnedLeft(lens)) && turnedLeft(hinge) == CGPoint(x: 339, y: 466))
check("turned right: the camera at the bottom right (its box (594, 384, 84×82)), the hinge at the top",
      CGRect(x: 594, y: 384, width: 84, height: 82).contains(turnedRight(lens)) && turnedRight(hinge) == CGPoint(x: 339, y: 0))

// MARK: - The rule

let phone: T.Ways = [.upright, .hingeDown, .hingeUp]              // the Info.plist's for an iPhone
let pad: T.Ways = [.upright, .upsideDown, .hingeDown, .hingeUp]
let hinges: [Hinge] = [.unknown, .closed, .partiallyOpen, .fullyOpen]
check("closed, the switch on: upright and the hinge down", T.allowed(phone, hinge: .closed, innerLit: false, closing: false, hingeDownOnly: true) == [.upright, .hingeDown])
for h in hinges { for inner in [false, true] { for closing in [false, true] { for on in [false, true] { for standard in [phone, pad, [.upright], [.hingeUp], [.hingeDown, .hingeUp]] as [T.Ways] {
    let ways = T.allowed(standard, hinge: h, innerLit: inner, closing: closing, hingeDownOnly: on)
    let limited = h == .closed && (!inner || closing) && on
    check("\(h.rawValue), inner \(inner), closing \(closing), switch \(on), \(standard.rawValue): only the closed cover, or the way to it, with the switch on is limited",
          limited ? !ways.contains(.hingeUp) || standard == .hingeUp : ways == standard)
    check("\(h.rawValue), \(standard.rawValue): never none, never one the Info.plist does not give", !ways.isEmpty && ways.isSubset(of: standard))
    check("\(h.rawValue), \(standard.rawValue): every other way as it was", ways.union(.hingeUp) == standard.union(.hingeUp))
} } } } }
check("only the hinge up left: kept, UIKit throws at none", T.allowed(.hingeUp, hinge: .closed, innerLit: false, closing: false, hingeDownOnly: true) == .hingeUp)
check("closing: from open to closed alone, not a Duo first read closed", hinges.allSatisfy { a in hinges.allSatisfy { b in
    T.closes(from: a, to: b) == (b == .closed && (a == .partiallyOpen || a == .fullyOpen)) } })
// Closed while held with the hinge at the top: upright, on the cover alone, and only where the way it has is not allowed.
let limited: T.Ways = [.upright, .hingeDown]
check("on the cover with the hinge up: upright", T.landing(.hingeUp, allowed: limited, innerLit: false) == .upright)
check("still on the inner screen: nothing asked", T.landing(.hingeUp, allowed: limited, innerLit: true) == nil)
check("the switch off, or the inner's ways: it stays", T.landing(.hingeUp, allowed: phone, innerLit: false) == nil)
for way in [.upright, .upsideDown, .hingeDown, T.Ways(rawValue: 1)] as [T.Ways] {
    check("way \(way.rawValue): it stays", T.landing(way, allowed: limited, innerLit: false) == nil) }
check("never upright where the Info.plist has none", T.landing(.hingeUp, allowed: .hingeDown, innerLit: false) == nil)
// Before the hinge's first reading: the cover by its size, the inner screen and every other iPhone and iPad as unknown.
check("not read yet on the cover, either way: closed", T.hinge(read: .unknown, screen: cover) == .closed
      && T.hinge(read: .unknown, screen: CGSize(width: 678, height: 466)) == .closed)
for size in [(669, 951), (951, 669), (393, 852), (402, 874), (440, 956), (466, 852), (420, 678), (744, 1133), (1032, 1376), (0, 0)] {
    check("not read yet on \(size): unknown", T.hinge(read: .unknown, screen: CGSize(width: size.0, height: size.1)) == .unknown) }
for h in hinges where h != .unknown { check("read \(h.rawValue): as read", T.hinge(read: h, screen: cover) == h) }
check("on unless turned off", T.defaultOn)
check("the switch's place", T.key == "Sill.coverHingeDownOnly")
check("the row's words", T.Copy.rowTitle == "Hinge Down When Sideways"
      && T.Copy.footnote == "On the cover, Sill turns sideways only with the hinge at the bottom. Turn this off to turn it either way.")

// MARK: - The app asks UIKit by it

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "iOSClient"
func source(_ name: String) -> String { (try? String(contentsOfFile: "\(folder)/\(name)", encoding: .utf8)) ?? "" }
let keeper = source("CoverTurningKeeper.swift"), delegate = source("SillAppDelegate.swift"), app = source("SillApp.swift")
let project = source("Sill.xcodeproj/project.pbxproj")
check("the app delegate answers by the keeper", delegate.contains("supportedInterfaceOrientationsFor window: UIWindow?")
      && delegate.contains("CoverTurningKeeper.supported(for: window)"))
check("the keeper starts from the Info.plist's own", keeper.contains("UIApplication.shared.supportedInterfaceOrientations(for: window)"))
check("a change of the hinge asks again", keeper.contains(".onChange(of: duo.hinge, initial: true) { _, now in CoverTurningKeeper.changed(hinge: now) }"))
check("a change of the switch asks again", keeper.contains(".onChange(of: hingeDownOnly) { CoverTurningKeeper.changed(hinge: duo.hinge) }"))
check("the window's move to the cover settles it", keeper.contains(".onChange(of: duo.window?.size) { CoverTurningKeeper.settle() }"))
check("a change of the hinge says whether the Duo is closing", keeper.contains("if now != hinge { closing = CoverTurning.closes(from: hinge, to: now) }"))
check("settling asks for where the rule lands", keeper.contains("guard let to = CoverTurning.landing(way, allowed: allowed(window), innerLit: inner) else { continue }")
      && keeper.contains("scene.requestGeometryUpdate(.iOS(interfaceOrientations: UIInterfaceOrientationMask(rawValue: to.rawValue)))"))
check("the hinge before its first reading, by the screen", keeper.contains("CoverTurning.hinge(read: hinge, screen: window?.screen.bounds.size ?? .zero)"))
check("asking again reaches UIKit", keeper.contains("setNeedsUpdateOfSupportedInterfaceOrientations()"))
if let inside = app.range(of: ".keepsHingeDown()"), let reader = app.range(of: ".readsDuoPosture()") {
    check("the root's keeper inside the hinge's reader", inside.lowerBound < reader.lowerBound)
} else { check("the root keeps the hinge down", false) }
check("the Info.plist gives an iPhone these three, in both builds", project.components(separatedBy: "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = \"UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight\";").count == 3)

print(failures == 0 ? "all \(checks) checks passed" : "\(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
