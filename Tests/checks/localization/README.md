# `localization`

**Checks:** both apps can carry translations and lose no words: every sentence for people is a key of its app's String Catalog or stands in `english.txt` with why it stays English; no catalog holds a sentence the source no longer says, holds one twice or changes the English; every translation has its sentence's names, numbers and plural forms; Sill.log and what a Mac sends a device stay English; the permission prompts' translations are of today's prompts, the camera's that `Scripts/make-app.sh` writes and Sill Camera's own among them; both apps list the languages their catalogs hold; an extension of the device's app has a catalog of its own; two sentences are joined by the language's own gap (none in Chinese and Japanese); a translator's table never puts a draft in the place of a sentence a person translated (`Scripts/strings.py`, run on a copy). It tells what each language still lacks, which fails nothing: a missing translation shows the English.

**Compiles:** nothing. Reads `Sources/`, `iOSClient/`, `Packaging/` with Xcode's `xcstringstool extract` and its own reader of Swift strings (`swift_strings.py`).

When it fails, it says what to do. Most often: new words went into the source, so run `Scripts/sync-strings.sh` and commit
the catalogs with the change. `SHOWN=999` in the environment prints every line of a long failure.

What it can't see: a sentence for people outside a type or file named `Copy`, `Words` or `Notices` and outside the titles,
hints and lines it knows (`SHOWN_BY`, `ASSIGNED`, `NAMED` and `SAID` in `check.py`). Stats for Nerds' figures are such.
