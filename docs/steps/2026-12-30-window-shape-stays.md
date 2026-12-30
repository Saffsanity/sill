**A window goes back to your iPad's shape when an iPhone that joined it leaves (2026-12-30, branch `window-shape-stays` from main at 6861903).**
Found by reading (bug-coordinator-1, 4). The streamed window is sized to one device's panel: the last that sent its viewport. When that
device left, its viewport stayed. The one that remained sends its own only when something of its own changes, so on an iPad the
window kept the iPhone's shape until the iPad was turned. Only with Virtual Display on, or with a text size (Aa) set.

**The mend.** `WindowViewports` (pure, `Tests/checks/window-viewports`): the devices in the order of their last viewport. The leading one
leaves: the window goes by the one of those that stay that sent its last (one that nobody looks at only when there is no other), as if
that one had just sent it (`viewportPassed`), before the stream's rate is judged, so that both take one restart. A text size on the
device that left and none on the one that stays: the window goes back to its own frame, as when Aa is turned off. One line in the log.

**Decisions.** `newestViewport`, which the Virtual Desktop's size goes by beside its own rule, is left as it was. A device that stays
connected with nobody looking still leads, as before: it may be back in a second.

**Known:** a phone that loses its connection for a moment now costs the window two changes of shape, the iPad's and the phone's again.

**Not verified:** no two devices were connected to a Mac.
