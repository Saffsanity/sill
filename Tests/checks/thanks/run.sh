#!/bin/bash
# Thanks (Sources/SillMenuBar/Thanks.swift, built into both apps) against the site's contribute page
# (site/contribute.html): the same sponsors by name and GitHub account in the same order, the same count of private
# sponsors and month, the same contributors with the same contributions and pull requests; and the rules the apps
# show it by (a GitHub page for an account, counts in words, lists joined, the line under a contributor, the words).
#   Tests/checks/thanks/run.sh             compile and run the check
#   Tests/checks/thanks/run.sh --mutants   one-line mutants of Thanks.swift and of the page; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O Sources/SillMenuBar/Thanks.swift "$here/main.swift" -o "$out/check"
"$out/check" site/contribute.html
