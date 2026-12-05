#!/usr/bin/env python3
"""
2.13.1: the hangar's Edit Squad and Randomize buttons.

    "the custom squad whcih is not working"

Picking Custom Squad works. His 20:35 log:

    click requested at render (877,152)
    new text burst of 1 strings: Edit Squad
    Slot 2, row 1 right click ... page 1 -> window CLOSED

The squad screen closed and the hangar grew an Edit Squad button, which is
how the mechs of a custom squad are chosen. The mod had no stop for it, so
there was no way to reach it. Randomize, beside Change Time Traveler, was
missing in the same way.

Asking the game where they are does not work. uiprobe in that same log
gets a rectangle for two of the six hangar buttons and (0,0) for the rest:

    hangar_squad    ... text="Change Squad"  rect=(702,608) 412x40
    hangar_start    ... text="Start"         rect=(872,620) 225x65
    hangar_recustom ... text="Edit Squad"    rect=(0,0) 412x40

So both were measured from his screenshot, and the measurement was checked
against a button already known to work.
"""
import os
import re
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


# The real conversion, lifted out of init.lua rather than faked.
#
# Until 2.13.22 these rigs stubbed shotPoint as the identity, so every
# position check in this file was really checking the offsets table and
# not the arithmetic that turns an offset into a click. That is how a
# conversion which only worked at his own Windows scaling passed sixteen
# suites for two months. The rigs now run the shipped function.
CONVERSION = re.compile(
    r"local MEASURED_PER_RENDER.*?function ITBSpeech\.measuredPoint.*?\nend\n",
    re.S)


def real_shot_point():
    with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
        src = h.read()
    m = CONVERSION.search(src)
    if m is None:
        raise SystemExit("init.lua no longer holds the conversion block")
    return m.group(0)


# Within a pixel or two of a point his logs prove works.
#
# 2.13.22 moved every position onto one conversion, and at his own
# Windows scaling the new arithmetic lands within a pixel of the old -
# 1004 where the log says 1005, 667 where it says 668. A click needs to
# be inside a button, not on a particular pixel of it: the Start button
# is 225 by 65 and Change Squad 412 by 40. Exact equality here would
# only pin the rounding, and it is the rounding that is allowed to move.
def near(got, want, tol=2):
    gx, gy = int(got["x"]), int(got["y"])
    return abs(gx - want[0]) <= tol and abs(gy - want[1]) <= tol


def near_pair(text, want, tol=2):
    try:
        gx, gy = [float(v) for v in str(text).split(",")]
    except ValueError:
        return False
    return abs(gx - want[0]) <= tol and abs(gy - want[1]) <= tol


def rig(visible_ids, W=1280, H=721):
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_VISIBLE"] = runtime.table_from(
        {i: True for i in visible_ids})
    # The render size: the game's window in its own pixels, which is the
    # screen divided by the player's Windows scaling.
    runtime.globals()["PY_W"] = W
    runtime.globals()["PY_H"] = H
    runtime.execute("""
        logs = {}
        spoken = {}
        clicks = {}
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function(t) spoken[#spoken + 1] = tostring(t) end,
            hover = function() end,
            click = function(x, y) clicks[#clicks + 1] = x .. "," .. y end,
        }
        ITBSpeech.sayf = function(f, ...)
            local ok, s = pcall(string.format, f, ...)
            spoken[#spoken + 1] = ok and s or tostring(f)
        end

        ITBScreenText = {
            prev = {},
            raw = function() return nil end,
            visible = function(id) return PY_VISIBLE[id] == true end,
            hush = function() end,
            quiet = function(f, ...) return f(...) end,
        }
        ITBBoard = {}
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
        --[[ The real one runs the work a moment later; here it runs at
             once, so a stop can be followed to what it says. --]]
        modApi.scheduleHook = function(self, ms, fn) fn() end
        modApi.hangar = { isWindowState = function() return true end }
        sdlext = { addPreKeyDownHook = function() end }
        SDLKeycodes = { ARROW_UP = 1, ARROW_DOWN = 2, ARROW_LEFT = 3,
            ARROW_RIGHT = 4, HOME = 5, END = 6, RETURN = 13, RETURN2 = 14,
            ESCAPE = 27 }

        -- His screen: 1280 by 721 render.
        function ScreenSizeX() return PY_W end
        function ScreenSizeY() return PY_H end

        GAME = nil
        Game = nil
    """)
    with open(os.path.join(SCRIPTS, "hangar.lua"), encoding="utf-8") as h:
        runtime.execute(real_shot_point())
        runtime.execute(h.read())
    return runtime


def labels(runtime):
    runtime.execute("""
        out = {}
        for _, it in ipairs(ITBHangar.itemsForTest()) do
            local ok, w = pcall(it.label)
            out[#out + 1] = (it.key or "-") .. ": " .. (ok and w or "?")
        end
    """)
    return [str(v) for v in runtime.eval("out").values()]


print("hangar_test: the buttons a custom squad needs")

# The module keeps items() local, so the suite needs a way in. If this is
# missing the rest cannot run, and that is worth saying plainly.
runtime = rig([])
has_hook = runtime.eval("type(ITBHangar.itemsForTest)") == "function"
check("the module exposes its stops to the suite", has_hook,
      "add ITBHangar.itemsForTest = items")
if not has_hook:
    print("hangar_test: FAIL (1)")
    sys.exit(1)

# -- 1. without a custom squad, neither button is offered ---------------
plain = labels(rig([]))
check("Edit Squad is not offered when the game is not drawing it",
      not any("recustom" in l for l in plain), str(plain))
check("nor Randomize", not any("randomPilot" in l for l in plain),
      str(plain))
check("and the stops that were always there still are",
      all(any(k in l for l in plain)
          for k in ("start", "squad", "traveler", "squadAch1", "back")),
      str(plain))

# -- 2. with a custom squad, Edit Squad appears -------------------------
custom = labels(rig(["Button_Hangar_Recustom"]))
check("Edit Squad is offered once the game draws it",
      any("recustom" in l for l in custom), str(custom))
check("and it says what it is for",
      any("choose the mechs" in l for l in custom), str(custom))

# -- 3. Randomize likewise ----------------------------------------------
both = labels(rig(["Button_Hangar_Recustom", "Button_Hangar_Random_Pilot"]))
check("Randomize is offered when drawn",
      any("randomPilot" in l for l in both), str(both))
check("both together give two more stops than the plain hangar",
      len(both) == len(plain) + 2,
      "plain %d, both %d" % (len(plain), len(both)))

# -- 4. Edit Squad sits where the screenshot put it ---------------------
# Measured from his screenshot: borders at y 616 and 720, centre 668, so
# 128 below the centre of a 1080-tall screen. The same reading of Change
# Squad gives 999 against an offset that has said 1000 since 1.57.0,
# which is what makes the measurement trustworthy.
runtime = rig(["Button_Hangar_Recustom"])
runtime.execute("""
    pt = ITBHangar.pointForTest("recustom")
    sq = ITBHangar.pointForTest("squad")
""")
pt_x = runtime.eval("pt.x")
pt_y = runtime.eval("pt.y")
sq_x = runtime.eval("sq.x")
sq_y = runtime.eval("sq.y")

check("Edit Squad shares the column of Change Squad",
      pt_x == sq_x, "edit %r, change %r" % (pt_x, sq_x))
check("and sits above it, as it does on screen",
      pt_y is not None and sq_y is not None and pt_y < sq_y,
      "edit y %r, change y %r" % (pt_y, sq_y))
check("Change Squad is still the point his log confirms works",
      abs(sq_x - 900) <= 2 and abs(sq_y - 668) <= 2,
      "(%r,%r) - the log says: squad click at render (900,668) WORKED"
      % (sq_x, sq_y))
check("Edit Squad lands inside the screen",
      pt_x is not None and 0 < pt_x < 1280 and 0 < pt_y < 721,
      "(%r,%r)" % (pt_x, pt_y))

# -- 5. the game decides whether the button is there --------------------
with open(os.path.join(SCRIPTS, "hangar.lua"), encoding="utf-8") as h:
    body = re.sub(r"--\[\[.*?--\]\]", "", h.read(), flags=re.S)
check("the stop is gated on the game drawing the button",
      'drawn("Button_Hangar_Recustom")' in body,
      "offering Edit Squad for a squad that is not custom would click "
      "nothing")

# -- Start stays at the top right ---------------------------------------
#
# 2.13.10. The game's Buttons table declares hangar_start at (872,620)
# 225x65, and 2.13.9 believed it. His 09:00 log:
#
#   09:00:41  click requested at render (985,653)
#   09:00:42  window [Hangar_Select] shown
#
# That is Change Squad, not Start. His screenshot shows START drawn
# across x 1405 to 1600 at the top of the screen, which is (1005,67).
runtime.execute("""
    Buttons = {
        hangar_start = {
            pos = { x = 872, y = 620 },
            hitstats = { w = 225, h = 65 },
        },
        hangar_squad = {
            pos = { x = 702, y = 608 },
            hitstats = { w = 412, h = 40 },
        },
    }
    startAt = ITBHangar.pointForTest("start")
    squadAt = ITBHangar.pointForTest("squad")
""")
start_pt = runtime.eval("startAt")
check("Start is at the top right, where the game draws it",
      near(start_pt, (1005, 67)),
      "%r - the declared rect would put it at (985,653), which opened "
      "the Change Squad window twice in his 09:00 log"
      % ((int(start_pt["x"]), int(start_pt["y"])),))
check("and the rect the game declares cannot move it",
      int(start_pt["y"]) < 300,
      "the Mod Loader says those entries are not kept up to date, and "
      "both of the two it holds are wrong")

squad_pt = runtime.eval("squadAt")
check("Change Squad keeps the point his log proves works",
      near(squad_pt, (900, 668)),
      "%r" % ((int(squad_pt["x"]), int(squad_pt["y"])),))

# -- The hangar says what it is holding ---------------------------------
#
# 2.13.11. His 09:20 log: Start with a random squad opened Difficulty
# Setup and was reported WORKED. Eleven minutes later, with a custom
# squad confirmed three-of-three, the same press did nothing twice, and
# his screenshot of that hangar has no mechs drawn in it at all.
runtime.execute("""
    modApi.hangar.getSelectedMechs = function()
        return { "PunchMech", "LaserMech", "ElectricMech" }
    end
    full = select(1, ITBHangar.heldMechsForTest())
    startFull = nil
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key == "start" then startFull = it.label() end
    end

    modApi.hangar.getSelectedMechs = function() return {} end
    none = select(1, ITBHangar.heldMechsForTest())
    startNone = nil
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key == "start" then startNone = it.label() end
    end
""")
check("a full hangar counts three mechs", int(runtime.eval("full")) == 3,
      repr(runtime.eval("full")))
check("and Start reads as Start", "begin the timeline" in
      str(runtime.eval("startFull")), repr(runtime.eval("startFull")))
check("an empty one counts none", int(runtime.eval("none")) == 0, "")
check("and Start says so instead of pretending",
      "no mechs" in str(runtime.eval("startNone"))
      and "not three" in str(runtime.eval("startNone")),
      "%r - he pressed a dead button twice with nothing to tell him why"
      % (str(runtime.eval("startNone")),))

# Nothing about this moves a single click position.
with open(os.path.join(SCRIPTS, "hangar.lua"), encoding="utf-8") as h:
    body = h.read()
check("Start is still clicked at the position his log proves works",
      "start      = {  546, -439 }" in body,
      "09:20:11 start click at render (1005,67) ... WORKED")

# -- The three pictures beside the medals -------------------------------
#
# 2.13.12. He asked whether they are achievements or the mechs he starts
# with. His 09:42 log has the game's own answer, drawn the moment the
# pointer reached one:
#
#   Ramming Speed | Kill an enemy 5 or more tiles away with a Dash Punch
#   | Note: Achievements earn you Coins to unlock new Mech Squads!
runtime.execute("""
    hovers = {}
    spoken = {}
    ITBSpeech.hover = function(x, y) hovers[#hovers + 1] = x .. "," .. y end
    ITBSpeech.say = function(t) spoken[#spoken + 1] = t end

    achStop = nil
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key == "squadAch2" then achStop = it end
    end

    --[[ The game draws the tooltip when the pointer gets there, which
         is what makes it new text. --]]
    ITBScreenText.prev = {}
    ITBSpeech.hover = function(x, y)
        hovers[#hovers + 1] = x .. "," .. y
        ITBScreenText.prev = {
            a = { text = "Ramming Speed", order = 1 },
            b = { text = "Kill an enemy 5 or more tiles away with a "
                  .. "Dash Punch", order = 2 },
            c = { text = "Note: Achievements earn you Coins to unlock "
                  .. "new Mech Squads!", order = 3 },
        }
    end
    ITBHangar.focusForTest(achStop)
""")
check("an achievement stop is hovered so the game will name it",
      str(runtime.eval("hovers")[1]) == "982,244",
      "%r - that is the middle of the three pictures"
      % (runtime.eval("hovers"),))
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("and what it says is the achievement, not just a number",
      "Ramming Speed" in said and "Dash Punch" in said, repr(said))

runtime.execute("""
    spoken = {}
    ITBHangar.focusForTest(achStop)
""")
again = " ".join(str(v) for v in runtime.eval("spoken").values())
check("the coins footnote is said once, not at every achievement",
      "earn you Coins" not in again,
      "%r - it hangs under all three of them" % (again,))

# And they are not clicked, because they are pictures.
with open(os.path.join(SCRIPTS, "hangar.lua"), encoding="utf-8") as h:
    body = h.read()
check("an achievement is never clicked",
      "noClick" in body,
      "two presses in his log clicked and reported NO visible effect")

# -- The Time Traveler's mech -------------------------------------------
#
# 2.13.13. "there is no way to change the mech that my pilot with start
# with". The game keeps it in the framed picture left of the portrait:
# x 280 to 357, y 767 to 860 in his screenshot, which is 77 by 93, and
# Buttons.hangar_travelmech is 50 by 65 render pixels - 75 by 97 at his
# scale.
runtime.execute("""
    travel = nil
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key == "travelMech" then travel = it end
    end
    at = travel and ITBHangar.pointFor("travelMech") or nil
""")
check("there is a stop for it now", runtime.eval("travel") is not None,
      "it did not exist, which is why there was no way to change it")
at = runtime.eval("at")
check("and it is on the picture beside the portrait",
      near(at, (211, 543)),
      "%r - client (318,813), the middle of that box"
      % ((int(at["x"]), int(at["y"])),))

runtime.execute("""
    hovers = {}
    spoken = {}
    ITBScreenText.prev = {}
    ITBSpeech.hover = function(x, y)
        hovers[#hovers + 1] = x .. "," .. y
        ITBScreenText.prev = { a = { text = "Combat Mech", order = 1 } }
    end
    ITBSpeech.say = function(t) spoken[#spoken + 1] = t end
    ITBHangar.focusForTest(travel)
""")
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("the game names the mech, the mod does not guess it",
      "Combat Mech" in said, repr(said))
check("and the stop says how to change it",
      "Enter to change" in said, repr(said))

# -- A press whose only answer is a picture -----------------------------
#
# 2.13.14. His 19:53 log: the stop is on the right button, because the
# game drew "Click to change starting Mech for the Time Traveler" when
# the pointer reached it - and then five presses in a row came back
# "had NO visible effect", which is this file's verify talking. For
# anything but Start and Back it decides by whether a window opened,
# and swapping that mech opens none.
runtime.execute("""
    reads = {}
    spoken = {}
    clicks = {}
    pic = { { avg = {70, 78, 66}, peak = {134, 146, 120} },
            { avg = {94, 86, 55}, peak = {176, 150, 92} } }
    nth = 0
    ITBSpeech.readColours = function(points, onDone)
        nth = nth + 1
        reads[#reads + 1] = points[1][1] .. "," .. points[1][2]
        onDone({ pic[nth] or pic[2] })
    end
    ITBSpeech.click = function(x, y) clicks[#clicks + 1] = x .. "," .. y end
    ITBSpeech.say = function(t) spoken[#spoken + 1] = t end
    ITBSpeech.hover = function(x, y) end

    travel = nil
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key == "travelMech" then travel = it end
    end
    ITBHangar.activateForTest(travel)
""")
reads = [str(v) for v in runtime.eval("reads").values()]
check("the picture is read before and after the press",
      len(reads) == 2 and reads[0] == "318,813",
      "%r - the box is x 280 to 357, y 767 to 860 on his screen"
      % (reads,))
clicks = [str(v) for v in runtime.eval("clicks").values()]
check("and the click still goes to the button",
      len(clicks) == 1 and near_pair(clicks[0], (211, 543)),
      repr(clicks))
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("a picture that changed is reported as a change",
      "starting mech changed" in said.lower(), repr(said))

# And one that did not.
runtime.execute("""
    spoken = {}
    nth = 0
    pic = { { avg = {70, 78, 66}, peak = {134, 146, 120} },
            { avg = {70, 78, 66}, peak = {134, 146, 120} } }
    ITBHangar.activateForTest(travel)
""")
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("and one that did not is reported as no change",
      "No change" in said and "changed." not in said, repr(said))
check("neither of them claims the press failed",
      "did not seem to work" not in said,
      "that sentence came from asking whether a window had opened")

# -- Naming the mech in the box -----------------------------------------
#
# 2.13.15. A colour cannot do this: matching that picture against the
# three in the squad panel, on his own screenshot where the answer was
# known to be the Combat Mech, picked the Artillery Mech. The picture's
# name can. ElectricMech's Image field is MechElec, and the MechElec
# animation is units/player/mech_electric.png.
runtime.execute("""
    ElectricMech = { Image = "MechElec" }
    MechElec = { Image = "units/player/mech_electric.png" }
    MechElec_ns = { Image = "units/player/mech_electric_ns.png" }
    paths = ITBHangar.spritePathsForTest("ElectricMech")
""")
paths = [str(v) for v in runtime.eval("paths").values()]
check("a mech's sprite files come from the game's own tables",
      paths == ["img/units/player/mech_electric.png",
                "img/units/player/mech_electric_ns.png"],
      "%r - the sprite and the small icon the game uses in a box"
      % (paths,))

runtime.execute("""
    missing = ITBHangar.spritePathsForTest("NoSuchMech")
    n = 0
    for _ in pairs(missing) do n = n + 1 end
""")
check("and a mech with no artwork gives nothing, not an error",
      int(runtime.eval("n")) == 0, "")

# The whole lookup. 2.13.18: the box is named from the game's own
# GetImage calls, because the scanner cannot see unit artwork at all -
# his 21:46 log says "no mech artwork has been seen drawn at all, of 54
# file(s) watched", fifteen times, across two squads.
runtime.execute("""
    ElectricMech = { Health = 3, Image = "MechElec" }
    PunchMech = { Health = 3, Image = "MechPunch" }
    MechPunch = { Image = "units/player/mech_punch.png" }
    TankMech = { Health = 3, Image = "MechTank" }
    MechTank = { Image = "units/player/mech_tank.png" }

    --[[ A vek: a pawn with artwork that is not a player mech. --]]
    Scorpion = { Health = 5, Image = "ScorpionAnim" }
    ScorpionAnim = { Image = "units/aliens/scorpion.png" }

    local WORDS = { ElectricMech = "Lightning Mech",
        PunchMech = "Combat Mech", TankMech = "Cannon Mech" }
    local wasRaw = ITBScreenText.raw
    ITBScreenText.raw = function(id)
        return WORDS[id] or (wasRaw and wasRaw(id)) or id
    end

    --[[ The list the Mod Loader has on a New Game. --]]
    modApi.hangar.getSelectedMechs = function() return {} end

    ITBHangar.hookMechImages()
    hookedVek = Scorpion.GetImage ~= nil

    --[[ One hangar frame: the platform draws the three, then the Time
         Traveler's box draws one of them again. The game asks each pawn
         for its own artwork, which is how the Mod Loader learns the
         squad (modui/hangar.lua 199). --]]
    function drawFrame(ids)
        ITBHangar.rollFrameForTest()
        for _, id in ipairs(ids) do
            local pawn = _G[id]
            drawn = pawn:GetImage()
        end
    end

    drawFrame({ "PunchMech", "TankMech", "ElectricMech", "TankMech" })
    ITBHangar.rollFrameForTest()
    inBox = ITBHangar.mechInTravelBox()
    squad = ITBHangar.drawnMechIds()
    squadCount = #squad
    held, heldNames = ITBHangar.heldMechsForTest()
    passedThrough = drawn
""")

check("only player mechs are listened to",
      runtime.eval("hookedVek") is False,
      "the veks have Health and an Image too, and the box can only "
      "hold a mech")
check("the mech drawn twice in a frame is the one in the box",
      str(runtime.eval("inBox")) == "Cannon Mech",
      "%r - the platform draws the three and the box draws one of them "
      "again" % (str(runtime.eval("inBox")),))
check("and the wrapper hands back what the game asked for",
      str(runtime.eval("passedThrough")) == "MechTank",
      "%r - a wrapper that swallows the answer stops a mech being drawn"
      % (str(runtime.eval("passedThrough")),))
check("the same calls give the squad the Mod Loader does not know",
      int(runtime.eval("squadCount")) == 3
      and int(runtime.eval("held")) == 3,
      "%r drawn, %r held - on a New Game its own list is empty"
      % (int(runtime.eval("squadCount")), runtime.eval("held")))

names = " ".join(str(v) for v in runtime.eval("heldNames").values())
check("and names them by the game's own words",
      "Combat Mech" in names and "Cannon Mech" in names
      and "Lightning Mech" in names, repr(names))

# Three drawn once each: the box is drawn some other way, and a coin
# toss between three mechs is worse than saying nothing.
runtime.execute("""
    drawFrame({ "PunchMech", "TankMech", "ElectricMech" })
    ITBHangar.rollFrameForTest()
    flat = ITBHangar.mechInTravelBox()
    logs = {}
    flatAgain = ITBHangar.mechInTravelBox()
    saidWhenUnsure = table.concat(logs, " | ")
""")
check("an even frame is not guessed at",
      runtime.eval("flat") is None,
      "a wrong name is worse than no name")
check("and the order it did draw is written to the log",
      "PunchMech" in str(runtime.eval("saidWhenUnsure"))
      and "unnamed" in str(runtime.eval("saidWhenUnsure")),
      repr(str(runtime.eval("saidWhenUnsure"))))

# The loader's own list still wins when it has one.
runtime.execute("""
    modApi.hangar.getSelectedMechs = function()
        return { "ElectricMech", "PunchMech", "TankMech" }
    end
    heldFromLoader, loaderNames = ITBHangar.heldMechsForTest()
""")
check("the Mod Loader's list is still preferred when it has one",
      int(runtime.eval("heldFromLoader")) == 3,
      "the fallback must not take over a screen that already works")

# Giving the wrapper back.
runtime.execute("""
    ITBHangar.unhookMechImages()
    stillOurs = ITBHangar.drawnMechIds()
    stillCount = #stillOurs
    plainImage = PunchMech:GetImage()
""")
check("the wrapper is given back when the hangar closes",
      int(runtime.eval("stillCount")) == 0
      and str(runtime.eval("plainImage")) == "MechPunch",
      "nothing of the mod should stand between the game and its "
      "artwork during a mission")

# -- the same screen at another Windows scaling -------------------------
#
# 2.13.22, and this is the test that was missing.
#
#     "in audio games, players said the mod is not working although they
#      have resolution 1920,1080. I checked the difference with my
#      version, I found that the difference in scale: I have it at 150%
#      and they have it at 125%."
#
# Same monitor, same 1920 by 1080, different Windows scaling, so the game
# renders 1536 x 865 instead of 1280 x 721. His 5 Dec log at 125 per
# cent:
#
#     13:10:51  click requested at render (1205,81) of 1536x865
#     13:10:52  start click ... had NO visible effect
#
# The game lays its interface out at fixed pixel offsets from the centre
# of whatever window it has - every one of the 55 screen-size terms in
# the game's own scripts/images.lua is ScreenSize/2 plus or minus a
# constant, with no proportional term anywhere in the file - so a stop
# must keep its DISTANCE from the centre when the render size changes,
# not its fraction of the screen.
SIZES = [(1280, 721), (1536, 865), (1024, 577)]
KEYS = ["start", "squad", "recustom", "travelMech", "park",
        "squadAch1", "squadAch2", "squadAch3"]

offsets = {}
for (W, H) in SIZES:
    rt = rig([], W, H)
    rt.execute("""
        out = {}
        for _, k in ipairs(PY_KEYS) do
            local p = ITBHangar.pointForTest(k)
            out[k] = (p.x - ScreenSizeX() / 2) .. "," ..
                     (p.y - ScreenSizeY() / 2)
        end
    """.replace("PY_KEYS", "{" + ",".join('"%s"' % k for k in KEYS) + "}"))
    got = rt.eval("out")
    offsets[(W, H)] = {k: str(got[k]) for k in KEYS}

base = offsets[(1280, 721)]
same = all(offsets[sz][k] == base[k] for sz in SIZES for k in KEYS)
check("every stop keeps its distance from the centre at any render size",
      same,
      "\n        ".join("%dx%d %s" % (w, h, offsets[(w, h)]["start"])
                        for (w, h) in SIZES))

rt = rig([], 1536, 865)
rt.execute("""
    startAt = ITBHangar.pointForTest("start")
    squadAt = ITBHangar.pointForTest("squad")
""")
start125 = rt.eval("startAt")
check("so at 125 per cent Start is no longer where 2.13.21 clicked",
      not near(start125, (1205, 81), 10),
      "(%d,%d) - that point missed the button in his log"
      % (int(start125["x"]), int(start125["y"])))
check("and it is the button's real place, the centre plus (365,-293)",
      near(start125, (768 + 365, 433 - 293), 3),
      "(%d,%d) - the same offset that works at 1280 x 721, where the "
      "log confirms (1005,67)"
      % (int(start125["x"]), int(start125["y"])))

squad125 = rt.eval("squadAt")
check("Change Squad likewise",
      near(squad125, (768 + 260, 433 + 307), 3),
      "(%d,%d)" % (int(squad125["x"]), int(squad125["y"])))

print()
if failures:
    print("hangar_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("hangar_test: ok")
