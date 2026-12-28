"""Looks up, by name and without calling any, the calls of macOS's that Apple does not publish and that a key of the key row needs. Fails with
what to do when this macOS has lost one, or when the source leans on another name than the one looked up here.
usage: look.py ROOT"""
import ctypes, os, platform, sys

SKYLIGHT = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
# The name, the file that looks it up, what stops without it.
NEEDED = [
    ("SLSSetAppearanceThemeLegacy", "Sources/SillHost/MacAppearance.swift", "The Dark Mode key needs a new way"),
    ("CGSGetSymbolicHotKeyValue", "Sources/SillHost/SymbolicHotKeys.swift", "The keys that press macOS's own shortcuts can't read which ones this Mac has, and need a new way"),
    ("CGSIsSymbolicHotKeyEnabled", "Sources/SillHost/SymbolicHotKeys.swift", "The keys that press macOS's own shortcuts can't read which ones are on, and need a new way"),
]


def there(name, library=SKYLIGHT):
    """dlsym alone: the address is found, not used."""
    try: handle = ctypes.CDLL(library)
    except OSError: return False
    return hasattr(handle, name)


def faults(read, found=there, macos=platform.mac_ver()[0]):
    out = []
    for name, file, without in NEEDED:
        source = read(file)
        if f'"{name}"' not in source or SKYLIGHT not in source: out.append(f"{file} doesn't look up {name} in SkyLight any more: change this check and docs/PRIVATE-CALLS.md with it.")
        if f"`{name}`" not in read("docs/PRIVATE-CALLS.md"): out.append(f"docs/PRIVATE-CALLS.md doesn't name {name}.")
        if not found(name): out.append(f"macOS {macos} has no {name}. {without}: see docs/PRIVATE-CALLS.md.")
    return out


if __name__ == "__main__":
    wrong = faults(lambda f: open(os.path.join(sys.argv[1], f), encoding="utf-8").read())
    for w in wrong: print("FAIL: " + w)
    print(f"private calls on macOS {platform.mac_ver()[0]}: {len(NEEDED)} looked up, {len(wrong)} faults")
    sys.exit(1 if wrong else 0)
