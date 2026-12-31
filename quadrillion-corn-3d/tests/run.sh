#!/usr/bin/env bash
# All headless tests at once, each in its own throw-away home. A test passes only with its PASS line and no error of the engine in its output.
#   tests/run.sh            everything        tests/run.sh loop       those whose name has the word
set -u
cd "$(dirname "$0")/.."
mkdir -p "${SCRATCH:-/tmp}"; T="$(mktemp -d "${SCRATCH:-/tmp}/corn3d-tests.XXXX")" || { echo "FAIL no folder to work in"; exit 1; }; trap 'rm -rf "$T"' EXIT
XDG_CONFIG_HOME="$(tests/godot_cfg.sh)" XDG_DATA_HOME="$T/import" timeout 180 godot --headless --path . --import >"$T/import.log" 2>&1      # godot_cfg.sh: an import must not stop the machine's adb server
one() {
  name="$1"; script="${1%%:*}"; mkdir -p "$T/$name"; limit=150; [ "$script" = test_whole ] && limit=900      # a farm to its last plant
  [ "$script" = "$name" ] || export "${name#*:}"      # a part of a test: test_whole:SEED=1 is test_whole.gd with SEED=1
  if [ "$name" = boot ]; then set -- --quit-after 300; pass='Godot Engine'; elif [ "$name" = compile ]; then set -- --script res://tests/compile.gd; pass='^compile OK'; else set -- --script "res://tests/$script.gd"; pass='^PASS '; fi
  XDG_DATA_HOME="$T/$name" timeout -s KILL "${TEST_TIMEOUT:-$limit}" godot --headless --path . "$@" >"$T/$name.log" 2>&1; rc=$?
  if [ $rc -eq 0 ] && grep -qE "$pass" "$T/$name.log" && ! grep -qE 'SCRIPT ERROR|^\s*(ERROR|WARNING):|^FAIL' "$T/$name.log"; then echo "ok    $name  $(grep -E '^PASS' "$T/$name.log" | sed 's/^PASS [^ ]* //')"
  else echo "FAIL  $name (exit $rc)"; grep -E 'SCRIPT ERROR|ERROR:|WARNING:|^FAIL' -A2 "$T/$name.log" | head -${LINES_MAX:-12}; fi
}
export -f one; export T
# test_whole plays a farm from nothing and each old save to the last plant: they know nothing of each other, so they are run at the same time (SEED or OLD in the environment: that one alone)
parts() { while read -r t; do
  if [ "$t" = test_whole ] && [ -z "${SEED:-}${OLD:-}${FARMS:-}" ]; then echo "$t:SEED=1"; for f in tests/saves/*.json; do f="${f##*/}"; echo "$t:OLD=${f%.json}"; done; else echo "$t"; fi; done; }
{ echo compile; echo boot; ls tests/test_*.gd | xargs -n1 basename | sed 's/\.gd$//' | parts; } | grep -E "${1:-.}" | xargs -P "${JOBS:-4}" -I{} bash -c 'one {}' | tee "$T/out"
! grep -q '^FAIL' "$T/out" && grep -q '^ok' "$T/out"
