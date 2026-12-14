#!/usr/bin/env bash
# Proves that baseline.sh can FAIL where it claims to. Uses the smallest project (default
# nowhere: import + editor load, a few seconds) and a FAKE "real" data home, so nothing real is
# touched. Requires:
#   clean        -> exit 0, isolation row 0
#   real_delete  -> a file under the fake real user dir is DELETED during the run -> exit != 0
#   real_write   -> a file there is modified during the run                       -> exit != 0
#   bad_name     -> a project name with no project.godot                          -> exit != 0
#
#   baseline_selftest.sh <detached-checkout> <out-dir> [project, default nowhere]
set -uo pipefail
[[ $# -ge 2 ]] || { echo "usage: baseline_selftest.sh <checkout-root> <out-dir> [project]" >&2; exit 2; }
ROOT="$(cd "$1" && pwd)"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"; PROJ="${3:-nowhere}"
HERE="$(cd "$(dirname "$0")" && pwd)"
[[ -z "$(ls -A "$OUT")" ]] || { echo "baseline_selftest.sh: $OUT is not empty" >&2; exit 2; }

fake_home() { # name -> prints a fake real data home holding a "save"
  local d="$OUT/fake_real_$1"; mkdir -p "$d/godot/app_userdata/Selftest"
  echo "save" >"$d/godot/app_userdata/Selftest/save.cfg"; touch -d '2020-01-01' "$d/godot" "$d/godot/app_userdata" "$d/godot/app_userdata/Selftest" "$d/godot/app_userdata/Selftest/save.cfg"
  echo "$d"
}
run() { # case-name project [background action on the fake dir]
  local name="$1" proj="$2" action="${3:-}" real; real="$(fake_home "$name")"
  if [[ -n "$action" ]]; then ( sleep 2; eval "$action" ) & fi
  XDG_DATA_HOME="$real" XDG_CONFIG_HOME="$OUT/fake_cfg_$name" XDG_CACHE_HOME="$OUT/fake_cache_$name" \
    "$HERE/baseline.sh" "$ROOT" "$OUT/$name" "$proj" >"$OUT/$name.out" 2>&1; local rc=$?
  wait 2>/dev/null; echo $rc
}
c=$(run clean "$PROJ")
d=$(run real_delete "$PROJ" "rm -f '$OUT/fake_real_real_delete/godot/app_userdata/Selftest/save.cfg'")
w=$(run real_write  "$PROJ" "echo changed >> '$OUT/fake_real_real_write/godot/app_userdata/Selftest/save.cfg'")
b=$(run bad_name "no-such-project")
{
  echo "clean        exit=$c  (must be 0)       $(tail -1 "$OUT/clean.out")"
  echo "real_delete  exit=$d  (must be non-0)   $(tail -1 "$OUT/real_delete.out")   listed: $(tr '\n' ' ' <"$OUT/real_delete/real_dir_writes.txt" | sed "s|$OUT/||g")"
  echo "real_write   exit=$w  (must be non-0)   $(tail -1 "$OUT/real_write.out")   listed: $(tr '\n' ' ' <"$OUT/real_write/real_dir_writes.txt" | sed "s|$OUT/||g")"
  echo "bad_name     exit=$b  (must be non-0)   $(tail -1 "$OUT/bad_name.out")"
} | tee "$OUT/selftest.txt"
if [[ "$c" == 0 && "$d" != 0 && "$w" != 0 && "$b" != 0 ]]; then echo "SELFTEST PASS" | tee -a "$OUT/selftest.txt"; exit 0; fi
echo "SELFTEST BROKEN: baseline.sh does not fail where it should" | tee -a "$OUT/selftest.txt"; exit 1
