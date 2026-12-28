#!/usr/bin/env python3
"""A stand-in for `SillHost --synthetic` on 127.0.0.1 for whole.py: takes a quality (kind 17), answers with its settings (kind
16), sends made-up frames 30 times a second and prints the [1s] lines a host prints. It encodes nothing. STANDIN=hardware says
the hardware encoder is on; STANDIN=ends ends at once."""
import json, os, socket, struct, sys, threading, time

HOW = os.environ.get("STANDIN", "")
needed = ["LOOPBACK", "SOFTWARE_ENCODER", "NO_ROUTER", "NO_SCREEN", "LOCK_IGNORE_MAC"]
if HOW == "ends" or "--synthetic" not in sys.argv or any(os.environ.get("SILL_TEST_" + n) != "1" for n in needed): sys.exit(1)
rate = 15_000_000
print("Synthetic capture: 1512×948 @60 fps, a square of noise (SILL_TEST_PATTERN)", flush=True)


def message(kind, body, key=0): return struct.pack(">BdBI", kind, time.time(), key, len(body)) + body


def settings():
    return message(16, json.dumps({"settings": {"maxFPS": 120, "bitrate": rate, "captureScale": 1, "prioritizeSpeed": True, "virtualDisplay": False},
                                   "softwareEncoder": HOW != "hardware"}).encode())


def serve(s):
    global rate
    lock, buf, gone = threading.Lock(), b"", threading.Event()

    def send(data):
        with lock: s.sendall(data)

    def frames():
        n, sent, second = 0, 0, time.time()
        try:
            send(settings()); time.sleep(0.2)
            while not gone.is_set():
                send(message(1, bytes(rate // 1000 * (5 if n == 0 else 1)), 1 if n == 0 else 0)); n += 1; sent += 1
                if time.time() - second >= 1:
                    print(f"[1s] cap.complete 60  enc.age 25.0/30.0  enc.ms 20.0/24.0  enc.out {sent}  net.sent {sent} · 1 client", flush=True)
                    sent, second = 0, time.time()
                time.sleep(1 / 30)
        except OSError: pass

    threading.Thread(target=frames, daemon=True).start()
    while True:
        try: d = s.recv(65536)
        except OSError: d = b""
        if not d: gone.set(); s.close(); return
        buf += d
        while len(buf) >= 14:
            kind, _, _, size = struct.unpack(">BdBI", buf[:14])
            if len(buf) < 14 + size: break
            body, buf = buf[14:14 + size], buf[14 + size:]
            if kind == 10: send(message(11, body))
            if kind == 17: rate = json.loads(body).get("bitrate", rate); send(settings())


door = socket.create_server(("127.0.0.1", 0))
while True: threading.Thread(target=serve, args=(door.accept()[0],), daemon=True).start()
