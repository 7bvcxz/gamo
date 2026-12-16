#!/usr/bin/env bash
# GAMO Studio CI (Step 26, architecture/RELEASE.md): the same steps locally and in .github/workflows/gamo-studio.yml.
#   tools/ci/ci.sh            unit tests
#   tools/ci/ci.sh --release  also the release gates on the reference: a build from the clean commit, verified (hashes,
#                             pack, bridges, Chromium desktop and mobile), its QA gate, a rollback rehearsal,
#                             release.verify. Nothing is deployed: the reference is never public, and Studio never deploys.
# A Studio home of its own is used (GAMO_STUDIO_HOME, default a temporary folder, removed at the end), never a person's.
# Every Godot started here — the unit tests' and Studio's own — gets XDG data, config and cache folders of its own in
# that home (review F13): Godot writes its editor data and a project's user folder on any start. The export templates
# are linked in read-only, and Chromium is still found where Playwright installed it.
set -euo pipefail
cd "$(dirname "$0")/../.."
STUDIO="$PWD"; GS="node $STUDIO/bin/gstudio"; REF=gamo-studio-reference-sandbox
OWN_HOME=""
if [ -z "${GAMO_STUDIO_HOME:-}" ]; then OWN_HOME="$(mktemp -d "${TMPDIR:-/tmp}/gstudio-ci-XXXXXX")"; export GAMO_STUDIO_HOME="$OWN_HOME"; fi
REAL_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-${XDG_CACHE_HOME:-$HOME/.cache}/ms-playwright}"
GENV="$GAMO_STUDIO_HOME/ci-godot-env"; mkdir -p "$GENV/data/godot/export_templates" "$GENV/config" "$GENV/cache"
for t in "$REAL_DATA"/godot/export_templates/*; do [ -d "$t" ] && ln -sfn "$t" "$GENV/data/godot/export_templates/$(basename "$t")"; done
export XDG_DATA_HOME="$GENV/data" XDG_CONFIG_HOME="$GENV/config" XDG_CACHE_HOME="$GENV/cache"
cleanup() {
  [ "${1:-}" = release ] && { $GS daemon.stop --ndjson >/dev/null 2>&1 || true; }
  # Studio's evidence is write-once (0444 files, 0555 folders): made writable before a home this script made is removed
  if [ -n "$OWN_HOME" ] && [ "${GAMO_STUDIO_KEEP_TMP:-}" != 1 ]; then chmod -R u+w "$OWN_HOME" 2>/dev/null || true; rm -rf "$OWN_HOME"; fi
}
echo "== Studio CI: node $(node --version), godot $(godot --version 2>/dev/null || echo none), home $GAMO_STUDIO_HOME, Godot user folders under $GENV"
if [ "${1:-}" != "--release" ]; then trap 'cleanup' EXIT; echo "== unit tests"; npm test --silent; echo "== done (unit)"; exit 0; fi
trap 'cleanup release' EXIT
echo "== unit tests"; npm test --silent
j() { node -e 'const l=require("fs").readFileSync(0,"utf8").trim().split("\n").at(-1); const e=JSON.parse(l); const v=process.argv[1].split(".").reduce((o,k)=>o?.[k], e); process.stdout.write(String(v ?? ""));' "$1"; }
$GS daemon.start --ndjson >/dev/null
echo "== build.export (clean commit)"; B=$($GS build.export --json "{\"project\":\"$REF\",\"label\":\"ci\"}" --ndjson | j result.build); echo "   $B"
echo "== build.verify (with Chromium)"; [ "$($GS build.verify --json "{\"project\":\"$REF\",\"build\":\"$B\"}" --ndjson | j result.ok)" = true ]
echo "== qa.run (release checks)"; Q=$($GS qa.run --json "{\"project\":\"$REF\",\"checks\":[\"release/web-export\",\"unit/content-schema\",\"regression/economy\"],\"label\":\"ci\"}" --ndjson | j result.run); echo "   $Q"
echo "== release.rehearse (the build stands for what is deployed: the reference never is)"; [ "$($GS release.rehearse --json "{\"project\":\"$REF\",\"build\":\"$B\",\"current\":\"$B\"}" --ndjson | j result.ok)" = true ]
echo "== release.verify"; [ "$($GS release.verify --json "{\"project\":\"$REF\",\"build\":\"$B\",\"qa_run\":\"$Q\"}" --ndjson | j result.gates_ok)" = true ]
echo "== done: every release gate passed; nothing deployed (the reference is never public)"
