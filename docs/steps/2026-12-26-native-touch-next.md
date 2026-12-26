**Native touch: the first touch after the picture's display changes is not lost, and Sill's launch no longer names another user (2026-12-26, branch `native-touch-next`, stacked on `native-touch` at 0e848e0a3, pull request #682).**
Two mends of what docs/steps/2026-12-25-native-touch.md built. Its pull request waits for #682's merge; then main is its base.

## The launch's line

Every launch logged "Native Touch: not while another user is on this Mac’s screen." with nobody else there. The lock's gate
says off console until its witnesses are first read (LockPolicy.Reader.gate: unknown counts as off console), and the
coordinator pushes to NativeTouchHub before that. Now the push also says whether the lock was read (`Mac.lockRead`,
LockGate.established), and the reason until then is its own: "not until Sill has read whether this Mac is locked, a moment
after it opens." No touchscreen is made before that, as before. The next push follows the first reading (`lockChanged`).

## The first touch after the display changes

A device is told the touchscreen is there (2) until the next list, so where the picture's display changed and nothing had
told NativeTouchHub, the landing itself was the first to notice: the new touchscreen was asked for at that moment, and the
finger, with macOS not ready for it, counted for nothing until it left. Two changes:

- **The landing waits** (`NativeTouchState.waiting`): fingers that land while the touchscreen is being made are kept, message
  by message (of moves the newest alone), and go to it in their order the moment macOS has taken it (0.02 to 0.1 s in the logs
  of Noah's Mac). At most 0.5 s: a tap much later than the finger is not wanted. Anything that takes touches back (another
  window or display, a lock, a wake, the device or its Touch Mode gone, a refusal) drops them, and what is still on the glass
  counts for nothing until it has left. One device's fingers wait, never two's.
- **The touchscreen follows a window that moves to another display** as the catalog notices (`windowsChanged`), not at the next
  landing. Never while a finger is down: it may be the finger that drags the window.

The Desktop's own steps, the Virtual Desktop made again and a turn already pushed as the source starts again.

## Verified, and not

`native-touch` 274 cases; its 89 patterns match (14 new mutants); the three changed host files typecheck; repo-rules,
lock-policy, permission-rows, capture-scale, catalog-windows and window-restore pass. Queued
for a quiet Mac: the 89 mutants, the release build, the loopback gate (Scripts/touch-check/live.py).

Not verified: a real touchscreen. Where a whole tap waited, its landing and its lift reach macOS in the same moment; whether
macOS then makes a click of them is Noah's to see (before this the tap was lost either way).
