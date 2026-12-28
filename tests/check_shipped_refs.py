#!/usr/bin/env python3
"""Fails when the game refers to something in tools/ or tests/.

Every export preset but Linux leaves both folders out (export_presets.cfg), but
the editor and the bots have them, and a class_name there is as global as the
game's own. So game code using one works everywhere except in those exports.

It reads every file of the game that is in git, or new and not ignored, as text
and never runs Godot:
  .gd                 a class_name registered under tools/ or tests/, as a whole
                      word outside comments and strings, not after %, $ or .;
  .gd and the others  a path into the two folders (res://tools, ../tests) or the
  in TEXT_FILES       uid of a file there, outside comments (whole comment
                      lines, in the others).
It can't see a path put together at run time, nor into the binary .res files.

  tests/check_shipped_refs.py   # exits 0 when nothing was found
"""
import re
import subprocess
import sys

from check_engine_classes import strip_gd
from check_uid_refs import ROOT, read, target_uid, text_to_id

LEFT_OUT = ("tools/", "tests/")
TEXT_FILES = (".tscn", ".tres", ".json", ".gdshader", ".gdshaderinc", ".godot")
# Comment lines in the text files: Godot's own formats, then shaders.
COMMENT_STARTS = (";", "//")
CLASS_NAME = re.compile(r"^(?:@.*\s)?class_name\s+(\w+)", re.MULTILINE)
# (not after % $ or .: a node path such as %MenuButton, or a member)
WORD = re.compile(r"(?<![%$.\w])[A-Za-z_]\w*")
PATH = re.compile(r"(?:res://|\.\./)(?:tools|tests)\b[\w./-]*")
UID = re.compile(r"uid://\w+")


def project_files() -> list[str]:
    """The files in git, or new and not ignored, relative to ROOT."""
    listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=ROOT,
                            capture_output=True, text=True, check=True).stdout.split("\0")
    return [rel for rel in listed if (ROOT / rel).is_file()]


def main() -> int:
    files = project_files()
    classes = set()
    uids = set()
    for rel in files:
        if not rel.startswith(LEFT_OUT):
            continue
        if rel.endswith(".gd"):
            classes.update(CLASS_NAME.findall(read(rel)))
        uid = target_uid(rel)
        if uid:
            uids.add(text_to_id(uid))

    found = 0
    for rel in files:
        if rel.startswith(LEFT_OUT) or not rel.endswith((".gd", *TEXT_FILES)):
            continue
        lines = read(rel).splitlines()
        hits = []
        if rel.endswith(".gd"):
            for n, code in strip_gd(lines):
                hits += [(n, name) for name in WORD.findall(code) if name in classes]
            numbered = strip_gd(lines, keep_strings=True)
        else:
            numbered = enumerate(lines, 1)
        for n, line in numbered:
            if not rel.endswith(".gd") and line.lstrip().startswith(COMMENT_STARTS):
                continue
            hits += [(n, path) for path in PATH.findall(line)]
            hits += [(n, uid) for uid in UID.findall(line) if text_to_id(uid) in uids]
        for n, name in hits:
            print(f"{rel}:{n}: {name} is in tools/ or tests/, which most exports leave out", file=sys.stderr)
        found += len(hits)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
