#!/usr/bin/env bash
# Serve the repository's docs/ (where deploy-web.sh puts the export; the shared
# engine lives there too) and PROVE it is our file that answers: a port taken by
# someone else makes http.server die silently and the browser then tests a 404.
#   tools/serve.sh [port]     prints the base URL; stop it with: kill $(cat <pidfile>)
set -eu
PORT="${1:-8861}"
DOCS="$(cd "$(dirname "$0")/../../docs" && pwd)"
PIDFILE="${TMPDIR:-/tmp}/qc-serve-$PORT.pid"
python3 -m http.server "$PORT" --directory "$DOCS" >/dev/null 2>&1 &
echo $! >"$PIDFILE"
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if curl -fsI "http://localhost:$PORT/quadrillion-corn/index.html" >/dev/null 2>&1; then
    echo "http://localhost:$PORT/quadrillion-corn/  (pid $(cat "$PIDFILE"))"; exit 0
  fi
  sleep 0.3
done
echo "server did not answer with our file on port $PORT" >&2; exit 1
