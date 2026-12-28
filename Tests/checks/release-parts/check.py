"""Nothing ships with a part missing: see run.sh.
usage: check.py ROOT [--script P] [--release P] [--nightly P] [--ci P]   (copies of the files checked, mutants.py's)"""
import os, plistlib, re, shutil, subprocess, sys, tempfile
ROOT = sys.argv[1]
given = dict(zip(sys.argv[2::2], sys.argv[3::2]))
SCRIPT = given.get("--script", os.path.join(ROOT, "Scripts/release.sh"))
FLOWS = {n: given.get("--" + n, os.path.join(ROOT, ".github/workflows/%s.yml" % n)) for n in ("release", "nightly", "ci")}
INSTALL, CAMERA, HID = PARTS = ("com.apple.developer.system-extension.install", "com.apple.security.device.camera",
                                "com.apple.developer.hid.virtual.device")
EXT = "Contents/Library/SystemExtensions/me.saffer.sill.mac.camera.systemextension"
CAM_INFO = plistlib.load(open(os.path.join(ROOT, "Packaging/CameraExtension-Info.plist"), "rb"))
passed = failed = 0


def check(ok, what, detail=""):
    global passed, failed
    if ok: passed += 1; print("ok   " + what)
    else: failed += 1; print("FAIL " + what + (": " + detail.strip()[-600:] if detail else ""))


def must(*args): subprocess.run(args, check=True, capture_output=True)


def bundle(where, granted, camera=True, program=True):
    """A stand-in Sill.app: `granted`, the entitlements of each slice (one dict, or {"arm64": …, "x86_64": …})."""
    app = os.path.join(where, "Sill.app")
    os.makedirs(os.path.join(app, "Contents/MacOS")); os.makedirs(os.path.join(app, "Contents/Resources"))
    for f in ("Assets.car", "AppIcon.icns"): open(os.path.join(app, "Contents/Resources", f), "w").write("x")
    plistlib.dump({"CFBundleIdentifier": "test.release-parts", "CFBundleExecutable": "Sill", "CFBundlePackageType": "APPL",
                   "CFBundleShortVersionString": "9.9", "CFBundleVersion": "1"}, open(os.path.join(app, "Contents/Info.plist"), "wb"))
    if camera:
        ext = os.path.join(app, EXT)
        os.makedirs(os.path.join(ext, "Contents/MacOS"))
        plistlib.dump(CAM_INFO, open(os.path.join(ext, "Contents/Info.plist"), "wb"))
        shutil.copy(PROGRAM, os.path.join(ext, "Contents/MacOS", CAM_INFO["CFBundleExecutable"]))
        must("codesign", "--force", "--sign", "-", ext)
    if not program: return app
    main = os.path.join(app, "Contents/MacOS/Sill")
    slices = granted if "arm64" in granted else {"arm64": granted, "x86_64": granted}
    signed = []
    for arch, entitlements in slices.items():
        ents = os.path.join(where, arch + ".plist"); plistlib.dump(entitlements, open(ents, "wb"))
        must("lipo", PROGRAM, "-thin", arch, "-output", main)
        must("codesign", "--force", "--sign", "-", "--entitlements", ents, app)
        signed.append(os.path.join(where, "Sill-" + arch)); shutil.copy(main, signed[-1])
    must("lipo", "-create", *signed, "-output", main)
    return app


def bash(script, *args, env=None, cwd=None):
    r = subprocess.run(["/bin/bash", "-c", script, "check", *args], capture_output=True, text=True, cwd=cwd,
                       env={"PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": T, "TMPDIR": T, "SCRIPT": SCRIPT, **(env or {})})
    return r.returncode, r.stdout + r.stderr


with tempfile.TemporaryDirectory(prefix="release-parts.") as T:
    PROGRAM = os.path.join(T, "program")
    open(PROGRAM + ".c", "w").write("int main(void) { return 0; }\n")
    must("xcrun", "clang", "-arch", "arm64", "-arch", "x86_64", "-mmacosx-version-min=14.0", "-o", PROGRAM, PROGRAM + ".c")
    WHOLE = {k: True for k in PARTS}
    without = lambda k: {p: True for p in PARTS if p != k}
    made = lambda name, *a, **k: bundle(os.path.join(T, name), *a, **k)

    # Each part, on a built app.
    missing = lambda app: bash('source "$SCRIPT"; cd "$2"; missing_parts "$1"', app, ROOT)
    apps = {"whole": made("whole", WHOLE), "no Sill Camera": made("nocam", WHOLE, camera=False), "nothing": made("nothing", {}, camera=False)}
    status, said = missing(apps["whole"])
    check(status == 0 and said == "", "a Sill.app with every part: nothing missing", said)
    status, said = missing(apps["no Sill Camera"])
    check(len(said.splitlines()) == 1 and "Sill Camera is not inside" in said, "without Sill Camera: that, alone, is named", said)
    empty = made("empty", WHOLE); os.remove(os.path.join(empty, EXT, "Contents/MacOS", CAM_INFO["CFBundleExecutable"]))
    check("Sill Camera is not inside" in missing(empty)[1], "Sill Camera's folder without its program is no Sill Camera")
    words = {INSTALL: "can't install Sill Camera", CAMERA: "can't pass a device's camera", HID: "can't make game controllers"}
    for i, key in enumerate(PARTS):
        apps[key] = made("no%d" % i, without(key))
        lines = missing(apps[key])[1].splitlines()
        check(len(lines) == 2 and all(key in l and words[key] in l for l in lines), "without %s: named for each slice, with what it costs, and nothing else" % key, "\n".join(lines))
        lines = missing(made("false%d" % i, {**WHOLE, key: False}))[1].splitlines()
        check(len(lines) == 2 and all(key in l for l in lines), "%s as false is not carried" % key, "\n".join(lines))
        lines = missing(made("half%d" % i, {"arm64": WHOLE, "x86_64": without(key)}))[1].splitlines()
        check(len(lines) == 1 and key in lines[0] and "(x86_64)" in lines[0], "%s missing from the Intel slice alone" % key, "\n".join(lines))
    check(missing(made("noprogram", WHOLE, program=False))[1] != "", "an app whose program can't be read is not whole")

    # Before anything is built: the variable and the profile.
    def profile(name, entitlements):
        path = os.path.join(T, name + ".provisionprofile"); plistlib.dump({"Entitlements": entitlements}, open(path, "wb")); return path
    good = profile("good", {INSTALL: True, HID: True})
    preflight = """source "$SCRIPT"; cd "$ROOT_DIR"
        security() { cat "${@: -1}"; }; xcrun() { :; }; head_is_release_tag() { :; }; main_ancestry_problem() { :; }
        identities_matching() { printf 'AB\\tDeveloper ID Application: Test\\n'; }
        preflight_problems "$@" """
    def before(kind, **env):
        env = {"ROOT_DIR": ROOT, "SILL_SIGN_IDENTITY": "x", "SILL_NOTARY_PROFILE": "x", "SILL_CAMERA_EXTENSION": "1", "SILL_PROVISION_PROFILE": good, **env}
        return bash(preflight, *kind, env={k: v for k, v in env.items() if v is not None})[1].splitlines()
    for kind, name in ((("0", "0", "0"), "a release"), (("0", "0", "1"), "a nightly")):
        check(before(kind) == [], "%s with the variable and the profile may start" % name, "\n".join(before(kind)))
        for value in (None, "0"):
            said = before(kind, SILL_CAMERA_EXTENSION=value)
            check(len(said) == 1 and "SILL_CAMERA_EXTENSION=1" in said[0], "%s with SILL_CAMERA_EXTENSION %s does not start" % (name, value or "unset"), "\n".join(said))
        for key in (INSTALL, HID):
            said = before(kind, SILL_PROVISION_PROFILE=profile("no", {k: True for k in (INSTALL, HID) if k != key}))
            check(len(said) == 1 and key in said[0] and "2026-12-23" in said[0], "%s with a profile that doesn't grant %s does not start" % (name, key), "\n".join(said))
        said = before(kind, SILL_PROVISION_PROFILE=os.path.join(T, "nowhere"))
        check(len(said) == 1 and "no Developer ID provisioning profile" in said[0], "%s without a profile does not start" % name, "\n".join(said))
    said = before(("1", "0", "0"), SILL_CAMERA_EXTENSION=None, SILL_PROVISION_PROFILE=os.path.join(T, "nowhere"))
    check(said == [], "a rehearsal starts without either", "\n".join(said))

    # The whole run around it: release.sh's own main in a folder of its own, make-app.sh a copy of a stand-in, Apple a word.
    box = os.path.join(T, "box")
    os.makedirs(os.path.join(box, "Scripts")); os.makedirs(os.path.join(box, "Packaging")); os.makedirs(os.path.join(box, ".build"))
    shutil.copy(SCRIPT, os.path.join(box, "Scripts/release.sh"))
    for f in ("Info.plist", "CameraExtension-Info.plist"): shutil.copy(os.path.join(ROOT, "Packaging", f), os.path.join(box, "Packaging", f))
    for f, body in (("make-app.sh", 'rm -rf .build/Sill.app; cp -R "$STAND_IN" .build/Sill.app'), ("make-dmg.sh", "exit 0")):
        open(os.path.join(box, "Scripts", f), "w").write("#!/bin/bash\n%s\n" % body); os.chmod(os.path.join(box, "Scripts", f), 0o755)
    run = """source "$BOX/Scripts/release.sh"
        preflight_problems() { :; }; check_signature() { :; }; git() { echo 0123456789abcdef0123456789abcdef01234567; }
        notarize() { echo "APPLE IS ASKED"; exit 77; }
        main "$@" """
    ship = lambda app, *args: bash(run, *args, env={"BOX": box, "STAND_IN": app, "SILL_SIGN_IDENTITY": "x", "SILL_NOTARY_PROFILE": "x"})
    for args in ((), ("--publish",), ("--nightly",), ("--nightly", "--publish")):
        name = " ".join(("release.sh",) + args)
        status, said = ship(apps["whole"], *args)
        check(status == 77 and "Every part is there" in said, "%s: a whole Sill.app goes to Apple" % name, said)
        for what in ("no Sill Camera", "nothing") + PARTS:
            status, said = ship(apps[what], *args)
            check(status == 1 and "APPLE" not in said and "SILL_CAMERA_EXTENSION=1" in said and "2026-12-23" in said
                  and (what if what in PARTS else "Sill Camera is not inside") in said,
                  "%s: %s, stopped before Apple, the part and the cure named" % (name, "without " + what if what in PARTS else what), said)
    status, said = ship(apps["nothing"], "--dry-run")
    check(status == 0 and "warning: a real run stops here: Sill Camera is not inside" in said and HID in said and "APPLE" not in said, "a rehearsal without them is warned and goes on", said)
    status, said = ship(apps["whole"], "--dry-run")
    check(status == 0 and "a real run stops here" not in said, "a whole rehearsal is not warned", said)

# The workflows: every job that makes a Sill.app for someone to download makes it with Sill Camera, and CI makes one too.
jobs = lambda path: {m.group(1): m.group(0) for m in re.finditer(r"^  (\w[\w-]*):\n(?:(?:    .*|\s*|  #.*)\n)*", open(path).read().split("\njobs:\n")[1] + "\n", re.M)}
makes = re.compile(r"^\s*(?:run:|SILL_\w+=\S+)?\s*Scripts/(?:make-app\.sh|release\.sh --(?:publish|nightly))", re.M)
for flow, expected in (("release", ["publish", "verify"]), ("nightly", ["mac"])):
    found = {name: text for name, text in jobs(FLOWS[flow]).items() if makes.search(text) or re.search(r"Scripts/release\.sh --nightly --publish 2>&1", text)}
    check(sorted(found) == expected, "%s.yml's jobs that make a Sill.app: %s" % (flow, ", ".join(expected)), str(sorted(found)))
    for name, text in found.items():
        env = re.search(r"^    env:\n((?:      .*\n)+)", text, re.M)
        check(bool(env) and re.search(r"^      SILL_CAMERA_EXTENSION: '1'$", env.group(1), re.M), "%s.yml's %s makes it with Sill Camera" % (flow, name))
check(re.search(r"^        run: Scripts/camera-check/package\.sh --universal$", jobs(FLOWS["ci"])["build"], re.M), "ci.yml makes the bundle with Sill Camera, for both architectures")
print("%d checks, %d failed" % (passed + failed, failed))
sys.exit(1 if failed else 0)
