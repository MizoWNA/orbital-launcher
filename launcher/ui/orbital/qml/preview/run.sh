#!/usr/bin/env bash
# Live preview: relaunches the Orbital QML whenever a .qml file changes.
# Usage: launcher/ui/orbital/qml/preview/run.sh
cd "$(dirname "$0")"
while true; do
  QML_XHR_ALLOW_FILE_READ=1 QT_FORCE_STDERR_LOGGING=1 QT_QUICK_CONTROLS_STYLE=Basic qml6 Preview.qml &
  pid=$!
  echo $pid > /tmp/orbital-preview.pid
  inotifywait -qq -r -e close_write,moved_to,create --include '.*\.qml$' ..
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
  sleep 0.2
done
