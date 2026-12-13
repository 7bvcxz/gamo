#!/usr/bin/env bash
# The Playability Gate (Step 07*): what must hold before any step is called playable.
#   unit tests (strict) -> real-play suites against the exported canvas -> deploy check.
# Real play = ordinary input only (tests/e2e/play.mjs); fixtures are labelled where they are used.
# Every later step adds its own tests/e2e/play_*.mjs; this script runs them all.
#   tests/playability_gate.sh [base-url]        evidence goes to $GATE_OUT (default evidence/playability)
set -u
cd "$(dirname "$0")/.."
OUT="${GATE_OUT:-evidence/playability}"
mkdir -p "$OUT"
BASE_URL="${1:-}"
SERVER_PID=""
if [ -z "$BASE_URL" ]; then
  SERVE=$(tools/serve.sh 8861) || { echo "could not serve docs/"; exit 1; }
  SERVER_PID=$(echo "$SERVE" | sed -n 's/.*pid \([0-9]*\).*/\1/p')
  BASE_URL=$(echo "$SERVE" | awk '{print $1}')
fi
export BASE="$BASE_URL"
echo "Playability Gate  $(date -Iseconds)  base=$BASE"
echo "environment: $(uname -srm) | $(nproc) cores | load $(cut -d' ' -f1-3 /proc/loadavg) | $(godot --version) | headless Chromium, software GL (not a phone)"
fail=0
suite() { local name="$1"; shift; local t0=$SECONDS
  if "$@" > "$OUT/$name.log" 2>&1; then echo "PASS  $name  ($((SECONDS-t0))s)  $(grep -E 'passed|---- ' "$OUT/$name.log" | tail -1)"; else echo "FAIL  $name  ($((SECONDS-t0))s)  -> $OUT/$name.log"; fail=$((fail+1)); fi; }
suite unit        tests/run.sh
suite deploy      node tests/e2e/deploy_check.mjs
suite step07star  node tests/e2e/step07star.mjs "$OUT/step07star"
# Step 19: the visual test (10 consecutive rendered frames, chest pocket measured on pixels): fixture field for the registration numbers, natural start for facing/HUD
suite visual_fixture node tests/e2e/visual_test.mjs "$OUT/visual" --label fixture --fixture
suite visual_phone   node tests/e2e/visual_test.mjs "$OUT/visual" --label phone --fixture --viewport 844x390
suite visual_natural node tests/e2e/visual_test.mjs "$OUT/visual" --label natural
for f in tests/e2e/play_*.mjs; do [ -e "$f" ] || continue; n=$(basename "$f" .mjs); suite "$n" node "$f" "$OUT/$n"; done
[ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
echo "----"
[ $fail -eq 0 ] && echo "PLAYABILITY GATE: PASS" || echo "PLAYABILITY GATE: $fail suite(s) failed"
exit $fail
