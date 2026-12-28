# `private-calls`

**Checks:** the calls of macOS's that Apple does not publish and that a key of the key row needs (Dark Mode's `SLSSetAppearanceThemeLegacy`, the two that read macOS's own keyboard shortcuts) are there under their names on the macOS this runs on, looked up and never called; the source looks up those names and `docs/PRIVATE-CALLS.md` has them. It fails the day a macOS drops or renames one, and says what needs a new way

**Compiles:** nothing: `look.py` reads `MacAppearance.swift`, `SymbolicHotKeys.swift` and `docs/PRIVATE-CALLS.md`, and looks the names up with `dlsym`
