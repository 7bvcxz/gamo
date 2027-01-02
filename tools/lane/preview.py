#!/usr/bin/env python3
"""A Step's build put where it is played, and seen to be played there (#308): one command, and a record of what each part took.

    python3 -I tools/lane/preview.py <game> --step 63 --issue 296 [--tail <file with the commit's last lines>]
                                     [--old <a save of an older build>] [--theme <id>] [--dry]

It is a PREVIEW of one Step, not a batch-verified release: what the lane put off is still owed (lane.py status).
In this order, and it stops at the first that does not hold:
  1. nothing uncommitted in the game or its adapter, and the fast lane of this Step passed on exactly this tree, for its
     developer AND for an independent QA (step<N>-qa.json, lane.py --role qa). --without-qa "why" puts it out without
     the second, and the record and the report then say "QA 없음" and why: for a mend that cannot wait, not for a habit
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


def ready(row, qa_row, tree, rec, version, without_qa=None):
    """Why this tree is not to be put out as this version, or None. Pure: the files and git are read by main()."""
    if not row or row.get("result") != "passed":
        return "the fast lane of this Step has not passed"
    if row.get("tree") != tree:
        return f"the fast lane of this Step passed on another tree ({str(row.get('tree', ''))[:8]}) than the one here ({tree[:8]}): run it again"
    if not without_qa:
        if not qa_row:
            return "there is no record of an independent QA's lane (lane.py check … --role qa --rev <commit>); or say --without-qa \"why\""
        if qa_row.get("result") != "passed":
            return f"the independent QA's lane did not pass ({qa_row.get('result')})"
        if qa_row.get("tree") != tree:
            return f"the independent QA's lane passed on another tree ({str(qa_row.get('tree', ''))[:8]}) than the one here ({tree[:8]})"
    elif len(without_qa.strip()) < 12:
        return "--without-qa needs the reason in a sentence"
    if rec.get("status") in ("playable", "propagation pending") and rec.get("tree") != tree:
        return f"{version} was put out before from another source ({str(rec.get('source', ''))[:8]}): raise the patch version"
    if rec.get("status") == "playable":
        return f"{version} of this very source is playable already ({rec.get('looked_at')})"
    return None


def check():
    """The tool's own test: the refusals, without git, an engine or a browser."""
    t, u = "a" * 40, "b" * 40
    ok_row = {"result": "passed", "tree": t}
    cases = [
        ("the lane did not pass", ready({"result": "failed", "tree": t}, ok_row, t, {}, "0.1.1"), "has not passed"),
        ("no lane at all", ready(None, ok_row, t, {}, "0.1.1"), "has not passed"),
        ("the lane passed on another tree", ready({"result": "passed", "tree": u}, ok_row, t, {}, "0.1.1"), "another tree"),
        ("no QA", ready(ok_row, None, t, {}, "0.1.1"), "no record of an independent QA"),
        ("QA failed", ready(ok_row, {"result": "failed", "tree": t}, t, {}, "0.1.1"), "did not pass"),
        ("QA on another tree", ready(ok_row, {"result": "passed", "tree": u}, t, {}, "0.1.1"), "QA's lane passed on another tree"),
        ("without QA and without a reason", ready(ok_row, None, t, {}, "0.1.1", "later"), "needs the reason"),
        ("the version was out from another source", ready(ok_row, ok_row, t, {"status": "playable", "tree": u}, "0.1.1"), "raise the patch version"),
        ("pending from another source", ready(ok_row, ok_row, t, {"status": "propagation pending", "tree": u}, "0.1.1"), "raise the patch version"),
        ("the same is out already", ready(ok_row, ok_row, t, {"status": "playable", "tree": t}, "0.1.1"), "playable already"),
    ]
    bad = 0
    for name, got, want in cases:
        fine = got is not None and want in got
        bad += 0 if fine else 1
        print(f"{'ok' if fine else 'FAIL'} refused: {name}" + ("" if fine else f" -- {got}"))
    for name, got in [("developer and QA passed on this tree", ready(ok_row, ok_row, t, {}, "0.1.1")),
                      ("without QA, with its reason", ready(ok_row, None, t, {}, "0.1.1", "a mend of a broken public build that cannot wait")),
                      ("a build that failed its public look is put out again from the same tree", ready(ok_row, ok_row, t, {"status": "the public build did not pass its look", "tree": t}, "0.1.1"))]:
        bad += 0 if got is None else 1
        print(f"{'ok' if got is None else 'FAIL'} let through: {name}" + ("" if got is None else f" -- {got}"))
    print("preview OK" if not bad else f"preview FAILED {bad}")
    sys.exit(1 if bad else 0)


def main():
    if "--check" in sys.argv[1:]:
        check()
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("game"); ap.add_argument("--step", type=int, required=True); ap.add_argument("--issue", type=int, required=True)
    ap.add_argument("--tail", help="a file whose text ends the commit messages (attribution)")
    ap.add_argument("--old", help="a save of an older build for the live look"); ap.add_argument("--theme", help="a theme to ask for in the live look")
    ap.add_argument("--without-qa", metavar="WHY", help="put it out though no independent QA's lane passed on this tree, and say why: the record says so")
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
    qa = os.path.join(records, f"step{a.step}-qa.json"); qa_row = json.load(open(qa, encoding="utf-8")) if os.path.exists(qa) else None
    why = ready(row, qa_row, tree, rec, version, a.without_qa)      # 1 and 2
    if why: stop(f"Step {a.step}: {why}")
    source = git(repo, "rev-parse", "HEAD")
    rec.update({"source": source, "tree": tree, "began": now(), "seconds": {}, "lane": {"result": row["result"], "ended": row["ended"], "checks": len(row.get("checks", {})), "put_off": sorted(row.get("deferred", {}))},
                "qa": ({"result": qa_row["result"], "ended": qa_row["ended"], "same_tree": qa_row.get("tree") == tree} if qa_row and not a.without_qa else f"QA 없음: {a.without_qa}")})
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
