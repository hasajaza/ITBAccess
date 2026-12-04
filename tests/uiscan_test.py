#!/usr/bin/env python3
"""
2.13.16: the two things the Time Traveler's mech name rests on, pinned
against the real uiscan.lua rather than a fake of it.

His 21:02 log named no mech, and the reason was not in this module - the
hangar handed it an empty list. But fixing that put two new demands on
this module, and both of them could break a working screen if they were
written carelessly:

  * watchExtra used to call watchAll, which EMPTIES the watch list. The
    board watches the two teleport pads and the difficulty window
    watches its toggles; the hangar asking for mech sprites must not
    take those away. So watchExtra adds, and unwatch gives back.

  * U.seen keeps one position per image - the last one drawn. The hangar
    draws a mech on the platform and the same mech, for one of the
    three, in the Time Traveler's box, so whichever the engine draws
    second is the only one U.seen has. everyDrawnNear reads U.allSeen,
    which keeps every distinct position, and that is what makes the box
    findable at all.

The surfaces here are fakes, because there is no game to draw anything,
but the module under test is the real one and it is driven by its own
per-frame hook.
"""
import os
import sys

import lupa.lua51 as lua51

SCRIPTS = os.path.join(os.path.dirname(__file__), "..", "work",
                       "ITB_Speech", "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


def load():
    """The real module, with the game's drawing replaced by a script."""
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.execute("""
        logged = {}
        function LOG(line) logged[#logged + 1] = tostring(line) end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end

        --[[ Where each fake surface is this frame, and whether it is
             drawn at all: the test moves these about. --]]
        drawing = {}

        local frames = {}
        sdlext = {
            getSurface = function(arg)
                local path = arg.path
                local srf = { path = path, x = 0, y = 0 }
                function srf:wasDrawn()
                    local d = drawing[self.path]
                    if d == nil then return false end
                    self.x, self.y = d.x, d.y
                    return true
                end
                function srf:w() local d = drawing[self.path]
                    return d and d.w or 0 end
                function srf:h() local d = drawing[self.path]
                    return d and d.h or 0 end
                return srf
            end,
        }

        modApi = {
            events = {
                onFrameDrawStart = {
                    subscribe = function(self, fn)
                        frames[#frames + 1] = fn
                    end,
                },
            },
        }

        --[[ The paths this module would have taken from the archive -
             two interface images and the teleport pad, which WANTED
             names one file at a time. The mech sprite is deliberately
             NOT among them: img/units is left out of the tracked set on
             purpose, which is the whole reason watchExtra exists. --]]
        ITB_UI_PATHS = { "img/ui/hangar/one.png", "img/ui/hangar/two.png",
            "img/combat/tele_A.png" }

        function frame()
            for _, fn in ipairs(frames) do fn() end
        end
    """)
    path = os.path.join(SCRIPTS, "uiscan.lua")
    runtime.execute('ITBUiScan = dofile("%s")' % path.replace("\\", "/"))
    runtime.execute("ITBUiScan.install()")
    # Enough frames to build the two tracked surfaces and be ready.
    runtime.execute("for i = 1, 4 do frame() end")
    return runtime


print(__doc__.strip().splitlines()[0])
print()

runtime = load()

SPRITE = "img/units/player/mech_electric.png"
PAD = "img/combat/tele_A.png"

# -- Adding to the watch list, not replacing it -------------------------
runtime.execute("""
    ITBUiScan.watchAll({ "%s" })
    ITBUiScan.watchExtra({ "%s" })

    drawing = {
        ["%s"] = { x = 500, y = 300, w = 28, h = 28 },
        ["%s"] = { x = 180, y = 515, w = 50, h = 60 },
    }
    frame()

    padSeen = #ITBUiScan.positionsOf("%s")
    mechSeen = #ITBUiScan.positionsOf("%s")
""" % (PAD, SPRITE, PAD, SPRITE, PAD, SPRITE))

check("an image outside the tracked set can be watched",
      int(runtime.eval("mechSeen")) == 1,
      "img/units is not tracked, so the surface has to be built on "
      "demand - that is what the Time Traveler's box needs")
check("and the screen that was already watching keeps its image",
      int(runtime.eval("padSeen")) == 1,
      "watchExtra used to call watchAll, which empties the list: the "
      "board would have lost the teleport pads to the hangar")

# -- Every position, not just the latest --------------------------------
#
# The platform draws the mech at one place and the box at another, in the
# same frame as far as this module can tell. U.seen keeps the second.
runtime.execute("""
    drawing = { ["%s"] = { x = 700, y = 200, w = 50, h = 60 } }
    frame()

    nearBox = ITBUiScan.everyDrawnNear(211, 543, 90, 30)
    nearBoxCount = #nearBox
    firstPath = nearBox[1] and nearBox[1].path or "-"

    lastOnly = ITBUiScan.drawnNear(211, 543, 90, 30)
    lastOnlyCount = #lastOnly
""" % (SPRITE,))

check("the box is found even when the platform drew it after",
      int(runtime.eval("nearBoxCount")) == 1
      and str(runtime.eval("firstPath")) == SPRITE,
      "%r position(s) near the box" % (int(runtime.eval("nearBoxCount")),))
check("which drawnNear on its own cannot do",
      int(runtime.eval("lastOnlyCount")) == 0,
      "it keeps one position per image, and here that is the platform's "
      "- this is the reason everyDrawnNear exists, not a fault in it")

# -- Giving the images back ---------------------------------------------
runtime.execute("""
    ITBUiScan.unwatch({ "%s" })
    drawing = {
        ["%s"] = { x = 500, y = 300, w = 28, h = 28 },
        ["%s"] = { x = 180, y = 515, w = 50, h = 60 },
    }
    frame()
    afterMech = #ITBUiScan.positionsOf("%s")
    afterPad = #ITBUiScan.positionsOf("%s")
""" % (SPRITE, PAD, SPRITE, SPRITE, PAD))

check("an image given back is no longer watched",
      int(runtime.eval("afterMech")) == 0,
      "sixty sprites checked every frame of a mission is the lag this "
      "module was written to avoid")
check("and giving one back leaves the others alone",
      int(runtime.eval("afterPad")) == 1,
      "%r - the pad was never the hangar's to release"
      % (int(runtime.eval("afterPad")),))

print()
if failures:
    print("uiscan_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("uiscan_test: ok")
