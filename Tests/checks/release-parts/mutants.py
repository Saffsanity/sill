"""Mutants of Scripts/release.sh's refusals and of the workflows that build with Sill Camera: each changes one of them in
one place, in a copy, and check.py runs against the copy, which must fail. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
HERE, ROOT = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
S, R, N, C = "Scripts/release.sh", ".github/workflows/release.yml", ".github/workflows/nightly.yml", ".github/workflows/ci.yml"
OPTION = {S: "--script", R: "--release", N: "--nightly", C: "--ci"}
MUTANTS = [
    # The built app.
    ("Sill Camera not asked for", S, '    if [ ! -f "$app/Contents/Library/SystemExtensions/$cam_id.systemextension/Contents/MacOS/$cam_exe" ]; then', "    if false; then"),
    ("its folder alone is enough", S, '[ ! -f "$app/Contents/Library/SystemExtensions/$cam_id.systemextension/Contents/MacOS/$cam_exe" ]', '[ ! -d "$app/Contents/Library/SystemExtensions/$cam_id.systemextension" ]'),
    ("installing it not asked for", S, "com.apple.developer.system-extension.install\tit can't install Sill Camera\n", ""),
    ("the camera not asked for", S, "com.apple.security.device.camera\tit can't pass a device's camera to Sill Camera\n", ""),
    ("the controllers not asked for", S, "com.apple.developer.hid.virtual.device\tit can't make game controllers\n", ""),
    ("an entitlement of any value", S, '            if [ "$(plist_value "$key" /dev/stdin <<<"$entitlements")" != true ]; then', '            if [ -z "$(plist_value "$key" /dev/stdin <<<"$entitlements")" ]; then'),
    ("one slice read for both", S, '    for arch in $archs; do\n        entitlements="$(codesign -d', '    for arch in ${archs##* } ${archs##* }; do\n        entitlements="$(codesign -d'),
    ("a program that can't be read passes", S, '    if [ -z "$archs" ]; then echo', "    if false; then echo"),
    # The run around it.
    ("the built app not judged", S, '    require_parts "$app" "$dry_run"\n', ""),
    ("judged after Apple's answer", S, None, None),
    ("a nightly only warned", S, '    require_parts "$app" "$dry_run"\n', '    require_parts "$app" "$((dry_run | nightly))"\n'),
    ("a release only warned", S, '    require_parts "$app" "$dry_run"\n', '    require_parts "$app" "$((1 - nightly))"\n'),
    ("a rehearsal refused", S, '    elif [ "$dry_run" = 1 ]; then\n        printf \'%s\\n\' "$missing"', '    elif false; then\n        printf \'%s\\n\' "$missing"'),
    ("a missing part said, not refused", S, '        fail "this Sill.app lacks a part', '        say "this Sill.app lacks a part'),
    ("the cure left out", S, "\nThe cure: $cure\"\n", '"\n'),
    # Before the build.
    ("nothing asked before the build", S, '    if [ "$dry_run" = 0 ]; then parts_preflight_problems; fi\n', ""),
    ("a rehearsal asked too", S, '    if [ "$dry_run" = 0 ]; then parts_preflight_problems; fi\n', "    parts_preflight_problems\n"),
    ("only a nightly asked", S, '    if [ "$dry_run" = 0 ]; then parts_preflight_problems; fi\n', '    if [ "$dry_run" = 0 ] && [ "$nightly" = 1 ]; then parts_preflight_problems; fi\n'),
    ("the variable not asked for", S, '    if [ "${SILL_CAMERA_EXTENSION:-}" != 1 ]; then', "    if false; then"),
    ("any value of the variable", S, '[ "${SILL_CAMERA_EXTENSION:-}" != 1 ]', '[ -z "${SILL_CAMERA_EXTENSION:-}" ]'),
    ("a missing profile passes", S, '    if [ ! -f "$profile" ]; then\n        echo "There is no', '    if [ ! -f "$profile" ]; then return 0\n        echo "There is no'),
    ("what the profile grants not read", S, '        if [ "$(plist_value "Entitlements:$key" /dev/stdin <<<"$granted")" != true ]; then', "        if false; then"),
    ("the camera asked of the profile", S, '        if [ "$key" = com.apple.security.device.camera ]; then continue; fi\n', ""),
    # The workflows.
    ("the release without Sill Camera", R, "      # install it or make game controllers (the profile).\n      SILL_CAMERA_EXTENSION: '1'\n", "      # install it or make game controllers (the profile).\n"),
    ("the verify build without it", R, "but for its signature.\n      SILL_CAMERA_EXTENSION: '1'\n", "but for its signature.\n      SILL_CAMERA_EXTENSION: '0'\n"),
    ("the nightly without it", N, "      SILL_CAMERA_EXTENSION: '1'\n", ""),
    ("CI without the bundle", C, "        run: Scripts/camera-check/package.sh --universal\n", "        run: true\n"),
    ("CI's bundle for one architecture", C, "package.sh --universal\n", "package.sh\n"),
]
caught = 0
for name, path, old, new in MUTANTS:
    text = open(os.path.join(ROOT, path)).read()
    if old is None:         # the line moved past notarize
        line, after = '    require_parts "$app" "$dry_run"\n', '    notarize "$zip" ".build/$stem-notary.plist" ".build/$stem-notary-log.json"\n'
        ok, changed = text.count(line) == 1 and text.count(after) == 1, text.replace(line, "").replace(after, after + line)
    else:
        ok, changed = text.count(old) == 1, text.replace(old, new)
    if not ok:
        print("STALE (pattern not found once): %s" % name); continue
    with tempfile.TemporaryDirectory() as t:
        copy = os.path.join(t, os.path.basename(path)); open(copy, "w").write(changed)
        r = subprocess.run([sys.executable, os.path.join(HERE, "check.py"), ROOT, OPTION[path], copy], capture_output=True, text=True)
    fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0 and fails: caught += 1; print("caught: %s (%s)" % (name, fails[0][:140]))
    else: print("MISSED: %s %s" % (name, r.stderr[-200:]))
print("%d of %d mutants caught" % (caught, len(MUTANTS)))
sys.exit(0 if caught == len(MUTANTS) else 1)
