"""Mutants of Scripts/release-ios.sh's calls to Apple and of the workflows' limits around them: each
changes one file in one place, in a copy, and run.sh runs against the copies (--script, --nightly,
--testflight), which must fail. usage: mutants.py"""
import os, shutil, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "release-ios", "mutants")
S, N, T = "Scripts/release-ios.sh", ".github/workflows/nightly.yml", ".github/workflows/testflight.yml"
MUTANTS = [
    # The time limit.
    (S, "the limit never reached", 'if [ $((SECONDS - started)) -ge "$limit" ]; then', "if false; then"),
    (S, "only xcodebuild ended, not what it started", "if (order[i] != top && (order[i] in under)) print order[i]", "if (0) print order[i]"),
    (S, "a hang reported as the command's own failure", "            return 124\n", "            return 1\n"),
    (S, "the export's limit raised to 100 minutes", "export_limit=600 ", "export_limit=6000 "),
    (S, "the upload's limit raised to 30 minutes", "upload_limit=900 ", "upload_limit=1800 "),
    # The one retry, and when it is not tried.
    (S, "a hang not tried again", '    if [ "$last_try" = hung ]; then\n        echo "it didn\'t finish in time"', '    if false; then\n        echo "it didn\'t finish in time"'),
    (S, "Apple's service failing not tried again", 'elif line="$(service_reason "$log")"; then', "elif false; then"),
    (S, "\"credentials have expired\" not Apple's service", "service_words='credentials have expired|", "service_words='"),
    (S, "a signing error tried again beside a service failure", '    if grep -q -i -E "$refusal_words" "$log"; then return 1; fi\n', ""),
    (S, "the first try's log not kept", 'mv -f "$log" "$first" 2>/dev/null || true', "true"),
    (S, "the export tried a third time", '        say "$what worked on its second try"\n        return 0\n    fi\n    after_second_try "$what" "$log" "$export_limit"',
     '        say "$what worked on its second try"\n        return 0\n    fi\n    try_apple "$what" "$log" "$export_limit" "${command[@]}" && return 0\n    after_second_try "$what" "$log" "$export_limit"'),
    # The upload's second try, safely.
    (S, "App Store Connect not asked before the second upload", 'listed_already "$version" "$build" || listed=$?', "listed=1"),
    (S, "a listed build taken for a missing one", "        missing) return 1 ;;", "        missing|PROCESSING|VALID) return 1 ;;"),
    (S, "the question without the build number", '--version "$version" --build "$build")"', '--version "$version")"'),
    (S, "a refusal of the second try as a build it has: a failure", "if [ \"$last_try\" = failed ] && grep -q -i -E 'Redundant", "if false && grep -q -i -E 'Redundant"),
    # The annotations.
    (S, "no annotation in Actions", "    printf '::%s::%s\\n' \"$1\" \"$text\" >&2\n", "    true\n"),
    (S, "annotations outside Actions too", 'if [ "${GITHUB_ACTIONS:-}" != true ]; then return 0; fi', 'if [ "${GITHUB_ACTIONS:-}" = nope ]; then return 0; fi'),
    (S, "a failure's errors not annotated", '    annotate error "$what failed: $(printf', '    true "$what failed: $(printf'),
    # The workflows' limits above the script's worst case.
    (N, "the nightly's upload step limit under the worst case", "        if: steps.mode.outputs.mode == 'upload'\n        timeout-minutes: 75\n", "        if: steps.mode.outputs.mode == 'upload'\n        timeout-minutes: 45\n"),
    (N, "the nightly's export step without a limit", "        its own words end a step that runs out (Tests/checks/release-ios).\n        timeout-minutes: 40\n", "        its own words end a step that runs out (Tests/checks/release-ios).\n"),
    (N, "the nightly's job limit as it was", "    timeout-minutes: 200\n", "    timeout-minutes: 150\n"),
    (N, "the nightly's upload without --asc", '-v --asc "$RUNNER_TEMP/asc" --api-key', "-v --api-key"),
    (T, "testflight's job limit as it was", "    timeout-minutes: 90\n", "    timeout-minutes: 40\n"),
    (T, "testflight's upload step without a limit", "        timeout-minutes: 75\n", ""),
]
os.makedirs(OUT, exist_ok=True)
caught = 0
for path, name, old, new in MUTANTS:
    text = open(os.path.join(ROOT, path)).read()
    if text.count(old) != 1:
        print("STALE (pattern found %d times): %s" % (text.count(old), name))
        continue
    copies = {}
    for p in (S, N, T):
        copy = os.path.join(OUT, os.path.basename(p))
        shutil.copyfile(os.path.join(ROOT, p), copy)
        copies[p] = copy
    open(copies[path], "w").write(text.replace(old, new))
    run = subprocess.run(["/bin/bash", os.path.join(HERE, "run.sh"), "--script", copies[S], "--nightly", copies[N],
                          "--testflight", copies[T], "--work", os.path.join(OUT, "work")], capture_output=True, text=True)
    fails = [line for line in run.stdout.splitlines() if line.startswith("FAIL")]
    if run.returncode != 0:
        caught += 1
        print("caught: %s (%s)" % (name, fails[0] if fails else (run.stdout.strip().splitlines() or ["?"])[-1]))
    else:
        print("SURVIVED: %s" % name)
print("%d of %d mutants caught" % (caught, len(MUTANTS)))
sys.exit(0 if caught == len(MUTANTS) else 1)
