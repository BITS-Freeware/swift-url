#!/bin/sh
# check.sh — runs exactly what CI runs: build and test.
#
# Usage:
#   scripts/check.sh          full check (build + test)
#   scripts/check.sh --quick  quick mode (build + test, no benchmark)
#
# M6 adds a benchmark to the full check; --quick skips it.

set -eu

cd "$(dirname "$0")/.."

QUICK=0
for arg in "$@"; do
  case "$arg" in
    --quick) QUICK=1 ;;
  esac
done

echo "== swift build =="
swift build

echo "== swift test =="
python3 scripts/run-bounded.py "${TEST_TIMEOUT:-600}" swift test

if [ "$QUICK" -eq 0 ]; then
  echo "== benchmark =="
  swift run -c release Benchmark
fi

echo "== check.sh: OK =="
