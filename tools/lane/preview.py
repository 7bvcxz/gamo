#!/usr/bin/env python3
"""A Step's build put where it is played, and seen to be played there (#308): one command, and a record of what each part took.

    python3 -I tools/lane/preview.py <game> --step 63 --issue 296 [--tail <file with the commit's last lines>]
                                     [--old <a save of an older build>] [--theme <id>] [--without-qa "why"] [--dry | --look]
    python3 -I tools/lane/preview.py --check          the tool's own test

It is a PREVIEW of one Step, not a batch-verified release: what the lane put off is still owed (lane.py status).
In this order, and it stops at the first that does not hold:
  1. nothing uncommitted in the game, its adapter or its published build; and the fast lane of this Step passed on
     exactly this tree, for its developer AND for an independent QA (step<N>-qa.json, lane.py --role qa) that ran no
     fewer checks than the developer's. --without-qa "why" puts it out where NO lane of a QA ran on this tree, and the
     record and the report then say "QA 없음" and why. A QA's lane that ran on this tree and did not pass is never
     passed over.
  2. the version (project.godot) is a patch above every version put out before, and no other version still waits for
     the public address
  3. the game's own deploy (<game>/tools/deploy.sh, else ./deploy-web.sh <game>): this game and no other. An engine
     error in what it prints stops it
  4. node tools/pages/check.mjs <game>: every published game whole, only this one changed
  5. the build opened in a real browser from this machine, served as Pages serves it (<game>/tests/e2e/live.mjs)
  6. the build (docs/<game> and a new docs/engine, nothing else that happens to be staged) committed WITH its record,
     which says `propagation pending`, and pushed
  7. the public address waited for (at most ten minutes, a look every 50 s) and opened in a real browser: the pack that
     was just built has to answer. Then the record says `playable`. When it does not come in time the record stays
     `propagation pending`: the Step is not called playable, and `--look` is run later (it deploys nothing).
The record is tools/lane/records/<game>/preview-<version>.json. Exit 0: playable. 3: pending. 1: not put out, or the
public build did not pass its look (then: mend, raise the patch version, and put the mended one out).
When 3-5 fail the build lies in docs/<game> uncommitted: `git checkout -- docs/<game>` and remove what is new there.
What it does NOT do: it does not open the HeyDive page (that needs the owner's sign-in; the page shows the Pages
address that is looked at here), and it does not know whether the owner approved previews for the game (AGENTS.md).
The whole run takes up to a quarter of an hour: start it where a command may run that long.
"""
import argparse, datetime, glob, json, os, re, subprocess, sys, time, urllib.request

PAGES = "https://7bvcxz.github.io/gamo/"
ENTRY = "https://www.heydive.in/game/gamo/"
OUT = ("playable", "propagation pending", "the public build did not pass its look")      # the states of a build that was pushed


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


def parts(version):
    m = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)", version or "")
    return tuple(int(x) for x in m.groups()) if m else None


def ready(row, qa_row, tree, rec, version, without_qa=None, others=()):
    """Why this tree is not to be put out as this version, or None. Pure: the files and git are read by main().
    `rec`: this version's own record, {} when there is none. `others`: the records of the other versions."""
    if not row or row.get("result") != "passed":
        return "the fast lane of this Step has not passed"
    if row.get("tree") != tree:
        return f"the fast lane of this Step passed on another tree ({str(row.get('tree', ''))[:8]}) than the one here ({tree[:8]}): run it again"
    if qa_row and qa_row.get("tree") == tree and qa_row.get("result") != "passed":
        return f"the independent QA's lane ran on this tree and did not pass ({qa_row.get('result')}): nothing passes that over"
    if not without_qa:
        if not qa_row:
            return "there is no record of an independent QA's lane (lane.py check … --role qa --rev <commit>); or say --without-qa \"why\""
        if qa_row.get("result") != "passed":
            return f"the independent QA's lane did not pass ({qa_row.get('result')})"
        if qa_row.get("tree") != tree:
            return f"the independent QA's lane passed on another tree ({str(qa_row.get('tree', ''))[:8]}) than the one here ({tree[:8]})"
        missed = sorted(set(row.get("checks", {})) - set(qa_row.get("checks", {})))
        if missed:
            return (f"the independent QA's lane did not run {len(missed)} of the developer's checks ({', '.join(missed[:6])}{', …' if len(missed) > 6 else ''}): "
                    "run it with the developer's --base, and --also what is left")
    elif len(without_qa.strip()) < 12:
        return "--without-qa needs the reason in a sentence"
    mine = parts(version)
    if not mine:
        return f"the version {version!r} is not major.minor.patch"
    if rec.get("status") in OUT and rec.get("tree") != tree:
        return f"{version} was put out before from another source ({str(rec.get('source', ''))[:8]}): raise the patch version"
    if rec.get("status") == "playable":
        return f"{version} of this very source is playable already ({rec.get('looked_at')})"
    if rec.get("status") == "the public build did not pass its look":
        return f"{version} was put out and did not pass its look at the public address: mend it and raise the patch version"
    for o in others:
        if o.get("status") == "propagation pending":
            return f"{o.get('version')} still waits for the public address: look at it first (--look --of {o.get('version')}), nothing new goes out meanwhile"
        theirs = parts(o.get("version"))
        if theirs and o.get("status") in OUT:
            if theirs[:2] != mine[:2]:
                return f"{version} is not a patch of {o.get('version')}, which was put out before: only the patch number goes up"
            if theirs[2] >= mine[2]:
                return f"{version} is not above {o.get('version')}, which was put out before"
    return None


def engine_errors(text):
    """What an export printed that an engine says when something is wrong."""
    return [l.strip() for l in text.splitlines() if re.search(r"SCRIPT ERROR|^\s*ERROR:", l)]


def check():
    """The tool's own test: the refusals, without git, an engine or a browser."""
    t, u = "a" * 40, "b" * 40
    five = {"result": "passed", "tree": t, "checks": dict.fromkeys("abcde")}
    two = {"result": "passed", "tree": t, "checks": dict.fromkeys("ab")}
    why = "a mend of a broken public build that cannot wait"
    out12 = {"version": "0.1.12", "status": "playable", "tree": u}
    cases = [
        ("the lane did not pass", ready({"result": "failed", "tree": t}, five, t, {}, "0.1.13"), "has not passed"),
        ("no lane at all", ready(None, five, t, {}, "0.1.13"), "has not passed"),
        ("the lane passed on another tree", ready({**five, "tree": u}, five, t, {}, "0.1.13"), "another tree"),
        ("no QA", ready(five, None, t, {}, "0.1.13"), "no record of an independent QA"),
        ("QA failed", ready(five, {**five, "result": "failed"}, t, {}, "0.1.13"), "did not pass"),
        ("QA failed on this tree, and --without-qa said", ready(five, {**five, "result": "failed"}, t, {}, "0.1.13", why), "nothing passes that over"),
        ("QA timed out on this tree, and --without-qa said", ready(five, {**five, "result": "timeout"}, t, {}, "0.1.13", why), "nothing passes that over"),
        ("QA on another tree", ready(five, {**five, "tree": u}, t, {}, "0.1.13"), "QA's lane passed on another tree"),
        ("QA did not run three of the developer's checks", ready(five, two, t, {}, "0.1.13"), "did not run 3 of the developer's checks (c, d, e)"),
        ("without QA and without a reason", ready(five, None, t, {}, "0.1.13", "later"), "needs the reason"),
        ("the version was out from another source", ready(five, five, t, {"status": "playable", "tree": u}, "0.1.13"), "raise the patch version"),
        ("pending from another source", ready(five, five, t, {"status": "propagation pending", "tree": u}, "0.1.13"), "raise the patch version"),
        ("it failed its public look from another source", ready(five, five, t, {"status": OUT[2], "tree": u}, "0.1.13"), "raise the patch version"),
        ("it failed its public look from this source", ready(five, five, t, {"status": OUT[2], "tree": t}, "0.1.13"), "mend it and raise"),
        ("the same is out already", ready(five, five, t, {"status": "playable", "tree": t}, "0.1.13"), "playable already"),
        ("another version still waits for the public address", ready(five, five, t, {}, "0.1.14", None, [{"version": "0.1.13", "status": "propagation pending", "tree": u}]), "still waits"),
        ("a version below one that is out", ready(five, five, t, {}, "0.1.11", None, [out12]), "is not above"),
        ("a minor version", ready(five, five, t, {}, "0.2.0", None, [out12]), "only the patch number"),
        ("a major version", ready(five, five, t, {}, "9.0.0", None, [out12]), "only the patch number"),
        ("a version that is no version", ready(five, five, t, {}, "next", None, [out12]), "not major.minor.patch"),
    ]
    bad = 0
    for name, got, want in cases:
        fine = got is not None and want in got
        bad += 0 if fine else 1
        print(f"{'ok' if fine else 'FAIL'} refused: {name}" + ("" if fine else f" -- {got}"))
    for name, got in [("developer and QA passed on this tree, a patch above the last", ready(five, five, t, {}, "0.1.13", None, [out12])),
                      ("without QA, with its reason, where no QA ran on this tree", ready(five, None, t, {}, "0.1.13", why)),
                      ("without QA, where a QA failed on an older tree", ready(five, {**five, "tree": u, "result": "failed"}, t, {}, "0.1.13", why)),
                      ("pending, of this very tree: the look goes on", ready(five, five, t, {"status": "propagation pending", "tree": t}, "0.1.13", None, [out12])),
                      ("the QA ran the developer's checks and one more", ready(two, five, t, {}, "0.1.13")),
                      ("the first version of a game", ready(five, five, t, {}, "0.1.0"))]:
        bad += 0 if got is None else 1
        print(f"{'ok' if got is None else 'FAIL'} let through: {name}" + ("" if got is None else f" -- {got}"))
    said = engine_errors("exporting\nSCRIPT ERROR: Parse Error\n   ERROR: Condition \"x\" is true.\nsavepack: end\nno ERROR here")
    fine = len(said) == 2 and engine_errors("deployed: now the check\nWARNING: a warning") == []
    bad += 0 if fine else 1
    print(f"{'ok' if fine else 'FAIL'} an export's engine errors are found, and nothing in a clean one ({said})")
    print("preview OK" if not bad else f"preview FAILED {bad}")
    sys.exit(1 if bad else 0)


def main():
    if "--check" in sys.argv[1:]:
        check()
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("game"); ap.add_argument("--step", type=int, required=True); ap.add_argument("--issue", type=int, required=True)
    ap.add_argument("--tail", help="a file whose text ends the commit messages (attribution)")
    ap.add_argument("--old", help="a save of an older build for the live look"); ap.add_argument("--theme", help="a theme to ask for in the live look")
    ap.add_argument("--without-qa", metavar="WHY", help="put it out though no independent QA's lane ran on this tree, and say why: the record says so")
    ap.add_argument("--dry", action="store_true", help="say what would be done, and do the checks of 1 and 2 only")
    ap.add_argument("--look", action="store_true", help="only the public look of a build that was pushed before (after `propagation pending`)")
    ap.add_argument("--of", metavar="VERSION", help="with --look: the version whose record is meant, when project.godot has gone on to another")
    a = ap.parse_args()
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    game = os.path.join(repo, a.game)
    records = os.path.join(repo, "tools", "lane", "records", a.game)
    tail = ("\n\n" + open(a.tail, encoding="utf-8").read().strip() + "\n") if a.tail else "\n"
    version = re.search(r'^config/version="([^"]+)"', open(os.path.join(game, "project.godot"), encoding="utf-8").read(), re.M).group(1)
    if a.look and a.of:
        version = a.of
    file = os.path.join(records, f"preview-{version}.json")
    rec = json.load(open(file, encoding="utf-8")) if os.path.exists(file) else {}
    others = [json.load(open(f, encoding="utf-8")) for f in sorted(glob.glob(os.path.join(records, "preview-*.json"))) if os.path.abspath(f) != os.path.abspath(file)]
    live = os.path.join(game, "tests", "e2e", "live.mjs")
    look_env = {**({"OLD": os.path.abspath(a.old)} if a.old else {}), **({"THEME": a.theme} if a.theme else {})}
    out = os.path.join(os.path.expanduser("~/.cache/gamo-lane/preview"), a.game, version); os.makedirs(out, exist_ok=True)

    def stop(why, code=1):
        print(f"PREVIEW NOT PUT OUT: {why}" if code == 1 else f"PREVIEW {why}"); sys.exit(code)

    def write(status):
        rec.update({"format": "gamo-preview", "game": a.game, "step": a.step, "issue": a.issue, "version": version, "status": status, "written": now(),
                    "address": f"{ENTRY}{a.game}", "pages": f"{PAGES}{a.game}/", "kind": "a preview of one Step: what the lane put off is still owed",
                    "heydive_entry": "not opened by this tool: it needs the owner's sign-in. It shows the Pages address that was looked at"})
        os.makedirs(records, exist_ok=True); json.dump(rec, open(file, "w", encoding="utf-8"), indent=1, ensure_ascii=False); open(file, "a").write("\n")

    def push(then="then --look"):
        p = subprocess.run(["git", "push", "-q", "origin", "HEAD:main"], cwd=repo, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if p.returncode != 0:
            stop(f"PENDING: the commit is made and was NOT pushed ({p.stdout.strip()[-300:]}). Push it, {then}", 3)

    def unpushed():
        try:
            return git(repo, "rev-list", "--count", "origin/main..HEAD") != "0"
        except subprocess.CalledProcessError:
            return True

    def keep(status):
        """The record alone, in a commit of its own: whatever else is staged stays where it is."""
        write(status)
        git(repo, "add", "--", file)
        subprocess.run(["git", "commit", "-q", "-m", f"Preview record of {a.game} {version}, Step {a.step}: {status} (#{a.issue}){tail}", "--", file], cwd=repo, check=True)
        push(f"and that is all: the record says `{status}`")

    def public_look():
        waited, t = 0, time.time()
        while served(a.game) != rec["pack"] and waited < 12:
            time.sleep(50); waited += 1
        rec.setdefault("seconds", {})["waited_for_pages"] = round(rec["seconds"].get("waited_for_pages", 0) + time.time() - t, 1)
        if served(a.game) != rec["pack"]:
            stop(f"PENDING: the public address still names {served(a.game)}, not {rec['pack']}. Later: --look", 3)
        code, text, took = run(["node", live, f"{PAGES}{a.game}/", os.path.join(out, "public")], game, {**look_env, "EXPECT": rec["pack"]}, 900)
        rec["seconds"]["public_look"] = took; rec["public_look"] = [l for l in text.splitlines() if re.match(r"(ok|FAIL|web) ", l)]; rec["looked_at"] = now()
        rec.setdefault("build_commit", git(repo, "log", "-1", "--format=%H", "--", f"docs/{a.game}")); rec.setdefault("pushed", now())
        print("\n".join(rec["public_look"]))      # before the record is kept: a push of the record that is refused must not hide what was seen
        if code != 0:
            keep(OUT[2]); stop("the public build did not pass its look: mend it, raise the patch version, put the mended one out\n" + "\n".join(l for l in rec["public_look"] if l.startswith("FAIL")))
        keep("playable")
        print(f"PREVIEW PLAYABLE at the public address: {a.game} {version} ({rec['pack']}), Step {a.step}, source {rec['source'][:8]}\n  {PAGES}{a.game}/   (the HeyDive page {ENTRY}{a.game} shows this address; it was not opened: it needs the owner's sign-in)\n  seconds: {rec['seconds']}")

    if a.look:
        if rec.get("status") in ("playable", OUT[2]) and unpushed():
            push(f"and that is all: the record says `{rec['status']}`"); stop(f"the record of {version} was pushed now: {rec['status']}", 0 if rec["status"] == "playable" else 1)
        if rec.get("status") != "propagation pending": stop(f"there is no pending preview of {version} to look at ({rec.get('status')})")
        if unpushed(): push()
        return public_look()
    # 1 and 2
    if git(repo, "status", "--porcelain", "--", a.game, f"gamo-studio/adapters/{a.game}", f"docs/{a.game}"):
        stop("there is something uncommitted in the game, its adapter or its published build")
    lane = os.path.join(records, f"step{a.step}.json")
    row = json.load(open(lane, encoding="utf-8")) if os.path.exists(lane) else None
    qa = os.path.join(records, f"step{a.step}-qa.json"); qa_row = json.load(open(qa, encoding="utf-8")) if os.path.exists(qa) else None
    tree = git(repo, "rev-parse", f"HEAD:{a.game}")
    why = ready(row, qa_row, tree, rec, version, a.without_qa, others)
    if why: stop(f"Step {a.step}: {why}")
    if rec.get("status") == "propagation pending":
        stop(f"{version} of this source was pushed and waits for the public address: --look")
    source = git(repo, "rev-parse", "HEAD")
    qa_here = qa_row if qa_row and qa_row.get("tree") == tree else None
    rec.clear()
    rec.update({"source": source, "tree": tree, "began": now(), "seconds": {},
                "lane": {"result": row["result"], "ended": row["ended"], "base": row.get("base"), "checks": len(row.get("checks", {})), "put_off": sorted(row.get("deferred", {}))},
                "qa": ({"result": qa_here["result"], "ended": qa_here["ended"], "base": qa_here.get("base"), "checks": len(qa_here.get("checks", {})), "same_tree": True} if qa_here and not a.without_qa
                       else f"QA 없음: {a.without_qa}"),
                "qa_last_record": ({"result": qa_row.get("result"), "ended": qa_row.get("ended"), "tree": str(qa_row.get("tree", ""))[:12], "of_this_tree": qa_row.get("tree") == tree} if qa_row else None)})
    if a.dry:
        print(f"would put out {a.game} {version} from {source[:8]} (lane passed {row['ended']}, {len(row.get('checks', {}))} checks, {len(row.get('deferred', {}))} put off; QA: {rec['qa']})"); return
    if not os.path.exists(live): stop(f"the game has no look at its deployed build ({live})")
    # 3
    own = os.path.join(game, "tools", "deploy.sh")
    code, text, took = run([own] if os.path.exists(own) else [os.path.join(repo, "deploy-web.sh"), a.game], repo)
    rec["seconds"]["export"] = took
    open(os.path.join(out, "export.log"), "w", encoding="utf-8").write(text)
    if code != 0: stop("the export failed:\n" + text[-1500:])
    if engine_errors(text): stop(f"the export ended with 0 and the engine said ({os.path.join(out, 'export.log')}):\n" + "\n".join(engine_errors(text)[:8]))
    rec["pack"] = json.load(open(os.path.join(repo, "docs", a.game, "version.json")))["pack"]
    # 4
    code, text, took = run(["node", "tools/pages/check.mjs", a.game], repo); rec["seconds"]["pages_check"] = took
    if code != 0: stop("the published games are not whole:\n" + text[-1500:])
    rec["pages_check"] = text.strip().splitlines()[-1]
    # 5
    code, text, took = run(["node", live, os.path.join(repo, "docs"), os.path.join(out, "local")], game, {**look_env, "EXPECT": rec["pack"]}, 900)
    rec["seconds"]["local_look"] = took; rec["local_look"] = [l for l in text.splitlines() if re.match(r"(ok|FAIL|web) ", l)]
    if code != 0: stop("the build did not pass its look on this machine:\n" + "\n".join(l for l in rec["local_look"] if l.startswith("FAIL")) + text[-600:])
    # 6: the build and its record in one commit, and only they: what another session has staged is not this commit's
    built = [f"docs/{a.game}"] + (["docs/engine"] if git(repo, "status", "--porcelain", "--", "docs/engine") else [])
    write("propagation pending")
    git(repo, "add", "-A", "--", *built, file)
    subprocess.run(["git", "commit", "-q", "-m", f"{a.game} {version} is put out: a preview of Step {a.step} (#{a.issue})\n\nThe export of {source[:12]}, on which the fast lane passed. {rec['pages_check']}\nA preview: what the lane put off is owed by the next batch checkpoint.{tail}", "--", *built, file], cwd=repo, check=True)
    rec["build_commit"] = git(repo, "rev-parse", "HEAD"); rec["pushed"] = now()
    push()
    # 7
    public_look()


if __name__ == "__main__":
    main()
