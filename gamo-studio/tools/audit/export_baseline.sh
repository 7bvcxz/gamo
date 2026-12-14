#!/usr/bin/env bash
# GAMO Studio Step 00 -- build baseline: does every project still export to Web from source,
# is the export repeatable, and is it the pack that is committed under docs/?
#
#   export_baseline.sh <detached-checkout> <empty-out-dir> [project ...]
#
# Per project (run AFTER baseline.sh, so the import cache exists): exports the "Web" preset twice
# into temp folders under <out-dir> (never into docs/), and records the pack size and SHA-256
# of both, whether the two are byte-identical, and whether either equals the committed pack
# (docs/<name>/version.json -> pack; deploy-web.sh names packs by the first 12 hex digits of
# their SHA-256). Uses the same XDG isolation as baseline.sh. Nothing is deployed.
#
# Reading the result: "repeatable=no" is not a defect by itself (Godot re-randomises ids in
# scenes without unique_id and reuses .godot/exported -- AGENTS.md 2026-10-25); it means a
# later "the adapter did not change the pack" check cannot be a plain hash comparison for that
# project. "matches_committed=no" means the committed pack was built from other source, another
# cache state, or post-processed; this tool cannot tell which.
# Exit code: non-zero if any export fails or produces no pack.
set -uo pipefail
[[ $# -ge 2 ]] || { echo "usage: export_baseline.sh <checkout-root> <out-dir> [project ...]" >&2; exit 2; }
ROOT="$(cd "$1" && pwd)"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"; shift 2
[[ -z "$(ls -A "$OUT")" ]] || { echo "export_baseline.sh: $OUT is not empty; use a fresh folder" >&2; exit 2; }
GODOT="${GODOT:-godot}"
export XDG_DATA_HOME_REAL="${XDG_DATA_HOME:-$HOME/.local/share}"
# Export templates live in the real data home; point Godot at an isolated data home that links them.
export XDG_DATA_HOME="$OUT/xdg/data" XDG_CONFIG_HOME="$OUT/xdg/config" XDG_CACHE_HOME="$OUT/xdg/cache"
mkdir -p "$XDG_DATA_HOME/godot" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
ln -s "$XDG_DATA_HOME_REAL/godot/export_templates" "$XDG_DATA_HOME/godot/export_templates"
if [[ $# -gt 0 ]]; then PROJECTS=("$@"); else
  mapfile -t PROJECTS < <(cd "$ROOT" && find . -name project.godot -not -path './.git/*' -not -path '*/.godot/*' \
    -not -path './gamo-studio/*' | sed 's|^\./||; s|/project.godot$||' | sort)
fi
TSV="$OUT/export.tsv"; FAILED=0
printf 'project\texport1_rc\texport2_rc\tseconds\tpack_bytes\tsha256_1\tsha256_2\trepeatable\tcommitted_pack\tcommitted_sha256\tmatches_committed\tengine_errors\n' >"$TSV"
{ echo "date_utc: $(date -u +%FT%TZ)"; echo "commit: $(git -C "$ROOT" rev-parse HEAD)"; echo "godot: $("$GODOT" --version)"; echo "uptime: $(uptime)"; } >"$OUT/env.txt"
for proj in "${PROJECTS[@]}"; do
  P="$ROOT/$proj"; name="$(echo "$proj" | tr / -)"; W="$OUT/$name"; mkdir -p "$W/a" "$W/b"
  grep -q '^name="Web"' "$P/export_presets.cfg" 2>/dev/null || { printf '%s\t-\t-\t0\t-\t-\t-\t-\t-\t-\t-\tno Web preset\n' "$proj" >>"$TSV"; continue; }
  echo "== $proj  ($(date -u +%T), load $(cut -d' ' -f1-3 /proc/loadavg))"
  t0=$SECONDS
  timeout -s KILL 900 "$GODOT" --headless --path "$P" --export-release Web "$W/a/index.html" >"$W/export1.log" 2>&1; rc1=$?
  timeout -s KILL 900 "$GODOT" --headless --path "$P" --export-release Web "$W/b/index.html" >"$W/export2.log" 2>&1; rc2=$?
  secs=$((SECONDS - t0))
  s1="-"; s2="-"; bytes="-"
  [[ -f "$W/a/index.pck" ]] && { s1=$(sha256sum "$W/a/index.pck" | cut -d' ' -f1); bytes=$(stat -c%s "$W/a/index.pck"); }
  [[ -f "$W/b/index.pck" ]] && s2=$(sha256sum "$W/b/index.pck" | cut -d' ' -f1)
  [[ "$s1" != "-" && "$s2" != "-" && $rc1 -eq 0 && $rc2 -eq 0 ]] || FAILED=1
  rep=no; [[ "$s1" != "-" && "$s1" == "$s2" ]] && rep=yes
  cpack=$(sed -n 's/.*"pack":"\([^"]*\)".*/\1/p' "$ROOT/docs/$name/version.json" 2>/dev/null | head -1)
  csha="-"; match="-"
  if [[ -n "$cpack" && -f "$ROOT/docs/$name/$cpack" ]]; then
    csha=$(sha256sum "$ROOT/docs/$name/$cpack" | cut -d' ' -f1); match=no
    [[ "$csha" == "$s1" || "$csha" == "$s2" ]] && match=yes
  fi
  errs=$(cat "$W/export1.log" "$W/export2.log" | grep -cE '^[[:space:]]*ERROR:|SCRIPT ERROR' || true)
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$proj" "$rc1" "$rc2" "$secs" "$bytes" "$s1" "$s2" "$rep" "${cpack:--}" "$csha" "$match" "$errs" >>"$TSV"
  rm -f "$W"/a/index.wasm "$W"/b/index.wasm      # 38 MB each; the pack and the logs are the evidence
done
git -C "$ROOT" status --porcelain --untracked-files=all >"$OUT/tree_writes.txt" 2>/dev/null
echo "uptime_end: $(uptime)" >>"$OUT/env.txt"
echo "== done -> $TSV  (verdict: $([[ $FAILED -eq 0 ]] && echo PASS || echo FAIL))"
exit $FAILED
