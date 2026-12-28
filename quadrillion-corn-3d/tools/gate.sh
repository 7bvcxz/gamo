#!/usr/bin/env bash
# The quality gate of the game (GAMO Studio qa.run), said shortly:  tools/gate.sh [suite ...]      default: every suite
set -u
cd "$(dirname "$0")/../../gamo-studio"
T="$(mktemp)"; trap 'rm -f "$T"' EXIT
args=(--project quadrillion-corn-3d --allow capture,input,control,fixture); [ $# -gt 0 ] && args+=(--suites "$(IFS=,; echo "$*")")
node bin/gstudio qa.run "${args[@]}" >"$T"
python3 -I - "$T" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); r=d.get('result') or {}
if not d.get('ok'): print('ERROR', json.dumps(d.get('error'),ensure_ascii=False)[:1500]); sys.exit(1)
for c in r.get('checks',[]): print(c.get('verdict') or c.get('status'), c.get('suite'), c.get('id'), json.dumps(c.get('reason') or c.get('reasons') or c.get('why') or '',ensure_ascii=False)[:400])
print('gate', r.get('verdict') or r.get('status'), {k:v for k,v in r.items() if not isinstance(v,(list,dict))})
P
