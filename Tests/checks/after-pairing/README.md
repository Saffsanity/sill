# `after-pairing`

**Checks:** the ten seconds the session of a Mac just paired has (`StreamClient.afterPairingWatch`), in the source: a tap on a Mac, Connect Remotely and another pairing, from away or at home, end them before they dial anything, so the watch never lets go of a connection that is not the pairing's nor takes another pairing's card away; ending them lets the checkmark go and nothing else, and so does the pairing's own dial when it fails; both pairings still start them, after their own dial

**Compiles:** nothing: `rules.py` reads `StreamClient.swift`, `StreamClient+Remote.swift` and `StreamClient+Home.swift`
