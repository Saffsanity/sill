"""Mutants of LastRun.swift (Sources/SillHost): each must compile and make last-run/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/LastRun.swift"
M = [
    ("M1 a mark with a word too many read", F, "guard parts.count == 3, let pid", "guard parts.count >= 3, let pid"),
    ("M2 a process of number 0 read", F, "let pid = Int32(parts[0]), pid > 0, let started", "let pid = Int32(parts[0]), let started"),
    ("M3 a start that is no number read", F, "let started = Double(parts[1]), started.isFinite else", "let started = Double(parts[1]) else"),
    ("E1 a restart of the Mac taken for a stop", F, "        if mark.boot != boot { return .macRestarted }\n", ""),
    ("E2 a stop taken for a restart", F, "if mark.boot != boot { return .macRestarted }", "if mark.boot == boot { return .macRestarted }"),
    ("E3 a Sill that still runs taken for stopped", F, "return runs(mark.pid) ? .stillRuns : .stopped", "return .stopped"),
    ("E4 one that stopped taken for running", F, "return runs(mark.pid) ? .stillRuns : .stopped", "return .stillRuns"),
    ("C1 another process's report", F, "body[\"pid\"] as? Int == Int(pid) else { return nil }", "body[\"pid\"] != nil else { return nil }"),
    ("C2 another program's report", F, "        if let id = head[\"bundleID\"] as? String, let bundleID, id != bundleID { return nil }\n", ""),
    ("C3 the signal said twice", F, ", termination?[\"namespace\"] as? String != \"SIGNAL\" {", " {"),
    ("C4 macOS's own reason left out", F, ", termination?[\"namespace\"] as? String != \"SIGNAL\" {", ", false {"),
    ("C5 what the program said left out", F, " { words += \", “\\(SafeText.label(said, limit: 200))”\" }", " { _ = said }"),
    ("C6 what it said not cut", F, "SafeText.label(said, limit: 200)", "SafeText.label(said, limit: 2000)"),
    ("C7 the abort's calls, not the exception's", F, "body[\"lastExceptionBacktrace\"] as? [[String: Any]] ?? threads[faulting]", "threads[faulting]"),
    ("C8 every call", F, "frames.prefix(count).map", "frames.map"),
    ("C9 the first thread always", F, "faulting = body[\"faultingThread\"] as? Int ?? 0", "faulting = 0"),
    ("C10 every thread the main one", F, "words += faulting == 0 ? \" on the main thread\"", "words += true ? \" on the main thread\""),
    ("C11 the queue left out", F, " on thread \\(faulting)\\(queue)", " on thread \\(faulting)"),
    ("C12 a call with no name left out", F, "f[\"symbol\"] as? String ?? \"+\\(f[\"imageOffset\"] as? Int ?? 0)\"", "f[\"symbol\"] as? String ?? \"\""),
    ("C14 a long name whole", F, "name.count > nameCap ? String(name.prefix(nameCap)) + \"…\" : name", "name"),
    ("C13 the time with its fraction", F, ".prefix(19)), words: words)", ".prefix(29)), words: words)"),
    ("L1 this run's lines too", F, "line.count > 24, line < Substring(stamp), line.first", "line.count > 24, line.first"),
    ("L2 the once-a-second lines too", F, "[\"[1s]\", \"[30s]\", \"client \"]", "[\"[30s]\", \"client \"]"),
    ("L3 the once-every-half-minute lines too", F, "[\"[1s]\", \"[30s]\", \"client \"]", "[\"[1s]\", \"client \"]"),
    ("L4 a device's lines too", F, "[\"[1s]\", \"[30s]\", \"client \"]", "[\"[1s]\", \"[30s]\"]"),
    ("W1 a line for a run that quit", F, "        case .quit, .stillRuns: return nil\n", "        case .stillRuns: return nil\n        case .quit: return last\n"),
    ("W2 the last line left out", F, "let last = lastLine.map { \" Its last line: \\($0)\" } ?? \"\"", "let last = \"\""),
    ("W3 the report's name left out", F, "macOS's report: \\(file ?? \"?\").", "macOS's report."),
]
sys.exit(0 if module.mutate("last-run", M, sys.argv[1]) else 1)
