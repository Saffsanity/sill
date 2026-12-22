"""Mutants of LiveSigns.swift (iOSClient): each must compile and make live-signs/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/LiveSigns.swift"
M = [
    ("the camera's sign over Settings", F, "        if camera, !settingsOpen { out.append(.camera) }", "        if camera { out.append(.camera) }"),
    ("the microphone's sign left out", F, "        if microphone, !settingsOpen { out.append(.microphone) }\n", ""),
    ("the microphone's sign only by itself", F, "        if microphone, !settingsOpen { out.append(.microphone) }", "        if microphone, !settingsOpen, !camera { out.append(.microphone) }"),
    ("the chip nearest the corner at the bottom", F, "        return corner == .topTrailing ? out : out.reversed()", "        return out"),
    ("the chip nearest the corner at the top", F, "        return corner == .topTrailing ? out : out.reversed()", "        return out.reversed()"),
    ("the camera's words in Full Screen", F, "        case .camera: return fullScreen || panel != .none", "        case .camera: return panel != .none"),
    ("the camera's words over the list", F, "        case .camera: return fullScreen || panel != .none", "        case .camera: return fullScreen"),
    ("the microphone's word over the list", F, "        case .microphone: return panel != .none", "        case .microphone: return false"),
    ("the microphone's word gone in Full Screen", F, "        case .microphone: return panel != .none", "        case .microphone: return panel != .none || fullScreen"),
    ("over the recording's light", F, "&& width < sideBySide ? recordingLight + gap : inset", "&& width < sideBySide ? inset : inset"),
    ("past the light everywhere", F, "        recording && wide && (landscape || linkLineShown) && width < sideBySide ?", "        recording && wide && width < sideBySide ?"),
    ("past the light on a wide picture", F, "(landscape || linkLineShown) && width < sideBySide ?", "(landscape || linkLineShown) ?"),
    ("a small sign moves for the light", F, "        recording && wide && (landscape", "        recording && (landscape"),
    ("moved with nothing recording", F, "        recording && wide && (landscape", "        wide && (landscape"),
    ("the light taken for smaller", F, "static let recordingLight: CGFloat = 36", "static let recordingLight: CGFloat = 20"),
    ("a chip is not wide", F, "$0 == .chip || $0 == .camera", "$0 == .camera"),
    ("on the tour's Next", F, "panel == .overlay ? .topTrailing : ClipboardPolicy", "panel == .overlay ? .bottomTrailing : ClipboardPolicy"),
    ("at the top over the Apps list", F, "panel == .overlay ? .topTrailing : ClipboardPolicy", "panel != .none ? .topTrailing : ClipboardPolicy"),
    ("a column over the tour", F, "panel == .overlay ? stack.reversed() : nil", "nil"),
    ("the microphone in the corner itself", F, "panel == .overlay ? stack.reversed() : nil", "panel == .overlay ? stack : nil"),
    ("a row over the Apps list", F, "panel == .overlay ? stack.reversed() : nil", "panel != .none ? stack.reversed() : nil"),
    ("two in the column touch", F, "static let gap: CGFloat = 8", "static let gap: CGFloat = -8"),
]
sys.exit(0 if module.mutate("live-signs", M, sys.argv[1]) else 1)
