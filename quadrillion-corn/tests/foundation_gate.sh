#!/usr/bin/env bash
# The Foundation Gate: everything the foundation promises, run in one go from a clean
# state, with each suite's output kept in evidence/step07/. Exits non-zero if any suite fails.
#   tests/foundation_gate.sh [base-url]      (default: serve docs/ locally on 8861)
# Needs: godot, node + Playwright (PLAYWRIGHT_DIR), python3. The web build must be current
# (./deploy-web.sh quadrillion-corn from the repository root).
set -u
cd "$(dirname "$0")/.."
OUT="${GATE_OUT:-evidence/step07}"
mkdir -p "$OUT"
BASE_URL="${1:-}"
SERVER_PID=""
if [ -z "$BASE_URL" ]; then
  SERVE=$(tools/serve.sh 8861) || { echo "could not serve docs/"; exit 1; }
  SERVER_PID=$(echo "$SERVE" | sed -n 's/.*pid \([0-9]*\).*/\1/p')
  BASE_URL=$(echo "$SERVE" | awk '{print $1}')
fi
export BASE="$BASE_URL"
echo "Foundation Gate  $(date -Iseconds)  base=$BASE"
echo "environment: $(uname -srm) | $(nproc) cores | load $(cut -d' ' -f1-3 /proc/loadavg) | $(godot --version)"
fail=0
suite() { # name command...
  local name="$1"; shift
  local t0=$SECONDS
  if "$@" > "$OUT/$name.log" 2>&1; then echo "PASS  $name  ($((SECONDS-t0))s)  $(grep -E 'passed|---- ' "$OUT/$name.log" | tail -1)"; else echo "FAIL  $name  ($((SECONDS-t0))s)  -> $OUT/$name.log"; fail=$((fail+1)); fi
}
suite unit            tests/run.sh
suite runner_selftest bash -c 'TEST_TIMEOUT=8 tests/run.sh --selftest'
suite art_validate    godot --headless --path . --script res://tools/art/validate_cli.gd
suite audio_audit     python3 tools/audio/audit.py
suite e2e_smoke       node tests/e2e/smoke.mjs
suite e2e_art         node tests/e2e/art.mjs
suite e2e_audio       node tests/e2e/audio.mjs
suite e2e_fx          node tests/e2e/fx.mjs "$OUT"
suite e2e_save        node tests/e2e/save.mjs
suite e2e_world       node tests/e2e/world.mjs "$OUT"
suite e2e_hud         node tests/e2e/hud.mjs "$OUT"
suite e2e_soak        node tests/e2e/soak.mjs "$OUT"
suite budgets         node tests/e2e/gate_report.mjs "$OUT"
[ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
echo "----"
[ $fail -eq 0 ] && echo "FOUNDATION GATE: PASS" || echo "FOUNDATION GATE: $fail suite(s) failed"
exit $fail
