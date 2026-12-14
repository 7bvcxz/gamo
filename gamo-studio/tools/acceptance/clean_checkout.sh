#!/usr/bin/env bash
# Step 03 acceptance from a CLEAN CHECKOUT of a commit (not the working tree):
#   tools/acceptance/clean_checkout.sh <commit> <out-dir>
# 1. records the machine load; 2. snapshots every real user folder (content hashes);
# 3. checks out <commit> into a fresh detached worktree under $GAMO_STUDIO_HOME;
# 4. runs bootstrap.sh (npm ci from the lockfile + doctor), unit and integration tests, and the
#    inventory twice (it must be identical); 5. snapshots the real user folders again and diffs;
# 6. removes the worktree. Every output goes to <out-dir>; SHA256SUMS at the end.
set -uo pipefail
COMMIT="${1:?commit}"; OUT="$(mkdir -p "${2:?out-dir}" && cd "$2" && pwd)"
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
: "${GAMO_STUDIO_HOME:?set GAMO_STUDIO_HOME (on this host: a folder on ~/Workspace)}"
export GAMO_STUDIO_HOME
WT="$(mktemp -d "$GAMO_STUDIO_HOME/clean-XXXXXX")"
cleanup() { git -C "$REPO" worktree remove --force "$WT/gamo" >/dev/null 2>&1; chmod -R u+w "$WT" 2>/dev/null; rm -rf "$WT"; }   # provisioned templates are 0555/0444
trap cleanup EXIT
step() { local name="$1"; shift; local t0=$(date +%s.%N); "$@" > "$OUT/$name.out" 2>&1; local rc=$?; printf '%-22s exit %-3s %6.1fs\n' "$name" "$rc" "$(echo "$(date +%s.%N) - $t0" | bc)" | tee -a "$OUT/steps.txt"; return 0; }
{ date -u +%FT%TZ; uptime; free -m; } > "$OUT/machine.txt"
node "$HERE/realdirs.mjs" > "$OUT/realdirs_before.txt"
git -C "$REPO" worktree add -q --detach "$WT/gamo" "$COMMIT" || exit 5
S="$WT/gamo/gamo-studio"
echo "commit $(git -C "$WT/gamo" rev-parse HEAD) clean=$(git -C "$WT/gamo" status --porcelain | wc -l)" > "$OUT/checkout.txt"
test ! -e "$S/node_modules" && echo "node_modules absent before bootstrap: yes" >> "$OUT/checkout.txt"
step bootstrap "$S/bootstrap.sh"
step version node "$S/bin/gstudio" --version
step unit npm --prefix "$S" test
export GAMO_STUDIO_TEST_TMP="$WT/test-tmp" GAMO_STUDIO_KEEP_TMP=1
step integration npm --prefix "$S" run test:integration
step inventory_1 node "$S/bin/gstudio" inventory --invariants
step inventory_2 node "$S/bin/gstudio" inventory --invariants
step run_create node "$S/bin/gstudio" run.create --kind acceptance
step run_list node "$S/bin/gstudio" run.list
step run_clean_denied node "$S/bin/gstudio" run.clean --keep-last 50 --dry-run    # must exit 4 (E_PERMISSION): destructive needs --allow
step run_clean_dry node "$S/bin/gstudio" run.clean --keep-last 50 --dry-run --allow destructive
# keep the integration evidence (sandbox screenshot, logs) before the worktree goes
find "$WT/test-tmp" -name 'sandbox_web.png' -exec cp {} "$OUT/" \; 2>/dev/null
find "$WT/test-tmp" -path '*/runs/*/logs/*.log' -newer "$OUT/machine.txt" -exec sh -c 'cp "$1" "$2/log_$(basename "$(dirname "$(dirname "$1")")")_$(basename "$1")"' _ {} "$OUT" \; 2>/dev/null
node "$HERE/realdirs.mjs" > "$OUT/realdirs_after.txt"
if diff -u "$OUT/realdirs_before.txt" "$OUT/realdirs_after.txt" > "$OUT/realdirs.diff"; then echo "real user folders: unchanged ($(wc -l < "$OUT/realdirs_before.txt") files)" >> "$OUT/steps.txt"; else echo "real user folders: CHANGED (see realdirs.diff)" >> "$OUT/steps.txt"; fi
{ uptime; free -m; } >> "$OUT/machine.txt"
rc=0
grep -qE "^run_clean_denied +exit 4 " "$OUT/steps.txt" || rc=1
grep -vE "^run_clean_denied" "$OUT/steps.txt" | grep -qE "exit [1-9]" && rc=1
grep -q "real user folders: unchanged" "$OUT/steps.txt" || rc=1
# the inventory must be identical across the two runs (review F-M4)
h1=$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).result.inventory_sha256)' "$OUT/inventory_1.out")
h2=$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).result.inventory_sha256)' "$OUT/inventory_2.out")
echo "inventory sha256: $h1 / $h2" >> "$OUT/steps.txt"
{ [ -n "$h1" ] && [ "$h1" = "$h2" ]; } || { echo "inventory differs between the two runs" >> "$OUT/steps.txt"; rc=1; }
echo "verdict: exit $rc" >> "$OUT/steps.txt"
# checksums last, after every write to $OUT (Step 03 delta N-2)
(cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
exit $rc
