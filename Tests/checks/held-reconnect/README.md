# `held-reconnect`

**Checks:** the source of the reconnect of a session that ended while nobody could see Sill (`endSessionInBackground`, `resumeHeldReconnect`): it keeps the network the session ended on, so a return on another network is seen as one (`DiscoveryPolicy.remoteDialDue`, whose times `remote-rules` checks); it counts from the return; and it starts only without a session or another reconnect

**Compiles:** nothing: `rules.py` reads `StreamClient.swift` and `StreamClient+Remote.swift`
