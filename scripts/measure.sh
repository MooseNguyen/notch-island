#!/bin/bash
# Reports what a running NotchIsland costs: CPU, idle wakeups and memory footprint.
# Usage: scripts/measure.sh <pid> [seconds]   (default: 60)
#
# To compare two builds, measure both under the same conditions: notch and Settings closed,
# pointer still, no music, no CI build, the same displays.
set -euo pipefail

PID="${1:-}"
SECONDS_TO_WATCH="${2:-60}"
if [[ ! "$PID" =~ ^[0-9]+$ || ! "$SECONDS_TO_WATCH" =~ ^[1-9][0-9]*$ ]]; then
  echo "usage: $0 <pid> [seconds]" >&2
  exit 64
fi

# CPU time so far, in seconds. ps prints [[dd-]hh:]mm:ss.cc.
cpu_seconds() {
  local time
  time="$(ps -o time= -p "$PID")" || { echo "No process $PID" >&2; return 1; }
  awk -F'[:-]' '{ total = 0; n = split("1 60 3600 86400", unit, " "); for (i = NF; i > 0; i--) total += $i * unit[NF - i + 1]; print total }' <<<"$time"
}

before="$(cpu_seconds)"
# top counts idle wakeups since launch; the first and last sample give the difference.
wakeups="$(top -l 2 -s "$SECONDS_TO_WATCH" -pid "$PID" -stats pid,idlew \
  | awk -v pid="$PID" '$1 == pid { gsub(/[^0-9]/, "", $2); seen[++n] = $2 } END { print seen[n] - seen[1] }')"
after="$(cpu_seconds)"
footprint="$(footprint -p "$PID" | awk '/phys_footprint:/ { print $2, $3 }')"

awk -v before="$before" -v after="$after" -v wakeups="$wakeups" -v seconds="$SECONDS_TO_WATCH" -v footprint="$footprint" 'BEGIN {
  used = after - before
  printf "cpu %.2f s (%.2f %% of a core)  idle wakeups %.1f/s  footprint %s\n", used, used / seconds * 100, wakeups / seconds, footprint
}'
