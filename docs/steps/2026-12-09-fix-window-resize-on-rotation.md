**Retry a missed window resize after rotation (2026-12-09, branch `fix/window-resize-on-rotation` from main at `2870b67`).**

With Virtual Display enabled, rotating a connected Fold7 back to portrait could request
750 × 832 points while Sill continued to capture the old landscape-sized Mac window. Finder
also once settled at 793 × 790 points before capturing.

When a staged window's requested size changes, accept the target frame as soon as the window
server reports it. Give other frames 160 ms to settle, then retry an off-target frame once.
The retry writes size and position separately. If the window enforces a size limit, keep the
resulting frame and let the existing display-fit logic handle it. Initial placement and
restarts at the same size keep their existing settling behavior. If a stream fell back
to the real window, a later panel size change gives virtual placement another chance.
An identical viewport does not retry the fallback.

**Verified.** The Mac release build passed. A simulated window-server sequence exercised
delayed resizing, the intermediate Finder frame, a stable size constraint, ordinary
placement and a disappearing window. The earlier v0.6.2-based build was tested on a Fold7.
The port to main still needs a Fold7 before-and-after check.

Follow-up: if AX reports a changed size, the old size cannot settle even when the window
moves. Compare the AX and Window Server sizes independently of origin. Wait at most
one second for the new size and report a timeout if the old size remains.

Follow-up: wait for a confirmed crossing before changing size on the stage. A fixed-size
window can be staged and returned by position alone. A refused crossing keeps its current
capture until the next pick. When switching windows, keep the stage only if the old window
has left. Read back its home size and origin before the next capture, with bounded corrective
writes. After turning Virtual Display off, a repeated viewport or capture restart preserves
the restored size until the requested fit changes or the window is picked again.
