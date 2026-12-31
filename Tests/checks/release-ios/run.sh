#!/bin/bash
# Scripts/release-ios.sh's calls to Apple (the export and the upload), sourced (it then only defines
# its functions) and run against a stand-in xcodebuild and a stand-in Scripts/asc.swift on PATH, made
# here: nothing reaches Apple, and no real xcodebuild runs. The time limit (a call past it stopped,
# with everything it started), the one retry and when it is not tried (xcodebuild's own words), the
# upload's second try made safe (App Store Connect asked first; a refusal as a build it has counts as
# arrived), the annotations in GitHub Actions, the limits and the workflows' step limits above the
# script's worst case. From the night of 2026-12-09 (nightly #50: an export silent for 76 minutes,
# then "Account credentials have expired" on the upload).
#   Tests/checks/release-ios/run.sh                     run the check
#   Tests/checks/release-ios/run.sh --script P [--nightly P] [--testflight P]
#                                                       against copies (mutants.py's)
#   Tests/checks/release-ios/run.sh --mutants           one-place mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
alone   # calls stopped at limits of two seconds
script="$root/Scripts/release-ios.sh"
nightly="$root/.github/workflows/nightly.yml"
testflight="$root/.github/workflows/testflight.yml"
work="$out/work"
while [ "$#" -gt 0 ]; do
    case "$1" in
        --script) script="$2"; shift ;;
        --nightly) nightly="$2"; shift ;;
        --testflight) testflight="$2"; shift ;;
        --work) work="$2"; shift ;;
        *) echo "usage: run.sh [--mutants | --script P --nightly P --testflight P --work DIR]" >&2; exit 2 ;;
    esac
    shift
done
set +e
unset GITHUB_ACTIONS   # the same words here and in CI; a scenario sets it itself
rm -rf "$work"; mkdir -p "$work/bin"
pass=0; failed=0
check() { # name, then a command that must succeed
    local name="$1"; shift
    if "$@"; then pass=$((pass + 1)); echo "ok: $name"; else failed=$((failed + 1)); echo "FAIL: $name"; fi
}

# The stand-in xcodebuild: each call takes the next line of $STUB_DIR/plan.
cat > "$work/bin/xcodebuild" <<'STUB'
#!/bin/bash
n=$(( $(cat "$STUB_DIR/count" 2>/dev/null || echo 0) + 1 ))
echo "$n" > "$STUB_DIR/count"
echo "$*" >> "$STUB_DIR/calls"
case "$(sed -n "${n}p" "$STUB_DIR/plan")" in
    ok) echo "Progress 100%: Upload succeeded."; echo "** EXPORT SUCCEEDED **"; exit 0 ;;
    hang)
        # As the night of 2026-12-09: a line, then silence. A helper of its own, and a wait.
        echo "xcodebuild[1:2] [MT] IDEDistribution: Created bundle at path \"/tmp/x.xcdistributionlogs\"."
        echo $$ >> "$STUB_DIR/pids"
        sleep 12 & echo $! >> "$STUB_DIR/pids"
        sleep 12 & echo $! >> "$STUB_DIR/pids"; wait $!
        echo "woke after 12 s"; exit 1 ;;
    expired)
        echo "Progress 0%: Requesting upload instructions from App Store Connect…"
        echo "Progress 0%: Upload failed."
        echo "Account credentials have expired."
        echo "error: exportArchive Account credentials have expired. Open Xcode's Accounts settings, sign in to your account, and try again."
        echo "** EXPORT FAILED **"; exit 70 ;;
    lost) echo "error: exportArchive The network connection was lost."; echo "** EXPORT FAILED **"; exit 70 ;;
    signing) echo "error: exportArchive Cloud signing permission error"; echo "** EXPORT FAILED **"; exit 70 ;;
    signing-lost)
        echo "error: exportArchive The network connection was lost."
        echo "error: exportArchive Cloud signing permission error"; echo "** EXPORT FAILED **"; exit 70 ;;
    redundant)
        echo "error: exportArchive The bundle is invalid. Redundant Binary Upload. You've already uploaded a build with build number '2298' for version number '0.7.0'."
        echo "** EXPORT FAILED **"; exit 70 ;;
    *) echo "the stand-in has no plan for call $n"; exit 99 ;;
esac
STUB
# The stand-in Scripts/asc.swift: build-state answers what $STUB_DIR/asc-state says, or fails without one.
cat > "$work/bin/asc" <<'STUB'
#!/bin/bash
echo "$*" >> "$STUB_DIR/asc-calls"
[ -f "$STUB_DIR/asc-state" ] || { echo "error: no answer" >&2; exit 1; }
cat "$STUB_DIR/asc-state"
STUB
chmod +x "$work/bin/xcodebuild" "$work/bin/asc"

# scenario NAME "PLAN…" ASC-STATE|- COMMAND…: COMMAND (a function of the script) in a subshell that
# sourced the script, with short limits, a fake key and the stand-ins; leaves stdout, stderr,
# status, seconds, calls and asc-calls in work/NAME. actions=1 sets GITHUB_ACTIONS; nokey=1 no key.
scenario() {
    local name="$1" plan="$2" state="$3" d started
    shift 3
    d="$work/$name"
    mkdir -p "$d/ios"
    printf '%s\n' $plan > "$d/plan"
    : > "$d/calls"; : > "$d/asc-calls"; : > "$d/pids"
    if [ "$state" != - ]; then echo "$state" > "$d/asc-state"; fi
    started=$(date +%s)
    (
        export STUB_DIR="$d" PATH="$work/bin:$PATH"
        if [ "${actions:-}" = 1 ]; then export GITHUB_ACTIONS=true; fi
        source "$script"
        out="$d/ios"; archive="$d/ios/Sill.xcarchive"; export_dir="$d/ios/export"
        export_limit=2; upload_limit=2; retry_pause=0; limit_poll=0.2; stop_grace=2
        auth=(-authenticationKeyPath /keys/AuthKey_TESTKEY123.p8 -authenticationKeyID TESTKEY123 -authenticationKeyIssuerID 69a6de70-1111-2222-3333-444455556666)
        if [ "${nokey:-}" = 1 ]; then auth=(); fi
        asc_given="$work/bin/asc"
        "$@"
    ) >"$d/stdout" 2>"$d/stderr"
    echo $? > "$d/status"
    echo $(( $(date +%s) - started )) > "$d/seconds"
}
status_is() { [ "$(cat "$work/$1/status")" = "$2" ] || { echo "  $1: exit $(cat "$work/$1/status"), wanted $2" ; sed 's/^/    /' "$work/$1/stderr" | head -20; return 1; }; }
calls_are() { [ "$(wc -l < "$work/$1/calls" | tr -d ' ')" = "$2" ] || { echo "  $1: $(wc -l < "$work/$1/calls" | tr -d ' ') xcodebuild calls, wanted $2"; return 1; }; }
asks_are() { [ "$(wc -l < "$work/$1/asc-calls" | tr -d ' ')" = "$2" ] || { echo "  $1: $(wc -l < "$work/$1/asc-calls" | tr -d ' ') questions to App Store Connect, wanted $2"; return 1; }; }
has() { grep -F -q -- "$2" "$work/$1/stdout" "$work/$1/stderr" || { echo "  $1: no '$2' in its output"; return 1; }; }
hasnt() { ! grep -F -q -- "$2" "$work/$1/stdout" "$work/$1/stderr" || { echo "  $1: '$2' in its output"; return 1; }; }
within() { [ "$(cat "$work/$1/seconds")" -le "$2" ] || { echo "  $1: took $(cat "$work/$1/seconds") s, at most $2 wanted"; return 1; }; }
none_left() { # every process the stand-in started for NAME has ended
    local pid alive=""
    for pid in $(cat "$work/$1/pids"); do if kill -0 "$pid" 2>/dev/null; then alive="$alive $pid"; fi; done
    [ -z "$alive" ] || { echo "  $1: still running:$alive"; kill $alive 2>/dev/null; return 1; }
}
upload() { upload_archive 0.7.0 2298 "$out/ExportOptions-upload.plist"; }

# 1. A call that returns in time: one try, nothing said about limits or retries.
scenario in-time "ok" - export_ipa
check "an export in time: done, one call" eval 'status_is in-time 0 && calls_are in-time 1'
check "  with the export's arguments and the key" eval 'grep -q -- "-exportArchive .*-exportOptionsPlist Packaging/ExportOptions-appstore.plist -allowProvisioningUpdates -authenticationKeyPath /keys/AuthKey_TESTKEY123.p8" "$work/in-time/calls"'
check "  no retry, no first-try log" eval 'hasnt in-time "once more" && hasnt in-time "stopped" && [ ! -e "$work/in-time/ios/export-first-try.log" ]'

# 2. A call that hangs past its limit: stopped at the limit, with everything it started.
scenario hang-alone "hang" - run_limited 2 "$work/hang-alone/ios/x.log" xcodebuild -exportArchive
check "a hang past the limit: status 124 within the limit and the grace" eval 'status_is hang-alone 124 && within hang-alone 6'
check "  xcodebuild and both of its helpers ended" none_left hang-alone
check "  its log kept what it said" grep -q "Created bundle" "$work/hang-alone/ios/x.log"
scenario hang-verbose "hang" - eval 'verbose=1; run_limited 2 "$out/x.log" xcodebuild -exportArchive'
check "a hang with -v (xcodebuild piped through tee): 124, every process ended" eval 'status_is hang-verbose 124 && within hang-verbose 6 && none_left hang-verbose'
scenario code-kept "signing" - run_limited 5 "$work/code-kept/ios/x.log" xcodebuild
check "a call that fails in time: its own status (70)" status_is code-kept 70

# 3. A hang, then a success (the night of 2026-12-09's export).
scenario hang-ok "hang ok" - export_ipa
check "an export that hung, then worked: done on the second try" eval 'status_is hang-ok 0 && calls_are hang-ok 2 && within hang-ok 8'
check "  the hang said in words, with its limit" has hang-ok "The export didn't finish in 2 seconds, so it was stopped (xcodebuild and everything it started"
check "  the retry said, the first try's log kept" eval 'has hang-ok "Trying once more in 0 seconds (the first try'"'"'s log: $work/hang-ok/ios/export-first-try.log)" && grep -q "Created bundle" "$work/hang-ok/ios/export-first-try.log"'
check "  the second try's success said" has hang-ok "The export worked on its second try"
check "  nothing of the first try left" none_left hang-ok

# 4. A hang twice: stopped both times, failed, nothing left, and no third try.
scenario hang-hang "hang hang ok" - export_ipa
check "an export that hung twice: failed after two tries" eval 'status_is hang-hang 1 && calls_are hang-hang 2 && within hang-hang 10'
check "  in words" has hang-hang "error: The export didn't finish in 2 seconds, twice: both tries were stopped."
check "  nothing left" none_left hang-hang

# 5. "Account credentials have expired" (Apple's service), then a success.
scenario expired-ok "expired ok" missing upload
check "an upload refused as expired, then sent: done on the second try" eval 'status_is expired-ok 0 && calls_are expired-ok 2'
check "  App Store Connect asked first, for this build through the key" eval 'asks_are expired-ok 1 && grep -q -- "build-state --key-file /keys/AuthKey_TESTKEY123.p8 --key-id TESTKEY123 --issuer 69a6de70-1111-2222-3333-444455556666 --version 0.7.0 --build 2298" "$work/expired-ok/asc-calls"'
check "  why it is tried again, in xcodebuild's words" has expired-ok "The upload failed (App Store Connect's service failed: Account credentials have expired.). Trying once more"
check "  not listed, so sent again; worked" eval 'has expired-ok "App Store Connect doesn'"'"'t list Sill 0.7.0 (2298), so it is sent again" && has expired-ok "The upload worked on its second try"'
scenario export-expired-ok "expired ok" - export_ipa
check "an export refused as expired, then done: two tries, App Store Connect not asked" eval 'status_is export-expired-ok 0 && calls_are export-expired-ok 2 && asks_are export-expired-ok 0'
scenario lost-ok "lost ok" missing upload
check "an upload whose connection was lost, then sent: two tries" eval 'status_is lost-ok 0 && calls_are lost-ok 2'

# 6. The same failure twice: failed, with its errors and what to do.
scenario expired-expired "expired expired ok" missing upload
check "an upload refused as expired twice: failed after two tries" eval 'status_is expired-expired 1 && calls_are expired-expired 2'
check "  its errors and the explanation" eval 'has expired-expired "error: The upload, tried twice, failed. Its errors" && has expired-expired "App Store Connect said the account'"'"'s credentials have expired."'

# 7. An upload retried when App Store Connect lists the build already: not sent again.
scenario listed "expired ok" PROCESSING upload
check "an upload whose first try arrived (listed, PROCESSING): done, sent once" eval 'status_is listed 0 && calls_are listed 1 && asks_are listed 1'
check "  in words" has listed "App Store Connect lists Sill 0.7.0 (2298) already (PROCESSING): the first try reached it, so it is not sent again"
scenario hang-listed "hang ok" VALID upload
check "an upload that hung but arrived (listed, VALID): done, sent once, nothing left" eval 'status_is hang-listed 0 && calls_are hang-listed 1 && none_left hang-listed'
scenario redundant-second "expired redundant" missing upload
check "a second try refused as a build App Store Connect has: the first arrived, done" eval 'status_is redundant-second 0 && calls_are redundant-second 2 && has redundant-second "App Store Connect refused the second try as a build it has already: the first try reached it, so Sill 0.7.0 (2298) is uploaded"'
nokey=1 scenario nokey "expired ok" PROCESSING upload
check "without the API key: App Store Connect not asked, sent again, said why" eval 'status_is nokey 0 && calls_are nokey 2 && asks_are nokey 0 && has nokey "Couldn'"'"'t ask App Store Connect whether the first try arrived"'
scenario no-answer "expired ok" - upload
check "App Store Connect not answering: sent again" eval 'status_is no-answer 0 && calls_are no-answer 2 && asks_are no-answer 1'

# 8. Not tried again: a failure one more try cannot cure, in xcodebuild's own words.
scenario signing "signing ok" missing upload
check "an upload refused for signing: failed at once, one try, nobody asked" eval 'status_is signing 1 && calls_are signing 1 && asks_are signing 0 && hasnt signing "once more"'
scenario signing-lost "signing-lost ok" - export_ipa
check "a signing error beside a lost connection: not tried again" eval 'status_is signing-lost 1 && calls_are signing-lost 1'
scenario redundant-first "redundant ok" missing upload
check "a first try refused as a build App Store Connect has: failed, not tried again" eval 'status_is redundant-first 1 && calls_are redundant-first 1 && has redundant-first "App Store Connect already has this build number"'

# 9. GitHub Actions: the script's words as annotations, which head the run's summary; none elsewhere.
actions=1 scenario actions-hang "hang hang" - upload
check "Actions: a retry is a warning, two hangs an error, in plain words" eval 'has actions-hang "::warning::The upload failed and is tried once more: it didn'"'"'t finish in time" && has actions-hang "::error::The upload didn'"'"'t finish in 2 seconds, twice: both tries were stopped. Run it again later."'
actions=1 scenario actions-signing "signing" - export_ipa
check "Actions: any failure's first error as an error annotation" has actions-signing "::error::The export failed: error: exportArchive Cloud signing permission error"
actions=1 scenario actions-listed "lost" PROCESSING upload
check "Actions: a first try found to have arrived is a notice" has actions-listed "::notice::The upload's first try reached App Store Connect after all"
check "outside Actions: no annotation" eval '! grep -h -q "^::" "$work"/{hang-hang,listed,signing,expired-expired}/stderr'

# 10. The limits, the option, and the workflows' step limits above the script's worst case.
limits="$(/bin/bash -c 'source "$1"; echo "$export_limit $upload_limit $retry_pause $stop_grace"' _ "$script")"
check "the limits: export 600 s, upload 900 s, 30 s between tries, 10 s grace ($limits)" [ "$limits" = "600 900 30 10" ]
/bin/bash "$script" --asc "$work/none" --print-version >/dev/null 2>"$work/asc-option.err"
asc_status=$?
check "--asc refuses a path that isn't a program" eval '[ "$asc_status" = 2 ] && grep -q "is not a program" "$work/asc-option.err"'
read -r e u p g <<<"$limits"
worst=$(( ( 2 * e + 2 * u + 2 * p + 2 * g + 300 + 59 ) / 60 + 15 ))   # + asc's question, the archive and the checks
step_limits() { # FILE: "name<TAB>minutes" for the job (name "job: …") and each step with a limit
    python3 -I - "$1" <<'PY'
import re, sys
name = None
for line in open(sys.argv[1]):
    m = re.match(r"^  ([a-z-]+):\s*$", line)
    if m: name = "job: " + m.group(1); continue
    m = re.match(r"^      - name: (.*)$", line)
    if m: name = m.group(1).strip(); continue
    m = re.match(r"^\s+timeout-minutes: (\d+)", line)
    if m and name: print("%s\t%s" % (name, m.group(1)))
PY
}
limit_of() { step_limits "$1" | awk -F '\t' -v n="$2" 'index($1, n) == 1 { print $2; exit }'; }
n_upload="$(limit_of "$nightly" "Archive, sign, export, check and upload")"
n_export="$(limit_of "$nightly" "Archive, sign through the API key, export and check")"
n_give="$(limit_of "$nightly" "Give the build to TestFlight")"
n_job="$(limit_of "$nightly" "job: ios")"
t_upload="$(limit_of "$testflight" "Archive, sign, export, check and upload")"
t_export="$(limit_of "$testflight" "Archive, sign through the API key, export and check")"
t_job="$(limit_of "$testflight" "job: testflight")"
export_worst=$(( ( 2 * e + p + g + 59 ) / 60 + 15 ))
check "nightly: the upload step's limit (${n_upload:-none}) above the script's worst case ($worst min)" eval '[ -n "$n_upload" ] && [ "$n_upload" -gt "$worst" ]'
check "nightly: the export step's limit (${n_export:-none}) above its worst case ($export_worst min)" eval '[ -n "$n_export" ] && [ "$n_export" -gt "$export_worst" ]'
check "nightly: the job's limit (${n_job:-none}) above the upload step's and distribute's ($n_upload + $n_give + 10)" eval '[ -n "$n_job" ] && [ "$n_job" -ge $(( n_upload + n_give + 10 )) ]'
check "testflight: the upload step's limit (${t_upload:-none}) above the worst case ($worst min)" eval '[ -n "$t_upload" ] && [ "$t_upload" -gt "$worst" ]'
check "testflight: the export step's limit (${t_export:-none}) above its worst case ($export_worst min)" eval '[ -n "$t_export" ] && [ "$t_export" -gt "$export_worst" ]'
check "testflight: the job's limit (${t_job:-none}) above the upload step's ($t_upload + 10)" eval '[ -n "$t_job" ] && [ "$t_job" -ge $(( t_upload + 10 )) ]'
check "nightly: the upload gets the compiled Scripts/asc.swift (--asc)" grep -q -- '--sign-at-export --upload --build-number "$BUILD_NUMBER" -v --asc "$RUNNER_TEMP/asc"' "$nightly"

# Nothing of any scenario still running.
check "no stand-in xcodebuild left running" eval '! pgrep -f "$work/bin/xcodebuild" >/dev/null'
echo "release-ios: $pass passed, $failed failed"
[ "$failed" = 0 ]
