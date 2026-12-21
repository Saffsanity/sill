**A slow question about the Mac's pointer no longer holds up a device's taps and keys (2026-12-21, branch `cursor-off-input-queue` from main at 43765e5, on mrkinglollipop's commit from #561).**

Sill for Mac asks macOS twenty times a second which picture the pointer has, so a device's pointer turns into an I-beam
over text. It asked on the main queue, where every device's taps, keys and scrolls are handled too, and waited there for
the window server's answer. On mrkinglollipop's Macs without a screen an answer took hundreds of milliseconds, so input
came in bursts while the device's own round trip stayed in single digits (the pings are answered on the network queue).
His commit (00a8c071, here as he made it) asks on a queue of its own, one question at a time, and only hands the answer
to the main queue; his notes are in `2026-12-17-studio-streaming.md`.

What this branch adds on top:

- `Tests/checks/cursor-shape` holds more of it, with mutants: his scenario (a restart while a read is out), and a read
  of several polls with no other waiting behind it, a lock while a read is out, the same shape again after a restart, no
  cursor at all, each shape with its own kind.

Left out of #561, each for a pull request of its own: the headless display's 120 Hz, High Frame Rate Away, the
Ethernet-only setting and the decoder's recovery.
