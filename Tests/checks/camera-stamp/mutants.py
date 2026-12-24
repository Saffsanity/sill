"""Mutants of Scripts/camera-stamp.sh and of make-app.sh's use of it: each changes one of them in one place, in a copy, and
check.py runs against the copies, which must fail. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
HERE, ROOT = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
S, M = "Scripts/camera-stamp.sh", "Scripts/make-app.sh"
MUTANTS = [
    ("the folder in it", S, '    echo "sill-camera-stamp 1"\n', '    echo "sill-camera-stamp 1 $(pwd)"\n'),
    ("the time in it", S, '    echo "sill-camera-stamp 1"\n', '    echo "sill-camera-stamp 1"; stat -f %m Package.swift\n'),
    ("the app's version in it", S, "      echo Packaging/SillCameraExtension.entitlements; }", "      echo Packaging/Info.plist; echo Packaging/SillCameraExtension.entitlements; }"),
    ("the slices as they came", S, "| sort -u | tr", "| tr"),
    ("no slices in it", S, '    echo "slices $(printf', '    : "slices $(printf'),
    ("Finder's files in it", S, " ! -name '.*'", ""),
    ("the extension's own sources left out", S, "find Sources/SillCameraExtension Sources/CameraFeed -type f", "find Sources/CameraFeed -type f"),
    ("the shared sources left out", S, "find Sources/SillCameraExtension Sources/CameraFeed -type f", "find Sources/SillCameraExtension -type f"),
    ("the template left out", S, "      echo Packaging/CameraExtension-Info.plist\n", ""),
    ("the entitlements left out", S, "      echo Packaging/SillCameraExtension.entitlements; }", "      true; }"),
    ("a file it uses left out", S, 'app_only="', 'app_only="Sources/CameraFeed/CameraFeedLook.swift '),
    ("Sill for Mac's side in it", S, "app_only=\"Sources/CameraFeed/CameraSinkPolicy.swift ", "app_only=\""),
    ("the files' names left out", S, "cut -d ' ' -f 1) $f\"", "cut -d ' ' -f 1)\""),
    ("the whole package in it", S, "; /^\\/\\/ swift-tools-version|^platforms:|[tT]arget\\(name: \"(CameraFeed|SillCameraExtension)\"/p' Package.swift", "p' Package.swift"),
    ("its targets left out", S, "|[tT]arget\\(name: \"(CameraFeed|SillCameraExtension)\"/p", "/p"),
    ("the macOS it is built for left out", S, "|^platforms:|", "|"),
    ("how it is compiled left out", S, "/--product SillCameraExtension|", "/"),
    ("written and not said", S, 'fi\necho "$stamp"\n', "fi\n"),
    ("make-app.sh stamps the build number", M, 'cam_stamp="$(Scripts/camera-stamp.sh --write "$ext/Contents/Info.plist" $cam_archs)"',
     'cam_stamp="$build_number"; /usr/libexec/PlistBuddy -c "Add :SillCameraStamp string $build_number" "$ext/Contents/Info.plist"'),
    ("make-app.sh does not compare it", M, '    if [ "$(/usr/libexec/PlistBuddy -c \'Print :SillCameraStamp\' "$ext/Contents/Info.plist" 2>/dev/null)" != "$(Scripts/camera-stamp.sh $cam_archs)" ]; then', "    if false; then"),
    ("a difference goes on", M, "or one that changes it would not.\" >&2\n        exit 1\n", "or one that changes it would not.\" >&2\n"),
]
caught = 0
for name, path, old, new in MUTANTS:
    text = open(os.path.join(ROOT, path)).read()
    if text.count(old) != 1:
        print("STALE (pattern found %d times): %s" % (text.count(old), name)); continue
    with tempfile.TemporaryDirectory() as t:
        copy = os.path.join(t, os.path.basename(path)); open(copy, "w").write(text.replace(old, new))
        r = subprocess.run([sys.executable, os.path.join(HERE, "check.py"), ROOT, "--script" if path == S else "--make", copy], capture_output=True, text=True)
    fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0 and fails: caught += 1; print("caught: %s (%s)" % (name, fails[0][:120]))
    else: print("MISSED: %s %s" % (name, r.stderr[-200:]))
print("%d of %d mutants caught" % (caught, len(MUTANTS)))
sys.exit(0 if caught == len(MUTANTS) else 1)
