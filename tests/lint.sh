#!/bin/bash
# Runs gdlint over every GDScript file in the project, checks that every
# scene, resource and script has its UID in git and every scene node an ID,
# that no game or tool script compares a kind or a civilian role with a
# quoted id, and that
# nothing uses an engine class the stripped engine leaves out
# (tests/check_engine_classes.py).
#
#   tests/lint.sh                     # all of scripts/, ui/, tests/ and tools/
#   tests/lint.sh scripts/buildings   # only this path
#   GDLINT=~/.local/bin/gdlint tests/lint.sh
#
# gdlint comes from gdtoolkit, which is a Python package:
#
#   pip install gdtoolkit==4.5.0
#
# It reads .gdlintrc in the project root, so what counts as a problem is the
# same here as in the editor and in CI. Note that it checks style and shape
# only: GDScript's types are the engine's job, and a type error shows up when
# the bots run, not here.
#
# Exits 0 when nothing was found.
set -uo pipefail

cd "$(dirname "$0")/.."

# The pip console script if it is on the PATH, else the module (which works
# with nothing but PYTHONPATH set).
GDLINT="${GDLINT:-}"
if [ -z "$GDLINT" ]; then
	if command -v gdlint >/dev/null 2>&1; then
		GDLINT=gdlint
	elif python3 -c "import gdtoolkit.linter" >/dev/null 2>&1; then
		GDLINT="python3 -m gdtoolkit.linter"
	else
		echo "gdlint not found. Install it with:  pip install gdtoolkit==4.5.0" >&2
		exit 127
	fi
fi

paths=("$@")
if [ ${#paths[@]} -eq 0 ]; then
	paths=(scripts ui tests tools)
fi

echo "linting: ${paths[*]}"
$GDLINT "${paths[@]}"
rc=$?

# Every scene, resource and script has a fixed UID in the repo, and every
# scene node a unique_id: what lacks one gets a random one at each export, so
# no two APKs would match (reproducible builds, .claude/rules/build.md).
# Godot's editor writes them on save; a hand-written scene needs them (a UID
# from ResourceUID.create_id(), any positive 31-bit number per node).
# The file lists come from git, so outside a git checkout of this project (a
# source tarball, one unpacked inside another repo, no git) these checks
# can't run: that fails rather than passing with nothing checked. A find
# over the tree is no stand-in, since what matters is what git has, not what
# happens to be on disk.
missing=0
if ! git ls-files --error-unmatch project.godot >/dev/null 2>&1; then
	echo "not a git checkout of this project (or no git): the UID checks need git ls-files" >&2
	missing=1
else
	while IFS= read -r f; do
		if ! head -1 "$f" | grep -q ' uid="uid://'; then
			echo "$f: no uid= in its header" >&2
			missing=1
		fi
	done < <(git ls-files '*.tscn' '*.tres')
	while IFS= read -r f; do
		if grep -q '^\[node' "$f" && grep '^\[node' "$f" | grep -vq ' unique_id=[0-9]*\]$'; then
			echo "$f: a [node] without unique_id" >&2
			missing=1
		fi
	done < <(git ls-files '*.tscn')
	while IFS= read -r f; do
		if ! git ls-files --error-unmatch "$f.uid" >/dev/null 2>&1; then
			echo "$f: its .uid file is not in git" >&2
			missing=1
		fi
	done < <(git ls-files '*.gd' '*.gdshader')
fi
[ "$missing" -eq 0 ] || rc=1

# No kind or civilian role compared with a quoted id in the game's or the
# tools' GDScript (`b.kind == "gate"`, `kind != &"rat"`, `kind in ["wall",
# "gate"]`, `c.role == "builder"`): data, an `is` check or a StringName const
# answers it (the phase 2 rules, .claude/rules/gdscript-gotchas.md). It
# matches the identifiers `kind` and `role` as whole words (not `post_kind`
# or `start_role`), not a map dict's "kind" key (the map's own format);
# `kind == ""` ("no kind") is allowed, and so are comment lines. tests/ may
# compare kinds and roles.
kind_paths=()
for p in "${paths[@]}"; do
	case "$p" in
		scripts|scripts/*|ui|ui/*|tools|tools/*) kind_paths+=("$p") ;;
	esac
done
if [ ${#kind_paths[@]} -gt 0 ]; then
	kind_re='(^|[^A-Za-z0-9_])(kind|role)([[:space:]]*(==|!=)[[:space:]]*|[[:space:]]+in[[:space:]]*(\[[[:space:]]*)?)&?"[^"]'
	kind_hits=$(grep -rnE --include='*.gd' "$kind_re" "${kind_paths[@]}" | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#')
	if [ -n "$kind_hits" ]; then
		while IFS= read -r hit; do
			echo "$(cut -d: -f1,2 <<< "$hit"): a kind or role compared with a quoted id; ask the data, an 'is' check or a StringName const (gdscript-gotchas.md, kind checks)" >&2
		done <<< "$kind_hits"
		rc=1
	fi
fi

# Engine classes cut from the stripped engine (build_conf/): they fail only
# there, so the local bots on the stock binary never see them.
python3 tests/check_engine_classes.py || rc=1
exit $rc
