#!/usr/bin/env python3
"""tree_kb.py <pid>: what a process and all that came from it hold in memory, in KB, and then their ids. For tests/web.sh, which stops a browser
that takes too much: a browser's processes are the children of the test's own, though they are a group of their own."""
import os, sys

kids, held = {}, {}
for p in os.listdir('/proc'):
    if p.isdigit():
        try:
            f = open(f'/proc/{p}/stat').read().rsplit(')', 1)[1].split()
        except OSError:
            continue
        kids.setdefault(int(f[1]), []).append(int(p))
        held[int(p)] = int(f[21]) * os.sysconf('SC_PAGE_SIZE') // 1024
todo, seen = [int(sys.argv[1])], []
while todo:
    p = todo.pop()
    seen.append(p)
    todo += kids.get(p, [])
print(sum(held.get(p, 0) for p in seen), *seen)
