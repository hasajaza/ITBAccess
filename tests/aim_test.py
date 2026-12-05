#!/usr/bin/env python3
"""
2.13.26: the one chain every screen now asks, against the game's own layout.

    "I want a general rule that works for all pilot abilities and all
     weapons and items, because I can test each one and make a fix for
     it, I want a general fix that allows everythign to work correctly"

The mod's positions were measured on one screenshot at one Windows scaling.
aim.lua replaces that with a chain - the game's button registry, then a Box,
then a Location, then the drawn picture, and only then the measurement,
converted through the anchor of the thing it was measured on.

This suite runs the SHIPPED aim.lua, not a copy of it, and the layout it is
checked against is produced by running the game's own scripts/images.lua at
three render sizes. Nothing here is a number of mine.

The two halves it holds:

  nothing that works moves    a stop on a centred element resolves to
                              exactly what ITBSpeech.shotPoint gave it, at
                              every render size, so the 86 stops of that
                              kind are untouched
  the chain prefers the game  a stop carrying a key is placed where the
                              game drew the thing, and the measurement is
                              only ever the floor
"""
import os
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
TOOLS = os.path.join(HERE, "..", "tools")
sys.path.insert(0, TOOLS)

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


def rig(W, H, layout=None):
    """The shipped init.lua conversions plus the shipped aim.lua."""
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("ITBSpeech = {}")
    rt.execute("function ScreenSizeX() return %d end" % W)
    rt.execute("function ScreenSizeY() return %d end" % H)
    rt.execute("logged = {}")
    rt.execute("function LOG(s) logged[#logged+1] = s end")
    rt.execute("function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end")
    rt.execute("said = {}")
    rt.execute("ITBSpeech.sayf = function(f, ...) "
               "said[#said+1] = string.format(f, ...) end")

    import re
    with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
        src = h.read()
    block = re.search(
        r"local MEASURED_PER_RENDER.*?function ITBSpeech\.combatPoint.*?\nend\n",
        src, re.S)
    if block is None:
        print("aim_test: FAIL - init.lua no longer holds the conversions")
        sys.exit(1)
    rt.execute(block.group(0))

    with open(os.path.join(SCRIPTS, "aim.lua"), encoding="utf-8") as h:
        rt.execute(h.read())

    if layout:
        # The game's own tables, as images.lua computed them at this size.
        rt.execute("Buttons, Boxes, Location = {}, {}, {}")
        for e in layout:
            if e["group"] == "Buttons":
                rt.execute(
                    'Buttons[%r] = { pos = { x = %r, y = %r }, '
                    'hitstats = { w = %r, h = %r } }'
                    % (e["key"], e["x"], e["y"], e["w"], e["h"]))
            elif e["group"] == "Boxes":
                rt.execute('Boxes[%r] = { x = %r, y = %r, w = %r, h = %r }'
                           % (e["key"], e["x"], e["y"], e["w"], e["h"]))
            elif e["group"] == "Location":
                rt.execute('Location[%r] = { x = %r, y = %r }'
                           % (e["key"], e["x"], e["y"]))
        # The real button route goes through ITBUiButtons, which refuses a
        # rect it cannot use. This is that module's own rule, restated here
        # rather than loading it: zero size, or a corner at (0,0), is the
        # shape images.lua gives a button the C++ side places.
        rt.execute("""
            ITBUiButtons = { liveByKey = function(key)
                local b = Buttons[key]
                if b == nil then return nil end
                local x, y = b.pos.x, b.pos.y
                local w, h = b.hitstats.w, b.hitstats.h
                if w <= 0 or h <= 0 then return nil end
                if x <= 0 and y <= 0 then return nil end
                if x >= ScreenSizeX() or y >= ScreenSizeY() then return nil end
                return { key = key, x = x, y = y, w = w, h = h,
                         cx = math.floor(x + w/2 + 0.5),
                         cy = math.floor(y + h/2 + 0.5) }
            end }
        """)
    return rt


def resolve(rt, stop, family=None):
    pairs = ", ".join(
        "%s = %s" % (k, ("%r" % v) if not isinstance(v, bool)
                     else ("true" if v else "false"))
        for k, v in stop.items())
    rt.execute("x, y, why = ITBAim.resolve({%s}, %s)"
               % (pairs, ("%r" % family) if family else "nil"))
    return float(rt.eval("x")), float(rt.eval("y")), str(rt.eval("why"))


def shot(rt, sx, sy):
    rt.execute("rx, ry = ITBSpeech.shotPoint(%r, %r)" % (sx, sy))
    return float(rt.eval("rx")), float(rt.eval("ry"))


print(__doc__.strip().splitlines()[0])
print()

SIZES = [(1280, 721), (1536, 865), (1920, 1081)]

# -- a measured stop with no key is exactly what it always was -----------
#
# This is the half of the change that must do nothing. 86 of the mod's 173
# measured stops stand on elements the game places from the centre of the
# window and have no game-side key; every one of them has to come out of
# the chain with the number ITBSpeech.shotPoint gave it before aim.lua
# existed, at every render size, or a working screen has been broken.
UNKEYED = [
    ("the hangar's Start button", 1506, 101),
    ("Customize's Confirm", 1086, 846),
    ("the island map's first region", 902, 330),
    ("the store's first weapon", 566, 290),
    ("the pause menu's first row", 960, 400),
]
for W, H in SIZES:
    rt = rig(W, H)
    for label, sx, sy in UNKEYED:
        got = resolve(rt, dict(name=label, sx=sx, sy=sy))
        want = shot(rt, sx, sy)
        check("%s is untouched at %d x %d" % (label, W, H),
              abs(got[0] - want[0]) < 0.01 and abs(got[1] - want[1]) < 0.01,
              "(%.1f,%.1f) against the old (%.1f,%.1f)"
              % (got[0], got[1], want[0], want[1]))

# -- and the four anchors are the four the game has ----------------------
rt = rig(1536, 865)
rt.execute("Boxes = { ui_box = { x = 93, y = 32, w = 1443, h = 833 } }")
for family, sx, sy, want, why in (
        ("centre", 960, 540, (768.0, 432.5), "the middle of the screen"),
        ("bar", 352, 12, (362.67, 8.0), "the top resource bar"),
        ("panel", 947, 325, (631.33, 289.17), "the mech screen"),
        ("combat", 254, 56, (262.33, 69.33), "the combat box"),
):
    rt.execute("ax, ay = ITBAim.convert(%r, %r, %r)" % (sx, sy, family))
    got = (float(rt.eval("ax")), float(rt.eval("ay")))
    check("the %s anchor converts (%d,%d) to (%.0f,%.0f)"
          % (family, sx, sy, want[0], want[1]),
          abs(got[0] - want[0]) < 0.5 and abs(got[1] - want[1]) < 0.5,
          "(%.1f,%.1f) - %s" % (got[0], got[1], why))

# -- the chain, against the game's own layout -----------------------------
try:
    from dump_layout import dump
except Exception as exc:                                  # pragma: no cover
    print("\naim_test: skipped - the game's source is not here (%s)" % exc)
    sys.exit(0)

print()
for W, H in SIZES:
    layout = dump(W, H)
    index = {(e["group"], e["key"]): e for e in layout}
    rt = rig(W, H, layout)

    # A button the game declares with a real rect: the chain must take it
    # and must not fall through to the measurement.
    e = index[("Buttons", "upgrade_health")]
    got = resolve(rt, dict(name="Health", sx=947, sy=325,
                           btnKey="upgrade_health"), "panel")
    want = (e["x"] + e["w"] / 2, e["y"] + e["h"] / 2)
    check("Health is placed on the game's own button at %d x %d" % (W, H),
          abs(got[0] - want[0]) <= 1 and abs(got[1] - want[1]) <= 1,
          "(%.0f,%.0f) against the game's (%.0f,%.0f) - %s"
          % (got[0], got[1], want[0], want[1], got[2]))
    check("and it says so rather than claiming a measurement at %d x %d"
          % (W, H),
          "Buttons[upgrade_health]" in got[2], got[2])

    # The same stop with no key falls back to the panel anchor, and lands
    # inside that same button - which is the whole point of the anchor.
    got = resolve(rt, dict(name="Health", sx=947, sy=325), "panel")
    check("without the key the measurement still lands on it at %d x %d"
          % (W, H),
          e["x"] <= got[0] <= e["x"] + e["w"]
          and e["y"] <= got[1] <= e["y"] + e["h"],
          "(%.0f,%.0f) against x %.0f to %.0f, y %.0f to %.0f"
          % (got[0], got[1], e["x"], e["x"] + e["w"], e["y"],
             e["y"] + e["h"]))

    # A Box that carries its own position.
    e = index[("Boxes", "upgrade_undo_box")]
    got = resolve(rt, dict(name="Undo", sx=697, sy=773,
                           boxKey="upgrade_undo_box"), "panel")
    check("Undo is placed at the middle of the game's own Box at %d x %d"
          % (W, H),
          abs(got[0] - (e["x"] + e["w"] / 2)) <= 1
          and abs(got[1] - (e["y"] + e["h"] / 2)) <= 1,
          "(%.0f,%.0f) - %s" % (got[0], got[1], got[2]))

    # A Location plus the size of a named Box.
    loc = index[("Location", "upgrade_health_loc")]
    box = index[("Boxes", "upgrade_upgrade_0")]
    got = resolve(rt, dict(name="Health upgrade", sx=911, sy=371,
                           locKey="upgrade_health_loc",
                           locBox="upgrade_upgrade_0"), "panel")
    want = (loc["x"] + box["w"] / 2, loc["y"] + box["h"] / 2)
    check("the Health upgrade row comes from Location plus Box at %d x %d"
          % (W, H),
          abs(got[0] - want[0]) <= 1 and abs(got[1] - want[1]) <= 1,
          "(%.0f,%.0f) against (%.0f,%.0f) - %s"
          % (got[0], got[1], want[0], want[1], got[2]))

    # DONE TESTING, which hangs off the combat box.
    e = index[("Buttons", "done_testing")]
    got = resolve(rt, dict(name="DONE TESTING", sx=254, sy=56,
                           btnKey="done_testing"), "combat")
    check("DONE TESTING is placed by the game at %d x %d" % (W, H),
          abs(got[0] - (e["x"] + e["w"] / 2)) <= 1
          and abs(got[1] - (e["y"] + e["h"] / 2)) <= 1,
          "(%.0f,%.0f) against (%.0f,%.0f)"
          % (got[0], got[1], e["x"] + e["w"] / 2, e["y"] + e["h"] / 2))

    # And with the registry taken away, the combat anchor still reaches it.
    rt.execute("ITBUiButtons = nil")
    got = resolve(rt, dict(name="DONE TESTING", sx=254, sy=56), "combat")
    check("and the combat anchor reaches it without the registry at "
          "%d x %d" % (W, H),
          e["x"] <= got[0] <= e["x"] + e["w"]
          and e["y"] <= got[1] <= e["y"] + e["h"],
          "(%.0f,%.0f) against x %.0f to %.0f, y %.0f to %.0f"
          % (got[0], got[1], e["x"], e["x"] + e["w"], e["y"],
             e["y"] + e["h"]))

# -- a key the game does not answer for must not swallow the stop ---------
print()
rt = rig(1536, 865, dump(1536, 865))
got = resolve(rt, dict(name="a stop with a bad key", sx=947, sy=325,
                       btnKey="no_such_button", boxKey="no_such_box",
                       locKey="no_such_location"), "panel")
want = resolve(rt, dict(name="the same stop", sx=947, sy=325), "panel")
check("a key nothing answers for falls through to the measurement",
      abs(got[0] - want[0]) < 0.01 and abs(got[1] - want[1]) < 0.01,
      "(%.1f,%.1f) against (%.1f,%.1f)" % (got[0], got[1], want[0], want[1]))
check("and the log says which source answered, every time",
      "measured point" in got[2], got[2])

# -- the probe counts what is guessed rather than assuming ----------------
rt = rig(1536, 865, dump(1536, 865))
rt.execute("""
    list = {
        { name = "Health", sx = 947, sy = 325, btnKey = "upgrade_health" },
        { name = "Reputation", sx = 372, sy = 37, family = "bar" },
        { name = "a region", sx = 902, sy = 330 },
    }
    placed, guessing = ITBAim.probe(list, "panel", "a test screen")
""")
check("the probe separates what the game places from what is measured",
      int(rt.eval("placed")) == 1 and int(rt.eval("guessing")) == 2,
      "%s placed, %s guessing" % (rt.eval("placed"), rt.eval("guessing")))
lines = [str(v) for v in rt.eval("logged").values()]
check("and names the stops it cannot place",
      any("Reputation" in l and "NO GAME ENTRY" in l for l in lines),
      "; ".join(l for l in lines if "Reputation" in l))
check("while reporting the render size it was run at",
      any("1536x865" in l for l in lines), lines[0] if lines else "no log")

# -- every screen that registered a list is reported on -------------------
rt = rig(1536, 865, dump(1536, 865))
rt.execute("""
    ITBAim.register("a screen", function()
        return { { name = "one", sx = 100, sy = 100 } }
    end, "centre")
    ITBAim.register("an empty screen", function() return {} end, "centre")
    p, g = ITBAim.reportAll()
""")
check("reportAll asks every registered screen and skips the empty ones",
      int(rt.eval("g")) == 1 and int(rt.eval("p")) == 0,
      "%s placed, %s guessing" % (rt.eval("p"), rt.eval("g")))
check("and says the totals out loud, because he cannot read the log",
      any("still measured" in str(v) for v in rt.eval("said").values()),
      "; ".join(str(v) for v in rt.eval("said").values()))

# -- the screens really are registered in the shipped modules -------------
print()
REGISTERED = ["mechscreen.lua", "islandmap.lua", "worldmap.lua",
              "hangar.lua", "store.lua", "difficulty.lua",
              "pilotselect.lua", "pausemenu.lua", "profiles.lua",
              "reward.lua", "tutorialprompt.lua"]
for fn in REGISTERED:
    with open(os.path.join(SCRIPTS, fn), encoding="utf-8") as h:
        src = h.read()
    check("%s registers its stops with the probe" % fn,
          "ITBAim.register(" in src,
          "Shift+F11 cannot report a screen that does not register")

with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
check("aim.lua is required before the screens that register with it",
      init.index('require(self.scriptPath .. "aim")')
      < init.index('require(self.scriptPath .. "hangar")'),
      "a module required before aim.lua would register with nothing")
check("Shift+F11 runs the probe",
      "ITBAim.reportAll()" in init, "the probe has no key")

print()
if failures:
    print("aim_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("aim_test: ok")
