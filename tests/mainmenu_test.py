#!/usr/bin/env python3
"""
2.13.28: the main menu holds two anchors at once.

    "in the main screen I pressed on profile but the mod content opened"

His 15:43 log, three times over:

    15:42:58  click requested at render (301,681) of 1536x865
    15:42:59  LoaderUi: window "Mod Content" ... 8 pressable widget(s)
    15:43:00  MainMenu: Profile click ... left the main menu

The Mod Loader's own source says why. modui/modcontent.lua:70:

    local btn = MainMenuButton("short"):pospx(0, ScreenSizeY() - 186)

and ui/widgets/mainmenubutton.lua gives "short" 345 by 40, "long" 412 by
40 (its comment says "-- profile") and "tiny" 300 by 30 ("-- achievements
and statistics"). So on an 865-tall render the loader's button covers
x 0 to 345, y 679 to 719, and the click at (301,681) is two pixels inside
it. The loader pins its own button to the bottom of the window, one slot
above the game's Profile button; that only lines up at every resolution
if the game's bottom-left stack is pinned to the bottom as well.

The five rows above are NOT, and the same log proves it: the click at
render (301,359) raised NewGame_Confirm_Title - "You currently have a
game in progress" - at that same 1536 x 865.

So this suite holds both halves: the five rows stay where they are, and
the four below them follow the bottom edge.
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


with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
CONVERSIONS = re.search(
    r"local MEASURED_PER_RENDER.*?function ITBSpeech\.combatPoint.*?\nend\n",
    init, re.S)
if CONVERSIONS is None:
    print("mainmenu_test: FAIL - init.lua no longer holds the conversions")
    sys.exit(1)

# The stop table and the aim, lifted from the shipped module.
with open(os.path.join(SCRIPTS, "mainmenu.lua"), encoding="utf-8") as h:
    menu = h.read()
ITEMS = re.search(r"local ITEMS = \{.*?\n\}\n", menu, re.S)
POINT = re.search(r"local function pointFor\(it\).*?\nend\n", menu, re.S)
if ITEMS is None or POINT is None:
    print("mainmenu_test: FAIL - mainmenu.lua no longer holds these")
    sys.exit(1)


def rig(W, H):
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("ITBSpeech = {}")
    rt.execute("ITBMainMenu = {}")
    rt.execute("function ScreenSizeX() return %d end" % W)
    rt.execute("function ScreenSizeY() return %d end" % H)
    rt.execute(CONVERSIONS.group(0))
    # ITBAim.convert is one line over the conversions; the shipped file is
    # loaded rather than restated.
    with open(os.path.join(SCRIPTS, "aim.lua"), encoding="utf-8") as h:
        src = h.read()
    conv = re.search(r"function A\.convert\(sx, sy, family\).*?\nend\n",
                     src, re.S)
    rt.execute("ITBAim = { }")
    rt.execute("A = ITBAim")
    rt.execute(conv.group(0))
    rt.execute(ITEMS.group(0).replace("local ITEMS", "ITEMS", 1))
    rt.execute(POINT.group(0).replace("local function pointFor",
                                      "function pointFor", 1))
    return rt


def aim(rt, index):
    rt.execute("x, y, why = pointFor(ITEMS[%d])" % index)
    return float(rt.eval("x")), float(rt.eval("y")), str(rt.eval("why"))


def names(rt):
    out = []
    i = 1
    while True:
        rt.execute("n = ITEMS[%d] and ITEMS[%d].name or nil" % (i, i))
        v = rt.eval("n")
        if v is None:
            return out
        out.append(str(v))
        i += 1


print(__doc__.strip().splitlines()[0])
print()

# The Mod Loader's own geometry, from its source.
def loader_button(H):
    return (0, H - 186, 345, 40)


def long_button(y):                     # profile
    return (0, y, 412, 40)


def inside(rect, pt):
    return (rect[0] <= pt[0] <= rect[0] + rect[2]
            and rect[1] <= pt[1] <= rect[1] + rect[3])


HIS = rig(1280, 721)
THEIRS = rig(1536, 865)
TALL = rig(1920, 1081)
LABELS = names(HIS)
check("the menu still has its nine stops",
      len(LABELS) == 9, "%d: %s" % (len(LABELS), ", ".join(LABELS)))

ROWS = [i + 1 for i, n in enumerate(LABELS)
        if n in ("Continue, resume your game", "New Game", "Options",
                 "Credits", "Quit")]
LOWER = [i + 1 for i, n in enumerate(LABELS)
         if n in ("Mod content", "Profile", "Achievements", "Statistics")]
check("five rows and four below them",
      len(ROWS) == 5 and len(LOWER) == 4,
      "%s and %s" % (ROWS, LOWER))

# -- nothing that works moves ---------------------------------------------
#
# The five rows are centred and his own log proves the aim is right: the
# click at render (301,359) raised the New Game confirmation at 1536 x 865.
print()
for i in ROWS:
    a, b = aim(HIS, i), aim(THEIRS, i)
    HIS.execute("cx, cy = ITBSpeech.shotPoint(ITEMS[%d].sx, ITEMS[%d].sy)"
                % (i, i))
    want_his = (float(HIS.eval("cx")), float(HIS.eval("cy")))
    THEIRS.execute("cx, cy = ITBSpeech.shotPoint(ITEMS[%d].sx, ITEMS[%d].sy)"
                   % (i, i))
    want_theirs = (float(THEIRS.eval("cx")), float(THEIRS.eval("cy")))
    check("%s is untouched at both scalings" % LABELS[i - 1],
          abs(a[0] - want_his[0]) < 0.01 and abs(a[1] - want_his[1]) < 0.01
          and abs(b[0] - want_theirs[0]) < 0.01
          and abs(b[1] - want_theirs[1]) < 0.01,
          "(%.1f,%.1f) and (%.1f,%.1f)" % (a[0], a[1], b[0], b[1]))

new_game = aim(THEIRS, ROWS[1])
check("and New Game is still where his log had it working",
      abs(new_game[0] - 301) <= 1 and abs(new_game[1] - 359) <= 1,
      "(%.0f,%.0f) - the click at (301,359) raised NewGame_Confirm_Title"
      % (new_game[0], new_game[1]))

# -- the four below follow the bottom edge --------------------------------
print()
for i in LOWER:
    a = aim(HIS, i)
    HIS.execute("cx, cy = ITBSpeech.shotPoint(ITEMS[%d].sx, ITEMS[%d].sy)"
                % (i, i))
    want = (float(HIS.eval("cx")), float(HIS.eval("cy")))
    # Half a pixel in y: the centred conversion divides an odd 721 in two
    # and this one does not. Mod content comes from the loader's own rect,
    # which is two pixels off the measurement and better than it.
    tol = 3 if LABELS[i - 1] == "Mod content" else 0.6
    check("%s does not move at 150 per cent" % LABELS[i - 1],
          abs(a[0] - want[0]) <= 3 and abs(a[1] - want[1]) <= tol,
          "(%.1f,%.1f) against the old (%.1f,%.1f)"
          % (a[0], a[1], want[0], want[1]))

for rt, (W, H) in ((THEIRS, (1536, 865)), (TALL, (1920, 1081))):
    for i in LOWER:
        a = aim(rt, i)
        from_bottom = H - a[1]
        b = aim(HIS, i)
        check("%s keeps its distance from the bottom at %d x %d"
              % (LABELS[i - 1], W, H),
              abs(from_bottom - (721 - b[1])) < 0.6,
              "%.0f up from the bottom against %.0f at 150 per cent"
              % (from_bottom, 721 - b[1]))

# -- and the collision his log caught is gone -----------------------------
print()
for rt, (W, H) in ((HIS, (1280, 721)), (THEIRS, (1536, 865)),
                   (TALL, (1920, 1081))):
    modc = aim(rt, LOWER[0])
    prof = aim(rt, LOWER[1])
    btn = loader_button(H)
    check("Mod content lands on the loader's own button at %d x %d" % (W, H),
          inside(btn, modc),
          "(%.0f,%.0f) against a rect at (%d,%d) %dx%d"
          % (modc[0], modc[1], btn[0], btn[1], btn[2], btn[3]))
    check("and Profile is clear of it at %d x %d" % (W, H),
          not inside(btn, prof),
          "(%.0f,%.0f) is inside the loader's button, which is what opened "
          "the Mod Content window three times in his log"
          % (prof[0], prof[1]))
    # 412 wide at x 0, per the loader's own MainMenuButton("long"). A
    # centred x is 493 at 1920 x 1081, which is off the end of it - which
    # is why both axes of this family are pinned.
    check("while Profile is still on a 412-wide Profile button at %d x %d"
          % (W, H),
          inside(long_button(prof[1] - 20), prof),
          "(%.0f,%.0f)" % (prof[0], prof[1]))
    check("and so are Achievements and Statistics, 300 wide, at %d x %d"
          % (W, H),
          all(aim(rt, i)[0] <= 300 for i in LOWER[2:]),
          "x %s against a button 300 wide at x 0"
          % [round(aim(rt, i)[0]) for i in LOWER[2:]])

# The centred answer, which is what 2.13.27 used, must be shown to fail -
# otherwise this suite would pass with the bug still in.
THEIRS.execute("bx, by = ITBSpeech.shotPoint(ITEMS[%d].sx, ITEMS[%d].sy)"
               % (LOWER[1], LOWER[1]))
old = (float(THEIRS.eval("bx")), float(THEIRS.eval("by")))
check("the centred answer for Profile is the one that hit Mod Content",
      inside(loader_button(865), old),
      "(%.0f,%.0f) - his log clicked (301,681)" % old)

# -- Mod Content is pressed as the loader's own button --------------------
print()
check("Mod content is aimed from the loader's rect, not a measurement",
      "loader's own button rect" in aim(THEIRS, LOWER[0])[2],
      aim(THEIRS, LOWER[0])[2])
check("and the click still delegates to the loader's own press",
      "ITBModContent.open()" in menu,
      "the measured click was never the way to press that button")
check("the main menu registers with the probe",
      "ITBAim.register(" in menu and '"the main menu"' in menu,
      "nine stops and two anchors is exactly what the probe is for")

print()
if failures:
    print("mainmenu_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("mainmenu_test: ok")
