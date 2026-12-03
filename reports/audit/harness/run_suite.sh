#!/bin/bash
# usage: run_suite.sh <workdir> <script> <logname> [ENV=VAL ...]
# Runs one Scilab script headless with a 900 s timeout; appends "<logname> rc=<exit> secs=<n>" to $LOGDIR/summary.txt.
SC="${SCILAB_CLI:-/c/Program Files/scilab-2026.1.0/bin/WScilex-cli.exe}"
LOGDIR="${LOGDIR:-$(cd "$(dirname "$0")" && pwd)/logs}"
WD="$1"; S="$2"; L="$3"; shift 3
mkdir -p "$LOGDIR"
cd "$WD" || exit 2
start=$(date +%s)
env "$@" timeout 900 "$SC" -nb -f "$S" < /dev/null > "$LOGDIR/$L.log" 2>&1
rc=$?
end=$(date +%s)
echo "$L rc=$rc secs=$((end-start))" | tee -a "$LOGDIR/summary.txt"
