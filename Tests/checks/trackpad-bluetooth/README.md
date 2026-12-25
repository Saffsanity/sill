# Bluetooth trackpad

Run `Tests/checks/trackpad-bluetooth/run.sh` to check the shared input transport without a Bluetooth device. The check covers authenticated frame round trips and rejection, cumulative movement recovery, rejection of duplicate and out-of-order input, button and scroll ordering, and bounded buffering during a transport stall.

The check does not exercise Core Bluetooth, macOS input injection, or how the cursor feels during a continuous stroke. Those require the Mac and iPhone.
