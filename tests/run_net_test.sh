#!/bin/bash
# Two-process LAN co-op test: a headless host and a headless client on this machine,
# three times: a generated map, a map file with a village nobody plays (--custom),
# and a saved co-op game resumed (--resume).
# Usage: tests/run_net_test.sh [godot binary]
#
# Env:
#   OUT        where each side's log goes, as net_<mode>_<side>.txt (default as in
#              run_all.sh; not *.log, which its summary would take for bots). Both are
#              also printed in full after each mode.
#
# Without --fixed-fps, unlike the other bots: the two processes would each run as
# fast as they can, on clocks that drift apart.
# No -e: a failed mode is remembered, and the others still run.
set -uo pipefail

godot="${1:-godot}"
out=$(realpath -m "${OUT:-${TMPDIR:-/tmp}/velirons-bots}")
mkdir -p "$out" || exit
cd "$(dirname "$0")/.." || exit

# Seconds one side of one mode may take: several times what it needs, but less than CI's
# TIMEOUT for the whole script, so a hung mode leaves time for the others.
side_timeout=600
# The mode whose logs are still to be printed.
mode=""

print_logs() {
	cat "$out/net_${mode}_host.txt" "$out/net_${mode}_client.txt"
	mode=""
}

# However the script ends, no Godot is left running and no log is lost.
# Shellcheck misses that the trap below calls it.
# shellcheck disable=SC2329
clean_up() {
	jobs -p | xargs -r kill 2>/dev/null
	wait
	if [[ -n "$mode" ]]; then
		print_logs
	fi
}
trap clean_up EXIT
# timeout signals twice (the script, then its group): the second must not cut clean_up short.
trap 'trap "" INT TERM; exit 130' INT
trap 'trap "" INT TERM; exit 143' TERM

# Starts side $1 (host, client) in the background, with the other arguments passed on.
# In the foreground it would hold up the traps until it ends.
start_side() {
	local side=$1
	shift
	timeout "$side_timeout" "$godot" --headless --path . res://tests/net_bot.tscn -- "--role=$side" "$@" \
		> "$out/net_${mode}_$side.txt" 2>&1 &
}

# Waits for side $1, process $2, and remembers its failure. One stopped by its limit has
# printed none itself, so its log says so (as an engine error, which the summary lists).
wait_side() {
	local code=0
	wait "$2" || code=$?
	if (( code == 124 )); then
		echo "ERROR: the $mode $1 was stopped after $side_timeout s" >> "$out/net_${mode}_$1.txt"
	fi
	(( code == 0 )) || rc=1
}

rc=0
for mode in generated custom resume; do
	# Own ports per run (discovery on the port before).
	options=("--port=$((47200 + RANDOM % 500 * 2))")
	if [[ "$mode" != generated ]]; then
		options+=("--$mode")
	fi
	: > "$out/net_${mode}_host.txt"
	: > "$out/net_${mode}_client.txt"
	start_side host "${options[@]}"
	host=$!
	# The client looks for the host only so long: wait for its lobby, or its early end.
	until grep -q "hosting a lobby" "$out/net_${mode}_host.txt" || ! kill -0 "$host" 2>/dev/null; do
		sleep 0.2
	done
	start_side client "${options[@]}"
	client=$!
	wait_side client "$client"
	wait_side host "$host"
	print_logs
done
exit "$rc"
