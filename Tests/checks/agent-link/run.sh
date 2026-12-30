#!/bin/bash
# The AI agents' two ends for real (docs/mcp-plan.md, issue #479): this check's program is Sill's end (AgentServer, with
# the stand-in hands, which touch nothing) and starts itself again as `--mcp` (AgentCommand), as an AI app would. They
# meet over a socket file in a folder of the check's own; no network, no screen, no permission, no event.
#   Tests/checks/agent-link/run.sh             compile and run the check
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
rm -f "$out/check"
S=Sources/SillMenuBar
swiftc -O "$S/LocalSocket.swift" "$S/AgentTools.swift" "$S/MCPFront.swift" "$S/AgentPolicy.swift" "$S/AgentWire.swift" \
    "$S/AgentLink.swift" "$S/AgentStandIn.swift" "$here/main.swift" -o "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
alone   # a second is the most a stop may take, and ten steps a second are counted
"$out/check"
