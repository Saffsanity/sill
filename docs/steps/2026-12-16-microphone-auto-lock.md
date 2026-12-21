**Keep the device awake during a voice call (2026-12-16, branch `microphone-auto-lock` from `microphone` at 5e218f42, #415 and #190).**

A person can talk longer than ten minutes without touching the screen. Count the last
microphone packets that SessionLink took for sending as use of that window. A switch left
on with no listener sends none. The recording flag goes on before the encoder starts,
so it could keep the screen lit even if the encoder failed.

The capture queue saves each send time under a lock. When the timer finds the time has
expired, it clears it under the same lock. The first packet after that asks the main
thread to restart the timer, even if the queue took its time just before the timer
checked. A move keeps the last send time.
A session ending replaces the object so a late callback cannot extend the next session.
Only a window streaming in front can hold Auto-Lock off. The Mac's display, the choice
of window for the microphone and Picture in Picture are unchanged.

Question 10 in the microphone plan remains open. A Mac app that listens indefinitely
can keep the device awake even in silence. SessionLink reports a send when it hands the packets to
the connection. It cannot confirm that the Mac app heard them.

Checked on a MacBook Pro with macOS 27.3 and Xcode 27.3. The new device-idle cases failed
before the change and passed after it. The check caught every mutant. The release Mac
build and Debug simulator build passed. The microphone loopback checks passed with
Python 3.12. The system Python here lacks TLS 1.3.

On the iPhone Duo simulator (iOS 27.2), pair an ad hoc signed Debug build to a synthetic
loopback host as in BUILD-AND-RUN.md, with `SILL_TEST_MIC_SINK=dry` and
`SILL_TEST_MIC_APP` pointing to a file containing 0. Use `-SillMicPermission granted
-SillMicOn 1 -SillIdleLimit 4`. The simulator sends a tone. After the Desktop streams and
the first hold expires, change the file to 1 for ten seconds, then back to 0. Check the
device's `idle:` lines and the host's `mic.dry` count.

On 5e218f42 the count rose but the hold never returned. With this change it returned
on the first packets, stayed on as the count rose and ended four seconds after the
listener stopped. Starting the listener again restored the hold. Leaving Sill stopped
the microphone and released the hold. The unsigned iPhone Release build passed.
No real microphone, installed audio plug-in or hour-long call tested.

**Fifteen minutes on hardware (2026-12-16).** The iPhone Duo on iOS 27.3 had
five-minute Auto-Lock. With the Mac's feed restart fix, the paired Desktop streamed
over Tailscale, USB unplugged. A local meter used Sill Microphone with the voice app
muted. The Mac's display was kept awake. After a scroll, the test counted a fresh
15 minutes starting five seconds after its last input event. The stream stayed up
through all 900 one-second reports. Every minute the Mac took 600 microphone
messages. No new recording format, new session, disconnect or input counter was
logged in that window. The level meter saw signal throughout and the microphone
stopped after the meter closed. This tests the live hold. Expiry of the full
ten-minute grace period after stopping was checked only with the policy tests and
the shorter simulator setting.
