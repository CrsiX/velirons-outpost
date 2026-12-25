#!/usr/bin/env python3
"""Checks that an exported build holds every file of data/ (the tables of
kinds, the maps), so a filter in export_presets.cfg can't leave the game's
data behind: the game would start and then find no relics, enemies, ...
export-stripped.sh runs it after every export.

usage:
    .github/scripts/check_export_data.py <exported file>

The exported file is a .pck, a binary with the pack embedded (Linux,
Windows), a web build's index.html (its index.pck beside it) or an APK (the
files in its assets/). A data file counts as there as itself, or as its
.remap or .import (what Godot leaves of a file it converted or imported).
Exits 1 and names what is missing.
"""
import struct
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAGIC = b"GDPC"


def pack_files(data):
    """The paths in a Godot pack (format 3 or 4: header, then a directory at
    the offset the header gives), relative to res://."""
    if data[:4] != MAGIC:
        raise ValueError("not a Godot pack")
    version = struct.unpack_from("<I", data, 4)[0]
    if version < 3:
        raise ValueError(f"pack format {version} is too old")
    flags = struct.unpack_from("<I", data, 20)[0]
    if flags & 1:
        raise ValueError("the pack's directory is encrypted")
    p = struct.unpack_from("<Q", data, 32)[0]
    count = struct.unpack_from("<I", data, p)[0]
    p += 4
    out = []
    for _ in range(count):
        n = struct.unpack_from("<I", data, p)[0]
        p += 4
        out.append(data[p:p + n].rstrip(b"\0").decode().removeprefix("res://"))
        p += n + 8 + 8 + 16 + 4  # offset, size, md5, flags
    return out


def exported_files(path):
    path = Path(path)
    if path.suffix == ".html":
        path = path.with_suffix(".pck")
    if path.suffix == ".apk":
        with zipfile.ZipFile(path) as z:
            return [n.removeprefix("assets/") for n in z.namelist() if n.startswith("assets/")]
    data = path.read_bytes()
    if data[:4] != MAGIC and data[-4:] == MAGIC:
        # An embedded pack ends with its size and the magic.
        size = struct.unpack_from("<Q", data, len(data) - 12)[0]
        data = data[len(data) - 12 - size:]
    return pack_files(data)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    have = set(exported_files(sys.argv[1]))
    wanted = sorted(str(f.relative_to(ROOT)) for f in (ROOT / "data").rglob("*")
                    if f.is_file() and f.suffix not in (".import", ".uid"))
    if not wanted:
        sys.exit("check_export_data: no files in data/")
    missing = [f for f in wanted if not ({f, f + ".remap", f + ".import"} & have)]
    if missing:
        names = ", ".join(missing)
        sys.exit(f"check_export_data: {sys.argv[1]} lacks {len(missing)} data file(s): {names}")
    print(f"check_export_data: all {len(wanted)} data files are in {sys.argv[1]}")


if __name__ == "__main__":
    main()
