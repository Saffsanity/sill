"""Mutants of HDR's rules and words (the HDR trial): each changes one checked file in one place, is compiled with the check
as one module (../module.py) and must make the check fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

P = "Sources/SillHost/HDRPolicy.swift"
W = "Sources/StreamProtocol/HDR.swift"
M = [
    ("C1 macOS 14 too", P, "major >= 15", "major >= 14"),
    ("C2 an Intel Mac too", P, "major >= 15 && appleSilicon && displayTakesIt", "major >= 15 && displayTakesIt"),
    ("C3 without the private method", P, "appleSilicon && displayTakesIt", "appleSilicon"),
    ("C4 a screen of twice white counts", W, "leastHeadroom = 3.0", "leastHeadroom = 2.0"),
    ("T1 no hello never late", P, "return connectedFor < helloWait ? .waiting : .no", "return .waiting"),
    ("T2 no hello taken for yes", P, "return connectedFor < helloWait ? .waiting : .no", "return connectedFor < helloWait ? .waiting : .yes"),
    ("R1 beside a device that can't", P, "devices.allSatisfy { $0 == .yes }", "devices.contains(.yes)"),
    ("R2 beside one not heard yet", P, "devices.allSatisfy { $0 == .yes }", "!devices.contains(.no)"),
    ("R3 with no device", P, "!devices.isEmpty && devices.allSatisfy", "devices.allSatisfy"),
    ("R4 on the software encoder", P, "s.wanted && !s.software && s.onSills", "s.wanted && s.onSills"),
    ("R5 on the Mac's own screens", P, "!s.software && s.onSills && s.displayHDR == true", "!s.software && s.displayHDR == true"),
    ("R6 from an ordinary display", P, "s.onSills && s.displayHDR == true && s.everyDevice", "s.onSills && s.everyDevice"),
    ("R7 after it failed", P, "choice.isOn && macCan && !refused", "choice.isOn && macCan"),
    ("D1 made anew for each device that can't", P, "s.wanted && (s.displayHDR == true || s.everyDevice)", "s.wanted && s.everyDevice"),
    ("D2 made HDR for a device that can't", P, "s.wanted && (s.displayHDR == true || s.everyDevice)", "s.wanted"),
    ("D3 never made anew", P, "s.displayHDR.map { $0 != displayHDR(s) } ?? false", "false"),
    ("W1 PQ's white at 203 nits", P, "t * 100 / 10_000", "t * 203 / 10_000"),
    ("W2 HLG's white elsewhere", P, "exp((0.75 - c) / a)", "exp((0.63 - c) / a)"),
    ("E1 8 bits", P, "kVTProfileLevel_HEVC_Main10_AutoLevel", "kVTProfileLevel_HEVC_Main_AutoLevel"),
    ("E2 HLG with data for each frame", P, "kVTHDRMetadataInsertionMode_None", "kVTHDRMetadataInsertionMode_Auto"),
    ("E3 the curves swapped", P, "c == .hlg ? kCVImageBufferTransferFunction_ITU_R_2100_HLG : kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ",
     "c == .pq ? kCVImageBufferTransferFunction_ITU_R_2100_HLG : kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ"),
    ("E4 the capture in the other curve", P, "c == .hlg ? CGColorSpace.itur_2100_HLG", "c == .pq ? CGColorSpace.itur_2100_HLG"),
    ("E5 the matrix a string of its own", P, "static let matrix: CFString = kCVImageBufferYCbCrMatrix_ITU_R_2020", "static var matrix: CFString { String(decoding: Array(\"ITU_R_2020 \".utf8).dropLast(), as: UTF8.self) as CFString }"),
    ("E6 the capture without its range", P, "SCStreamConfiguration(preset: .captureHDRStreamCanonicalDisplay)", "SCStreamConfiguration()"),
    ("K1 said after one slow second", P, "static let behindFor = 10", "static let behindFor = 1"),
    ("K2 a new session's first seconds counted", P, "static let settles = 2", "static let settles = 0"),
    ("K3 a still picture taken for a slow encoder", P, "                guard skipped * 20 >= rate else { return }           // still, or the capture gave no more\n", ""),
    ("K4 under 120 whole", P, "encoded * 10 < rate * 9", "encoded < rate"),
    ("K5 slow seconds counted across fast ones", P, "                if keepsUpAt == nil { slow = [] }\n", ""),
    ("K6 said for good", P, "                if fine >= Self.behindFor { keepsUpAt = nil; slow = [] }\n", ""),
    ("K7 taken back at the first good second", P, "if fine >= Self.behindFor {", "if fine >= 1 {"),
    ("K8 good seconds counted across slow ones", P, "                fine = 0\n                slow.append(encoded)\n", "                slow.append(encoded)\n"),
    ("L1 60 offered at 60", W, "case .sixty: return rate > 60", "case .sixty: return true"),
    ("L2 Standard offered at Standard", W, "case .standard: return captureScale >= 1.5", "case .standard: return true"),
    ("L3 the 60 lever sets 30", W, "HostSettingsChange(maxFPS: 60)", "HostSettingsChange(maxFPS: 30)"),
    ("L4 the off lever changes nothing", W, "            c.hdr = HDRChoice.off.rawValue\n", ""),
    ("L5 the off lever on a session the Mac refuses it from", W, "case .off: return paired", "case .off: return true"),
    ("N1 a closed notice comes back", W, "    public mutating func close() { closed = true }\n", "    public mutating func close() {}\n"),
    ("N2 one that was over comes back", W, "        if self.state?.keepsUpAt != nil, state?.keepsUpAt == nil { closed = true }\n", ""),
    ("V1 an unknown word is PQ", W, "?? .off }\n}\n\npublic enum HDRWire", "?? .pq }\n}\n\npublic enum HDRWire"),
    ("V2 the levers' words swapped", W, 'case .sixty: return "\\(running(c)) at 60 fps"', 'case .sixty: return "\\(name(.off)) at 60 fps"'),
    ("V3 SDR still named Off", W, 'case .off: return "SDR"\n', 'case .off: return "Off"\n'),
    ("V4 the notice names HDR, not what was chosen", W, "{ c.isOn ? name(c) : \"HDR\" }", '{ "HDR" }'),
    ("V5 --hdr=sdr not taken", W, 'word == "sdr" ? .off : ', ""),
    ("B1 HLG too dark for its name", W, "[0xFFD35A, 0xFF9A62, 0xFF86B4]", "[0xFFD35A, 0xE0521A, 0xFF86B4]"),
    ("B2 PQ in HLG's colours", W, "[0x63E6C4, 0x66BDFF, 0xB9A2FF]", "[0xFFD35A, 0xFF9A62, 0xFF86B4]"),
    ("B3 SDR in colour", W, "case .off: return []", "case .off: return [0xFFD35A]"),
    ("B4 PQ one flat colour", W, "[0x63E6C4, 0x66BDFF, 0xB9A2FF]", "[0x66BDFF, 0x66BDFF, 0x66BDFF]"),
    ("H1 the hook in Sill.app", P, "guard testHost else {", "guard true else {"),
]
sys.exit(0 if module.mutate("hdr", M, sys.argv[1]) else 1)
