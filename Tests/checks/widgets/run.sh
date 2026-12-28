#!/bin/bash
# The laptop widgets' wire (Widgets.swift) and what Spotify says and is asked (SpotifyNews.swift). Runs no script.
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
python3 "$here/../module.py" "$name" "$root" "$out/check"
