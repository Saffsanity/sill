**The line and the card on what protects a connection speak every language (2026-12-30, branch `quantum-words` from main at 6861903).**

"Quantum-safe connection", the line under a Mac's name in Settings and under a device in Sill for Mac's Settings › Devices, the card a tap opens, its page "This Connection" and
VoiceOver's words for them were plain strings: English whatever the language, beside sentences that were translated. So were the device's words for a Mac away from home whose key is
new (`QuantumIdentity.newMacKeyAway`); their twin at home was localized.

- Whole sentences in `String(localized:)`, nine languages, both catalogs. The English is the same to the byte.
- What a connection needs is a phrase of its own ("iOS 26 or later on ‹name›"), put into "Encrypted, not quantum-safe: needs …" and "Needs … .", so a language orders each as it must.
- Stays English: `KeyExchange.statsLine` (Stats for Nerds and what it copies, so that a report reads the same everywhere) and `newDeviceKey` (a Mac's words over the wire). Both stand in
  `Tests/checks/localization/english.txt`, and the check now fails if `newDeviceKey` is localized.
- Names stay: X25519MLKEM768, ML-DSA-65.
- `Tests/checks/localization` did not see any of it, since it looks in types named Copy, Words or Notices: `KeyExchange`, `ConnectionDetails` and `QuantumIdentity` are named to it now.

**Terms.** "Quantum-safe" is what the field calls it where there is a word (German quantensicher, Japanese 耐量子, Korean 양자 내성, Chinese 抗量子), and "resistant to quantum attacks" in Spanish, French and Brazilian Portuguese.
All are drafts (`needs_review`): a native reader should look at these sentences first.

**Not verified:** nothing was drawn. The Spanish, French and Portuguese line is about half as long again as the English one and takes a second line on a narrow iPhone, which it may
(`ConnectionLine` wraps).
