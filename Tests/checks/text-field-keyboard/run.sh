#!/bin/bash
# TextFieldKeyboard and AppsKeyboard (iOSClient/TextFieldKeyboard.swift) on their own: when the software keyboard comes up by
# itself for a text field on the Mac and when it goes away, event by event, then 40,000 random sessions against the rule's
# promises; what the Mac is told of the switch; what the Apps list does with the keyboard; the words. And the wiring as text.
#   Tests/checks/text-field-keyboard/run.sh             compile and run the check
#   Tests/checks/text-field-keyboard/run.sh --mutants   one-line mutants of TextFieldKeyboard.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/TextFieldKeyboard.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient
