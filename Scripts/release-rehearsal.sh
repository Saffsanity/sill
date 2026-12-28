#!/bin/bash
# A release rehearsed on this Mac: everything a release does but what leaves it. One report, what would stop the release
# first. It uploads nothing, asks for no notarization, makes no tag, release or TestFlight build, never reads a key or
# touches the update signer, and never starts a Sill.app it made.
#
#   Scripts/release-rehearsal.sh --version 0.8.0       read this checkout (about 2 seconds), then run the checks a release
#                                                      rests on, by name (a few minutes: they compile)
#     --ref REF        a commit or branch instead: read in a worktree of its own, removed at the end
#     --no-checks      only the reading
#     --texts FILE     the App Store texts to judge, when the next version's are a draft elsewhere: a file in the form of
#                      docs/app-store-metadata.md, or REF:PATH
#     --shots FOLDER   the App Store's screenshots, as made for uploading (design/screenshots holds the README's)
#   Scripts/release-rehearsal.sh --heavy …             then also build what a release builds, from this checkout's commit:
#                                                      the iPhone and iPad app's Release archive, not signed
#                                                      (release-ios.sh --unsigned: no Apple Account), and, with
#                                                      SILL_SIGN_IDENTITY and SILL_PROVISION_PROFILE set as for a release,
#                                                      Sill for Mac, its zip and its disk image (release.sh --dry-run);
#                                                      codesign and Gatekeeper judge them. Long: many minutes, several GB
#     --export         the archive exported and signed for App Store Connect too, not uploaded. Xcode asks Apple for the
#                      certificate and the profiles and may make a profile, so it isn't done unasked
#     --keep           leave the builds in .build (else removed)
#
# Exit status: 0 with nothing in the way, 1 with a blocker, 2 when it couldn't run. The rules are
# Scripts/release-rehearsal/rehearse.py's, checked by Tests/checks/release-rehearsal; what a release is, in order, is
# docs/release-checklist.md. codesign's secure timestamp is the one thing the Mac's build asks Apple for: a hash, no app.
set -euo pipefail

# The checks of what older devices and Macs count on (docs/COMPATIBILITY.md), then of the release scripts and the words.
checks="compatibility protocol wire-registry wire-floor tls-hello release-parts release-ios thanks localization"

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; }
stop() { printf 'error: %s\n' "$*" >&2; exit 2; }

note() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$found"; }      # one finding for the report: LEVEL AREA WORDS

run_checks() {
    local check log
    for check in $checks; do
        if [ ! -x "$tree/Tests/checks/$check/run.sh" ]; then note WARNING Checks "this tree has no check \"$check\""; continue; fi
        log="$work/$check.log"
        echo "running the check $check" >&2
        if "$tree/Tests/checks/$check/run.sh" >"$log" 2>&1; then
            note ok Checks "$check passes"
        else
            note BLOCKER Checks "$check fails: $(grep -m 1 -E '^FAIL|error:' "$log" | cut -c 1-200 | tr '\t' ' ' || true)"
        fi
    done
}

# What xcodebuild and the release scripts say, kept in a log; its warnings and its error go in the report.
build() {
    local name="$1" log="$work/$2.log" line; shift 2
    echo "building: $name (log: $log)" >&2
    if "$@" >"$log" 2>&1; then note ok Builds "$name"; else
        note BLOCKER Builds "$name failed: $(grep -m 1 'error:' "$log" | cut -c 1-300 | tr '\t' ' ' || true)"
        keep_logs=1
        return 1
    fi
    while IFS= read -r line; do note WARNING Builds "$name: ${line#warning: }"; done < <(grep '^warning: ' "$log" | sort -u | tr '\t' ' ' || true)
}

heavy() {
    local app=.build/Sill.app verdict number
    cd "$tree"
    number="$(git rev-list --count HEAD)"
    if [ "$export" = 1 ]; then
        build "the iPhone and iPad app's Release archive, exported for App Store Connect ($number), not uploaded" ios Scripts/release-ios.sh --build-number "$number" || true
    else
        build "the iPhone and iPad app's Release archive ($number), not signed" ios Scripts/release-ios.sh --unsigned --build-number "$number" || true
    fi
    if [ "$keep" = 0 ]; then rm -rf .build/ios; fi
    if [ -z "${SILL_SIGN_IDENTITY:-}" ]; then
        note WARNING Builds "Sill for Mac was not built: set SILL_SIGN_IDENTITY and SILL_PROVISION_PROFILE as for a release"
        return
    fi
    if build "Sill for Mac, its zip and its disk image, signed, not notarized" mac env SILL_CAMERA_EXTENSION=1 SILL_UNIVERSAL=1 Scripts/release.sh --dry-run; then
        if codesign --verify --strict --deep "$app" 2>"$work/codesign"; then note ok Builds "codesign takes Sill.app and everything inside it"; else
            note BLOCKER Builds "codesign refuses Sill.app: $(head -1 "$work/codesign")"; fi
        # Not notarized, so Gatekeeper must refuse it, and for that reason alone.
        verdict="$(spctl -a -vv -t exec "$app" 2>&1 || true)"
        if grep -q '^source=Unnotarized Developer ID' <<<"$verdict"; then note ok Builds "Gatekeeper refuses Sill.app only because Apple hasn't notarized it yet"; else
            note BLOCKER Builds "Gatekeeper says of Sill.app: $(tr '\n\t' '  ' <<<"$verdict")"; fi
    fi
    if [ "$keep" = 0 ]; then
        # A bundle left lying about can become the Sill that macOS opens at login: out of its register, then gone.
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/$app" 2>/dev/null || true
        rm -rf "$app" .build/Sill-*.zip .build/Sill-*.dmg
    fi
}

cleanup() {
    if [ -n "$ref" ] && [ -d "$work/tree" ]; then git -C "$here" worktree remove --force "$work/tree" 2>/dev/null || true; fi
    if [ "$keep_logs" = 1 ]; then rm -rf "$work/tree"; else rm -rf "$work"; fi
}

here="$(cd "$(dirname "$0")/.." && pwd)"
version="" ref="" texts="" shots="" run=1 heavy=0 export=0 keep=0 keep_logs=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --version|--ref|--texts|--shots) [ "$#" -gt 1 ] || stop "$1 needs a value"; printf -v "${1#--}" '%s' "$2"; shift ;;
        --no-checks) run=0 ;;
        --heavy) heavy=1 ;;
        --export) export=1 ;;
        --keep) keep=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
[ "$export" = 0 ] || [ "$heavy" = 1 ] || stop "--export goes with --heavy"
[ -z "$ref" ] || [ "$heavy" = 0 ] || stop "--heavy builds the checkout it stands in: check the commit out, and leave --ref"
[ -z "$version" ] || [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "--version takes a version such as 0.8.0, not '$version'"
# Nothing here may reach Apple's notary, GitHub or a release: what they need is not passed on.
unset SILL_NOTARY_PROFILE SILL_RELEASE_REPO SILL_RELEASE_TAG GH_TOKEN GITHUB_TOKEN
# The profile this checkout signs with, for a tree that has none of its own (it is never in git).
if [ -z "${SILL_PROVISION_PROFILE:-}" ] && [ -f "$here/Packaging/embedded.provisionprofile" ]; then export SILL_PROVISION_PROFILE="$here/Packaging/embedded.provisionprofile"; fi

work="$(mktemp -d "${TMPDIR:-/tmp}/sill-rehearsal.XXXXXX")"
trap cleanup EXIT
found="$work/found"; : >"$found"
tree="$here"
if [ -n "$ref" ]; then
    tree="$work/tree"
    git -C "$here" worktree add --detach --quiet "$tree" "$ref" || stop "git has no $ref"
elif [ "$heavy" = 1 ] && [ -n "$(git -C "$here" status --porcelain)" ]; then
    stop "--heavy builds a commit, and this checkout has changes"
fi
case "$shots" in ""|/*) ;; *) shots="$PWD/$shots" ;; esac
if [ -f "$texts" ]; then case "$texts" in /*) ;; *) texts="$PWD/$texts" ;; esac; fi
if [ -n "$texts" ] && [ ! -f "$texts" ]; then
    git -C "$here" show "$texts" >"$work/texts.md" 2>/dev/null || stop "--texts: neither a file nor REF:PATH: $texts"
    texts="$work/texts.md"
fi
if [ "$run" = 1 ]; then run_checks; fi
if [ "$heavy" = 1 ]; then heavy || true; fi
title="Release rehearsal of ${ref:-this checkout} ($(git -C "$tree" log -1 --format='%h, %cd' --date=format:'%Y-%m-%d %H:%M'))${version:+ as $version}"
status=0
python3 "$here/Scripts/release-rehearsal/rehearse.py" "$tree" --mac --found "$found" --title "$title" \
    ${version:+--version "$version"} ${texts:+--texts "$texts"} ${shots:+--shots "$shots"} || status=$?
if [ "$keep_logs" = 1 ]; then echo "The builds' logs: $work"; fi
exit "$status"
