#!/usr/bin/env python3
"""TEST ONLY (docs/mcp-plan.md, issue #479): an AI agent at a test host. Each run starts the bare SillMenuBar as one
synthetic host on loopback (the software encoder, no router, no screen) that takes agents (SILL_TEST_AGENT_DIR) with
hands that touch nothing, starts the same program as `--mcp`, as an AI app would, and prints one verdict per rule: the
steps are done, the question's answers hold, a lock under way ends a step, the picture a device gets goes on meanwhile,
and nothing listens but on 127.0.0.1. Tests/checks/agent-link has the rest with no host at all.

    /usr/local/bin/python3 -I Scripts/agent-check/live.py OUT [allow|look|no|silent|door|all]

Needs .build/release/SillMenuBar (swift build -c release). Each host lives under a minute. Exits 1 when a verdict fails.
Never against Sill.app, which takes no agent."""
import json, os, re, select, shutil, stat, subprocess, sys, tempfile, threading, time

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
    def __init__(self, out, label, answer):
        self.dir = tempfile.mkdtemp(prefix="sill-agent-", dir="/tmp")   # short: a socket's path has 104 bytes
        self.lock = os.path.join(self.dir, "lock")
        open(self.lock, "w").write("0")
        self.agents = os.path.join(self.dir, "a")
        self.env = {**os.environ, **ENV, "SILL_TEST_AGENT_DIR": self.agents, "SILL_TEST_LOCKED_FILE": self.lock,
                    "SILL_TEST_REMOTE_DIR": os.path.join(self.dir, "remote")}
        if answer: self.env["SILL_TEST_AGENT_ANSWER"] = answer
        self.path = os.path.join(out, label + ".log")
        self.log = open(self.path, "w")
        self.p = subprocess.Popen(["nice", "-n", "10", PROGRAM, "--synthetic", "-requirePairing", "NO", "-virtualDisplay", "0", "-SillQuitAfter", "50"],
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

def allow(out):
    h = Host(out, "allow", "allow")
    try:
        verdict(not h.elsewhere and bool(h.ports), "the host listens on 127.0.0.1 alone", h.elsewhere)
        device = subprocess.Popen([sys.executable, CLIENT, h.ports[0], "12", "desktop", "--fps=30"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) if h.ports else None
        time.sleep(2)
        a = Agent(h.env)
        verdict(len(a.ask("tools/list").get("tools", [])) == 11, "eleven tools")
        verdict("com.apple.TextEdit" in a.call("list_windows"), "the windows, once allowed")
        verdict(a.call("click", element="11.ok") == "Done.", "a click is done")
        verdict(a.call("type", text="not in the log", element="11.ok") == "Done.", "typing is done")
        verdict("out of reach" in a.call("click", element="13.ok"), "Sill is out of reach")
        n = a.start("wait", window=11, seconds=20)
        time.sleep(0.5)
        open(h.lock, "w").write("1")
        t = time.time()
        said = a.said(a.answer(n, 6))
        verdict("locked" in said, f"a lock ends a step under way ({time.time() - t:.1f} s)", said)
        verdict("locked" in a.call("list_windows"), "and holds")
        open(h.lock, "w").write("0")
        time.sleep(4)
        verdict("com.apple.TextEdit" in a.call("list_windows"), "unlocked: the agent goes on")
        verdict(a.quit() == 0, "the command ends with its input")
        verdict(h.until("left after", 5), "and Sill lets it go")
        log = h.text()
        verdict("type (14 characters)" in log and "not in the log" not in log, "the log counts what was typed and never holds it")
        if device:
            got = device.communicate(timeout=25)[0]
            open(os.path.join(out, "device.txt"), "w").write(got)
            verdict(device.returncode == 0 and "Traceback" not in got, "a device streamed meanwhile", got[-300:])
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

RUNS = {"allow": allow, "look": answered("look", "look", "not click or type"), "no": answered("no", "no", "did not allow"),
        "silent": answered("silent", None, "Nobody at the Mac answered", 60), "door": door}
if __name__ == "__main__":
    if len(sys.argv) < 2 or (len(sys.argv) > 2 and sys.argv[2] not in [*RUNS, "all"]): sys.exit(__doc__)
    out, which = os.path.abspath(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else "all"
    os.makedirs(out, exist_ok=True)
    for name in (RUNS if which == "all" else [which]): RUNS[name](out)
    print("agent-check:", "all held" if not failed else f"{failed} FAILED")
    sys.exit(1 if failed else 0)
