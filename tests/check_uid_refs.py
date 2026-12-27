#!/usr/bin/env python3
"""Fails on a uid reference that isn't its target's, or a header uid Godot would respell.

An [ext_resource] line in a .tscn or .tres may carry both uid="uid://..." and
path="res://...". Godot loads by the uid and falls back to the path, logging
"invalid UID" on every load, when the uid is unknown; when the uid belongs to
another file, it loads that one instead. This checks that each such uid is the
target's own:
  .tscn / .tres   the uid= in the target's first line (its header);
  anything else   the target's <path>.uid sidecar (scripts, shaders), else the
                  uid= line in its <path>.import (textures, sounds, fonts).
It compares numbers, not text: Godot reads uid text as a base-34 number
(ResourceUID::text_to_id: a-y are 0-24, 0-8 are 25-33, and it also reads z and
9, which it never writes), wrapping in 64 bits and keeping the low 63, so
different texts can be the same id. A reference without a uid is allowed, and
so is one in a non-standard spelling of the right id.

A scene's or resource's own header uid must be in the standard spelling, the one
ResourceUID::id_to_text writes: the editor rewrites any other on its next save,
an unrelated change in the diff.

It reads the files git tracks as text and never runs Godot. It can't see uids
outside headers and [ext_resource] lines (project.godot's settings, a uid in a
script).

  tests/check_uid_refs.py   # exits 0 when nothing was found
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXT_RESOURCE = re.compile(r"^\[ext_resource\b")
UID = re.compile(r'\buid="(uid://[^"]*)"')
PATH = re.compile(r'\bpath="([^"]*)"')
SIDECAR_UID = re.compile(r"^(uid://\S+)$", re.MULTILINE)
IMPORT_UID = re.compile(r'^uid="(uid://[^"]*)"', re.MULTILINE)


def text_to_id(text: str) -> int | None:
    """ResourceUID::text_to_id, or None when the text is no uid."""
    if not text.startswith("uid://") or len(text) == len("uid://"):
        return None
    n = 0
    for c in text[len("uid://"):]:
        if "a" <= c <= "z":
            digit = ord(c) - ord("a")
        elif "0" <= c <= "9":
            digit = ord(c) - ord("0") + 25
        else:
            return None
        n = (n * 34 + digit) & (2**64 - 1)
    return n & (2**63 - 1)


def id_to_text(uid: int) -> str:
    """ResourceUID::id_to_text, the one standard spelling of an id."""
    text = ""
    while uid or not text:
        uid, digit = divmod(uid, 34)
        text = "abcdefghijklmnopqrstuvwxy012345678"[digit] + text
    return "uid://" + text


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


def target_uid(rel: str) -> str | None:
    """The uid text the file at rel (relative to ROOT) declares, or None."""
    if rel.endswith((".tscn", ".tres")):
        if not (ROOT / rel).is_file():
            return None
        m = UID.search(read(rel).partition("\n")[0])
        return m.group(1) if m else None
    for sidecar, pattern in ((rel + ".uid", SIDECAR_UID), (rel + ".import", IMPORT_UID)):
        if (ROOT / sidecar).is_file():
            m = pattern.search(read(sidecar))
            return m.group(1) if m else None
    return None


def main() -> int:
    tracked = subprocess.run(["git", "ls-files", "-z", "*.tscn", "*.tres"], cwd=ROOT,
                             capture_output=True, text=True, check=True).stdout.split("\0")
    found = 0
    for rel in filter(None, tracked):
        header = target_uid(rel)
        header_id = text_to_id(header) if header else None
        if header_id is not None and header != id_to_text(header_id):
            print(f"{rel}:1: {header} is not in Godot's spelling, write {id_to_text(header_id)}",
                  file=sys.stderr)
            found += 1
        for n, line in enumerate(read(rel).splitlines(), 1):
            if not EXT_RESOURCE.match(line):
                continue
            uid, path = UID.search(line), PATH.search(line)
            if not uid:
                continue
            problem = None
            if not path or not path.group(1).startswith("res://"):
                problem = "no res:// path to check its uid against"
            else:
                target = path.group(1)[len("res://"):]
                own = target_uid(target)
                ref_id = text_to_id(uid.group(1))
                if not (ROOT / target).exists():
                    problem = f"{path.group(1)} is missing"
                elif own is None:
                    problem = f"{path.group(1)} has no uid"
                elif ref_id is None or ref_id != text_to_id(own):
                    problem = f"{uid.group(1)} is not the uid of {path.group(1)} ({own})"
            if problem:
                print(f"{rel}:{n}: {problem}", file=sys.stderr)
                found += 1
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
