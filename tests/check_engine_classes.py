#!/usr/bin/env python3
"""Fails when the game uses an engine class that the stripped engine leaves out.

CI's main, pull-request and tag runs, and every export, use Godot built with the
cuts in build_conf/compilation_profile.gdbuild (.claude/rules/build.md). A class
in its "disabled_classes" works on the stock binary the local bots use and fails
only there: as a script type it is a parse error that breaks every script that
depends on it, as a node or resource type a placeholder or a failed load. This
catches it before CI does.

It reads the files as text and never runs Godot:
  .gd             a cut class's name as a whole word outside comments and strings
                  (type annotations, .new(), is / as, extends, static calls), not
                  after %, $ or . (node paths such as %MenuButton, members);
  .tscn / .tres   type="X" (nodes and resources) and base_type = &"X" (theme
                  variations);
  project.godot   the same, for anything it names.
It can't see a class made from a name in a string (ClassDB.instantiate) or one
we use that is based on a cut class; CI on the stripped engine stays the test.

  tests/check_engine_classes.py   # exits 0 when nothing was found
"""
import json
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
PROFILE = os.path.join(ROOT, "build_conf", "compilation_profile.gdbuild")
FOLDERS = ("scripts", "ui", "scenes", "data", "tests", "tools", "addons")
SKIP = {".godot", "__pycache__"}
RESOURCE_TYPE = re.compile(r'\b(?:type|base_type)\s*=\s*&?"(\w+)"')


def strip_gd(lines):
    """Yields (line number, the line's code) with comments and strings blanked."""
    quote = None  # the open string's delimiter, carried across lines for """
    for n, line in enumerate(lines, 1):
        out = []
        i = 0
        while i < len(line):
            c = line[i]
            if quote:
                if c == "\\":
                    i += 2
                    continue
                if line.startswith(quote, i):
                    i += len(quote)
                    quote = None
                    out.append(" ")
                    continue
                i += 1
                continue
            if c == "#":
                break
            if c in "\"'":
                quote = line[i:i + 3] if line.startswith(c * 3, i) else c
                i += len(quote)
                continue
            out.append(c)
            i += 1
        if quote and len(quote) == 1:
            quote = None  # (a single-quoted string ends with its line)
        yield n, "".join(out)


def files():
    yield os.path.join(ROOT, "project.godot")
    for folder in FOLDERS:
        for dirpath, dirnames, filenames in os.walk(os.path.join(ROOT, folder)):
            dirnames[:] = [d for d in dirnames if d not in SKIP]
            for f in sorted(filenames):
                if f.endswith((".gd", ".tscn", ".tres")):
                    yield os.path.join(dirpath, f)


def main():
    with open(PROFILE, encoding="utf-8") as fh:
        cut = set(json.load(fh).get("disabled_classes", []))
    if not cut:
        return 0
    # (not after % $ or .: a node path such as %MenuButton, or a member)
    word = re.compile(r"(?<![%$.\w])(" + "|".join(sorted(cut, key=len, reverse=True)) + r")\b")
    found = 0
    for path in files():
        if not os.path.isfile(path):
            continue
        rel = os.path.relpath(path, ROOT)
        with open(path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().splitlines()
        if path.endswith(".gd"):
            hits = ((n, word.findall(code)) for n, code in strip_gd(lines))
        else:
            hits = ((n, [t for t in RESOURCE_TYPE.findall(l) if t in cut]) for n, l in enumerate(lines, 1))
        for n, names in hits:
            if names:
                cut_names = ", ".join(sorted(set(names)))
                print(f"{rel}:{n}: {cut_names} is cut from the stripped engine "
                      "(build_conf/compilation_profile.gdbuild)", file=sys.stderr)
                found += 1
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
