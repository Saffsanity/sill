#!/bin/bash
# Sill Touch Probe (TEST ONLY; README.md): does macOS take a virtual HID touchscreen as a real one?
#
#   Tests/touchprobe/run.sh build            compile .build/touchprobe/Sill Touch Probe.app, signed ad hoc (no device can be made)
#   Tests/touchprobe/run.sh build --sign     the same, signed with your Apple Development identity, the HID Virtual Device
#                                            entitlement and the probe's development profile (README, "Signing")
#   Tests/touchprobe/run.sh selftest         compile and run the pure self-test: no device, no window, nothing posted
#   Tests/touchprobe/run.sh trials [OPTIONS] Noah, on macOS 27.3: open the signed probe, which makes one virtual touchscreen
#                                            at a time and touches its own window with it, on the main display, a second
#                                            one and Sill's Virtual Desktop, each if it is there; the report goes to
#                                            .build/touchprobe/reports/<time>/report.txt
#   Tests/touchprobe/run.sh lock             Noah, on macOS 27.3: what a touchscreen's touches do while this Mac is locked;
#                                            it says when to lock, taps an empty place six times, and asks what you saw
#   Tests/touchprobe/run.sh window           open the probe's window alone, no device: touch it over Sidecar for a baseline
#   Tests/touchprobe/run.sh displays         list the displays and their IDs (Sill's Virtual Desktop among them while it is on)
#   Tests/touchprobe/run.sh clean            forget any permission given to the probe, unregister the app, remove it, and say
#                                            whether any touchscreen of its is left; the reports stay
#
# OPTIONS (passed to the app): --kinds touchscreen,touchscreen-plain,touchscreen-unlabelled,pen,touchpad
# --displays main,second,virtual,ID  --steps tap,drag,pinch,corners,cancel  --settle S; and run.sh's own --anyway, to run below macOS 27.3. TOUCHPROBE_NATIVE=0 builds
# without NSIsTouchNative (mouse emulation for the probe itself); TOUCHPROBE_PROFILE=FILE names the profile.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/.build/touchprobe"
app="$out/Sill Touch Probe.app"
bin="$app/Contents/MacOS/TouchProbe"
team=9B2KKVM937
bundle_id=me.saffer.sill.touchprobe
entitlement=com.apple.developer.hid.virtual.device
sources=("$here/Descriptors.swift" "$here/Script.swift" "$here/Report.swift" "$here/Sender.swift" "$here/Probe.swift" "$here/main.swift")
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

usage() { sed -n '4,23p' "$0" | sed 's/^# \{0,1\}//' >&2; }

# The probe's development profile: TOUCHPROBE_PROFILE, else Tests/touchprobe/TouchProbe.provisionprofile (git ignores
# it), else one Xcode downloaded whose application identifier is the probe's.
find_profile() {
    if [ -n "${TOUCHPROBE_PROFILE:-}" ]; then echo "$TOUCHPROBE_PROFILE"; return; fi
    if [ -f "$here/TouchProbe.provisionprofile" ]; then echo "$here/TouchProbe.provisionprofile"; return; fi
    local dir f
    for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
        [ -d "$dir" ] || continue
        for f in "$dir"/*.provisionprofile; do
            [ -f "$f" ] || continue
            local probe_plist
            probe_plist="$(mktemp)"
            security cms -D -i "$f" -o "$probe_plist" 2>/dev/null || true
            if [ "$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$probe_plist" 2>/dev/null)" = "$team.$bundle_id" ]; then
                rm -f "$probe_plist"; echo "$f"; return
            fi
            rm -f "$probe_plist"
        done
    done
}

build() {
    local sign=0
    [ "${1:-}" = --sign ] && sign=1
    local identity="" profile="" tmp=""
    if [ "$sign" = 1 ]; then
        # Everything about the signing is checked before anything compiles, so a missing profile costs nothing.
        identity="${TOUCHPROBE_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/"Apple Development: / { print $2; exit }' || true)}"
        [ -n "$identity" ] || { echo "error: no Apple Development identity in the keychain (Xcode › Settings › Accounts makes one)" >&2; exit 1; }
        profile="$(find_profile)"
        [ -n "$profile" ] && [ -f "$profile" ] || {
            echo "error: no development profile for $team.$bundle_id: make one (README, \"Signing\") and save it as $here/TouchProbe.provisionprofile" >&2; exit 1; }
        tmp="$(mktemp -d)"
        security cms -D -i "$profile" -o "$tmp/p.plist" 2>/dev/null || { rm -rf "$tmp"; echo "error: $profile could not be decoded" >&2; exit 1; }
        # What macOS checks at launch, checked here first: the profile grants each entitlement the file asks for, with
        # the same value; lists this Mac; has not expired. (As Scripts/make-app.sh does for Sill.app.)
        local key want got
        for key in com.apple.application-identifier com.apple.developer.team-identifier "$entitlement"; do
            want="$(/usr/libexec/PlistBuddy -c "Print :$key" "$here/TouchProbe.entitlements")"
            got="$(/usr/libexec/PlistBuddy -c "Print :Entitlements:$key" "$tmp/p.plist" 2>/dev/null || echo nothing)"
            if [ "$got" != "$want" ]; then
                rm -rf "$tmp"
                echo "error: the profile $(basename "$profile") grants $key '$got', not '$want'; the probe would be killed at launch." >&2
                [ "$key" = "$entitlement" ] && echo "       Its App ID needs \"HID Virtual Device (development)\" ticked under Additional Capabilities, then a new profile." >&2
                exit 1
            fi
        done
        local udid
        udid="$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Provisioning UDID/ { print $2; exit }')"
        if [ -n "$udid" ] && ! plutil -extract ProvisionedDevices xml1 -o - "$tmp/p.plist" 2>/dev/null | grep -q "<string>$udid</string>"; then
            rm -rf "$tmp"; echo "error: the profile does not list this Mac ($udid): add it under Devices, then make the profile again." >&2; exit 1
        fi
        local exp
        exp="$(plutil -extract ExpirationDate raw -o - "$tmp/p.plist" 2>/dev/null || true)"
        if [ -n "$exp" ] && [ "$(TZ=UTC date -j -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s 2>/dev/null || echo 0)" -le "$(date +%s)" ]; then
            rm -rf "$tmp"; echo "error: the profile expired on $exp" >&2; exit 1
        fi
    fi
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS"
    cp "$here/Info.plist" "$app/Contents/Info.plist"
    if [ "${TOUCHPROBE_NATIVE:-1}" = 0 ]; then /usr/libexec/PlistBuddy -c 'Delete :NSIsTouchNative' "$app/Contents/Info.plist"; fi
    xcrun --sdk macosx swiftc -swift-version 5 -O -target arm64-apple-macos15.0 \
        -framework AppKit -framework ColorSync -framework CoreHID -framework IOKit -framework Security \
        "${sources[@]}" -o "$bin"
    if [ "$sign" = 0 ]; then
        codesign --force --sign - "$app"
        echo "built $app (ad hoc: no entitlement, so it can show its window but never make a device)"
        return
    fi
    cat "$profile" > "$app/Contents/embedded.provisionprofile"
    codesign --force --entitlements "$here/TouchProbe.entitlements" --sign "$identity" "$app"
    # The certificate that signed it must be one the profile lists, or macOS kills it at launch.
    local signer=none listed="" j=0 cert
    codesign -d --extract-certificates="$tmp/signer" "$app" 2>/dev/null || true
    [ -f "$tmp/signer0" ] && signer="$(shasum -a 1 "$tmp/signer0" | awk '{ print toupper($1) }')"
    while cert="$(plutil -extract "DeveloperCertificates.$j" raw -o - "$tmp/p.plist" 2>/dev/null)"; do
        listed="$listed $( { printf '%s' "$cert" | base64 --decode | shasum -a 1 | awk '{ print toupper($1) }'; } 2>/dev/null || true)"
        j=$((j + 1))
    done
    rm -rf "$tmp"
    case " $listed " in
        *" $signer "*) ;;
        *) rm -rf "$app"; echo "error: the profile does not list the certificate that signed the probe ($signer): make the profile again with this Mac's Apple Development certificate ticked" >&2; exit 1 ;;
    esac
    codesign -d --entitlements - "$app" 2>/dev/null | grep -q "$entitlement" || { echo "error: the signature lacks $entitlement" >&2; exit 1; }
    echo "built $app (signed by $identity with $entitlement, profile $(basename "$profile"))"
}

selftest() {
    mkdir -p "$out"
    xcrun --sdk macosx swiftc -swift-version 5 -O -target arm64-apple-macos15.0 \
        "$here/Descriptors.swift" "$here/Script.swift" "$here/Report.swift" "$here/selftest/main.swift" -o "$out/selftest"
    "$out/selftest"
}

# Opens the app through LaunchServices (as a person's double-click would), waits for it to quit, then adds what the
# system log said about HID, touch and the probe while it ran.
launch() {
    local stamp dir logger
    stamp="$(date +%Y%m%d-%H%M%S)"
    dir="$out/reports/$stamp"
    mkdir -p "$dir"
    # Followed live, since macOS keeps its info and debug lines only a moment: what it says of the touchscreen is there.
    /usr/bin/log stream --style compact --level debug --predicate \
        'subsystem BEGINSWITH "com.apple.CoreHID" OR process == "tccd" AND eventMessage CONTAINS[c] "touchprobe"
         OR eventMessage CONTAINS[c] "Sill Touch Probe" OR eventMessage CONTAINS "displayUUID"
         OR ((process == "WindowServer" OR process == "loginwindow") AND (eventMessage CONTAINS[c] "digitizer" OR eventMessage CONTAINS[c] "touch"))' \
        > "$dir/system.log" 2>/dev/null &
    logger=$!
    sleep 1
    # Ctrl-C here stops the probe too (its SIGTERM handler ends the trial, drops the device and writes the report).
    trap 'pkill -TERM -f "Sill Touch Probe.app/Contents/MacOS/TouchProbe" || true' INT
    open -W -n "$app" --args "$@" --out "$dir" || true
    trap - INT
    sleep 1
    kill "$logger" 2>/dev/null || true
    wait "$logger" 2>/dev/null || true
    {
        echo
        echo "What macOS said about the touchscreen (from its log):"
        local line n said=0
        for line in "digitizer added for display" "digitizer removed for display" "no usable displayUUID" "malformed displayUUID" "unsupported service"; do
            n="$(grep -c "$line" "$dir/system.log" || true)"
            [ "$n" = 0 ] || { echo "  \"$line\": $n times"; said=1; }
        done
        [ "$said" = 1 ] || echo "  nothing. It may not log this; the trials above are then the only answer."
        echo
        echo "System log while it ran (the first 200 lines; all of it in system.log):"
        grep -v '^Timestamp\|^Filtering' "$dir/system.log" | head -200 | cut -c1-300 || true
    } >> "$dir/report.txt"
    report="$dir/report.txt"
}

show() {
    echo "report: $report"
    sed -n '1,/^System log while it ran/p' "$report" | sed '$d'
}

# The trials' and the lock trial's conditions: the signed build, on macOS 27.3.
ready() {
    [ -x "$bin" ] || { echo "error: build it first: $0 build --sign" >&2; exit 1; }
    codesign -d --entitlements - "$app" 2>/dev/null | grep -q "$entitlement" \
        || { echo "error: this build has no $entitlement: $0 build --sign (README, \"Signing\")" >&2; exit 1; }
    local version
    version="$(sw_vers -productVersion)"
    if [ "$1" = 0 ] && [ "$(printf '%s\n27.3\n' "$version" | sort -V | head -1)" != 27.3 ]; then
        echo "error: the probe is for macOS 27.3 or later and this Mac has $version; add --anyway to run it here all the same" >&2; exit 1
    fi
}

# One question after the lock trial, its answer written into the report: only a person sees the lock screen.
ask() {
    local answer=""
    printf '%s ' "$1"
    read -r answer || true
    echo "  $1 ${answer:-(no answer)}" >> "$report"
}

case "${1:-}" in
    build) shift; build "$@" ;;
    selftest) selftest ;;
    trials)
        shift
        anyway=0; args=()
        for a in "$@"; do if [ "$a" = --anyway ]; then anyway=1; else args+=("$a"); fi; done
        ready "$anyway"
        launch --send ${args[@]+"${args[@]}"}
        show
        ;;
    lock)
        ready 0
        launch --send --lock
        { echo; echo "What the person saw:"; } >> "$report"
        ask "While it was locked, did the lock screen react to the taps, for example the password field coming up by itself? (y/n, or words)"
        ask "Did anything else happen on the lock screen? (n, or words)"
        show
        ;;
    window)
        shift
        [ -x "$bin" ] || build >/dev/null
        launch "$@"
        show
        ;;
    displays)
        [ -x "$bin" ] || build >/dev/null
        "$bin" --list-displays
        ;;
    clean)
        # A permission macOS asked for the probe, if it did, goes first: tccutil knows the app only while it is there.
        if [ -d "$app" ]; then
            tccutil reset All "$bundle_id" >/dev/null 2>&1 || true
            "$lsregister" -u "$app" 2>/dev/null || true
        fi
        rm -rf "$app" "$out/selftest"
        echo "removed the app and any permission it had; its reports are still in $out/reports"
        if ioreg -c IOHIDUserDevice -r -l -w0 2>/dev/null | grep -q '"Product" = "Sill Touch Probe'; then
            echo "WARNING: a touchscreen of the probe's is still there: quit Sill Touch Probe, then run this again" >&2; exit 1
        fi
        echo "no touchscreen of the probe's is left on this Mac"
        ;;
    *) usage; exit 2 ;;
esac
