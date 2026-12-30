**With two devices connected, a change in the Sill Folder made on one reaches the other within seconds, not minutes (2026-12-30, branch `fix-folder-second-device` from main at 68619031d).**
Found by reading (the hunt of 2026-12-30), not reported.

- **What happened.** A file deleted or renamed on the iPad stayed on the iPhone, connected too, for up to 5 minutes. One added or changed there did about half the time.
- **Why.** The Mac looks at its folder every 5 s and asks its devices to list when it is another than it last saw, and what it last saw was one value for all
  devices, written at the end of each round, whoever it was with. So what the iPad's round changed counted as seen by the iPhone, which listed by itself every 300 s.
- **The mend.** Each device has its own (`Device.seen`): the folder as its own last round left it. What another's round changed is news to it at the next look.
- **What it costs.** A listing of the other device for each change, as for a change made on the Mac. Nothing while nothing changes.

**Not mended (needs a device build):** a change saved on the device while it reads its folder counts as seen there too, because it takes that value after
reading (`DeviceFiles.syncList`); it goes at the next change or within 5 minutes. The Mac has the same with a window of milliseconds.
