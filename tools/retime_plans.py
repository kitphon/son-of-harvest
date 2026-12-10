"""Writes tools/retime_plans.gd's changes into the data files, keeping their layout: each change
moves one plan entry's "at" (found by the plan's path of keys and the entry's index) from its old
time to the new one. Usage: python -I tools/retime_plans.py build/retime_raw.txt"""
import json, re, sys
from collections import defaultdict

def main(src):
    rows = [json.loads(l) for l in open(src, encoding="utf-8") if l.startswith("{")]
    by = defaultdict(list)
    for r in rows:
        by[r["file"]].append(r)
    for f, rs in by.items():
        s = open(f, encoding="utf-8").read()
        for r in rs:
            pos = 0
            for key in r["path"]:
                m = re.compile(r'(?<!\\)"%s"\s*:' % re.escape(key)).search(s, pos)
                pos = m.end()
            ats = [m for m in re.finditer(r'"at":\s*"(\d\d:\d\d)"', s[pos:])]
            m = ats[r["index"]]
            assert m.group(1) == r["from"], (f, r, m.group(1))
            a, b = pos + m.start(1), pos + m.end(1)
            s = s[:a] + r["to"] + s[b:]
        open(f, "w", encoding="utf-8", newline="\n").write(s)
        print(f, len(rs))

main(sys.argv[1])
