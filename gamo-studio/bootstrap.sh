#!/usr/bin/env bash
# GAMO Studio one-command setup:  gamo-studio/bootstrap.sh [--install-browsers]
# 1. installs the pinned Node dependencies from the lockfile (no install scripts run);
# 2. optionally downloads the Playwright browser revision the pin needs (~150 MB, network);
# 3. runs `gstudio doctor` and exits with its verdict.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
npm --prefix "$HERE" ci --ignore-scripts --no-audit --no-fund
if [[ "${1:-}" == "--install-browsers" ]]; then (cd "$HERE" && npx --no-install playwright install chromium chromium-headless-shell); fi
exec node "$HERE/bin/gstudio" doctor
