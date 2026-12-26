# AI agents: an MCP server in Sill for Mac — the plan

2026-12-21, issue #479. No code yet: this file and its step file are the whole branch. Read against main at 43765e5
and, where named, open drafts. MCP is the Model Context Protocol, the way an AI app is given tools; its current
revision is 2026-07-28.

Noah, on #479: "I'd like to do this as an MCP server built into Sill for Mac, using Cua Driver for the control side,
so an agent can use the Mac in the background while Sill shows you what it is doing from your iPhone or iPad. Off by
default, with its own toggle and a row in Permissions." This plan keeps to that. On Cua Driver it found three things
he should know before it goes into the app (§3), so it asks once more, with a suggestion.

## In short

- An AI app on the Mac starts `Sill --mcp`, a small command inside Sill for Mac itself. It passes the agent's requests
  to the Sill that is running, which asks you, checks every step against its rules, does it, and writes it down.
- Nothing listens on the network, nothing new is needed from the wire for the first version, and no server is run.
- An agent gets thirteen tools: see the windows, take a picture, read a window's controls, click, drag, scroll, type,
  press keys, use the menus, open an app, work on the Virtual Desktop, wait, send you a file.
- Off until you turn it on at the Mac. Each AI app asks once. Terminals and System Settings ask each time. Passwords,
  a locked Mac and Sill itself are out of reach. Touch anything and the agent pauses.
- A first version for the Mac alone: about five agent runs. With the iPhone and iPad side and the Virtual Desktop:
  eight. Everything here: ten.
- Seven decisions are Noah's (§9). The first is Cua Driver.

## 1. What it is for

What a person says to an agent that has only a terminal today, and gets stuck on:

- "Export these twelve drawings as PDF from the app I made them in." The app has no command line.
- "Find why this window looks wrong." The agent that wrote an app can look at it, click through it and check its fix.
- "Copy the figures from this old program into my spreadsheet."
- "Do it while I'm out": the person watches from the iPhone, and stops it from there.

Where a tool made for the job exists (a command, an app's own connector, a browser tool), an agent should use that: it
is faster and safer than a pointer. And an agent can already be given a Mac's pointer without Sill, Cua Driver by
itself being one way. What only Sill adds:

| Sill has | So an agent's work |
|---|---|
| The stream to the iPhone and iPad | can be watched, from the couch or away, and (§6, step 4) paused and approved there |
| Screen Recording and Accessibility, once | needs no second app in macOS's privacy lists |
| The lock's rules (`LockPolicy`) | stops the moment the Mac locks |
| The Virtual Desktop | can happen on a desktop beside the person's own, where a window is never covered |
| `InputInjector`, `MenuReader`, `WindowCatalog`, `VirtualDesktopApps` | is mostly code that exists: input, menus, windows, opening an app there |

A window that is fully covered stops drawing (docs/steps/2026-09-22-milestone-1.md, "Learned"), so a picture of it can
be old. That is why the Virtual Desktop matters here for more than politeness.

## 2. The shape

| | (a) A command in Sill for Mac, over stdio | (b) A client like an iPhone, over the wire | (c) A web server in Sill for Mac, on 127.0.0.1 |
|---|---|---|---|
| How | The AI app starts `Sill --mcp`; that talks to the running Sill through a private socket file | A program pairs, streams, and sends kind 8 input | The AI app sends HTTP to a port on this Mac |
| New code | Small: the protocol by hand is 101 lines (below), and the socket exists in draft #543 | Large: TLS, pairing, the wire and an HEVC decoder in one more program | Medium: an HTTP server, tokens, origin checks, a place to keep tokens |
| The wire | Nothing | Nothing for a start, then a way to say "I am an agent" | Nothing |
| macOS permissions | Sill's own two; the command needs none, as it only passes messages | None on its side | Sill's own two |
| Who can reach it | A program of this user on this Mac, which Sill identifies by its code signature | Any paired device | Anything on the Mac that can open a port, web pages included unless every check is right |
| The catch | The agent must run on the Mac, or come in over SSH | **It takes the picture away from the person** | A port, and a secret in a settings file |

**(a) is the pick.** Why not the others:

- **(b)** Sill has one stream at a time: `StreamCoordinator.active` is one source for every device. An agent that
  picks a window changes what the iPhone shows. It would also keep the Mac's one video encoder running to get a still
  every few seconds, and could not read a window's controls. Its gain, an agent on another machine, (a) has too: the
  AI app's command becomes `ssh your-mac /Applications/Sill.app/Contents/MacOS/Sill --mcp`. That should cover what the
  issue asks for (agents on one machine using another over a private network) with the person's own SSH and nothing of
  Sill's listening.
- **(c)** gains only AI apps that speak HTTP and not stdio. The issue asks for "127.0.0.1 only, with a separate token
  for each agent"; a socket file is stricter on both counts: no port at all, and a signature instead of a token to
  copy.

**What "Apple frameworks only, no servers, no costs" means for speaking MCP.** Over stdio it is one JSON message a
line. Proof, written for this plan in Swift with Foundation alone (kept outside the repository):

- 101 lines, comments included, for the protocol; 114 KB compiled, with the thirteen tools' descriptions and a
  stand-in.
- It speaks both of the protocol's eras: 2026-07-28, which has no handshake and says its version in every request, and
  `initialize` with 2025-11-25, 2025-06-18, 2025-03-26 and 2024-11-05, which older AI apps use.
- 61 checks passed against a Python client written for it. No real AI app has been connected yet.

**The pieces**

```
AI app ──stdin/stdout──▶ Sill --mcp ──socket file, 0700──▶ Sill for Mac: who? may it? ▶ hands ▶ the Mac
         MCP, both eras   (MCPFront)     one JSON a line      (AgentGate, AgentPolicy)      │
iPhone, iPad ◀──────────────── the stream, as today ───────────────────────────────────────┘
```

- `Sill --mcp` holds the protocol and nothing else. It keeps answering while Sill restarts for an update, says "Open
  Sill on this Mac" when it is not running, and never starts it.
- The socket is #543's (`TerminalPairingLink`): a folder only this user can enter, and each end checks that the other
  is Sill's own signed program. This work makes that part shared, so #543 merges first.
- **Hands** is a seam: a protocol with looking, reading and acting in it. Sill's own implementation, a test host's,
  and Cua Driver's if it comes. Everything in §5 sits in front of it, so no choice of hands weakens a rule.

## 3. The hands, and Cua Driver

macOS has one pointer and one place the keyboard goes. That, not the picture, is the hard part of "in the background".
The Virtual Desktop does not change it: a click there still brings the pointer over and takes the keyboard.

| Way to act | Moves the person's pointer or keyboard | Works in | Who has it |
|---|---|---|---|
| Accessibility: press this button, set this field, choose this menu item | No | Apps that describe their controls: most Mac apps, less so games and canvases | Apple's API; Sill uses it for menus and window sizes |
| The real pointer and keys, as an iPhone's touches arrive today | Yes | Everything | `InputInjector` |
| Events handed to one app behind the person's back | No | Most apps, web views and Electron included; not menus in a covered window, nor hover | Private macOS calls. Cua Driver has them |

**Cua Driver** (MIT, written in Rust; read on 2026-12-21 at 001a81ea, not run) does the third row well: its own test
ledger counts 145 of 145 macOS cases as passed (most done, a few refused as they should be). It is built to be
embedded, with the embedding app's permissions. What Noah should know:

1. **It would be Sill's first outside dependency.** CLAUDE.md allows one only by a decision in docs/BRIEF.md, and the
   privacy policy says "no code from third parties (SDKs) in either app". Both would have to change.
2. **Its telemetry is on by default**, sent to PostHog in the EU, without contents. A variable turns it off, and Sill
   would have to set it always. The policy says "No analytics".
3. **Its usual embedding opens a hole.** The app starts Cua's own process with a socket, and that socket accepts any
   program of the same user (`authenticate_unix_peer` compares the user ID alone). Any program could then see the
   screen and click with Sill's permissions, past every rule in §5. Its in-process library (a C interface, no socket)
   avoids this, so that is the only way Sill should take it; Sill then draws the marker of §5 itself.

And two costs: its macOS command line is a 13.6 MB download for Apple silicon, where all of Sill 0.7.0 is 9.0 MB (the
library alone was not measured), and it changes fast: at least six releases on December 20 and 21. Sill would pin one,
build it from source and sign it.

**Suggestion: Sill's own hands first (rows one and two), Cua Driver tried behind the same seam next.** Nothing is lost
if Cua comes: the protocol, the gate, the settings, the log and the device's side are needed either way, because Cua's
own modes know nothing of Sill's lock, its log or who asked. The trial (§6, step 5) then has a real question to
answer: how often does Sill's own way have to take the pointer, and does Cua cure that on Noah's Mac?

How Sill's own hands choose: a control by Accessibility when it has the action; else the real pointer, but only when
nobody has used the Mac or a device for 3 s, otherwise the tool answers "The person is using this Mac. Try again in a
few seconds, or read the window and use an element."

## 4. The tools

Thirteen; their descriptions are 6.2 KB of JSON, about 1,500 tokens. Every result is text, plus a picture where said.
An error is a result the model can read (`isError`), in one plain sentence.

| Tool | Arguments | Result |
|---|---|---|
| `list_windows` | none | Each window's id, app, title, size, and which is in front. Never Sill's own |
| `look` | `window`, or nothing for the display it works on; `region`; `fine` | A picture, its size, and a `view` id |
| `read` | `window`; `find` | The window's controls and text as an indented list, each with an element id |
| `click` | `element`, or `view` with `x`, `y`; `button`; `count`; `modifiers` | What was clicked |
| `drag` | `view`, `x`, `y`, `to_x`, `to_y` | Done |
| `scroll` | `view`, `x`, `y`, `direction`, `pages` | Done |
| `type` | `text` (4,000 characters at most); `element` | How many characters went, and to which app |
| `press` | `keys`, such as `cmd+shift+t` | Done |
| `menu` | `path`, such as `["File", "Export…"]` | What it chose, or the titles under that path |
| `open_app` | `app`: a name or bundle identifier | Its windows |
| `own_desktop` | `on` | Where the agent works now, and its size |
| `wait` | `window`; `seconds` (30 at most) | Whether the picture stopped changing |
| `send_file` | `path`; `device` | The device's answer: the person accepts it there |

No tool reads the clipboard, records, listens, changes a setting of Sill's, or picks what a device shows.

**Pictures a model can use.** A model that is sent too large a picture shrinks it, and then its clicks land beside the
button. So `look` sends a size that is not shrunk, and `x`, `y` are pixels of that very picture:

- Normal: at most 1,568 pixels on the long side and 1,568 squares of 28 × 28. By Anthropic's published limits every
  Claude model takes that as it is. Another maker's model may shrink it further; `read`'s elements do not depend on
  it.
- `fine`: at most 2,576 pixels and 4,784 squares, for the newer models and small text, at up to three times the cost.
- `region` gives a part of a window at full sharpness for the normal price, and is what the description recommends.

| The window or display | Normal | Cost in tokens | Fine | Cost |
|---|---|---|---|---|
| 1920 × 1080 | 1456 × 819 | 1,560 | 1920 × 1080 | 2,691 |
| 3024 × 1964 (a 14-inch MacBook Pro) | 1372 × 891 | 1,568 | 2380 × 1546 | 4,760 |
| 1200 × 800 | as it is | 1,247 | as it is | 1,247 |

- As JPEG at quality 80: three app screenshots at this size came to 148 to 173 KB, as PNG 549 to 785 KB. JPEG, then.
- The still comes from `SCScreenshotManager`, as the window tiles do today: no stream and no video encoder.
- A `view` id carries where the window was. If it has moved or changed size since, the click is refused with "The
  window changed. Look again."

**Reading a window** is new code (Sill reads menus today, not windows). It takes `MenuReader`'s bounds: off the main
thread, 1.5 s at most, then what was read so far; 400 elements and 40,000 characters at most.

## 5. Safety

The model cannot be the guard: a web page or a mail on the screen can hold words written to steer it. Every rule below
is Sill's, in `AgentPolicy` (pure, with its check and mutants), asked just before each step and again just before each
event.

### Who may connect

- **Off** until turned on in Sill for Mac's Settings › Agents. Never from a device, never by a command. Off means no
  socket.
- Turning it on, and Always Allow, ask for Touch ID or the Mac's password. The switch, the allowed apps and the list of
  what asks first are kept in the keychain beside the paired devices, never in preferences, which any program of this
  user can write.
- **Each AI app is asked for once a connection**, on the Mac: who it is, who signed it, what it can do. Allow, Look
  Only, or Don't Allow. After 45 seconds without an answer it is Don't Allow. Sill asks in a window of its own, never
  in a notification (that is macOS's window, which an agent could click) and never through the AI app (which could
  answer for you).
- **Who it is** comes from macOS, not from what it says: Sill takes the command's parent process and reads its code
  signature. The name in the protocol is self-declared, so it is shown in quotes and decides nothing. Checked on this
  Mac: a command started by Claude Code has a parent signed `com.anthropic.claude-code` by Anthropic PBC.
- **Always Allow** is offered only where the signature means one app. `node`, `python3` and a shell are signed too,
  but then every script would be allowed: those, anything unsigned, and SSH are asked for every time.
- Why so strict: without it, any program on the Mac could use Sill to see the screen and click without macOS ever
  asking.

### What an agent may never do

| Never | How |
|---|---|
| Act or see anything while the Mac is locked, or another user has it | `LockPolicy`'s reading. **Stricter than for a device**: a paired device may type at the lock screen, an agent may not |
| Unlock the Mac | No tool; Face ID unlock (#553) is a device's message only |
| Type a password | Refused while macOS says secure input is on, or the field is a password field |
| Reach Sill: its settings, its pairing code, its questions, its menu | Sill's windows are in no list and no picture (main leaves them out for devices already), and a click or key that would land on one is refused |
| Answer a macOS security question | A click or key that would land on a password, permission or Touch ID sheet is refused |
| See or press anything in Passwords or Keychain Access | Refused by app, and left out of every picture. Other password managers are on the "ask" list, which the person can change |

### What asks first

Terminals and script runners, System Settings, password managers and installers: the agent's first step in each asks,
for that connection only, with no Always. The list is in Settings › Agents and is the person's to change.

### The person sees it and stops it

- **On the Mac**: the menu bar icon changes, the menu's first line is "‹app› is using this Mac" with **Stop**, and a
  small marker follows where the agent acts (a window of Sill's, so a device does not see it before step 4).
- **Stop** is that line, the shortcut ⌃⌥⌘., the switch, and quitting Sill. It does not depend on the agent, its
  command or a busy app: a flag checked right before each event, as the lock's gate is. One event may be in flight;
  held keys and buttons are let go.
- **Pause**: a key, a click or the pointer moved by the person, at the Mac or on a device, pauses an agent that uses
  the real pointer. It goes on only when the person says so. An agent that only uses Accessibility is not in the way,
  so it pauses only when the person touches the window it works in.
- **The log**: every step in `~/Library/Logs/Sill/Agents.log`, with its time, app, tool and answer. Typed text is
  counted, never written; window titles and paths stay out. Settings › Agents shows it.
- **Limits**: one agent at a time, 10 steps and 3 pictures a second, and the connection ends after 30 minutes unused.
- **What Sill says when it is turned on**: "What an agent sees goes to the AI app you allowed, and from there to
  whoever makes it. Sill sends it nowhere else." The privacy policy gets the same.

### What our rules cover already, and what they do not

| Rule | Covers | Not |
|---|---|---|
| Require Pairing | Devices | Programs on the Mac: hence the asking above |
| The lock (`LockPolicy`, `LockGate`) | Lock, other user, the moment of locking | It lets a paired device type while locked; an agent needs its own stricter line |
| Darkening (`DarkenPolicy`) | Sill's own events are marked, so an agent's do not count as a person at the Mac | A dark Mac shows no marker and no question: until step 4, a dark Mac's agent can do only what was allowed before |
| `PointerControl`, and darkening's watch for keys and clicks | Who used the pointer last | The pause is new |
| Lock when the last device leaves | An agent is no device, so the Mac locks and the agent stops | Said in Settings, so nobody is surprised |

### What stays open, said plainly

- An allowed AI app that is tricked can still do harm inside an ordinary app: send a mail, delete a file. The
  questions, the marker and Stop make that visible, not impossible.
- A sheet can appear in the milliseconds between Sill's check and its click.
- A program that already has Accessibility needs no Sill to do any of this.

## 6. The order of work

Each step is a draft pull request that stands alone. Nothing is offered to people before step 3 at the earliest (§9,
2).

| Step | Commits | Runs |
|---|---|---|
| **1. The door** (after #543) | The shared socket and signature check; `MCPFront` and `Sill --mcp`; who started it; `AgentPolicy` with every rule and sentence; their checks and mutants | 1 |
| **2. Looking** | `list_windows`, `look`, `read`, `wait`; the switch, the pane, the question, the Permissions row, the menu's line and Stop, the log | 2 |
| **3. Acting** | Accessibility, then the pointer; `click` to `open_app`; the pause; a security review by an agent that did not write it | 2 |
| **4. On the iPhone and iPad** | See that an agent works, Stop, Pause and answer its questions; `own_desktop` | 3 |
| **5. Cua Driver's trial** | Its library behind the seam in a build for Noah only; the same ten tasks with both | 1, and Noah's try |
| **6. Later** | `send_file`, once #417 is merged | 1 |

About 2,500 lines with checks, judging by #543 (1,195 lines) and #553 (2,230). The runs are estimates.

**Step 4 is the only one that touches the wire**, and only adds: one message kind, the lowest free number that day,
sent to a device whose hello says it knows agents; an older device sees nothing new. It matters more than its place
suggests: Sill's own windows are left out of every stream, so a question on the Mac's screen cannot be seen from the
iPhone.

`own_desktop` uses the Virtual Desktop, not a third display. `SillDisplays` holds one display of each kind, and each
display Sill adds risks what #357 and #380 were. `VirtualDesktopLife` gets one more reason to keep it: an agent works
there.

## 7. Settings and words (proposals)

- Settings › **Agents**, a new tab: **Let AI agents use this Mac** (off) · **Allowed apps**, each with Remove · **Ask
  before using**, the list of apps · **Pause when I use the Mac** (on) · **Show marker** (on) · **Show Log…** ·
  **Connect an AI App…**, which shows the command to copy.
- Settings › Permissions, a row as the others: **AI Agents**, "Off", "On, no app allowed yet" or "On, 2 apps allowed",
  "Lets AI apps you allow see and use the apps on this Mac.", with a button that opens the Agents tab. It needs no new
  macOS permission.
- The question: "Allow Claude Code to use this Mac?" "Signed by Anthropic PBC. It will see your windows, click and
  type until it disconnects. You can stop it from Sill's menu."

## 8. How it is tested, without a screen

- **Pure checks with mutants**: `mcp-front` (both eras, broken lines, sizes), `agent-policy` (every rule in §5, the
  words), `agent-picture` (the sizes in §4 against the published table).
- **A live test on this Mac, headless**: the bare `SillMenuBar --synthetic` host with CLAUDE.md's loopback variables
  and `SILL_TEST_NO_SCREEN=1`, as #543 ran its own. New, TEST ONLY and ignored by Sill.app: `SILL_TEST_AGENT_DIR` (the
  socket's folder), `SILL_TEST_AGENT_ANSWER` (what the person answers) and `SILL_TEST_AGENT_WINDOWS` (made-up windows
  and controls).
- `Scripts/mcpclient.py`, new, standard library alone, starts `SillMenuBar --mcp` and plays an agent.
  `SILL_TEST_INPUT_LOG=1` prints what would have been clicked and typed; a synthetic host posts nothing.
- `Scripts/sillclient.py` plays the iPhone meanwhile: its picture must not change source or stop, its input must pause
  the agent, and a lock (the test host's lock file) must stop both as each should.
- **Only on a real Mac, so Noah's**: the question and its signature with a real AI app, Accessibility in real apps,
  the pause, Stop with a busy app, and the Virtual Desktop. No agent of ours clicks on his Mac.

## 9. Decisions for Noah

1. **Cua Driver.** Suggested: Sill's own hands first, then Cua as an in-process library, tried on your Mac before it
   goes in. Or: Cua from the start, which means a line in docs/BRIEF.md, two sentences of the privacy policy and a
   larger download.
2. **When people get it.** Suggested: after step 4, so watching and stopping from the iPhone is there on the first
   day. Or after step 3, Mac only.
3. **Always Allow.** Suggested: yes, with Touch ID, for apps with a signature of their own. Or: ask at every
   connection.
4. **What asks first.** Suggested: the list in §5. Or: the first step in every app asks, which is safer and much more
   tapping.
5. **After you touch something.** Suggested: the agent stays paused until you say Continue. Or: it goes on after 10
   quiet seconds.
6. **The agent's desktop.** Suggested: the Virtual Desktop, made for the agent even while your own switch for it is
   off, since you turned agents on. Or: only while that switch is on.
7. **Over SSH.** Suggested: allowed, asked for every time. Or: refused.

Defaults taken, for a yes in passing: the name "AI Agents"; one agent at a time; the log keeps no text or titles; an
agent does not keep the Mac awake; no answer means no.

## 10. Not checked

- No real AI app was connected to the proof, over stdio or over SSH.
- Cua Driver was read, not run: its size inside Sill, its speed and its behaviour on macOS 27.3 are unknown.
- How long reading a large window takes, and which apps describe themselves too poorly to be read.
- Whether an old `Sill --mcp` still passes the signature check once an update has replaced the app under it.

## Sources

- MCP 2026-07-28: modelcontextprotocol.io/specification/2026-07-28, pages changelog, basic/versioning,
  basic/transports/stdio, server/discover, server/tools.
- Picture limits: platform.claude.com/docs/en/build-with-claude/vision and vision-coordinates.
- Cua Driver: github.com/trycua/cua, libs/cua-driver: README, docs/action-support.md,
  rust/Skills/cua-driver/EMBEDDING.md and MACOS.md, crates/cua-driver/src/serve.rs and telemetry.rs,
  include/cua_driver_abi.h; cua.ai/docs/cua-driver/guides/permissions.
- Issue #479 and its comments: thanks to bledny1099 for the idea and mvillafuertem for the safety list.
