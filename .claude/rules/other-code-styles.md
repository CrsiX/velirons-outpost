---
paths:
  - "**/*.py"
  - "**/*.sh"
---

# Other code styles: Python and shell

GDScript has its own rules (`gdscript-style.md`). New code and code you rework follow this file; don't reformat
untouched files just to comply (it buries real changes in the diff).

## For both

- **Written for a human reader, not to be clever.** Plain loops and named intermediate values beat a dense one-liner,
  a nested comprehension, a chain of `&&` / `||`, or a trick that saves three lines. If a line needs a second read,
  split it.
- **At most 120 characters per line**, comments included, a tab counted as 4. Break earlier when that reads easier.
- **Comments go on their own line above the code they explain.** An end-of-line comment is only for three words or
  fewer. Comments say *why*; numbers and values stay in the code (CLAUDE.md).
- Every script starts with a header comment: what it does, how to run it (an example command line), what it needs.

## Python

- **PEP 8**, 4 spaces per indent level.
- **Clean under flake8**, with `max-line-length = 120`. No ignore comments without a reason on the line above.
- Type hints on new functions' parameters and return values. A docstring on every module and on every public
  function whose name doesn't say it all.
- `snake_case` functions and variables, `PascalCase` classes, `CONSTANT_CASE` module constants.
- Imports at the top, one per line, standard library first, then third-party, then the project's own.
- `pathlib` for paths; `if __name__ == "__main__":` around a script's entry point; `argparse` for options.
- No bare `except:`; catch what you expect.
- **f-strings** for formatting, not `%` or `.format()`. `%` only where it is needed: a template filled in
  later whose text is full of braces (`report.py`'s `CSS`). Keep what goes inside the braces simple: a join, a
  conditional or a nested f-string gets a name on the line above (`names = ", ".join(missing)`).
- A list, dict, tuple or call that doesn't fit on one line gets **one item per line**: hanging indent, a trailing
  comma, the closing bracket under the start of the line that opened it. Point and coordinate lists (the art
  generator's shapes) stay packed instead, wrapped inside the long argument so the last line keeps the call's other
  arguments (never `WOOD, 1.6)` alone on a line), since one point per line hides the shape. A table of records
  with the same fields (the art's `CAST`) splits every record at the same fields, so they read as columns. Write
  dicts as `{}` literals, not `dict(...)`. A comprehension that builds table rows becomes a plain loop that appends
  one row per item.

## Shell

- **Bash**, starting with `#!/bin/bash`.
- **`set -euo pipefail`** at the top. A script that collects failures and reports them at the end (`tests/lint.sh`,
  `tests/run_all.sh`) leaves out `-e` and says so in a comment.
- **Clean under shellcheck.** A `# shellcheck disable=SCxxxx` gets a reason on the line above.
- Tabs for indentation. Quote every expansion (`"$file"`, `"${paths[@]}"`); use `[[ ... ]]`, `$(...)` and not
  backticks; `local` variables inside functions; lower-case names for locals, upper-case for exported or environment
  values.
- `cd` to a known place at the start (`cd "$(dirname "$0")/.."`) rather than relying on the caller's folder.
- When a script grows real logic (parsing, data structures, more than a page of branches), write it in Python instead.

## Linters

`tests/lint.sh` runs flake8 (settings in `.flake8`) over every Python file and shellcheck over every shell script, in
git or new and not ignored; CI's lint job runs it too. Both are in `venv/` (CLAUDE.md, Environment). A shellcheck finding
fails lint. flake8's findings are warnings only (printed, and warning annotations in CI), so they don't fail lint while
the older Python files still have some: fix what you touch, and never add a new finding.
