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
