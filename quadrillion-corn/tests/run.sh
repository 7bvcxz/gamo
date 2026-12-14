#!/usr/bin/env bash
# The strict test runner. Godot exits 0 after a SCRIPT ERROR and prints PASS from
# the checks that did run, so the exit code alone proves nothing. A file passes
# only if ALL of these hold:
#   - it finished before the timeout (a hang is a failure, not a wait)
#   - its output has a `PASS <name>` verdict line and no `FAIL` line
#   - its output has no SCRIPT ERROR, no `ERROR:` and no `WARNING:` line
#
#   tests/run.sh              all unit tests + the headless boot of the real scene
#   tests/run.sh test_sim     only files whose name contains the argument
#   tests/run.sh --selftest   prove the runner itself fails on bad fixtures
set -u
cd "$(dirname "$0")/.."
# tests never read or write the developer's save (Main.persist)
export QC_NO_SAVE=1
export QC_LOCALE=en          # the tests read English; test_loc switches languages explicitly
GODOT="${GODOT:-godot}"
TIMEOUT="${TEST_TIMEOUT:-60}"
RESULTS="${RESULTS:-test-results}"
mkdir -p "$RESULTS"

judge() { # file-of-output exit-code -> prints reason, returns 0 if pass
  local out="$1" rc="$2"
  if [ "$rc" = 137 ] || [ "$rc" = 124 ]; then echo "timeout"; return 1; fi
  if grep -q 'SCRIPT ERROR' "$out"; then echo "SCRIPT ERROR"; return 1; fi
  if grep -qE '^(ERROR|WARNING):|^\s*(ERROR|WARNING):' "$out"; then echo "engine ERROR/WARNING line"; return 1; fi
  if grep -qE '^FAIL' "$out"; then echo "FAIL line"; return 1; fi
  if ! grep -qE '^PASS ' "$out"; then echo "no PASS verdict"; return 1; fi
  return 0
}

run_script() { # path -> 0/1
  local f="$1" out="$RESULTS/$(basename "$f" .gd).log"
  timeout -s KILL "$TIMEOUT" "$GODOT" --headless --path . --script "res://$f" >"$out" 2>&1
  local rc=$?
  local why; why=$(judge "$out" "$rc"); local j=$?
  if [ $j -eq 0 ]; then echo "ok    $f  $(grep -E '^PASS ' "$out" | head -1 | sed 's/^PASS [^ ]* //')"; return 0; fi
  echo "FAIL  $f  ($why)  -> $out"; return 1
}

if [ "${1:-}" = "--selftest" ]; then
  bad=0
  for f in tests/fixtures/bad_*.gd; do
    if run_script "$f" >"$RESULTS/selftest.out"; then echo "SELFTEST BROKEN: $f passed but must fail"; bad=1; else echo "selftest ok: $f is rejected -- $(sed -E "s/.*\((.*)\).*/\1/" "$RESULTS/selftest.out")"; fi
  done
  run_script tests/fixtures/good_fixture.gd >/dev/null && echo "selftest ok: good_fixture is accepted" || { echo "SELFTEST BROKEN: good_fixture rejected"; bad=1; }
  exit $bad
fi

# A clean checkout has no .godot/: import first, like deploy-web.sh does.
"$GODOT" --headless --path . --import >"$RESULTS/import.log" 2>&1 || true

fail=0; n=0
for f in tests/unit/test_*.gd; do
  [ -n "${1:-}" ] && [[ "$f" != *"$1"* ]] && continue
  n=$((n+1)); run_script "$f" || fail=$((fail+1))
done

if [ -z "${1:-}" ]; then
  # The real main scene must boot and run frames without a single log error.
  out="$RESULTS/boot.log"
  timeout -s KILL "$TIMEOUT" "$GODOT" --headless --path . --quit-after 120 >"$out" 2>&1; rc=$?
  n=$((n+1))
  if [ "$rc" = 137 ] || grep -qE 'SCRIPT ERROR|^\s*(ERROR|WARNING):' "$out"; then echo "FAIL  boot (main scene)  -> $out"; fail=$((fail+1)); else echo "ok    boot (main scene, 120 frames, clean log)"; fi
fi
echo "---- $((n-fail))/$n passed"
[ $fail -eq 0 ]
