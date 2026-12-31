#!/usr/bin/env python3
"""How long a step took, by kind of work: a table for the step's report.

  python3 -I tools/steps/took.py --since 2026-12-30T23:21:46Z [--until ...] [--session FILE]
  python3 -I tools/steps/took.py --check

It reads the record that Claude Code keeps of a session (the newest one of this folder) and prints only sums: no command and no path
leaves it. Every moment is counted once. A moment in which a command runs belongs to the command's kind; a command that does several
things belongs to the first kind of KINDS that fits. A moment between two commands is thinking and writing, and belongs to what the next
command wrote. After a turn has ended, until the next message, nobody works."""
import argparse, collections, datetime, json, pathlib, re, sys

KINDS = [  # name, what a command that does it has in it
    ("Studio 관문", r"gate\.sh|gstudio|conformance|studio_inventory"),
    ("프레임 측정", r"\bcmp\d+|\bboth\d+|plays?\.sh[^\n]*\bprofile\b"),
    ("브라우저·폰 시험", r"webs?\.sh|live\.mjs|carry\.mjs|phone\.sh|--export"),
    ("화면 시험(그려서 보기)", r"plays?\.sh"),
    ("규칙 시험(화면 없이)", r"tests/run\.sh|\bmut\d+|-s tests/"),
    ("커밋·배포·이슈", r"ship\.sh|closeit|deploy-web|git (push|commit)|gh issue"),
]
WAIT, LOOK, IDLE = "뒤에서 도는 시험 기다리기", "읽기·찾기", "쉼(메시지를 기다림)"
WRITES = [("생각·쓰기: 시험", r"(^|/)(tests|qa)/"), ("생각·쓰기: 게임", r"(^|/)(src|data|assets|adapters|addons)/"), ("생각·쓰기: 문서·보고", r"\.(md|txt|body)$|(^|/)evidence/")]
PLAN = "생각·쓰기: 조사와 판단"
ORDER = [PLAN] + [w[0] for w in WRITES[1::-1]] + [WRITES[2][0], LOOK] + [k[0] for k in KINDS[::-1]][1:] + [WAIT, KINDS[5][0], IDLE]
FILES = r"(?:(?<![0-9&])>\s*|['\"])([\w$./{}~-]+\.(?:gd|gdshader|json|svg|mjs|sh|py|md|txt|body))\b"      # what a command writes to, or a script in it names


def stamp(s):
    return datetime.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()


def kind_of(name, given):
    if name != "Bash":
        return LOOK
    command = given.get("command", "")
    runs = re.sub(r"<<-?\s*'?(\w+)'?.*?\n\1\b", "", command, flags=re.S)      # what a here-document writes is not what runs
    for kind, has in KINDS:
        if re.search(has, runs):
            return kind
    return WAIT if re.search(r"\bsleep \d{2,}", runs) else LOOK


def thought_for(name, given):
    command = given.get("command", "")
    files = [given.get("file_path", "")] if name in ("Edit", "Write") else re.findall(FILES, command) if re.search(r"<<|sed -i", command) else []
    count = collections.Counter(next((kind for kind, has in WRITES if re.search(has, f)), PLAN) for f in files)
    return count.most_common(1)[0][0] if count else PLAN


def measure(lines, since, until):
    open_, spans, turns, last, first_after = {}, [], [], None, []
    for line in lines:
        try:
            d = json.loads(line)
        except ValueError:
            continue
        if d.get("type") not in ("user", "assistant") or not d.get("timestamp") or d.get("isSidechain"):
            continue
        t = stamp(d["timestamp"])
        content = (d.get("message") or {}).get("content")
        answered = False
        for x in content if isinstance(content, list) else []:
            if x.get("type") == "tool_use":
                open_[x["id"]] = (t, x["name"], x.get("input", {}))
                first_after.append((t, thought_for(x["name"], x.get("input", {}))))
            elif x.get("type") == "tool_result" and x.get("tool_use_id") in open_:
                answered = True
                began, name, given = open_.pop(x["tool_use_id"])
                spans.append((began, t, kind_of(name, given)))
        if d["type"] == "user" and not answered and last is not None and t > last:
            turns.append((last, t))
        last = t if last is None else max(last, t)
    until = min(until, last or until)
    first_after.sort()
    points = sorted({since, until} | {p for s in spans + turns for p in s[:2] if since < p < until})
    out = collections.Counter()
    rank = {k: i for i, k in enumerate([k[0] for k in KINDS] + [WAIT, LOOK])}
    for a, b in zip(points, points[1:]):
        middle = (a + b) / 2
        running = [s[2] for s in spans if s[0] <= middle < s[1]]
        if running:
            out[min(running, key=rank.get)] += b - a
        elif any(s[0] <= middle < s[1] for s in turns):
            out[IDLE] += b - a
        else:
            out[next((k for t, k in first_after if t >= middle), PLAN)] += b - a
    return out


def table(out):
    worked = sum(v for k, v in out.items() if k != IDLE)
    rows = ["| 작업 | 걸린 시간 | 비율 |", "|---|---|---|"]
    rows += ["| %s | %.0f분 | %.0f%% |" % (k, out[k] / 60, 100 * out[k] / worked) for k in ORDER if k != IDLE and out[k] >= 30]
    rows.append("| **모두** | **%.0f분** | |" % (worked / 60))
    if out[IDLE] >= 30:
        rows.append("\n쉰 시간(메시지를 기다림) %.0f분은 뺐다." % (out[IDLE] / 60))
    return "\n".join(rows)


def check():
    at = lambda m: "2026-01-01T00:%02d:00Z" % m
    use = lambda m, i, name, **given: json.dumps({"type": "assistant", "timestamp": at(m), "message": {"content": [{"type": "tool_use", "id": i, "name": name, "input": given}]}})
    done = lambda m, i: json.dumps({"type": "user", "timestamp": at(m), "message": {"content": [{"type": "tool_result", "tool_use_id": i}]}})
    say = lambda m, who: json.dumps({"type": who, "timestamp": at(m), "message": {"content": "text"}})
    lines = [say(0, "user"), use(3, "a", "Write", file_path="g/src/rules.gd"), done(3, "a"),            # 3 min of writing the game
             use(4, "b", "Bash", command="cat > x.md <<'E'\ntests/run.sh\nE\nsleep 60"),               # 1 of writing, then a wait: the text in the file does not run
             done(6, "b"), use(6, "c", "Bash", command="tests/run.sh walk"), use(6, "d", "Bash", command="tools/gate.sh unit"),
             done(9, "c"), done(16, "d"),                                                                # side by side: 10 minutes, once
             say(17, "assistant"), say(40, "user"), use(41, "e", "Bash", command="ls"), done(41, "e")]
    got = {k: round(v / 60) for k, v in measure(lines, stamp(at(0)), stamp(at(41))).items() if v}
    want = {"생각·쓰기: 게임": 3, "생각·쓰기: 문서·보고": 1, WAIT: 2, "Studio 관문": 10, PLAN: 2, IDLE: 23}
    assert got == want, (got, want)
    assert set(ORDER) == {k[0] for k in KINDS} | {w[0] for w in WRITES} | {PLAN, LOOK, WAIT, IDLE}, ORDER
    print("ok")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--since"); p.add_argument("--until"); p.add_argument("--session"); p.add_argument("--check", action="store_true")
    a = p.parse_args()
    if a.check:
        sys.exit(check())
    if not a.since:
        p.error("--since is needed: when the step began (the last step's issue was closed)")
    folder = pathlib.Path.home() / ".claude/projects" / re.sub(r"[^A-Za-z0-9]", "-", str(pathlib.Path.cwd()))
    found = [pathlib.Path(a.session)] if a.session else sorted(folder.glob("*.jsonl"), key=lambda f: f.stat().st_mtime)
    if not found:
        sys.exit("no record of a Claude Code session of this folder: run it from the repository's root, or give --session")
    with open(found[-1]) as f:
        print(table(measure(f, stamp(a.since), stamp(a.until) if a.until else float("inf"))))
