#!/bin/sh
# Interleaved A/B of the evaluator bench: ab-before/src (an untracked copy of the baseline src) against ./src.
#   sh bench/ab.sh [pairs] [sizes] [scenarios]    BACKEND=c|js (default c)
# Rows: `<side>.<pair>.<backend>.<row> value` with the host load before and after each run as `<side>.<pair>.load`.
set -eu
cd "$(dirname "$0")/.."
MSC=${MSC:-msc}
BACKEND=${BACKEND:-c}
PAIRS=${1:-3}
SIZES=${2:-1000,10000}
SCENARIOS=${3:-all}
load() { if [ -r /proc/loadavg ]; then cut -d' ' -f1 /proc/loadavg; else echo x; fi; }
rm -rf ab-before/bench && cp -r bench ab-before/bench
mkdir -p out/ab
for side in before after; do
	dir=.; [ "$side" = before ] && dir=ab-before
	if [ "$BACKEND" = c ]; then
		"$MSC" build "$dir/bench/evaluator.ms" --release --danger --output="out/ab/$side" >&2
	else
		"$MSC" build "$dir/bench/evaluator.ms" --release --target=js --output="out/ab/$side.js" >&2
	fi
done
run() {
	if [ "$BACKEND" = c ]; then
		if [ -x "out/ab/$1.exe" ]; then "out/ab/$1.exe" "$SIZES" 300 "$SCENARIOS" 300; else "out/ab/$1" "$SIZES" 300 "$SCENARIOS" 300; fi
	else
		node "out/ab/$1.js" "$SIZES" 300 "$SCENARIOS" 300
	fi
}
pair=1
while [ "$pair" -le "$PAIRS" ]; do
	if [ $((pair % 2)) -eq 1 ]; then order="before after"; else order="after before"; fi
	for side in $order; do
		l0=$(load)
		run "$side" | sed "s/^/$side.$pair.$BACKEND./"
		echo "$side.$pair.load $l0 $(load)"
	done
	pair=$((pair + 1))
done
