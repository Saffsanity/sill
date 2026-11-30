#!/bin/bash
# Makes the build of Sill for iPhone and iPad that goes to App Store Connect (TestFlight, then the
# App Store): a Release archive of iOSClient/Sill.xcodeproj, signed for App Store Connect and
# exported as an .ipa on this Mac, or uploaded.
#
#   Scripts/release-ios.sh                    archive, export and check .build/ios/export/Sill.ipa;
#                                             nothing goes to App Store Connect
#   Scripts/release-ios.sh --upload           the same, then the archive goes to App Store Connect,
#                                             where it becomes a TestFlight build
#   Scripts/release-ios.sh --bump --upload    first the next build number, committed alone: every
#                                             upload of a version after its first
#   Scripts/release-ios.sh --upload --api-key ~/keys/AuthKey_ABC123DEFG.p8 --api-issuer <issuer ID>
#                                             signs and uploads through an App Store Connect API key
#                                             instead of the Apple Account signed in to Xcode
#   Scripts/release-ios.sh --sign-at-export   archives without signing and lets the export sign: for
#                                             a Mac or runner with no development certificate (the
#                                             TestFlight workflow, with --api-key)
#   Scripts/release-ios.sh --unsigned         archive without signing, zip the app and check it: no
#                                             Apple Account, no certificate, nothing to install or
#                                             upload (the TestFlight workflow without its key)
#   Scripts/release-ios.sh --build-number N   any of the above with build number N for this run only,
#                                             given to xcodebuild, never written to the project: the
#                                             nightly's and the TestFlight workflow's commit count
#   Scripts/release-ios.sh --upload --api-key … --whats-new FILE
#                                             after the upload, waits for App Store Connect to process
#                                             the build and gives it FILE as What to Test
#                                             (Scripts/asc.swift)
#   Scripts/release-ios.sh --print-version    the version and build the next archive gets: 0.5 (1)
#   Scripts/release-ios.sh --privacy-report [archive]
#                                             what an archive's privacy manifests declare and which
#                                             required-reason APIs its binary uses; how to make
#                                             Xcode's privacy report
#
# Signing is Xcode's automatic signing on team 9B2KKVM937, as the project sets it. The archive is
# signed for development (Apple Development), as Product › Archive signs it; the export signs it
# again for App Store Connect with an Apple Distribution certificate and an App Store provisioning
# profile. -allowProvisioningUpdates lets xcodebuild make or renew those through the Apple Account
# in Xcode › Settings › Accounts, or through the API key. The first export (2026-09-26, this
# script's rehearsal) made a cloud-managed Apple Distribution certificate, whose private key stays
# with Apple (nothing went into the keychain), and the profile "iOS Team Store Provisioning
# Profile: me.saffer.sill"; later exports reuse both, and Xcode renews them. An archive made
# without signing exports the same way, with the same entitlements: --sign-at-export.
#
# Uploading needs the app's record in App Store Connect (docs/release-checklist.md, TestFlight) and
# a build number that version hasn't had: --bump. Uploading takes the Account Holder, Admin, App
# Manager or Developer role, but every export here signs, and signing through an API key
# (cloud-managed certificates) takes Admin: any other key, the notary key (Developer) included,
# gets "Cloud signing permission error".
#
# Nothing here stores a credential. The API key file stays where you keep it (outside the
# repository: the script refuses a key inside it) and only its path goes to xcodebuild; with the
# Apple Account, Xcode holds the sign-in, as it does for Product › Archive.
#
# Why each step:
# - Xcode 27.1 or a later Xcode 27, or nothing: App Store Connect takes builds made with a current
#   SDK only, the project, CI and Sill for Mac are all built with Xcode 27, and the app needs the iOS
#   27.1 SDK (`xcode_minimum`): its iPhone Duo layouts read the hinge and the fold through it, and an
#   app built with the 27.0 SDK runs on the Duo in a compatibility window (871×669, sideways only;
#   docs/iphone-duo-plan.md). The .ipa's app must say it was built with that SDK (DTPlatformVersion).
#   Raise `xcode_major` and `xcode_minimum` with them.
# - --build-number N goes to xcodebuild as CURRENT_PROJECT_VERSION=N, a build setting given on the
#   command line, which outranks the project's for that one run, so the archive, its app and the
#   .ipa say N while iOSClient/Sill.xcodeproj keeps its own number untouched. The nightly workflow
#   (.github/workflows/nightly.yml) and the TestFlight workflow pass the commit count (git rev-list
#   --count HEAD), as make-app.sh stamps Sill for Mac's build: it grows with every commit on main, so
#   no two builds of a version share it and nothing has to be committed (docs/release-checklist.md,
#   "Nightlies"). It doesn't go with --bump, which commits a number.
# - --whats-new FILE needs --upload and --api-key: App Store Connect's API, which sets What to Test,
#   takes the key, not the Apple Account in Xcode. The file is checked before anything is built (not
#   empty; App Store Connect keeps 4,000 characters, and Scripts/asc.swift cuts a longer one at a
#   line), and after the upload Scripts/asc.swift waits for the build to be processed (90 minutes at
#   most) and sets it.
# - --bump and --upload refuse a working tree with changes (a build that stays on this Mac only
#   gets a warning): --bump commits the new number alone, and an uploaded build then names exactly
#   one commit. New files count where the build takes files the project doesn't list: the asset
#   catalog in iOSClient, and the StreamProtocol package, which Xcode builds from the repository's
#   Package.swift with every Swift file in Sources/StreamProtocol. The export keeps the project's
#   number (manageAppVersionAndBuildNumber NO in Packaging/ExportOptions-appstore.plist), so App
#   Store Connect refuses a number it has seen instead of Xcode quietly picking another.
# - The archive and every xcodebuild step log to .build/ios/*.log; this prints one line per step
#   and, when one fails, its errors and what usually fixes them.
# - The exported .ipa is unpacked and checked before anything is uploaded: the version and build
#   the project says, the export compliance key (ITSAppUsesNonExemptEncryption NO, so no build
#   waits on Missing Compliance), the Local Network and camera strings, the privacy manifest, an
#   Apple Distribution signature, an App Store profile (no device list) and no get-task-allow.
# - The required-reason check reads the binary the way App Store Connect's upload check does
#   (ITMS-91053): C functions and constants it imports, Objective-C selectors it calls. It knows
#   Apple's list of those APIs, not every way to reach them, so it warns rather than refuses.
# - --upload exports a second time with destination "upload": xcodebuild uploads only from an
#   archive, so the .ipa checked above is its twin, made the same way from the same archive.
# - xcodebuild has no command for Xcode's privacy report (Xcode 27.0's xcodebuild -help has none;
#   the Organizer makes it), so --privacy-report prints what that report is made of and the way
#   to it.
set -euo pipefail

usage() {
    cat <<'USAGE'
usage: Scripts/release-ios.sh [--bump | --build-number N] [--upload] [--sign-at-export] [--api-key PATH --api-issuer ID [--api-key-id ID]] [--whats-new FILE] [-v]
       Scripts/release-ios.sh --unsigned [--build-number N]
       Scripts/release-ios.sh --print-version [--build-number N]
       Scripts/release-ios.sh --privacy-report [ARCHIVE]

  (no option)
      archives Sill for iPhone and iPad (Release, generic/platform=iOS) into .build/ios/Sill.xcarchive,
      exports it for App Store Connect into .build/ios/export/Sill.ipa and checks the .ipa.
      Nothing goes to App Store Connect.
  --upload
      then uploads the archive to App Store Connect, where it becomes a TestFlight build. It needs
      the app's record there (bundle ID me.saffer.sill) and a build number not uploaded before.
      Refuses when the working tree has changes.
  --bump
      first adds 1 to CURRENT_PROJECT_VERSION in iOSClient/Sill.xcodeproj and commits that alone
      ("iOS: build N of version V"). Refuses when the working tree has changes.
  --api-key PATH --api-issuer ID [--api-key-id ID]
      an App Store Connect API key (App Store Connect › Users and Access › Integrations › App Store
      Connect API) for signing and uploading, instead of the Apple Account in Xcode › Settings ›
      Accounts. PATH is the AuthKey_<Key ID>.p8 file, kept outside the repository; the Key ID
      comes from its name unless --api-key-id gives it. The key needs the Admin role: every
      export signs through it with a cloud-managed certificate, which no other role may.
  --sign-at-export
      archives without signing; the export signs (Apple Distribution, App Store profile) as it
      always does. For a Mac or runner without a development certificate, such as the TestFlight
      workflow's.
  --unsigned
      archives without signing and zips the app as .build/ios/export/Sill-unsigned.ipa, then
      checks it: no Apple Account or certificate needed, and the result can be neither installed
      nor uploaded. For CI without the API key.
  --build-number N
      builds with build number N (a whole number) for this run only: xcodebuild gets
      CURRENT_PROJECT_VERSION=N, and iOSClient/Sill.xcodeproj is never changed. The nightly and
      TestFlight workflows give the commit count (git rev-list --count HEAD). Not with --bump.
  --whats-new FILE
      with --upload and --api-key: once App Store Connect has processed the upload (Scripts/asc.swift
      waits up to 90 minutes), FILE becomes the build's What to Test in TestFlight. Checked before
      anything is built.
  --print-version
      prints the version and build the next archive gets, such as 0.5 (1), and exits.
  --privacy-report [ARCHIVE]
      prints what the privacy manifests in ARCHIVE (default .build/ios/Sill.xcarchive) declare and
      which required-reason APIs its binary uses, and how to make Xcode's privacy report (a PDF,
      made only by the Organizer).
  -v, --verbose
      also shows xcodebuild's own output (it always goes to .build/ios/*.log).

Every mode that builds refuses to start unless Xcode 27.1 or a later Xcode 27 is selected.
docs/release-checklist.md, "TestFlight", has the App Store Connect side.
USAGE
}

project=iOSClient/Sill.xcodeproj
pbxproj="$project/project.pbxproj"
scheme=Sill
bundle_id=me.saffer.sill
team=9B2KKVM937
xcode_major=27
xcode_minimum=27.1   # the iOS 27.1 SDK: the iPhone Duo's hinge and fold (docs/iphone-duo-plan.md)
export_options=Packaging/ExportOptions-appstore.plist
links=iOSClient/SillLinks.swift
out=.build/ios
archive="$out/Sill.xcarchive"
export_dir="$out/export"

verbose=0
auth=()          # xcodebuild's -authenticationKey* arguments, when an API key is given
overrides=()     # build settings given on xcodebuild's command line: CURRENT_PROJECT_VERSION with --build-number
build_given=""   # --build-number's N, for the messages
signer="the Apple Account in Xcode"   # who Xcode signs and uploads through, for the step lines
unpacked=""      # an .ipa's copy being checked; removed on exit
bumped=""        # the build --bump committed, for a failure's last line

say() { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }
cleanup() { if [ -n "$unpacked" ]; then rm -rf "$unpacked"; fi; }

# One value of a plist file, or a failure (PlistBuddy prints its complaints on stdout, so its output
# counts only when it succeeds). Keys may hold dots: PlistBuddy's separator is the colon.
plist_value() {
    /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null
}

# The selected Xcode as "<version> <build>", such as "27.0 27A266a", or nothing.
xcode_version() {
    xcodebuild -version 2>/dev/null \
        | awk '$1 == "Xcode" { v = $2 } $1 == "Build" && $2 == "version" { b = $3 } END { if (v != "") printf "%s %s\n", v, b }' \
        || true
}

# Whether the dotted version $1 is $2 or later, part by part as numbers ("27.10" is after "27.9";
# a missing part counts as 0, and anything after a part's digits is ignored).
version_at_least() {
    local IFS=. i x y
    local -a a b
    read -r -a a <<< "$1"
    read -r -a b <<< "$2"
    for i in 0 1 2; do
        x="${a[$i]:-0}"; y="${b[$i]:-0}"
        x="${x%%[!0-9]*}"; y="${y%%[!0-9]*}"
        x="${x:-0}"; y="${y:-0}"
        if [ "$((10#$x))" -gt "$((10#$y))" ]; then return 0; fi
        if [ "$((10#$x))" -lt "$((10#$y))" ]; then return 1; fi
    done
    return 0
}

# Why the selected Xcode can't make this build, or nothing.
xcode_problem() {
    local info version dir
    info="$(xcode_version)"
    version="${info%% *}"
    dir="${DEVELOPER_DIR:-$(xcode-select -p 2>/dev/null || echo nothing)}"
    if [ -z "$info" ]; then
        echo "xcodebuild doesn't answer (the developer directory is $dir). Select Xcode $xcode_minimum or later: sudo xcode-select -s /Applications/Xcode.app"
    elif [ "${version%%.*}" != "$xcode_major" ] || ! version_at_least "$version" "$xcode_minimum"; then
        echo "The selected Xcode is $version ($dir), and Sill for iPhone and iPad is built for App Store Connect with Xcode $xcode_minimum or a later Xcode $xcode_major (the iOS $xcode_minimum SDK, which the iPhone Duo's layouts need). Select it with sudo xcode-select -s /Applications/Xcode.app, or for one run: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer Scripts/release-ios.sh"
    fi
}

# Every value the project gives the build setting $1, one per line, without quotes: the Sill
# target's Debug and Release configurations set MARKETING_VERSION and CURRENT_PROJECT_VERSION.
setting_values() {
    sed -n -E "s/^[[:space:]]*$1 = \"?([^\";]*)\"?;[[:space:]]*\$/\1/p" "$pbxproj" | sort -u
}

# The one value of the build setting $1, or a message and a failure when there is none or the
# configurations disagree.
project_setting() {
    local key="$1" values
    values="$(setting_values "$key")"
    if [ -z "$values" ]; then
        echo "$pbxproj sets no $key." >&2
        return 1
    fi
    if [ "$(printf '%s\n' "$values" | wc -l | tr -d ' ')" != 1 ]; then
        echo "$pbxproj sets $key to $(printf '%s\n' "$values" | paste -s -d ',' - | sed 's/,/ and /g') in different configurations; give Debug and Release of the target Sill the same value (General › Identity)." >&2
        return 1
    fi
    printf '%s\n' "$values"
}

# What would make a build no commit's, as `git status --porcelain` lines: every change to a tracked
# file, and new files where the build takes files the project doesn't list. Xcode builds the
# StreamProtocol package from the repository's Package.swift, which compiles every Swift file in
# Sources/StreamProtocol, and the asset catalog in iOSClient takes every folder in it. New files
# elsewhere, such as design work, can't reach the build and don't count.
uncommitted_changes() {
    {
        git status --porcelain --untracked-files=no || true
        git status --porcelain --untracked-files=all -- iOSClient Sources/StreamProtocol Package.swift | grep '^??' || true
    } 2>/dev/null
}

# The changes a build would carry that no commit has. $1 says why they matter, and the run stops
# there (exit 2, nothing changed or built); without $1, for a build that stays on this Mac, only a
# warning.
check_committed() {
    local why="$1" changes
    changes="$(uncommitted_changes)"
    if [ -z "$changes" ]; then return 0; fi
    if [ -z "$why" ]; then
        warn "the working tree has uncommitted changes, so this build is not any commit's. Commit first (then --bump) for a build you can find again."
        return 0
    fi
    {
        echo "error: $why, and the working tree has changes:"
        printf '%s\n' "$changes" | sed 's/^/  /'
        echo "Commit or stash them first. Nothing was changed or built."
    } >&2
    exit 2
}

# --bump: CURRENT_PROJECT_VERSION + 1 in every configuration, committed alone, on a tree that
# check_committed found clean.
bump_build() {
    local version="$1" build="$2" next others
    if ! [[ "$build" =~ ^[0-9]+$ ]]; then
        fail "--bump adds 1 to a whole number, and CURRENT_PROJECT_VERSION is '$build'. Set the next number in Xcode (target Sill › General › Build) and commit it. Nothing was changed."
    fi
    next=$((10#$build + 1))
    sed -i '' -E "s/^([[:space:]]*CURRENT_PROJECT_VERSION = )\"?$build\"?;[[:space:]]*\$/\1$next;/" "$pbxproj"
    others="$(git status --porcelain --untracked-files=no | grep -v -F " $pbxproj" || true)"
    if [ "$(setting_values CURRENT_PROJECT_VERSION)" != "$next" ] || [ -n "$others" ]; then
        git checkout -- "$pbxproj"
        fail "the build number didn't change to $next everywhere in $pbxproj; it is back as it was."
    fi
    git commit -q -m "iOS: build $next of version $version" \
        -m "The next build for App Store Connect (Scripts/release-ios.sh --bump)." -- "$pbxproj"
    bumped="$next of $version ($(git rev-parse --short HEAD))"
    say "Build number $build → $next, committed as $(git rev-parse --short HEAD) (iOS: build $next of version $version)"
}

# --api-key and its companions into xcodebuild's -authenticationKey* arguments. Refuses a key
# inside the repository: a key there is one `git add -A` away from a commit.
use_api_key() {
    local key="$1" issuer="$2" key_id="$3" dir file root
    if [ -z "$issuer" ]; then fail "--api-key needs --api-issuer: the Issuer ID above the keys in App Store Connect › Users and Access › Integrations › App Store Connect API."; fi
    if [ ! -f "$key" ] || [ ! -r "$key" ]; then fail "--api-key: $key is not a file this user can read."; fi
    if ! grep -q -e '-----BEGIN PRIVATE KEY-----' "$key"; then fail "--api-key: $key is not an App Store Connect API key, the .p8 file that begins -----BEGIN PRIVATE KEY-----."; fi
    dir="$(cd "$(dirname "$key")" && pwd -P)"
    file="$(basename "$key")"
    root="$(pwd -P)"
    case "$dir/" in
        "$root/"*) fail "--api-key: $key is inside the repository. Keep it outside (not in Downloads either), where docs/release-checklist.md keeps the notary key; nothing here copies it." ;;
    esac
    if [ -z "$key_id" ]; then
        key_id="$(printf '%s' "$file" | sed -n -E 's/^AuthKey_([A-Za-z0-9]+)\.p8$/\1/p')"
        if [ -z "$key_id" ]; then fail "--api-key: $file isn't named AuthKey_<Key ID>.p8, as App Store Connect names it; give the Key ID with --api-key-id."; fi
    fi
    if ! [[ "$key_id" =~ ^[A-Za-z0-9]{8,16}$ ]]; then fail "--api-key-id: '$key_id' doesn't look like a Key ID (ten letters and digits, such as ABC123DEFG)."; fi
    if ! [[ "$issuer" =~ ^[0-9A-Fa-f-]{36}$ ]]; then fail "--api-issuer: '$issuer' doesn't look like an Issuer ID (a UUID, such as 69a6de70-…)."; fi
    auth=(-authenticationKeyPath "$dir/$file" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer")
    signer="the App Store Connect API key $key_id"
}

# Runs a command with its output in the log $1 (and on the terminal too with --verbose).
run_logged() {
    local log="$1"
    shift
    if [ "$verbose" = 1 ]; then
        "$@" 2>&1 | tee "$log"
    else
        "$@" >"$log" 2>&1
    fi
}

# The errors in an xcodebuild log, and what usually fixes the ones seen before, on stderr.
explain_failure() {
    local log="$1" what="$2" lines
    lines="$(grep -E '(^|[[:space:]])(error|fatal error):|\*\* [A-Z ]+ FAILED \*\*' "$log" \
        | grep -v 'failed with exit code 0' | sed -E 's/^[[:space:]]+//' | awk '!seen[$0]++' | head -20 || true)"
    {
        echo "error: $what failed. Its errors, from $log:"
        if [ -n "$lines" ]; then printf '%s\n' "$lines" | sed 's/^/  /'; else tail -n 15 "$log" | sed 's/^/  /'; fi
        if grep -q -i -E 'No Accounts|No account for team|Sign in with your Apple ID|requires a development team|No signing certificate|No profiles for|No provisioning profile' "$log"; then
            echo "Xcode has no way to sign for team $team here: add its Apple Account in Xcode › Settings › Accounts (it makes and renews the certificates and profiles), or give --api-key and --api-issuer."
        fi
        if grep -q -i 'Cloud signing permission error' "$log"; then
            if [ "$signer" = "the Apple Account in Xcode" ]; then
                echo "The Apple Account in Xcode may not sign with a cloud-managed distribution certificate: that takes Account Holder or Admin, or the permission Access to Cloud Managed Distribution Certificate (App Store Connect › Users and Access)."
            else
                echo "The API key may not use cloud-managed distribution certificates: signing through a key needs one with the Admin role (App Store Connect › Users and Access › Integrations)."
            fi
        fi
        if grep -q -i -E 'App Store Connect access|not a member of|Unable to authenticate' "$log"; then
            echo "The account or key can't reach App Store Connect for team $team: check the Apple Account in Xcode › Settings › Accounts (signed in, a role that may upload), or the API key and its role."
        fi
        if grep -q -i 'session has expired' "$log"; then
            echo "Xcode's sign-in to the Apple Account has expired: open Xcode › Settings › Accounts (sign in again if it asks), then run this again."
        fi
        if grep -q -i 'No suitable application records' "$log"; then
            echo "App Store Connect has no app with the bundle ID $bundle_id yet: create its record (docs/release-checklist.md, TestFlight, step 1), then run this again."
        fi
        if grep -q -i -E 'Redundant Binary Upload|must be higher than the previously uploaded|already uploaded a build' "$log"; then
            if [ -n "$build_given" ]; then
                echo "App Store Connect already has build $build_given of this version: --build-number gave it, and a nightly's is the commit count, so this commit was uploaded before. Build a later commit, or give another number."
            else
                echo "App Store Connect already has this build number for this version: run again with --bump."
            fi
        elif [ -n "$bumped" ]; then
            echo "--bump already committed build $bumped: once this is fixed, run this again without --bump."
        fi
    } >&2
}

# The export compliance key, the Local Network and camera strings, the privacy manifest, the bundle
# ID, version and build, in the app bundle $1: fails on anything App Store Connect or TestFlight
# would hold against it, and prints a summary line unless $4 is 1.
check_app() {
    local app="$1" version="$2" build="$3" quiet="${4:-0}" plist="$1/Info.plist" value
    value="$(plist_value CFBundleIdentifier "$plist")" || value=""
    [ "$value" = "$bundle_id" ] || fail "$app has the bundle ID '$value', not $bundle_id."
    value="$(plist_value CFBundleShortVersionString "$plist")" || value=""
    [ "$value" = "$version" ] || fail "$app is version '$value', but the project says $version."
    value="$(plist_value CFBundleVersion "$plist")" || value=""
    [ "$value" = "$build" ] || fail "$app is build '$value', but the project says $build."
    value="$(plist_value ITSAppUsesNonExemptEncryption "$plist")" || value="missing"
    [ "$value" = false ] || fail "$app's ITSAppUsesNonExemptEncryption is $value, not NO: every build would wait on Missing Compliance (iOSClient/Info.plist; docs/app-store-metadata.md §6)."
    plist_value NSLocalNetworkUsageDescription "$plist" >/dev/null || fail "$app has no NSLocalNetworkUsageDescription: iOS would never ask for Local Network access."
    value="$(plist_value NSBonjourServices "$plist")" || value=""
    grep -F '_sill._tcp' >/dev/null <<<"$value" || fail "$app's NSBonjourServices lacks _sill._tcp: the device would find no Mac."
    plist_value NSCameraUsageDescription "$plist" >/dev/null || fail "$app has no NSCameraUsageDescription: Add a Mac…'s scanner would crash it."
    [ -f "$app/PrivacyInfo.xcprivacy" ] || fail "$app has no PrivacyInfo.xcprivacy: App Store Connect refuses an upload whose required-reason APIs aren't declared (ITMS-91053)."
    plutil -lint -s "$app/PrivacyInfo.xcprivacy" || fail "$app/PrivacyInfo.xcprivacy is not a valid property list."
    value="$(plist_value DTPlatformVersion "$plist")" || value=""
    [ -n "$value" ] && version_at_least "$value" "$xcode_minimum" \
        || fail "$app was built with the iOS ${value:-(unknown)} SDK, and the iPhone Duo's layouts need the iOS $xcode_minimum SDK (Xcode $xcode_minimum; docs/iphone-duo-plan.md)."
    if [ "$quiet" = 0 ]; then
        say "Checked its Sill.app: $version ($build), $bundle_id, the iOS $value SDK, ITSAppUsesNonExemptEncryption NO, the Local Network, Bonjour (_sill._tcp) and camera entries, PrivacyInfo.xcprivacy"
    fi
}

# Apple's required-reason APIs as a binary shows them, "<category> <symbol|selector> <name>":
# C functions and constants the binary imports, Objective-C selectors it calls. From Apple's
# "Describing use of required reason API"; a Swift property such as ProcessInfo.systemUptime or
# UserDefaults.standard reaches the binary as its selector or class. getattrlist and its kin are on
# both the file timestamp and the disk space lists: either declaration covers them.
required_reason_apis() {
    cat <<'LIST'
FileTimestamp symbol stat
FileTimestamp symbol fstat
FileTimestamp symbol fstatat
FileTimestamp symbol lstat
FileTimestamp symbol getattrlistbulk
FileTimestamp symbol NSFileCreationDate
FileTimestamp symbol NSFileModificationDate
FileTimestamp symbol NSURLCreationDateKey
FileTimestamp symbol NSURLContentModificationDateKey
FileTimestamp selector fileCreationDate
FileTimestamp selector fileModificationDate
FileTimestamp|DiskSpace symbol getattrlist
FileTimestamp|DiskSpace symbol fgetattrlist
FileTimestamp|DiskSpace symbol getattrlistat
SystemBootTime symbol mach_absolute_time
SystemBootTime selector systemUptime
DiskSpace symbol statfs
DiskSpace symbol statvfs
DiskSpace symbol fstatfs
DiskSpace symbol fstatvfs
DiskSpace symbol NSFileSystemFreeSize
DiskSpace symbol NSFileSystemSize
DiskSpace symbol NSURLVolumeAvailableCapacityKey
DiskSpace symbol NSURLVolumeAvailableCapacityForImportantUsageKey
DiskSpace symbol NSURLVolumeAvailableCapacityForOpportunisticUsageKey
DiskSpace symbol NSURLVolumeTotalCapacityKey
ActiveKeyboards selector activeInputModes
UserDefaults symbol OBJC_CLASS_$_NSUserDefaults
UserDefaults selector standardUserDefaults
LIST
}

# The required-reason API categories the privacy manifests in $1 (a folder) declare, one per line,
# such as UserDefaults.
declared_categories() {
    local manifest i type
    find "$1" -name PrivacyInfo.xcprivacy -type f 2>/dev/null | while IFS= read -r manifest; do
        i=0
        while type="$(plutil -extract "NSPrivacyAccessedAPITypes.$i.NSPrivacyAccessedAPIType" raw -o - "$manifest" 2>/dev/null)"; do
            printf '%s\n' "${type#NSPrivacyAccessedAPICategory}"
            i=$((i + 1))
        done
    done | sort -u
}

# Which required-reason APIs the app's binary uses, against what its manifests declare: one line,
# and a warning naming each API that no manifest declares.
check_required_reasons() {
    local app="$1" bin appex appex_bin symbols selectors declared categories kind name shown used="" missing="" alternative covered
    bin="$app/$(plist_value CFBundleExecutable "$app/Info.plist" || echo Sill)"
    symbols="$(nm -u "$bin" 2>/dev/null | sed 's/^_//' || true)"
    selectors="$(otool -v -s __TEXT __objc_methname "$bin" 2>/dev/null | tr -s ' \t' '\n\n' || true)"
    for appex in "$app"/PlugIns/*.appex; do
        [ -d "$appex" ] || continue
        appex_bin="$appex/$(plist_value CFBundleExecutable "$appex/Info.plist" || basename "$appex" .appex)"
        [ -f "$appex_bin" ] || continue
        symbols="$symbols"$'\n'"$(nm -u "$appex_bin" 2>/dev/null | sed 's/^_//' || true)"
        selectors="$selectors"$'\n'"$(otool -v -s __TEXT __objc_methname "$appex_bin" 2>/dev/null | tr -s ' \t' '\n\n' || true)"
    done
    declared="$(declared_categories "$app")"
    while read -r categories kind name; do
        # Here-strings, not pipes: under pipefail, grep -q leaving early could fail the pipe.
        if [ "$kind" = symbol ]; then
            grep -x -F -e "$name" >/dev/null <<<"$symbols" || continue
        else
            grep -x -F -e "$name" >/dev/null <<<"$selectors" || continue
        fi
        shown="${name#OBJC_CLASS_\$_}"
        used="$used${categories//|/ or }"$'\t'"$shown"$'\n'
        covered=0
        for alternative in ${categories//|/ }; do
            if grep -x -F -e "$alternative" >/dev/null <<<"$declared"; then covered=1; fi
        done
        if [ "$covered" = 0 ]; then missing="$missing ${categories//|/ or } ($shown)"; fi
    done < <(required_reason_apis)
    if [ -z "$used" ]; then
        say "Required-reason APIs: the binary uses none of Apple's list"
    else
        say "Required-reason APIs in the binary: $(printf '%s' "$used" | awk -F '\t' 'NF == 2 { if (!($1 in n)) order[++k] = $1; n[$1] = n[$1] (n[$1] == "" ? "" : ", ") $2 } END { for (i = 1; i <= k; i++) printf "%s%s (%s)", (i > 1 ? "; " : ""), order[i], n[order[i]] }'); declared: $(printf '%s\n' "$declared" | paste -s -d ',' - | sed -e 's/,/, /g' -e 's/^$/none/')"
    fi
    if [ -n "$missing" ]; then
        warn "the binary uses required-reason APIs that no privacy manifest declares:$missing. App Store Connect refuses such an upload (ITMS-91053): add each category and its reason to iOSClient/PrivacyInfo.xcprivacy (docs/app-store-metadata.md §4 and the privacy manifest's note in docs/LAYOUT.md)."
    fi
}

# One privacy manifest in words.
describe_manifest() {
    local manifest="$1" base="$2" tracking domains collected i type reasons j reason list=""
    tracking="$(plutil -extract NSPrivacyTracking raw -o - "$manifest" 2>/dev/null || echo 'not set')"
    domains="$(plutil -extract NSPrivacyTrackingDomains raw -o - "$manifest" 2>/dev/null || echo 0)"
    collected="$(plutil -extract NSPrivacyCollectedDataTypes raw -o - "$manifest" 2>/dev/null || echo 0)"
    echo "  ${manifest#"$base"/}"
    echo "    tracking: $tracking; tracking domains: $domains; collected data types: $collected"
    i=0
    while type="$(plutil -extract "NSPrivacyCollectedDataTypes.$i.NSPrivacyCollectedDataType" raw -o - "$manifest" 2>/dev/null)"; do
        echo "    collects ${type#NSPrivacyCollectedDataType}"
        i=$((i + 1))
    done
    i=0
    while type="$(plutil -extract "NSPrivacyAccessedAPITypes.$i.NSPrivacyAccessedAPIType" raw -o - "$manifest" 2>/dev/null)"; do
        reasons=""
        j=0
        while reason="$(plutil -extract "NSPrivacyAccessedAPITypes.$i.NSPrivacyAccessedAPITypeReasons.$j" raw -o - "$manifest" 2>/dev/null)"; do
            reasons="$reasons${reasons:+, }$reason"
            j=$((j + 1))
        done
        list="$list${list:+; }${type#NSPrivacyAccessedAPICategory} (${reasons:-no reason})"
        i=$((i + 1))
    done
    echo "    required-reason APIs: ${list:-none}"
}

# --privacy-report: the archive's manifests, its binary's required-reason APIs, and the way to the
# report itself, which only the Organizer makes.
privacy_report() {
    local target="$1" app candidate manifests info
    [ -d "$target" ] || fail "no archive at $target: make one with Scripts/release-ios.sh (or give an archive's path)."
    app=""
    for candidate in "$target"/Products/Applications/*.app; do
        if [ -d "$candidate" ]; then app="$candidate"; break; fi
    done
    [ -n "$app" ] || fail "$target holds no app under Products/Applications."
    manifests="$(find "$target/Products" -name PrivacyInfo.xcprivacy -type f | sort)"
    say "Privacy manifests in $target (what Xcode's privacy report gathers)"
    if [ -z "$manifests" ]; then
        echo "  none: App Store Connect refuses an upload whose required-reason APIs aren't declared (ITMS-91053)"
    else
        printf '%s\n' "$manifests" | while IFS= read -r manifest; do describe_manifest "$manifest" "$target/Products/Applications"; done
    fi
    check_required_reasons "$app"
    info="$(xcode_version)"
    cat <<REPORT

xcodebuild makes no privacy report: Xcode ${info:+${info%% *} }has no command or option for it (xcodebuild -help);
only the Organizer does. To make the PDF:
  1. open $target      (Xcode shows it in Window › Organizer › Archives)
  2. Control-click the archive › Generate Privacy Report, and save the PDF.
The report lists the same manifests. What they say must agree with App Store Connect's App Privacy
answers (Data Not Collected) and the privacy policy: docs/app-store-metadata.md §4.
REPORT
}

# The exported .ipa, unpacked: an Apple Distribution signature, the app's own identifier, no
# get-task-allow and an App Store profile (all four judged, then every problem named), then
# check_app and the required-reason check. Prints one line with the size, signer and profile.
check_ipa() {
    local ipa="$1" version="$2" build="$3" app details authority entitlements profile name kind expires size value problems=""
    unpacked="$(mktemp -d "${TMPDIR:-/tmp}/sill-ipa.XXXXXX")"
    ditto -x -k "$ipa" "$unpacked"
    app="$unpacked/Payload/Sill.app"
    [ -d "$app" ] || fail "$ipa holds no Payload/Sill.app."
    codesign --verify --strict --deep "$app" || fail "codesign can't verify the app in $ipa."
    details="$(codesign -dvv "$app" 2>&1)"
    authority="$(awk '/^Authority=/ { print substr($0, 11); exit }' <<<"$details")"
    case "$authority" in
        "Apple Distribution: "*|"iPhone Distribution: "*) ;;
        *) problems="$problems"$'\n'"it is signed by '${authority:-nobody}', not an Apple Distribution certificate" ;;
    esac
    entitlements="$unpacked/entitlements.plist"
    codesign -d --entitlements - --xml "$app" >"$entitlements" 2>/dev/null || fail "codesign can't read the entitlements of the app in $ipa."
    value="$(plist_value get-task-allow "$entitlements")" || value=false
    if [ "$value" != false ]; then problems="$problems"$'\n'"it carries get-task-allow, which App Store Connect refuses (a development signature)"; fi
    value="$(plist_value application-identifier "$entitlements")" || value=""
    if [ "$value" != "$team.$bundle_id" ]; then problems="$problems"$'\n'"it is signed as '$value', not $team.$bundle_id"; fi
    profile="$unpacked/profile.plist"
    if [ ! -f "$app/embedded.mobileprovision" ]; then
        name="none"; kind="missing"
        problems="$problems"$'\n'"it has no embedded.mobileprovision"
    elif ! security cms -D -i "$app/embedded.mobileprovision" >"$profile" 2>/dev/null; then
        name="unreadable"; kind="unreadable"
        problems="$problems"$'\n'"security can't read its provisioning profile"
    else
        name="$(plist_value Name "$profile")" || name="?"
        if plist_value ProvisionsAllDevices "$profile" >/dev/null; then
            kind="In-House"
        elif plist_value ProvisionedDevices "$profile" >/dev/null; then
            kind="with a device list (development or ad hoc)"
        else
            kind="App Store"
        fi
        if [ "$kind" != "App Store" ]; then problems="$problems"$'\n'"its profile '$name' is $kind, not an App Store profile"; fi
    fi
    if [ -n "$problems" ]; then
        {
            echo "error: $ipa is not a build App Store Connect takes:"
            printf '%s\n' "${problems#$'\n'}" | sed 's/^/  - /'
            echo "Nothing was uploaded."
        } >&2
        exit 1
    fi
    expires="$(plutil -extract ExpirationDate raw -o - "$profile" 2>/dev/null | cut -c 1-10)" || expires="?"
    size="$(stat -f %z "$ipa" | awk '{ printf "%.1f MB", $1 / 1000000 }')"
    say "Exported $ipa ($size), signed by $authority, App Store profile \"$name\" (until $expires)"
    check_app "$app" "$version" "$build"
    check_required_reasons "$app"
    rm -rf "$unpacked"
    unpacked=""
}

# The Release archive for generic/platform=iOS: signed for development by Xcode's automatic signing
# ($1 = 1), as Product › Archive signs it, or not signed at all ($1 = 0), which needs no
# development certificate or profile: the export signs either the same way (--sign-at-export,
# --unsigned). Checks the archive's version and build and its app, then says $4.
make_archive() {
    local signed="$1" version="$2" build="$3" what="$4" archived_version archived_build identity
    if [ "$signed" = 1 ]; then
        say "Archiving (Release, generic/platform=iOS) into $archive with automatic signing through $signer (log: $out/archive.log)"
        run_logged "$out/archive.log" xcodebuild -project "$project" -scheme "$scheme" -destination 'generic/platform=iOS' \
            -configuration Release -archivePath "$archive" archive -allowProvisioningUpdates ${auth[@]+"${auth[@]}"} \
            ${overrides[@]+"${overrides[@]}"} \
            || { explain_failure "$out/archive.log" "The archive"; exit 1; }
    else
        say "Archiving without signing (Release, generic/platform=iOS) into $archive (log: $out/archive.log)"
        run_logged "$out/archive.log" xcodebuild -project "$project" -scheme "$scheme" -destination 'generic/platform=iOS' \
            -configuration Release -archivePath "$archive" archive CODE_SIGNING_ALLOWED=NO ${overrides[@]+"${overrides[@]}"} \
            || { explain_failure "$out/archive.log" "The archive"; exit 1; }
    fi
    archived_version="$(plist_value ApplicationProperties:CFBundleShortVersionString "$archive/Info.plist")" || archived_version="?"
    archived_build="$(plist_value ApplicationProperties:CFBundleVersion "$archive/Info.plist")" || archived_build="?"
    if [ "$archived_version ($archived_build)" != "$version ($build)" ]; then
        fail "the archive is $archived_version ($archived_build), but the project says $version ($build)."
    fi
    check_app "$archive/Products/Applications/Sill.app" "$version" "$build" 1
    identity="$(plist_value ApplicationProperties:SigningIdentity "$archive/Info.plist")" || identity=""
    if [ "$signed" = 1 ] && [ -n "$identity" ]; then
        say "Archived $archived_version ($archived_build), signed by $identity for now; the export signs it for App Store Connect"
    else
        say "Archived $archived_version ($archived_build), $what"
    fi
}

# SillLinks.appStoreText, the link under a Mac's update notice: the placeholder only warns (no link
# shows), and anything else must be an App Store address, such as
# https://apps.apple.com/app/id6712345678: the app would show a mistyped one as a link to nowhere.
check_app_store_address() {
    local text pattern='^https://apps\.apple\.com/([a-z]{2}/)?app/([^/]+/)?id[0-9]+$'
    text="$(sed -n -E 's/^[[:space:]]*static let appStoreText = "([^"]*)".*$/\1/p' "$links" | head -1)"
    if [ "$text" = APP_STORE_URL_PLACEHOLDER ]; then
        warn "$links still says APP_STORE_URL_PLACEHOLDER, so a Mac's update notice shows no App Store link in this build. Once the App Store Connect record exists, put its address there (docs/release-checklist.md, TestFlight §2)."
    elif [ -z "$text" ]; then
        warn "$links has no appStoreText line this script can read, so the App Store address went unchecked."
    elif ! [[ "$text" =~ $pattern ]]; then
        echo "error: $links gives appStoreText \"$text\", which is not an App Store address such as https://apps.apple.com/app/id6712345678 (the Apple ID is in App Store Connect › App Information; docs/release-checklist.md, TestFlight §2). Nothing was built." >&2
        exit 2
    fi
}

main() {
    local bump=0 upload=0 unsigned=0 sign_at_export=0 print_version=0 report=0 report_archive="" api_key="" api_issuer="" api_key_id=""
    local build_number="" whats_new=""
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --bump) bump=1 ;;
            --upload) upload=1 ;;
            --unsigned) unsigned=1 ;;
            --sign-at-export) sign_at_export=1 ;;
            --print-version) print_version=1 ;;
            --privacy-report)
                report=1
                if [ "$#" -gt 1 ] && [ "${2#-}" = "$2" ]; then report_archive="$2"; shift; fi ;;
            --api-key) [ "$#" -gt 1 ] || { usage >&2; exit 2; }; api_key="$2"; shift ;;
            --api-key=*) api_key="${1#*=}" ;;
            --api-issuer) [ "$#" -gt 1 ] || { usage >&2; exit 2; }; api_issuer="$2"; shift ;;
            --api-issuer=*) api_issuer="${1#*=}" ;;
            --api-key-id) [ "$#" -gt 1 ] || { usage >&2; exit 2; }; api_key_id="$2"; shift ;;
            --api-key-id=*) api_key_id="${1#*=}" ;;
            --build-number) [ "$#" -gt 1 ] || { usage >&2; exit 2; }; build_number="$2"; shift ;;
            --build-number=*) build_number="${1#*=}" ;;
            --whats-new) [ "$#" -gt 1 ] || { usage >&2; exit 2; }; whats_new="$2"; shift ;;
            --whats-new=*) whats_new="${1#*=}" ;;
            -v|--verbose) verbose=1 ;;
            -h|--help) usage; exit 0 ;;
            *) usage >&2; exit 2 ;;
        esac
        shift
    done
    # A path given relative to where this runs from, before moving to the repository's root.
    case "$api_key" in ""|/*) ;; *) api_key="$PWD/$api_key" ;; esac
    case "$report_archive" in ""|/*) ;; *) report_archive="$PWD/$report_archive" ;; esac
    case "$whats_new" in ""|/*) ;; *) whats_new="$PWD/$whats_new" ;; esac
    cd "$(dirname "${BASH_SOURCE[0]}")/.."

    if [ "$unsigned" = 1 ] && { [ "$upload" = 1 ] || [ "$bump" = 1 ] || [ "$sign_at_export" = 1 ] || [ -n "$api_key" ]; }; then
        echo "error: --unsigned makes a build that can't be uploaded; it takes no --upload, --bump, --sign-at-export or --api-key." >&2
        exit 2
    fi
    if [ -n "$api_issuer$api_key_id" ] && [ -z "$api_key" ]; then
        echo "error: --api-issuer and --api-key-id go with --api-key." >&2
        exit 2
    fi
    if [ -n "$build_number" ]; then
        if ! [[ "$build_number" =~ ^[1-9][0-9]{0,8}$ ]]; then
            echo "error: --build-number takes a whole number from 1 (a nightly's is the commit count, git rev-list --count HEAD), not '$build_number'." >&2
            exit 2
        fi
        if [ "$bump" = 1 ]; then
            echo "error: --bump commits the next build number and --build-number gives one for this run only: not both." >&2
            exit 2
        fi
    fi
    if [ -n "$whats_new" ]; then
        if [ "$upload" = 0 ] || [ -z "$api_key" ]; then
            echo "error: --whats-new goes with --upload and --api-key: App Store Connect's API, which sets What to Test, takes the key." >&2
            exit 2
        fi
        if [ ! -f "$whats_new" ] || [ ! -r "$whats_new" ] || ! grep -q '[^[:space:]]' "$whats_new"; then
            echo "error: --whats-new: $whats_new is not a readable file with text in it." >&2
            exit 2
        fi
    fi

    local version build problem
    version="$(project_setting MARKETING_VERSION)" || exit 2
    build="$(project_setting CURRENT_PROJECT_VERSION)" || exit 2
    local project_build="$build"
    if [ -n "$build_number" ]; then
        build="$build_number"
        build_given="$build_number"
        overrides=(CURRENT_PROJECT_VERSION="$build_number")
    fi
    if [ "$print_version" = 1 ]; then
        echo "$version ($build)"
        exit 0
    fi
    if [ "$report" = 1 ]; then
        privacy_report "${report_archive:-$archive}"
        exit 0
    fi

    problem="$(xcode_problem)"
    if [ -n "$problem" ]; then
        echo "error: $problem Nothing was built." >&2
        exit 2
    fi
    if [ -n "$api_key" ]; then use_api_key "$api_key" "$api_issuer" "$api_key_id"; fi
    if [ "$bump" = 1 ]; then
        check_committed "--bump commits the new build number alone"
    elif [ "$upload" = 1 ]; then
        check_committed "--upload sends App Store Connect only a build of a commit"
    else
        check_committed ""
    fi
    check_app_store_address
    trap cleanup EXIT

    if [ "$bump" = 1 ]; then
        bump_build "$version" "$build"
        build="$(project_setting CURRENT_PROJECT_VERSION)"
    fi

    local info
    info="$(xcode_version)"
    say "Sill for iPhone and iPad $version ($build), $bundle_id, team $team, Xcode ${info%% *} (${info#* })${build_given:+; build $build_given given with --build-number, for this run only (the project says $project_build)}"
    mkdir -p "$out"
    rm -rf "$archive"

    if [ "$unsigned" = 1 ]; then
        make_archive 0 "$version" "$build" "not signed"
        local app="$archive/Products/Applications/Sill.app" ipa="$export_dir/Sill-unsigned.ipa" stage
        check_app "$app" "$version" "$build"
        check_required_reasons "$app"
        rm -rf "$export_dir"
        mkdir -p "$export_dir"
        stage="$(mktemp -d "${TMPDIR:-/tmp}/sill-payload.XXXXXX")"
        mkdir "$stage/Payload"
        ditto "$app" "$stage/Payload/Sill.app"
        (cd "$stage" && ditto -c -k --keepParent Payload payload.zip)
        mv "$stage/payload.zip" "$ipa"
        rm -rf "$stage"
        say "Zipped $ipa ($(stat -f %z "$ipa" | awk '{ printf "%.1f MB", $1 / 1000000 }')): not signed, so it can be neither installed nor uploaded; for looking inside"
        exit 0
    fi

    if [ "$sign_at_export" = 1 ]; then
        make_archive 0 "$version" "$build" "not signed; the export signs it for App Store Connect"
    else
        make_archive 1 "$version" "$build" "signed for development for now; the export signs it for App Store Connect"
    fi

    say "Exporting for App Store Connect ($export_options, destination export) into $export_dir (log: $out/export.log)"
    rm -rf "$export_dir"
    run_logged "$out/export.log" xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_dir" \
        -exportOptionsPlist "$export_options" -allowProvisioningUpdates ${auth[@]+"${auth[@]}"} \
        || { explain_failure "$out/export.log" "The export"; exit 1; }
    [ -f "$export_dir/Sill.ipa" ] || fail "the export succeeded but left no $export_dir/Sill.ipa (see $out/export.log)."
    check_ipa "$export_dir/Sill.ipa" "$version" "$build"

    if [ "$upload" = 0 ]; then
        cat <<NEXT

Sill $version ($build) is exported, signed for App Store Connect: $export_dir/Sill.ipa. Nothing was uploaded.
To send it to TestFlight: Scripts/release-ios.sh --upload (it archives again). Once App Store Connect
has a build $build of $version, the next upload needs --bump.
NEXT
        exit 0
    fi

    local options="$out/ExportOptions-upload.plist"
    cp "$export_options" "$options"
    /usr/libexec/PlistBuddy -c 'Set :destination upload' "$options"
    say "Uploading Sill $version ($build) to App Store Connect with $signer (log: $out/upload.log)"
    rm -rf "$out/upload"
    run_logged "$out/upload.log" xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/upload" \
        -exportOptionsPlist "$options" -allowProvisioningUpdates ${auth[@]+"${auth[@]}"} \
        || { explain_failure "$out/upload.log" "The upload"; exit 1; }
    say "Uploaded Sill $version ($build). App Store Connect processes it (usually 5 to 30 minutes, then an email), and it shows under TestFlight"
    if [ -n "$whats_new" ]; then
        set_whats_new "$version" "$build" "$whats_new"
    fi
    if [ -n "$build_given" ]; then
        cat <<NEXT

Next (docs/release-checklist.md, TestFlight and Nightlies): internal testers get it once processed; an
external group's first build goes through Beta App Review. Build $build_given came from --build-number
for this run only: the project still says $project_build.
NEXT
    else
        cat <<NEXT

Next (docs/release-checklist.md, TestFlight): internal testers get it once processed; an external
group's first build goes through Beta App Review. The next upload of $version needs --bump.
NEXT
    fi
}

# --whats-new: Scripts/asc.swift, compiled once into .build/asc (again when the source is newer),
# waits for App Store Connect to process the upload and sets its What to Test, through the same key
# as the upload (auth: -authenticationKeyPath P -authenticationKeyID K -authenticationKeyIssuerID I).
set_whats_new() {
    local version="$1" build="$2" file="$3" tool=.build/asc/asc
    if [ ! -x "$tool" ] || [ Scripts/asc.swift -nt "$tool" ]; then
        mkdir -p .build/asc
        xcrun swiftc -O -o "$tool" Scripts/asc.swift >"$out/asc-build.log" 2>&1 \
            || { tail -n 20 "$out/asc-build.log" >&2; fail "uploaded, but Scripts/asc.swift didn't compile, so What to Test was not set: give it in TestFlight › the build › Test Details."; }
    fi
    say "Waiting for App Store Connect to process $version ($build), then setting What to Test from $file (Scripts/asc.swift)"
    "$tool" whats-new --key-file "${auth[1]}" --key-id "${auth[3]}" --issuer "${auth[5]}" \
        --version "$version" --build "$build" --whats-new "$file" \
        || fail "uploaded, but What to Test was not set (Scripts/asc.swift's message is above): give it in TestFlight › the build › Test Details."
}

# Sourced (to test its functions), the script only defines them.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
