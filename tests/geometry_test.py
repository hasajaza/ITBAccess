#!/usr/bin/env python3
"""
2.13.22: the one conversion every screen's clicks go through.

    "in audio games, players said the mod is not working although they
     have resolution 1920,1080. I checked the difference with my
     version, I found that the difference in scale: I have it at 150%
     and they have it at 125%. So I changed my screen to 125% and I
     tryed the game and I got the same problems they mentioned."

Same monitor, same 1920 by 1080, different Windows scaling. At 150 per
cent the game renders 1280 x 721 and Windows stretches it to the screen;
at 125 per cent it renders 1536 x 865. ITBSpeech.shotPoint used to divide
a measured point by 1920 and 1080 and multiply by the render size, which
treats the interface as fractions of the window. His 5 Dec log at 125 per
cent:

    13:10:51  click requested at render (1205,81) of 1536x865
    13:10:52  start click ... had NO visible effect

The game does not work that way. Every one of the 55 places the game's
own scripts/images.lua reads the screen size is the centre plus or minus
a constant, and the file has no proportional term in 1364 lines:

    local diff = (ScreenSizeY() - 720)/2
    Buttons["hangar_start"] = Button(Rect2D(
        ScreenSizeX()-280-(ScreenSizeX()-1024)/2,
        ScreenSizeY()-100 - diff, 225, 65), ...)

The Mod Loader says the same of the hangar: getOrigin is the screen
centre plus a constant (modui/hangar.lua 48-66).

So this suite holds the conversion to three things: it must not move any
of the points his logs prove work, it must keep a point's distance from
the centre when the render size changes, and it must be reversible.
"""
import os
import re
import sys

import lupa.lua51 as lua51

SCRIPTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                       "work", "ITB_Speech", "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    src = h.read()

block = re.search(
    r"local MEASURED_PER_RENDER.*?function ITBSpeech\.measuredPoint.*?\nend\n",
    src, re.S)
if block is None:
    print("geometry_test: FAIL - init.lua no longer holds the conversion")
    sys.exit(1)


def at(W, H):
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("ITBSpeech = {}")
    rt.execute("function ScreenSizeX() return %d end" % W)
    rt.execute("function ScreenSizeY() return %d end" % H)
    rt.execute(block.group(0))
    return rt


def shot(rt, sx, sy):
    rt.execute("rx, ry = ITBSpeech.shotPoint(%r, %r)" % (sx, sy))
    return float(rt.eval("rx")), float(rt.eval("ry"))


print(__doc__.strip().splitlines()[0])
print()

# -- the points his logs prove, at his own scaling ----------------------
#
# render 1280 x 721 is 1920 x 1081 at 150 per cent, which is the screen
# every measurement in the mod was taken on.
HIS = at(1280, 721)
PROVEN = [
    ("the hangar's Start button", (1506, 101), (1005, 67),
     "13:10:51 pressing Start ... (1005,67) opened the difficulty window"),
    ("the Time Traveler's picture", (318, 813), (211, 543),
     "the press cycled the picture through three colours, five times"),
    ("Customize's Confirm", (1086, 846), (724, 565),
     "his own JAWS-cursor measurement; the squad was kept"),
    ("Change Squad", (1350, 1000), (900, 668),
     "squad click at render (900,668) WORKED"),
]
for label, measured, want, why in PROVEN:
    got = shot(HIS, *measured)
    check("%s is where it was" % label,
          abs(got[0] - want[0]) <= 2 and abs(got[1] - want[1]) <= 2,
          "(%.1f,%.1f) against (%d,%d) - %s"
          % (got[0], got[1], want[0], want[1], why))

# -- and the same points at the scaling his players have ----------------
OTHER = at(1536, 865)
for label, measured, want, _ in PROVEN:
    a = shot(HIS, *measured)
    b = shot(OTHER, *measured)
    off_a = (a[0] - 640, a[1] - 360.5)
    off_b = (b[0] - 768, b[1] - 432.5)
    check("%s keeps its distance from the centre" % label,
          abs(off_a[0] - off_b[0]) < 0.01 and abs(off_a[1] - off_b[1]) < 0.01,
          "150 per cent %+.1f,%+.1f against 125 per cent %+.1f,%+.1f"
          % (off_a + off_b))

start = shot(OTHER, 1506, 101)
check("which is not where the fraction arithmetic sent the click",
      abs(start[0] - 1205) > 20,
      "(%.0f,%.0f) - 2.13.21 computed (1205,81) and the button was not "
      "there" % start)

# -- a size and a step are not a place ----------------------------------
#
# The same day's second fault, and mine. While shotPoint was
# proportional, passing a width or a step through it happened to work:
# 240 wide became 240 x render/1920, and a step of (0,0) stayed (0,0).
# Through a centred conversion (0,0) is the top left corner of the
# screen, not the origin of anything, and the island map's aimAt added
# shotPoint(0,0) to every target as a zero offset:
#
#     13:51:49  Mech 1 - clicking the portrait at render (356,374)
#     13:51:51  Mech 1 - the click did not open it
#     13:51:52  Mech 1 - after the key the mech screen is still not open
#
# The portrait is at (228,301) on that screen. 356 - 228 = 128 and
# 374 - 301 = 73, which is shotPoint(0,0) at 1536 x 865.
for (W, H) in ((1280, 721), (1536, 865), (1920, 1081)):
    rt = at(W, H)
    rt.execute("zx, zy = ITBSpeech.shotSize(0, 0)")
    check("a step of nothing is nothing at %d x %d" % (W, H),
          abs(float(rt.eval("zx"))) < 0.01 and abs(float(rt.eval("zy"))) < 0.01,
          "(%s,%s) - this is what was added to every island-map target"
          % (rt.eval("zx"), rt.eval("zy")))

    rt.execute("sw, sh = ITBSpeech.shotSize(240, 105)")
    check("and a size is scaled, the same at every render size (%d x %d)"
          % (W, H),
          abs(float(rt.eval("sw")) - 160) < 0.01
          and abs(float(rt.eval("sh")) - 70) < 0.01,
          "(%.1f,%.1f) against (160,70) - an OCR box that grows with the "
          "window reads the wrong strip"
          % (float(rt.eval("sw")), float(rt.eval("sh"))))

# The island map's own arithmetic: a measured place plus a step of zero.
# His 3 Nov log, at 150 per cent, has the portraits answering at render
# (100,229), (100,359) and (100,489) with "the mech screen is open".
for (W, H, want) in ((1280, 721, (100, 229)), (1536, 865, (228, 301))):
    rt = at(W, H)
    rt.execute("""
        local x, y = ITBSpeech.shotPoint(150, 343)
        local dx, dy = ITBSpeech.shotSize(0, 0)
        mx, my = x + dx, y + dy
    """)
    got = (float(rt.eval("mx")), float(rt.eval("my")))
    check("the first mech portrait is at (%d,%d) on a %d x %d screen"
          % (want[0], want[1], W, H),
          abs(got[0] - want[0]) <= 1 and abs(got[1] - want[1]) <= 1,
          "(%.1f,%.1f) - 3 Nov log: clicking the portrait at render "
          "(100,229), the mech screen is open" % got)

# -- the centre, and the way back ---------------------------------------
for (W, H) in ((1280, 721), (1536, 865), (1024, 577), (1920, 1081)):
    rt = at(W, H)
    c = shot(rt, 960, 540)
    check("the centre of the screenshot is the centre of the screen at "
          "%d x %d" % (W, H),
          abs(c[0] - W / 2) < 0.01 and abs(c[1] - H / 2) < 0.01,
          "(%.1f,%.1f) against (%.1f,%.1f)" % (c[0], c[1], W / 2, H / 2))

    rt.execute("""
        local rx, ry = ITBSpeech.shotPoint(318, 813)
        bx, by = ITBSpeech.measuredPoint(rx, ry)
    """)
    back = (float(rt.eval("bx")), float(rt.eval("by")))
    check("and a round trip through measuredPoint changes nothing at "
          "%d x %d" % (W, H),
          abs(back[0] - 318) < 0.01 and abs(back[1] - 813) < 0.01,
          "(%.2f,%.2f) - the board's colour reads depend on this"
          % back)

# -- the three mech tabs, which follow no centre -------------------------
#
# 2.13.24. The island map's mech portraits are the upgrade screen's tabs,
# and the game pins their x rather than centring it:
#
#     local mech_loc = 55 + (ScreenSizeY()-55)/2 - (370)/2 - 25
#     local mech_loc_x = math.min(12 + (ScreenSizeX() - 1024),45)
#     local tab = 130
#     Buttons["upgrade_tab1"] = Button(Rect2D(Point(mech_loc_x+1,
#         mech_loc+1), Point(tab,tab)),"",12)
#
# So a tab is 130 by 130 at x 46 on every window 1057 wide or more, and
# its y follows the centre. Two builds in a row aimed at it by the wrong
# rule: (356,374) in 2.13.22 and (228,301) in 2.13.23, where his 27 Oct
# log has the tab answering at (100,229) on a 1280 x 721 screen.
import subprocess
ISLAND = os.path.join(SCRIPTS, "islandmap.lua")
with open(ISLAND, encoding="utf-8") as h:
    island = h.read()

tab_block = re.search(r"local function tabPoint\(n\).*?\nend\n", island, re.S)
check("the island map works the tabs out rather than measuring them",
      tab_block is not None
      and "math.min(12 + (ScreenSizeX() - 1024), 45)" in tab_block.group(0),
      "the formula has to be the game's own, not a screenshot")

if tab_block is not None:
    for (W, H, want) in ((1280, 721, (111, 244)), (1536, 865, (111, 316)),
                         (1920, 1081, (111, 424))):
        rt = lua51.LuaRuntime(unpack_returned_tuples=True)
        rt.execute("ITBIslandMap = {}")
        rt.execute("function ScreenSizeX() return %d end" % W)
        rt.execute("function ScreenSizeY() return %d end" % H)
        # as a global, so the next execute can still see it
        rt.execute(tab_block.group(0).replace("local function tabPoint",
                                              "function tabPoint", 1))
        rt.execute("tx, ty = tabPoint(1)")
        got = (float(rt.eval("tx")), float(rt.eval("ty")))
        check("the first tab's middle at %d x %d" % (W, H),
              abs(got[0] - want[0]) <= 1 and abs(got[1] - want[1]) <= 1,
              "(%.0f,%.0f) against (%d,%d) - the tab covers x 46 to 176 "
              "at every one of these sizes" % (got + want))

    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("ITBIslandMap = {}")
    rt.execute("function ScreenSizeX() return 1536 end")
    rt.execute("function ScreenSizeY() return 865 end")
    rt.execute(tab_block.group(0).replace("local function tabPoint",
                                          "function tabPoint", 1))
    rt.execute("""
        ITBUiButtons = { liveByKey = function(key)
            asked = key
            return { cx = 111, cy = 316 }
        end }
        gx, gy = tabPoint(1)
    """)
    check("and it asks the game for the rect before working anything out",
          str(rt.eval("asked")) == "upgrade_tab1"
          and int(rt.eval("gx")) == 111,
          "Buttons['upgrade_tab1'] is computed by images.lua at the real "
          "window size, which the mech screen already trusts")

print()
if failures:
    print("geometry_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("geometry_test: ok")
