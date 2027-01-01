#!/usr/bin/env python3
"""A Step's build put where it is played, and seen to be played there (#308): one command, and a record of what each part took.

    python3 -I tools/lane/preview.py <game> --step 63 --issue 296 [--tail <file with the commit's last lines>]
                                     [--old <a save of an older build>] [--theme <id>] [--dry]

It is a PREVIEW of one Step, not a batch-verified release: what the lane put off is still owed (lane.py status).
In this order, and it stops at the first that does not hold:
  1. nothing uncommitted in the game or its adapter, and the fast lane of this Step passed on exactly this tree
  2. the version is one that was not put out before (project.godot; patch only)
  3. the game's own deploy (<game>/tools/deploy.sh, else ./deploy-web.sh <game>): this game and no other
  4. node tools/pages/check.mjs <game>: every published game whole, only this one changed
  5. the build opened in a real browser from this machine, served as Pages serves it (<game>/tests/e2e/live.mjs)
  6. the build committed and pushed
  7. the public address waited for (at most ten minutes, a look every 50 s) and opened in a real browser: the pack that
     was just built has to answer. When it does not come in time the record says `propagation pending`: the Step is
     not called playable, and the command is run again later with --look (it deploys nothing then).
The record goes to tools/lane/records/<game>/preview-<version>.json and is committed. Exit 0: playable. 3: pending. 1: not put out.
When 3–5 fail the build lies in docs/<game> uncommitted: `git checkout -- docs/<game>` and remove what is new there.
"""
import argparse, datetime, json, os, re, subprocess, sys, time, urllib.request

PAGES = "https://7bvcxz.github.io/gamo/"
ENTRY = "https://www.heydive.in/game/gamo/"


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def run(cmd, cwd, env=None, limit=1800):
    t = time.time()
    p = subprocess.run(cmd, cwd=cwd, env={**os.environ, **(env or {})}, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=limit)
    return p.returncode, p.stdout, round(time.time() - t, 1)


def git(repo, *a):
    return subprocess.run(["git", *a], cwd=repo, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True).stdout.strip()


def served(game):
    """The pack the public address names now; None when it cannot be read."""
    try:
        q = urllib.request.Request(f"{PAGES}{game}/version.json?{int(time.time())}", headers={"User-Agent": "gamo-preview"})
        return json.load(urllib.request.urlopen(q, timeout=20)).get("pack")
    except Exception:
        return None


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("game"); ap.add_argument("--step", type=int, required=True); ap.add_argument("--issue", type=int, required=True)
    ap.add_argument("--tail", help="a file whose text ends the commit messages (attribution)")
    ap.add_argument("--old", help="a save of an older build for the live look"); ap.add_argument("--theme", help="a theme to ask for in the live look")
    ap.add_argument("--dry", action="store_true", help="say what would be done, and do the checks of 1 and 2 only")
    ap.add_argument("--look", action="store_true", help="only the public look of a build that was pushed before (after `propagation pending`)")
    a = ap.parse_args()
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    game = os.path.join(repo, a.game)
    records = os.path.join(repo, "tools", "lane", "records", a.game)
    tail = ("\n\n" + open(a.tail, encoding="utf-8").read().strip() + "\n") if a.tail else "\n"
    version = re.search(r'^config/version="([^"]+)"', open(os.path.join(game, "project.godot"), encoding="utf-8").read(), re.M).group(1)
    file = os.path.join(records, f"preview-{version}.json")
    rec = json.load(open(file, encoding="utf-8")) if os.path.exists(file) else {}
    live = os.path.join(game, "tests", "e2e", "live.mjs")
    look_env = {**({"OLD": os.path.abspath(a.old)} if a.old else {}), **({"THEME": a.theme} if a.theme else {})}
    out = os.path.join(os.path.expanduser("~/.cache/gamo-lane/preview"), a.game, version); os.makedirs(out, exist_ok=True)

    def stop(why, code=1):
        print(f"PREVIEW NOT PUT OUT: {why}" if code == 1 else f"PREVIEW {why}"); sys.exit(code)

    def keep(status):
        rec.update({"format": "gamo-preview", "game": a.game, "step": a.step, "issue": a.issue, "version": version, "status": status, "written": now(),
                    "address": f"{ENTRY}{a.game}", "pages": f"{PAGES}{a.game}/", "kind": "a preview of one Step: what the lane put off is still owed"})
        os.makedirs(records, exist_ok=True); json.dump(rec, open(file, "w", encoding="utf-8"), indent=1, ensure_ascii=False); open(file, "a").write("\n")
        git(repo, "add", file); subprocess.run(["git", "commit", "-q", "-m", f"Preview record of {a.game} {version}, Step {a.step}: {status} (#{a.issue}){tail}"], cwd=repo, check=True)
        subprocess.run(["git", "push", "-q", "origin", "HEAD"], cwd=repo, check=True)

    def public_look():
        waited, t = 0, time.time()
        while served(a.game) != rec["pack"] and waited < 12:
            time.sleep(50); waited += 1
        rec.setdefault("seconds", {})["waited_for_pages"] = round(time.time() - t, 1)
        if served(a.game) != rec["pack"]:
            keep("propagation pending"); stop(f"PENDING: the public address still names {served(a.game)}, not {rec['pack']}. Later: --look", 3)
        code, text, took = run(["node", live, f"{PAGES}{a.game}/", os.path.join(out, "public")], game, {**look_env, "EXPECT": rec["pack"]}, 900)
        rec["seconds"]["public_look"] = took; rec["public_look"] = [l for l in text.splitlines() if re.match(r"(ok|FAIL|web) ", l)]; rec["looked_at"] = now()
        if code != 0:
            keep("the public build did not pass its look"); stop("the public build did not pass its look:\n" + "\n".join(l for l in rec["public_look"] if l.startswith("FAIL")))
        keep("playable")
        print(f"PREVIEW PLAYABLE: {a.game} {version} ({rec['pack']}), Step {a.step}, source {rec['source'][:8]}: {ENTRY}{a.game}  ({PAGES}{a.game}/)\n  seconds: {rec['seconds']}")

    if a.look:
        if rec.get("status") != "propagation pending": stop(f"there is no pending preview of {version} to look at ({rec.get('status')})")
        return public_look()
    # 1
    if git(repo, "status", "--porcelain", "--", a.game, f"gamo-studio/adapters/{a.game}", f"docs/{a.game}"):
        stop("there is something uncommitted in the game, its adapter or its published build")
    lane = os.path.join(records, f"step{a.step}.json")
    row = json.load(open(lane, encoding="utf-8")) if os.path.exists(lane) else None
    tree = git(repo, "rev-parse", f"HEAD:{a.game}")
    if not row or row.get("result") != "passed": stop(f"the fast lane of Step {a.step} has not passed ({lane})")
    if row.get("tree") != tree: stop(f"the fast lane of Step {a.step} passed on another tree ({row.get('tree', '')[:8]}) than the one here ({tree[:8]}): run it again")
    qa = os.path.join(records, f"step{a.step}-qa.json"); qa_row = json.load(open(qa, encoding="utf-8")) if os.path.exists(qa) else None
    # 2
    if rec.get("status") in ("playable", "propagation pending") and rec.get("tree") != tree:
        stop(f"{version} was put out before from another source ({rec.get('source', '')[:8]}): raise the patch version")
    if rec.get("status") == "playable": stop(f"{version} of this very source is playable already ({rec.get('looked_at')})")
    source = git(repo, "rev-parse", "HEAD")
    rec.update({"source": source, "tree": tree, "began": now(), "seconds": {}, "lane": {"result": row["result"], "ended": row["ended"], "checks": len(row.get("checks", {})), "put_off": sorted(row.get("deferred", {}))},
                "qa": ({"result": qa_row["result"], "ended": qa_row["ended"], "same_tree": qa_row.get("tree") == tree} if qa_row else "none: no record of an independent lane")})
    if a.dry:
        print(f"would put out {a.game} {version} from {source[:8]} (lane passed {row['ended']}, {len(row.get('deferred', {}))} checks put off; QA: {rec['qa']})"); return
    if not os.path.exists(live): stop(f"the game has no look at its deployed build ({live})")
    # 3
    own = os.path.join(game, "tools", "deploy.sh")
    code, text, took = run([own] if os.path.exists(own) else [os.path.join(repo, "deploy-web.sh"), a.game], repo)
    rec["seconds"]["export"] = took
    if code != 0: stop("the export failed:\n" + text[-1500:])
    rec["pack"] = json.load(open(os.path.join(repo, "docs", a.game, "version.json")))["pack"]
    # 4
    code, text, took = run(["node", "tools/pages/check.mjs", a.game], repo); rec["seconds"]["pages_check"] = took
    if code != 0: stop("the published games are not whole:\n" + text[-1500:])
    rec["pages_check"] = text.strip().splitlines()[-1]
    # 5
    code, text, took = run(["node", live, os.path.join(repo, "docs"), os.path.join(out, "local")], game, {**look_env, "EXPECT": rec["pack"]}, 900)
    rec["seconds"]["local_look"] = took; rec["local_look"] = [l for l in text.splitlines() if re.match(r"(ok|FAIL|web) ", l)]
    if code != 0: stop("the build did not pass its look on this machine:\n" + "\n".join(l for l in rec["local_look"] if l.startswith("FAIL")) + text[-600:])
    # 6
    git(repo, "add", "-A", "--", f"docs/{a.game}")
    subprocess.run(["git", "commit", "-q", "-m", f"{a.game} {version} is put out: a preview of Step {a.step} (#{a.issue})\n\nThe export of {source[:12]}, on which the fast lane passed. {rec['pages_check']}\nA preview: what the lane put off is owed by the next batch checkpoint.{tail}"], cwd=repo, check=True)
    subprocess.run(["git", "push", "-q", "origin", "HEAD"], cwd=repo, check=True)
    rec["build_commit"] = git(repo, "rev-parse", "HEAD"); rec["pushed"] = now()
    # 7
    public_look()


if __name__ == "__main__":
    main()
