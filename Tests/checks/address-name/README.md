# `address-name`

**Checks:** the Address name field of Settings › Remote Access › Internet (issue #511): it shows the saved name until something is typed; what was typed is saved when the field is left, however it is left, once, without the spaces around it, an empty one as no name; a name that is no address stays in the field with what is wrong with it and is not saved, and the same text handed over again as the editing ends does not hide that; Esc puts the saved name back; a bare IPv4 address, an IPv6 one, a name and a name with a port are all taken, an address with a zone gets its own words; and, read as text, the pane: the field has a box of its own, is saved on Return, when the keyboard leaves it, when the row goes and when Settings shows another tab or closes

**Compiles:** `Sources/SillMenuBar/AddressNameEdit.swift` with `Sources/StreamProtocol` (`module.txt`); reads `Sources/SillMenuBar/RemoteAccessPane.swift` as text (or the file `SILL_CHECK_PANE` names, for the mutants)
