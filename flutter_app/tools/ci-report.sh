#!/usr/bin/env bash
# Turns a failed build log into GitHub Actions error annotations, so the useful
# lines are visible in the run summary without downloading the whole log.
#
# usage: bash tools/ci-report.sh <log-file> <label> [max-lines]
set -uo pipefail

LOG="${1:-/tmp/unknown.log}"
LABEL="${2:-step}"
MAX="${3:-8}"

echo "::error::${LABEL} failed"

if [ ! -f "$LOG" ]; then
  echo "::error::no log file was produced"
  exit 1
fi

# Real analyzer errors first (the analyzer prints "error • message • file:line • code"),
# then compiler errors, Gradle failures and Flutter exceptions.
grep -nE '^[[:space:]]*error[[:space:]]*•' "$LOG" \
  | head -n "$MAX" \
  | while IFS= read -r line; do
      echo "::error::${line//$'\n'/ }"
    done
grep -nE ':[0-9]+:[0-9]+: (Error|Warning):|^Error:|error:|FAILURE:|What went wrong|Exception:|Undefined name' "$LOG" \
  | head -n "$MAX" \
  | while IFS= read -r line; do
      echo "::error::${line//$'\n'/ }"
    done

echo "::error::last log lines"
tail -n 4 "$LOG" | while IFS= read -r line; do
  echo "::error::${line//$'\n'/ }"
done

exit 1
