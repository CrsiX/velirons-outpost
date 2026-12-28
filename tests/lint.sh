#!/bin/bash
# Runs gdlint over every GDScript file in the project, flake8 over every
# Python file and shellcheck over every shell script (.flake8, the style in
# .claude/rules/other-code-styles.md), checks that every
# scene, resource and script has its UID in git and every scene node an ID,
# that every uid an [ext_resource] names is its target's own and every header
# uid in Godot's standard spelling (tests/check_uid_refs.py),
# that no game or tool script compares a kind or a civilian role with a
# quoted id, that no group call passes a quoted group name, that no bot drops
# the answer of a wait_until, that the game refers to nothing in tools/ or
# tests/ (tests/check_shipped_refs.py), and that
# nothing uses an engine class the stripped engine leaves out and the two files
# in build_conf/ agree on what that is (tests/check_engine_classes.py).
#
#   tests/lint.sh                     # all of scripts/, ui/, tests/ and tools/
#   tests/lint.sh scripts/buildings   # only this path
#   GDLINT=~/.local/bin/gdlint tests/lint.sh
#   FLAKE8=venv/bin/flake8 SHELLCHECK=venv/bin/shellcheck tests/lint.sh
#
# gdlint comes from gdtoolkit, flake8 and shellcheck from Python packages too
# (shellcheck-py ships the shellcheck binary):
#
#   pip install gdtoolkit==4.5.0 flake8==7.5.0 shellcheck-py==0.12.0.1
#
# It reads .gdlintrc in the project root, so what counts as a problem is the
# same here as in the editor and in CI. Note that it checks style and shape
# only: GDScript's types and warnings are the engine's job, and an error there
# shows up when the bots run (scripts_bot loads every script), not here.
#
# Exits 0 when nothing was found.
set -uo pipefail

cd "$(dirname "$0")/.." || exit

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

FLAKE8="${FLAKE8:-}"
if [ -z "$FLAKE8" ]; then
	if command -v flake8 >/dev/null 2>&1; then
		FLAKE8=flake8
	elif python3 -c "import flake8" >/dev/null 2>&1; then
		FLAKE8="python3 -m flake8"
	else
		echo "flake8 not found. Install it with:  pip install flake8==7.5.0" >&2
		exit 127
	fi
fi

SHELLCHECK="${SHELLCHECK:-}"
if [ -z "$SHELLCHECK" ]; then
	if command -v shellcheck >/dev/null 2>&1; then
		SHELLCHECK=shellcheck
	else
		echo "shellcheck not found. Install it with:  pip install shellcheck-py==0.12.0.1" >&2
		exit 127
	fi
fi

paths=("$@")
if [ ${#paths[@]} -eq 0 ]; then
	paths=(scripts ui tests tools)
	# Python and shell files live outside those folders too (.github/scripts, build_conf).
	other_paths=(.)
else
	other_paths=("${paths[@]}")
fi

echo "linting: ${paths[*]}"
$GDLINT "${paths[@]}"
rc=$?

# Python and shell files in git or new and not ignored, under the given paths.
mapfile -t other_files < <(git ls-files --cached --others --exclude-standard -- "${other_paths[@]}")
mapfile -t py_files < <(printf '%s\n' "${other_files[@]}" | grep '\.py$')
mapfile -t sh_files < <(printf '%s\n' "${other_files[@]}" | grep '\.sh$')
# A flake8 or shellcheck finding fails lint. On GitHub Actions each flake8
# finding becomes an error annotation on its line.
if [ ${#py_files[@]} -gt 0 ]; then
	echo "flake8: ${#py_files[@]} Python files"
	flake8_format='%(path)s:%(row)d:%(col)d: %(code)s %(text)s'
	if [ -n "${GITHUB_ACTIONS:-}" ]; then
		flake8_format='::error file=%(path)s,line=%(row)d,col=%(col)d,title=flake8 %(code)s::%(text)s'
	fi
	$FLAKE8 --format="$flake8_format" "${py_files[@]}" || rc=1
fi
if [ ${#sh_files[@]} -gt 0 ]; then
	echo "shellcheck: ${#sh_files[@]} shell scripts"
	$SHELLCHECK "${sh_files[@]}" || rc=1
fi

# Every scene, resource and script has a fixed UID in the repo, and every
# scene node a unique_id: what lacks one gets a random one at each export, so
# no two APKs would match (reproducible builds, .claude/rules/build.md).
# Godot's editor writes them on save; a hand-written scene needs them (a UID
# from ResourceUID.id_to_text(ResourceUID.create_id()), any positive 31-bit
# number per node).
# A uid an [ext_resource] line names must be its target's own, compared as
# numbers since different uid texts can be the same id
# (tests/check_uid_refs.py); a reference without a uid is fine. The same script
# wants a header's uid in the spelling Godot writes, so a save doesn't change it.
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
		if ! grep -q ' uid="uid://' < <(head -1 "$f"); then
			echo "$f: no uid= in its header" >&2
			missing=1
		fi
	done < <(git ls-files '*.tscn' '*.tres')
	while IFS= read -r f; do
		if grep -q '^\[node' "$f" && grep -vq ' unique_id=[0-9]*\]$' < <(grep '^\[node' "$f"); then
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
	python3 tests/check_uid_refs.py || missing=1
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

# No quoted name in a group call (`is_in_group("enemies")`): the Groups
# constants make a misspelt group a parse error (scripts/core/groups.gd).
group_re='(_in_group|add_to_group|remove_from_group|call_group[a-z_]*)\([[:space:]]*&?"'
if grep -rnE --include='*.gd' "$group_re" "${paths[@]}" >&2; then
	echo "a quoted group name in the calls above; use a Groups constant (gdscript-style.md, static typing)" >&2
	rc=1
fi

# No bot drops the answer of wait_until, or of a helper in its file that returns
# it (`return await wait_until(...)`): a timeout would pass unseen. The file is
# read twice, first for the helpers. A call that goes on from a line ending in
# an opening bracket, a comma or an operator is an argument, so it is used.
# bot_base.gd's try_until is the one place that drops it on purpose.
wait_hits=$(
	while IFS= read -r f; do
		awk '
			NR == FNR {
				if (match($0, /^(static )?func [A-Za-z0-9_]+/)) {
					name = substr($0, RSTART, RLENGTH)
					sub(/^.* /, "", name)
				}
				if (/return await wait_until\(/) answers = answers "|" name
				next
			}
			$0 ~ "(^|:)[ \t]*await (wait_until" answers ")\\(" && last !~ /([[(,=\\]|(^|[ \t])(and|or|not))[ \t]*$/ {
				print FILENAME ":" FNR ": the answer of a wait is dropped, so a timeout would pass unseen;" \
						" use require_until, or try_until if it may time out (tests-and-bots.md)"
			}
			!/^[ \t]*#/ { last = $0 }
		' "$f" "$f"
	done < <(grep -rl --include='*.gd' --exclude=bot_base.gd 'wait_until(' "${paths[@]}")
)
if [ -n "$wait_hits" ]; then
	echo "$wait_hits" >&2
	rc=1
fi

# Classes and files of tools/ and tests/, which every export but Linux
# leaves out: game code using one fails only there. (-B: the script imports the
# other two checks, and would leave a __pycache__ in tests/.)
python3 -B tests/check_shipped_refs.py || rc=1

# Engine classes cut from the stripped engine (build_conf/): they fail only
# there, so the local bots on the stock binary never see them. The same script
# checks that build_conf/'s two files agree.
python3 tests/check_engine_classes.py || rc=1
exit $rc
