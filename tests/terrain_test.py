#!/usr/bin/env python3
"""
2.11.99: the ground a weapon changes, named once per tile.

    "what it means when saying: F4. Hornet. 1 of 2. flying. F4. Hornet.
     turns F4, F4, G4, G4 to terrain 10"

Three things were wrong in that one phrase.

"terrain 10" is terrainWord's last resort, for an id its eleven names do
not cover. The values live in the engine, not in any Lua file, so the
source cannot say whether 10 is a name missing from the list or a name on
the list the game does not define. The mod now sweeps _G for every
TERRAIN_ global and logs it with its value, which settles it in one run
instead of by guesswork - and meanwhile says "an unnamed terrain, id 10",
so it can never be mistaken for a terrain the mod understands.

"F4, F4, G4, G4" is two tiles named four times. A label was appended per
SpaceDamage, and a weapon writes several for one square - the mod loader's
addSafeDamage pushes up to three (modapi/skills.lua:100-131). And a single
groundTo was overwritten by whichever tile came last, so two tiles headed
for different terrain would both have been reported as going wherever the
last one went.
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


def rig(extra=""):
    """board.lua with the globals it needs. TERRAIN_ACID is left out on
    purpose: that is the shape his log shows, an id with no name."""
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.execute("""
        logs = {}
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function() end, sayf = function() end,
            shotPoint = function(x, y) return x, y end,
            hover = function() end, click = function() end,
        }
        ITBScreenText = {
            prev = {}, raw = function() return nil end,
            visible = function() return false end,
            hush = function() end,
            quiet = function(f, ...) return f(...) end,
        }
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
        modApi.scheduleHook = function() end
        sdlext = { addPreKeyDownHook = function() end }
        SDLKeycodes = {}

        TERRAIN_ROAD = 0
        TERRAIN_HOLE = 1
        TERRAIN_WATER = 2
        TERRAIN_ICE = 3
        TERRAIN_MOUNTAIN = 4
        TERRAIN_BUILDING = 5
        TERRAIN_FOREST = 6
        TERRAIN_SAND = 7
        TERRAIN_RUBBLE = 8
        TERRAIN_LAVA = 9
        TERRAIN_FIRE = 11
        TERRAIN_ACID = 12
    """ + extra)
    with open(os.path.join(SCRIPTS, "board.lua"), encoding="utf-8") as h:
        runtime.execute(h.read())
    return runtime


print("terrain_test: the ground a weapon changes")

# -- 1. a terrain the mod knows -----------------------------------------
runtime = rig()
check("a known terrain is named",
      runtime.eval('ITBBoard.terrainWord(2)') == "water",
      repr(runtime.eval('ITBBoard.terrainWord(2)')))

# -- 2. an id with no name ----------------------------------------------
said = runtime.eval("ITBBoard.terrainWord(10)")
check("an id with no name is not passed off as a terrain",
      said is not None and "unnamed" in said and "10" in said,
      "%r - 'terrain 10' sounded like a terrain called ten" % (said,))

# -- 3. the sweep writes down what the game actually has -----------------
logs = " | ".join(str(v) for v in runtime.eval("logs").values())
check("every terrain id the game defines is logged with its value",
      "TERRAIN_WATER=2 (water)" in logs and "TERRAIN_LAVA=9 (lava)" in logs,
      logs[-300:])
# -- 3b. every id the game defines has a word -----------------------------
# His 11:11 log ran the sweep for the first time and found eleven names for
# twelve ids: "TERRAIN_FIRE=11 (no word for it)". From 2.12.0 an unnamed id
# is treated as no change, so that one would have been silent rather than
# wrong - which is why the sweep exists.
check("no terrain the game defines is left without a word",
      "no word for it" not in logs,
      "an id with no word is reported as no change, so its weapon goes "
      "unmentioned: " + logs[-300:])
check("the id his log showed as unnamed now has one",
      runtime.eval("ITBBoard.terrainName(11)") == "fire tile",
      repr(runtime.eval("ITBBoard.terrainName(11)")))
check("and the acid pool is 12, not the 10 I guessed",
      runtime.eval("ITBBoard.terrainName(12)") == "acid pool"
      and runtime.eval("ITBBoard.terrainName(10)") is None)

# -- 4. a name the mod's own list does not carry is still reported -------
# The sweep reads _G, not a list of names I already know, so a terrain the
# mod has never heard of is logged rather than silently missing.
runtime = rig(extra="TERRAIN_SOMETHING_NEW = 42\n")
runtime.eval("ITBBoard.terrainWord(0)")
logs = " | ".join(str(v) for v in runtime.eval("logs").values())
check("a terrain name the mod does not know is found by the sweep",
      "TERRAIN_SOMETHING_NEW=42 (no word for it)" in logs, logs[-300:])

# -- 5. one entry per tile, grouped by where it is going -----------------
with open(os.path.join(SCRIPTS, "weapons.lua"), encoding="utf-8") as h:
    weapons = h.read()
body = re.sub(r"--\[\[.*?--\]\]", "", weapons, flags=re.S)

check("tiles are gathered in a set, so a tile cannot be named twice",
      "ground[to][label(loc)] = true" in body,
      "a list append would repeat a tile once per SpaceDamage")
check("the old appending collector is gone",
      "ground[#ground + 1] = label(loc)" not in body)
check("the single shared destination is gone",
      "groundTo" not in body,
      "one groundTo cannot describe two tiles going to different terrain")
check("each destination gets its own line",
      "for _, to in ipairs(destinations) do" in body
      and "ITBBoard.terrainWord(to)" in body, "")

# -- 6. an unnamed id is no change at all, not a terrain -----------------
# weapons_science.lua:248 - the Teleporter writes no iTerrain anywhere, yet
# every SpaceDamage in its effect list came back as 10. So 10 is what the
# field holds when a weapon leaves the ground alone.
runtime = rig()
check("an id the game never named has no terrain name",
      runtime.eval("ITBBoard.terrainName(10)") is None,
      repr(runtime.eval("ITBBoard.terrainName(10)")))
check("and a real one still has",
      runtime.eval("ITBBoard.terrainName(2)") == "water")
check("the preview asks for the name, not merely for a number",
      "ITBBoard.terrainName(sd.iTerrain) ~= nil" in body,
      "'sd.iTerrain >= 0' reported the default as a terrain change")
check("the old numeric gate is gone",
      "sd.iTerrain >= 0" not in body)

# -- 7. the weapon's own words when the effect list is empty -------------
# A teleport is not damage, a push, fire, smoke, acid, ice, a shield or a
# terrain write, so the SpaceDamage list says nothing about the one thing
# the Teleporter is for. Science_Swap_Description does.
runtime = rig()
with open(os.path.join(SCRIPTS, "weapons.lua"), encoding="utf-8") as h:
    runtime.execute("""
        Science_Swap_A = {}
        local raw = ITBScreenText.raw
        ITBScreenText.raw = function(id)
            local T = {
                Science_Swap_Description = "Swap places with a nearby tile.",
                Science_Swap_Upgrade1 = "+1 Range",
            }
            return T[id] or raw(id)
        end
    """)
    runtime.execute(h.read())
runtime.execute("""
    fake = { GetPoweredWeapons = function(self) return { "Science_Swap_A" } end }
    blurb = ITBWeapons.weaponBlurb(fake, 1)
""")
blurb = runtime.eval("blurb")
check("the weapon's own description is found, with its fitted upgrade",
      blurb == "Swap places with a nearby tile. +1 Range", repr(blurb))
check("the empty-effect branch falls back to it",
      "ITBWeapons.weaponBlurb(pawn," in body
      and '"no effect"' in body,
      "'no effect' was true of the list, not of the weapon")

# -- 8. the two guards that caught me writing this -----------------------
check("weaponBlurb does not name weaponsOf, declared later in the file",
      "weaponsOf(pawn)[index]" not in body,
      "a local used before its declaration is a nil global at run time, "
      "and silently so inside a pcall")
check("there is still exactly one describeWeapon, and it takes an id",
      body.count("function ITBWeapons.describeWeapon(") == 1
      and "function ITBWeapons.describeWeapon(id)" in body,
      "a second definition of the same name silently replaces the first")

print()
if failures:
    print("terrain_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("terrain_test: ok")
