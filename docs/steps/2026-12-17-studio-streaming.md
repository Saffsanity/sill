**Keep input responsive during slow cursor reads (2026-12-17, branch `studio-streaming` from main at 43765e50).**

On a headless Mac the display clock ran at 60 Hz, but input arrived at the injector in bursts.
Sampling the host while streaming showed the main queue waiting for WindowServer in
`NSCursor.currentSystem` for most of the connected interval. A read could take longer than
three 50 ms polling intervals. A timer on that queue could then run its next poll almost immediately.

`CursorShapeWatcher` now gives the read, fingerprinting and PNG encoding to a serial queue.
The main actor skips ticks while one read is outstanding. It publishes only a result from the
same run, so a stop, including a lock, invalidates a pending result even if another stream
has already started. The existing cursor kind and shape messages still go together.

`Tests/checks/cursor-shape` holds the first read until the main queue can stop and restart the
watcher. It checks the publication, kind and next read's hash without touching the system cursor.

A local comparison used the real watcher with an 8.33 ms dispatch timer on the main queue.
In three five-second runs the longest gap was 460–1,027 ms before and 16–25 ms after.
The timer fired 12–26 times a second before and 117–120 after. These numbers measure the
main queue on that Mac, not video throughput. The window server can still be slow to draw
the desktop or deliver frames to ScreenCaptureKit.

## Ethernet for the home listener

Sill.app reads an opt-in `wiredHomeOnly` preference at launch. With Direct Wireless
off, the home listener requires a wired Ethernet interface. With Direct Wireless
on, the listener can use the usual network paths, including peer-to-peer Wi-Fi.
The existing listener replacement applies this rule on each Direct Wireless change.
The test loopback restriction takes priority. See `docs/DEVELOPMENT.md` for the
defaults commands. The `home-txt` check verifies the resulting Network.framework
parameters without opening sockets.

## Recover after a failed format change or sample

The iOS display now caches a set of HEVC parameters only when Core Media
creates a usable format. A failed change clears the previous image and
format, so the same parameters can be tried again. If a sample cannot be
constructed, the display requests a keyframe through the existing retry
policy. It accepts dependent frames again after enqueueing a keyframe.
The keyframe-recovery checks exercise these transitions using a stand-in
format and failed creation attempts.
