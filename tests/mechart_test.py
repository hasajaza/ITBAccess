#!/usr/bin/env python3
"""
2.13.17: the mech artwork lookup, run against the game's own scripts.

Two builds in a row named no mech in the Time Traveler's box and wrote
nothing to the log about why. Both looked for a mech's animation in _G:

    local anim = rawget(_G, "MechElec")     -- nil, every time

scripts/animations.lua line 24, before a single animation is defined:

    setfenv(1, ANIMS)

So MechElec at line 1296 is ANIMS.MechElec and nothing is in _G. The
pawn itself IS a global - ElectricMech.Image is "MechElec" - which is
why this looked right in a test with hand-written tables and found
nothing in the game.

This suite loads the real scripts/animations.lua and scripts/pawns.lua
and asks the mod's own lookup about them. A fake cannot catch this
class of mistake: the fake was the mistake.

The game's scripts are not part of the mod, so if they are not on this
machine the suite says so and stops rather than passing quietly.
"""
import os
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
GAME = os.path.join(os.path.dirname(os.path.dirname(HERE)), "gamesrc",
                    "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


print(__doc__.strip().splitlines()[0])
print()

if not os.path.isfile(os.path.join(GAME, "animations.lua")):
    print("mechart_test: SKIP - the game's own scripts are not here (%s)"
          % GAME)
    sys.exit(0)

runtime = lua51.LuaRuntime(unpack_returned_tuples=True)

# Everything animations.lua and pawns.lua reach for, and nothing else.
# CreateClass is the game's own, copied from scripts/global.lua 86.
runtime.execute("""
    logs = {}
    function LOG(s) logs[#logs + 1] = tostring(s) end
    function LOGF(fmt, ...)
        local ok, s = pcall(string.format, fmt, ...)
        logs[#logs + 1] = ok and s or tostring(fmt)
    end

    function CreateClass(newclass)
        local members = {}
        for i, v in pairs(newclass) do members[#members + 1] = i end
        for i = 1, #members do
            newclass["Get" .. members[i]] =
                function(self) return self[members[i]] end
        end
        newclass.new = function(self, o)
            o = o or {}
            setmetatable(o, self)
            self.__index = self
            return o
        end
        return newclass
    end

    function GetMechColorsInTexture() return 0 end
    LAYER_BACK, LAYER_FRONT, LAYER_SKY = 0, 1, 2
    LAYER_FLOOR, LAYER_LESS_BACK = 3, 4
    TEAM_PLAYER, TEAM_ENEMY, TEAM_NONE = 0, 1, 2
    IMPACT_METAL, IMPACT_FLESH, IMPACT_INSECT, IMPACT_BUILDING = 0, 1, 2, 3
    LEADER_NONE, LEADER_HEALTH, LEADER_ARMOR, LEADER_BOSS = 0, 1, 2, 3

    Pawn = { Health = 1, Image = "", MoveSpeed = 0 }
    CreateClass(Pawn)

    --[[ The game turns each pawn into a class as it is added, which is
         what lets later pawns be written as Jelly_Health1:new{...}. --]]
    function AddPawn(id)
        local p = rawget(_G, id)
        if type(p) == "table" and p.new == nil then CreateClass(p) end
    end
    function AddPawnName(...) end
    function LOGD(...) end
""")

for name in ("animations.lua", "pawns.lua"):
    path = os.path.join(GAME, name).replace("\\", "/")
    try:
        runtime.execute('dofile("%s")' % path)
        print("  ..   loaded the game's %s" % name)
    except Exception as exc:
        print("  FAIL could not load the game's %s: %s"
              % (name, str(exc).splitlines()[0]))
        failures.append("loading " + name)

print()

# The mod's own hangar module, with the handful of globals it calls out
# to. Nothing here touches the artwork lookup.
runtime.execute("""
    ITBSpeech = { say = function() end, sayf = function() end,
        hover = function() end, click = function() end,
        shotPoint = function(x, y) return x, y end }
    ITBScreenText = { prev = {}, raw = function() return nil end,
        visible = function() return false end, hush = function() end,
        quiet = function(f, ...) return f(...) end }
    ITBBoard = {}
    modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
    modApi.scheduleHook = function(self, ms, fn) fn() end
    modApi.hangar = { isWindowState = function() return false end,
        getSelectedMechs = function() return {} end }
    sdlext = { addPreKeyDownHook = function() end }
    SDLKeycodes = { ARROW_UP = 1, ARROW_DOWN = 2, ARROW_LEFT = 3,
        ARROW_RIGHT = 4, HOME = 5, END = 6, RETURN = 13, RETURN2 = 14,
        ESCAPE = 27 }
    function ScreenSizeX() return 1280 end
    function ScreenSizeY() return 721 end
    GAME, Game = nil, nil
""")
with open(os.path.join(SCRIPTS, "hangar.lua"), encoding="utf-8") as h:
    runtime.execute(h.read())

# -- Where the artwork actually is --------------------------------------
runtime.execute("""
    inAnims = ANIMS and ANIMS.MechElec and ANIMS.MechElec.Image or "-"
    inGlobals = rawget(_G, "MechElec") and "found" or "-"
    pawnImage = ElectricMech and ElectricMech.Image or "-"
    viaMod = ITBHangar.animationNamedForTest("MechElec")
    viaModImage = viaMod and viaMod.Image or "-"
""")

check("the game keeps its animations in ANIMS, not in _G",
      str(runtime.eval("inAnims")) == "units/player/mech_electric.png"
      and str(runtime.eval("inGlobals")) == "-",
      "ANIMS.MechElec is %r and rawget(_G, 'MechElec') is %r - this is "
      "the whole of what went wrong"
      % (str(runtime.eval("inAnims")), str(runtime.eval("inGlobals"))))
check("while the pawn itself is a global",
      str(runtime.eval("pawnImage")) == "MechElec",
      "which is why the chain looked complete")
check("and the mod now looks where the game put them",
      str(runtime.eval("viaModImage")) == "units/player/mech_electric.png",
      repr(str(runtime.eval("viaModImage"))))

# -- The two files of one real mech -------------------------------------
runtime.execute("""
    paths = ITBHangar.spritePathsForTest("ElectricMech")
""")
paths = [str(v) for v in runtime.eval("paths").values()]
check("a real mech's files come out of the game's real tables",
      paths == ["img/units/player/mech_electric.png",
                "img/units/player/mech_electric_ns.png"],
      "%r - the sprite and the icon a small box draws" % (paths,))

# -- The whole map ------------------------------------------------------
runtime.execute("""
    map = ITBHangar.buildMechPathsForTest()
    files, mechs, strays = 0, {}, {}
    for path, id in pairs(map) do
        files = files + 1
        mechs[id] = true
        if not string.find(path, "^img/units/player/") then
            strays[#strays + 1] = path
        end
    end
    mechCount = 0
    for _ in pairs(mechs) do mechCount = mechCount + 1 end

    --[[ Three the game really has, by the names it really uses. --]]
    electric = map["img/units/player/mech_electric.png"] or "-"
    punch = map["img/units/player/mech_punch.png"] or "-"
    tank = map["img/units/player/mech_tank.png"] or "-"
    strayCount = #strays
""")

files = int(runtime.eval("files"))
mech_count = int(runtime.eval("mechCount"))
check("every player mech in the game is in the map",
      mech_count >= 20 and files >= 25,
      "%d mech(es) over %d file(s) - the game ships well over twenty "
      "player mechs, so a handful would mean the scan is still missing "
      "most of them" % (mech_count, files))
check("each file points back at the mech that owns it",
      str(runtime.eval("electric")) == "ElectricMech"
      and str(runtime.eval("punch")) == "PunchMech"
      and str(runtime.eval("tank")) == "TankMech",
      "electric=%r punch=%r tank=%r"
      % (str(runtime.eval("electric")), str(runtime.eval("punch")),
         str(runtime.eval("tank"))))
check("and nothing but player artwork is in it",
      int(runtime.eval("strayCount")) == 0,
      "the veks have Health and an Image too, and the box can only "
      "hold a mech")

# -- The real pawns, drawn the way the hangar draws them --------------
#
# 2.13.18. The scanner cannot see unit artwork - his 21:46 log says so
# fifteen times over - so the box is named from the calls the game makes
# while drawing. These are the game's own pawn tables, asked for their
# own artwork, exactly as modui/hangar.lua 199 does it.
runtime.execute("""
    local WORDS = { ElectricMech = "Lightning Mech",
        PunchMech = "Combat Mech", TankMech = "Cannon Mech" }
    ITBScreenText.raw = function(id) return WORDS[id] or id end

    ITBHangar.hookMechImages()

    --[[ A Blitzkrieg hangar - Lightning Mech, Hook Mech, Boulder Mech,
         which the game calls ElectricMech, WallMech and RockartMech -
         where the platform draws the three and the Time Traveler's box
         draws the Lightning Mech again. --]]
    ITBHangar.rollFrameForTest()
    drew = {}
    for _, id in ipairs({ "ElectricMech", "WallMech", "RockartMech",
            "ElectricMech" }) do
        drew[#drew + 1] = _G[id]:GetImage()
    end
    ITBHangar.rollFrameForTest()

    inBox = ITBHangar.mechInTravelBox()
    squad = ITBHangar.drawnMechIds()
    squadCount = #squad
    firstImage = drew[1]
    vekTouched = Scorpion ~= nil and Scorpion.GetImage ~= nil

    ITBHangar.unhookMechImages()
    afterUnhook = _G["ElectricMech"]:GetImage()
""")

check("a real mech hands its own artwork name back through the wrapper",
      str(runtime.eval("firstImage")) == "MechElec"
      and str(runtime.eval("afterUnhook")) == "MechElec",
      "firstImage=%r afterUnhook=%r - a wrapper that swallows this "
      "stops a mech being drawn"
      % (str(runtime.eval("firstImage")),
         str(runtime.eval("afterUnhook"))))
check("the mech the hangar drew twice is named as the box's",
      str(runtime.eval("inBox")) == "Lightning Mech",
      repr(str(runtime.eval("inBox"))))
check("and the same frame gives the squad's three mechs",
      int(runtime.eval("squadCount")) == 3,
      "%d - what the Mod Loader cannot tell us on a New Game"
      % (int(runtime.eval("squadCount")),))
check("no vek is listened to, out of all the game's pawns",
      runtime.eval("vekTouched") is None
      or runtime.eval("vekTouched") is False,
      "the game ships hundreds of pawns; only mechs can be in the box")

# -- The artwork door -------------------------------------------------
#
# 2.13.19. His 22:05 log shows three pawn calls a frame and never a
# fourth, in every frame including the ones right after a press, so the
# box is not drawn by asking a pawn. A pawn only answers with the NAME
# of an animation; animations.lua line 16 is CreateClass(Animation),
# which gives every animation a GetImage of its own, and the icon
# variant is the one a small framed box would use.
runtime.execute("""
    --[[ Pristine: the icon gets GetImage from its class. --]]
    inheritedBefore = rawget(ANIMS.MechPunch_ns, "GetImage") ~= nil

    ITBHangar.hookMechImages()
    artNames = ITBHangar.buildArtNamesForTest()
    iconOwner = artNames["MechPunch_ns"] or "-"
    wrappedWhileUp = rawget(ANIMS.MechPunch_ns, "GetImage") ~= nil

    --[[ One frame: the squad's three pawns, then the box asking the
         icon for its artwork. --]]
    ITBHangar.rollFrameForTest()
    for _, id in ipairs({ "PunchMech", "TankMech", "ArtiMech" }) do
        local _ = _G[id]:GetImage()
    end
    artAnswer = ANIMS.MechPunch_ns:GetImage()
    ITBHangar.rollFrameForTest()

    boxFromIcon = ITBHangar.mechInTravelBox()

    ITBHangar.unhookMechImages()
    stillOurs = rawget(ANIMS.MechPunch_ns, "GetImage") ~= nil
    artAfter = ANIMS.MechPunch_ns:GetImage()
""")

check("the game's icon variants belong to the mechs that use them",
      str(runtime.eval("iconOwner")) == "PunchMech",
      "%r - MechPunch_ns is the Combat Mech's icon"
      % (str(runtime.eval("iconOwner")),))
check("an icon asked for while the hangar is up names the box",
      str(runtime.eval("boxFromIcon")) == "Combat Mech",
      "%r - the squad panel and the platform draw the sprite, not the "
      "icon" % (str(runtime.eval("boxFromIcon")),))
check("the artwork answers its real path through the wrapper",
      str(runtime.eval("artAnswer")) == "units/player/mech_punch_ns.png"
      and str(runtime.eval("artAfter"))
      == "units/player/mech_punch_ns.png",
      "during=%r after=%r"
      % (str(runtime.eval("artAnswer")), str(runtime.eval("artAfter"))))
check("and an inherited method is left inherited afterwards",
      runtime.eval("inheritedBefore") is False
      and runtime.eval("wrappedWhileUp") is True
      and runtime.eval("stillOurs") is False,
      "putting the class's own function onto the object would leave a "
      "copy behind that a later change to the class could not reach")

print()
if failures:
    print("mechart_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("mechart_test: ok")
