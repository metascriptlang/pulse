#!/bin/sh
# perf profile of the C bench for one scenario: [DIR=ab-before] sh bench/perfSpring.sh <scenario> [n]
set -eu
cd "$(dirname "$0")/.."
MSC=${MSC:-msc}
DIR=${DIR:-.}
[ "$DIR" = . ] || { rm -rf "$DIR/bench"; cp -r bench "$DIR/bench"; }
"$MSC" build "$DIR/bench/evaluator.ms" --release --danger --output=out/ab/perf >&2
command -v perf >/dev/null || { echo "perf missing"; exit 0; }
perf record -q -o out/ab/perf.data out/ab/perf "${2:-1000}" 300 "$1" >/dev/null 2>&1 || { echo "perf record failed"; exit 0; }
perf report -i out/ab/perf.data --stdio --no-children 2>/dev/null | grep -v "^#" | grep . | head -16
