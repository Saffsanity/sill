"""Sill Camera's stamp: see run.sh. usage: check.py ROOT [--script P] [--make P]   (copies of the two scripts, mutants.py's)"""
import os, re, shutil, subprocess, sys, tempfile
ROOT = sys.argv[1]
given = dict(zip(sys.argv[2::2], sys.argv[3::2]))
SCRIPT, MAKE = given.get("--script", os.path.join(ROOT, "Scripts/camera-stamp.sh")), given.get("--make", os.path.join(ROOT, "Scripts/make-app.sh"))
EXT, FEED = "Sources/SillCameraExtension", "Sources/CameraFeed"
PLIST, ENTS = "Packaging/CameraExtension-Info.plist", "Packaging/SillCameraExtension.entitlements"
passed = failed = 0


def check(ok, what):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL: " + what)


def tree(where):
    for d in (EXT, FEED):
        shutil.copytree(os.path.join(ROOT, d), os.path.join(where, d))
    os.makedirs(os.path.join(where, "Packaging")); os.makedirs(os.path.join(where, "Scripts"))
    for f in (PLIST, ENTS, "Packaging/Info.plist", "Package.swift"):
        shutil.copy(os.path.join(ROOT, f), os.path.join(where, f))
    shutil.copy(SCRIPT, os.path.join(where, "Scripts/camera-stamp.sh")); shutil.copy(MAKE, os.path.join(where, "Scripts/make-app.sh"))
    return where


def run(where, *args):
    r = subprocess.run(["/bin/bash", os.path.join(where, "Scripts/camera-stamp.sh"), *args], capture_output=True, text=True, cwd="/")
    return r.stdout.strip() if r.returncode == 0 else "exit %d: %s" % (r.returncode, r.stderr.strip())


def changed(where, path, old=None, new=None):
    """The stamp with one file changed (a space more at its end, or `old` for `new`), the file put back after."""
    full = os.path.join(where, path)
    text = open(full).read()
    if old is not None and text.count(old) != 1: check(False, "%s has %r %d times, not once" % (path, old, text.count(old)))
    open(full, "w").write(text + " " if old is None else text.replace(old, new))
    try: return run(where, *BOTH)
    finally: open(full, "w").write(text)


BOTH = ("arm64", "x86_64")
with tempfile.TemporaryDirectory() as t:
    a, b = tree(os.path.join(t, "a")), tree(os.path.join(t, "another folder", "b"))
    stamp = run(a, *BOTH)
    check(re.fullmatch("[0-9a-f]{64}", stamp), "a SHA-256: " + stamp)
    for folder, _, files in os.walk(b):
        for f in files: os.utime(os.path.join(folder, f), (1, 1))
    check(run(b, *BOTH) == stamp, "the same in another folder, its files of another time")
    check(run(a, "x86_64", "arm64") == stamp, "the slices in any order")
    check(run(a, "arm64") != stamp and run(a, "arm64") != run(a, "x86_64"), "other slices, another stamp")
    check(run(a) == run(a, os.uname().machine), "this Mac's own slice where none is given")
    listed = run(a, "--list", *BOTH)
    check(ROOT not in listed and a not in listed, "no folder of this Mac in it")

    # What is not Sill Camera's.
    app = "Packaging/Info.plist"
    v = re.search(r"<key>CFBundleShortVersionString</key>\s*<string>(.*?)</string>", open(os.path.join(a, app)).read()).group(1)
    check(changed(a, app, "<string>%s</string>" % v, "<string>99.0</string>") == stamp, "another version of the app: the same")
    check(changed(a, "Package.swift", '.target(name: "SillAudio"),', '.target(name: "SillAudio"), .target(name: "Other"),') == stamp, "another target of the package: the same")
    check(changed(a, "Scripts/make-app.sh") == stamp, "another line of make-app.sh: the same")
    open(os.path.join(a, FEED, ".DS_Store"), "w").write("x")
    check(run(a, *BOTH) == stamp, "Finder's own file: the same")
    os.remove(os.path.join(a, FEED, ".DS_Store"))
    out = [f for f in sorted(os.listdir(os.path.join(a, FEED))) if "%s/%s" % (FEED, f) not in listed]
    check(out == ["CameraFit.swift", "CameraFitPolicy.swift", "CameraSinkPolicy.swift"], "left out: %s" % out)
    for f in out: check(changed(a, "%s/%s" % (FEED, f)) == stamp, "%s, Sill for Mac's side: the same" % f)

    # What is: every other file, a new one, a name.
    used = ["%s/%s" % (d, f) for d in (EXT, FEED) for f in sorted(os.listdir(os.path.join(a, d))) if not (d == FEED and f in out)]
    check(len(used) >= 8, "the files Sill Camera is built from: %d" % len(used))
    seen = {stamp}
    for f in used + [PLIST, ENTS]:
        s = changed(a, f)
        check(re.fullmatch("[0-9a-f]{64}", s) and s not in seen, "%s changed: another stamp" % f); seen.add(s)
    for d in (EXT, FEED):
        new = os.path.join(a, d, "New.swift"); open(new, "w").write("let x = 1\n")
        check(run(a, *BOTH) not in seen, "a new file in %s: another stamp" % d); os.remove(new)
    os.rename(os.path.join(a, used[0]), os.path.join(a, used[0] + "x"))
    check(run(a, *BOTH) != stamp, "a file renamed: another stamp"); os.rename(os.path.join(a, used[0] + "x"), os.path.join(a, used[0]))
    check(changed(a, PLIST, "<key>SillCameraRevision</key>\n\t<string>1</string>", "<key>SillCameraRevision</key>\n\t<string>2</string>") != stamp, "its revision raised: another stamp")
    check(changed(a, "Package.swift", '.target(name: "CameraFeed"),', '.target(name: "CameraFeed", swiftSettings: [.unsafeFlags(["-Onone"])]),') != stamp, "its target's settings: another stamp")
    check(changed(a, "Package.swift", ".macOS(.v14)", ".macOS(.v15)") != stamp, "the macOS it is built for: another stamp")
    m = open(os.path.join(a, "Scripts/make-app.sh")).read()
    open(os.path.join(a, "Scripts/make-app.sh"), "w").write(m.replace("swift build -c release --product SillCameraExtension", "swift build -c debug --product SillCameraExtension"))
    check(run(a, *BOTH) != stamp, "compiled another way: another stamp"); open(os.path.join(a, "Scripts/make-app.sh"), "w").write(m)
    check(run(a, *BOTH) == stamp, "everything put back: the first stamp")

    # What is left out must not be Sill Camera's: nothing it is built from names what those files declare.
    names = set()
    for f in out:
        names |= set(re.findall(r"^(?:package |public |final )*(?:class|struct|enum|extension|func|let|var|protocol) (\w+)", open(os.path.join(a, FEED, f)).read(), re.M))
    check({"CameraSinkPolicy", "CameraFit", "CameraFitPolicy"} <= names, "what they declare: %s" % sorted(names))
    for f in used:
        code = "\n".join(l.split("//")[0] for l in open(os.path.join(a, f)).read().split("\n"))
        for n in sorted(names): check(not re.search(r"\b%s\b" % n, code), "%s uses %s, which the stamp leaves out" % (f, n))

    # Into the Info.plist, whatever build it is.
    written = []
    for build in ("3105", "3197"):
        p = os.path.join(t, "Info-%s.plist" % build); shutil.copy(os.path.join(a, PLIST), p)
        subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Set :CFBundleVersion " + build, p], check=True)
        said = run(a, "--write", p, *BOTH)
        written.append(subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print :SillCameraStamp", p], capture_output=True, text=True).stdout.strip())
        check(said == stamp == written[-1], "written into build %s's Info.plist: %s" % (build, written[-1]))
        check(run(a, "--write", p, *BOTH).startswith("exit "), "never written twice")
    check(run(a, "--other").startswith("exit 2"), "an unknown option refused")

# make-app.sh, by its text: every Sill.app with Sill Camera inside is made by it, a release's too.
lines = [l.strip() for l in open(MAKE) if not l.strip().startswith("#")]
def at(part):
    found = [i for i, l in enumerate(lines) if part in l]
    check(len(found) == 1, "make-app.sh has %r %d times, not once" % (part, len(found)))
    return found[0] if found else -1
archs = at('cam_archs="$(lipo -archs "$ext/Contents/MacOS/$cam_exe")"')
write = at('cam_stamp="$(Scripts/camera-stamp.sh --write "$ext/Contents/Info.plist" $cam_archs)"')
check(at('"Set :CFBundleVersion $build_number" "$ext/Contents/Info.plist"') < archs < write < at("sign_camera() {"), "stamped after its versions, before it is signed, for the slices it has")
compare = at("""if [ "$(/usr/libexec/PlistBuddy -c 'Print :SillCameraStamp' "$ext/Contents/Info.plist" 2>/dev/null)" != "$(Scripts/camera-stamp.sh $cam_archs)" ]; then""")
check(at('codesign --verify --strict "$ext"') < compare < at('mv "$stage" "$app"') and "exit 1" in lines[compare:compare + 4], "compared again in the signed bundle, where a difference stops the build")
check(sum("SillCameraStamp" in l for l in lines) == 1, "make-app.sh sets no stamp of its own")
print("%d checks, %d failed" % (passed + failed, failed))
sys.exit(1 if failed else 0)
