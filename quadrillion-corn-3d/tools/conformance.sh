#!/usr/bin/env bash
# The adapter against the game, said shortly:  tools/conformance.sh          static
#                                              tools/conformance.sh live     and the live sessions, written into studio.json (after a commit)
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"; cd "$here/../gamo-studio"
python3 "$here/tools/studio_inventory.py" --check || exit 1
T="$(mktemp)"; trap 'rm -f "$T"' EXIT
say() { python3 -I - "$T" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); e=d.get('error') or {}; r=d.get('result') or e.get('details') or e
bad=[c for c in r.get('checks',[]) if not c.get('ok')]
for c in bad: print('FAIL',c['id'],json.dumps(c.get('detail'),ensure_ascii=False)[:1500])
ok=bool(d.get('ok')) and r.get('ok',True) and not bad
print('conformance','OK' if ok else 'FAILED '+' '.join(str(e.get(k,'')) for k in ('code','message')), r.get('manifest_sha256',''))
sys.exit(0 if ok else 1)
P
}
# the data against its schema: a tenth of a second, and otherwise only the whole unit suite asks it (#271: two steps had added what the schema did not know)
node bin/gstudio content.validate --project quadrillion-corn-3d >"$T"; python3 -I - "$T" <<'P' || exit 1
import json,sys
d=json.load(open(sys.argv[1])); r=d.get('result') or {}
if not (d.get('ok') and r.get('ok')): print('conformance FAILED: the data:', json.dumps(r.get('problems') or d.get('error'),ensure_ascii=False)[:1500]); sys.exit(1)
P
node bin/gstudio adapter.conformance --project quadrillion-corn-3d >"$T"; say || exit 1
[ "${1:-}" = live ] || exit 0
rev="$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['result']['manifest_sha256'])" "$T")"
node bin/gstudio adapter.conform --project quadrillion-corn-3d --expected-revision "$rev" --allow authoring >"$T"; say
