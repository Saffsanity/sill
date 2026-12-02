# Keep the Virtual Desktop connected

The Virtual Desktop added in #408 is created when a device selects it, then removed after a grace period. For someone using it as a second monitor, disconnecting the phone or tablet can move their windows back to the Mac’s other screen.

**Keep display connected** is an opt-in Mac setting in **Settings › Displays › Virtual Desktop**. With it enabled, turning on **Add a desktop for your devices** creates the monitor even before a device connects. Switching away or disconnecting leaves it in place. The main switch and quitting Sill remove it. The existing lock, off-console, headless, display-creation and cleanup rules still apply. The setting is saved on the Mac. The existing Desktop button selects the display, and the existing Resolution and Refresh Rate settings apply on creation.

The default is off, preserving the current on-demand behavior. This complements #460’s finite grace-period choices. The two controls can be reconciled if both changes land.

## Try it on a Mac and iPhone

1. Choose a resolution and refresh rate. Turn on **Add a desktop for your devices** and **Keep display connected**. Confirm **Sill Desktop** appears in macOS Displays before connecting the iPhone.
2. Move a window to **Sill Desktop**. Connect the iPhone, tap **Desktop** until it shows that window, and click and type into it.
3. Disconnect and confirm the display and window remain in place after 30 seconds. Reconnect, select the display, then turn off **Add a desktop for your devices**. The stream should switch back to the Mac’s main display and macOS should remove **Sill Desktop**.

The release build and all 85 pure check suites passed on Apple silicon with macOS 26.6.2. A synthetic loopback test using the 0.6.2 client verified creation before connection, Desktop selection, input, reconnect and removal. The physical-device pass remains open.
