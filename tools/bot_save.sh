#!/bin/bash
# Plays one single-player game with the balancing bot's "balanced" player
# (docs/balance-bot-design.md) up to the end of a given wave and saves it as a
# .vsave the game can load (put it in the game's save folder, Config.SAVE "dir").
#
#   tools/bot_save.sh <map-seed> <map-type> <difficulty 0-2> <last-wave> <save-file>
#
#   map-type    temperate, highlands, coast, desert, volcanic or random (Config.MAP_TYPE_ORDER)
#   difficulty  0 easy, 1 normal, 2 hard
#   last-wave   the save is made after this wave is survived (between waves)
#   save-file   where the save goes (".vsave" is added if it has no extension)
#
# Godot: $GODOT, else bin/Godot_v4.7.2-stable_linux.x86_64. Exits 1 if the
# village falls (or the game stalls) before the last wave: then nothing is saved.
set -euo pipefail

if [ $# -ne 5 ]; then
	sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
	exit 2
fi
seed=$1 map=$2 diff=$3 last=$4 out=$5
root=$(cd "$(dirname "$0")/.." && pwd)
godot=${GODOT:-$root/bin/Godot_v4.7.2-stable_linux.x86_64}

[[ $seed =~ ^[0-9]+$ ]] || { echo "map-seed must be a number" >&2; exit 2; }
[[ $last =~ ^[1-9][0-9]*$ ]] || { echo "last-wave must be 1 or more" >&2; exit 2; }
case $diff in 0) diff=easy ;; 1) diff=normal ;; 2) diff=hard ;; *) echo "difficulty must be 0, 1 or 2" >&2; exit 2 ;; esac
case $map in temperate|highlands|coast|desert|volcanic|random) ;; *) echo "unknown map type: $map" >&2; exit 2 ;; esac
[[ $(basename "$out") == *.* ]] || out=$out.vsave
mkdir -p "$(dirname "$out")"
out=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")

record=$(mktemp "${TMPDIR:-/tmp}/bot_save.XXXXXX.jsonl")
trap 'rm -f "$record"' EXIT

# No time caps but the wave: the game ends at the last wave, a defeat or a stalled wave.
"$godot" --headless --fixed-fps 60 --path "$root" res://tools/balance_bot.tscn -- \
	--map="$map" --seeds="$seed" --difficulty="$diff" --policy=balanced \
	--max-waves="$last" --max-game-seconds=1000000000 --max-real-seconds=1000000000 \
	--no-detail --label=bot_save --out="$record" --save="$out"
