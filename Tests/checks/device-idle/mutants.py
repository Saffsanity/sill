"""Mutants of DeviceIdlePolicy.swift (iOSClient, PR #230): each changes it in one place and must make the
check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "device-idle")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/DeviceIdlePolicy.swift")
orig = open(SRC).read()
GUARD = "guard w.foregroundActive, w.streaming, let used = w.lastUsedAt else { return nil }"
MUTANTS = [
    ("M1 a window in the background holds", GUARD, "guard w.streaming, let used = w.lastUsedAt else { return nil }"),
    ("M2 a window that does not stream holds", GUARD, "guard w.foregroundActive, let used = w.lastUsedAt else { return nil }"),
    ("M3 no limit: held for as long as it streams", "return used + limit", "return .infinity"),
    ("M4 the limit 5 minutes", "static let idleLimit: Double = 600", "static let idleLimit: Double = 300"),
    ("M5 held at exactly the limit", "guard let end = ends.max(), end > now else { return nil }", "guard let end = ends.max(), end >= now else { return nil }"),
    ("M6 the earliest end, not the latest", "guard let end = ends.max(), end > now else { return nil }", "guard let end = ends.min(), end > now else { return nil }"),
    ("M7 an end in the past still held", "guard let end = ends.max(), end > now else { return nil }", "guard let end = ends.max() else { return nil }"),
    ("M8 the limit given for one run ignored", "return used + limit", "return used + idleLimit"),
    ("M9 a window never used holds from now", GUARD, "guard w.foregroundActive, w.streaming else { return nil }; let used = w.lastUsedAt ?? .infinity"),
    # What counts as the person's use (the verification's N1, 2026-10-29).
    ("M10 the automatic reconnect's start counts as use", "reconnected ? previous : now", "now"),
    ("M11 the automatic reconnect forgets the person's session start", "reconnected ? previous : now", "reconnected ? nil : now"),
    ("M12 a session the person started keeps the last one's start", "reconnected ? previous : now", "reconnected ? previous : (previous ?? now)"),
    ("M13 input the person sent never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]"),
    ("M14 a stream screen's control never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]"),
    ("M15 a session's start never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.control, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]"),
    ("M16 coming to the front never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.control, uses.session, uses.recording, uses.transfer, uses.camera, uses.microphone]"),
    ("M17 the earliest use, not the latest", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone].compactMap { $0 }.max()",
        "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone].compactMap { $0 }.min()"),
    # The recording (#284, decision 9).
    ("M18 a recording never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.control, uses.session, uses.front, uses.transfer, uses.camera, uses.microphone]"),
    # Files and photos (docs/files-plan.md §8.5): a transfer's progress keeps the device awake.
    ("M19 a transfer's progress never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.camera, uses.microphone]"),
    # Share Camera (docs/camera-plan.md §6.1 point 10): the camera's last second keeps the device awake.
    ("M20 the camera's use never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.microphone]"),
    # Share Microphone (docs/microphone-plan.md §3.3 rule 9): the microphone keeps the device awake.
    ("M21 the microphone never counts", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera, uses.microphone]", "[uses.input, uses.control, uses.session, uses.front, uses.recording, uses.transfer, uses.camera]"),
    ("M22 a call with nothing streaming is no use", "connected && (streams || camera || microphone)", "connected && streams"),
    ("M23 the camera alone is no use", "connected && (streams || camera || microphone)", "connected && (streams || microphone)"),
    ("M24 in use without a session", "connected && (streams || camera || microphone)", "(streams || camera || microphone)"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "DeviceIdlePolicy.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:160] if failed else ''})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
