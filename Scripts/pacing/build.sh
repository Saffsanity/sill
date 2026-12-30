#!/bin/bash
# Builds the pacing harness's two hosts (run.sh's first step; see its header): BASE's
# Sources/SillHost/StreamServer.swift and the working tree's, each with the neighbours it compiles
# with, its own Sources/StreamProtocol and Scripts/pacing/main.swift (the fake encoder), as two
# throwaway SwiftPM packages under .build/pacing/{base,new} (git-ignored). Nothing is copied into
# the repository, so nothing drifts. A file is rewritten only when it changed, so a second build is
# quick. Refuses a binary that links VideoToolbox, ScreenCaptureKit, CoreMedia or AVFoundation: the
# harness never touches the Mac's encoder. Each side's copy of StreamServer.swift gets the harness's
# queue line (instrument.py: the largest queue each client reached, printed at each sweep), the same
# on both sides and never in the repository.
#   Scripts/pacing/build.sh [BASE]     BASE: a commit, branch or tag (default origin/main)
#   Scripts/pacing/build.sh --new-only   the working tree's alone (run.sh --weak and --below-low compare with no base)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/.build/pacing"
new_only=0; if [ "${1:-}" = "--new-only" ]; then new_only=1; shift; fi
base="${1:-origin/main}"
cd "$root"
git rev-parse --verify --quiet "$base^{commit}" > /dev/null || { echo "build.sh: no commit '$base'" >&2; exit 2; }

# StreamServer.swift and what it compiles with (a file BASE lacks is left out; if StreamServer
# needed it, the build says so). Since pairing at home (PR #37) StreamServer's TLS home door is a
# `Door`, which brings DoorPolicy, HostIdentity's trust snapshot, CableLink and PairingWindow's
# AskLimits; the harness never builds one (its own door serves every session). Since away from home
# (PR #39) it judges each device's link (LinkJudge). Since a revoked session's receive loop hands on
# only what lets go of a key or a button (security scan finding 10), it reads RevokedInput (KeyStrokes).
# Since #443 a home client's frames are HomePacing's, and since 2026-11-29 who is too far behind is
# Backlog's (docs/steps/2026-11-29-home-pacing.md). Since the darkening (PR #400) how a device left is
# DarkenPolicy's, which brings PrivacyPolicy, HostConfig, VirtualDesktopSize and TestHooks, and a revoked
# device's pen is PenTablet's; since #536 and #567 a listener tried again is ListenerRetry's and
# ServiceRefresh's; and since fix-door the icons and thumbnails of a device away wait in CatalogHold.
host_files=(StreamServer Backlog CableLink CatalogHold ClientLink DarkenPolicy DeviceGate DeviceNote DirectRest Door DoorPolicy HomePacing HostConfig
            HostIdentity HostLog InterfaceSnapshot KeyStrokes LineBudget LinkJudge ListenerRetry LockPolicy OriginPolicy PairingWindow PenTablet TextFocusWhy
            PointerControl PointerWatch PrivacyPolicy RefusalSummary ServiceRefresh StallRun Stats TestHooks VirtualDesktopSize)
# The Mac's sound (docs/audio-plan.md H6): where a side has these, they are compiled in with SILL_AUDIO
# defined, and main.swift's --audio runs the test tone through the real pipeline and send path. A side
# with Sources/SillAudio (the sound's code both apps share: the encoder and the packetizer among it) has
# the second list, and SillAudio whole as a target of its own, as in the real package.
audio_files=(AudioPipeline AudioPacketizer AudioEncoder SyntheticAudio TestTone)
audio_files_lib=(AudioPipeline AudioSourceRule SyntheticAudio TestTone)
# Whether a hello takes the Mac's text focus (kind 64, #500) is TextFocusPolicy's; a side before it lacks the file.
host_files+=(TextFocusPolicy TextPlacePolicy)
# Whether any device hears the sound (StreamServer, 2026-12-26) is AudioIdle's; a side before it lacks the file.
host_files+=(AudioIdle)
# What a device's hello says of native touch (kind 57, #682: StreamServer) is NativeTouchPolicy's, with the two files it needs; a side before it lacks the file.
host_files+=(NativeTouchPolicy TouchscreenReports CaptureScale)
# What macOS's network filter says as devices can't connect (#704: Door) is FilterLog's, by FilterSigns.
host_files+=(FilterLog FilterSigns)
# Why a device's input goes nowhere (#730) is LostInput's, which NativeTouchPolicy names.
host_files+=(LostInput)
host_files+=(DevicePace)
# When silence rests (AudioPipeline and StreamServer, 2026-12-23) is AudioQuiet's; a side before it lacks the file.
host_files+=(AudioQuiet)
# How long a sound start is waited for (AudioPipeline's AudioStart, #706) is AnswerWithin's.
host_files+=(AnswerWithin)
# A test host's made-up weak link (StreamServer.weakLink, 2026-12-28) is TestLink's; a side before it lacks the file.
host_files+=(TestLink)
# When a device's round trips jump (StreamServer, 2026-12-30) is RoundTripJumps', with what it reads of the Mac; a side before it lacks the files.
host_files+=(RoundTripJumps RadioState+Read)
# The Mac's Wi-Fi channel and whether AWDL is on (StreamServer.radio, 2026-12-30) are RadioAir's and RadioWatch's.
host_files+=(RadioAir RadioWatch)

# put DEST: stdin to DEST, only if it differs.
put() {
    local dest="$1" tmp
    tmp="$(mktemp "$out/.put.XXXXXX")"
    cat > "$tmp"
    if cmp -s "$tmp" "$dest" 2> /dev/null; then rm -f "$tmp"; else mkdir -p "$(dirname "$dest")"; mv "$tmp" "$dest"; fi
}

# side NAME REF: the package for REF ("" = the working tree).
side() {
    local name="$1" ref="$2" pkg="$out/$1" f keep=() sound=1 lib=0
    mkdir -p "$pkg/Sources/StreamProtocol" "$pkg/Sources/Harness"
    if [ -z "$ref" ]; then [ -d Sources/SillAudio ] && lib=1
    else git cat-file -e "$ref:Sources/SillAudio" 2> /dev/null && lib=1; fi
    local sound_files=("${audio_files[@]}")
    [ "$lib" = 1 ] && sound_files=("${audio_files_lib[@]}")
    for f in "${sound_files[@]}"; do
        if [ -z "$ref" ]; then [ -f "Sources/SillHost/$f.swift" ] || sound=0
        else git cat-file -e "$ref:Sources/SillHost/$f.swift" 2> /dev/null || sound=0; fi
    done
    [ "$sound" = 1 ] || lib=0
    # StreamProtocol, whole, and SillAudio, whole, where the sound is compiled in from it.
    local libs=(StreamProtocol) dir
    [ "$lib" = 1 ] && libs+=(SillAudio)
    for dir in "${libs[@]}"; do
        mkdir -p "$pkg/Sources/$dir"
        if [ -z "$ref" ]; then
            for f in "Sources/$dir"/*.swift; do put "$pkg/$f" < "$f"; keep+=("$pkg/$f"); done
        else
            while IFS= read -r f; do
                case "$f" in *.swift) git show "$ref:$f" | put "$pkg/$f"; keep+=("$pkg/$f") ;; esac
            done < <(git ls-tree --name-only "$ref" "Sources/$dir/")
        fi
    done
    local files=("${host_files[@]}")
    [ "$sound" = 1 ] && files+=("${sound_files[@]}")
    for f in "${files[@]}"; do
        local src="Sources/SillHost/$f.swift" dest="$pkg/Sources/Harness/$f.swift"
        # StreamServer.swift with the harness's queue line (instrument.py), every other file as it is.
        local filter=(cat)
        [ "$f" = StreamServer ] && filter=(python3 "$here/instrument.py")
        if [ -z "$ref" ]; then
            [ -f "$src" ] || continue
            "${filter[@]}" < "$src" | put "$dest"
        else
            git cat-file -e "$ref:$src" 2> /dev/null || continue
            git show "$ref:$src" | "${filter[@]}" | put "$dest"
        fi
        keep+=("$dest")
    done
    python3 "$here/instrument.py" --helper | put "$pkg/Sources/Harness/PacingQueue.swift"
    keep+=("$pkg/Sources/Harness/PacingQueue.swift")
    put "$pkg/Sources/Harness/main.swift" < "$here/main.swift"
    keep+=("$pkg/Sources/Harness/main.swift")
    # A StreamServer from before pairing at home (PR #37) serves a session as `serve(_:route:)`, its
    # home route without a peer; main.swift calls whichever this side's has. One that judges each
    # device's link (LinkJudge, away from home, PR #39) has onClientLinkChanged: main.swift's Link
    # lines compile under LINK_JUDGE (summarize.py reads the new build's). One with the sound's files
    # compiles them under SILL_AUDIO.
    local defines="" settings=""
    if ! grep -q 'func serve(_ connection: NWConnection, route: ClientRoute, hello: Hello?' "$pkg/Sources/Harness/StreamServer.swift"; then
        defines='.define("PACING_SERVE_BEFORE_HOME_PAIRING")'
    fi
    if grep -q 'var onClientLinkChanged' "$pkg/Sources/Harness/StreamServer.swift"; then
        defines="${defines:+$defines, }.define(\"LINK_JUDGE\")"
    fi
    if grep -q 'var weakLink: TestLinkShape' "$pkg/Sources/Harness/StreamServer.swift"; then
        defines="${defines:+$defines, }.define(\"TEST_LINK\")"
    fi
    if [ "$sound" = 1 ]; then defines="${defines:+$defines, }.define(\"SILL_AUDIO\")"; fi
    if [ -n "$defines" ]; then settings=", swiftSettings: [$defines]"; fi
    local targets='        .target(name: "StreamProtocol"),' deps='"StreamProtocol"'
    if [ "$lib" = 1 ]; then
        targets="$targets
        .target(name: \"SillAudio\"),"
        deps='"StreamProtocol", "SillAudio"'
    fi
    put "$pkg/Package.swift" <<SWIFT
// swift-tools-version:5.9
// Generated by Scripts/pacing/build.sh: the pacing harness's host. Named "sill" like the real
// package, so the host files' \`package\` access compiles unchanged.
import PackageDescription
let package = Package(
    name: "sill",
    platforms: [.macOS(.v14)],
    targets: [
$targets
        .executableTarget(name: "Harness", dependencies: [$deps]$settings),
    ]
)
SWIFT
    # Whatever an earlier build left that this one does not have.
    while IFS= read -r f; do
        local k found=0
        for k in "${keep[@]}"; do [ "$k" = "$f" ] && found=1 && break; done
        [ "$found" = 1 ] || rm -f "$f"
    done < <(find "$pkg/Sources" -name '*.swift')
    echo "==> $name: StreamServer.swift of ${ref:-the working tree} (md5 $(md5 -q "$pkg/Sources/Harness/StreamServer.swift"))$([ "$sound" = 1 ] && echo ", with the sound")$([ "$lib" = 1 ] && echo " (SillAudio)")"
    if ! swift build -c release --package-path "$pkg" > "$out/$name-build.log" 2>&1; then
        grep -E 'error:' "$out/$name-build.log" | head -20 >&2 || true
        echo "build.sh: the $name harness did not build; the log is $out/$name-build.log" >&2
        exit 1
    fi
    local bin="$pkg/.build/release/Harness"
    if otool -L "$bin" | grep -Eq 'VideoToolbox|ScreenCaptureKit|CoreMedia|AVFoundation'; then
        echo "build.sh: $bin links a media framework; refusing it" >&2
        rm -f "$bin"
        exit 1
    fi
    echo "    $bin"
}

mkdir -p "$out"
[ "$new_only" = 1 ] || side base "$base"
side new ""
