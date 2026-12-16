#!/usr/bin/env bash
# GAMO Studio CI (Step 26, architecture/RELEASE.md): the same steps locally and in .github/workflows/gamo-studio.yml.
#   tools/ci/ci.sh            unit tests
#   tools/ci/ci.sh --release  also the release gates on the reference: a build from the clean commit, verified (hashes,
#                             pack, Chromium desktop and mobile), its QA gate, release.verify. Nothing is deployed: the
#                             reference is never public, and Studio never deploys.
# A Studio home of its own is used (GAMO_STUDIO_HOME, default a temporary folder), never a person's.
set -euo pipefail
cd "$(dirname "$0")/../.."
STUDIO="$PWD"; GS="node $STUDIO/bin/gstudio"; REF=gamo-studio-reference-sandbox
export GAMO_STUDIO_HOME="${GAMO_STUDIO_HOME:-$(mktemp -d "${TMPDIR:-/tmp}/gstudio-ci-XXXXXX")}"
echo "== Studio CI: node $(node --version), godot $(godot --version 2>/dev/null || echo none), home $GAMO_STUDIO_HOME"
echo "== unit tests"; npm test --silent
if [ "${1:-}" != "--release" ]; then echo "== done (unit)"; exit 0; fi
j() { node -e 'const l=require("fs").readFileSync(0,"utf8").trim().split("\n").at(-1); const e=JSON.parse(l); const v=process.argv[1].split(".").reduce((o,k)=>o?.[k], e); process.stdout.write(String(v ?? ""));' "$1"; }
trap '$GS daemon.stop --ndjson >/dev/null 2>&1 || true' EXIT
$GS daemon.start --ndjson >/dev/null
echo "== build.export (clean commit)"; B=$($GS build.export --json "{\"project\":\"$REF\",\"label\":\"ci\"}" --ndjson | j result.build); echo "   $B"
echo "== build.verify"; [ "$($GS build.verify --json "{\"project\":\"$REF\",\"build\":\"$B\"}" --ndjson | j result.ok)" = true ]
echo "== qa.run (release checks)"; Q=$($GS qa.run --json "{\"project\":\"$REF\",\"checks\":[\"release/web-export\",\"unit/content-schema\",\"regression/economy\"],\"label\":\"ci\"}" --ndjson | j result.run); echo "   $Q"
echo "== release.verify"; [ "$($GS release.verify --json "{\"project\":\"$REF\",\"build\":\"$B\",\"qa_run\":\"$Q\"}" --ndjson | j result.gates_ok)" = true ]
echo "== done: every release gate passed; nothing deployed (the reference is never public)"
