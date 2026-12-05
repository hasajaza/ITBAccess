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

# 2.13.25: the block now runs to combatPoint, the last of the conversions,
# so the pinned ones are exercised here too and not stubbed.
block = re.search(
    r"local MEASURED_PER_RENDER.*?function ITBSpeech\.combatPoint.*?\nend\n",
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

# -- 2.13.25: pinned, not centred ---------------------------------------
#
#     "still many problems: reputations is not read, cores are not read,
#      15% on grid diffence is not read, on mech screen: health is
#      reading 3 movement in stead of 3 health, going to the test
#      pressing j is not going out of the test"
#
# Three separate screens, one cause. Some of the game's interface is
# pinned to an edge of the window rather than centred in it, and at
# 1280 x 721 - the render every measurement in this mod was taken on -
# the two answers are the SAME NUMBER:
#
#     960 / 1.5 = 640 = 1280 / 2        540 / 1.5 = 360 = 721 / 2
#
# which is why a centred conversion served the pinned elements for two
# months and failed the moment a player ran Windows at anything but 150
# per cent. This section pins both halves: no movement at his own size,
# and the right edge followed at every other size.


def bar(rt, sx, sy):
    rt.execute("rx, ry = ITBSpeech.barPoint(%r, %r)" % (sx, sy))
    return float(rt.eval("rx")), float(rt.eval("ry"))


def panel(rt, sx, sy):
    rt.execute("rx, ry = ITBSpeech.panelPoint(%r, %r)" % (sx, sy))
    return float(rt.eval("rx")), float(rt.eval("ry"))


# The top resource bar. images.lua:967 is Rect2D(0,0,750,50): it starts
# at the top of the window and is 50 render pixels tall whatever the
# window is. The mod's own readBoxNumber has agreed for two builds -
# BAR_BOTTOM is 60 render pixels - and his successful cores reading, on
# the mech screen at 1536 x 865, was taken at y 8:
#
#     OCR: game (501,8) 100x32  ink 9-63, icon ends 28 -> '0'
#
# while the island map asked the centred question for the same bar:
#
#     OCR: game (363,81) 112x32  ink -1--1 ... '' holds no figure
#
# 81 is 8 plus (865-721)/2.
BAR_BOXES = [
    ("reputation", 352, 12),
    ("cores", 560, 12),
    ("grid defence", 1262, 33),
]
for label, sx, sy in BAR_BOXES:
    a, b = bar(HIS, sx, sy), shot(HIS, sx, sy)
    check("the %s box does not move at 150 per cent" % label,
          abs(a[0] - b[0]) < 0.01 and abs(a[1] - b[1]) <= 0.5,
          "pinned (%.1f,%.1f) against centred (%.1f,%.1f)" % (a + b))

    p = bar(OTHER, sx, sy)
    check("and stays inside the bar at 125 per cent (%s)" % label,
          abs(p[1] - a[1]) < 0.01 and 0 <= p[1] < 50,
          "y %.1f, where the centred conversion gave %.1f and the bar "
          "ends at 50" % (p[1], shot(OTHER, sx, sy)[1]))

    check("while its x still follows the centre (%s)" % label,
          abs(p[0] - shot(OTHER, sx, sy)[0]) < 0.01,
          "the star icon's own drawn rect at that size is x 369, six to "
          "the right of the reputation box's 363")

# The mech screen. images.lua:1033:
#
#     local mech_loc   = 55 + (ScreenSizeY()-55)/2 - (370)/2 - 25
#     local mech_loc_x = math.min(12 + (ScreenSizeX() - 1024),45)
#
# so the panel is centred downwards and pinned sideways at 45 for every
# window 1057 wide or more. Buttons["upgrade_health"] is Rect2D(health_loc,
# Point(122,32)) and Buttons["upgrade_move"] the same box 169 to its
# right, which puts them, at 1536 x 865, at:
HEALTH = (547, 270, 122, 32)
MOVE = (716, 270, 122, 32)


def inside(rect, pt):
    return (rect[0] <= pt[0] <= rect[0] + rect[2]
            and rect[1] <= pt[1] <= rect[1] + rect[3])


STAT = {"Health": 947, "Move": 1197}
hp = panel(OTHER, STAT["Health"], 325)
mv = panel(OTHER, STAT["Move"], 325)
check("the Health stat stands on the Health button at 125 per cent",
      inside(HEALTH, hp),
      "(%.0f,%.0f) against x %d to %d" % (hp[0], hp[1], HEALTH[0],
                                          HEALTH[0] + HEALTH[2]))
check("and not on the Move button beside it",
      not inside(MOVE, hp),
      "which is where the centred conversion put it: %.0f is inside %d "
      "to %d, and the game drew the Move tooltip - 'health is reading 3 "
      "movement in stead of 3 health'"
      % (shot(OTHER, STAT["Health"], 325)[0], MOVE[0], MOVE[0] + MOVE[2]))
check("the Move stat stands on the Move button",
      inside(MOVE, mv),
      "(%.0f,%.0f) against x %d to %d" % (mv[0], mv[1], MOVE[0],
                                          MOVE[0] + MOVE[2]))

for label, sx, sy in (("Health", 947, 325), ("Move", 1197, 325),
                      ("Weapon 1", 910, 570), ("Install", 697, 690),
                      ("Test mech", 1180, 874)):
    a, b = panel(HIS, sx, sy), shot(HIS, sx, sy)
    check("%s does not move at 150 per cent" % label,
          abs(a[0] - b[0]) <= 0.5 and abs(a[1] - b[1]) < 0.01,
          "pinned (%.1f,%.1f) against centred (%.1f,%.1f)" % (a + b))

for (W, H) in ((1280, 721), (1536, 865), (1920, 1081)):
    rt = at(W, H)
    rt.execute("s = ITBSpeech.panelShift()")
    check("the panel does not shift sideways at %d x %d" % (W, H),
          abs(float(rt.eval("s"))) < 0.01,
          "mech_loc_x is clamped at 45 for every window 1057 or wider")
narrow = at(1024, 600)
narrow.execute("s = ITBSpeech.panelShift()")
check("and follows the game's own formula on a narrow window",
      abs(float(narrow.eval("s")) + 33) < 0.01,
      "math.min(12 + (1024-1024), 45) is 12, which is 33 left of 45")

# DONE TESTING. images.lua:729 hangs the button off the combat UI box,
# and UI_Box (line 638) is a box of base size for the board scale,
# centred in what is left over and clamped at zero:
#
#     Buttons["done_testing"] = Button(Rect2D(UI_Box.x+70, UI_Box.y+10,
#                                             250, 40), ...)
#     local UI_x = math.max(0, ScreenSizeX() - base_x)/2
#
# At board scale 2 the base is 1350 x 800.


def done_rect(W, H, base_x=1350, base_y=800):
    ux = max(0, W - base_x) / 2
    uy = max(0, H - base_y) / 2
    return (ux + 70, uy + 10, 250, 40)


for (W, H) in ((1280, 721), (1536, 865), (1920, 1081)):
    rect = done_rect(W, H)
    rt = at(W, H)
    rt.execute("rx, ry = ITBSpeech.pinnedPoint(254, 56, true, true)")
    measured = (float(rt.eval("rx")), float(rt.eval("ry")))
    want = (rect[0] + rect[2] / 2, rect[1] + rect[3] / 2)
    check("DONE TESTING's own middle is reachable at %d x %d" % (W, H),
          inside(rect, want), "%.0f,%.0f" % want)
    if (W, H) == (1280, 721):
        check("and the measurement lands on it at 150 per cent",
              inside(rect, measured),
              "(%.0f,%.0f) in a rect at (%.0f,%.0f) %dx%d - UI_Box clamps "
              "to (0,0) on this render, which is why the measured point "
              "was ever right" % (measured + rect))
    else:
        centred = shot(at(W, H), 254, 56)
        check("while the centred point misses it at %d x %d" % (W, H),
              not inside(rect, centred),
              "(%.0f,%.0f) against a rect at (%.0f,%.0f) %dx%d - nine "
              "presses in his 14:33 log went to (297,110) and stayed in "
              "the simulator" % (centred + rect))


# The combat furniture, through the box the game hangs it off. UI_Box is
# read from Boxes["ui_box"], so a player on a larger board scale is
# followed without a second table of numbers here.
COMBAT = [
    ("DONE TESTING", 254, 56, done_rect),
    # Location["undo_turn"] = Location["combat_morale_bar"] + (387,-5),
    # and combat_morale_bar is UI_Box + (65,15), so UNDO MOVE is at
    # UI_Box + (452,10), 140 x 40 (images.lua 968-974).
    ("UNDO MOVE", 758, 44,
     lambda W, H: (max(0, W - 1350) / 2 + 452,
                   max(0, H - 800) / 2 + 10, 140, 40)),
]
for label, sx, sy, rect_at in COMBAT:
    for (W, H) in ((1280, 721), (1536, 865), (1920, 1081)):
        rect = rect_at(W, H)
        rt = at(W, H)
        rt.execute("Boxes = { ui_box = { x = %r, y = %r } }"
                   % (max(0, W - 1350) / 2, max(0, H - 800) / 2))
        rt.execute("rx, ry = ITBSpeech.combatPoint(%r, %r)" % (sx, sy))
        got = (float(rt.eval("rx")), float(rt.eval("ry")))
        check("%s is reached at %d x %d" % (label, W, H),
              inside(rect, got),
              "(%.0f,%.0f) against a rect at (%.0f,%.0f) %dx%d"
              % (got + rect))
        if (W, H) == (1280, 721):
            check("and %s does not move at 150 per cent" % label,
                  abs(got[0] - shot(rt, sx, sy)[0]) <= 0.5
                  and abs(got[1] - shot(rt, sx, sy)[1]) <= 0.5,
                  "UI_Box clamps to (0,0) on this render")
        else:
            check("while the centred point misses %s at %d x %d"
                  % (label, W, H),
                  not inside(rect, shot(rt, sx, sy)),
                  "(%.0f,%.0f)" % shot(rt, sx, sy))

print()
if failures:
    print("geometry_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("geometry_test: ok")
