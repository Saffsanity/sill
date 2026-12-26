#!/bin/bash
# Makes the Sill.app people download: built and signed with Developer ID, notarized by Apple, the
# ticket stapled, in a disk image and in a zip, each checked the way Gatekeeper will check it on
# someone else's Mac.
#
#   SILL_CAMERA_EXTENSION=1 SILL_SIGN_IDENTITY='Developer ID Application: … (9B2KKVM937)' SILL_NOTARY_PROFILE=sill-notary \
#     Scripts/release.sh             build, zip, notarize, staple, zip again, verify; then the disk
#                                    image of the stapled app, signed, notarized, stapled, verified
#   Scripts/release.sh --dry-run     the same checks, build, first zip and a disk image signed with
#                                    the same identity, then stops before notarytool and prints what
#                                    a real run would do next
#   Scripts/release.sh --publish     everything, then a GitHub Release (tag v<version>) with the
#                                    assets Sill.dmg, Sill.dmg.sha256, Sill.zip and Sill.zip.sha256,
#                                    fixed names the site's download page links (needs gh, signed
#                                    in, and the tag pushed: origin's v<version> must name HEAD)
#   SILL_RELEASE_TAG=v0.3.0 Scripts/release.sh --check-tag
#                                    only checks the tag against Packaging/Info.plist, then exits
#   Scripts/release.sh --nightly [--dry-run | --publish]
#                                    a nightly of main's head (.github/workflows/nightly.yml): built,
#                                    signed, notarized, stapled and checked exactly as a release, but
#                                    untagged, its files named Sill-nightly-<yyyymmdd>-<sha7>.dmg and
#                                    .zip; --publish puts them on the rolling pre-release "nightly"
#                                    (made when missing, the seven newest nightlies kept, its notes the
#                                    pull requests merged since the last release and its commit's sha)
#
# SILL_RELEASE_TAG, when set, is the tag this release is for: it must be v<CFBundleShortVersionString>
# of Packaging/Info.plist (the release this run creates), and when the tag is here, the commit being
# built. The release workflow (.github/workflows/release.yml) sets it to the tag that started it and
# runs --publish on a GitHub runner; docs/release-checklist.md, "Releasing from GitHub Actions".
#
# SILL_SIGN_IDENTITY names a Developer ID Application identity in your keychain: its name, part of
# it, or its SHA-1 hash, as for make-app.sh. SILL_NOTARY_PROFILE is the profile name you gave
# `xcrun notarytool store-credentials` (a dry run only warns when it is missing).
# docs/release-checklist.md says how to get both, and what to do with the zip.
#
# --publish makes the release in SILL_RELEASE_REPO, by default Saffsanity/sill: the one repository
# whose releases every Sill.app's update check reads (Sources/SillMenuBar/UpdatePolicy.swift,
# `feed`). A release anywhere else can be downloaded, but no Sill.app offers it, and the script
# warns before it builds and again as it publishes.
#
# A nightly (--nightly; docs/release-checklist.md, "Nightlies") skips only what makes a release a
# release: the tag rule (main's head carries the next release's version untagged; make-app.sh gets
# SILL_RELEASE_NIGHTLY=1) and the GitHub Release v<version>. Its files carry the night's date (UTC,
# or SILL_NIGHTLY_DATE=YYYYMMDD) and the commit, and --publish updates the pre-release with the tag
# "nightly" in SILL_RELEASE_REPO: never "latest", never a plain release (it refuses a release of that
# tag that isn't a pre-release), so no Sill.app's update check is ever pointed at it (UpdatePolicy reads
# /releases/latest, which never lists a pre-release, and refuses one anyway). The tag is moved to the
# commit built; the newest SILL_NIGHTLY_KEEP builds' files stay (7), older ones are deleted; the notes
# are SILL_NIGHTLY_NOTES (a Markdown file), or Scripts/nightly-notes.sh's, and end with the commit's
# sha in a comment the nightly workflow reads to skip a night main didn't move.
#
# Why each step:
# - make-app.sh --release signs with the hardened runtime and a secure timestamp and without
#   get-task-allow, which notarization requires, and refuses any signature but Developer ID, and
#   any HEAD but the commit tagged v<version> (Packaging/Info.plist's CFBundleShortVersionString),
#   the tag every Sill.app's update check compares with the version it runs. A dry run only
#   warns about the tag: it rehearses on any commit, and its zip is never notarized.
# - Nothing ships with a part missing: Sill Camera inside (SILL_CAMERA_EXTENSION=1), and the entitlements that let
#   Sill install and feed it and make game controllers, which make-app.sh leaves out, saying so only in its log, where
#   the profile doesn't grant them. A real run, a release or a nightly, stops on a missing one before it builds where it can tell
#   (preflight_problems) and always before anything goes to Apple (require_parts, on the built app). A dry run only
#   warns: it is the way to a build without them on this Mac, as make-app.sh --release by itself is.
# - ditto -c -k --keepParent is the zip Apple's notarization docs use; it keeps the bundle intact.
# - Notarization is Apple's automated malware scan, not App Review. Apple also publishes the
#   ticket online, but stapling puts it inside the app, so Gatekeeper finds it on a Mac that is
#   offline.
# - The zip is made again after stapling: the first one, the one sent to Apple, has no ticket.
# - A copy unpacked from the final zip must pass `stapler validate` and `spctl` as "Notarized
#   Developer ID": that zip is exactly what people download.
# - Then Sill.dmg (Scripts/make-dmg.sh, which says how it is made and checks it): the stapled app
#   beside a link to Applications, the drag every Mac app asks for. The image is signed with the
#   same Developer ID and sent to Apple on its own, since Gatekeeper judges the image before it
#   opens it; its ticket is stapled to it. It must pass hdiutil verify, stapler validate, spctl's
#   open context as "Notarized Developer ID" (how Gatekeeper judges a downloaded image), and the
#   Sill.app inside it the app's checks. The image is made from the stapled app, so a copy dragged
#   out of it carries its own ticket and opens on a Mac that is offline.
# - The zip stays in every release for now: the site's download page links it until a release
#   carries the disk image (then the page moves, docs/release-checklist.md, part 2), and links that
#   name Sill.zip elsewhere, such as v0.3.0's notes, keep working.
# - --publish checks origin's tag before it builds: `gh release create` makes a tag the release's
#   repository lacks from its default branch's tip, so the release (and its source archives) would
#   name another commit than the one built, and pushing the real tag later would be refused. In
#   Saffsanity/sill it also passes --verify-tag, so gh itself refuses a tag that isn't there. In
#   the release workflow the commit checked out is origin's tag, so there the local tag is checked
#   (SILL_RELEASE_TAG) and origin is not asked: its checkout keeps no credentials.
set -euo pipefail

usage() {
    cat <<'USAGE'
usage: Scripts/release.sh [--dry-run | --publish | --check-tag]
       Scripts/release.sh --nightly [--dry-run | --publish]

  SILL_CAMERA_EXTENSION=1 SILL_SIGN_IDENTITY='Developer ID Application: … (TEAMID)' SILL_NOTARY_PROFILE=sill-notary Scripts/release.sh
      builds Sill.app with make-app.sh --release, zips it, has Apple notarize it, staples the
      ticket, zips it again, checks the zip's copy with stapler and spctl; then puts the stapled
      app in a disk image (make-dmg.sh), signs it, has Apple notarize it, staples it, checks it
      with hdiutil, stapler and spctl, and prints both files' paths and SHA-256 (--publish puts
      them in the release's notes).
  --dry-run
      the same checks, build, first zip and disk image (signed, not notarized); stops before
      notarytool and prints the rest.
  --publish
      after the checks, creates the GitHub Release v<version> in $SILL_RELEASE_REPO
      (default Saffsanity/sill) with Sill.dmg, Sill.zip and their .sha256 files, the names the
      site links.
      Before building, it checks that gh reaches that repository and the release isn't there yet,
      and refuses unless origin has the tag v<version> and it names HEAD (git push origin
      v<version>). Every Sill.app's update check reads only Saffsanity/sill's releases: one
      published anywhere else can be downloaded, but no Sill.app offers it.
  --check-tag
      only checks that $SILL_RELEASE_TAG is v<version> of Packaging/Info.plist (and, when the tag
      is here, that it names the commit checked out), then exits.

  --nightly
      main's head as a nightly: the same build, signature, notarization and checks, without the tag
      rule, as .build/Sill-nightly-<yyyymmdd>-<sha7>.dmg and .zip; with --publish, the rolling
      pre-release "nightly" in $SILL_RELEASE_REPO gets them (the seven newest nightlies kept), and its
      notes (docs/release-checklist.md, "Nightlies").

  With SILL_RELEASE_TAG set, every run makes the same check before it builds anything.

  Every run but a dry run refuses a Sill.app without Sill Camera (SILL_CAMERA_EXTENSION=1) or without
  what lets it install Sill Camera and make game controllers (the provisioning profile).

The one-time setup (certificate, notary credentials, profile) is in docs/release-checklist.md.
USAGE
}

say() { printf '==> %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

# The valid code-signing identities in the keychain, one per line: "<SHA-1><tab><name>".
signing_identities() {
    security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/^ *[0-9][0-9]*) \([0-9A-Fa-f]\{40\}\) "\(.*\)"$/\1	\2/p' || true
}

# The identities codesign would take for $1: the one with that SHA-1 hash, or every identity whose
# name contains it.
identities_matching() {
    local wanted="$1"
    if [[ "$wanted" =~ ^[0-9A-Fa-f]{40}$ ]]; then
        signing_identities | awk -F'\t' -v h="$wanted" 'toupper($1) == toupper(h)'
    else
        signing_identities | awk -F'\t' -v n="$wanted" 'index($2, n) > 0'
    fi
}

# With SILL_RELEASE_TAG set: whether it is the tag of the release this run creates. Prints one
# problem per line, and nothing when all is well (or when SILL_RELEASE_TAG is not set).
tag_problems() {
    local tag="${SILL_RELEASE_TAG:-}" version tagged head
    if [ -z "$tag" ]; then return 0; fi
    version="$(plist_value CFBundleShortVersionString Packaging/Info.plist)" || version=""
    if [ -z "$version" ]; then
        echo "Packaging/Info.plist has no CFBundleShortVersionString, so the release has no version to match the tag $tag."
    elif [ "$tag" != "v$version" ]; then
        echo "The tag is $tag, but Packaging/Info.plist says version $version, so the release would be v$version. Tag v$version instead, or set CFBundleShortVersionString to ${tag#v} and tag that commit."
    fi
    if tagged="$(git rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null)"; then
        head="$(git rev-parse HEAD)"
        if [ "$tagged" != "$head" ]; then
            echo "The tag $tag names commit ${tagged:0:12}, but the commit checked out is ${head:0:12}. Check out $tag, or move the tag."
        fi
    fi
}

# A release is tagged on main's line (the fourth security pass's N11 e): Update Now orders a release and a nightly of
# one version by their build numbers, commit counts, which say which is newer only while the release's commit is
# one main carries (docs/one-click-update-plan.md §12e, N10 b). So HEAD must be an ancestor of origin/main as this
# checkout knows it (the release workflow's checkout fetches every branch). Prints the problem, or nothing.
main_ancestry_problem() {
    local head
    head="$(git rev-parse HEAD 2>/dev/null)" || return 0
    if ! git rev-parse -q --verify refs/remotes/origin/main >/dev/null 2>&1; then
        echo "This checkout has no origin/main, so it can't tell whether HEAD (${head:0:12}) is on main, where a release is tagged: git fetch origin, then again."
    elif ! git merge-base --is-ancestor HEAD refs/remotes/origin/main; then
        echo "HEAD (${head:0:12}) isn't on origin/main as this checkout knows it. A release is tagged on main's line, so every later nightly carries it (docs/one-click-update-plan.md §12f, N11 e): merge it to main and tag main's commit, or git fetch origin if origin/main here is old."
    fi
}

# With --publish: what would otherwise stop the run only at its end, after the build and Apple's
# notarization (in the release workflow, up to its whole hour): gh can't reach the repository, or
# the release already exists. Prints one problem per line, and nothing when all is well.
# publish_release asks again before it creates the release.
publish_problems() {
    local repo="${SILL_RELEASE_REPO:-$feed_repo}" version
    if ! command -v gh >/dev/null; then
        echo "gh is not installed (brew install gh), or not on PATH."
        return 0
    fi
    # Whether gh can reach the repository, not who it is signed in as: `gh auth status` asks that
    # (GET /user), which the release workflow's GITHUB_TOKEN can't answer although it may create
    # this repository's releases.
    if ! gh api "repos/$repo" --silent >/dev/null 2>&1; then
        echo "gh can't reach $repo: run gh auth login (in the release workflow: GH_TOKEN, or the SILL_RELEASE_TOKEN secret for another repository)."
        return 0
    fi
    version="$(plist_value CFBundleShortVersionString Packaging/Info.plist)" || return 0
    if gh release view "v$version" --repo "$repo" >/dev/null 2>&1; then
        echo "The release v$version already exists in $repo. Bump CFBundleShortVersionString in Packaging/Info.plist. (Deleting that release and its tag frees the version only if the release isn't immutable: GitHub never lets an immutable release's tag be used again.)"
    fi
}

# Everything a run needs before it builds, checked at once so that one run names every gap.
# Prints one problem per line, and nothing when all is well. $1 is 1 for a dry run, $2 is 1 for
# --publish, $3 is 1 for --nightly.
preflight_problems() {
    local dry_run="$1" publish="${2:-0}" nightly="${3:-0}" identity="${SILL_SIGN_IDENTITY:-}" profile="${SILL_NOTARY_PROFILE:-}"
    local matches count others tool version tags
    if [ -z "$identity" ]; then
        echo "SILL_SIGN_IDENTITY is not set. Set it to your Developer ID Application identity, as in SILL_SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)'."
    else
        matches="$(identities_matching "$identity")"
        count="$(printf '%s' "$matches" | grep -c . || true)"
        others="$(printf '%s\n' "$matches" | awk -F'\t' 'NF > 1 && index($2, "Developer ID Application: ") != 1 { print $2 }')"
        if [ "$count" -eq 0 ]; then
            echo "No valid signing identity in your keychain matches SILL_SIGN_IDENTITY ('$identity'). 'security find-identity -v -p codesigning' lists the ones there are; a Developer ID Application certificate counts only with its private key in the login keychain."
        elif [ -n "$others" ]; then
            echo "SILL_SIGN_IDENTITY ('$identity') matches '${others%%$'\n'*}', which is not a Developer ID Application identity. Notarization accepts only Developer ID Application signatures."
        elif [ "$count" -gt 1 ]; then
            echo "SILL_SIGN_IDENTITY ('$identity') matches $count identities, and codesign refuses an ambiguous name. Use the SHA-1 hash of one of them: $(printf '%s\n' "$matches" | awk -F'\t' '{ printf "%s%s (%s)", sep, $1, $2; sep = ", " }')."
        fi
    fi
    if [ "$dry_run" = 0 ] && [ "$nightly" = 0 ] && ! head_is_release_tag; then
        version="$(plist_value CFBundleShortVersionString Packaging/Info.plist)" || version="<version>"
        tags="$(git tag --points-at HEAD 2>/dev/null | tr '\n' ' ' | sed 's/ $//' || true)"
        echo "HEAD is not tagged v$version (it is tagged '${tags:-nothing}'). A release is built only from the commit tagged v + Packaging/Info.plist's CFBundleShortVersionString, which every Sill.app's update check compares with the version it runs: commit the version, then git tag v$version and git push origin v$version."
    fi
    if [ "$dry_run" = 0 ] && [ "$publish" = 1 ] && [ "$nightly" = 0 ] && ! in_release_workflow \
        && version="$(plist_value CFBundleShortVersionString Packaging/Info.plist)"; then
        remote_tag_problem "$version"
    fi
    if [ "$dry_run" = 0 ] && [ "$nightly" = 0 ]; then
        main_ancestry_problem
    fi
    if [ "$dry_run" = 0 ]; then
        if [ -z "$profile" ]; then
            echo "SILL_NOTARY_PROFILE is not set. Store your notary credentials once with 'xcrun notarytool store-credentials sill-notary', then set SILL_NOTARY_PROFILE=sill-notary."
        fi
        for tool in notarytool stapler; do
            xcrun --find "$tool" >/dev/null 2>&1 \
                || echo "xcrun can't find $tool. Select Xcode as the developer directory: sudo xcode-select -s /Applications/Xcode.app"
        done
    fi
    if [ "$dry_run" = 0 ]; then parts_preflight_problems; fi
    tag_problems
    if [ "$publish" = 1 ] && [ "$nightly" = 1 ]; then
        nightly_publish_problems
    elif [ "$publish" = 1 ]; then
        publish_problems
    fi
}

# What a Sill for Mac people download must be able to do and only its signature can say: the entitlements a build has
# only when its provisioning profile grants the first and the last (make-app.sh adds the camera's beside the first), each
# with what is missing without it.
part_entitlements() {
    cat <<'PARTS'
com.apple.developer.system-extension.install	it can't install Sill Camera
com.apple.security.device.camera	it can't pass a device's camera to Sill Camera
com.apple.developer.hid.virtual.device	it can't make game controllers
PARTS
}

# The cure for a profile that grants too little, wherever that is found.
profile_cure="use the Developer ID provisioning profile of 2026-12-23 or a later one (Packaging/embedded.provisionprofile or SILL_PROVISION_PROFILE here, the secret SILL_PROVISION_PROFILE of the environments release and nightly on GitHub; docs/release-checklist.md, Part 1 §5)"

# What a real run can tell before it builds about the parts require_parts asks for at its end: the variable that builds
# Sill Camera, and a profile that grants what they need. The profile is never optional: without it the build would keep its
# identity in the login keychain too, so a device paired with a nightly would not stay paired with the release, nor the
# other way round. Prints one problem per line, and nothing when all is well.
parts_preflight_problems() {
    local profile="${SILL_PROVISION_PROFILE:-Packaging/embedded.provisionprofile}" granted key lost
    if [ "${SILL_CAMERA_EXTENSION:-}" != 1 ]; then
        echo "SILL_CAMERA_EXTENSION is not 1, so Sill Camera would not be inside: set SILL_CAMERA_EXTENSION=1 (release.yml and nightly.yml set it for their Mac jobs)."
    fi
    if [ ! -f "$profile" ]; then
        echo "There is no Developer ID provisioning profile at $profile. A release and a nightly both embed it, so each keeps its identity in the data-protection keychain, a device paired with one stays paired with the other, and Sill can install Sill Camera and make game controllers: $profile_cure."
        return 0
    fi
    granted="$(security cms -D -i "$profile" 2>/dev/null)" || granted=""
    while IFS=$'\t' read -r key lost; do
        # The hardened runtime's own: no profile grants it, and make-app.sh adds it with the one before.
        if [ "$key" = com.apple.security.device.camera ]; then continue; fi
        if [ "$(plist_value "Entitlements:$key" /dev/stdin <<<"$granted")" != true ]; then
            echo "The provisioning profile $profile doesn't grant $key, so Sill would be built without it and $lost: $profile_cure."
        fi
    done < <(part_entitlements)
}

# Whether HEAD carries the tag a release needs: v + Packaging/Info.plist's CFBundleShortVersionString.
head_is_release_tag() {
    local version
    version="$(plist_value CFBundleShortVersionString Packaging/Info.plist)" || return 1
    # grep reads all of it (no -q): an early exit could fail the pipeline under pipefail. -F: the
    # dots are dots.
    git tag --points-at HEAD 2>/dev/null | grep -Fx "v$version" >/dev/null
}

# Whether this run is the release workflow's (.github/workflows/release.yml): on a GitHub runner,
# with SILL_RELEASE_TAG set to the tag that started it. Its checkout is the commit the run was
# started for (github.sha), with every tag fetched as origin has it, so origin's tag names HEAD
# exactly when the local one does, which the workflow's own tag check (a tag moved after the run
# began), tag_problems and head_is_release_tag check; git ls-remote would need the credentials that
# checkout does not keep (persist-credentials: false) while the repository is private.
in_release_workflow() {
    [ "${GITHUB_ACTIONS:-}" = true ] && [ -n "${SILL_RELEASE_TAG:-}" ]
}

# Why --publish can't use origin's tag v$1, or nothing: origin must have it, naming HEAD. gh makes
# a tag the release's repository lacks from the default branch's tip, so a tag left unpushed would
# publish a release, and source archives, of another commit than the one built. Not asked in the
# release workflow (in_release_workflow).
remote_tag_problem() {
    local version="$1" lines remote head
    if ! lines="$(git ls-remote --tags origin "refs/tags/v$version" "refs/tags/v$version^{}" 2>/dev/null)"; then
        echo "Couldn't read origin's tags (git ls-remote origin failed). --publish needs the tag v$version on origin, naming HEAD: git push origin v$version."
        return 0
    fi
    # An annotated tag's commit is its peeled line (^{}); a lightweight tag's is its own.
    remote="$(awk -v t="refs/tags/v$version" '$2 == (t "^{}") { peeled = $1 } $2 == t { plain = $1 } END { print (peeled != "" ? peeled : plain) }' <<<"$lines")"
    head="$(git rev-parse HEAD 2>/dev/null)" || head=""
    if [ -z "$remote" ]; then
        echo "origin has no tag v$version. --publish makes the GitHub Release of the pushed tag, and gh would otherwise create the tag from the default branch's tip, not from this commit: git push origin v$version."
    elif [ "$remote" != "$head" ]; then
        echo "origin's tag v$version names ${remote:0:12}, not HEAD (${head:0:12}), so the release would name another commit than the one built. Publish from the commit origin's tag names, or correct the tag on origin first."
    fi
}

# The one repository whose releases every Sill.app's update check reads
# (Sources/SillMenuBar/UpdatePolicy.swift, `feed`).
feed_repo=Saffsanity/sill

# Whether $1, a repository as gh takes it ([HOST/]OWNER/REPO, or its URL), is `feed_repo`.
is_feed_repo() {
    local r want
    r="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    want="$(printf '%s' "$feed_repo" | tr '[:upper:]' '[:lower:]')"
    r="${r#https://}"; r="${r#http://}"; r="${r%/}"; r="${r%.git}"
    [ "$r" = "$want" ] || [ "$r" = "github.com/$want" ]
}

# A release anywhere but `feed_repo` can be downloaded, but no Sill.app offers it. Said before a
# --publish run builds, and again as it publishes.
feed_warning() {
    if ! is_feed_repo "$1"; then
        echo "warning: the release goes to $1, not $feed_repo. It can be downloaded there, but no Sill.app will offer it: every Sill.app's update check reads only $feed_repo's releases (docs/release-checklist.md, part 2, Publish)." >&2
    fi
}

# What notarization requires of the signature, read back from the built app. make-app.sh has
# already refused anything but Developer ID; this also catches a signing change there. codesign
# verifies every slice of a universal app (SILL_UNIVERSAL=1, #62) but shows only this Mac's, so each
# slice's signature is read on its own.
check_signature() {
    local app="$1" details entitlements arch archs
    codesign --verify --strict --deep "$app" || fail "codesign can't verify $app"
    archs="$(lipo -archs "$app/Contents/MacOS/Sill")" || fail "lipo can't read $app/Contents/MacOS/Sill"
    for arch in $archs; do
        details="$(codesign -dvvv --architecture "$arch" "$app" 2>&1)"
        grep -q '^Authority=Developer ID Application: ' <<<"$details" || fail "$app ($arch) is not signed with Developer ID"
        grep -q '^CodeDirectory .*flags=.*runtime' <<<"$details" || fail "$app ($arch) is not signed with the hardened runtime"
        grep -q '^Timestamp=' <<<"$details" || fail "$app ($arch) has no secure timestamp"
        entitlements="$(codesign -d --architecture "$arch" --entitlements - --xml "$app" 2>/dev/null)" || entitlements=""
        if grep -q 'get-task-allow' <<<"$entitlements"; then
            fail "$app ($arch) carries the get-task-allow entitlement, which notarization refuses"
        fi
        # The identity keychain (docs/keychain-plan.md): an embedded provisioning profile means the
        # data-protection keychain, and then the app must carry the access group and its application
        # identifier under the macOS key, or macOS would kill it at launch. make-app.sh has already
        # refused a profile that doesn't grant what the app is signed with.
        if [ -f "$app/Contents/embedded.provisionprofile" ]; then
            grep -q '<key>keychain-access-groups</key>' <<<"$entitlements" \
                || fail "$app ($arch) embeds a provisioning profile but does not carry keychain-access-groups; it would be killed at launch"
            grep -q '<key>com.apple.application-identifier</key>' <<<"$entitlements" \
                || fail "$app ($arch) embeds a provisioning profile but does not carry com.apple.application-identifier (a Mac profile grants no other application identifier); it would be killed at launch"
        fi
    done
    # Sill Microphone (docs/microphone-plan.md §3.2): the Audio Server Plug-in inside the app, which an
    # administrator copies into /Library/Audio/Plug-Ins/HAL from Sill's Settings, so each of its slices is
    # held to the same: Developer ID, the hardened runtime, a timestamp, its own bundle ID, both architectures.
    local driver="$app/Contents/Library/Audio/Sill Microphone.driver"
    [ -f "$driver/Contents/MacOS/Sill Microphone" ] || fail "$app carries no Sill Microphone driver"
    [ "$(plist_value CFBundleIdentifier "$driver/Contents/Info.plist")" = "me.saffer.sill.microphone" ] \
        || fail "$driver's bundle ID is not me.saffer.sill.microphone"
    codesign --verify --strict "$driver" || fail "codesign can't verify $driver"
    for arch in arm64 x86_64; do
        lipo "$driver/Contents/MacOS/Sill Microphone" -verify_arch "$arch" || fail "$driver has no $arch slice"
        details="$(codesign -dvvv --architecture "$arch" "$driver" 2>&1)"
        grep -q '^Authority=Developer ID Application: ' <<<"$details" || fail "$driver ($arch) is not signed with Developer ID"
        grep -q '^CodeDirectory .*flags=.*runtime' <<<"$details" || fail "$driver ($arch) is not signed with the hardened runtime"
        grep -q '^Timestamp=' <<<"$details" || fail "$driver ($arch) has no secure timestamp"
    done
    # Sill Camera, when the build carries it (SILL_CAMERA_EXTENSION=1, docs/camera-plan.md §7): every slice of it
    # signed as the app is (Developer ID, the hardened runtime, a secure timestamp, no get-task-allow), sandboxed
    # (macOS runs no camera extension that is not), and of the app's slices and build.
    local ext ext_exe ext_archs
    for ext in "$app"/Contents/Library/SystemExtensions/*.systemextension; do
        [ -d "$ext" ] || continue
        ext_exe="$ext/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$ext/Contents/Info.plist")"
        ext_archs="$(lipo -archs "$ext_exe")" || fail "lipo can't read $ext_exe"
        [ "$(tr ' ' '\n' <<<"$ext_archs" | sort | xargs)" = "$(tr ' ' '\n' <<<"$archs" | sort | xargs)" ] \
            || fail "$ext is built for $ext_archs, the app for $archs"
        [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$ext/Contents/Info.plist")" = "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")" ] \
            || fail "$ext is of another build than the app"
        for arch in $ext_archs; do
            details="$(codesign -dvvv --architecture "$arch" "$ext" 2>&1)"
            grep -q '^Authority=Developer ID Application: ' <<<"$details" || fail "$ext ($arch) is not signed with Developer ID"
            grep -q '^CodeDirectory .*flags=.*runtime' <<<"$details" || fail "$ext ($arch) is not signed with the hardened runtime"
            grep -q '^Timestamp=' <<<"$details" || fail "$ext ($arch) has no secure timestamp"
            entitlements="$(codesign -d --architecture "$arch" --entitlements - --xml "$ext" 2>/dev/null)" || entitlements=""
            if grep -q 'get-task-allow' <<<"$entitlements"; then
                fail "$ext ($arch) carries the get-task-allow entitlement, which notarization refuses"
            fi
            grep -q '<key>com.apple.security.app-sandbox</key>' <<<"$entitlements" \
                || fail "$ext ($arch) is not sandboxed; macOS runs no camera extension that is not"
        done
        say "Sill Camera: $(basename "$ext") inside, signed as the app is, for $ext_archs"
    done
    # No profile means the login keychain, the safe fallback, worth naming in a release's log so it
    # is never a silent surprise.
    if [ -f "$app/Contents/embedded.provisionprofile" ]; then
        say "Identity keychain: data-protection (embedded provisioning profile, keychain-access-groups present)"
    else
        say "Identity keychain: login keychain (no embedded provisioning profile; docs/keychain-plan.md — safe, but the hardened data-protection keychain needs the profile)"
    fi
}

# Which parts the built app lacks: Sill Camera itself (check_signature has checked the signature of one that is there),
# and in every slice each entitlement of part_entitlements, as true. make-app.sh builds and signs a Sill.app without them
# and only says so in its log, so without this one could be notarized and published unseen. Prints one line per missing
# part, and nothing when all are there.
missing_parts() {
    local app="$1" cam_id cam_exe archs arch entitlements key lost
    cam_id="$(plist_value CFBundleIdentifier Packaging/CameraExtension-Info.plist)" || cam_id="?"
    cam_exe="$(plist_value CFBundleExecutable Packaging/CameraExtension-Info.plist)" || cam_exe="?"
    if [ ! -f "$app/Contents/Library/SystemExtensions/$cam_id.systemextension/Contents/MacOS/$cam_exe" ]; then
        echo "Sill Camera is not inside $app (Contents/Library/SystemExtensions/$cam_id.systemextension)."
    fi
    archs="$(lipo -archs "$app/Contents/MacOS/Sill" 2>/dev/null)" || archs=""
    if [ -z "$archs" ]; then echo "$app has no program to read the entitlements of (Contents/MacOS/Sill)."; fi
    for arch in $archs; do
        entitlements="$(codesign -d --architecture "$arch" --entitlements - --xml "$app" 2>/dev/null)" || entitlements=""
        while IFS=$'\t' read -r key lost; do
            if [ "$(plist_value "$key" /dev/stdin <<<"$entitlements")" != true ]; then
                echo "$app ($arch) does not carry $key, so $lost."
            fi
        done < <(part_entitlements)
    done
}

# Stops the run when the built app lacks a part, before anything goes to Apple; a dry run ($2 is 1) only warns.
require_parts() {
    local app="$1" dry_run="$2" missing cure
    cure="build with SILL_CAMERA_EXTENSION=1 (release.yml and nightly.yml set it for their Mac jobs), and $profile_cure."
    missing="$(missing_parts "$app")"
    if [ -z "$missing" ]; then
        say "Every part is there: Sill Camera inside, and this Sill can install it, feed it and make game controllers"
    elif [ "$dry_run" = 1 ]; then
        printf '%s\n' "$missing" | sed 's/^/warning: a real run stops here: /' >&2
        echo "warning: the cure: $cure" >&2
    else
        fail "this Sill.app lacks a part and must not ship. Nothing was sent to Apple.
$(printf '%s\n' "$missing" | sed 's/^/  - /')
The cure: $cure"
    fi
}

# Gatekeeper's verdict on one copy of the app: a valid stapled ticket, and "Notarized Developer ID".
check_gatekeeper() {
    local target="$1" verdict
    xcrun stapler validate "$target" || fail "no valid ticket is stapled to $target"
    verdict="$(spctl -a -vv -t exec "$target" 2>&1)" || { printf '%s\n' "$verdict" >&2; fail "Gatekeeper rejects $target"; }
    printf '%s\n' "$verdict"
    grep -q '^source=Notarized Developer ID' <<<"$verdict" || fail "Gatekeeper accepts $target, but not as notarized Developer ID"
}

# One top-level value of a plist file, or a failure (PlistBuddy reports a missing file, an empty
# answer or a missing key on stdout, so its output counts only when it succeeds).
plist_value() {
    /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null
}

unpacked=""       # the zip's copy being checked; removed on exit
dmg_device=""     # the disk image while it's mounted to be checked; detached on exit
dmg_mounts=""     # the folder it's mounted in
cleanup() {
    if [ -n "$unpacked" ]; then rm -rf "$unpacked"; fi
    if [ -n "$dmg_device" ]; then hdiutil detach "$dmg_device" -force -quiet 2>/dev/null || true; fi
    if [ -n "$dmg_mounts" ]; then rmdir "$dmg_mounts" 2>/dev/null || true; fi
}

# Sends $1 to Apple's notary service and waits for its answer: accepted, or the script stops with
# Apple's reasons. The answer goes to $2 (a plist), Apple's log to $3.
notarize() {
    local file="$1" result="$2" log="$3" profile="$SILL_NOTARY_PROFILE" status id submitted=0
    rm -f "$result" "$log"
    say "Sending $file to Apple's notary service and waiting for its answer (usually a few minutes)"
    xcrun notarytool submit "$file" --keychain-profile "$profile" --wait --output-format plist >"$result" || submitted=$?
    status="$(plist_value status "$result")" || status=""
    id="$(plist_value id "$result")" || id=""
    if [ -n "$id" ]; then
        # Apple's log lists every issue, and its warnings even when the submission is accepted.
        if xcrun notarytool log "$id" --keychain-profile "$profile" "$log" >/dev/null 2>&1; then
            echo "Apple's notary log: $log"
        else
            echo "warning: couldn't fetch the notary log; try: xcrun notarytool log $id --keychain-profile \"$profile\"" >&2
        fi
    fi
    if [ "$status" != "Accepted" ]; then
        echo "notarytool answered (exit status $submitted):" >&2
        sed 's/^/  /' "$result" >&2
        if [ -f "$log" ]; then
            grep -E '"(message|path|severity)"' "$log" | head -40 | sed 's/^ */  /' >&2 || true
        fi
        fail "notarization of $file ended with status '${status:-unknown}'. Nothing was stapled to it."
    fi
    if [ -f "$log" ] && ! grep -Eq '"issues"[[:space:]]*:[[:space:]]*null' "$log"; then
        echo "warning: the notary log lists issues; read $log before publishing." >&2
    fi
}

# Gatekeeper's verdict on the disk image, as a browser leaves it in Downloads: its checksum, a valid
# stapled ticket, "Notarized Developer ID" in spctl's open context (how Gatekeeper judges an image
# before it mounts it), and the Sill.app inside it judged as check_gatekeeper judges the app.
check_disk_image() {
    local dmg="$1" verdict output line mounted
    hdiutil verify "$dmg" >/dev/null 2>&1 || fail "hdiutil verify: $dmg's checksum is wrong"
    xcrun stapler validate "$dmg" || fail "no valid ticket is stapled to $dmg"
    verdict="$(spctl -a -vv -t open --context context:primary-signature "$dmg" 2>&1)" \
        || { printf '%s\n' "$verdict" >&2; fail "Gatekeeper rejects $dmg"; }
    printf '%s\n' "$verdict"
    grep -q '^source=Notarized Developer ID' <<<"$verdict" || fail "Gatekeeper accepts $dmg, but not as notarized Developer ID"
    # Mounted where Finder doesn't show it (-nobrowse), in a folder of its own, never /Volumes/Sill;
    # a second and third try, as make-dmg.sh gives hdiutil (a busy runner can answer "Resource busy").
    dmg_mounts="$(mktemp -d "${TMPDIR:-/tmp}/sill-release-dmg.XXXXXX")"
    local try
    for try in 1 2 3; do
        if output="$(hdiutil attach -readonly -nobrowse -noautoopen -mountrandom "$dmg_mounts" "$dmg" 2>&1)"; then break; fi
        if [ "$try" = 3 ]; then printf '%s\n' "$output" >&2; fail "hdiutil can't attach $dmg"; fi
        sleep 2
    done
    # The image's own device (the first /dev/disk line) first, so the way out detaches it whatever
    # the rest says.
    dmg_device="$(printf '%s\n' "$output" | awk -F'\t' '$1 ~ /^\/dev\/disk/ { sub(/[ \t]+$/, "", $1); print $1; exit }')"
    line="$(printf '%s\n' "$output" | awk -F'\t' '$2 ~ /Apple_HFS/ { print; exit }')"
    mounted="$(printf '%s' "$line" | awk -F'\t' '{ print $NF }')"
    [ -n "$dmg_device" ] && [ -n "$line" ] && [ -d "$mounted/Sill.app" ] || { printf '%s\n' "$output" >&2; fail "$dmg mounted no Sill.app"; }
    check_gatekeeper "$mounted/Sill.app"
    hdiutil detach "$dmg_device" -quiet || hdiutil detach "$dmg_device" -force -quiet
    dmg_device=""
    rmdir "$dmg_mounts" 2>/dev/null || true
    dmg_mounts=""
}

main() {
    local dry_run=0 publish=0 check_tag=0 nightly=0 arg
    for arg in "$@"; do
        case "$arg" in
            --dry-run) dry_run=1 ;;
            --publish) publish=1 ;;
            --check-tag) check_tag=1 ;;
            --nightly) nightly=1 ;;
            -h|--help) usage; exit 0 ;;
            *) usage >&2; exit 2 ;;
        esac
    done
    cd "$(dirname "${BASH_SOURCE[0]}")/.."
    if [ "$nightly" = 1 ]; then
        if [ "$check_tag" = 1 ] || { [ "$dry_run" = 1 ] && [ "$publish" = 1 ]; }; then usage >&2; exit 2; fi
        if [ -n "${SILL_RELEASE_TAG:-}" ]; then
            echo "error: a nightly has no tag of its own, and SILL_RELEASE_TAG is set ($SILL_RELEASE_TAG): unset it, or drop --nightly for the release." >&2
            exit 2
        fi
        if ! nightly_stem >/dev/null; then exit 2; fi
    fi

    if [ "$check_tag" = 1 ]; then
        local tag_problem
        if [ -z "${SILL_RELEASE_TAG:-}" ]; then
            echo "error: --check-tag checks SILL_RELEASE_TAG, which is not set (SILL_RELEASE_TAG=v0.3.0 Scripts/release.sh --check-tag)" >&2
            exit 2
        fi
        tag_problem="$(tag_problems; main_ancestry_problem)"
        if [ -n "$tag_problem" ]; then
            printf '%s\n' "$tag_problem" | sed 's/^/error: /' >&2
            exit 1
        fi
        echo "$SILL_RELEASE_TAG matches Packaging/Info.plist."
        exit 0
    fi

    local problems
    problems="$(preflight_problems "$dry_run" "$publish" "$nightly")"
    if [ -n "$problems" ]; then
        {
            echo "error: Scripts/release.sh can't start:"
            printf '%s\n' "$problems" | sed 's/^/  - /'
            echo "The one-time setup is in docs/release-checklist.md. Nothing was built."
        } >&2
        exit 2
    fi
    if [ "$publish" = 1 ] && [ "$nightly" = 0 ]; then
        feed_warning "${SILL_RELEASE_REPO:-$feed_repo}"
    fi
    if [ "$dry_run" = 1 ] && [ -z "${SILL_NOTARY_PROFILE:-}" ]; then
        echo "warning: SILL_NOTARY_PROFILE is not set; a real run needs it (docs/release-checklist.md)." >&2
    fi
    if [ "$dry_run" = 1 ] && [ "$nightly" = 0 ] && ! head_is_release_tag; then
        echo "warning: HEAD is not tagged v$(plist_value CFBundleShortVersionString Packaging/Info.plist || echo '<version>'); a real run needs that tag (docs/release-checklist.md, part 2)." >&2
    fi
    if [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]; then
        echo "warning: the working tree has uncommitted changes. Release from a commit: the build number is the commit count, so a build of that commit without these changes has the same number." >&2
    fi

    if [ "$nightly" = 1 ]; then
        say "Building and signing Sill.app, a nightly (Scripts/make-app.sh --release)"
        SILL_RELEASE_NIGHTLY=1 Scripts/make-app.sh --release
    else
        say "Building and signing Sill.app (Scripts/make-app.sh --release)"
        if [ "$dry_run" = 1 ]; then
            SILL_RELEASE_DRY_RUN=1 Scripts/make-app.sh --release
        else
            Scripts/make-app.sh --release
        fi
    fi

    local app=.build/Sill.app version build zip dmg stem
    # Read as make-app.sh's last line reads it: the version from Packaging/Info.plist, and the
    # build number (the commit count) it stamped into the bundle.
    version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
    build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")"
    # The files' names, and their notary logs': Sill-<version> for a release, the night's for a nightly.
    if [ "$nightly" = 1 ]; then stem="$(nightly_stem)"; else stem="Sill-$version"; fi
    zip=".build/$stem.zip"
    dmg=".build/$stem.dmg"
    check_signature "$app"
    require_parts "$app" "$dry_run"
    # make-app.sh only warns when Quick Look or actool can't make the icon (a build machine without
    # them, such as a CI runner, would still build); a release must not ship the generic icon.
    [ -f "$app/Contents/Resources/Assets.car" ] && [ -f "$app/Contents/Resources/AppIcon.icns" ] \
        || fail "$app has no icon (Assets.car and AppIcon.icns): make-app.sh's warning above says why"
    say "Sill $version ($build) for $(lipo -archs "$app/Contents/MacOS/Sill"). The site says Apple silicon: change that if this ever lists x86_64."
    # The disk image is made only after the app's notarization; its tool and background now, so a
    # problem with either stops the run before anything goes to Apple.
    Scripts/make-dmg.sh --prepare

    say "Zipping $app into $zip"
    rm -f "$zip"
    ditto -c -k --keepParent "$app" "$zip"

    if [ "$dry_run" = 1 ]; then
        # The image as a real run makes it, from the app as it is (not stapled yet), signed with the
        # same identity: the layout, the signature and make-dmg.sh's checks, rehearsed.
        say "Making the disk image $dmg (Scripts/make-dmg.sh), signed like a release's"
        Scripts/make-dmg.sh --sign "$SILL_SIGN_IDENTITY" "$app" "$dmg"
        cat <<DRY

Dry run: stopped before notarization. $zip and $dmg are signed but not notarized, so don't publish them.
A real run goes on with:
  xcrun notarytool submit $zip --keychain-profile "${SILL_NOTARY_PROFILE:-<SILL_NOTARY_PROFILE>}" --wait --output-format plist
  xcrun notarytool log <submission id> --keychain-profile "${SILL_NOTARY_PROFILE:-<SILL_NOTARY_PROFILE>}" .build/$stem-notary-log.json
  xcrun stapler staple $app
  ditto -c -k --keepParent $app $zip   (again, now with the ticket inside)
  xcrun stapler validate and spctl -a -vv -t exec, on $app and on a copy unpacked from $zip
  Scripts/make-dmg.sh --sign "\$SILL_SIGN_IDENTITY" $app $dmg   (again, now with the stapled app inside)
  xcrun notarytool submit $dmg (the same way; its log .build/$stem-dmg-notary-log.json), then xcrun stapler staple $dmg
  hdiutil verify, xcrun stapler validate and spctl -a -vv -t open --context context:primary-signature on $dmg,
    then xcrun stapler validate and spctl -a -vv -t exec on the Sill.app inside it
  shasum -a 256 $dmg $zip
DRY
        exit 0
    fi

    notarize "$zip" ".build/$stem-notary.plist" ".build/$stem-notary-log.json"

    say "Stapling the ticket to $app"
    xcrun stapler staple "$app"

    say "Zipping the stapled app into $zip"
    rm -f "$zip"
    ditto -c -k --keepParent "$app" "$zip"

    say "Checking $app, and a copy unpacked from $zip"
    trap cleanup EXIT
    unpacked="$(mktemp -d "${TMPDIR:-/tmp}/sill-release.XXXXXX")"
    ditto -x -k "$zip" "$unpacked"
    check_gatekeeper "$app"
    check_gatekeeper "$unpacked/Sill.app"

    say "Making the disk image $dmg with the stapled app (Scripts/make-dmg.sh)"
    Scripts/make-dmg.sh --sign "$SILL_SIGN_IDENTITY" "$app" "$dmg"
    notarize "$dmg" ".build/$stem-dmg-notary.plist" ".build/$stem-dmg-notary-log.json"
    say "Stapling the ticket to $dmg"
    xcrun stapler staple "$dmg"
    say "Checking $dmg, and the Sill.app inside it"
    check_disk_image "$dmg"

    local sha dmg_sha
    sha="$(shasum -a 256 "$zip" | awk '{ print $1 }')"
    dmg_sha="$(shasum -a 256 "$dmg" | awk '{ print $1 }')"
    echo
    echo "Sill $version ($build) is notarized and stapled, in a disk image and in a zip:"
    shasum -a 256 "$dmg" "$zip"
    if [ "$publish" = 1 ] && [ "$nightly" = 1 ]; then
        publish_nightly "$zip" "$dmg" "$version" "$build"
    elif [ "$publish" = 1 ]; then
        publish_release "$zip" "$dmg" "$version" "$build" "$sha" "$dmg_sha"
    elif [ "$nightly" = 1 ]; then
        echo "Next: Scripts/release.sh --nightly --publish puts them on the pre-release 'nightly' (the nightly workflow does)."
        echo "  SHA-256  $dmg_sha  $(basename "$dmg")"
        echo "  SHA-256  $sha  $(basename "$zip")"
    else
        echo "Next (docs/release-checklist.md): Scripts/release.sh --publish creates the GitHub Release"
        echo "v$version with Sill.dmg, Sill.zip and their .sha256 files, which https://getsill.app/download links."
        echo "It refuses to start until origin has the tag: git push origin v$version."
        echo "  SHA-256  $dmg_sha  Sill.dmg"
        echo "  SHA-256  $sha  Sill.zip"
    fi
}

# The GitHub Release the site's download page links: tag v<version>, assets named exactly Sill.dmg,
# Sill.dmg.sha256, Sill.zip and Sill.zip.sha256 so /releases/latest/download/<name> keeps working
# release after release.
publish_release() {
    local zip="$1" dmg="$2" version="$3" build="$4" sha="$5" dmg_sha="$6"
    local repo="${SILL_RELEASE_REPO:-$feed_repo}" dir problem verify=""
    # Asked before the build too (publish_problems); again here, in case that changed meanwhile.
    problem="$(publish_problems)"
    if [ -n "$problem" ]; then fail "$problem (The notarized files are $dmg and $zip.)"; fi
    # The release's tag is the pushed one (the preflight checked origin's): in the feed's repository
    # gh must find it there too, and never make it from the default branch. Another repository never
    # holds the source's tags, so there gh makes one, which nothing reads.
    if is_feed_repo "$repo"; then verify=1; else feed_warning "$repo"; fi
    dir="$(mktemp -d "${TMPDIR:-/tmp}/sill-publish.XXXXXX")"
    cp "$dmg" "$dir/Sill.dmg"
    cp "$zip" "$dir/Sill.zip"
    (cd "$dir" && shasum -a 256 Sill.dmg > Sill.dmg.sha256 && shasum -a 256 Sill.zip > Sill.zip.sha256)
    say "Creating the GitHub Release v$version in $repo"
    if ! gh release create "v$version" "$dir/Sill.dmg" "$dir/Sill.dmg.sha256" "$dir/Sill.zip" "$dir/Sill.zip.sha256" \
        --repo "$repo" ${verify:+--verify-tag} \
        --title "Sill $version" \
        --notes "Sill for Mac $version ($build), notarized. SHA-256 of Sill.dmg: $dmg_sha. SHA-256 of Sill.zip: $sha. Download at https://getsill.app/download"; then
        rm -rf "$dir"
        fail "gh release create failed for v$version in $repo (its message is above). If it left a draft release there, delete it before trying again."
    fi
    rm -rf "$dir"
    echo "Published: https://github.com/$repo/releases/tag/v$version"
    if [ -n "$verify" ]; then
        echo "The site's Download button already points at the newest release. If site/download.html"
        echo "still links Sill.zip, this release is the one to move it to Sill.dmg now: the comment there"
        echo "has the new lines (docs/release-checklist.md, part 2)."
    else
        echo "The site's Download button links $feed_repo's newest release: point site/download.html's GitHub links at $repo while releases go there."
    fi
}

# Nightlies (--nightly; docs/release-checklist.md, "Nightlies"). The nightly workflow
# (.github/workflows/nightly.yml) runs release.sh --nightly --publish, and sources this file for
# nightly_last_sha, its skip rule.

# Sill for iPhone and iPad's public beta on TestFlight (docs/release-checklist.md, TestFlight §7): the
# pre-release's notes carry its link, as the README and the download page do, since every night's
# notes replace the last; a new link is changed here too.
nightly_testflight_link=https://testflight.apple.com/join/6v7nqyn3

# The night's date, YYYYMMDD in UTC: SILL_NIGHTLY_DATE when it is set (the nightly workflow gives its
# jobs the same one), else today.
nightly_date() {
    local date="${SILL_NIGHTLY_DATE:-$(date -u +%Y%m%d)}"
    if ! [[ "$date" =~ ^20[0-9][0-9][01][0-9][0-3][0-9]$ ]]; then
        echo "error: SILL_NIGHTLY_DATE is '$date', not a date such as 20261030" >&2
        return 1
    fi
    printf '%s\n' "$date"
}

# A nightly's files' stem: Sill-nightly-<yyyymmdd>-<the commit's first seven hex digits>.
nightly_stem() {
    local date head
    date="$(nightly_date)" || return 1
    head="$(git rev-parse HEAD 2>/dev/null)" || { echo "error: not in a git checkout" >&2; return 1; }
    printf 'Sill-nightly-%s-%s\n' "$date" "${head:0:7}"
}

# The commit the pre-release "nightly" in the repository $1 was built from, as the comment at the end
# of its notes says, or nothing (no such release, or notes without the comment).
nightly_last_sha() {
    local body
    body="$(gh api "repos/$1/releases/tags/nightly" --jq .body 2>/dev/null)" || return 0
    printf '%s\n' "$body" | sed -n 's/.*<!-- sill-nightly-sha: \([0-9a-f]\{40\}\) -->.*/\1/p' | tail -n 1
}

# What stops --nightly --publish before it builds: gh can't reach the repository, or the release
# with the tag "nightly" there isn't a pre-release (a nightly never turns a plain release into one, or
# touches it). Prints one problem per line, and nothing when all is well. publish_nightly asks again.
nightly_publish_problems() {
    local repo="${SILL_RELEASE_REPO:-$feed_repo}" prerelease
    if ! command -v gh >/dev/null; then
        echo "gh is not installed (brew install gh), or not on PATH."
        return 0
    fi
    if ! gh api "repos/$repo" --silent >/dev/null 2>&1; then
        echo "gh can't reach $repo: run gh auth login (in the nightly workflow: GH_TOKEN)."
        return 0
    fi
    if prerelease="$(gh api "repos/$repo/releases/tags/nightly" --jq .prerelease 2>/dev/null)" && [ "$prerelease" != true ]; then
        echo "$repo has a release with the tag nightly that is not a pre-release; a nightly never touches it. Make it a pre-release, or delete it, first."
    fi
}

# Given a release's assets as "<name><tab><created at>" lines on stdin, the stems of the nightlies
# among them, newest first, one a line: an asset named Sill-nightly-<yyyymmdd>-<sha>.dmg, .zip, or
# either with .sha256, belongs to the stem before its extension, and a stem is as new as its newest
# asset (ISO 8601 times, as GitHub gives them, sort as text). Other assets are left out.
nightly_stems() {
    awk -F '\t' '
        $1 ~ /^Sill-nightly-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9a-f]+\.(dmg|zip)(\.sha256)?$/ {
            stem = $1; sub(/\.(dmg|zip)(\.sha256)?$/, "", stem)
            if (!(stem in newest) || $2 > newest[stem]) newest[stem] = $2
        }
        END {
            n = 0
            for (s in newest) order[++n] = s
            for (i = 2; i <= n; i++) {          # newest first; the later stem first on a tie
                v = order[i]; j = i - 1
                while (j > 0 && (newest[order[j]] < newest[v] || (newest[order[j]] == newest[v] && order[j] < v))) { order[j + 1] = order[j]; j-- }
                order[j + 1] = v
            }
            for (i = 1; i <= n; i++) print order[i]
        }'
}

# Given the same lines, the names of the assets to delete so that only the $1 newest nightlies stay.
nightly_prune_names() {
    local keep="$1" listing stems
    listing="$(cat)"
    stems="$(printf '%s\n' "$listing" | nightly_stems | tail -n +"$((keep + 1))")"
    [ -n "$stems" ] || return 0
    # The stems through the environment: awk's -v refuses a value with a newline in it (macOS's awk).
    printf '%s\n' "$listing" | SILL_PRUNE_STEMS="$stems" awk -F '\t' '
        BEGIN { n = split(ENVIRON["SILL_PRUNE_STEMS"], list, "\n"); for (i = 1; i <= n; i++) old[list[i]] = 1 }
        $1 ~ /^Sill-nightly-/ { stem = $1; sub(/\.(dmg|zip)(\.sha256)?$/, "", stem); if (stem in old) print $1 }'
}

# The pre-release's notes, in Markdown, on stdout: what a nightly is, the newest build's files and
# their SHA-256, the merged pull requests ($7, a file), the earlier nightlies still there ($8, Markdown
# lines), and the comment with the commit's sha that nightly_last_sha reads.
nightly_body() {
    local repo="$1" version="$2" build="$3" stem="$4" dmg_sha="$5" zip_sha="$6" notes="$7" older="$8"
    local head date url offered
    head="$(git rev-parse HEAD)"
    # Whether this commit's Sill can take a nightly (Use nightly builds: a nightly key compiled in, plan §16).
    if grep -m1 'static let nightlyKeys' Sources/SillMenuBar/UpdateManifest.swift 2>/dev/null | grep -q '"'; then
        offered='Sill offers a nightly only to a Mac whose Settings › General has "Use nightly builds" turned on (off unless you turn it on).'
    else
        offered="Sill's update check never offers a nightly."
    fi
    date="${stem#Sill-nightly-}"
    date="${date%%-*}"
    url="https://github.com/$repo/releases/download/nightly"
    cat <<BODY
**Not a release.** A nightly is Sill for Mac built from \`main\` on a night it changed: signed with Developer ID and notarized like a release, but not tried by hand, so it can break. $offered To go back, download the release from https://getsill.app/download and replace Sill in your Applications folder: a nightly keeps its settings, permissions and paired devices where the release keeps them, so nothing has to be set up again either way.

**Newest: Sill for Mac $version ($build), ${date:0:4}-${date:4:2}-${date:6:2}, from [\`${head:0:7}\`](https://github.com/$repo/commit/$head)**

| File | SHA-256 |
|---|---|
| [$stem.dmg]($url/$stem.dmg) | \`$dmg_sha\` |
| [$stem.zip]($url/$stem.zip) | \`$zip_sha\` |

The same night's Sill for iPhone and iPad goes to TestFlight. Sill for iPhone and iPad's public beta: $nightly_testflight_link

$(cat "$notes")
BODY
    if [ -n "$older" ]; then
        printf '\n**Earlier nightlies on this page** (the newest %s are kept):\n\n%s\n' "${SILL_NIGHTLY_KEEP:-7}" "$older"
    fi
    printf '\n<!-- sill-nightly-sha: %s -->\n' "$head"
}

# --nightly --publish: the four files on the pre-release "nightly" in SILL_RELEASE_REPO (made when
# missing, from this commit; otherwise its tag moved here), the nightlies beyond the newest
# SILL_NIGHTLY_KEEP (7) deleted, then its title and notes, the sha last: a run that stops before the
# notes leaves the old sha there, so the next night builds again.
publish_nightly() {
    local zip="$1" dmg="$2" version="$3" build="$4"
    local repo="${SILL_RELEASE_REPO:-$feed_repo}" keep="${SILL_NIGHTLY_KEEP:-7}" problem head stem dir notes
    local dmg_sha zip_sha listing name names older="" kept day
    problem="$(nightly_publish_problems)"
    if [ -n "$problem" ]; then fail "$problem (The notarized files are $dmg and $zip.)"; fi
    [[ "$keep" =~ ^[1-9][0-9]?$ ]] || fail "SILL_NIGHTLY_KEEP is '$keep', not a number of nightlies from 1 to 99"
    head="$(git rev-parse HEAD)"
    stem="$(basename "$dmg" .dmg)"
    dir="$(mktemp -d "${TMPDIR:-/tmp}/sill-nightly.XXXXXX")"
    cp "$dmg" "$dir/$stem.dmg"
    cp "$zip" "$dir/$stem.zip"
    (cd "$dir" && shasum -a 256 "$stem.dmg" > "$stem.dmg.sha256" && shasum -a 256 "$stem.zip" > "$stem.zip.sha256")
    dmg_sha="$(awk '{ print $1 }' "$dir/$stem.dmg.sha256")"
    zip_sha="$(awk '{ print $1 }' "$dir/$stem.zip.sha256")"
    notes="${SILL_NIGHTLY_NOTES:-}"
    if [ -z "$notes" ]; then
        notes="$dir/notes.md"
        Scripts/nightly-notes.sh --markdown "$notes" --repo "$repo" || { rm -rf "$dir"; fail "Scripts/nightly-notes.sh couldn't write the notes. The notarized files are $dmg and $zip."; }
    fi
    [ -f "$notes" ] || { rm -rf "$dir"; fail "SILL_NIGHTLY_NOTES names $notes, which isn't a file. The notarized files are $dmg and $zip."; }
    if gh api "repos/$repo/releases/tags/nightly" --silent >/dev/null 2>&1; then
        say "Moving the tag nightly in $repo to ${head:0:12}"
        if ! gh api -X PATCH "repos/$repo/git/refs/tags/nightly" -f sha="$head" -F force=true --silent >/dev/null 2>&1; then
            echo "warning: couldn't move the tag nightly to ${head:0:12}; the notes name the commit built, which is what counts." >&2
        fi
        say "Uploading $stem's four files to the pre-release nightly in $repo"
        gh release upload nightly "$dir/$stem.dmg" "$dir/$stem.dmg.sha256" "$dir/$stem.zip" "$dir/$stem.zip.sha256" \
            --repo "$repo" --clobber \
            || { rm -rf "$dir"; fail "gh release upload failed for the pre-release nightly in $repo (its message is above). The notarized files are $dmg and $zip."; }
    else
        # A tag left behind by a deleted release would otherwise be used where it stands.
        gh api -X PATCH "repos/$repo/git/refs/tags/nightly" -f sha="$head" -F force=true --silent >/dev/null 2>&1 || true
        say "Creating the pre-release nightly in $repo, at ${head:0:12}"
        gh release create nightly "$dir/$stem.dmg" "$dir/$stem.dmg.sha256" "$dir/$stem.zip" "$dir/$stem.zip.sha256" \
            --repo "$repo" --prerelease --latest=false --target "$head" --title "Sill nightly $version ($build)" \
            --notes "Sill for Mac's nightly: the notes follow in a moment." \
            || { rm -rf "$dir"; fail "gh release create failed for the pre-release nightly in $repo (its message is above). The notarized files are $dmg and $zip."; }
    fi
    listing="$(gh api "repos/$repo/releases/tags/nightly" --jq '.assets[] | [.name, .created_at] | @tsv')" \
        || { rm -rf "$dir"; fail "couldn't list the pre-release nightly's files in $repo"; }
    names="$(printf '%s\n' "$listing" | nightly_prune_names "$keep")"
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        say "Deleting $name (the pre-release keeps the $keep newest nightlies)"
        gh release delete-asset nightly "$name" --repo "$repo" --yes \
            || echo "warning: couldn't delete $name from the pre-release nightly; the next nightly tries again." >&2
    done <<<"$names"
    while IFS= read -r kept; do
        [ -n "$kept" ] && [ "$kept" != "$stem" ] || continue
        day="${kept#Sill-nightly-}"
        day="${day%%-*}"
        older="$older- ${day:0:4}-${day:4:2}-${day:6:2}, \`${kept##*-}\`: [$kept.dmg](https://github.com/$repo/releases/download/nightly/$kept.dmg), [$kept.zip](https://github.com/$repo/releases/download/nightly/$kept.zip)"$'\n'
    done < <(printf '%s\n' "$listing" | nightly_stems | head -n "$keep")
    nightly_body "$repo" "$version" "$build" "$stem" "$dmg_sha" "$zip_sha" "$notes" "${older%$'\n'}" >"$dir/body.md"
    say "Writing the pre-release's title and notes (built from ${head:0:12})"
    day="${stem#Sill-nightly-}"
    day="${day%%-*}"
    gh release edit nightly --repo "$repo" --prerelease --latest=false \
        --title "Sill nightly $version ($build), ${day:0:4}-${day:4:2}-${day:6:2}" --notes-file "$dir/body.md" \
        || { rm -rf "$dir"; fail "gh release edit failed for the pre-release nightly in $repo: its files are up, its notes and sha are not (its message is above)."; }
    rm -rf "$dir"
    echo "Published: https://github.com/$repo/releases/tag/nightly ($stem: Sill for Mac $version ($build))"
}

# Sourced (to test its functions), the script only defines them.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
