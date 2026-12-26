#!/bin/bash
# The arguments of SillHost (Sources/SillHostCLI/HostArguments.swift) and of Sill.app's own program
# (Sources/SillMenuBar/AppArguments.swift), read by Sources/SillHost/CommandLineArguments.swift: every argument each knows,
# those it does not, the values each refuses, which exit comes first, `--help`'s list, and, read from the repository, that
# both programs read their arguments before anything else and nowhere else, and that docs/BUILD-AND-RUN.md lists the same.
# Nothing is started: no host, no app. Compiled with the files in module.txt as one module.
#   Tests/checks/cli-arguments/run.sh             compile and run the check
#   Tests/checks/cli-arguments/run.sh --help-text print the two lists docs/BUILD-AND-RUN.md carries (after a run)
#   Tests/checks/cli-arguments/run.sh --mutants   one-line mutants of the three and of what is read; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
if [ "${1:-}" = "--help-text" ]; then exec "$out/check" --help-text; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
