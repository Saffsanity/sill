# `dial-limits`

**Checks:** the source of a dial at home (`StreamClient.connect(to:)`): the five seconds a connection may wait for a network, and the five an automatic reconnect's may take, end only a connection that is still this session's, has brought no session and is not ready; a ready one has the ten seconds of `awaitFirstList` for its first window list, which ends the session if none comes

**Compiles:** nothing: `rules.py` reads `StreamClient.swift` and `StreamClient+Home.swift`
