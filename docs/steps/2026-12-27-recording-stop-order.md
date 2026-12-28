**Recording Stop follows pending recording events (branch `recording-stop-order` from main at dae186ea).**

In #776 the recording's start and tap closure went through the network queue, while finalization went straight to the recorder queue. If finalization arrived first, the timeline ignored the later start. Queue finalization immediately after tap closure, so earlier recording events reach the recorder first. Use the timestamp taken when Stop was requested.

A local test of the production timeline reproduced the two orders: Stop first suppressed the movie-opening action, while Start first opened the movie. The updated source parses with Swift. The timing has yet to be reproduced on a device.
