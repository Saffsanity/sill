"""Mutants of SystemDots.swift (iOSClient): each must compile and make system-dots/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/SystemDots.swift"
M = [
    ("hidden while the microphone runs, as before", F, "        if live { return duo ? .shown : .system }\n", ""),
    ("Full Screen hides it all the same", F, "        if live { return", "        if live && !fullScreen { return"),
    ("the inner display hides it all the same", F, "        if live { return", "        if live && !poseHides { return"),
    ("left to iOS on the Duo", F, "return duo ? .shown : .system", "return .system"),
    ("asked for on every device", F, "return duo ? .shown : .system", "return .shown"),
    ("shown in Full Screen with nothing running", F, "poseHides || fullScreen ? .hidden", "poseHides ? .hidden"),
    ("shown on the inner display with nothing running", F, "poseHides || fullScreen ? .hidden", "fullScreen ? .hidden"),
    ("over the picture on the cover too", F, "-> Bool { live && innerDisplay }", "-> Bool { live }"),
    ("over the picture with nothing running", F, "-> Bool { live && innerDisplay }", "-> Bool { innerDisplay }"),
    ("no strip at the top", F, "Strip(top: max(0, top)", "Strip(top: 0"),
    ("no strip at the side", F, "trailing: max(0, trailing))", "trailing: 0)"),
    ("a strip of less than nothing", F, "leading: max(0, leading)", "leading: leading"),
    ("the leading side not counted", F, "{ leading + trailing }", "{ trailing }"),
    ("the line without Full Screen", F, 'fullScreen ? ", Full Screen" : ""', 'fullScreen ? "" : ""'),
    ("the line with the camera as the microphone", F, ': camera ? "the camera runs"', ': camera ? "the microphone runs"'),
]
sys.exit(0 if module.mutate("system-dots", M, sys.argv[1]) else 1)
