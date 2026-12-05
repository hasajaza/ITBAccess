#!/usr/bin/env python3
"""
2.13.26: the top bar's three figures, and where each one now comes from.

    "still many problems: reputations is not read, cores are not read,
     15% on grid diffence is not read"

Three figures the game draws as pictures, with no text id and - until now -
no getter. What changed:

  grid defence    comes from the game itself. The Mod Loader's memedit
                  extension adds GameClass.GetResist, and grid defence IS
                  the resist percentage, so the tooltip is only the
                  fallback now.
  reputation      read off the screen, but anchored to the star the figure
  and cores       sits beside rather than to a point measured once on one
                  screenshot. init.lua has had that route since 1.84.0 and
                  the island map never used it; the mech screen did, which
                  is why its cores reading worked at 125 per cent in the
                  same session where this screen's came back blank.

This suite runs the shipped readBoxNumber, not a copy of it.
"""
import os
import re
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
GAME = os.environ.get("ITB_GAMESRC", "/home/claude/gamesrc")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()

CONVERSIONS = re.search(
    r"local MEASURED_PER_RENDER.*?function ITBSpeech\.combatPoint.*?\nend\n",
    init, re.S)
READERS = re.search(
    r"local REPUTATION_BOX.*?function ITBSpeech\.readCores.*?\nend\n",
    init, re.S)
if CONVERSIONS is None or READERS is None:
    print("topbar_test: FAIL - init.lua no longer holds these")
    sys.exit(1)


def rig(W, H, icon=None):
    """The shipped conversions and the shipped top-bar readers."""
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("ITBSpeech = {}")
    rt.execute("function ScreenSizeX() return %d end" % W)
    rt.execute("function ScreenSizeY() return %d end" % H)
    rt.execute("logged = {}")
    rt.execute("function LOG(s) logged[#logged+1] = s end")
    rt.execute("function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end")
    rt.execute(CONVERSIONS.group(0))

    # What the box was asked for, and what the reader was told back.
    rt.execute("asked = {}")
    rt.execute("""
        ITBSpeech.readRegionAsk = function(x, y, w, h, digits, onDone)
            asked[#asked+1] = { x = x, y = y, w = w, h = h }
            onDone(answer)
        end
    """)
    if icon is None:
        rt.execute("ITBUiScan = nil")
    else:
        rt.execute("""
            ITBUiScan = { drawn = function(age)
                return { { path = %r, x = %r, y = %r, w = %r, h = %r } }
            end }
        """ % icon)
    rt.execute(READERS.group(0))
    return rt


def read(rt, which, answer="6"):
    rt.execute("answer = %r" % answer)
    rt.execute("got = nil")
    rt.execute("ITBSpeech.read%s(function(n) got = n end)"
               % ("Reputation" if which == "rep" else "Cores"))
    boxes = [dict(x=float(b["x"]), y=float(b["y"]),
                  w=float(b["w"]), h=float(b["h"]))
             for b in rt.eval("asked").values()]
    return boxes, rt.eval("got")


print(__doc__.strip().splitlines()[0])
print()

# -- the measured box, now that the bar is known to be pinned ------------
#
# His 14:31 log, at 1536 x 865: the island map asked for game (363,81)
# 112x32 and the strip was blank. The bar is 50 render pixels tall from
# y 0, so 81 was below it. 81 is 8 plus (865-721)/2 - the centred
# conversion's own error.
for (W, H), want_y in (((1280, 721), 8), ((1536, 865), 8),
                       ((1920, 1081), 8)):
    rt = rig(W, H)
    boxes, got = read(rt, "rep")
    check("the reputation box sits in the bar at %d x %d" % (W, H),
          len(boxes) == 1 and abs(boxes[0]["y"] - want_y) <= 0.5
          and 0 <= boxes[0]["y"] < 50,
          "y %.1f, and the bar is y 0 to 50"
          % (boxes[0]["y"] if boxes else -1))
    check("and its width is the measured one, scaled, at %d x %d" % (W, H),
          abs(boxes[0]["w"] - 112) <= 0.5 and abs(boxes[0]["h"] - 32) <= 0.5,
          "%gx%g against 168x48 at two thirds"
          % (boxes[0]["w"], boxes[0]["h"]))
    check("and the figure comes back at %d x %d" % (W, H),
          got is not None and int(got) == 6, "read %s" % got)

# x follows the centre, which the log confirmed: the star icon's own drawn
# rect at 1536 x 865 is x 369, six to the right of the box's 363.
rt = rig(1536, 865)
boxes, _ = read(rt, "rep")
check("the box's x still follows the screen centre",
      abs(boxes[0]["x"] - 362.67) <= 1,
      "x %.1f - the companion logged game (363,81) for this box"
      % boxes[0]["x"])

# -- the icon route, which is a measurement of the thing itself ----------
#
# His mech screen reading, same session, same scaling:
#     OCR: game (501,8) 100x32  ink 9-63, icon ends 28 -> '0'
# 501 is the core icon's own x less five, and 8 is its y less six.
rt = rig(1536, 865, ("ui/strategy/core_strat.png", 506, 14, 24, 24))
boxes, got = read(rt, "cores")
check("the cores box is anchored to the core icon when it is drawn",
      len(boxes) == 1 and abs(boxes[0]["x"] - 501) <= 0.5
      and abs(boxes[0]["y"] - 8) <= 0.5,
      "(%.0f,%.0f) against the (501,8) his own successful reading used"
      % (boxes[0]["x"], boxes[0]["y"]))
check("and keeps the measured width, which the icon cannot supply",
      abs(boxes[0]["w"] - 100) <= 0.5,
      "%g - 150 measured at two thirds; the reputation box is 112 and the "
      "two differ" % boxes[0]["w"])

# An icon drawn below the bar is the mech panel's own star, not the bar's.
rt = rig(1536, 865, ("ui/strategy/star_strat.png", 506, 300, 24, 24))
boxes, _ = read(rt, "rep")
check("an icon below the bar is refused and the measured box is used",
      len(boxes) == 1 and abs(boxes[0]["y"] - 8) <= 0.5,
      "y %.0f - BAR_BOTTOM is 60 render pixels" % boxes[0]["y"])

# When the anchored box reads nothing, the measured one is still tried.
rt = rig(1536, 865, ("ui/strategy/star_strat.png", 506, 14, 24, 24))
rt.execute("answer = nil")
rt.execute("got = 'untouched'")
rt.execute("ITBSpeech.readReputation(function(n) got = n end)")
boxes = [dict(y=float(b["y"])) for b in rt.eval("asked").values()]
check("an empty anchored reading falls through to the measured box",
      len(boxes) == 2,
      "%d box(es) asked for; the anchored one then the measured one"
      % len(boxes))

# -- grid defence, from the game ----------------------------------------
print()
for fn in ("islandmap.lua", "worldmap.lua"):
    with open(os.path.join(SCRIPTS, fn), encoding="utf-8") as h:
        src = h.read()
    check("%s asks the game for grid defence" % fn,
          "Game:GetResist()" in src,
          "the tooltip was the only source, and it reads nothing when the "
          "cursor is not on the bar")
    check("and does it inside a pcall, because memedit may not be "
          "calibrated (%s)" % fn,
          re.search(r"pcall\(function\(\) return Game:GetResist\(\) end\)",
                    src) is not None,
          "memedit:require() raises on an uncalibrated load")

with open(os.path.join(SCRIPTS, "islandmap.lua"), encoding="utf-8") as h:
    island = h.read()
check("the island map routes reputation through the anchored reader",
      "ITBSpeech.readReputation" in island, "it used the raw measured box")
check("and cores too",
      "ITBSpeech.readCores" in island, "it used the raw measured box")
check("while the measured box remains as the fallback",
      "ITBSpeech.barPoint(box.sx, box.sy)" in island,
      "a reader that has only one source has no fallback")

# -- the loader really does provide GetResist ----------------------------
print()
memedit = os.path.join(GAME, "scripts", "mod_loader", "extensions",
                       "modLoaderExtensions", "mods", "memedit")
if not os.path.isdir(memedit):
    print("  --   the loader's memedit extension is not here, so the two "
          "checks on it are skipped")
else:
    with open(os.path.join(memedit, "functions", "game.lua"),
              encoding="utf-8") as h:
        game = h.read()
    check("the loader's memedit extension defines GameClass.GetResist",
          "GameClass.GetResist" in game and "game.getResist()" in game,
          "grid defence would have no source but the tooltip")
    with open(os.path.join(memedit, "scanner", "game.lua"),
              encoding="utf-8") as h:
        scan = h.read()
    check("and its scanner knows how to find the address",
          'id = "Resist"' in scan,
          "GetResist raises until memedit has calibrated")

print()
if failures:
    print("topbar_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("topbar_test: ok")
