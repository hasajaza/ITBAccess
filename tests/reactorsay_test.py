#!/usr/bin/env python3
"""
2.13.32: the mech screen's "pressing again would undo it" warning, and
the one case where it is simply wrong.

His 17:56-19:02 log, three lines inside one second:

    18:45:27  reactor row shows 0 free, 2 in use
    18:45:27  Move upgrade left every pip exactly as it was
    18:45:28  after Move upgrade the stat could not be read
              - warned that a second press would undo it

With no free reactor power the press cannot have put an upgrade in, so
there is nothing for a second press to take back out - and the warning
sent him to check a stat that had not moved.

The new branch speaks only when all three hold: the node was Health or
Move (Install and Undo reach the same place and mean something else
there), the reactor row the companion photographed moments ago reads 0
free, and not one pip moved. This suite runs the shipped branch, not a
copy of it.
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


with open(os.path.join(SCRIPTS, "mechscreen.lua"), encoding="utf-8") as h:
    src = h.read()

BRANCH = re.search(
    r"\n(\t+)local free, still = nil, false\n(.*?take it back out\. "
    r"Move onto Health or Move to hear \"\n.*?\n)", src, re.S)
if BRANCH is None:
    print("reactorsay_test: FAIL - mechscreen.lua no longer holds this branch")
    sys.exit(1)

body = BRANCH.group(0)

REACTOR_LINE = re.search(r"\nlocal REACTOR_LINE\s*=\s*(\d+)", src)
if REACTOR_LINE is None:
    print("reactorsay_test: FAIL - REACTOR_LINE is gone")
    sys.exit(1)
REACTOR_LINE = int(REACTOR_LINE.group(1))


def run(kind, rows, before, age=0.0, line=REACTOR_LINE):
    """The shipped branch, with everything it reads stubbed."""
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        said, logged = {}, {}
        ITBSpeech = { say = function(t) said[#said + 1] = t end }
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        M = { pips = nil, pipsAt = nil }
    """)
    g = L.globals()
    g.REACTOR_LINE = line
    if rows is not None:
        g.M.pips = L.table_from(
            [L.table_from(dict(power=p, spent=s, hollow=h))
             for (p, s, h) in rows])
        g.M.pipsAt = g.os.clock() - age
    fn = L.execute("""
        return function(kind, before, what)
        local it = { kind = kind }
        local pipsBefore = before
        local function branch()
%s
        end
        branch()
        end
    """ % body)
    fn(kind, before, "Move upgrade")
    return (list(g.said.values()), list(g.logged.values()))


ROWS = [(0, 2, 0), (1, 0, 2)]          # reactor row: 0 free, 2 in use
SNAP = "0/2/0|1/0/2"

print("reactorsay_test: the branch")

said, logged = run("moveUp", ROWS, SNAP)
check("Move with no free power says nothing was spent",
      len(said) == 1 and said[0].startswith("No free reactor power"),
      repr(said))
check("...and does not warn about a second press",
      not any("take it back out" in s for s in said), repr(said))
check("...and logs the reason",
      any("no free power and no pip moved" in s for s in logged), repr(logged))

said, _ = run("healthUp", ROWS, SNAP)
check("Health with no free power says the same",
      len(said) == 1 and said[0].startswith("No free reactor power"), repr(said))

said, _ = run("install", ROWS, SNAP)
check("Install keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))

said, _ = run("moveUp", [(1, 1, 0), (1, 0, 2)], "1/1/0|1/0/2")
check("free power left keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))

said, _ = run("moveUp", ROWS, "9/9/9|9/9/9")
check("a pip that moved keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))

said, logged = run("moveUp", ROWS, SNAP, age=9.0)
check("a stale pip reading keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))
check("...and the log says the row could not be read",
      any("free power: nil" in s for s in logged), repr(logged))

said, _ = run("moveUp", None, SNAP)
check("no pip reading at all keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))

said, _ = run("moveUp", ROWS, None)
check("no before-snapshot keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))

said, _ = run("moveUp", [(0, 2, 0)], SNAP, line=99)
check("a reactor row that is not there keeps the toggle warning",
      len(said) == 1 and "take it back out" in said[0], repr(said))

if failures:
    print("reactorsay_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  - " + f)
    sys.exit(1)
print("reactorsay_test: ok")
