#!/bin/bash
# What the host reckons of devices that are only its trackpad (TrackpadSessions.swift): viewers, clicks, held buttons.
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
python3 "$here/../module.py" "$name" "$root" "$out/check"
