// HDR (Noah, 2026-12-22, "like for like", 2026-12-23, and "SDR and HDR only for now", 2026-12-24): run.sh says what this compiles and checks.
import CoreVideo
import Foundation
import ScreenCaptureKit
import VideoToolbox

var passes = 0, fails = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name) } }
func near(_ a: Double, _ b: Double, _ d: Double) -> Bool { abs(a - b) <= d }
typealias P = HDRPolicy
typealias Seen = HDRPolicy.Seen

// MARK: The choice

check(HDRChoice.allCases.map(\.rawValue) == ["off", "hlg", "pq"], "the wire words, Off first; \"hlg\" stays taken, for no other use")
check(HDRChoice.read(nil) == .off && HDRChoice.read("") == .off && HDRChoice.read("PQ") == .off && HDRChoice.read("later") == .off
      && HDRChoice.read("hlg") == .hlg && HDRChoice.read("pq") == .pq, "nothing, and a word this build does not know, is off")
check(HDRChoice.allCases.map(\.isOn) == [false, true, true], "off is today's picture")
check(HDRChoice.offered.map(HDRWords.name) == ["SDR", "HDR"] && HDRChoice.offered == [.off, .pq], "exactly two choices, SDR and HDR, which is PQ (Noah, 2026-12-24)")
check(HDRChoice.allCases.map(\.asOffered) == [.off, .off, .pq], "HLG saved or sent by a test build is SDR: HDR is never on by surprise")
check(HDRChoice.allCases.map(\.onRow) == [.off, .pq, .pq] && HDRChoice.read("later").onRow == .off, "a device's row says HDR of a test build's Mac that sends HLG, since its picture is HDR")
check([nil, ["off", "pq"], ["pq", "later", "off", "hlg"]].allSatisfy { HDRChoice.offered(by: $0) == [.off, .pq] } && HDRChoice.offered(by: []) == [.off],
      "a device's row: the two, beside a test build's Mac that says nothing or names HLG too; SDR always")

// MARK: Whether this Mac can, and which screens show it

for major in 14...27 { for silicon in [false, true] {
    check(P.macCan(macOS: major, appleSilicon: silicon) == (major >= 15 && silicon), "macOS \(major), \(silicon ? "Apple silicon" : "Intel")")
} }

// MARK: Which of the Mac's screens are HDR now (like for like)

let screens: [(String, Double, Bool)] = [("an ordinary monitor, as Noah's two", 1, false), ("one whose High Dynamic Range is off", 1.0, false), ("a hair over white", 1.1, false),
    ("a MacBook Air's", 2, true), ("an HDR display of Sill's", 5, true), ("a MacBook Pro's XDR", 16, true), ("a number that is none", .nan, false), ("no end", .infinity, false), ("nothing", 0, false)]
for (name, room, yes) in screens {
    check(P.isHDR(room: room) == yes && P.Shown.screen(room: room).isHDR == yes, "\(name): \(yes ? "HDR" : "not")")
}
check(!P.Shown.none.isHDR && !P.Shown.sills(hdr: false).isHDR && P.Shown.sills(hdr: true).isHDR, "nothing to judge: no; Sill's own: as it was made")
check(P.Shown.sills(hdr: true).said == 5 && P.Shown.screen(room: 16).said == 16 && P.Shown.none.said == 5, "how far over white the stream says it goes: a screen's own, 5 on Sill's")
check(P.displayLine("the Virtual Desktop", id: 123, reference: true, room: 10) == "HDR: the Virtual Desktop is an HDR display (id 123), a reference display: macOS tells its apps there is room for 10.00 times white."
      && P.displayLine("a window's display", id: 4, reference: false, room: 5) == "HDR: a window's display is an HDR display (id 4), not a reference display, which this macOS can't make: HDR videos are toned down on it: macOS tells its apps there is room for 5.00 times white."
      && P.displayLine("the Virtual Desktop", id: 1, reference: true, room: nil) == "HDR: the Virtual Desktop is an HDR display (id 1), a reference display: macOS does not list its screen yet.", "the line as an HDR display of Sill's is up")
check(P.screenLine(.sills(hdr: true), runs: .pq) == nil && P.screenLine(.none, runs: .off) == nil, "the log's line is for the Mac's own screens")
check(P.screenLine(.screen(room: 16), runs: .hlg) == "HDR: macOS says this screen goes to 16.00 times white: sent in HLG."
      && P.screenLine(.screen(room: 1), runs: .off) == "HDR: macOS says this screen goes to 1.00 times white: sent in SDR, as it shows."
      && P.screenLine(.screen(room: 2), runs: .off) == "HDR: macOS says this screen goes to 2.00 times white, and it is sent in SDR (a device, the encoder or an earlier failure stands in the way).", "it says what macOS says, and what is sent")

// MARK: Which devices show it (Noah, 2026-12-23: an exclusion list of the LCD devices that are not Mini-LED; the net for a new model)

typealias D = HDRDevices
let rooms = [0.0, 1, 2, 2.99, 3, 8, 16, -.infinity, .infinity, .nan]
/// Every model Xcode 27.1 knows that runs iOS 17, by its number after the family's name, and whether its screen is a plain LCD.
let iPhones: [(String, Bool)] = ["11,2", "11,4", "11,6", "12,3", "12,5", "13,1", "13,2", "13,3", "13,4", "14,2", "14,3", "14,4", "14,5", "14,7", "14,8", "15,2", "15,3", "15,4", "15,5",
    "16,1", "16,2", "17,1", "17,2", "17,3", "17,4", "17,5", "18,1", "18,2", "18,3", "18,4", "18,5", "19,2", "19,3", "19,4", "19,7"].map { ("iPhone" + $0, false) }
    + ["11,8", "12,1", "12,8", "14,6"].map { ("iPhone" + $0, true) }
let bright = [13: 8 ... 11, 14: 5 ... 6, 16: 3 ... 6, 17: 1 ... 4]
let iPads: [(String, Bool)] = [(7, [1, 2, 3, 4, 5, 6, 11, 12]), (8, Array(1 ... 12)), (11, [1, 2, 3, 4, 6, 7]), (12, [1, 2]), (13, [1, 2] + Array(4 ... 11) + Array(16 ... 19)),
    (14, Array(1 ... 6) + Array(8 ... 11)), (15, Array(3 ... 8)), (16, Array(1 ... 6) + Array(8 ... 11)), (17, Array(1 ... 4))].flatMap { family, numbers in
    numbers.map { ("iPad\(family),\($0)", !(bright[family]?.contains($0) ?? false)) } }
check(iPhones.count == 39 && iPads.count == 72, "every model there is: \(iPhones.count) iPhones, \(iPads.count) iPads")
for (model, lcd) in iPhones + iPads where rooms.contains(where: { D.shows(model: model, room: $0) != !lcd }) || (D.lcd[model] != nil) != lcd { check(false, "\(model), \(lcd ? "an LCD: no row" : "not an LCD: the row"), whatever its screen says") }
check(D.lcd.count == (iPhones + iPads).filter(\.1).count, "the list has those and no other: \(D.lcd.count)")
check(D.lcd.allSatisfy { !$0.value.isEmpty && ($0.value.hasPrefix("iPhone") == $0.key.hasPrefix("iPhone")) }, "each with its name")
check(D.shows(model: "iPhone20,1", room: 1), "an iPhone newer than this build: the row, since every new one is OLED")
for new in ["iPad16,12", "iPad18,1", "iPad13,99", "Mac16,1", ""] {
    check(rooms.allSatisfy { D.shows(model: new, room: $0) == ($0 >= 3) }, "\(new.isEmpty ? "a model that says none" : new), unknown: only if its screen goes to 3 times white")
}

// MARK: Which devices take it

check(P.takes(helloSaid: .some(1), connectedFor: 0) == .yes && P.takes(helloSaid: .some(2), connectedFor: 9) == .yes, "a hello with it: yes")
check(P.takes(helloSaid: .some(nil), connectedFor: 0) == .no && P.takes(helloSaid: .some(0), connectedFor: 0) == .no, "a hello without it: no, at once")
check(P.takes(helloSaid: nil, connectedFor: 0) == .waiting && P.takes(helloSaid: nil, connectedFor: 0.99) == .waiting
      && P.takes(helloSaid: nil, connectedFor: 1) == .no, "no hello yet: waited for a second, then no")

// MARK: When it runs, and the display: every state there is, against the rules in words

let mixes: [[P.Takes]] = [[], [.yes], [.no], [.waiting], [.yes, .yes], [.yes, .no], [.yes, .waiting], [.no, .waiting]]
let shows: [P.Shown] = [.none, .sills(hdr: false), .sills(hdr: true), .screen(room: 1), .screen(room: 2), .screen(room: 16)]
var states = 0
for choice in HDRChoice.allCases { for can in [false, true] { for refused in [false, true] { for make in [false, true] { for software in [false, true] {
    for shown in shows { for display in [nil, false, true] as [Bool?] { for devices in mixes {
        states += 1
        let s = Seen(choice: choice, macCan: can, refused: refused, canMake: make, software: software, shown: shown, displayHDR: display, devices: devices)
        let every = !devices.isEmpty && !devices.contains(.no) && !devices.contains(.waiting)
        let wanted = choice != .off && can && !refused
        let bright = shown == .sills(hdr: true) || shown == .screen(room: 2) || shown == .screen(room: 16)
        let runs = P.runs(s)
        if runs != (wanted && !software && bright && every ? choice : .off) { check(false, "runs: \(s) gave \(runs)") }
        let should = P.displayHDR(s)
        if should != (wanted && make && (display == true || every)) { check(false, "the display: \(s) gave \(should)") }
        if P.remakes(s) != (display != nil && display != should) { check(false, "made anew: \(s)") }
        // A window's display: as the Virtual Desktop's, and only where the screen it came from is HDR.
        for home in shows where P.stageHDR(s, home: home) != (should && home.isHDR) { check(false, "a window's display: \(s) from \(home)") }
        // What a person would notice.
        if runs != .off, !shown.isHDR { check(false, "an ordinary screen sent as HDR: \(s)") }
        if runs != .off, devices.contains(.no) || devices.contains(.waiting) { check(false, "a 10-bit picture beside a device that did not say it shows one: \(s)") }
        if choice == .off, runs != .off || should { check(false, "off is today's picture, on today's display: \(s)") }
        if display == true, wanted, make, P.remakes(s) { check(false, "a device that comes and goes makes the display anew: \(s)") }
        // The Mac's own screens need no display of Sill's.
        var none = s; none.displayHDR = nil; none.canMake = false
        if P.runs(none) != runs { check(false, "the Mac's own screen waits for a display of Sill's: \(s)") }
    } } }
} } } } }
check(states == 3 * 2 * 2 * 2 * 2 * shows.count * 3 * mixes.count, "every state looked at: \(states)")
// Once made as it should be, it is not made anew: no loop, whatever the devices.
for devices in mixes { for choice in HDRChoice.allCases { for home in shows {
    var s = Seen(choice: choice, macCan: true, displayHDR: nil, devices: devices)
    s.displayHDR = P.displayHDR(s)
    let stage = P.stageHDR(Seen(choice: choice, macCan: true, displayHDR: nil, devices: devices), home: home)
    if P.remakes(s) { check(false, "made for \(choice.rawValue) with \(devices), and made anew") }
    if P.stageHDR(Seen(choice: choice, macCan: true, displayHDR: stage, devices: devices), home: home) != stage { check(false, "a window's, from \(home)") }
} } }
check(true, "a display once made as it should be stays")
var toggled = Seen(choice: .hlg, macCan: true, shown: .sills(hdr: true), displayHDR: true, devices: [.yes])
toggled.choice = .pq
check(!P.remakes(toggled) && P.runs(toggled) == .pq, "between two HDR curves the display stays")
for (choice, made) in [(HDRChoice.pq, false), (.off, true)] {
    var s = P.Seen(choice: choice, macCan: true, displayHDR: made, devices: [.yes])
    s.shown = .sills(hdr: made)
    check(P.remakes(s), "Color changed to \(choice.rawValue): made anew")
    s.staysAsMade = true
    check(!P.remakes(s) && P.runs(s) == .off, "…another was no use: it stays as it is, and is sent in SDR (\(choice.rawValue))")
}

// MARK: White

check(near(P.white(.pq), 0.508, 0.001), "PQ: white at 100 nits, the code macOS's capture gave (\(P.white(.pq)))")
check(near(P.white(.hlg), 0.75, 0.0001), "HLG: white at the standard's 75 in 100 (\(P.white(.hlg)))")
check(P.white(.off) == 1, "today's picture: white is the top")
check(near(P.code(timesWhite: 8, in: .pq), 0.7282, 0.002), "PQ: 8 times white is 800 nits (\(P.code(timesWhite: 8, in: .pq)))")
for c in [HDRChoice.hlg, .pq] {
    let codes = stride(from: 0.0, through: 4.9, by: 0.05).map { P.code(timesWhite: $0, in: c) }
    check(codes.first! < 0.001 && zip(codes, codes.dropFirst()).allSatisfy { $0 < $1 } && codes.last! <= 1, "\(c.rawValue): brighter is a higher code, up to 4.9 times white")
}
check(P.code(timesWhite: -1, in: .hlg) == 0 && P.code(timesWhite: 1e9, in: .hlg) <= 1.0001 && P.code(timesWhite: 1e9, in: .pq) <= 1.0001, "held to the curve's ends")

// MARK: The encoder's properties

func value(_ key: CFString, _ c: HDRChoice) -> String? { P.encoderProperties(c).first { $0.key == key }.map { "\($0.value)" } }
check(P.encoderProperties(.off).isEmpty, "off: nothing beside today's")
for c in [HDRChoice.hlg, .pq] {
    check(value(kVTCompressionPropertyKey_ProfileLevel, c) == kVTProfileLevel_HEVC_Main10_AutoLevel as String, "\(c.rawValue): Main 10")
    check(value(kVTCompressionPropertyKey_ColorPrimaries, c) == kCVImageBufferColorPrimaries_ITU_R_2020 as String
          && value(kVTCompressionPropertyKey_YCbCrMatrix, c) == kCVImageBufferYCbCrMatrix_ITU_R_2020 as String, "\(c.rawValue): BT.2020")
}
check(value(kVTCompressionPropertyKey_TransferFunction, .hlg) == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String
      && value(kVTCompressionPropertyKey_TransferFunction, .pq) == kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String, "each in its own curve")
check(value(kVTCompressionPropertyKey_HDRMetadataInsertionMode, .hlg) == kVTHDRMetadataInsertionMode_None as String, "HLG without data for each frame, which made it slow")
check([HDRChoice.hlg, .pq].allSatisfy { P.encoderProperties($0).filter(\.must).count == 4 && P.encoderProperties($0).prefix(4).allSatisfy(\.must) }, "the profile and the three colours are musts, the rest hints")
check(value(kVTCompressionPropertyKey_HDRMetadataInsertionMode, .pq) == nil && value(kVTCompressionPropertyKey_MasteringDisplayColorVolume, .hlg) == nil
      && P.masteringDisplay(500).count == 24 && P.lightLevels(500).count == 4, "PQ with HDR10's two, 24 and 4 bytes")
func light(_ room: Double?) -> (Data?, Data?) {
    let p = room.map { P.encoderProperties(.pq, room: $0) } ?? P.encoderProperties(.pq)
    func data(_ k: CFString) -> Data? { p.first { $0.key == k }.flatMap { $0.value as? Data } }
    return (data(kVTCompressionPropertyKey_ContentLightLevelInfo), data(kVTCompressionPropertyKey_MasteringDisplayColorVolume))
}
for room in [nil, 5] as [Double?] {
    check(light(room).0 == Data([0x01, 0xF4, 0, 200]) && light(room).1?[16 ..< 20] == Data([0x00, 0x4C, 0x4B, 0x40]),
          "both say 500 nits on Sill's display, not the 1000 that has a device darken white to make room, nor the 4000 a video may reach")
}
check(light(16).0 == Data([0x03, 0x20, 0, 200]) && light(16).1?[16 ..< 20] == Data([0x00, 0x7A, 0x12, 0x00]), "an XDR screen's 16 times white: 800 nits said, no more")
check(light(2).0 == Data([0, 200, 0, 200]) && light(1.3).0 == Data([0, 130, 0, 130]), "a MacBook Air's 200, and an average never over the brightest")
check([0, 1, .nan, -.infinity].map { P.peakNits(room: $0) } == [100, 100, 100, 100] && P.peakNits(room: 1e9) == 800, "never less than white, never a number that is none")
check(P.colorSpaceName(.hlg) == CGColorSpace.itur_2100_HLG && P.colorSpaceName(.pq) == CGColorSpace.itur_2100_PQ
      && P.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, "the capture asks for the same curve, in 10 bits as the encoder takes them")

// The capture's settings, read back once everything made on the way is gone: the two strings are held by nobody (SCStream.h's
// `assign`), so each must be a constant of the system's. No stream is made of them here.
if #available(macOS 15.0, *) {
    for c in HDRChoice.allCases {
        let config = autoreleasepool { P.captureConfiguration(c) }
        let churn = (0 ..< 2_000).map { "ITU_R_\($0)_something longer than a tagged string" as NSString }
        check(config.colorSpaceName as String == (c == .hlg ? CGColorSpace.itur_2100_HLG : c == .pq ? CGColorSpace.itur_2100_PQ : CGColorSpace.sRGB) as String
              && config.pixelFormat == (c.isOn ? P.pixelFormat : kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
              && config.captureDynamicRange == (c.isOn ? .hdrCanonicalDisplay : .SDR), "\(c.rawValue): the capture's colour space, pixels and range")
        if c.isOn {
            check(config.colorMatrix as String == "ITU_R_2020" && Unmanaged.passUnretained(config.colorMatrix).toOpaque() == Unmanaged.passUnretained(kCVImageBufferYCbCrMatrix_ITU_R_2020).toOpaque(),
                  "\(c.rawValue): its matrix is CoreVideo's own constant, never a string that goes (\(churn.count))")
        }
    }
}

// MARK: A frame that is not what it would be called

let pqName = kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String, hlgName = kCVImageBufferTransferFunction_ITU_R_2100_HLG as String
check(P.wrongCurve(.pq, said: pqName) == nil && P.wrongCurve(.hlg, said: hlgName) == nil && P.wrongCurve(.hlg, said: nil) == nil && [nil, pqName, hlgName, "x"].allSatisfy { P.wrongCurve(.off, said: $0) == nil },
      "the curve asked for, and HLG's, which macOS leaves unnamed: sent")
check(P.wrongCurve(.pq, said: nil) == "macOS's frames say no curve where PQ was asked for" && P.wrongCurve(.pq, said: hlgName) != nil && P.wrongCurve(.pq, said: "ITU_R_709_2") != nil
      && P.wrongCurve(.hlg, said: pqName) != nil && P.wrongCurve(.hlg, said: "ITU_R_709_2") == "macOS's frames say ITU_R_709_2 where HLG was asked for", "another, or none for PQ: never sent as HDR")

// MARK: Whether the encoder holds the rate

func run(_ rate: Int, _ seconds: [(Int, Int)]) -> [Int?] {
    var p = P.Pace(rate: rate)
    return seconds.map { p.second(encoded: $0.0, skipped: $0.1); return p.keepsUpAt }
}
func of(_ n: Int, _ e: Int, _ s: Int) -> [(Int, Int)] { Array(repeating: (e, s), count: n) }
let slow = run(120, of(20, 90, 28))
check(slow.prefix(11).allSatisfy { $0 == nil } && slow[11] == 90, "90 of 120 for ten seconds, after the first two: said, once ten were seen")
check(run(120, of(40, 114, 5)).allSatisfy { $0 == nil }, "113 to 115, as Noah's Mac measured: never said")
check(run(120, of(40, 108, 11)).allSatisfy { $0 == nil } && run(120, of(40, 107, 11)).last! == 105, "under nine tenths alone (108 of 120)")
check(run(120, of(40, 3, 0)).allSatisfy { $0 == nil } && run(120, of(40, 60, 5)).allSatisfy { $0 == nil }, "a still picture, or a 60 fps video on it: the encoder is not the reason")
check(run(60, of(40, 50, 9)).last! == 50 && run(60, of(40, 55, 4)).allSatisfy { $0 == nil }, "at 60 the same nine tenths")
check(run(120, of(2, 90, 20) + of(9, 90, 28) + of(1, 118, 0) + of(9, 90, 28)).allSatisfy { $0 == nil }, "a second that held it starts the ten again")
check(run(120, of(2, 90, 20) + of(9, 90, 28) + of(30, 2, 0) + of(1, 90, 28)).last! == 90, "still seconds between say nothing either way")
let back = run(120, of(12, 90, 28) + of(9, 118, 0))
check(back.last! == 90 && run(120, of(12, 90, 28) + of(10, 118, 0)).last! == nil, "said until ten seconds held it again")
check(run(120, of(12, 90, 28) + of(9, 118, 0) + of(1, 90, 28) + of(9, 118, 0)).last! == 90, "a slow second starts the good ten again")
check(run(120, of(12, 88, 28) + of(10, 71, 40)).last! == 70, "the number follows the last ten seconds, to the nearest five")
check(run(120, of(12, 0, 119)).last! == 5, "never about nothing")

// MARK: The levers and the notice

func levers(_ rate: Int, about: Int = 75, rates: [Int] = SettingsChoices.maxFPS, scale: Double = 2, paired: Bool = true) -> [HDRLever] {
    HDRLever.offered(rate: rate, about: about, rates: rates, captureScale: scale, paired: paired)
}
check(levers(120) == [.sixty, .standard, .off], "at 120 and Retina: 60, a smaller picture, off, in that order")
check(levers(60) == [.standard, .off] && levers(120, scale: 1) == [.sixty, .off]
      && levers(60, scale: 1) == [.off] && levers(120, paired: false) == [.sixty, .standard], "none that would change nothing, nor that the Mac would refuse")
check(levers(120, about: 80) == [.eighty, .standard, .off] && levers(120, about: 105) == [.eighty, .standard, .off], "a Mac that holds about 80: 80 in place of 60")
check(levers(120, about: 75) == [.sixty, .standard, .off] && levers(120, about: 80, rates: [30, 60, 120]) == [.sixty, .standard, .off]
      && levers(120, about: 80, rates: SettingsChoices.frameRates(offered: nil)) == [.sixty, .standard, .off], "one that holds fewer, or that takes no 80: 60")
check(levers(80, about: 80) == [.sixty, .standard, .off] && levers(80, about: 80) == [.sixty, .standard, .off] && levers(100, about: 80) == [.eighty, .standard, .off], "at 80 that can't be held: 60")
check(HDRLever.eighty.change == HostSettingsChange(maxFPS: 80) && HDRLever.sixty.change == HostSettingsChange(maxFPS: 60) && HDRLever.standard.change == HostSettingsChange(captureScale: 1)
      && HDRLever.off.change.hdr == "off" && HDRLever.off.change.maxFPS == nil && !HDRLever.off.change.isEmpty, "each the setting of its name, and no other")
var n = HDRNotice()
check(n.shows == nil, "no notice before the Mac says it")
n.heard(HDRState(running: "pq"))
check(n.shows == nil, "nor while the encoder holds the rate")
n.heard(HDRState(running: "pq", keepsUpAt: 90))
check(n.shows == 90, "it shows, with the number")
n.heard(HDRState(running: "pq", keepsUpAt: 85))
check(n.shows == 85, "the newest number")
n.close()
n.heard(HDRState(running: "pq", keepsUpAt: 80))
check(n.shows == nil && n.state?.keepsUpAt == 80, "closed: not again this connection, and Settings still knows")
var once = HDRNotice()
once.heard(HDRState(running: "pq", keepsUpAt: 90))
once.heard(HDRState(running: "pq"))
once.heard(HDRState(running: "pq", keepsUpAt: 90))
check(once.shows == nil, "once a connection: it was over, and does not come back")
once = HDRNotice()
once.heard(HDRState(running: "pq", keepsUpAt: 90))
check(once.shows == 90, "a new connection starts afresh")

// MARK: The words (one place: a change of words changes these lines alone)

typealias W = HDRWords
check([W.row] + HDRChoice.allCases.map(W.name) == ["Color", "SDR", "HDR", "HDR"], "the row and its two values; no curve's name")
check(W.footnote(mac: "Mac mini") == "HDR shows brighter highlights in HDR videos, photos and games. It works on the Virtual Desktop and on any screen of Mac mini that’s HDR, with its windows. SDR is the standard picture.", "its footnote")
check(W.without("iPad mini") == "iPad mini can’t show HDR, so every device gets SDR while it’s connected."
      && W.without("") == "A connected device can’t show HDR, so every device gets SDR while it’s connected.", "another device in the way")
check(W.noticeTitle(rate: 120) == "HDR can’t keep up at 120 fps" && W.noticeBody(mac: "Mac mini", about: 90) == "Mac mini can encode about 90 a second in HDR at this size.", "the notice")
check(HDRLever.allCases.map { W.lever($0, rate: 120) } == ["HDR at 80 fps", "HDR at 60 fps", "HDR at 120 fps, Standard Resolution", "SDR at 120 fps"], "its buttons, in the row's names")
check(["sdr", "off", "hlg", "pq", "SDR", "hdr", ""].map { HDRChoice.typed($0) } == [.off, .off, nil, .pq, nil, .pq, nil] && W.typed == "--hdr takes sdr or hdr.", "the command line's words")
check(W.codec(.off) == "HEVC" && W.codec(.pq) == "HEVC 10-bit, HDR", "Stats for Nerds")
check(W.room(now: 2.437, most: 8, device: "iPhone") == "This iPhone’s screen up to 2.4× white now, 8× at most" && W.room(now: 1, most: 16.04, device: "iPad") == "This iPad’s screen up to 1× white now, 16× at most"
      && W.room(now: .nan, most: .infinity, device: "iPhone") == "This iPhone’s screen up to ?× white now, ?× at most", "and how bright the screen goes")
let everyWord = [W.row, W.footnote(mac: "M"), W.without("D"), W.smoothing, W.noticeTitle(rate: 1),
                 W.noticeBody(mac: "M", about: 1), W.macFootnote, W.macStatus, W.close, W.typed, W.codec(.pq)] + HDRChoice.allCases.map(W.name) + HDRLever.allCases.map { W.lever($0, rate: 1) }
check(everyWord.allSatisfy { !$0.contains("'") && !$0.contains("—") }, "curly apostrophes, no dashes")
check(everyWord.allSatisfy { !$0.contains("PQ") && !$0.contains("HLG") }, "nobody reads a curve's name")
check(P.curve(.pq) == "PQ" && P.words(.pq) == "HDR (PQ, 10-bit)" && P.words(.off) == "the 8-bit picture", "the log alone names it")

check(W.macFootnote == "HDR shows brighter highlights in HDR videos, photos and games. It works on the Virtual Desktop and on any screen of this Mac that’s HDR, with its windows. It needs an iPhone or iPad with an HDR screen; while one without is connected, every device gets SDR, the standard picture.", "the Mac's footnote")

// MARK: The colours of the chosen HDR (Noah, 2026-12-23: "be colorful when selected")

/// WCAG's relative luminance and contrast of 0xRRGGBB colours, given as their three parts.
func parts(_ rgb: UInt32) -> [Double] { [16, 8, 0].map { Double(rgb >> UInt32($0) & 255) / 255 } }
func luminance(_ p: [Double]) -> Double { zip(p, [0.2126, 0.7152, 0.0722]).map { ($0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4)) * $1 }.reduce(0, +) }
/// Every tenth of the way through a gradient.
func along(_ c: HDRChoice) -> [[Double]] {
    let s = HDRPaint.colors(c).map(parts)
    return zip(s, s.dropFirst()).flatMap { a, b in (0 ... 10).map { i in (0 ..< 3).map { a[$0] + (b[$0] - a[$0]) * Double(i) / 10 } } }
}
func hue(_ p: [Double]) -> Double {
    let hi = p.max()!, d = hi - p.min()!
    let h = d == 0 ? 0 : hi == p[0] ? (p[1] - p[2]) / d : hi == p[1] ? 2 + (p[2] - p[0]) / d : 4 + (p[0] - p[1]) / d
    return (h * 60 + 360).truncatingRemainder(dividingBy: 360)
}
func apart(_ a: Double, _ b: Double) -> Double { let d = abs(a - b); return min(d, 360 - d) }
check(HDRPaint.colors(.off).isEmpty, "SDR chosen is an ordinary segment")
for c in [HDRChoice.pq] {
    let worst = along(c).map { (luminance($0) + 0.05) / (luminance(parts(HDRPaint.ink)) + 0.05) }.min() ?? 0
    check(HDRPaint.colors(c).count == 3 && worst >= 7, "\(c.rawValue): its name reads at every point of its colours (contrast \(String(format: "%.1f", worst)), 7 asked)")
    let hues = HDRPaint.colors(c).map { hue(parts($0)) }
    check(apart(hues[0], hues[2]) >= 60, "\(c.rawValue): from one colour to quite another")
}

// MARK: The hook, and where the host uses the rules (read from the repository)

func rooms(_ v: String) -> [String] { P.testHook(environment: ["SILL_TEST_HDR": v], testHost: true).rooms.map { "\($0.screen)=\($0.room)@\($0.at)" } }
check(rooms("pq@2,screen1=5@0,screen2=1@9.5") == ["1=5.0@0.0", "2=1.0@9.5"] && hook("pq@2,screen1=5@0") == (true, ["pq@2.0"], true), "a said screen's High Dynamic Range, beside the choice's steps")
check(["screen=5@1", "screen0=5@1", "screen1@1", "screen1=0.5@1", "screen1=5", "screen1=nan@1", "window1=5@1"].allSatisfy { !hook($0).on }, "one that does not read: ignored whole")
func hook(_ v: String?, _ testHost: Bool = true) -> (on: Bool, steps: [String], line: Bool) {
    let h = P.testHook(environment: v.map { ["SILL_TEST_HDR": $0] } ?? [:], testHost: testHost)
    return (h.on, h.steps.map { "\($0.choice.rawValue)@\($0.at)" }, h.line != nil)
}
check(hook(nil) == (false, [], false) && hook("0") == (false, [], false), "no hook, no line")
check(hook("hlg@6,pq@12.5,off@18") == (true, ["hlg@6.0", "pq@12.5", "off@18.0"], true), "with its steps")
check(["later@6", "hlg", "hlg@x", "hlg@-1", "hlg@6,"].map { hook($0).on } == [false, false, false, false, true], "a step that does not read: ignored whole, and said")
check(P.testHook(environment: ["SILL_TEST_HDR": "1"], testHost: false).on == false && P.testHook(environment: ["SILL_TEST_HDR": "1"], testHost: false).line != nil
      && P.testHook(environment: ["SILL_TEST_HDR": "1"], testHost: true).on, "the hook on a test host alone")
let root = FileManager.default.currentDirectoryPath
func source(_ path: String) -> String { (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? "" }
let host = source("Sources/SillHost/StreamCoordinator.swift"), server = source("Sources/SillHost/StreamServer.swift")
let client = source("iOSClient/StreamClient.swift"), view = source("iOSClient/HEVCDisplayView.swift")
check(host.contains("let hdr = picture == .placeholder ? .off : HDRPolicy.runs(hdrSeen(of: source))"), "a locked Mac's still: never; else by the display that shows it")
check(host.contains("guard hdr.isOn, !shuttingDown, source == .desktop ? lockAllowed.display : lockAllowed.windows else { throw error }")
      && host.contains("picture: picture, asItIs: asItIs, hdr: .off)\n            hdrRefused = true\n"), "one that does not start in HDR: once more in SDR, never while locked, and HDR off only when that one starts")
check(host.contains("VirtualStage.room(of: id).map { .screen(room: $0) }")
      && source("Sources/SillHost/VirtualStage.swift").contains("screen(for: id).map { Double($0.maximumPotentialExtendedDynamicRangeColorComponentValue) }"), "a screen by the most macOS says it goes to, never by what it goes to at this moment")
check(host.contains("guard hdrOwed else { hdrOwed = true; return }") && host.contains("self?.hdrLook()"), "looked at once a second, the same answer twice")
check(host.contains("stage.hdr = stageHDR(for: id, cameFrom: home ?? w.frame)"), "a window's display by the screen it came from")
let stageSource = source("Sources/SillHost/VirtualStage.swift")
check(stageSource.contains("displays.sharing(.stage) == nil, d.hdr == hdr,") && stageSource.components(separatedBy: "if hdr { withoutHDR(").count == 3, "and made anew for it; one that can't be made HDR is made ordinary at once")
check(host.contains("server.broadcast(frame, picture: picture, hdr: hdr.isOn, note: note, framed: data)") && host.contains("payload: sets), picture: picture, hdr: hdr.isOn)"), "every 10-bit frame and its parameter sets are said to be")
check(server.contains("                if hdr, !client.takesHDR {\n                    Stats.shared.bump(\"net.notHDR\")\n                    client.needsKeyframe = true\n                    continue\n")
      && server.contains("client.takesHDR = HDRWire.deviceTakes(hello.hdr)"), "and go to no device that did not say it takes them")
let segments = source("Sources/SillMenuBar/ColorSegments.swift")
check(segments.contains(".accessibilityRepresentation {\n                Picker(HDRWords.row, selection: $choice)") && segments.contains("Text(HDRWords.name($0)).tag($0)"),
      "VoiceOver meets the system's own control, with the same words whatever the colours")
check(segments.contains("            .textSelection(.disabled)\n            .accessibilityRepresentation {") && !segments.contains(".textSelection(.enabled)"),
      "its words can't be selected: a row of the Mac's Settings makes them so, and then a click on SDR or HDR selects the word and changes nothing")
check(source("iOSClient/HostSettingsPanel.swift").contains("ColorSegments(choice: binding(choice) { HostSettingsChange.hdr($0.rawValue) }, choices: choices)")
      && source("iOSClient/HostSettingsPanel.swift").contains("let choice = HDRChoice.read(word).onRow, choices = HDRChoice.offered(by: state.hdr?.choices)")
      && source("Sources/SillMenuBar/SettingsPanes.swift").contains("LabeledContent(HDRWords.row) { ColorSegments(choice: hdr, choices: HDRChoice.offered) }"), "the same control in both apps")
check(host.contains("        if hdrMacCan {\n            state.hdr = s.hdr\n            state.hdr?.choices = HDRChoice.offered.map(\\.rawValue)\n        } else {\n            state.settings.hdr = nil\n        }"), "a Mac says what it offers, and one that can't says nothing of it")
check(source("Sources/SillHost/HostConfig.swift").contains("package var hdr = HDRChoice.off { didSet { hdr = hdr.asOffered } }"), "what is not offered is never kept, whoever sets it")
check(["Sources/SillHost", "Sources/SillMenuBar", "Sources/SillHostCLI", "Sources/StreamProtocol", "iOSClient"].allSatisfy { folder in
    let files = (FileManager.default.enumerator(atPath: root + "/" + folder)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".swift") }
    return !files.isEmpty && files.allSatisfy { !source(folder + "/" + $0).contains("SillHDR" + "Reference") }
}, "the reference display is the rule, with no key of a test build's to read")
let capture = source("Sources/SillHost/WindowCapture.swift")
check(capture.contains("HDRPolicy.wrongCurve(asked, said: CVBufferCopyAttachment(pixelBuffer, kCVImageBufferTransferFunctionKey, nil) as? String)") && capture.contains("        }\n        guard !wrong else { return }\n")
      && host.contains("                self.hdrRefused = true\n                print(HDRPolicy.refusedLine(what))\n                self.lookAtHDR()"), "a capture's first frame that names another curve: none of its frames sent, and SDR in its place")
check(host.contains("let hdr = HDRPolicy.displayHDR(hdrSeen(making: true))") && host.contains("s.remakes = HDRPolicy.remakes(hdrSeen())"), "the Virtual Desktop is made by the rule, and made anew by it")
check(host.contains("        s.staysAsMade = hdrStaysAsMade\n") && host.contains("hdrRefused = false; hdrDisplayRefused = false; hdrStaysAsMade = false\n")
      && host.contains("VirtualDesktopLife.swapFailedLine(hdr: hdr, why: why, changed: headlessDisplay?.hdr == hdr))\n        hdrStaysAsMade = true\n"), "another in its place that was no use is not tried again until Color is chosen again")
check(source("Sources/SillHost/WindowCapture.swift").contains("let config = HDRPolicy.captureConfiguration(hdr)"), "the capture is set up there alone")
check(client.contains("if HDRScreen.shows { hello.hdr = HDRWire.generation }"), "a device says it only for a screen that shows it")
check(source("iOSClient/HDRNoticeCard.swift").contains("var now = HDRDevices.shows(model: model, room: Double(UIScreen.main.potentialEDRHeadroom))"), "by its model and its own screen, never a display plugged into it")
check(view.contains("if let ownRenderer, !hdr.isOn {"), "Picture Smoothing's 8-bit renderer is given no HDR frame")

// MARK: A Mac with no screen (Noah, 2026-12-25)

for choice in HDRChoice.offered {
    for made in [nil, false, true] as [Bool?] {
        for device in [P.Takes.yes, .no, .waiting] {
            for canMake in [true, false] {
                var s = P.Seen(choice: choice, macCan: true, canMake: canMake, displayHDR: made, devices: [device])
                s.shown = made.map { .sills(hdr: $0) } ?? .none
                let waits = choice.isOn && made == false && device == .yes && canMake
                check((P.noScreenLine(s) != nil) == waits, "a Mac with no screen, Color \(choice.rawValue), its display \(String(describing: made)), \(device), can \(canMake): waits \(waits)")
                if made == true { check(P.runs(s) == (choice.isOn && device == .yes ? choice : .off), "…its HDR display sent in what Color says, at once") }
            }
        }
    }
}
check(P.noScreenLine(P.Seen(choice: .pq, macCan: true, displayHDR: false, devices: [.yes]))
      == "HDR: Sill's display for this Mac, which has no screen, was made without HDR, and it is the only one: the picture stays SDR until it is made again (its switch in Settings › Virtual Display off and on, or Sill opened again).", "its line")

// MARK: The HDR test on the device (-SillHDRTest)

typealias T = HDRTestPlan
let plainBox = T.boxes.firstIndex(of: nil)! + 1
func box(_ s: T.Step) -> Int { T.boxes.firstIndex(of: s)! + 1 }
/// The verdict where these boxes shone, the plain one too or not, and iOS's number moved for `got` alone.
func verdict(_ shone: Set<T.Step>, plain: Bool = false, got: Set<T.Step> = Set(T.Step.allCases), most: Double = 5, lowPower: Bool = false) -> String {
    T.verdict(Dictionary(uniqueKeysWithValues: T.Step.allCases.map { ($0, T.Reading(before: 1, most: got.contains($0) ? 5 : 1)) }),
              tapped: Set(shone.map(box)).union(plain ? [plainBox] : []), most: most, lowPower: lowPower)
}
let every = Set(T.Step.allCases), references = every.filter(\.isReference), ours = every.subtracting(references), wrong = "iOS's number is wrong here"
check(references == [.metal, .file] && T.Step.allCases == [.bare, .sill, .stream, .streamHLG, .timed, .metal, .file], "two references, after Sill's own: their room helps no other")
check(Set(T.boxes.compactMap { $0 }) == every && T.boxes.count == every.count + 1, "a box for each, and one plain one")
check(Double(T.Step.allCases.count) * (T.shows + T.rests) + 1 < 60 && T.leastRest < T.rests && T.afterRoom < T.shows, "the first part under a minute, whatever the screen does")
check(verdict([], got: [], most: 1).contains("not proven to be the iPhone") && !verdict([], got: [], most: 1).contains("Low Power")
      && verdict([], got: [], most: 1, lowPower: true).contains("Low Power Mode is on"), "nothing at all: the phone is not blamed, and Low Power Mode only when it is on")
check(verdict([]).contains("nothing shone") && verdict([], got: [], most: 2).contains("nothing shone"), "room by iOS's number and nothing seen")
check(verdict(every, got: [], most: 1).contains(wrong) && verdict([.file], got: [], most: 1).contains(wrong) && !verdict(every).contains(wrong)
      && !verdict(every, got: [.metal], most: 1).contains(wrong) && !verdict(every, got: [], most: 1.2).contains(wrong), "what a person sees goes before iOS's number, which is called wrong only where it never moved")
check(verdict(every, plain: true).contains("Unclear: box \(plainBox)") && verdict([], plain: true).contains("Unclear"), "the plain box tapped: nothing is concluded")
check(verdict(ours).contains("references are broken") && references.allSatisfy { verdict([$0]).contains("the frames.") }, "no reference shines; a reference alone does")
check(verdict(references.union([.timed])).contains("only with a time") && verdict(references.union([.timed, .streamHLG])).contains("only with a time"), "the frames' times")
check(verdict(references.union([.bare, .timed])).contains("the view is in the way") && verdict(every.subtracting([.stream])).contains("round it is in the way"), "the view, or the stream's screen")
check(verdict(every.subtracting([.streamHLG])).contains("HLG gets none") && verdict(references.union([.streamHLG])).contains("PQ gets none"), "one curve")
check(verdict(every).contains("what the Mac sent") && verdict(every.subtracting([.metal])).contains("what the Mac sent"), "Sill's picture shines, by one reference or two")
check(T.verdict([.metal: .init(before: 1, most: 5)], tapped: [], most: 5, lowPower: false) == "Not finished.", "nothing before the end")
check(T.line(.metal, .init(before: 1, most: 7.96)) == "Light drawn straight to the screen: iOS says 8.0× white" && T.line(.sill, .init(before: 2, most: 2)) == "Sill's picture, PQ: iOS says 2.0× white (2.0× was there before)"
      && !T.Reading(before: 1, most: 1.05).got && T.Reading(before: 1, most: 1.1).got, "each line")
check(T.seen([4, 1, 9]) == "Shining boxes: 1, 4, 9" && T.seen([]) == "Shining boxes: none", "the taps, in order")
check([0.02, 0.5, 1, 4].allSatisfy { abs(T.pq($0) - HDRPolicy.code(timesWhite: $0, in: .pq)) < 1e-6 && abs(T.hlg($0) - HDRPolicy.code(timesWhite: $0, in: .hlg)) < 1e-6 } && abs(T.hlg(1) - 0.75) < 1e-6, "the references' light is made as the Mac makes Sill's")
let testing = source("iOSClient/HDRTest.swift"), refs = source("iOSClient/HDRTestReferences.swift")
check(testing.hasPrefix("#if DEBUG\n") && refs.hasPrefix("#if DEBUG\n"), "none of it in a build people get")
let letters = T.picture(width: 640, height: 384)
func pixel(_ x: Double) -> Double { letters[192 * 640 + Int(x * 640)] }
check(pixel(T.inLetter) == 4 && pixel(T.besideLetter) == 1 && pixel(0.05) == T.ground && Set(letters) == [T.ground, 1, 4], "the letters at 4 times white, in a square of white, on dark grey")
check(view.contains("displayLayer.wantsExtendedDynamicRangeContent = curve.isOn\n        if #available(iOS 26.0, *) { displayLayer.preferredDynamicRange = curve.isOn ? .high : .standard }"),
      "the picture's layer asks for the room in both of iOS's ways")

// MARK: What a stream's frames hold (-SillHDRLog, HDRPicture.light)

/// A 10-bit frame of `width` × 200: each area its rows, its light in nits (or, `code`, its three codes), over black.
func frame(_ curve: HDRChoice, _ areas: [(rows: Range<Int>, columns: Range<Int>, codes: (Int, Int, Int))], width: Int = 400) -> CVPixelBuffer {
    var made: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, 200, HDRPicture.decodedFormat, nil, &made)
    let b = made!
    CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
    for y in 0 ..< 200 { for x in 0 ..< width {
        let c = areas.last { $0.rows.contains(y) && $0.columns.contains(x) }?.codes ?? (64, 512, 512)
        (CVPixelBufferGetBaseAddressOfPlane(b, 0)! + y * CVPixelBufferGetBytesPerRowOfPlane(b, 0)).storeBytes(of: UInt16(c.0) << 6, toByteOffset: 2 * x, as: UInt16.self)
        if y % 2 == 0, x % 2 == 0 {
            let row = CVPixelBufferGetBaseAddressOfPlane(b, 1)! + y / 2 * CVPixelBufferGetBytesPerRowOfPlane(b, 1)
            row.storeBytes(of: UInt16(c.1) << 6, toByteOffset: 2 * x, as: UInt16.self); row.storeBytes(of: UInt16(c.2) << 6, toByteOffset: 2 * x + 2, as: UInt16.self)
        }
    } }
    return b
}
func grey(_ times: Double, _ c: HDRChoice) -> (Int, Int, Int) { (Int((64 + 876 * P.code(timesWhite: times, in: c)).rounded()), 512, 512) }
func light(_ curve: HDRChoice, _ areas: [(rows: Range<Int>, columns: Range<Int>, codes: (Int, Int, Int))], width: Int = 400) -> HDRPicture.Light { HDRPicture.light(frame(curve, areas, width: width), curve: curve) ?? .init(brightest: -1, white: -1) }
for c in [HDRChoice.pq, .hlg] {
    let page = light(c, [(0 ..< 200, 0 ..< 400, grey(1, c)), (40 ..< 80, 40 ..< 200, grey(4, c))])
    check(near(page.brightest, 4, 0.05) && near(page.white ?? 0, 1, 0.02), "\(c.rawValue): a white page with letters at 4 times white: \(page)")
}
let test = light(.pq, [(0 ..< 80, 0 ..< 400, grey(2.03, .pq)), (90 ..< 120, 0 ..< 400, grey(1, .pq)), (130 ..< 150, 0 ..< 400, grey(40, .pq))])
check(near(test.brightest, 40, 0.5) && near(test.white ?? 0, 2.03, 0.03), "HDR's own white, 203 nits, is said as it is: \(test)")
// Something red and green with a hard edge every other pixel, no part of it over white: what read as 4.9 times white in HLG.
func stripes(_ c: HDRChoice) -> [(rows: Range<Int>, columns: Range<Int>, codes: (Int, Int, Int))] {
    [(0 ..< 100, 0 ..< 400, grey(1, c))] + (0 ..< 90).map { (100 ..< 200, $0 * 4 + 21 ..< $0 * 4 + 23, (328, 413, 719)) } + (0 ..< 90).map { (100 ..< 200, $0 * 4 + 23 ..< $0 * 4 + 25, (631, 314, 422)) }
}
for c in [HDRChoice.pq, .hlg] { let l = light(c, stripes(c)); check(near(l.brightest, 1, 0.02) && near(l.white ?? 0, 1, 0.02), "\(c.rawValue): colourful edges make no light over white: \(l)") }
let dark = light(.pq, [(0 ..< 200, 0 ..< 200, grey(0.3, .pq))]), purple = light(.pq, [(0 ..< 200, 0 ..< 400, (333, 480, 545))]), green = light(.hlg, [(0 ..< 200, 0 ..< 400, (631, 314, 422))])
check(near(dark.brightest, 0.3, 0.01) && dark.white == nil && purple.white == nil && purple.brightest < 0.3 && green.white == nil && green.brightest > 0.5, "a dark picture and colourful ones have no white: \(dark), \(purple), \(green)")
check(near(light(.pq, [(0 ..< 200, 0 ..< 400, grey(1, .pq)), (0 ..< 4, 0 ..< 4, grey(40, .pq))]).brightest, 1, 0.02), "a speck is not the picture's brightest")
check(HDRPicture.words(.init(brightest: 10.04, white: 2.04)) == "brightest 1004 nits (10.0× the Mac's white), largest white area 204 nits (2.0×)"
      && HDRPicture.words(.init(brightest: 0.21, white: nil)) == "brightest 21 nits (0.2× the Mac's white), largest white area none", "its line")
check(HDRPicture.light(frame(.pq, []), curve: .off) == nil, "today's picture is not measured")

// MARK: Side by side (-SillHDRCompare)

let compare = source("iOSClient/HDRCompare.swift")
check(compare.hasPrefix("#if DEBUG\n") && compare.contains("static let streamSays = \(P.peakNits(room: P.sillsSaid))\n"), "the device's own half says what the Mac's stream says, and is in no build people get")
check(view.contains("if HDRCompare.inSession {") && source("iOSClient/ContentView.swift").contains("} else if let right = HDRCompare.alone {"), "in a session, and with no Mac")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
