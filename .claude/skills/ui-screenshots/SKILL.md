---
name: ui-screenshots
description: Take real screenshots of the UI (title, editor, lobby, game, scenarios, ...) on a virtual X display (Xvfb) with tools/ui_shots.tscn. Use to look at UI changes.
---

# UI screenshots

By default on a private virtual display: `xvfb-run -a` picks a free display number, starts Xvfb for this one run and stops it afterwards. It works inside the sandbox and draws with Mesa's llvmpipe (software OpenGL), so no GPU and no real X display are needed. Never use a fixed number like `:99`: other sessions share the machine's displays.

`xvfb-run -a -s "-screen 0 1920x1080x24 -nolisten tcp" gd --path . --display-driver x11 --rendering-driver opengl3 res://tools/ui_shots.tscn -- --out=<dir> [--only=<name>] [--max] [--cutout=l,t,r,b]`

- Keep the screen a plain Full HD one: on a desktop `Layout.ui_scale` reads the screen's shorter side, so the screen size changes how big the UI is drawn. A window larger than the screen (portrait, `--portrait=`, the store set's `STORE_SIZE`) still comes out whole: there is no window manager to shrink it and the pictures are read from Godot's viewport, not the screen.
- `--only` picks one set: the names are in `_sets()` in `tools/ui_shots.gd` (title, editor, lobby, game, swap, saves, siege, scenario, campaign, ... map); an unknown name, like any bad option, is refused with exit code 2. Exit code 1: a picture couldn't be written.
- `--max` maximises the window to the screen's size: give Xvfb the landscape size wanted. `--cutout` fakes a phone's camera cutout.
- `ERROR: Condition "f.is_null()" is true` at `_save_to_cache` is harmless: the engine's shader cache has no folder in the tool's throwaway `user://`, so nothing is cached.
- Use the `gd` wrapper from the run-bots skill. Read the PNGs with the Read tool.
- Optional, to watch the windows: the machine's real X display (look in `/tmp/.X11-unix` for `:0` or `:1`) with `DISPLAY=:1` in place of `xvfb-run ...`. This needs the sandbox off (the user allowed it for this).
