#!/usr/bin/env python3
# Each mutant changes Sources/SillHost/HEVCLevel.swift in one place (in a copy under
# .build/checks/hevc-level/, never the file itself); the level check (main.swift here)
# must fail on every one. Encoder-free: a mutant binary that links VideoToolbox is refused, not run.
# usage: Tests/checks/hevc-level/mutants.py [path to HEVCLevel.swift]
#        (or Tests/checks/hevc-level/run.sh --mutants)
import subprocess, sys, os
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(os.path.join(here, '..', '..', '..'))
src_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, 'Sources', 'SillHost', 'HEVCLevel.swift')
out = os.path.join(root, '.build', 'checks', 'hevc-level')
src = open(src_path).read()
mutants = [
    ("the lowest level 5.2", "        (153, 8_912_896, 534_773_760, 40_000_000, 160_000_000),          // 5.1\n", ""),
    ("level 5.1 holds as many samples a second as 5.2", "(153, 8_912_896, 534_773_760,", "(153, 8_912_896, 1_069_547_520,"),
    ("level 5.2 holds level 6's pictures", "(156, 8_912_896,", "(156, 35_651_584,"),
    ("level 5.1's High tier holds 240 Mbit/s", "534_773_760, 40_000_000, 160_000_000)", "534_773_760, 40_000_000, 240_000_000)"),
    ("level 5.1's Main tier holds 60 Mbit/s", "534_773_760, 40_000_000, 160_000_000)", "534_773_760, 60_000_000, 160_000_000)"),
    ("level 6 holds 480 Mbit/s", "(180, 35_651_584, 1_069_547_520, 60_000_000, 240_000_000)", "(180, 35_651_584, 1_069_547_520, 60_000_000, 480_000_000)"),
    ("level 6.1 holds 800 Mbit/s", "(183, 35_651_584, 2_139_095_040, 120_000_000, 480_000_000)", "(183, 35_651_584, 2_139_095_040, 120_000_000, 800_000_000)"),
    ("the picture's size not looked at", "levels.first { picture <= $0.picture && second <= $0.second", "levels.first { second <= $0.second"),
    ("the samples a second not looked at", "levels.first { picture <= $0.picture && second <= $0.second && bitrate", "levels.first { picture <= $0.picture && bitrate"),
    ("the bitrate not looked at", "second <= $0.second && bitrate <= $0.high }", "second <= $0.second }"),
    ("the bitrate against the Main tier", "second <= $0.second && bitrate <= $0.high }", "second <= $0.second && bitrate <= $0.main }"),
    ("a picture exactly a level's largest not held", "levels.first { picture <= $0.picture", "levels.first { picture < $0.picture"),
    ("a bitrate exactly a level's most not held", "bitrate <= $0.high }", "bitrate < $0.high }"),
    ("no level holds it: the lowest", "?? levels[levels.count - 1]", "?? levels[0]"),
    ("the rate not counted", "second = picture * fps", "second = picture"),
    ("always the High tier", "highTier: level.idc > levels[0].idc || bitrate > levels[0].main)", "highTier: true)"),
    ("the Main tier above level 5.1", "highTier: level.idc > levels[0].idc || bitrate > levels[0].main)", "highTier: bitrate > levels[0].main)"),
    ("the Main tier at level 5.1 whatever the bitrate", "highTier: level.idc > levels[0].idc || bitrate > levels[0].main)", "highTier: level.idc > levels[0].idc)"),
    ("High at exactly 40 Mbit/s", "|| bitrate > levels[0].main)", "|| bitrate >= levels[0].main)"),
    ("a VPS's level looked for where an SPS's is", "        case 32: start = 4      // VPS\n", "        case 32: start = 1      // VPS\n"),
    ("an SPS's level looked for where a VPS's is", "        case 33: start = 1      // SPS\n", "        case 33: start = 4      // SPS\n"),
    ("an SPS left as it is", "        case 33: start = 1      // SPS\n", ""),
    ("a PPS rewritten too", "        default: return set\n", "        default: start = 1\n"),
    ("the NAL unit's type read from the whole first byte", "switch (bytes[0] >> 1) & 0x3F {", "switch bytes[0] {"),
    ("emulation prevention bytes counted as payload", "            if zeros >= 2, bytes[i] == 3 { zeros = 0; continue }\n", ""),
    ("a 3 after one zero skipped", "if zeros >= 2, bytes[i] == 3 { zeros = 0; continue }", "if zeros >= 1, bytes[i] == 3 { zeros = 0; continue }"),
    ("any byte after two zeros skipped", "if zeros >= 2, bytes[i] == 3 { zeros = 0; continue }", "if zeros >= 2 { zeros = 0; continue }"),
    ("the run of zeros not started again after a skipped byte", "if zeros >= 2, bytes[i] == 3 { zeros = 0; continue }", "if zeros >= 2, bytes[i] == 3 { continue }"),
    ("the run of zeros never counted", "zeros = bytes[i] == 0 ? zeros + 1 : 0", "zeros = 0"),
    ("the run of zeros never ended", "zeros = bytes[i] == 0 ? zeros + 1 : 0", "zeros = bytes[i] == 0 ? zeros + 1 : zeros"),
    ("the level 10 bytes after the tier", "if payload == start || payload == start + 11 { at.append(i) }\n            if payload == start + 11 { break }", "if payload == start || payload == start + 10 { at.append(i) }\n            if payload == start + 10 { break }"),
    ("the level 12 bytes after the tier", "if payload == start || payload == start + 11 { at.append(i) }\n            if payload == start + 11 { break }", "if payload == start || payload == start + 12 { at.append(i) }\n            if payload == start + 12 { break }"),
    ("a set too short rewritten with what was found", "guard at.count == 2, declared.levelIDC > 3,", "guard !at.isEmpty, declared.levelIDC > 3,"),
    ("a level that needs escaping written", "guard at.count == 2, declared.levelIDC > 3, bytes", "guard at.count == 2, bytes"),
    ("a first byte that could become a zero written", ", bytes[at[0]] & ~0x20 != 0 else { return nil }", " else { return nil }"),
    ("the tier never set to High", "out[at[0]] = declared.highTier ? out[at[0]] | 0x20 : out[at[0]] & ~0x20", "out[at[0]] = out[at[0]] & ~0x20"),
    ("the tier never set to Main", "out[at[0]] = declared.highTier ? out[at[0]] | 0x20 : out[at[0]] & ~0x20", "out[at[0]] = out[at[0]] | 0x20"),
    ("the tier in another bit", "out[at[0]] | 0x20 : out[at[0]] & ~0x20", "out[at[0]] | 0x40 : out[at[0]] & ~0x40"),
    ("the level not written", "        out[at[1]] = declared.levelIDC\n", ""),
    ("the software encoder told the high rate", "software || stored == \"stream\" ? fps : expectedFrameRate", "stored == \"stream\" ? fps : expectedFrameRate"),
    ("the key not looked at", "software || stored == \"stream\" ? fps : expectedFrameRate", "software ? fps : expectedFrameRate"),
    ("any value of the key takes it back", "software || stored == \"stream\" ? fps", "software || stored != nil ? fps"),
    ("an expected rate over what was measured to hold", "static let expectedFrameRate = 60_000", "static let expectedFrameRate = 100_000"),
    ("the stream's own rate as before", "static let expectedFrameRate = 60_000", "static let expectedFrameRate = 120"),
]
ok = True
caught = 0
for i, (name, old, new) in enumerate(mutants, 1):
    if src.count(old) != 1:
        print(f"M{i:02} BAD      {name}: the text to change is found {src.count(old)} times"); ok = False; continue
    d = os.path.join(out, f"m{i:02}"); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "HEVCLevel.swift"), "w").write(src.replace(old, new))
    b = subprocess.run(["swiftc", "-O", os.path.join(d, "HEVCLevel.swift"), os.path.join(here, "main.swift"), "-o", os.path.join(d, "check")],
                       capture_output=True, text=True)
    if b.returncode != 0:
        print(f"M{i:02} NOBUILD  {name}: {b.stderr.strip().splitlines()[0] if b.stderr.strip() else '?'}"); ok = False; continue
    if "VideoToolbox" in subprocess.run(["otool", "-L", os.path.join(d, "check")], capture_output=True, text=True).stdout:
        print(f"M{i:02} REFUSED  {name}: the binary links VideoToolbox"); ok = False; continue
    r = subprocess.run([os.path.join(d, "check")], capture_output=True, text=True, timeout=120)
    fails = [l for l in r.stdout.splitlines() if "FAIL" in l]
    if r.returncode != 0:
        caught += 1
        print(f"M{i:02} CAUGHT   {name}: {len(fails) - 1} failures, first: {fails[0].strip() if fails else '?'}")
    else:
        ok = False
        print(f"M{i:02} MISSED   {name}")
print(f"{caught} of {len(mutants)} mutants caught")
sys.exit(0 if ok and caught == len(mutants) else 1)
