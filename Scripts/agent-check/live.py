#!/usr/bin/env python3
"""TEST ONLY (docs/mcp-plan.md, issue #479): an AI agent at a test host. Each run starts the bare SillMenuBar as one
synthetic host on loopback (the software encoder, no router, no screen) that takes agents (SILL_TEST_AGENT_DIR) with
hands that touch nothing, starts the same program as `--mcp`, as an AI app would, and prints one verdict per rule: the
steps are done, the question's answers hold, a lock under way ends a step, with a device connected and with none, the
picture a device gets goes on meanwhile, and nothing listens but on 127.0.0.1. Tests/checks/agent-link has the rest with no host at all.

    /usr/local/bin/python3 -I Scripts/agent-check/live.py OUT [allow|lock|look|no|silent|door|all]

Needs .build/release/SillMenuBar (swift build -c release). Each host lives under a minute. Exits 1 when a verdict fails.
Never against Sill.app, which takes no agent."""
import ctypes, json, os, re, select, shutil, stat, subprocess, sys, tempfile, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PROGRAM = os.path.join(ROOT, ".build/release/SillMenuBar")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1", "SILL_TEST_LOCK_IGNORE_MAC": "1"}
META = {"io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": {},
        "io.modelcontextprotocol/clientInfo": {"name": "agent-check", "version": "1"}}
failed = 0

def verdict(ok, what, got=""):
    global failed
    failed += not ok
    print(("ok   " if ok else "FAIL ") + what + ("" if ok else f"  (got {got!r})"), flush=True)

class Host:
    def __init__(self, out, label, answer, **more):
        self.dir = tempfile.mkdtemp(prefix="sill-agent-", dir="/tmp")   # short: a socket's path has 104 bytes
        self.lock = os.path.join(self.dir, "lock")
        open(self.lock, "w").write("0")
        self.agents = os.path.join(self.dir, "a")
        self.env = {**os.environ, **ENV, "SILL_TEST_AGENT_DIR": self.agents, "SILL_TEST_LOCKED_FILE": self.lock,
                    "SILL_TEST_REMOTE_DIR": os.path.join(self.dir, "remote"), **more}
        if answer: self.env["SILL_TEST_AGENT_ANSWER"] = answer
        self.path = os.path.join(out, label + ".log")
        self.log = open(self.path, "w")
        self.p = subprocess.Popen(["nice", "-n", "10", PROGRAM, "--synthetic", "-requirePairing", "NO", "-virtualDisplay", "0", "-SillQuitAfter", "50",
                                   "-SillLogFile", os.path.join(out, label + ".file.log")],   # never in this Mac's own Sill.log
                                  env=self.env, stdout=self.log, stderr=subprocess.STDOUT)
        self.until("AI agents: listening", 20)
        r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True).stdout
        self.ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r)
        self.elsewhere = [l for l in r.splitlines()[1:] if "127.0.0.1:" not in l and "[::1]:" not in l]
    def text(self): return open(self.path, errors="replace").read()
    def until(self, what, seconds):
        end = time.time() + seconds
        while time.time() < end:
            if what in self.text(): return True
            time.sleep(0.05)
        return False
    def end(self):
        self.p.terminate()
        try: self.p.wait(5)
        except subprocess.TimeoutExpired: self.p.kill()
        self.log.close(); shutil.rmtree(self.dir, ignore_errors=True)

class Agent:
    def __init__(self, env):
        self.p = subprocess.Popen([PROGRAM, "--mcp"], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.n = 0
    def send(self, method, **params):
        self.n += 1
        self.p.stdin.write((json.dumps({"jsonrpc": "2.0", "id": self.n, "method": method, "params": {**params, "_meta": META}}) + "\n").encode())
        self.p.stdin.flush()
        return self.n
    def answer(self, n, seconds=10):
        end = time.time() + seconds
        while time.time() < end:
            if not select.select([self.p.stdout], [], [], max(0, end - time.time()))[0]: break
            line = self.p.stdout.readline()
            if not line: break
            m = json.loads(line)
            if m.get("id") == n: return m
        return {}
    def ask(self, method, **params): return self.answer(self.send(method, **params)).get("result", {})
    def start(self, tool, **arguments): return self.send("tools/call", name=tool, arguments=arguments)
    @staticmethod
    def said(m): return "".join(c.get("text", "") for c in m.get("result", {}).get("content", []))
    def call(self, tool, seconds=10, **arguments): return self.said(self.answer(self.start(tool, **arguments), seconds))
    def quit(self):
        self.p.stdin.close()
        try: return self.p.wait(5)
        except subprocess.TimeoutExpired: self.p.kill(); return None

def locked(a, what, lock, unlock, told=True):
    """A step under way as the Mac locks, by `lock`: it ends, no other begins, and after `unlock` the agent goes on. `told` False: nothing
    tells the host of the unlock (the test's file, with no device), so the agent's next step is the first to look: it is still refused,
    and the unlock's settle runs from it."""
    n = a.start("wait", window=11, seconds=20)
    time.sleep(0.5)
    lock()
    t = time.time()
    said = a.said(a.answer(n, 6)); took = time.time() - t
    verdict("locked" in said and took < 1, f"{what} ends a step under way ({took:.2f} s)", said)
    said = a.call("list_windows")
    verdict("locked" in said, "and holds", said)
    unlock()
    time.sleep(4)
    if not told:
        said = a.call("list_windows")
        verdict("locked" in said, "unlocked with nobody told: the first step looks, and is refused", said)
        time.sleep(3)
    said = a.call("list_windows")
    verdict("com.apple.TextEdit" in said, "unlocked: the agent goes on", said)

def lock(out):
    """With no device connected, when nothing looks at the lock once a second: the screen's lock as macOS says it (its notify
    state, under a name of this test's own), and another user's screen."""
    lib = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
    name = f"me.saffer.sill.test.agentcheck.{os.getpid()}".encode()
    token = ctypes.c_int(0)
    if lib.notify_register_check(name, ctypes.byref(token)): return verdict(False, "a notify name of the test's own")
    def state(n): lib.notify_set_state(token, ctypes.c_uint64(n)); lib.notify_post(name)
    state(0)
    h = Host(out, "lock", "allow", SILL_TEST_LOCK_NOTIFY=name.decode())
    try:
        a = Agent(h.env)
        verdict("com.apple.TextEdit" in a.call("list_windows"), "no device: the windows, once allowed")
        locked(a, "no device: macOS's word of a lock", lambda: state(1), lambda: state(0))
        locked(a, "no device: another user's screen", lambda: open(h.lock, "w").write("2"), lambda: open(h.lock, "w").write("0"), told=False)
        verdict("Client connected" not in h.text(), "and no device was there")
        a.quit()
    finally:
        h.end(); lib.notify_cancel(token)

def allow(out):
    h = Host(out, "allow", "allow")
    try:
        verdict(not h.elsewhere and bool(h.ports), "the host listens on 127.0.0.1 alone", h.elsewhere)
        # The home door speaks TLS alone, and this host takes an unpaired device.
        device = subprocess.Popen([sys.executable, CLIENT, h.ports[0], "12", "desktop", "--fps=30", "--tls", "--pin=none", "--identity=" + os.path.join(h.dir, "device")], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) if h.ports else None
        verdict(h.until("Client connected", 5), "a device is connected")
        time.sleep(1)
        a = Agent(h.env)
        verdict(len(a.ask("tools/list").get("tools", [])) == 11, "eleven tools")
        verdict("com.apple.TextEdit" in a.call("list_windows"), "the windows, once allowed")
        verdict(a.call("click", element="11.ok") == "Done.", "a click is done")
        verdict(a.call("type", text="not in the log", element="11.ok") == "Done.", "typing is done")
        verdict("out of reach" in a.call("click", element="13.ok"), "Sill is out of reach")
        locked(a, "a lock", lambda: open(h.lock, "w").write("1"), lambda: open(h.lock, "w").write("0"))
        verdict(a.quit() == 0, "the command ends with its input")
        verdict(h.until("left after", 5), "and Sill lets it go")
        log = h.text()
        verdict("type (14 characters)" in log and "not in the log" not in log, "the log counts what was typed and never holds it")
        if device:
            got = device.communicate(timeout=25)[0]
            open(os.path.join(out, "device.txt"), "w").write(got)
            frames = re.search(r"^TOTAL (\d+) frames", got, re.M)
            verdict(device.returncode == 0 and "Traceback" not in got and frames and int(frames.group(1)) > 30, "a device streamed meanwhile", got[-300:])
    finally: h.end()

def answered(label, answer, want, seconds=10):
    def run(out):
        h = Host(out, label, answer)
        try:
            a = Agent(h.env)
            if label == "look": verdict("OK" in a.call("read", window=11), "look only: a look")
            said = a.call("click", seconds, element="11.ok")
            verdict(want in said, f"{label}: a click is refused", said)
            verdict("would click" not in h.text(), f"{label}: and not done")
            a.quit()
        finally: h.end()
    return run

def door(out):
    h = Host(out, "door", "allow")
    try:
        mode = lambda p: stat.S_IMODE(os.lstat(p).st_mode)
        path = os.path.join(h.agents, "agent.sock")
        verdict(mode(h.agents) == 0o700 and mode(path) == 0o600, "the folder and the socket are this user's alone")
        r = subprocess.run(["/usr/bin/nc", "-U", "-w", "2", path], input=b'{"call":1,"tool":"list_windows","arguments":{}}\n', capture_output=True, timeout=10).stdout
        verdict(b"notSill" in r and b"TextEdit" not in r, "another program is refused", r)
    finally: h.end()
    env = {k: v for k, v in os.environ.items() if not k.startswith("SILL_TEST_")}
    r = subprocess.run([PROGRAM, "--mcp"], env=env, input=b"", capture_output=True, timeout=10)
    verdict(r.returncode == 1 and not r.stdout and b"does not take AI agents" in r.stderr, "without the test folder the command says so and ends", r.stderr)

RUNS = {"allow": allow, "lock": lock, "look": answered("look", "look", "not click or type"), "no": answered("no", "no", "did not allow"),
        "silent": answered("silent", None, "Nobody at the Mac answered", 60), "door": door}
if __name__ == "__main__":
    if len(sys.argv) < 2 or (len(sys.argv) > 2 and sys.argv[2] not in [*RUNS, "all"]): sys.exit(__doc__)
    out, which = os.path.abspath(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else "all"
    os.makedirs(out, exist_ok=True)
    for name in (RUNS if which == "all" else [which]): RUNS[name](out)
    print("agent-check:", "all held" if not failed else f"{failed} FAILED")
    sys.exit(1 if failed else 0)
