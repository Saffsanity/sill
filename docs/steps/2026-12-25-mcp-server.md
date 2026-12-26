**AI agents, step 1: the way in, with nothing behind it yet (2026-12-25, branch `mcp-server` from main at 6f4f3c6).**
Issue #479; the plan is docs/mcp-plan.md (pull request #577, not merged), whose §6 step 1 this is. Noah, 2026-12-25:
"Have an agent start on the MCP server." Nothing a person sees and nothing in Sill.app changes: it opens no socket, and
`Sill --mcp` there says it takes no agents and ends.

What it has:
- `Sill --mcp` (`AgentCommand`): the Model Context Protocol on stdin and stdout in both eras, by hand, Foundation alone.
- The running Sill's end (`AgentServer`), over a socket file in a folder only this user can enter. Each end checks the
  other's user and code signature at the start and again before each step. Nothing listens on a network.
- Eleven tools (`AgentTools`), one table for the schemas and for the check of the arguments, which both ends make.
- The rules (`AgentPolicy`), asked before a step, right before each look or event, and again before its answer is told.
- `AgentHands`, the seam for what looks and acts. Only `AgentStandIn` is behind it, which touches nothing.
- `LocalSocket`: TerminalPairingLink's socket code, moved out so both share it. Its behaviour is meant to be unchanged,
  but for a line over 64 KB, which now is dropped whole and reported instead of read as the end of the connection.

Decided here:
- Darken this Mac's screen refuses an agent everything (the task's rule). The plan's §5 let it go on with what was
  allowed before; a dark Mac shows nobody what an agent does.
- The question comes at an agent's first step, not when the AI app starts the command: AI apps start every command
  they know when they open.
- After a no, no answer, a stop or a question taken back, no agent is asked about for 60 s, so a program that keeps
  coming back can't wear the person down. A no and a stop hold for the connection; after no answer it may ask again.
- `own_desktop` and `send_file` are not among the tools: one waits for §9's question 6, the other is step 6's.
- Not built, because §9's answers decide them: Always Allow, which apps ask first, the pause, SSH.
- Who started the command (its parent's signature) comes with the question that shows it. Until then the name an AI app
  gives itself is only logged, in quotes and cut to harmless characters.

From the specification, where the plan's scratch proof differed: a request without `clientCapabilities` is refused
(-32602), an id must be text or a whole number, and an error with no readable id leaves the id out.

Known limit: protocol version 2025-03-26 let several messages share a line; that is refused, as no later version has it.

The gate's first run (2026-12-25, 20:23, ed36888f7): 21 of 23 held, "a lock ends a step under way" and "and holds" did not. Read on
2026-12-26:
- The test's own fault: its device spoke no TLS and the door refused it, so no device was ever there, and a test host reads the
  lock's stand-in file once a second only while one is. The gate now connects over TLS, says that a device is there, and wants
  its frames ("a device streamed meanwhile" had passed on none).
- On a real Mac a lock is told by macOS, to SessionLock's gate at once, with or without a device. But the look once a second
  that backs that up for devices was not there for an agent. Each of an agent's steps and events now makes its own look
  (`SessionLock.unlockedNow`), whoever is connected.
- New, `live.py lock`: no device at all; the screen's lock by macOS's own road (a notify name of the test's), then another
  user's screen, each with a step under way that must end within a second.

2026-12-26: the gate's test host has no icon in the menu bar any more (`AgentHost.isGate`): the gate runs on the Mac somebody
works at, and showed a second Sill there for as long as it ran. Sill.app is unchanged by it.

The gate's second run (2026-12-26, 12:19, 91a6ae37e): 31 of 32 held, among them that a lock ends a step under way within 0.05 s, with a
device and with none, and another user's screen within 0.02 s. The one: the agent did not go on at its first step after the other user
left. The test's own fault: that stand-in is a file, which tells nobody, and with no device nothing looks at it; the step was the first
to look, so the unlock's settle ran from there. The gate now says so (refused once, then on). And its hosts write their log beside the
gate's own files (`-SillLogFile`), no longer into this Mac's Sill.log, where the test's device read as one of Noah's.
