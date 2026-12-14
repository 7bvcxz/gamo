#!/usr/bin/env bash
# Proves that web_smoke.mjs can FAIL. Builds throwaway copies of the smallest committed build
# in a temp folder and requires: the untouched copy passes; a truncated pack fails; missing
# engine files fail; a page that logs a console error while the engine runs fails FOR THAT
# reason; a page that requests an off-machine URL fails FOR THAT reason.
# Not covered (the verdict is known not to catch it): engine up, wrong scene drawn.
#
#   PLAYWRIGHT_DIR=<dir> web_smoke_selftest.sh <docs-root> <out-dir> [build-name, default nowhere]
set -uo pipefail
[[ $# -ge 2 ]] || { echo "usage: web_smoke_selftest.sh <docs-root> <out-dir> [build]" >&2; exit 2; }
DOCS="$(cd "$1" && pwd)"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"; NAME="${3:-nowhere}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
pack=$(sed -n 's/.*"pack":"\([^"]*\)".*/\1/p' "$DOCS/$NAME/version.json")
[[ -n "$pack" && -f "$DOCS/$NAME/$pack" ]] || { echo "selftest: no pack for $NAME" >&2; exit 2; }

mk() { mkdir -p "$WORK/$1"; cp -r "$DOCS/$NAME" "$WORK/$1/$NAME"; cp -r "$DOCS/engine" "$WORK/$1/engine"; }
mk good
mk broken_pack;  head -c 100 "$DOCS/$NAME/$pack" >"$WORK/broken_pack/$NAME/$pack"
mk no_engine;    rm -rf "$WORK/no_engine/engine"; mkdir "$WORK/no_engine/engine"
inject() { for f in "$WORK/$1/$NAME"/*.html; do sed -i "0,/<head>/s||<head><script>$2</script>|" "$f"; done; }
mk console_error;    inject console_error    "console.error('selftest: deliberate console error')"
mk external_request; inject external_request "new Image().src='https://selftest.invalid/pixel.png'"

run() { node "$HERE/web_smoke.mjs" "$WORK/$1" "$OUT/$1" --deadline-ms 20000 "$NAME" >"$OUT/$1.out" 2>&1; echo $?; }
good=$(run good); bp=$(run broken_pack); ne=$(run no_engine); ce=$(run console_error); er=$(run external_request)
{
  echo "good              exit=$good  (must be 0)   $(tail -1 "$OUT/good.out")"
  echo "broken_pack       exit=$bp  (must be 1)   $(tail -1 "$OUT/broken_pack.out")"
  echo "no_engine         exit=$ne  (must be 1)   $(tail -1 "$OUT/no_engine.out")"
  echo "console_error     exit=$ce  (must be 1, engine running, reason: console error)   $(tail -1 "$OUT/console_error.out")"
  echo "external_request  exit=$er  (must be 1, reason: off-machine request)   $(tail -1 "$OUT/external_request.out")"
} | tee "$OUT/selftest.txt"
ce_ok=0; grep -q 'engine [0-9]* ms' "$OUT/console_error.out" && grep -q 'console error' "$OUT/console_error.out" && ce_ok=1
er_ok=0; grep -q 'off-machine request' "$OUT/external_request.out" && er_ok=1
if [[ "$good" == 0 && "$bp" == 1 && "$ne" == 1 && "$ce" == 1 && "$er" == 1 && $ce_ok == 1 && $er_ok == 1 ]]; then echo "SELFTEST PASS" | tee -a "$OUT/selftest.txt"; exit 0; fi
echo "SELFTEST BROKEN: the smoke verdict does not separate good from bad builds" | tee -a "$OUT/selftest.txt"; exit 1
