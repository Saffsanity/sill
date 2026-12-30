"""Mutants of Stats.swift's line and ProcessorUse.swift: each must compile and make stats-line/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
S, P = "Sources/SillHost/Stats.swift", "Sources/StreamProtocol/ProcessorUse.swift"
M = [
    ("L1 the bytes under both names", S, "            words[\"net.bytes\"] = nil\n", ""),
    ("L2 bytes for thousands of them", S, "Double(bytes) / 1000", "Double(bytes) / 1"),
    ("L3 no longest time", S, "t.longest * 1000)", "t.sum * 1000)"),
    ("L4 a sum for an average", S, "t.sum / Double(t.count) * 1000", "t.sum * 1000"),
    ("L5 a time of nothing", S, "where words[key] == nil && t.count > 0 {", "where words[key] == nil {"),
    ("L6 the use left out", S, "        if let cpu { words[\"cpu\"] = ProcessorUse.words(cpu) }\n", ""),
    ("L7 the load left out", S, "        if let load { words[\"load\"] = String(format: \"%.1f\", load) }\n", ""),
    ("L8 any order", S, "words.sorted { $0.key < $1.key }", "words.sorted { $0.key > $1.key }"),
    ("L9 a still second not said", S, "? \"nothing captured  \" : \"\"", "? \"\" : \"\""),
    ("L10 a connection's bytes taken for a capture", S, "counts.keys.allSatisfy { $0 == \"net.bytes\" }", "counts.isEmpty"),
    ("L11 a time alone taken for nothing", S, " && times.isEmpty ? \"nothing", " ? \"nothing"),
    ("L12 one clients", S, "clients == 1 ? \"1 client\"", "clients == 1 ? \"1 clients\""),
    ("L13 the idle line's use left out", S, "cpu.map { \" · cpu \" + ProcessorUse.words($0) } ?? \"\"", "\"\""),
    ("P1 the program's own time alone", P, "seconds(r.ru_utime) + seconds(r.ru_stime)", "seconds(r.ru_utime)"),
    ("P2 the system's alone", P, "seconds(r.ru_utime) + seconds(r.ru_stime)", "seconds(r.ru_stime)"),
    ("P3 a share, not percent", P, " / (at - last.at) * 100", " / (at - last.at)"),
    ("P4 whatever the time that passed", P, "(used - last.used) / (at - last.at)", "(used - last.used)"),
    ("P5 one not earlier read", P, "at > last.at, at - last.at", "at >= last.at - 5, at - last.at"),
    ("P6 one too old read", P, "at - last.at <= most, ", ""),
    ("P7 less used than before", P, ", used >= last.used else", " else"),
    ("P8 a Mac at rest reads 0", P, "p < 0.995 ? \"%.2f%%\" : ", ""),
    ("P9 tenths of many", P, "p < 9.95 ? \"%.1f%%\" : \"%.0f%%\"", "\"%.1f%%\""),
    ("P10 no number", P, "guard percent.isFinite, percent >= 0 else", "guard percent >= 0 else"),
    ("P11 below nothing", P, "guard percent.isFinite, percent >= 0 else", "guard percent.isFinite else"),
]
sys.exit(0 if module.mutate("stats-line", M, sys.argv[1]) else 1)
