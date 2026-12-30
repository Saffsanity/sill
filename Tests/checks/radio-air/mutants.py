"""Mutants of RadioAir.swift: each must compile and make radio-air/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/RadioAir.swift"
M = [
    ("C1 channel 6 not AWDL's", F, "[.init(number: 6, band: .two), .init(number: 44", "[.init(number: 44"),
    ("C2 channel 44 not AWDL's", F, ".init(number: 44, band: .five), ", ""),
    ("C3 channel 149 not AWDL's", F, ", .init(number: 149, band: .five)]", "]"),
    ("C4 one of AWDL's own said to be left", F, "contains(where: hears) ? nil : true", "contains(where: hears) ? true : true"),
    ("C5 the band not looked at", F, "guard band == other.band else { return false }", "guard band != .two || other.band == .two else { return false }"),
    ("C6 a width not known counts as the narrowest", F, "(width ?? 160)", "(width ?? 20)"),
    ("C7 the same at 2.4 GHz", F, "(width ?? 40)", "(width ?? 20)"),
    ("C8 wide 2.4 GHz channels hear nothing", F, "(width ?? 40) > 20 &&", "(width ?? 40) > 80 &&"),
    ("C9 their reach a number longer", F, "abs(number - other.number) <= 4", "abs(number - other.number) <= 5"),
    ("C10 a number shorter", F, "abs(number - other.number) <= 4", "abs(number - other.number) <= 3"),
    ("C11 the groups counted from 0", F, "return (number - from) / group == (other.number - from) / group", "return number / group == other.number / group"),
    ("C12 a stretch's end not seen", F, "[36, 100, 149].last(where: { $0 <= number })", "[36].last(where: { $0 <= number })"),
    ("L1 left with AWDL not known", F, "peersOn == true && channel", "peersOn != false && channel"),
    ("L2 left with AWDL off", F, "peersOn == true && channel?.leftForPeers == true", "channel?.leftForPeers == true"),
    ("L3 left where the channel may be AWDL's", F, "channel?.leftForPeers == true }", "channel?.leftForPeers != false }"),
    ("L4 the words say it with AWDL off", F, "(leaves ? \", which", "(channel.leftForPeers == true ? \", which"),
    ("L5 off counted as on", F, "peersOn ? 1 : 0", "1"),
    ("P1 what comes right after it went off counted", F, "static let settles = 5.0", "static let settles = 0.0"),
    ("P2 off not heard", F, "{ on = false; sent = nil; wentOff = now }", "{ sent = nil; wentOff = now }"),
    ("P3 the count from before kept", F, "{ on = false; sent = nil; wentOff = now }", "{ on = false; wentOff = now }"),
    ("P4 on by nothing sent", F, "else if count > before { on = true }", "else if count >= before { on = true }"),
    ("P5 another interface's count", F, "if count < before { on = nil; sent = count } else if", "if"),
    ("P6 an interface that went", F, "guard let count else { on = nil; sent = nil; return }", "guard let count else { return }"),
    ("P7 never settled", F, "{ sent = count }\n            return", "{}\n            return"),
]
sys.exit(0 if module.mutate("radio-air", M, sys.argv[1]) else 1)
