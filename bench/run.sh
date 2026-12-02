#!/bin/sh
# Pulse evaluator bench: release builds, rows `backend.name value`.
# Milliseconds only report; the deterministic rows are .writes against .writesExpected.
#   [BACKENDS="c js"] sh bench/run.sh [sizes] [frames] [scenarios] [stormFrames]
# Storm at N>=10000 is capped at 20 frames: it is quadratic (see the report).
set -eu
cd "$(dirname "$0")/.."
MSC=${MSC:-msc}
BACKENDS=${BACKENDS:-c js}
mkdir -p out/bench
SIZES=${1:-100,1000,10000}
FRAMES=${2:-300}
SCENARIOS=${3:-all}
STORM=${4:-$FRAMES}
host() {
	echo "host.cores $(getconf _NPROCESSORS_ONLN 2>/dev/null || echo "$NUMBER_OF_PROCESSORS")"
	if [ -r /proc/loadavg ]; then echo "host.load1 $(cut -d' ' -f1 /proc/loadavg)"; fi
}
for b in $BACKENDS; do
	if [ "$b" = c ]; then
		"$MSC" build bench/evaluator.ms --release --danger --output=out/bench/evaluatorC >&2
		"$MSC" build bench/bezier.ms --release --danger --output=out/bench/bezierC >&2
	else
		"$MSC" build bench/evaluator.ms --release --target=js --output=out/bench/evaluator.js >&2
		"$MSC" build bench/bezier.ms --release --target=js --output=out/bench/bezier.js >&2
	fi
done
exe() { if [ -x "out/bench/$1.exe" ]; then echo "out/bench/$1.exe"; else echo "out/bench/$1"; fi; }
for b in $BACKENDS; do
	host
	if [ "$b" = c ]; then
		"$(exe evaluatorC)" "$SIZES" "$FRAMES" "$SCENARIOS" "$STORM" | sed 's/^/c./'
		"$(exe bezierC)" | sed 's/^/c./'
	else
		node out/bench/evaluator.js "$SIZES" "$FRAMES" "$SCENARIOS" "$STORM" | sed 's/^/js./'
		node out/bench/bezier.js | sed 's/^/js./'
	fi
	host
done
