#!/usr/bin/env bash
# The quality gate of the game (GAMO Studio qa.run), said shortly:  tools/gate.sh [suite ...]      default: every suite
set -u
cd "$(dirname "$0")/../../gamo-studio"
# frame times measure the machine when others use it: wait for a quiet one, ten minutes at most, and say what it was
case " ${*:-performance} " in *" performance "*|*" time "*)
  for i in $(seq 60); do l=$(cut -d' ' -f1 /proc/loadavg); [ "${l%.*}" -lt "${QUIET:-7}" ] && break; sleep 10; done; echo "load before: $(cut -d' ' -f1-3 /proc/loadavg)";;
esac
T="$(mktemp)"; trap 'rm -f "$T"' EXIT
args=(--project quadrillion-corn-3d --allow capture,input,control,fixture); [ $# -gt 0 ] && args+=(--suites "$(IFS=,; echo "$*")")
node bin/gstudio qa.run "${args[@]}" >"$T"
python3 -I - "$T" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); r=d.get('result') or (d.get('error') or {}).get('details') or {}
if 'results' not in r: print('gate ERROR', json.dumps(d.get('error'),ensure_ascii=False)[:1500]); sys.exit(1)
for c in r['results']:
    m={k:v for k,v in (c.get('measured') or c.get('metrics') or {}).items() if not isinstance(v,(list,dict))}
    print(c.get('status'), c['key'], '' if c.get('status')=='passed' and not m else json.dumps(m or c.get('why') or c.get('message') or '',ensure_ascii=False)[:700])
print('gate', r['gate']['status'], r['gate'].get('why') or '', r['run'])
sys.exit(0 if d.get('ok') else 1)
P
