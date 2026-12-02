#!/bin/sh
# JS heap bytes allocated per track-frame, from node --trace-gc (sum of the MB each scavenge freed).
#   [DIR=ab-before] sh bench/allocJs.sh [n] [frames]     DIR names an untracked copy of src to measure instead of ./src
set -eu
cd "$(dirname "$0")/.."
MSC=${MSC:-msc}
N=${1:-1000}
FRAMES=${2:-300}
DIR=${DIR:-.}
[ "$DIR" = . ] || { rm -rf "$DIR/bench"; cp -r bench "$DIR/bench"; }
mkdir -p out/bench
"$MSC" build "$DIR/bench/evaluator.ms" --release --target=js --output=out/bench/evaluator.js >&2
for s in linear bezier colour composed spring decay; do
	node --trace-gc out/bench/evaluator.js "$N" "$FRAMES" "$s" 2>&1 | awk -v side="${DIR:-.}" -v s="$s" -v n="$N" -v f="$FRAMES" '
		/Scavenge|Mark-Compact/ && /->/ {
			for (i = 1; i <= NF; i++) if ($i == "->") { before = $(i - 2); after = $(i + 1); freed += before - after }
		}
		END { printf "%s.alloc.%s.n%d.bytesPerTrackFrame %.1f\n", side, s, n, freed * 1048576 / (n * (f + 20)) }'
done
