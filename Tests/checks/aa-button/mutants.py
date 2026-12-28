"""Mutants of iOSClient/AaButton.swift (Hide Aa When It Can’t Be Used): each changes one place, is compiled with the check
as one module (../module.py) and must make it fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

A = "iOSClient/AaButton.swift"
M = [
    ("off by default", A, "static let defaultOn = true", "static let defaultOn = false"),
    ("another key", A, 'static let key = "Sill.hideAaUnusable"', 'static let key = "Sill.hideAa"'),
    ("no wait", A, "static let hold: TimeInterval = 1", "static let hold: TimeInterval = 0"),
    ("the switch off hides it", A, "guard hides, !rulerOpen else { return true }", "guard !rulerOpen else { return true }"),
    ("an open ruler goes with it", A, "guard hides, !rulerOpen else { return true }", "guard hides else { return true }"),
    ("hidden while it works", A, "        case .usable: return true\n        case .nothing: return held", "        case .usable: return held\n        case .nothing: return held"),
    ("nothing streams: never held", A, "case .nothing: return held", "case .nothing: return false"),
    ("nothing streams: always there", A, "case .nothing: return held", "case .nothing: return true"),
    ("held over the Desktop", A, "        case .nothing: return held\n        case .unusable: return false", "        case .nothing: return held\n        case .unusable: return held"),
    ("held by nothing", A, "case .nothing: return was", "case .nothing: return true"),
    ("let go as nothing streams", A, "case .nothing: return was", "case .nothing: return false"),
    ("held after the Desktop", A, "        case .nothing: return was\n        case .unusable: return false", "        case .nothing: return was\n        case .unusable: return was"),
    ("never held", A, "        case .usable: return true\n        case .nothing: return was", "        case .usable: return was\n        case .nothing: return was"),
    ("the Desktop as nothing", A, "streaming == .none ? .nothing : .unusable", "streaming == .none ? .unusable : .nothing"),
    ("selectable ignored", A, "self = selectable ? .usable : streaming", "self = streaming != .none ? .usable : streaming"),
    ("a straight apostrophe", A, 'title = String(localized: "Hide Aa When It Can’t Be Used")', 'title = "Hide Aa When It Can\'t Be Used"'),
    ("the line loses its way back", A, " and comes back with your next window.", "."),
    ("the line without what off does", A, " With it off, it just dims.", ""),
]
sys.exit(0 if module.mutate("aa-button", M, sys.argv[1]) else 1)
