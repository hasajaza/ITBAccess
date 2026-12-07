#!/usr/bin/env python3
"""
2.13.33: the island map's banner capture, and the regions it was silent
about.

His 10:58 sweep, a brand new island, eight regions walked in the order
the arrows take them:

    10:58:38  region=4 banner=Mission_Normal
    10:58:46  region 5 - no banner line at all
    10:58:50  region=7 banner=Mission_None
    10:58:54  regions 1, 0, 2, 3, 6 - nothing
    10:59:15  CEO briefings=2, playable regions=0

Region 4 was captured because its banner text was new to the reader.
Region 5 draws the same "Vek Threat Detected!" and the panel does not
come down between two neighbours, so the text was not new and neither
was its first appearance. Region 7 was new again, and the five "No Vek
Detected" regions after it were then invisible for the same reason.

The fallback asks a different question - is a banner on screen at all,
with the cursor on this region - and claims it only when exactly one is
there. This suite runs the shipped fallback, not a copy of it.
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

BLOCK = re.search(
    r'\n(\t+)if banner == nil and it\.kind == "region" and it\.index\n'
    r'.*?\n\1end\n', src, re.S)
if BLOCK is None:
    print("banner_test: FAIL - islandmap.lua no longer holds the fallback")
    sys.exit(1)
body = BLOCK.group(0)

# The six banners and their ranks come from the shipped table.
RANKS = re.search(r"\nlocal PANEL_BANNERS = \{(.*?)\n\}", src, re.S)
if RANKS is None:
    print("banner_test: FAIL - PANEL_BANNERS is gone")
    sys.exit(1)
ranks = dict(re.findall(r"(Mission_\w+)\s*=\s*(\d+)", RANKS.group(1)))
check("the six game banners are all ranked",
      set(ranks) >= {"Mission_Normal", "Mission_Easy", "Mission_Hard",
                     "Mission_None", "Mission_Failed", "Mission_Final"},
      repr(sorted(ranks)))


def run(start, kind, index, onScreen):
    """The shipped fallback, with the screen reader stubbed."""
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        logged = {}
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
    """)
    g = L.globals()
    g.RANKTABLE = L.table_from({k: int(v) for k, v in ranks.items()})
    g.ONSCREEN = L.table_from({k: True for k in onScreen})
    L.execute("""
        ITBScreenText = {
            visible = function(id) return ONSCREEN[id] == true end,
        }
    """)
    fn = L.execute("""
        return function(startBanner, kind, index)
        local RANK = RANKTABLE
        local banner = startBanner
        local it = { kind = kind, index = index, name = "Archival Flats",
                     state = nil }
%s
        return banner
        end
    """ % body)
    return (fn(start, kind, index), list(g.logged.values()))


print("banner_test: the fallback")

got, logged = run(None, "region", 4, ["Mission_Normal"])
check("one banner on screen is claimed for the hovered region",
      got == "Mission_Normal", repr(got))
check("...and the log says why",
      any("the one banner on screen" in s for s in logged), repr(logged))

got, _ = run(None, "region", 7, ["Mission_None"])
check("No Vek Detected is claimed the same way", got == "Mission_None",
      repr(got))

got, logged = run(None, "region", 5, ["Mission_Normal", "Mission_None"])
check("two banners on screen claim nothing", got is None, repr(got))
check("...and the log says that too",
      any("more than one banner" in s for s in logged), repr(logged))

got, logged = run(None, "region", 3, [])
check("no banner on screen claims nothing", got is None, repr(got))
check("...silently", logged == [], repr(logged))

got, logged = run("Mission_Failed", "region", 3, ["Mission_Normal"])
check("a banner the reader already found is never overruled",
      got == "Mission_Failed", repr(got))
check("...and nothing is logged", logged == [], repr(logged))

got, _ = run(None, "tower", 7, ["Mission_Final"])
check("a stop that is not a region claims nothing", got is None, repr(got))

got, _ = run(None, "region", None, ["Mission_Normal"])
check("a region with no index claims nothing", got is None, repr(got))

if failures:
    print("banner_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  - " + f)
    sys.exit(1)
print("banner_test: ok")
