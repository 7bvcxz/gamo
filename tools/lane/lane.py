#!/usr/bin/env python3
"""The fast lane of a feature step, and the count of what still waits for a batch checkpoint (#307). Policy: AGENTS.md, "검증의 박자".

  python3 -I tools/lane/lane.py check <game> --step 45 --issue 278 [--rev COMMIT] [--base COMMIT | --of COMMIT ...] [--also ID ...] [--role qa] [--dry]
        what changed (--base..--rev, or the working tree) decides which checks run; all of it within the budget (120 s), the copy and the import included
  python3 -I tools/lane/lane.py status [game]
        the steps verified in the fast lane since the last green checkpoint, what they put off, and whether a checkpoint is due
  python3 -I tools/lane/lane.py batch <game> --name step62 [--rev COMMIT] [--only ID ...]
        the long checks, without the budget. Green only when every one passed on one revision and nothing that was put off is left uncovered
  python3 -I tools/lane/lane.py --check        its own test (synthetic; half a minute), and whether each game's lane.json says only what is heard

A check has PASSED only when it ended by itself, with exit 0, with its own word for it, with at least one thing really checked, and with no error of the
engine in its output. What did not end in time is `timeout`, what could not be run is `blocked`, what was not run is in `deferred`, with a reason. None of
these is ever called passed. A run is made on a copy of one exact tree (git's own id of it), in a home of its own: nothing of the working folder or of
another run is written. A game says what it has in gamo-studio/adapters/<game>/qa/lane.json; one that says nothing gets the default (import, start, the
tests that name what changed). Records: tools/lane/records/<game>/. Exit: 0 passed, 1 failed, 3 timeout, 4 a checkpoint is due first, 5 blocked."""
import argparse, collections, concurrent.futures as cf, contextlib, datetime, fcntl, fnmatch, hashlib, json, os, pathlib, re, shutil, signal, subprocess, sys, tempfile, threading, time

HERE = pathlib.Path(__file__).resolve().parent
BROKE = re.compile(r"SCRIPT ERROR|Parse Error|Failed to load script")      # never let pass, whatever a manifest says
ENGINE = re.compile(r"SCRIPT ERROR|Parse Error|Failed to load script|^[ \t]*(USER |SHADER )?ERROR:(?!.*(still in use|leaked|PagedAllocator).*at exit)", re.M)
WARNED = re.compile(r"^[ \t]*(WARNING|ERROR):", re.M)      # a game whose own runner lets no warning pass says "warnings_fail": true
BUDGET, EVERY, LATEST = 120.0, 18, 20
RESERVE = 6.0                       # seconds kept back for ending what still runs and writing it down
DEFAULT = {"tests": {"glob": "tests/test_*.gd"}, "always": ["boot"], "always_docs": ["boot"], "checks": {"boot": {"run": ["godot", "--headless", "--path", ".", "--quit-after", "120"], "pass": "Godot Engine", "s": 5}}}
EXIT = {"passed": 0, "failed": 1, "timeout": 3, "blocked": 5}


def git(repo, *a, **kw):
    r = subprocess.run(["git", "-C", str(repo), *a], capture_output=True, text=True, **kw)
    if r.returncode:
        raise SystemExit("lane: git %s: %s" % (" ".join(a[:3]), r.stderr.strip()[:300]))
    return r.stdout


def home():
    p = pathlib.Path(os.environ.get("GAMO_LANE_HOME") or pathlib.Path(os.environ.get("XDG_CACHE_HOME", pathlib.Path.home() / ".cache")) / "gamo-lane")
    p.mkdir(parents=True, exist_ok=True)
    return p


def manifest(repo, game, rev=None):
    """Which checks go with which change: as the tree has it, or as the commit has it that is checked."""
    name = f"gamo-studio/adapters/{game}/qa/lane.json"
    if rev:
        got = subprocess.run(["git", "-C", str(repo), "show", f"{rev}:{name}"], capture_output=True, text=True)
        m = json.loads(got.stdout) if got.returncode == 0 else {}
    else:
        f = repo / name
        m = json.loads(f.read_text()) if f.exists() else {}
    out = {**DEFAULT, **m}
    out["checks"] = {**DEFAULT["checks"], **m.get("checks", {})}
    out["folder"] = m.get("folder", game)
    return out


def tree_of(repo, rev):
    """Git's id of the tree to be tested: a commit's, or the working folder's as it is now, new files included (through an index of its own: the real one is not touched)."""
    if rev:
        return git(repo, "rev-parse", rev + "^{tree}").strip()
    with tempfile.TemporaryDirectory() as t:
        env = {**os.environ, "GIT_INDEX_FILE": t + "/index"}
        git(repo, "read-tree", "HEAD", env=env)
        git(repo, "add", "-A", env=env)
        return git(repo, "write-tree", env=env).strip()


def changes(repo, spans, folder, game):
    """{file inside the game (or of its adapter, by its whole path): the text of its changed lines and of the function each stands in}, over every span (from, to) of the step"""
    out = collections.defaultdict(str)
    for a, b in spans:
        for f in [l for l in git(repo, "diff", "--name-only", "--no-renames", a, b, "--", folder, f"gamo-studio/adapters/{game}").splitlines() if l]:
            out[f.removeprefix(folder + "/")] += git(repo, "diff", "-U0", "--no-renames", *(["--function-context"] if f.endswith(".gd") else []), a, b, "--", f)
    return dict(out)


def declared(repo, trees, folder):
    """What the game itself has given a name: its functions, constants and members. (Words that are only English, and what a function calls its own things, choose no test.)"""
    out = set()
    for t in trees:
        r = subprocess.run(["git", "-C", str(repo), "grep", "-hE", r"^(@.* )?(static )?(func|var|const|signal|enum|class_name) ", t, "--", folder + "/*.gd", f":(exclude){folder}/tests"], capture_output=True, text=True)
        out |= set(re.findall(r"^(?:@.* )?(?:static )?(?:func|var|const|signal|enum|class_name) (\w+)", r.stdout, re.M))
    return out


def names_in(f, diff):
    """What a change is about: the names in its changed lines and the functions they stand in; and, apart, all else that is named in those functions: a test of what `_shoot` does
    seldom names `_shoot`, it names the gun."""
    out, around, func = set(), set(), None
    for l in diff.splitlines():
        if f.endswith(".gd") and l[:1] in ("+", "-", " ") and not l.startswith(("+++", "---")):
            (out if l[0] != " " else around).update('"%s"' % s for s in re.findall(r'"([A-Za-z_]\w{2,30})"', re.sub(r"\s#[^\"]*$", "", l)))
            around |= set(re.findall(r"[A-Za-z_]\w{2,}", re.sub(r'"[^"]*"|(^|\s)#.*', "", l[1:])))
        m = re.match(r"^[ +-](?:static )?func (\w+)", l)
        if m:
            func = m[1]
        if l[:1] in "+-" and not l.startswith(("+++", "---")):
            if f.endswith(".json"):
                out |= {'"%s"' % k for k in re.findall(r'"(\w{3,})"\s*:', l)}      # a key of the data: as a test writes it, in quotes
                continue
            out |= set(re.findall(r"[A-Za-z_]\w{2,}", re.sub(r'"[^"]*"|(^|\s)#.*', "", l[1:])))
            if func:
                out.add(func)
    return out, around - out


def needs(m, ids, seconds, jobs):
    """About how long these checks take side by side: by all of them, by those that draw, by the slowest."""
    entry = lambda i: m["checks"].get(i) or m["checks"].get(i.split(":")[0] + ":*") or {}
    cost = lambda i: seconds.get(i, entry(i).get("s", 20))
    return max(sum(map(cost, ids)) / jobs, sum(cost(i) for i in ids if entry(i).get("screen")) / m.get("screens", 2), max(map(cost, ids), default=0))


def select(m, changed, tests, seconds, own, also=(), budget=BUDGET, jobs=6):
    """Which checks run, why, which are put off, which are unknown, and what of the change nothing that runs looks at. `tests`: {id: its text}; `seconds`: how long each took the last time; `own`: the names the game has given. Must-run checks are never dropped for time."""
    pick, why, later, near = [], {}, {}, 0
    entry = lambda i: m["checks"].get(i) or m["checks"].get(i.split(":")[0] + ":*") or {}
    room = lambda ids: needs(m, ids, seconds, jobs)
    group = {p["id"]: set(p["each"]) for p in m.get("batch", {}).get("runs", []) if p.get("each")}

    def take(i, reason, share=None):
        if i in why or i in later:
            return
        if i in m.get("long", []) and i not in also:
            later[i] = reason + "; too long for the fast lane"
        elif share and room(pick + [i]) > (budget - RESERVE) * share:
            later[i] = reason + "; no time for it in the fast lane together with the others"
        else:
            pick.append(i)
            why[i] = reason
    code = {f: d for f, d in changed.items() if not re.search(r"\.(md|txt|import|uid)$|^evidence/|^design/", f)}      # words for people change nothing that runs
    for i in also:
        take(i, "asked for by name")
    for i in m.get("always", []) if code else m.get("always_docs", []):
        take(i, "always")
    for row in m.get("impact", []):
        hit = [f for f in code if any(fnmatch.fnmatch(f, p) for p in row["paths"]) and (not row.get("has") or re.search(row["has"], code[f]))]
        for i in row["checks"] if hit else []:
            if "{stem}" not in i:
                take(i, row.get("why") or f"{hit[0]} changed")
    for f in code:                                  # a test that was changed itself, and a play or a browser spec that was
        stem = pathlib.PurePath(f).stem
        if stem in tests:
            take(stem, f"{f} changed", 0.9)
        for row in m.get("impact", []):
            for i in [c.replace("{stem}", stem) for c in row["checks"] if "{stem}" in c and any(fnmatch.fnmatch(f, p) for p in row["paths"])]:
                if stem in group.get(i.split(":")[0], {stem}):
                    take(i, f"{f} changed", 0.9)
                elif i not in m.get("helpers", []) and i not in why:      # nobody runs it: that is said, and the checkpoint asks for it
                    later[i] = f"{f} changed, and no run of the checkpoint has it: add it to batch.runs, or to \"helpers\" if it is no check"
    # the tests that speak of what was changed, the rarest names first; a name that a third of them has tells nothing
    game_code = {f: d for f, d in code.items() if not f.startswith(("tests/", "tools/", "gamo-studio/"))}
    mine = lambda words: {w for w in words if w in own or w[0] == '"'}
    of_file = {f: tuple(map(mine, names_in(f, d))) for f, d in game_code.items()}
    words = set().union(*[a for a, _ in of_file.values()]) | {pathlib.PurePath(f).stem for f in game_code if f.endswith(".gd")}
    around = set().union(*[b for _, b in of_file.values()]) - words
    heavy = lambda w: 1.0 if w in words else 0.25
    words |= around
    has = {i: {w for w in words if re.search(r"(?<!\w)%s(?!\w)" % re.escape(w), t)} for i, t in tests.items()}
    spread = collections.Counter(w for s in has.values() for w in s)
    has = {i: {w for w in s if spread[w] <= max(2, len(tests) / 3)} for i, s in has.items()}
    score = {i: sum(heavy(w) / spread[w] for w in s) for i, s in has.items()}
    for i in sorted((i for i in tests if score[i] > 0 and i not in why and i not in later), key=lambda i: -score[i]):
        of = "it speaks of " + ", ".join(sorted(has[i], key=lambda w: (-heavy(w), spread[w], w))[:4])
        if i in m.get("long", []):
            later[i] = of + "; too long for the fast lane"
        elif near >= m.get("near", 8):
            later[i] = of + ", but others are nearer to the change"
        elif room(pick + [i]) > max((budget - RESERVE) * 0.6, room(pick) + 0.5):      # what runs beside a slow one and makes nothing longer always has its place
            later[i] = of + "; NO TIME for it in the fast lane together with the others"
        else:
            take(i, of)
            near += 1
    for i in sorted(set(tests) - set(why) - set(later)):
        later[i] = "nothing in it speaks of what changed" if i not in m.get("long", []) else "too long for the fast lane"
    for i in m.get("batch", {}).get("always_later", []) if code else []:
        if i not in why:
            later[i] = "a long check: it belongs to the batch checkpoint"
    for g, each in group.items() if code else []:
        rest = [x for x in each if f"{g}:{x}" not in why and f"{g}:{x}" not in later]
        if rest:
            later[others(g)] = "%d of %d are not of what changed" % (len(rest), len(each))
    unknown = [i for i in pick if i not in tests and not entry(i)]
    read = set().union(*[has[i] for i in pick if i in has]) if pick else set()
    unseen = [f for f in game_code if not (of_file[f][0] | of_file[f][1] | {pathlib.PurePath(f).stem}) & read and not any(fnmatch.fnmatch(f, p) for row in m.get("impact", []) for p in row["paths"])]
    return pick, why, later, unknown, unseen


def others(g):
    """The name of all that a run of the checkpoint has for each name, but for those that a step named one by one."""
    return f"{g} (the others)"


KEYS = {"": "format folder leave_out beside tests always always_docs impact helpers long near budget_s jobs screens warnings_fail checks batch", "impact": "paths has checks why", "checks": "run pass fail count s limit_s env screen alone writes build strict warnings_fail",
        "tests": "glob run pass fail count s limit_s env strict warnings_fail", "batch": "every latest planned always_later runs", "runs": "id run pass fail count env limit_s each at_once alone covers strict of_docs"}


def lint(m, names):
    """What a manifest says that nobody would hear: (a key that does not exist, a path that no file has)."""
    b = m.get("batch", {})
    parts = [("", m), ("tests", m["tests"]), ("batch", b)] + [("impact", r) for r in m.get("impact", [])] + [("checks", c) for c in m["checks"].values()] + [("runs", r) for r in b.get("runs", [])]
    wrong = [f"{where or 'the manifest'}: {k}" for where, d in parts for k in d if k not in KEYS[where].split() and k[0] != "_"]
    idle = [p for r in m.get("impact", []) for p in r.get("paths", []) if not any(fnmatch.fnmatch(n, p) for n in names)]
    return wrong, idle


def spec_of(m, i, files):
    c = m["checks"].get(i) or m["checks"].get(i.split(":")[0] + ":*")
    if c:
        return {"warnings_fail": m.get("warnings_fail", False), **c, "run": [a.replace("{name}", i.split(":", 1)[-1]) for a in c["run"]]}
    t = m["tests"]
    return {"warnings_fail": m.get("warnings_fail", False), **t, "run": [a.replace("{name}", i).replace("{file}", files[i]) for a in t.get("run", ["godot", "--headless", "--path", ".", "--script", "res://{file}"])], "pass": t.get("pass", "^PASS ")}


def judge(code, text, spec):
    """Whether it passed, and how much it checked."""
    warned = WARNED.findall(text)
    bad = BROKE.search(text) or (ENGINE.search(text) if spec.get("strict", True) else None) or (WARNED.search(text) if spec.get("warnings_fail") else None)
    n = re.findall(spec["count"], text, re.M) if spec.get("count") else None
    if n and not n[-1].isdigit():                   # no number in it: the lines themselves are counted
        n = [str(len(n))]
    if spec.get("fail") and re.search(spec["fail"], text, re.M):
        return "failed", n and int(n[-1]), re.search(spec["fail"], text, re.M)[0].strip()[:200]
    if code != 0:
        first = re.search(r"^.*(FAIL|SCRIPT ERROR|ERROR:).*$", text, re.M)
        return "failed", n and int(n[-1]), "exit %s; %s" % (code, first[0][:200] if first else "")
    if bad:
        return "failed", n and int(n[-1]), "exit 0, but " + text[bad.start():].splitlines()[0].strip()[:200]
    said = re.search(r"^\s*FAIL(ED)?\b.*$", text, re.M)
    if said:
        return "failed", n and int(n[-1]), said[0].strip()[:200]
    if not re.search(spec["pass"], text, re.M):
        return "failed", None, "it ended without saying that it passed"
    if n is not None and (not n or int(n[-1]) == 0):
        return "failed", 0, "it checked nothing"
    return "passed", n and int(n[-1]), "%d warnings of the engine" % len(warned) if warned else ""


def end_all(pid):
    """Ends what was begun as `pid`, with all that it began: its whole session, for `timeout` and a shell make groups of their own in it (a screen of a lane that was stopped was still there 90 minutes later)."""
    for p in pathlib.Path("/proc").glob("[0-9]*/stat"):
        with contextlib.suppress(OSError, ValueError, IndexError):
            if int(p.read_text().rpartition(")")[2].split()[3]) == pid:
                os.kill(int(p.parent.name), signal.SIGKILL)


class Runs:
    """The processes of one run: each in a group of its own, so that what they started ends with them, by its id and never by its name."""

    alive = set()                                   # of this process, whichever lane or checkpoint began them

    def __init__(self, end):
        self.end = end

    @staticmethod
    def stop(number, _frame):
        """Whoever stops the lane stops all of it."""
        for pid in list(Runs.alive):
            end_all(pid)
        os._exit(128 + number)

    def one(self, argv, cwd, env, log, limit=None):
        left = (min(self.end, time.monotonic() + limit) if limit else self.end) - time.monotonic()
        if left <= 0.5:
            return None, 0.0
        began = time.monotonic()
        with open(log, "wb") as f:
            p = subprocess.Popen(argv, cwd=cwd, env=env, stdout=f, stderr=subprocess.STDOUT, start_new_session=True)
            Runs.alive.add(p.pid)
            code, broke = None, None
            try:
                while time.monotonic() < began + left:
                    try:
                        code = p.wait(min(1.0, max(0.05, began + left - time.monotonic())))
                        break
                    except subprocess.TimeoutExpired:      # a script that broke off seldom reaches its own end: it has failed, and is not waited for
                        if broke is None and b"SCRIPT ERROR" in pathlib.Path(log).read_bytes():
                            broke = time.monotonic()
                        if broke and time.monotonic() > broke + 5:
                            code = -1
                            break
            finally:
                end_all(p.pid)                      # it, and what it left behind
                p.wait()
                Runs.alive.discard(p.pid)
        return code, time.monotonic() - began


def snapshot(repo, tree, m, h, runs, note):
    """The game and the Studio as they are in that tree, side by side, the game imported; nobody may write in it. Kept by the trees' own ids: another tree is another folder, so nothing old is ever used for something new."""
    folder, out = m["folder"], ["evidence", *m.get("leave_out", [])]
    ids = [git(repo, "rev-parse", f"{tree}:{f}").strip() for f in (folder, "gamo-studio", *m.get("beside", []))]
    engine = subprocess.run(["godot", "--version"], capture_output=True, text=True).stdout.strip() or "?"
    key = hashlib.sha256(" ".join([*ids, engine, *out, "3"]).encode()).hexdigest()[:20]
    kept = h / "trees" / folder.replace("/", "-") / key
    note.update(tree=ids[0], studio=ids[1], engine=engine, key=key, hit=(kept / ".done").exists())
    if note["hit"]:
        os.utime(kept)
        return kept, True
    kept.parent.mkdir(parents=True, exist_ok=True)
    t = pathlib.Path(tempfile.mkdtemp(prefix="." + key, dir=kept.parent))
    a = subprocess.Popen(["git", "-C", str(repo), "archive", tree, folder, "gamo-studio", *m.get("beside", []), *[f":(exclude){folder}/{o}" for o in out], ":(exclude)gamo-studio/tests", ":(exclude)gamo-studio/doc"], stdout=subprocess.PIPE)
    subprocess.run(["tar", "-x", "-C", str(t)], stdin=a.stdout, check=True)
    if a.wait():
        raise SystemExit("lane: the tree could not be taken out of git")
    if (repo / "gamo-studio/node_modules").exists():
        (t / "gamo-studio/node_modules").symlink_to(repo / "gamo-studio/node_modules")      # Studio's own pinned tools: package-lock.json is in the tree
    began, game = time.monotonic(), t / folder
    old = sorted((p for p in kept.parent.iterdir() if (p / ".done").exists()), key=lambda p: p.stat().st_mtime)
    if old and (old[-1] / folder / ".godot/imported").exists():      # the engine's import begins from the last one: it compares every file itself. Of a file that is not there any more nothing is taken along, and of the engine's own lists nothing at all: they would make a missing picture seem to be there (#307, QA)
        (game / ".godot").mkdir()
        copy(old[-1] / folder / ".godot/imported", game / ".godot/imported")
        here = {hashlib.md5(("res://" + str(p.relative_to(game))).encode()).hexdigest() for p in game.rglob("*") if p.is_file()}
        for p in (game / ".godot/imported").iterdir():
            if not any(x in here for x in re.findall(r"[0-9a-f]{32}", p.name)):
                p.unlink()
    env = {**os.environ, "XDG_DATA_HOME": str(t / ".home"), "XDG_CONFIG_HOME": config(repo, h)}
    for note["import_tries"] in (1, 2):             # the editor itself sometimes dies of a signal on a fresh folder (popcorn-glory, 2026-12-31): once more, and the record says so
        code, _ = runs.one(["godot", "--headless", "--path", ".", "--import"], game, env, t / ".import.log")
        if code is None or code >= 0:
            break
    note["import_s"] = round(time.monotonic() - began, 1)
    said = (t / ".import.log").read_text(errors="replace")
    broke = re.search(r"^.*(SCRIPT ERROR|Parse Error).*$", said, re.M)
    if code or broke or code is None:
        shutil.rmtree(t)
        return None, "timeout" if code is None else "the import: " + (broke[0][:200] if broke else f"exit {code}")
    shutil.rmtree(t / ".home", ignore_errors=True)
    (t / ".done").write_text(key)
    subprocess.run(["chmod", "-R", "a-w", str(game)], check=True)
    try:
        t.rename(kept)
    except OSError:                                # somebody else was quicker with the same tree
        gone(t)
    for p in old[:-3]:
        gone(p)
    return kept, True


def copy(a, b):
    """A copy that may be written in, of something that may not."""
    subprocess.run(["cp", "-a", "--reflink=auto", str(a), str(b)], check=True)
    subprocess.run(["chmod", "-R", "u+w", str(b)], check=True)


def gone(p):
    subprocess.run(["chmod", "-R", "u+w", str(p)], stderr=subprocess.DEVNULL)
    shutil.rmtree(p, ignore_errors=True)


def config(repo, h):
    """Editor settings with which an import does not stop the machine's one adb server (lessons/testing.md, 2026-12-29)."""
    s = repo / "quadrillion-corn-3d/tests/godot_cfg.sh"
    r = subprocess.run([str(s), str(h / "config")], capture_output=True, text=True) if s.exists() else None
    return r.stdout.strip() if r and r.returncode == 0 else str(h / "config")


def apart(group, alone):
    """Of a checkpoint's run: what may go side by side, and what goes by itself after it (a browser that holds the pointer: as `alone` of a check, #291)."""
    by_itself = [g for g in group if g["id"].split(":", 1)[-1] in alone]
    return [g for g in group if g not in by_itself], by_itself


class Screens:
    """Who may draw now: `n` at once, or one that asked to be alone (a browser that holds the pointer answers half a minute late beside two others, and
    grows by gigabytes meanwhile: #291). Whoever waits to be alone is not overtaken."""

    def __init__(self, n):
        self.n, self.free, self.door = n, threading.Semaphore(n), threading.Lock()

    @contextlib.contextmanager
    def turn(self, alone=False):
        k = self.n if alone else 1
        with self.door:
            for _ in range(k):
                self.free.acquire()
        try:
            yield
        finally:
            for _ in range(k):
                self.free.release()


def drawn_alone():
    """(selftest) Six that draw, one of them alone: what was drawing when each began and ended."""
    screens, now, seen, lock = Screens(3), set(), {}, threading.Lock()

    def one(i):
        with screens.turn(i == 2):
            with lock:
                now.add(i)
            time.sleep(0.05)
            with lock:
                seen[i] = set(now)
                now.discard(i)

    with cf.ThreadPoolExecutor(6) as pool:
        list(pool.map(one, range(6)))
    return seen[2] == {2} and all(2 not in seen[i] for i in seen if i != 2) and any(len(seen[i]) > 1 for i in seen)


def run_checks(ids, specs, kept, m, work, runs, jobs, repo, key):
    """All of them side by side; of those that draw or need a browser no more than `screens` at once. {id: [status, seconds, how much was checked, why]}"""
    out, screen, builds = {}, Screens(m.get("screens", 2)), home() / "builds" / key

    def one(i):
        s = specs[i]
        d = work / re.sub(r"\W+", "_", i)
        for x in ("tmp", "out"):
            (d / x).mkdir(parents=True)
        game = kept / m["folder"]
        with screen.turn(s.get("alone", False)) if s.get("screen") else contextlib.nullcontext():
            if time.monotonic() > runs.end:
                return i, ["timeout", 0, None, "no time was left to begin it"]
            if s.get("screen") or s.get("writes"):      # it imports, or puts something beside the game: a copy of its own
                game = d / "tree" / m["folder"]
                game.parent.mkdir(parents=True)
                copy(kept / m["folder"], game)
                (d / "tree/gamo-studio").symlink_to(kept / "gamo-studio")
            build = s.get("build")                      # a folder under $SCRATCH that the check makes from the tree and nothing else: kept by the tree's id, once a check with it has passed
            if build and (builds / build).exists():
                copy(builds / build, d / "tmp" / build)
            env = {**os.environ, "XDG_DATA_HOME": str(d / "home"), "GAMO_STUDIO_HOME": str(d / "studio"), "XDG_CONFIG_HOME": config(repo, home()), "SCRATCH": str(d / "tmp"), "TMPDIR": str(d / "tmp"), "PLAY_OUT": str(d / "out"), **s.get("env", {})}
            code, took = runs.one(s["run"], game, env, d / "log.txt", s.get("limit_s"))
        text = (d / "log.txt").read_text(errors="replace") if (d / "log.txt").exists() else ""
        if code is None:
            r = ["timeout", round(took, 1), None, "not over in time" if took else "no time was left to begin it"]
        elif code in (126, 127):
            r = ["blocked", round(took, 1), None, "it could not be started: " + text.strip()[-200:]]
        else:
            status, n, why = judge(code, text, s)
            r = [status, round(took, 1), n, why]
        if build and r[0] == "failed" and (builds / build).exists():
            gone(builds / build)                    # it may be the build that is broken: the next run makes its own
            r[3] += " (with a build kept from before, which is thrown away: run it again)"
        if build and r[0] == "passed" and not (builds / build).exists():
            builds.mkdir(parents=True, exist_ok=True)
            try:
                (d / "tmp" / build).rename(builds / build)
                for p in sorted(builds.parent.iterdir(), key=lambda p: p.stat().st_mtime)[:-4]:
                    gone(p)
            except OSError:
                pass
        for x in ("tree", "home", "studio", "tmp"):
            gone(d / x)
        return i, r
    with cf.ThreadPoolExecutor(jobs) as pool:
        for i, r in pool.map(one, ids):
            out[i] = r
    return out


def take_turn(kind):
    """The machine has one queue, whoever asks and whatever home they have: lanes one at a time (LOCK_EX), the runs of a checkpoint beside each other but never beside a lane (LOCK_SH).
    Who waits holds the door, so that a lane gets in between two runs of a checkpoint. The turn is given back when the file is closed."""
    d = pathlib.Path(os.environ.get("GAMO_LANE_TURN") or pathlib.Path.home() / ".cache/gamo-lane")
    d.mkdir(parents=True, exist_ok=True)
    with open(d / "door", "w") as door:
        fcntl.flock(door, fcntl.LOCK_EX)
        turn = open(d / "turn", "w")
        fcntl.flock(turn, kind)
        return turn


def still(repo, m, game):
    """A mark of the folder a checkpoint runs in: its commit, what is not committed, and when any of its files was last written."""
    paths = [m["folder"], "gamo-studio/adapters/" + game]
    files = [repo / f for f in git(repo, "ls-files", "--", *paths).splitlines()]
    return git(repo, "rev-parse", "HEAD"), git(repo, "status", "--porcelain", "--", *paths), max((f.stat().st_mtime_ns for f in files if f.exists()), default=0)


def older_build(repo, m, game, commit):
    """Whether what is in docs/ was exported before the game's last change: a browser test of it says nothing of this commit then."""
    built = git(repo, "log", "-1", "--format=%H", commit, "--", f"docs/{game}/version.json").strip()
    f = m["folder"]
    since = git(repo, "diff", "--name-only", built, commit, "--", f, *[f":(exclude){f}/{x}" for x in ("tests", "tools", "evidence", "design", "*.md", *m.get("leave_out", []))]).split() if built else ["never exported"]
    return since and "docs/%s is older than the game (%s): deploy it, commit without pushing, and run this again" % (game, ", ".join(since[:3]))


def worst(results):
    s = [r[0] for r in results.values()]
    return next((w for w in ("failed", "blocked", "timeout") if w in s), "passed" if s else "blocked")


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def records(game, root=HERE):
    d = root / "records" / game
    rows = [json.loads(f.read_text()) for f in d.glob("*.json")] if d.exists() else []
    rows = [r for r in rows if r.get("format") == "gamo-lane"]      # (the folder also holds the records of previews, preview.py: they are no lane's)
    return sorted(rows, key=lambda r: r["ended"])


def standing(rows, every=EVERY, latest=LATEST):
    """What has been verified in the fast lane only, since the last green checkpoint."""
    points = [r for r in rows if r["kind"] == "checkpoint" and not r.get("partial")]
    last_green = max((r for r in points if r["result"] == "passed"), key=lambda r: r["ended"], default={"ended": "", "began": ""})
    red = next((r["name"] for r in reversed(points) if r["ended"] > last_green["ended"]), None)
    green = last_green["began"]                     # what was verified while it ran is not in it
    last = {}                                       # step -> role -> the last run of it: each role's word counts, and the developer's does not undo the reviewer's
    for r in rows:
        if r["kind"] == "step" and r["ended"] > green:
            last.setdefault(r["step"], {})[r["role"]] = r
    passed = sorted(s for s, by in last.items() if all(r["result"] == "passed" for r in by.values()))
    owed = {}
    for s in sorted(last):
        done = {i for r in last[s].values() for i, c in r["checks"].items() if c["status"] == "passed"}
        for i in sorted({i for r in last[s].values() for i in r["deferred"]} - done):
            owed.setdefault(i, []).append(s)
    n = len(passed)
    return {"since": green or None, "steps": passed, "not_passed": sorted(set(last) - set(passed)), "no_reviewer": [s for s in passed if "qa" not in last[s]],
            "reviewed_before": [s for s in passed if "qa" in last[s] and last[s]["qa"].get("tree") != last[s].get("developer", last[s]["qa"]).get("tree") and last[s]["qa"]["ended"] < last[s]["developer"]["ended"]], "count": n, "owed": owed, "red": red, "due": n >= every, "stop": n >= latest or bool(red)}


def cmd_check(a, repo, root=HERE):
    asked, wall, h, note = time.monotonic(), now(), home(), {}
    m = manifest(repo, a.game, a.rev)
    folder, glob = m["folder"], m["tests"]["glob"]
    st = standing(records(a.game, root), m.get("batch", {}).get("every", EVERY), m.get("batch", {}).get("latest", LATEST))
    if st["stop"] and a.step not in st["steps"] + st["not_passed"] and not a.exception:
        print("BATCH FIRST: %s. A blocker that cannot wait: --exception \"why\"" % ("the checkpoint %s did not pass" % st["red"] if st["red"] else "%d steps wait for a checkpoint" % st["count"]))
        return 4
    if not a.dry:                                   # two lanes at once would only make each other late: one after the other, and the wait is told apart
        turn = take_turn(fcntl.LOCK_EX)
        for p in [*h.glob("run-*"), *(h / "trees").glob("*/.*")]:      # what a lane that was killed has left: nobody else is at work here now
            gone(p)
    began = time.monotonic()
    budget = float(a.budget or m.get("budget_s", BUDGET))
    runs = Runs(began + budget - RESERVE)
    load, idle, free = os.getloadavg()[0], idle_cores(), int(re.search(r"MemAvailable:\s+(\d+)", pathlib.Path("/proc/meminfo").read_text())[1]) / 1048576
    tree = tree_of(repo, a.rev)
    base = git(repo, "rev-parse", a.base or ((a.rev or "HEAD") + ("^" if a.rev else ""))).strip()
    spans = [(c + "^", c) for c in a.of] or [(base, tree)]
    changed = changes(repo, spans, folder, a.game)
    astray = [c for c in a.of if subprocess.run(["git", "-C", str(repo), "merge-base", "--is-ancestor", c, a.rev or "HEAD"]).returncode]
    names = [f[len(folder) + 1:] for f in git(repo, "ls-tree", "-r", "--name-only", tree, "--", f"{folder}/{glob.split('*')[0].rpartition('/')[0]}/").splitlines()]
    files = {pathlib.PurePath(f).stem: f for f in names if fnmatch.fnmatch(f, glob)}
    every = [f.removeprefix(folder + "/") for f in git(repo, "ls-tree", "-r", "--name-only", tree, "--", folder + "/", f"gamo-studio/adapters/{a.game}/").splitlines()]
    wrong, _ = lint(m, every)
    lost = [i for f in changed if f not in every for i in ([pathlib.PurePath(f).stem] if fnmatch.fnmatch(f, glob) else [c.replace("{stem}", pathlib.PurePath(f).stem) for r in m.get("impact", []) for c in r["checks"] if "{stem}" in c and any(fnmatch.fnmatch(f, p) for p in r["paths"])])
            if i not in m.get("helpers", []) and i not in files]
    tests = {i: git(repo, "show", f"{tree}:{folder}/{f}") for i, f in files.items()}
    times = json.loads((h / "times.json").read_text()).get(a.game, {}) if (h / "times.json").exists() else {}
    jobs = max(2, min(int(m.get("jobs", 8)), int(idle * 0.7), int(free / 1.5)))
    pick, why, later, unknown, unseen = select(m, changed, tests, times, declared(repo, {t for s in spans for t in s} | {tree}, folder), a.also, budget, jobs)
    print("lane %s step %s: %d files changed, %d checks of %d chosen, %d at once (%.0f idle cores, load %.1f, %.0f GB free)" % (a.game, a.step, len(changed), len(pick), len(tests) + len(m["checks"]), jobs, idle, load, free))
    for i in pick:
        print("  %-22s %s" % (i, why[i]))
    if late := [i for i, r in later.items() if "NO TIME" in r]:
        print("  near to the change, and no time for them: " + ", ".join(late))
    if unseen:
        print("  NOTHING THAT RUNS HERE LOOKS AT: " + ", ".join(unseen))
    if (long := needs(m, pick, times, jobs)) > budget - RESERVE:
        print("  WHAT MUST RUN NEEDS ABOUT %d s, and there are %d: a step that touches this much says --budget, and its report says why" % (long, budget - RESERVE))
    if a.dry:
        return 0
    results = {i: ["blocked", 0, None, "no such check"] for i in unknown if i not in lost}      # what would not say anything is not begun
    for i in set(lost) - set(a.gone):
        results[i] = ["blocked", 0, None, "this check was taken away or has another name now: --gone %s says that this was meant" % i]
    for w in wrong:
        results["manifest"] = ["blocked", 0, None, "lane.json has something that nobody reads: " + w]
    for c in astray:
        results["revision"] = ["blocked", 0, None, "what is tested does not have the commit %s in it" % c[:12]]
    if not changed:
        results["nothing"] = ["blocked", 0, None, "nothing of this game changed between the two revisions: the wrong --base or --rev"]
    if free < 3:
        results["memory"] = ["blocked", 0, None, "%.1f GB free: the machine has no room for it" % free]
    kept, ok = (None, "") if results else snapshot(repo, tree, m, h, runs, note)
    ready = time.monotonic()
    if kept is None and not results:
        results["import"] = ["timeout" if ok == "timeout" else "failed", note.get("import_s", 0), None, ok]
    elif not results:
        work = pathlib.Path(tempfile.mkdtemp(prefix="run-", dir=h))
        results = run_checks(sorted(pick, key=lambda i: (i not in m.get("always", []), -times.get(i, 20))), {i: spec_of(m, i, files) for i in pick}, kept, m, work, runs, jobs, repo, note["key"])
        keep = h / "last" / f"{a.game}-{a.role}"
        gone(keep)
        keep.parent.mkdir(parents=True, exist_ok=True)
        work.rename(keep)
        remember(h, a.game, took_now(results, times))
    total = time.monotonic() - began
    result = worst(results)
    if result == "passed" and total > budget:
        result = "timeout"
    for i, r in results.items():
        print("%-8s %-22s %6.1f s  %s" % (r[0], i, r[1], ", ".join(filter(None, ["%d checks" % r[2] if r[2] else "", r[3]]))))
    drawn = {i for i in set(pick) - set(unknown) if spec_of(m, i, files).get("screen")}
    row = {"format": "gamo-lane", "kind": "step", "game": a.game, "step": a.step, "issue": a.issue, "role": a.role, "result": result, "budget_s": budget, "began": wall, "ended": now(),
           "seconds": {"wall": round(total, 1), "waited_for_another_lane": round(began - asked, 1), "import": note.get("import_s", 0), "until_the_checks_began": round(ready - began, 1), "checks_wall": round(began + total - ready, 1),
                       "checks_added_up": round(sum(r[1] for r in results.values()), 1), "of_them_drawn_or_in_a_browser": round(sum(r[1] for i, r in results.items() if i in drawn), 1), "longest_check": max((r[1] for r in results.values()), default=0)},
           "import_kept_from_before": note.get("hit", False), "import_tries": note.get("import_tries", 0), "commit": git(repo, "rev-parse", a.rev).strip() if a.rev else None, "base": None if a.of else base, "of": [git(repo, "rev-parse", c).strip() for c in a.of], "tree": note.get("tree"), "studio_tree": note.get("studio"), "engine": note.get("engine"),
           "host": {"idle_cores": round(idle, 1), "load": round(load, 1), "at_once": jobs}, "exception": a.exception, "changed": sorted(changed), **({"not_looked_at": unseen} if unseen else {}), **({"checks_taken_away": sorted(lost)} if lost else {}),
           "checks": {i: {"status": r[0], "seconds": r[1], "checked": r[2], "chosen_because": why.get(i, ""), **({"why" if r[0] != "passed" else "note": r[3]} if r[3] else {})} for i, r in results.items()},
           "deferred": later}
    if not a.no_record:
        d = root / "records" / a.game
        d.mkdir(parents=True, exist_ok=True)
        f = d / ("step%s%s.json" % (a.step, "" if a.role == "developer" else "-" + a.role))
        if f.exists():                              # a run that did not pass is not made to have never been
            old = json.loads(f.read_text())
            row["earlier"] = old.pop("earlier", []) + [{"result": old["result"], "ended": old["ended"], "wall": old["seconds"]["wall"], "tree": old["tree"], "not_passed": {i: c.get("why", "") for i, c in old["checks"].items() if c["status"] != "passed"}}]
        f.write_text(json.dumps(row, indent=1, ensure_ascii=False) + "\n")
    print("LANE %s %.0f s of %.0f (import %s s%s%s); %d checks put off to the batch checkpoint; logs: %s" % (result.upper(), total, budget, note.get("import_s", 0), ", kept from before" if note.get("hit") else "", ", waited %.0f s for another lane" % (began - asked) if began - asked > 1 else "", len(later), h / "last" / f"{a.game}-{a.role}"))
    return EXIT[result]


def idle_cores():
    """How many cores do nothing just now. (The load average is a minute old: right after another lane it tells of that one.)"""
    def read():
        v = [int(x) for x in pathlib.Path("/proc/stat").read_text().splitlines()[0].split()[1:]]
        return v[3] + v[4], sum(v[:8])
    a = read()
    time.sleep(0.4)
    b = read()
    return os.cpu_count() * (b[0] - a[0]) / max(1, b[1] - a[1])


def took_now(results, before):
    """What is known of the time each check takes after this run. One that began late and was cut off says nothing new; one that was given longer than it was known
    to need takes longer than that."""
    out = {i: r[1] for i, r in results.items() if r[0] == "passed"}
    return out | {i: round(1.5 * r[1] + 5, 1) for i, r in results.items() if r[0] == "timeout" and r[1] > before.get(i, 20)}


def remember(h, game, took):
    f = h / "times.json"
    all_ = json.loads(f.read_text()) if f.exists() else {}
    all_.setdefault(game, {}).update(took)
    t = f.with_suffix(".%d" % os.getpid())
    t.write_text(json.dumps(all_))
    t.rename(f)


def cmd_status(a, repo, root=HERE):
    games = [a.game] if a.game else sorted(p.name for p in (root / "records").iterdir()) if (root / "records").exists() else []
    for g in games:
        b = manifest(repo, g).get("batch", {})
        s = standing(records(g, root), b.get("every", EVERY), b.get("latest", LATEST))
        print("%s: %d steps verified in the fast lane only%s: %s" % (g, s["count"], " since " + s["since"] if s["since"] else "", ", ".join(map(str, s["steps"])) or "none"))
        if s["not_passed"]:
            print("  did not pass, and are not counted: " + ", ".join(map(str, s["not_passed"])))
        if s["no_reviewer"]:
            print("  verified by their developer alone: " + ", ".join(map(str, s["no_reviewer"])))
        if s["reviewed_before"]:
            print("  verified by their developer once more on another build after the review: " + ", ".join(map(str, s["reviewed_before"])))
        print("  " + ("STOP: %s" % ("the checkpoint %s did not pass" % s["red"] if s["red"] else "a checkpoint has to pass before the next step") if s["stop"] else "a checkpoint is DUE" if s["due"] else "a checkpoint is due after %d more" % (b.get("every", EVERY) - s["count"])) + (". Planned: " + b["planned"] if b.get("planned") else ""))
        if s["owed"]:
            print("  put off, and owed by the next checkpoint (%d): " % len(s["owed"]) + ", ".join("%s (%d steps)" % (i, len(x)) for i, x in sorted(s["owed"].items(), key=lambda p: (-len(p[1]), p[0]))))
    return 0


def cmd_batch(a, repo, root=HERE):
    m = manifest(repo, a.game)
    parts = [p for p in m.get("batch", {}).get("runs", []) if not a.only or p["id"] in a.only]
    if not parts:
        print("BLOCKED: gamo-studio/adapters/%s/qa/lane.json says nothing of the long checks (batch.runs)" % a.game)
        return 5
    commit = git(repo, "rev-parse", a.rev).strip()
    if git(repo, "status", "--porcelain", "--", m["folder"], "gamo-studio/adapters/" + a.game).strip() or git(repo, "rev-parse", "HEAD").strip() != commit:
        print("BLOCKED: a checkpoint is of one clean commit, the one that is checked out")
        return 5
    began, wall, results, rows = time.monotonic(), now(), {}, records(a.game, root)
    last = {i: (r["name"], c) for r in rows if a.resume and r["kind"] == "checkpoint" and r["commit"] == commit for i, c in r["checks"].items()}      # the last word of each on this very commit
    before = {i: x for i, x in last.items() if x[1]["status"] == "passed"}
    stamp = still(repo, m, a.game)
    work = home() / "batch" / a.game / commit[:12]      # what is built there is this commit's
    work.mkdir(parents=True, exist_ok=True)

    def one(p):
        i = p["id"]
        if i in before:
            name, c = before[i]
            r = ["passed", c["seconds"], c["checked"], "in the run %s, on the same commit" % name]
        elif p.get("of_docs") and older_build(repo, m, a.game, commit):
            r = ["blocked", 0, None, older_build(repo, m, a.game, commit)]
        else:
            turn = take_turn(fcntl.LOCK_SH)
            log = work / (re.sub(r"\W+", "_", i) + ".log")
            code, took = Runs(time.monotonic() + p.get("limit_s", 3600)).one(p["run"], repo / m["folder"], {**os.environ, "SCRATCH": str(work / "tmp"), "XDG_DATA_HOME": str(work / "home"), "XDG_CONFIG_HOME": config(repo, home()), **p.get("env", {})}, log)
            turn.close()
            text = log.read_text(errors="replace")
            if code is None:
                r = ["timeout", round(took, 1), None, "not over in time"]
            elif code in (126, 127):
                r = ["blocked", round(took, 1), None, text[-200:]]
            else:
                status, n, why = judge(code, text, {"strict": p.get("strict", True), "pass": p["pass"], "count": p.get("count")})
                r = [status, round(took, 1), n, why]
        if still(repo, m, a.game) != stamp:
            r = ["blocked", r[1], r[2], "the folder is not the commit any more: something was changed while this ran"]
        results[i] = r
        print("%-8s %-18s %7.0f s  %s" % (r[0], i, r[1], r[3]), flush=True)

    for p in parts:
        group = [{**p, "id": f"{p['id']}:{x}", "run": [w.replace("{name}", x) for w in p["run"]], "covers": [f"{p['id']}:{x}"]} for x in p.get("each", [])] or [p]
        one(group[0])                               # the first alone: it makes the build that the others take
        together, by_itself = apart(group[1:], p.get("alone", []))
        with cf.ThreadPoolExecutor(p.get("at_once", 1)) as pool:
            list(pool.map(one, together))
        for g in by_itself:
            one(g)
        p["passed"] = all(results[g["id"]][0] == "passed" for g in group)
    owed = standing(rows)["owed"]
    covers = [c for p in parts if p["passed"] for c in ([x for x in p["covers"] if not x.startswith(p["id"] + ":")] + [f"{p['id']}:{x}" for x in p["each"]] + [others(p["id"])] if p.get("each") else p["covers"])]      # of a run with a list: of its own kind, what is in the list and nothing else
    left = sorted(i for i in owed if not any(fnmatch.fnmatch(i, c) for c in covers))
    result = worst(results)
    if result == "passed" and left and not a.only:
        result = "blocked"
    row = {"format": "gamo-lane", "kind": "checkpoint", "game": a.game, "name": a.name, "result": result, "commit": commit, "began": wall, "ended": now(), "wall_s": round(time.monotonic() - began, 1), "partial": bool(a.only),
           "steps": standing(rows)["steps"], "checks": {i: {"status": r[0], "seconds": r[1], "checked": r[2], **({"why": r[3]} if r[3] else {})} for i, r in results.items()}, "still_owed": left}
    d = root / "records" / a.game
    d.mkdir(parents=True, exist_ok=True)
    (d / ("checkpoint-%s%s.json" % (a.name, "-" + wall.replace(":", "") if (d / ("checkpoint-%s.json" % a.name)).exists() else ""))).write_text(json.dumps(row, indent=1, ensure_ascii=False) + "\n")
    if a.only:
        print("A PART of %s: not the checkpoint. Together with the others: --resume" % a.name)
    print("CHECKPOINT %s %s in %.0f minutes%s" % (a.name, "NOT RUN AS A WHOLE" if a.only else result.upper(), row["wall_s"] / 60, "; still owed: " + ", ".join(left) if left else ""))
    return EXIT[result]


def own_test():
    """Synthetic: a game of three scripts, no engine. What must never happen is that something which did not pass is called passed."""
    t = pathlib.Path(tempfile.mkdtemp(prefix="lane-check-"))
    try:
        return own_test_in(t)
    finally:
        gone(t)


def own_test_in(t):
    repo, root = t / "repo", t / "lane"
    fake = t / "bin"
    fake.mkdir()
    (fake / "godot").write_text("#!/bin/sh\ncase \"$*\" in *--version*) echo 4.fake;; *--import*) mkdir -p .godot/imported; for f in *.png; do [ -e $f ] && echo i > .godot/imported/$f-$(printf res://$f | md5sum | cut -c1-32).ctex; done;; esac\nexit 0\n")
    (fake / "godot").chmod(0o755)
    os.environ["PATH"] = f"{fake}:{os.environ['PATH']}"
    os.environ["GAMO_LANE_HOME"] = os.environ["GAMO_LANE_TURN"] = str(t / "home")
    sh = lambda s: ["sh", "-c", s]
    lane = repo / "gamo-studio/adapters/toy/qa/lane.json"
    lane.parent.mkdir(parents=True)
    root.mkdir()
    lane.write_text(json.dumps({"warnings_fail": True, "tests": {"glob": "tests/test_*.gd", "run": ["sh", "{file}"], "count": r"\((\d+) checks\)"}, "always": [], "impact": [{"paths": ["src/save.gd"], "checks": ["slow:save", "writes"]}, {"paths": ["views/*"], "checks": ["view:{stem}"]}], "helpers": ["view:lib"], "always_docs": ["test_swim"], "long": ["test_long"],
        "checks": {"slow:*": {"run": sh("echo PASS '(3 checks)'"), "pass": "^PASS", "count": r"\((\d+) checks\)"},
                   "writes": {"run": sh("test -e tmp.txt || { echo x > tmp.txt && [ -e $SCRATCH/built ] && echo KEPT; mkdir -p $SCRATCH/built; printf 'ok a\\nok b\\nPASS\\n'; }"), "pass": "^PASS", "count": "^ok ", "writes": True, "build": "built"}},
        "batch": {"every": 3, "latest": 5, "always_later": ["web:all"], "runs": [{"id": "all", "each": ["a", "b"], "run": ["echo", "{name}", "ALL OK"], "pass": "ALL OK", "covers": ["test_*"]}, {"id": "browser", "run": sh("test -z \"$BREAK\" && echo $SAY && echo WEB OK"), "pass": "WEB OK", "covers": ["web:*"]},
                                                                           {"id": "view", "each": ["one"], "run": ["echo", "{name}", "VIEW OK"], "pass": "VIEW OK", "covers": ["view:*"]}, {"id": "public", "run": ["echo", "OK"], "pass": "OK", "covers": ["public:*"], "of_docs": True}]}}))
    g = repo / "toy"
    put = lambda f, s: ((g / f).parent.mkdir(parents=True, exist_ok=True), (g / f).write_text(s))
    put("src/rules.gd", "func fly():\n\treturn 1\nfunc swim():\n\treturn 1\n")
    put("src/save.gd", "func keep():\n\treturn 1\n")
    good = "echo 'PASS x (2 checks)'\n"
    put("src/pool.gd", "func dive():\n\tvar deep = \"seabed\"\n\treturn 1\n")
    put("tests/test_floor.gd", "# \"seabed\"\n" + good)
    for n, text in {"fly": "# fly\n" + good, "swim": "# swim\n" + good, "long": "# fly\n" + good}.items():
        put(f"tests/test_{n}.gd", text)
    subprocess.run("git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm 1", shell=True, cwd=repo, check=True)
    arg = lambda **k: argparse.Namespace(**{**dict(game="toy", step=1, issue=0, rev=None, base=None, of=[], also=[], gone=[], role="developer", dry=False, budget=None, exception=None, no_record=False), **k})
    row = lambda s=1, r="": json.loads((root / f"records/toy/step{s}{r}.json").read_text())
    fine = lambda what, c: (print("ok" if c else "FAIL", what), bad.append(what) if not c else None)
    bad = []
    fine("nothing changed is not a pass", cmd_check(arg(), repo, root) == 5)
    put("NOTES.md", "words")
    fine("only words changed: the game is still looked at once, and nothing long is owed", cmd_check(arg(), repo, root) == 0 and set(row()["checks"]) == {"test_swim"} and "web:all" not in row()["deferred"])
    (g / "NOTES.md").unlink()
    put("src/rules.gd", "func fly():\n\treturn 2\nfunc swim():\n\treturn 1\n")
    fine("a passing change", cmd_check(arg(), repo, root) == 0 and set(row()["checks"]) == {"test_fly"} and row()["checks"]["test_fly"]["checked"] == 2)
    fine("only what speaks of the change is chosen; the rest and the long one are written down as put off", set(row()["deferred"]) == {"test_swim", "test_long", "test_floor", "web:all", others("all"), others("view")})
    fine("the earlier run that did not pass is still told of", row()["earlier"][0]["result"] == "blocked")
    tree = row()["tree"]
    fine("the same tree is imported once", cmd_check(arg(), repo, root) == 0 and row()["import_kept_from_before"])
    pool = (g / "src/pool.gd").read_text()
    put("src/pool.gd", pool.replace("return 1", "return 2"))
    fine("a test that names what the changed function is about is chosen, though it does not name the function", cmd_check(arg(), repo, root) == 0 and "test_floor" in row()["checks"])
    put("src/pool.gd", pool)
    put("odd.cfg", "x")
    fine("a changed file that nothing looks at is told of", cmd_check(arg(), repo, root) == 0 and row()["not_looked_at"] == ["odd.cfg"])
    (g / "odd.cfg").unlink()
    seen = lambda: sorted({p.name[:5] for p in max((t / "home/trees/toy").iterdir(), key=lambda p: p.stat().st_mtime).glob("toy/.godot/imported/*")})
    put("a.png", "1")
    put("b.png", "1")
    cmd_check(arg(), repo, root)
    both = seen()
    (g / "a.png").unlink()
    cmd_check(arg(), repo, root)
    fine("of a picture that is gone, nothing imported is left", both == ["a.png", "b.png"] and seen() == ["b.png"])
    (g / "b.png").unlink()
    put("src/rules.gd", "func fly():\n\treturn 3\nfunc swim():\n\treturn 1\n")
    fine("another tree is imported anew", cmd_check(arg(), repo, root) == 0 and not row()["import_kept_from_before"] and row()["tree"] != tree)
    for what, text, code in [("exit 1", "echo 'PASS x (2 checks)'; exit 1\n", 1), ("a warning, where the game lets none pass", "echo 'WARNING: x'; " + good, 1), ("a script error with exit 0 and a PASS", "echo 'SCRIPT ERROR: x'; " + good, 1), ("an error line of the engine", "echo 'ERROR: x'; " + good, 1), ("no word of passing", "echo hello\n", 1), ("nothing checked", "echo 'PASS x (0 checks)'\n", 1),
                             ("a FAIL line and exit 0", "echo 'FAIL y'; " + good, 1), ("a script that broke off and never ends", "echo 'SCRIPT ERROR: x'; sleep 60; " + good, 1), ("one that does not end", "sleep 60 & sleep 60; " + good, 3)]:
        put("tests/test_fly.gd", "# fly\n" + text)
        fine(f"{what}: not passed", cmd_check(arg(budget=8 if code == 3 else None), repo, root) == code and row()["result"] == ("timeout" if code == 3 else "failed"))
    left = subprocess.run(["pgrep", "-f", str(t)], capture_output=True, text=True).stdout.split()
    fine("what it started has ended with it", not [p for p in left if p != str(os.getpid())])
    put("tests/test_fly.gd", "# fly\n" + good)
    put("src/save.gd", "func keep():\n\treturn 2\n")
    fine("a save that is touched has its own check, and one that writes does so in a copy of its own", cmd_check(arg(), repo, root) == 0 and row()["checks"]["slow:save"]["status"] == "passed" and row()["checks"]["writes"]["checked"] == 2)
    said = lambda: (t / "home/last/toy-developer/writes/log.txt").read_text()
    first = said()
    fine("what it built is there the next time, for the same tree", cmd_check(arg(), repo, root) == 0 and "KEPT" not in first and "KEPT" in said())
    put("src/save.gd", "func keep():\n\treturn 3\n")
    fine("and not for another", cmd_check(arg(), repo, root) == 0 and "KEPT" not in said())
    put("tests/test_swim.gd", "# swim\necho x > src/rules.gd && " + good)
    fine("one that writes in the shared tree without saying so has failed", cmd_check(arg(), repo, root) == 1)
    put("tests/test_swim.gd", "# swim\n" + good)
    swim = (g / "tests/test_swim.gd").read_text()
    (g / "tests/test_swim.gd").unlink()
    fine("a test that was taken away is asked about", cmd_check(arg(), repo, root) == 5 and "taken away" in row()["checks"]["test_swim"]["why"] and cmd_check(arg(gone=["test_swim"]), repo, root) == 0 and row()["checks_taken_away"] == ["test_swim"])
    put("tests/test_swim.gd", swim)
    whole = lane.read_text()
    lane.write_text(whole.replace('"impact"', '"impacts"'))
    fine("a key of the manifest that nobody reads is not passed over", cmd_check(arg(), repo, root) == 5 and "impacts" in row()["checks"]["manifest"]["why"])
    lane.write_text(whole)
    fine("a check that does not exist is blocked", cmd_check(arg(also=["test_nowhere"]), repo, root) == 5)
    for n in ("two", "lib"):
        put(f"views/{n}.gd", "# a view\n")
    fine("a changed check that no run of the checkpoint has is owed, a helper is not", cmd_check(arg(), repo, root) == 0 and "no run of the checkpoint" in row()["deferred"].get("view:two", "") and "view:lib" not in row()["deferred"])
    shutil.rmtree(g / "views")
    cmd_check(arg(also=["test_nowhere"]), repo, root)
    fine("the reviewer's run does not write over the developer's", cmd_check(arg(role="qa"), repo, root) == 0 and row(1, "-qa")["role"] == "qa" and row()["result"] == "blocked")
    put("src/save.gd", "broken")
    put("tests/test_fly.gd", "# keep\nexit 1\n")
    cmd_check(arg(role="qa", also=["test_fly"]), repo, root)
    put("tests/test_fly.gd", "# fly\n" + good)
    fine("the developer's pass does not undo the reviewer's failure", cmd_check(arg(), repo, root) == 0 and standing(records("toy", root))["steps"] == [])
    fine("both passed: verified", cmd_check(arg(role="qa"), repo, root) == 0 and standing(records("toy", root))["steps"] == [1])
    index = subprocess.run("git diff --cached --name-only", shell=True, cwd=repo, capture_output=True, text=True).stdout
    fine("the index of the repository was not touched", index == "")
    for s in (2, 3):
        cmd_check(arg(step=s), repo, root)
    st = standing(records("toy", root), 3, 5)
    fine("at the third step a checkpoint is due, and may still wait", st["count"] == 3 and st["due"] and not st["stop"])
    fine("what is owed is seen, with its steps", st["owed"]["web:all"] == [1, 2, 3] and st["no_reviewer"] == [2, 3])
    for s in (4, 5):
        cmd_check(arg(step=s), repo, root)
    fine("after the fifth the sixth is refused", cmd_check(arg(step=6), repo, root) == 4 and not (root / "records/toy/step6.json").exists())
    fine("a step that is among them may be run again", cmd_check(arg(step=5), repo, root) == 0)
    b = lambda **k: argparse.Namespace(**{**dict(game="toy", name="c1", rev="HEAD", only=None, resume=False), **k})
    fine("a checkpoint wants a clean commit", cmd_batch(b(), repo, root) == 5)
    (repo / "docs/toy").mkdir(parents=True)
    (repo / "docs/toy/version.json").write_text("{}")
    subprocess.run("git add -A && git -c user.name=t -c user.email=t@t commit -qm 2", shell=True, cwd=repo, check=True)
    time.sleep(1.1)
    os.environ["BREAK"] = "1"
    subprocess.run("git checkout -q -b aside HEAD~1 && git -c user.name=t -c user.email=t@t commit -q --allow-empty -m side && git checkout -q -", shell=True, cwd=repo, check=True)
    fine("a revision that has not the step's commit in it is not a pass of the step", cmd_check(arg(step=5, of=["aside"], rev="HEAD"), repo, root) == 5 and "commit" in row(5)["checks"]["revision"]["why"])
    cmd_check(arg(step=5, rev="HEAD"), repo, root)
    fine("one that fails is red, and the next step still waits", cmd_batch(b(), repo, root) == 1 and cmd_check(arg(step=6), repo, root) == 4)
    del os.environ["BREAK"]
    os.environ["SAY"] = "SCRIPT ERROR: x"
    fine("a script error in one that says it passed is red", cmd_batch(b(name="c0", only=["browser"]), repo, root) == 1)
    del os.environ["SAY"]
    fine("what passed once and failed after it, on the same commit, is run again", cmd_batch(b(name="p1", only=["browser"]), repo, root) == 0 and os.environ.update(BREAK="1") is None and cmd_batch(b(name="p2", only=["browser"]), repo, root) == 1 and cmd_batch(b(name="p3", only=["browser"], resume=True), repo, root) == 1)
    del os.environ["BREAK"]
    hand = threading.Timer(0.5, lambda: put("src/rules.gd", (g / "src/rules.gd").read_text()))
    slow = lane.read_text()
    subprocess.run(["git", "update-index", "--assume-unchanged", str(lane)], cwd=repo, check=True)
    lane.write_text(slow.replace("&& echo $SAY", "&& sleep 1.5 && echo $SAY"))
    hand.start()
    fine("a checkpoint in whose folder somebody writes meanwhile is of no commit", cmd_batch(b(name="c9", only=["browser"]), repo, root) == 5)
    lane.write_text(slow)
    subprocess.run(["git", "update-index", "--no-assume-unchanged", str(lane)], cwd=repo, check=True)
    fine("a part of it is not the checkpoint", cmd_batch(b(name="c2", only=["browser"]), repo, root) == 0 and cmd_check(arg(step=6), repo, root) == 4)
    time.sleep(1.1)
    fine("all of it is, what passed on the same commit is not run again, and the count begins anew", cmd_batch(b(name="c3", resume=True), repo, root) == 0 and standing(records("toy", root), 3, 5)["count"] == 0
         and "c2" in json.loads((root / "records/toy/checkpoint-c3.json").read_text())["checks"]["browser"]["why"])
    time.sleep(1.1)
    put("src/rules.gd", "func fly():\n\treturn 4\nfunc swim():\n\treturn 1\n")
    fine("and the next step goes on", cmd_check(arg(step=6), repo, root) == 0)
    subprocess.run("git add -A && git -c user.name=t -c user.email=t@t commit -qm 3", shell=True, cwd=repo, check=True)
    fine("a browser test of an older export is blocked, and is not a pass of this commit", cmd_batch(b(name="c4", only=["public"]), repo, root) == 5)
    one, two = take_turn(fcntl.LOCK_SH), take_turn(fcntl.LOCK_SH)
    def free():
        with open(t / "home/turn", "w") as f:
            try:
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return True
            except BlockingIOError:
                return False
    held = free()
    one.close(), two.close()
    fine("two runs of a checkpoint go together, a lane waits for them, and has its turn after them", not held and free())
    r = lambda s, role, end, tree: {"kind": "step", "role": role, "checks": {}, "step": s, "result": "passed", "ended": end, "tree": tree, "deferred": {"web:all": "x"}}
    st = standing([r(3, "developer", "T1", "a"), r(4, "developer", "T3", "b"), {"kind": "checkpoint", "name": "k", "result": "passed", "began": "T2", "ended": "T4", "checks": {}}])
    fine("a step that was verified while a checkpoint ran is not taken for one that was in it", st["steps"] == [4] and st["owed"] == {"web:all": [4]})
    st = standing([r(3, "qa", "T1", "a"), r(3, "developer", "T2", "b"), r(4, "developer", "T1", "a"), r(4, "qa", "T2", "a")])
    fine("a review of an earlier build is told apart from one of the last", st["reviewed_before"] == [3])
    fine("a slow check that must run does not push out what is near to the change", beside_a_slow_one())
    fine("a check that asked to draw alone has nobody drawing beside it, and the others still draw together", drawn_alone())
    fine("and at a checkpoint those that are named alone are kept out of the pool", apart([{"id": "web:a"}, {"id": "web:mouse"}, {"id": "web:b"}], ["mouse"]) == ([{"id": "web:a"}, {"id": "web:b"}], [{"id": "web:mouse"}]))
    toy_m = {"checks": {"web:*": {"screen": True, "s": 40}, "a": {"s": 10}}, "screens": 2}
    fine("how long a step's checks need is known beforehand: by all, by those that draw, by the slowest", [needs(toy_m, i, t, 4) for i, t in ((["a"] * 8, {}), (["web:x", "web:y", "web:z", "a"], {}), (["a", "web:x"], {"a": 90}))] == [20, 60, 90])
    fine("a check that began late and was cut off is not taken for a slow one", took_now({"a": ["passed", 3.0], "b": ["timeout", 2.0], "c": ["timeout", 40.0], "d": ["failed", 9.0]}, {"b": 14.0, "c": 30.0}) == {"a": 3.0, "c": 65.0})
    fine("one that is stopped takes with it what it began", stopped(repo, root, t, g, put))
    counted = [{"kind": "step", "role": "developer", "checks": {}, "step": n, "result": "passed", "ended": f"2026-01-01T00:{n:02d}:00Z", "deferred": {}} for n in range(1, 21)]
    fine("by the common rule: 17 no, 18 due, 20 stop", [(s["due"], s["stop"]) for s in (standing(counted[:n]) for n in (17, 18, 19, 20))] == [(False, False), (True, False), (True, False), (True, True)])
    print("lane --check", "OK" if not bad else "FAILED %d" % len(bad))
    return 1 if bad else 0


def beside_a_slow_one():
    """A must-run check that takes nearly all of the time does not push out the tests that run beside it (#307, QA: a shot that cost no corn passed)."""
    m = {"checks": {"slow": {"s": 90}}, "always": ["slow"], "jobs": 6}
    texts = {"test_gun": '"shot"', "test_a": "", "test_b": "", "test_c": ""}
    change = {"src/rules.gd": ' func _shoot():\n-\tcorn -= 1\n+\tcorn -= 0\n \t_tell("shot")\n'}
    pick = lambda s: select(m, change, texts, {"test_gun": s}, {"corn", "_shoot", "_tell"})
    return "test_gun" in pick(20)[0] and "NO TIME" in pick(110)[2].get("test_gun", "")


def stopped(repo, root, t, g, put):
    """A lane in a process of its own, stopped in the middle: is anything of it left?"""
    put("tests/test_fly.gd", "# fly\nsleep 61 & timeout 90 sleep 61\n")
    put("src/rules.gd", "func fly():\n\treturn 9\nfunc swim():\n\treturn 1\n")
    p = subprocess.Popen([sys.executable, "-I", "-c", "import importlib.util, sys, signal, pathlib, argparse\ns = importlib.util.spec_from_file_location('lane', sys.argv[1]); L = importlib.util.module_from_spec(s); s.loader.exec_module(L)\nsignal.signal(signal.SIGTERM, L.Runs.stop)\n"
                          "L.cmd_check(argparse.Namespace(game='toy', step=7, issue=0, rev=None, base=None, of=[], also=[], gone=[], role='developer', dry=False, budget=None, exception='x', no_record=True), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]))", __file__, str(repo), str(root)], stdout=subprocess.DEVNULL)
    mine = lambda: subprocess.run(["pgrep", "-f", "^sleep 61$"], capture_output=True, text=True).stdout.split()
    for _ in range(100):
        if len(mine()) >= 2:
            break
        time.sleep(0.2)
    there = len(mine())
    p.terminate()
    p.wait(10)
    time.sleep(0.3)
    return there >= 2 and not mine()


def lint_all(repo):
    """The manifests of the real games."""
    bad = 0
    for f in sorted((repo / "gamo-studio/adapters").glob("*/qa/lane.json")):
        g = f.parent.parent.name
        m = manifest(repo, g)
        wrong, idle = lint(m, [x.removeprefix(m["folder"] + "/") for x in git(repo, "ls-files", "--", m["folder"], "gamo-studio/adapters/" + g).splitlines()])
        bad += len(wrong) + len(idle)
        print("%s %s's lane.json%s" % ("FAIL" if wrong or idle else "ok", g, "".join([": no such key: " + ", ".join(wrong)] * bool(wrong) + [": no file has the path " + ", ".join(idle)] * bool(idle))))
    return 1 if bad else 0


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--check", action="store_true")
    sub = p.add_subparsers(dest="do")
    c = sub.add_parser("check")
    c.add_argument("game"); c.add_argument("--step", required=True, type=int); c.add_argument("--issue", type=int); c.add_argument("--rev"); c.add_argument("--base"); c.add_argument("--of", nargs="*", default=[], help="the step is these commits; what is tested is --rev, that has them"); c.add_argument("--also", nargs="*", default=[]); c.add_argument("--gone", nargs="*", default=[], help="checks that this step took away or named anew, on purpose")
    c.add_argument("--role", default="developer", choices=["developer", "qa"]); c.add_argument("--dry", action="store_true"); c.add_argument("--budget"); c.add_argument("--exception"); c.add_argument("--no-record", action="store_true")
    s = sub.add_parser("status"); s.add_argument("game", nargs="?")
    b = sub.add_parser("batch"); b.add_argument("game"); b.add_argument("--name", required=True); b.add_argument("--rev", default="HEAD"); b.add_argument("--only", nargs="*"); b.add_argument("--resume", action="store_true", help="take what already passed on this very commit from its record")
    a = p.parse_args()
    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(s, Runs.stop)
    repo = pathlib.Path(git(HERE, "rev-parse", "--show-toplevel").strip())
    if a.check:
        return own_test() or lint_all(repo)
    if a.do == "status":
        return cmd_status(a, repo)
    if a.do in ("check", "batch"):
        if not (repo / manifest(repo, a.game)["folder"] / "project.godot").exists():
            p.error("no such game: " + a.game)
        return cmd_check(a, repo) if a.do == "check" else cmd_batch(a, repo)
    p.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
