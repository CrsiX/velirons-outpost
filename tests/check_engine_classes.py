#!/usr/bin/env python3
"""Fails when the game uses an engine class that the stripped engine leaves out,
or when the two files that say what is left out disagree.

CI's main, pull-request and tag runs, and every export, use Godot built with the
cuts in build_conf/compilation_profile.gdbuild (.claude/rules/build.md). A class
in its "disabled_classes" works on the stock binary the local bots use and fails
only there: as a script type it is a parse error that breaks every script that
depends on it, as a node or resource type a placeholder or a failed load. This
catches it before CI does.

It reads the game's files as text and never runs Godot:
  .gd             a cut class's name as a whole word outside comments and strings
                  (type annotations, .new(), is / as, extends, static calls), not
                  after %, $ or . (node paths such as %MenuButton, members);
  .tscn / .tres   type="X" (nodes and resources) and base_type = &"X" (theme
                  variations);
  project.godot   the same, for anything it names.
It can't see a class made from a name in a string (ClassDB.instantiate) or one
we use that is based on a cut class; CI on the stripped engine stays the test.

The engine parts to leave out are in build_conf/godot-build-options.py, and those
the editor's build profile knows also in the .gdbuild's "disabled_build_options".
SCons reads the .py first and then sets the .gdbuild's values over it, so an edit
of the .py alone would do nothing; and the editor drops an option it turns back on
from the .gdbuild, which leaves the .py's cut in place. So every option the editor
knows, except the renderer parts in PROFILE_ONLY, must be in both files, with the
same value, or in neither. A part only SCons knows (most modules) is in the .py
alone.

  tests/check_engine_classes.py   # exits 0 when nothing was found
"""
import json
import os
import re
import runpy
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
PROFILE = os.path.join(ROOT, "build_conf", "compilation_profile.gdbuild")
OPTIONS = os.path.join(ROOT, "build_conf", "godot-build-options.py")
# The renderer parts only the .gdbuild names. Three are no SCons options at all;
# Godot's platform flags would override d3d12 in the .py on Windows, and metal is
# for Apple's platforms only.
PROFILE_ONLY = {"d3d12", "forward_mobile_renderer", "forward_plus_renderer", "metal", "rendering_device"}
# What the editor's build profile can name (build_option_identifiers in Godot's
# editor/settings/editor_build_profile.cpp, 4.7.2).
EDITOR_OPTIONS = PROFILE_ONLY | {
    "accesskit", "alsa", "brotli", "disable_3d", "disable_navigation_2d", "disable_navigation_3d",
    "disable_physics_2d", "disable_physics_3d", "disable_xr", "graphite", "module_freetype_enabled",
    "module_godot_physics_2d_enabled", "module_godot_physics_3d_enabled", "module_jolt_physics_enabled",
    "module_msdfgen_enabled", "module_openxr_enabled", "module_text_server_adv_enabled",
    "module_text_server_fb_enabled", "opengl3", "pulseaudio", "sdl", "vulkan", "wayland", "x11",
}
FOLDERS = ("scripts", "ui", "scenes", "data", "tests", "tools", "addons")
SKIP = {".godot", "__pycache__"}
RESOURCE_TYPE = re.compile(r'\b(?:type|base_type)\s*=\s*&?"(\w+)"')


def strip_gd(lines, keep_strings=False):
    """Yields (line number, the line's code) with comments and, unless kept, strings blanked."""
    quote = None  # the open string's delimiter, carried across lines for """
    for n, line in enumerate(lines, 1):
        out = []
        i = 0
        while i < len(line):
            c = line[i]
            if quote:
                if c == "\\":
                    if keep_strings:
                        out.append(line[i:i + 2])
                    i += 2
                    continue
                if line.startswith(quote, i):
                    i += len(quote)
                    quote = None
                    out.append(" ")
                    continue
                if keep_strings:
                    out.append(c)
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


def check_build_options(profile_options):
    """Prints each option the .gdbuild and the .py disagree on; returns how many."""
    # Run like SCons does: the file is plain Python assignments.
    options = runpy.run_path(OPTIONS)
    found = 0
    for name, value in profile_options.items():
        if name in PROFILE_ONLY:
            continue
        expected = "yes" if value else "no"
        actual = options.get(name)
        if actual != expected:
            print(f"build_conf/godot-build-options.py: {name} is {actual!r}, but compilation_profile.gdbuild "
                  f"sets it to {expected!r} and wins; make the two agree", file=sys.stderr)
            found += 1
    for name in sorted(EDITOR_OPTIONS & options.keys() - profile_options.keys()):
        print(f"build_conf/godot-build-options.py: {name} is {options[name]!r}, but compilation_profile.gdbuild "
              "doesn't name it; make the two agree", file=sys.stderr)
        found += 1
    return found


def main():
    with open(PROFILE, encoding="utf-8") as fh:
        profile = json.load(fh)
    found = check_build_options(profile.get("disabled_build_options", {}))
    cut = set(profile.get("disabled_classes", []))
    if not cut:
        return 1 if found else 0
    # (not after % $ or .: a node path such as %MenuButton, or a member)
    word = re.compile(r"(?<![%$.\w])(" + "|".join(sorted(cut, key=len, reverse=True)) + r")\b")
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
