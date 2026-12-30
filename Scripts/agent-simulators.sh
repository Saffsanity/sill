#!/bin/bash
# The agents' four simulators, made once and shared: "Sill agents Duo" (iPhone Duo, iOS 27.1, where the Duo stays),
# "Sill agents iPad mini" (iPad mini (A17 Pro)), "Sill agents iPad Pro" (iPad Pro 11-inch (M5)) and "Sill agents
# iPhone" (iPhone 17), those three on iOS 27.3, kept shut down between uses. harness-photos.sh boots one at a time and
# never any other simulator. Scripts/harness-photos/photos.py has the rules.
#   Scripts/agent-simulators.sh create    make whichever is missing (refused under 25 GB free)
#   Scripts/agent-simulators.sh create-sweep   the sweep's other devices (sweep.devices), on Noah's word alone
#   Scripts/agent-simulators.sh list      them, their state and their size on disk, and the builds kept
exec python3 "$(cd "$(dirname "$0")" && pwd)/harness-photos/photos.py" simulators "$@"
