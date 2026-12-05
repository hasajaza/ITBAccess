#!/usr/bin/env python3
"""
2.13.32: one broken region key must not cost fifty log lines.

His 17:56-19:02 log carries more than fifty copies of

    ITB IslandMap: region3.player could not be read: No such operator
        defined

- the same key and the same error, once per region every time the island
map opens. RegionData's "player" field is a C++ object, not a Lua table,
so pairs() on it will never work; repeating it buries the lines that
explain the session.

The first copy is still written in full. After that it is counted, with
one line every fiftieth so a runaway is still visible. This suite runs
the shipped branch, not a copy of it.
"""
import os
import re
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


with open(os.path.join(SCRIPTS, "islandmap.lua"), encoding="utf-8") as h:
    src = h.read()

check("the table is declared on the module, not as a late local",
      re.search(r"\n\tunreadable = \{\},\n", src) is not None)

BRANCH = re.search(
    r"\n(\t+)if not okInner then\n(?:.*?)\n\1end\n", src, re.S)
if BRANCH is None:
    print("logquiet_test: FAIL - islandmap.lua no longer holds this branch")
    sys.exit(1)
body = BRANCH.group(0)

L = lua51.LuaRuntime(unpack_returned_tuples=True)
L.execute("""
    logged = {}
    function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
    I = { unreadable = {} }
""")
g = L.globals()
fn = L.execute("""
    return function(i, key, errInner)
    local okInner = false
%s
    end
""" % body)

print("logquiet_test: the island map's region dump")

ERR = "No such operator defined"
for region in range(0, 8):
    fn(region, "player", ERR)
lines = list(g.logged.values())
check("eight regions, one line", len(lines) == 1, repr(lines))
check("that line names the region, the key and the error",
      "region0.player" in lines[0] and ERR in lines[0], repr(lines))
check("and says the rest are counted", "counted" in lines[0], repr(lines))

for _ in range(6):
    for region in range(0, 8):
        fn(region, "player", ERR)
lines = list(g.logged.values())
check("seven map openings, still one line plus the fiftieth",
      len(lines) == 2, repr(lines))
check("the fiftieth says how many", "50 times" in lines[1], repr(lines))

fn(3, "player", "a different error")
fn(3, "pawns", ERR)
lines = list(g.logged.values())
check("a different error is written in full", len(lines) == 4, repr(lines))
check("a different key is written in full",
      any("region3.pawns" in s for s in lines), repr(lines))

if failures:
    print("logquiet_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  - " + f)
    sys.exit(1)
print("logquiet_test: ok")
