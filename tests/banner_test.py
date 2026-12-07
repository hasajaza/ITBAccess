#!/usr/bin/env python3
"""
The island map's banner capture, and the two things it used to lose.

2.13.33, his 10:58 sweep on a brand new island, eight regions walked in
the order the arrows take them:

    10:58:38  region=4 banner=Mission_Normal
    10:58:46  region 5 - no banner line at all
    10:58:50  region=7 banner=Mission_None
    10:58:54  regions 1, 0, 2, 3, 6 - nothing
    10:59:15  CEO briefings=2, playable regions=0

Capture needed the banner text to be new to the reader. Region 5 draws
the same "Vek Threat Detected!" as region 4 and the panel does not come
down between two neighbours, so neither test could see it; the five "No
Vek Detected" regions after region 7 went the same way. The fallback
asks instead whether a banner is on screen with the cursor on this
region.

2.13.34, his 15:45 log, one region:

    15:45:17  claimed 5 panel id(s) for Region at the left, middle,
              lower, mission available
    15:45:23  text on screen: Mission_Easy=Defensive Shields Active! |
              Mission_Normal=Vek Threat Detected!
    15:46:25  ids Bonus_Simple_Kill_Five Mission_Normal Mission_Easy
              Bonus_Objetives_Title

One panel, two banners. Only the rank winner was kept, all five ids were
claimed so the reader would not repeat them, and the mod then said only
"mission available" - so "Defensive Shields Active!" was taken off the
screen and never put back. Two consequences, both tested here: the
others are kept beside the winner and read out with the region, and more
than one banner on screen no longer refuses the fallback as long as they
agree about what they mean.

Every block below is lifted out of the shipped module.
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


def block(pattern, what):
    m = re.search(pattern, src, re.S)
    if m is None:
        print("banner_test: FAIL - islandmap.lua no longer holds %s" % what)
        sys.exit(1)
    return m.group(0)


FALLBACK = block(
    r'\n(\t+)if banner == nil and it\.kind == "region" and it\.index\n'
    r'.*?\n\1end\n', "the fallback")
KEEP = block(
    r'\n(\t+)if type\(alsoSaid\) == "table" then\n.*?\n\1end\n',
    "the extras it keeps")
SAY = block(
    r'\n(\t+)local rest = I\.alsoSaid and I\.alsoSaid\[index\]\n'
    r'.*?\n\1end\n', "the label that reads them out")

ranks = dict(re.findall(
    r"(Mission_\w+)\s*=\s*(\d+)",
    block(r"\nlocal PANEL_BANNERS = \{.*?\n\}", "PANEL_BANNERS")))
means = dict(re.findall(
    r'(Mission_\w+)\s*=\s*"(\w+)"',
    block(r"\nlocal BANNER_MEANS = \{.*?\n\}", "BANNER_MEANS")))

check("the six game banners are ranked",
      set(ranks) >= {"Mission_Normal", "Mission_Easy", "Mission_Hard",
                     "Mission_None", "Mission_Failed", "Mission_Final"},
      repr(sorted(ranks)))
check("and every one of them means something",
      set(means) == set(ranks), repr(sorted(means)))
check("BANNER_MEANS is declared before the panel reader uses it",
      src.index("local BANNER_MEANS") < src.index("local alsoSaid = {}"))


def runtime():
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        logged = {}
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
    """)
    g = L.globals()
    g.RANKTABLE = L.table_from({k: int(v) for k, v in ranks.items()})
    g.MEANSTABLE = L.table_from(means)
    return L, g


def fallback(start, kind, index, onScreen):
    L, g = runtime()
    g.ONSCREEN = L.table_from({k: True for k in onScreen})
    L.execute("""
        BANNER_MEANS = MEANSTABLE
        ITBScreenText = {
            visible = function(id) return ONSCREEN[id] == true end,
        }
    """)
    fn = L.execute("""
        return function(startBanner, kind, index)
        local RANK = RANKTABLE
        local banner = startBanner
        local alsoSaid = {}
        local it = { kind = kind, index = index, name = "Archival Flats" }
%s
        return banner, table.concat(alsoSaid, ",")
        end
    """ % FALLBACK)
    got, also = fn(start, kind, index)
    return got, (also.split(",") if also else []), list(g.logged.values())


print("banner_test: the fallback, when no banner was new")

got, also, logged = fallback(None, "region", 4, ["Mission_Normal"])
check("one banner on screen is this region's", got == "Mission_Normal",
      repr(got))
check("...and the log says why",
      any("no banner was new" in s for s in logged), repr(logged))

got, also, logged = fallback(None, "region", 2,
                             ["Mission_Normal", "Mission_Easy"])
check("a threat and a shield together are still this region's",
      got in ("Mission_Normal", "Mission_Easy"), repr(got))
check("...and both are kept", sorted(also) == ["Mission_Easy",
                                               "Mission_Normal"], repr(also))
check("...and the log names both and what they mean",
      any("all meaning mission" in s for s in logged), repr(logged))

got, also, logged = fallback(None, "region", 5,
                             ["Mission_Normal", "Mission_None"])
check("a threat and no-vek together claim nothing", got is None, repr(got))
check("...and nothing is kept", also == [], repr(also))
check("...and the log says they do not agree",
      any("do not agree" in s for s in logged), repr(logged))

got, also, _ = fallback(None, "region", 3, [])
check("no banner on screen claims nothing", got is None, repr(got))

got, also, _ = fallback("Mission_Failed", "region", 3, ["Mission_Normal"])
check("a banner the reader already found is never overruled",
      got == "Mission_Failed" and also == [], repr((got, also)))

got, _, _ = fallback(None, "tower", 7, ["Mission_Final"])
check("a stop that is not a region claims nothing", got is None, repr(got))

got, _, _ = fallback(None, "region", None, ["Mission_Normal"])
check("a region with no index claims nothing", got is None, repr(got))

print("banner_test: what is kept beside the winner")


def keep(index, banner, alsoSaid):
    L, g = runtime()
    g.I = L.eval("{ alsoSaid = {} }")
    fn = L.execute("""
        return function(index, banner, alsoSaid)
%s
        local rest = I.alsoSaid[index]
        return rest and table.concat(rest, ",") or ""
        end
    """ % KEEP)
    got = fn(index, banner, L.table_from(alsoSaid))
    return (got.split(",") if got else []), list(g.logged.values())


rest, logged = keep(2, "Mission_Normal", ["Mission_Normal", "Mission_Easy"])
check("the winner is not kept twice", rest == ["Mission_Easy"], repr(rest))
check("...and the log says it goes with the region",
      any("the panel also drew Mission_Easy" in s for s in logged),
      repr(logged))

rest, logged = keep(4, "Mission_Normal", ["Mission_Normal"])
check("one banner leaves nothing over", rest == [], repr(rest))
check("...silently", logged == [], repr(logged))

rest, _ = keep(7, "Mission_Failed",
               ["Mission_Failed", "Mission_None", "Mission_Normal"])
check("three banners leave the two that did not win",
      sorted(rest) == ["Mission_None", "Mission_Normal"], repr(rest))

print("banner_test: and what the region is read out as")


def say(label, index, rest, words):
    L, g = runtime()
    g.WORDS = L.table_from(words)
    L.execute("""
        ITBScreenText = { raw = function(id) return WORDS[id] end }
    """)
    g.I = L.eval("{ alsoSaid = {} }")
    if rest is not None:
        g.I.alsoSaid[index] = L.table_from(rest)
    fn = L.execute("""
        return function(label, index)
%s
        return label
        end
    """ % SAY)
    return fn(label, index)


WORDS = {"Mission_Easy": "Defensive Shields Active!",
         "Mission_Normal": "Vek Threat Detected!"}

got = say("Region at the left, middle, lower, mission available", 2,
          ["Mission_Easy"], WORDS)
check("the shield is read out with the region",
      got.endswith(", Defensive Shields Active!"), repr(got))
check("...without disturbing what was already there",
      got.startswith("Region at the left, middle, lower, mission available"),
      repr(got))

got = say("Archival Flats, right, mission available", 4, None, WORDS)
check("a region with nothing extra is left exactly as it was",
      got == "Archival Flats, right, mission available", repr(got))

got = say("Fox Plateau, the screen says Defensive Shields Active!", 1,
          ["Mission_Easy"], WORDS)
check("words already in the line are not said twice",
      got == "Fox Plateau, the screen says Defensive Shields Active!",
      repr(got))

got = say("Crater Bay, mission available", 3, ["Mission_Hard"], WORDS)
check("a banner with no words of its own is left out",
      got == "Crater Bay, mission available", repr(got))

if failures:
    print("banner_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  - " + f)
    sys.exit(1)
print("banner_test: ok")
