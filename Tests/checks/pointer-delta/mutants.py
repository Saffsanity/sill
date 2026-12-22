"""PointerDelta.swift's mutants (issue #481): each must compile and make pointer-delta/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/PointerDelta.swift"
M = [
    ("the difference rounded, not the positions", F, "return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))", "return (whole(to.x - from.x), whole(to.y - from.y))"),
    ("the travel turned around", F, "return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))", "return (whole(from.x) - whole(to.x), whole(from.y) - whole(to.y))"),
    ("across for down", F, "return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))", "return (whole(to.y) - whole(from.y), whole(to.x) - whole(from.x))"),
    ("cut, not rounded", F, "min(max(v.rounded(), -1e9), 1e9)", "min(max(v.rounded(.towardZero), -1e9), 1e9)"),
    ("a position that is no number let through", F, "guard from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite else { return (0, 0) }", "guard from.x.isFinite, from.y.isFinite, to.x.isFinite else { return (0, 0) }"),
    ("no bound", F, "min(max(v.rounded(), -1e9), 1e9)", "min(max(v.rounded(), -1e8), 1e8)"),
    ("always from the Mac's pointer (two moves together, or a held pointer)", F, "let start = driving ? last ?? pointer() : pointer()", "let start = pointer()"),
    ("always from the last event (the Mac's own mouse forgotten)", F, "let driving = now >= at && now - at <= Self.settle", "let driving = last != nil"),
    ("a clock that went back counts as driving", F, "let driving = now >= at && now - at <= Self.settle", "let driving = now - at <= Self.settle"),
    ("driving ends at once", F, "package static let settle = 0.25", "package static let settle = 0.005"),
    ("driving never ends in time", F, "package static let settle = 0.25", "package static let settle = 2.5"),
    ("the last place never kept", F, "        last = location\n", ""),
    ("the time never kept", F, "        at = now\n", ""),
    ("a move carries none (0.7.0's)", F, "case .mouseMoved, .leftMouseDragged, .rightMouseDragged: return true", "case .leftMouseDragged, .rightMouseDragged: return true"),
    ("a drag carries none", F, "case .mouseMoved, .leftMouseDragged, .rightMouseDragged: return true", "case .mouseMoved, .rightMouseDragged: return true"),
    ("a right drag carries none", F, "case .mouseMoved, .leftMouseDragged, .rightMouseDragged: return true", "case .mouseMoved, .leftMouseDragged: return true"),
    ("a button carries one", F, "        default: return false\n", "        default: return type == .leftMouseDown\n"),
]
sys.exit(0 if module.mutate("pointer-delta", M, sys.argv[1]) else 1)
