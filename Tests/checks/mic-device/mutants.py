"""Mutants of DeviceMicrophone.swift (iOSClient): each changes it in one place and must make the check (main.swift) fail.
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "mic-device")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/DeviceMicrophone.swift")
orig = open(SRC, encoding="utf-8").read()
MUTANTS = [
    ("D1 a call pauses nothing", "mutating func began() { why = .call; trying = false }", "mutating func began() { trying = false }"),
    ("D2 a call while trying again stays a try", "mutating func began() { why = .call; trying = false }", "mutating func began() { why = .call }"),
    ("D3 the end not heard", "mutating func ended() { self = Hold() }", "mutating func ended() {}"),
    ("D4 only the end frees it", "            trying = true\n            return true\n", "            return false\n"),
    ("D5 a look at nothing is a try", "            guard stands else { return false }\n", ""),
    ("D6 a call still on said as no microphone", "            if why != .call { why = .noMicrophone }\n", "            why = .noMicrophone\n"),
    ("D7 no microphone said as a call", "            if why != .call { why = .noMicrophone }\n", "            why = .call\n"),
    ("D8 a failed start ignored", "            if why != .call { why = .noMicrophone }\n", ""),
    ("D9 a start that worked forgotten", "mutating func started() { self = Hold() }", "mutating func started() { trying = false }"),
    ("D19 a failed try stays a try", "            if why != .call { why = .noMicrophone }\n            trying = false\n", "            if why != .call { why = .noMicrophone }\n"),
    ("D20 the pause gone and back at every try", "{ stands || starting ? why : nil }", "{ stands ? why : nil }"),
    ("D21 a call that may be over said for good", "{ stands || starting ? why : nil }", "{ why }"),
    ("D22 looked at again every second", "static let lookEvery: Double = 15", "static let lookEvery: Double = 1"),
    ("D23 a try still stands", "var stands: Bool { why != nil && !trying }", "var stands: Bool { why != nil }"),
    ("D10 made again for good", "            guard times.count < Self.most else { return nil }\n", ""),
    ("D11 given up at the first change", "            guard times.count < Self.most else { return nil }\n", "            guard times.isEmpty else { return nil }\n"),
    ("D12 never forgotten", "            times.removeAll { now - $0 >= Self.window }\n", ""),
    ("D13 a refused one counted", "            guard times.count < Self.most else { return nil }\n", "            guard times.count < Self.most else { times.append(now); return nil }\n"),
    ("D14 fifty in ten seconds", "static let most = 5", "static let most = 50"),
    ("D32 no time to settle", "return Self.settle * pow(2, Double(times.count - 1))", "return 0"),
    ("D33 the same short wait each time", "return Self.settle * pow(2, Double(times.count - 1))", "return Self.settle"),
    ("D34 silent for good", "            guard silent < Self.mostSilent else { return nil }\n", ""),
    ("D35 silent starts not counted", "            silent += 1\n", ""),
    ("D36 sound does not begin the count anew", "mutating func heard() { silent = 0 }", "mutating func heard() {}"),
    ("D37 every start the first", "            number += 1\n", ""),
    ("D38 a rate no hardware has", "r.isFinite ? Int(min(max(r, 0), 1_000_000).rounded()) : 0", "Int(min(max(r, 0), 1_000_000).rounded())"),
    ("D39 given up said as another try", 'again ? "trying again" : "given up"', '"trying again"'),
    ("D40 no input said as nothing", 'input ?? "no input"', 'input ?? ""'),
    ("D24 started over for good", "            guard made.count < Self.limit else { return false }\n", ""),
    ("D25 starts never forgotten", "            made.removeAll { now - $0 >= Self.span }\n", ""),
    ("D26 starts not counted", "            made.append(now)\n", ""),
    ("D27 a held start counted", "            guard made.count < Self.limit else { return false }\n", "            guard made.count < Self.limit else { made.append(now); return false }\n"),
    ("D28 a second's rest", "static let rest: Double = 60", "static let rest: Double = 1"),
    ("D29 fifty starts in ten seconds", "static let limit = 5", "static let limit = 50"),
    ("D30 a rest said as no microphone", "mutating func startedTooOften() { why = .restless; trying = false }", "mutating func startedTooOften() { why = .noMicrophone; trying = false }"),
    ("D31 a rest while it is tried", "var rests: Bool { stands && why == .restless }", "var rests: Bool { why == .restless }"),
    ("D15 the phone locks in the call", "{ recording ? now : stoppedAt }", "{ stoppedAt }"),
    ("D16 awake for good after it", "{ recording ? now : stoppedAt }", "{ now }"),
    ("D17 the sentence always", "heard ? words + sentenceGap + awake(device: device) : words", "words + sentenceGap + awake(device: device)"),
    ("D18 the sentence never", "heard ? words + sentenceGap + awake(device: device) : words", "words"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "DeviceMicrophone.swift")
    open(src, "w", encoding="utf-8").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
