**A keyboard switch not yet arrived: the first letters after it went to the Mac as Latin keys (2026-12-13, branch `fix/keyboard-switch-lag`).**
On an iPad with a Magic Keyboard and an English and a Chinese keyboard set up, switching to Zhuyin or Pinyin
(⌃Space, or Caps Lock with "Caps Lock to switch to/from Latin") and typing at once sent the first letters to
the Mac as English keys; only a moment later did they reach the input method. KeyTyping (#162) is asked as each
key goes down, from the input view's `textInputMode`, and iPadOS's text system takes the switch's press only
after the view hands it on and says so a moment later (`currentInputModeDidChangeNotification`): until then
`textInputMode` is still English, so the next letters were `.keys`.
- What: `KeyboardSwitchWait` (TextComposition.swift). A press that may switch keyboards (⌃Space as
  `TextInputRules.isKeyboardSwitch` says; Caps Lock alone with keyboards in two languages, one not typing the
  Latin alphabet directly) starts a wait, which iPadOS's word that the keyboard changed (`inputModeChanged`)
  ends, or `limit` (2 s) at most. While it waits, `KeyTyping.of(…, switching: true)` is `.text`: iPadOS's text
  system, which already has the new keyboard, types. Switching to a Latin keyboard, those keys go as text for
  that moment (the same characters, without the Mac's key repeat). The DEBUG hwkey line says "a keyboard switch
  not yet arrived".
- Not done here: the Globe key's switch, if a Magic Keyboard's Globe reaches `pressesBegan` at all (not
  measured); #482 (Caps Lock switching the Mac's own input source) is another matter.
- Verified: Tests/checks/text-composition (the wait, `maySwitch`, `KeyTyping`'s `switching`; mutants W1–W11,
  K2/K3/K13 moved to the new line), hardware-keyboard, key-strokes, typed-text, repo-rules; the app built with
  Xcode 27.2. In an iPad Air 11-inch (M4) simulator, iOS 27.2, with Tests/keyrig's keys (en-US and zh-Hant set up
  by `-AppleLanguages`) against a loopback synthetic host with SILL_TEST_INPUT_LOG: main sent ⌃Space, J, I typed
  0 to 0.25 s apart as keys 38 and 34 (Latin j and i) before "the keyboard is now zh-Hant", which came 0.8 to
  1 s after the press (none at 0.5 s apart); Caps Lock the same at 0.05 s, J alone at 0.25 s. This branch
  composed ㄨㄛ and sent it as text in every run (⌃Space 0, 0.05 and 0.25 s; Caps Lock 0.05 and 0.25 s; both
  directions). So the limit is 2 s, not 1. Not tried on an iPad with a Magic Keyboard.
