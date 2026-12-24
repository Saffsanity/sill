import Foundation

// VideoToolbox-free check of HEVCLevel (the real Sources/SillHost/HEVCLevel.swift, compiled beside this file): the
// level a stream declares, against what VideoToolbox's hardware encoder itself declared when told the stream's true
// rate (an M2 Pro, macOS 27.3.1, 2026-12-23), and the rewrite of a VPS and an SPS, against the sets the same encoder
// made told 60, 120 and 30,000.
//
//   Tests/checks/hevc-level/run.sh [--mutants]

var checks = 0, failures = 0
func expect(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; if failures <= 40 { print("  FAIL: \(what())") } }
}
func hex(_ s: String) -> Data { var d = Data(); var i = s.startIndex; while i < s.endIndex { let j = s.index(i, offsetBy: 2); d.append(UInt8(s[i ..< j], radix: 16)!); i = j }; return d }
func str(_ d: Data?) -> String { d.map { $0.map { String(format: "%02x", $0) }.joined() } ?? "nil" }
typealias L = HEVCLevel

// MARK: What VideoToolbox declared, told the true rate (width, height, fps, bitrate, tier byte's bit, level)

let measured: [(Int, Int, Int, Int, Bool, UInt8)] = [
    (2804, 1700, 30, 30_000_000, false, 0x99), (2804, 1700, 60, 30_000_000, false, 0x99), (2804, 1700, 61, 30_000_000, false, 0x99),
    (2804, 1700, 90, 30_000_000, false, 0x99), (2804, 1700, 100, 30_000_000, false, 0x99), (2804, 1700, 120, 30_000_000, true, 0x9C),
    (2804, 1700, 120, 300_000_000, true, 0xB7), (1402, 850, 120, 30_000_000, false, 0x99), (1402, 850, 60, 30_000_000, false, 0x99),
    (1402, 850, 30, 30_000_000, false, 0x99), (3024, 1964, 60, 30_000_000, false, 0x99), (3024, 1964, 120, 30_000_000, true, 0x9C),
    (5120, 2880, 60, 30_000_000, true, 0xB4), (2034, 1164, 120, 30_000_000, false, 0x99), (1734, 1080, 120, 30_000_000, false, 0x99),
    (6880, 2880, 60, 30_000_000, true, 0xB7),
]
for (w, h, fps, rate, high, idc) in measured {
    let d = L.declared(width: w, height: h, fps: fps, bitrate: rate)
    expect(d == L.Declared(levelIDC: idc, highTier: high), "\(w)×\(h) at \(fps), \(rate / 1_000_000) Mbit/s: \(d), not level \(idc) \(high ? "High" : "Main")")
}
// The one place it differs from VideoToolbox (Main tier, level 7.1 there), and the edges of the table.
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 300_000_000) == L.Declared(levelIDC: 183, highTier: true), "60 fps at 300 Mbit/s is not High 6.1")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 40_000_000) == L.Declared(levelIDC: 153, highTier: false), "40 Mbit/s at level 5.1 is not Main")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 40_000_001) == L.Declared(levelIDC: 153, highTier: true), "over 40 Mbit/s at level 5.1 is not High")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 160_000_000).levelIDC == 153, "160 Mbit/s does not fit level 5.1's High tier")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 160_000_001).levelIDC == 156, "over 160 Mbit/s is not level 5.2")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 240_000_001).levelIDC == 183, "over 240 Mbit/s is not level 6.1 (6 holds no more than 5.2)")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 480_000_001).levelIDC == 186, "over 480 Mbit/s is not level 6.2")
expect(L.declared(width: 2804, height: 1700, fps: 60, bitrate: 2_000_000_000) == L.Declared(levelIDC: 186, highTier: true), "a bitrate no level holds is not 6.2")
expect(L.declared(width: 4096, height: 2176, fps: 60, bitrate: 30_000_000).levelIDC == 153, "8,912,896 samples (level 5's largest picture) is not level 5.1")
expect(L.declared(width: 4096, height: 2178, fps: 30, bitrate: 30_000_000).levelIDC == 180, "a picture over 8,912,896 samples is not level 6")
expect(L.declared(width: 2804, height: 1700, fps: 112, bitrate: 30_000_000).levelIDC == 153, "112 fps at 2804×1700 (533,881,600 samples a second) is not level 5.1")
expect(L.declared(width: 2804, height: 1700, fps: 113, bitrate: 30_000_000) == L.Declared(levelIDC: 156, highTier: true), "113 fps at 2804×1700 is not High 5.2")
expect(L.declared(width: 8192, height: 4320, fps: 240, bitrate: 30_000_000).levelIDC == 186, "more samples a second than any level holds is not 6.2")

// MARK: The sets VideoToolbox made at 2804×1700, 30 Mbit/s

let vps60 = hex("40010c01ffff016000000300b00000030000030099170240")
let sps60 = hex("420101016000000300b00000030000030099a001602006b1cf3e205ee45914bff2e7f13fa9b810101004")
let vps120 = hex("40010c01ffff216000000300b0000003000003009c170240")
let sps120 = hex("420101216000000300b0000003000003009ca001602006b1cf3e205ee45914bff2e7f13fa9b810101004")
let vpsHigh = hex("40010c01ffff216000000300b000000300000300ff170240")       // told 30,000, at 60 and at 120 alike
let spsHigh = hex("420101216000000300b000000300000300ffa001602006b1cf3e205ee45914bff2e7f13fa9b810101004")
let pps = hex("4401c072f05324")
let at60 = L.declared(width: 2804, height: 1700, fps: 60, bitrate: 30_000_000), at120 = L.declared(width: 2804, height: 1700, fps: 120, bitrate: 30_000_000)
expect(L.rewrite(vpsHigh, to: at60) == vps60, "the VPS for 60: \(str(L.rewrite(vpsHigh, to: at60)))")
expect(L.rewrite(spsHigh, to: at60) == sps60, "the SPS for 60: \(str(L.rewrite(spsHigh, to: at60)))")
expect(L.rewrite(vpsHigh, to: at120) == vps120, "the VPS for 120: \(str(L.rewrite(vpsHigh, to: at120)))")
expect(L.rewrite(spsHigh, to: at120) == sps120, "the SPS for 120: \(str(L.rewrite(spsHigh, to: at120)))")
expect(L.rewrite(pps, to: at60) == pps, "a PPS changed")
expect(L.rewrite(vps60, to: at60) == vps60 && L.rewrite(sps120, to: at120) == sps120, "a set that already says it changed")
expect(L.rewrite(vps60, to: at120) == vps120 && L.rewrite(sps60, to: at120) == sps120, "Main to High")
expect(L.rewrite(hex("2601af09"), to: at60) == hex("2601af09"), "a slice changed")
// Too short to hold the level: nothing is made up.
for n in 0 ..< 21 { expect(L.rewrite(vpsHigh.prefix(n), to: at60) == nil, "a VPS cut to \(n) bytes: not nil") }
expect(L.rewrite(vpsHigh.prefix(21), to: at60) == vps60.prefix(21), "a VPS cut right after its level")
for n in 0 ..< 18 { expect(L.rewrite(spsHigh.prefix(n), to: at60) == nil, "an SPS cut to \(n) bytes: not nil") }
expect(L.rewrite(spsHigh.prefix(18), to: at60) == sps60.prefix(18), "an SPS cut right after its level")
// Without emulation prevention bytes (flags with no two zeros in a row) the two bytes sit 11 apart.
let plain = hex("4201012101020304050607080910ffaa"), plainOut = hex("420101010102030405060708091099aa")
expect(L.rewrite(plain, to: at60) == plainOut, "an SPS with no emulation prevention bytes: \(str(L.rewrite(plain, to: at60)))")
// A 3 after two zeros is skipped only there: 00 03 and 00 00 04 are payload.
let tricky = hex("420101210003010000040000030001ffaa"), trickyOut = hex("42010101000301000004000003000199aa")
expect(L.rewrite(tricky, to: at60) == trickyOut, "a 3 after one zero counted as payload: \(str(L.rewrite(tricky, to: at60)))")
// The byte after an emulation prevention byte is payload even if it is a 3, and a zero, another byte and a zero are no run.
expect(L.rewrite(hex("4201012100000303010203040506" + "07ffaa"), to: at60) == hex("4201010100000303010203040506" + "0799aa"), "a 3 right after an emulation prevention byte")
expect(L.rewrite(hex("42010121000100030203040506" + "07ffaa"), to: at60) == hex("42010101000100030203040506" + "0799aa"), "a 3 after a zero, a one and a zero")
// Every other byte of every set is left alone, for every level and tier.
for idc in [UInt8(153), 156, 180, 183, 186] { for high in [false, true] {
    for (set, tier, level) in [(vpsHigh, 6, 20), (spsHigh, 3, 17)] {
        guard let out = L.rewrite(set, to: L.Declared(levelIDC: idc, highTier: high)) else { expect(false, "nil"); continue }
        expect(out.count == set.count && out[level] == idc && (out[tier] & 0x20 != 0) == high && out[tier] & ~0x20 == set[tier] & ~0x20, "level \(idc), high \(high): \(str(out))")
        expect((0 ..< set.count).allSatisfy { $0 == tier || $0 == level || out[$0] == set[$0] }, "another byte changed: \(str(out))")
    }
} }
expect(L.rewrite(vpsHigh, to: L.Declared(levelIDC: 3, highTier: true)) == nil, "a level byte that would need escaping was written")
expect(L.rewrite(hex("420101200102030405060708091099aa"), to: at60) == nil, "a set with profile 0 (its first byte could become a zero) was rewritten")
expect(L.expected(fps: 120, software: false, stored: nil) == L.expectedFrameRate, "a hardware session is not told the high rate")
expect(L.expected(fps: 120, software: true, stored: nil) == 120, "the software encoder is not told the stream's rate")
expect(L.expected(fps: 60, software: false, stored: "stream") == 60, "the key's \"stream\" does not give the stream's rate")
expect(L.expected(fps: 60, software: false, stored: "other") == L.expectedFrameRate, "another value of the key changes it")
expect(L.expectedFrameRate >= 10_000 && L.expectedFrameRate <= 65_536, "the expected frame rate is outside what was measured to hold (10,000 to 65,536)")

print(failures == 0 ? "PASS: \(checks) checks" : "FAIL: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
