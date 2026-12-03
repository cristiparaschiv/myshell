#!/usr/bin/env bash
# Syntax gate: never ship QML that doesn't parse (the live shell would fail to
# load and leave the session without bar, dock and lock screen).
#   check-qml.sh [shell-dir]
set -uo pipefail
DIR=${1:-$(dirname "$0")/../../shell}
bad=0
for f in $(find "$DIR" -name '*.qml'); do
  if ! /usr/lib/qt6/bin/qmlformat "$f" >/dev/null 2>/tmp/qmlformat.err; then
    echo "QML syntax error in $f:"; sed 's/^/  /' /tmp/qmlformat.err | head -5; bad=1
  fi
done
[ $bad = 0 ] || { echo "Fix the QML errors above."; exit 1; }
