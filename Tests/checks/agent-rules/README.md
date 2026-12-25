# `agent-rules`

**Checks:** what an AI agent may do on this Mac through Sill, and how it is spoken to (docs/mcp-plan.md, issue #479). The rules: who is let in, a locked Mac, another user's screen, a dark screen, the switch and a stop refusing every tool, Look Only, the apps out of reach (Sill, Passwords, Keychain Access, macOS's own questions), password fields, a place that isn't known, the question's answers and the quiet after a no, the pace, the log's lines. The tools: their list and schemas, and each argument's check, from one table. The protocol: both eras (2026-07-28 with its `_meta`, and `initialize` before it), broken and foreign messages, ids, calls given up. And the lines between the command and Sill

**Compiles:** `Sources/SillMenuBar/` `AgentTools.swift`, `MCPFront.swift`, `AgentPolicy.swift`, `AgentWire.swift` (`build.sh`; Foundation only)
