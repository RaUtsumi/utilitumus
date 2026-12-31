#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export HOME="$work"
unset UTILITUMUS_SWIFT_JOBS RELEASE_ALL_JOBS
for name in a b c; do
  scripts/queued.py bash -ec '
    [ "$UTILITUMUS_SWIFT_JOBS" = 2 ] || exit 1
    mkdir "$HOME/busy"
    sleep 0.2
    rmdir "$HOME/busy"
    echo "$1" >> "$HOME/done"
  ' bash "$name" &
done
wait
[ "$(sort "$HOME/done")" = "$(printf "a\nb\nc\n")" ]
rc=0
scripts/queued.py bash -c 'exit 41' || rc=$?
[ "$rc" = 41 ]
UTILITUMUS_SWIFT_JOBS=1 scripts/queued.py bash -c 'test "$UTILITUMUS_SWIFT_JOBS" = 1'
echo "OK: one job at a time, no skipped jobs, failures propagated"
