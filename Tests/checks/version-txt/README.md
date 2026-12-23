# `version-txt`

**Checks:** the Mac's version of Sill in its Bonjour TXT record (`v`, #496; VersionTXT): what a Mac says (a release its version, a nightly its build too, none for "dev", an empty or over-long version, a build that is not digits left out), what a device shows of a record's value (exactly that form; a forged or broken value, other words, spaces, signs, non-ASCII digits, too many or too few parts shown as nothing), and the row's words ("Wi‑Fi · 0.7.1" only beside a word that says how the Mac is reached, the word alone otherwise, VoiceOver's ", Sill 0.7.1"); every value a Mac says shown as it is

**Compiles:** `Sources/StreamProtocol/VersionTXT.swift` with swiftc (Foundation only)
