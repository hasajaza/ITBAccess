#!/usr/bin/env python3
"""
2.13.26: how the game anchors its interface, settled by running the game.

The display-scaling faults all had the same shape: a position that was
right at one render size and wrong at every other, with nothing in the mod
able to say which. The answer is not in any screenshot. It is in
scripts/images.lua, which recomputes the whole layout from ScreenSizeX()
and ScreenSizeY() every time the window changes.

So tools/anchors.py runs that file at five render sizes and classifies all
852 of its entries by how they MOVED - pinned, centred, pinned to the far
edge, or hung off the combat UI box. This suite holds the conclusions that
the mod now depends on, so that a future change to the families is a test
failure rather than a surprise in somebody's log.

It needs the game's own scripts next to the mod (ITB_GAMESRC, or
/home/claude/gamesrc) and skips without them.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))

GAME = os.environ.get("ITB_GAMESRC", "/home/claude/gamesrc")
if not os.path.isfile(os.path.join(GAME, "scripts", "images.lua")):
    print("anchors_test: skipped - the game's scripts are not here")
    sys.exit(0)

import anchors                                             # noqa: E402

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


print(__doc__.strip().splitlines()[0])
print()

table = anchors.main()

# -- the four families the mod converts through --------------------------
#
# Each of these is a position a fault was traced to, and each one is the
# reason its family exists at all.
EXPECTED = [
    # the mech screen: pinned sideways, centred downwards. The Health stat
    # stood on the Move button because of the first half of that.
    ("Buttons[upgrade_health]", "pinned", "centred",
     "health is reading 3 movement in stead of 3 health"),
    ("Buttons[upgrade_move]", "pinned", "centred", "the button beside it"),
    ("Boxes[upgrade_box]", "pinned", "centred", "the panel they sit in"),
    ("Buttons[upgrade_tab1]", "pinned", "centred", "the mech tabs"),
    # the combat box
    ("Buttons[done_testing]", "uibox", "uibox",
     "going to the test pressing j is not going out of the test"),
    ("Buttons[undo]", "uibox", "uibox", "UNDO MOVE"),
    ("Boxes[undo_turn_rect_touch]", "uibox", "uibox", "RESET TURN"),
    # centred, which is nearly everything and must stay that way
    ("Buttons[hangar_start]", "centred", "centred",
     "the Start button, which the game deliberately keeps centred"),
    ("Boxes[menu_squad_select]", "centred", "centred", "the squad window"),
    ("Location[mission_info_location]", "centred", "centred",
     "the mission briefing"),
    # the bottom and right edges. No stop in the mod is on one of these;
    # they are held here so that the next log missing by half a screen has
    # a named family to land in.
    ("Buttons[select_mission_store]", "centred", "right",
     "pinned to the bottom edge"),
    ("Location[island_warning_0]", "right", "pinned",
     "pinned to the right edge"),
]
for name, ax, ay, why in EXPECTED:
    e = table.get(name)
    if e is None:
        check("%s is in the game's layout" % name, False,
              "images.lua no longer declares it")
        continue
    check("%s is %s in x and %s in y" % (name, ax, ay),
          e["ax"] == ax and e["ay"] == ay,
          "the game now moves it %s / %s - %s" % (e["ax"], e["ay"], why))

# -- and the coincidence that hid all of it ------------------------------
#
# At 1280 x 721 a pinned element and a centred one cannot be told apart,
# because 960/1.5 = 640 = 1280/2 and 540/1.5 = 360 = 721/2. Every
# measurement in the mod was taken at that one size. This is the single
# fact behind two months of silent error, so it is stated as a test.
check("960 measured is the centre of a 1280-wide render either way",
      abs(960 / 1.5 - 1280 / 2) < 0.01,
      "if this ever fails the measurements have a new origin")
check("and 540 measured is the middle of a 721-tall one to half a pixel",
      abs(540 / 1.5 - 721 / 2) <= 0.5,
      "721 is an odd number of pixels, hence the half")

# -- the families are not an opinion -------------------------------------
#
# A relative offset - Rect2D(0,0,750,50) for the top bar, Point(-22,7) for
# a pool of acid - never moves at any size, and must not be mistaken for a
# position at the top left corner of the screen. Most of the file is of
# that kind, which is why the classification alone cannot tell the mod
# where to point and the chain in aim.lua asks the registry first.
relative = [v for v in table.values()
            if v["ax"] == "pinned" and v["ay"] == "pinned"]
moving = [v for v in table.values()
          if v["ax"] != "pinned" or v["ay"] != "pinned"]
check("most of the layout is offsets inside panels, not screen positions",
      len(relative) > len(moving),
      "%d that never move against %d that do" % (len(relative), len(moving)))
check("and the top bar's own box is one of them",
      table["Boxes[top_bar]"]["ax"] == "pinned"
      and table["Boxes[top_bar]"]["x"] == 0,
      "Rect2D(0,0,750,50): the C++ side places the bar, so his log had to "
      "say where it is - the core icon at render (506,14) on 1536 x 865")

print()
if failures:
    print("anchors_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("anchors_test: ok - %d element(s) classified" % len(table))
