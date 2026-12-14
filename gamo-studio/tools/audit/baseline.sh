#!/usr/bin/env bash
# GAMO Studio Step 00 -- reproducible headless baseline for every Godot project in a checkout.
#
#   baseline.sh <checkout-root> <out-dir> [project ...]
#
# What it does, per project: records machine load, runs `--import` twice and an editor load,
# then the project's OWN documented headless suite (see the case table below; nothing is
# invented here). It never exports, deploys or starts a server.
#
# Isolation: XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME point into <out-dir>/xdg, so
# every user:// write lands there and no real save or settings file is touched. That is
# CHECKED, not assumed: the real Godot data/config/cache folders (and each project's custom
# user dir, e.g. quadrillion-corn's) are searched afterwards for files AND DIRECTORIES modified
# during the run -> real_dir_writes.txt. A deleted file cannot be listed, but deleting it
# changes its directory's mtime, which is why directories are included (the hazards this check
# exists for are deletions: Motorio's clear_save(), suites that remove a settings file).
# Another session writing there at the same time shows up too; the list says what changed, so
# the operator can tell. It does not detect reads. baseline_selftest.sh proves it can fail.
# Run it on a DETACHED worktree, not on a working checkout: Godot writes .godot/ caches, and
# some suites write result files into the tree. tree_writes.txt is `git status` of each
# project afterwards: it sees tracked and untracked files, NOT files under ignored paths
# (.godot/, test-results/ ...), and a nested project's changes also appear under its parent.
#
# Verdict. A project's suite passes by ITS OWN rule (its script's exit code; for the
# one-process-per-file games: exit code 0 and no SCRIPT ERROR in the log). Engine `ERROR:`
# lines and leak warnings at exit are COUNTED per step (engine_errors=, leaks=) and listed
# per file, but do not fail the baseline: several suites provoke errors on purpose, and what
# matters for a later step is whether the counts change. This script exits non-zero when any
# import/editor-load step or any suite is non-zero, or when a real user dir was written.
#
# Output: <out-dir>/summary.tsv (project, step, exit code, seconds, note), one log per step,
# env.txt (toolchain + load), tree_writes.txt, real_dir_writes.txt, engine_errors.tsv.
# <out-dir> must be empty or absent (a second run must not append to the first).
set -uo pipefail
[[ $# -ge 2 ]] || { echo "usage: baseline.sh <checkout-root> <out-dir> [project ...]" >&2; exit 2; }
ROOT="$(cd "$1" && pwd)"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"; shift 2
[[ -z "$(ls -A "$OUT")" ]] || { echo "baseline.sh: $OUT is not empty; use a fresh folder" >&2; exit 2; }
REAL_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"; REAL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"; REAL_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
MARK="$OUT/.start_marker"; : >"$MARK"; FAILED=0
GODOT="${GODOT:-godot}"
PER_TEST_TIMEOUT="${PER_TEST_TIMEOUT:-240}"
SUITE_TIMEOUT="${SUITE_TIMEOUT:-3600}"
export XDG_DATA_HOME="$OUT/xdg/data" XDG_CONFIG_HOME="$OUT/xdg/config" XDG_CACHE_HOME="$OUT/xdg/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
SUMMARY="$OUT/summary.tsv"
printf 'project\tstep\trc\tseconds\tnote\n' >"$SUMMARY"
printf 'project\tlog\tengine_errors\tleaks\tscript_errors\n' >"$OUT/engine_errors.tsv"

{
  echo "date_utc: $(date -u +%FT%TZ)"
  echo "checkout: $ROOT"
  echo "commit: $(git -C "$ROOT" rev-parse HEAD 2>/dev/null)"
  echo "godot: $("$GODOT" --version 2>/dev/null)"
  echo "kernel: $(uname -srm)"
  echo "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ //') x$(nproc)"
  echo "uptime: $(uptime)"
  free -m | sed 's/^/mem: /'
} >>"$OUT/env.txt"

if [[ $# -gt 0 ]]; then PROJECTS=("$@"); else
  # Same discovery rule as deploy-web.sh (project.godot), plus nested projects.
  mapfile -t PROJECTS < <(cd "$ROOT" && find . -name project.godot -not -path './.git/*' -not -path '*/.godot/*' \
    -not -path './gamo-studio/*' | sed 's|^\./||; s|/project.godot$||' | sort)
fi

[[ ${#PROJECTS[@]} -gt 0 ]] || { echo "baseline.sh: no project found under $ROOT" >&2; exit 2; }

record() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" >>"$SUMMARY"; }
# Counts in one log: engine ERROR lines, leak warnings at exit, SCRIPT ERROR lines.
# The columns overlap: Godot prints the leak notice "N resources still in use at exit" as an
# ERROR: line, so it is counted under engine_errors AND under leaks. Subtract to compare.
count_err()  { grep -cE '^[[:space:]]*ERROR:' "$1" 2>/dev/null || true; }
count_leak() { grep -cE 'leaked at exit|still in use at exit' "$1" 2>/dev/null || true; }
count_serr() { grep -c 'SCRIPT ERROR' "$1" 2>/dev/null || true; }
note_log()   { # project log -> appends a row to engine_errors.tsv when anything was found
  local e l s; e=$(count_err "$2"); l=$(count_leak "$2"); s=$(count_serr "$2")
  if [[ "$e" != 0 || "$l" != 0 || "$s" != 0 ]]; then printf '%s\t%s\t%s\t%s\t%s\n' "$1" "${2#"$OUT/"}" "$e" "$l" "$s" >>"$OUT/engine_errors.tsv"; fi
}

step() { # project step-name timeout command...
  local proj="$1" name="$2" to="$3"; shift 3
  local log="$OUT/$(echo "$proj" | tr / _)/$name.log"; mkdir -p "$(dirname "$log")"
  local t0=$SECONDS
  timeout -s KILL "$to" "$@" >"$log" 2>&1; local rc=$?
  note_log "$proj" "$log"
  record "$proj" "$name" "$rc" "$((SECONDS - t0))" "script_errors=$(count_serr "$log") engine_errors=$(count_err "$log") leaks=$(count_leak "$log") load=$(cut -d' ' -f1 /proc/loadavg)"
  [[ $rc -eq 0 ]] || FAILED=1
  return $rc
}

gd_loop() { # project glob -- one process per test script, the way the small games document it
  local proj="$1" pattern="$2" dir="$OUT/$(echo "$1" | tr / _)/tests"; mkdir -p "$dir"
  local pass=0 fail=0 serr=0 tout=0 werr=0 wleak=0 t0=$SECONDS f
  for f in "$ROOT/$proj"/$pattern; do
    [[ -f "$f" ]] || continue
    local rel="${f#"$ROOT/$proj/"}" log="$dir/$(basename "$f" .gd).log"
    timeout -s KILL "$PER_TEST_TIMEOUT" "$GODOT" --headless --path "$ROOT/$proj" --script "res://$rel" >"$log" 2>&1
    local rc=$?
    if [[ $rc -eq 137 || $rc -eq 124 ]]; then tout=$((tout + 1)); echo "TIMEOUT $rel" >>"$dir/_failed.txt"
    elif grep -q 'SCRIPT ERROR' "$log"; then serr=$((serr + 1)); echo "SCRIPT_ERROR rc=$rc $rel" >>"$dir/_failed.txt"
    elif [[ $rc -ne 0 ]]; then fail=$((fail + 1)); echo "FAIL rc=$rc $rel" >>"$dir/_failed.txt"
    else pass=$((pass + 1)); fi
    note_log "$proj" "$log"
    [[ "$(count_err "$log")" == 0 ]] || werr=$((werr + 1))
    [[ "$(count_leak "$log")" == 0 ]] || wleak=$((wleak + 1))
  done
  local bad=$((fail + serr + tout))
  [[ $bad -eq 0 ]] || FAILED=1
  record "$proj" "suite" "$bad" "$((SECONDS - t0))" "files pass=$pass fail=$fail script_error=$serr timeout=$tout files_with_engine_errors=$werr files_with_leaks=$wleak load=$(cut -d' ' -f1 /proc/loadavg)"
}

for proj in "${PROJECTS[@]}"; do
  P="$ROOT/$proj"
  [[ -f "$P/project.godot" ]] || { record "$proj" "discover" 2 0 "no project.godot"; FAILED=1; continue; }
  echo "== $proj  ($(date -u +%T), load $(cut -d' ' -f1-3 /proc/loadavg))"
  step "$proj" import1 600 "$GODOT" --headless --path "$P" --import || true
  step "$proj" import2 600 "$GODOT" --headless --path "$P" --import || true
  step "$proj" editor_load 600 "$GODOT" --headless --path "$P" --editor --quit || true
  case "$proj" in
    quadrillion-corn)      RESULTS="$OUT/quadrillion-corn/results" step "$proj" suite "$SUITE_TIMEOUT" "$P/tests/run.sh" ;;
    momonium|popcorn-glory|windup|momonium/experiments)
                           step "$proj" suite "$SUITE_TIMEOUT" "$P/tools/check.sh" ;;
    motorio|gunslinger|looproom)
                           gd_loop "$proj" 'tests/test_*.gd' ;;
    bubble-wrap-empire|snowball-relay)
                           gd_loop "$proj" 'tests/test_sim.gd' ;;
    *)                     record "$proj" suite -1 0 "no documented headless suite" ;;
  esac
  git -C "$ROOT" status --porcelain --untracked-files=all -- "$proj" 2>/dev/null | sed "s|^|$proj\t|" >>"$OUT/tree_writes.txt"
done
echo "uptime_end: $(uptime)" >>"$OUT/env.txt"

# Was a REAL user directory written during the run? Godot's shared folders, plus every custom
# user dir a project declares (config/custom_user_dir_name -> $XDG_DATA_HOME/<name>).
REAL_DIRS=("$REAL_DATA/godot" "$REAL_CONFIG/godot" "$REAL_CACHE/godot")
for proj in "${PROJECTS[@]}"; do
  custom=$(sed -n 's/^config\/custom_user_dir_name="\(.*\)"$/\1/p' "$ROOT/$proj/project.godot" 2>/dev/null | head -1)
  [[ -n "$custom" ]] && REAL_DIRS+=("$REAL_DATA/$custom")
done
: >"$OUT/real_dir_writes.txt"
for d in "${REAL_DIRS[@]}"; do [[ -d "$d" ]] && find "$d" -newer "$MARK" >>"$OUT/real_dir_writes.txt" 2>/dev/null; done
{ echo "real_dirs_checked: ${REAL_DIRS[*]}"; echo "real_dir_files_modified_during_run: $(wc -l <"$OUT/real_dir_writes.txt")"; } >>"$OUT/env.txt"
n_real=$(wc -l <"$OUT/real_dir_writes.txt")
record "(all)" "isolation" "$n_real" 0 "files or directories modified under the real user dirs during the run (0 expected; see real_dir_writes.txt)"
[[ "$n_real" -eq 0 ]] || FAILED=1
rm -f "$MARK"
echo "== done -> $SUMMARY  (verdict: $([[ $FAILED -eq 0 ]] && echo PASS || echo FAIL))"
exit $FAILED
