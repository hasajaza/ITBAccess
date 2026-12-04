#!/usr/bin/env python3
"""
2.12.1: the aim preview, for weapons whose effects are not all damage.

    "and this fix will work for all weapons ?"

2.12.0 did not, in two ways, and these drive the real previewText over
both.

A SpaceDamage carries fourteen fields and the walk read eight. An effect
living in one of the other six was dropped whenever the same shot also did
something readable. Five are now read, each grounded in where the game
sets it - sPawn (weapons_ranged.lua:143, weapons_support.lua:638), sItem
(weapons_snow.lua:178), iCrack (advanced/ae_weapons.lua:818), iInjure
(advanced/ae_weapons_base.lua:9), bEvacuate (missions/missions.lua:1072).
iPawnTeam is left alone because nothing in the game sets it, so there is
no use of it to read the meaning off.

And a teleport or a leap is none of the fourteen, so its only trace is an
entry with nothing in it, on the mech's own tile among others. 2.12.0
caught that only while the whole list was empty, so a weapon that leaps
AND damages said nothing about the leap - weapons_brute.lua:130 is a
charge that does both, weapons_prime.lua:607 punches then leaps.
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


PRELUDE = """
    logs = {}
    function LOGF(fmt, ...)
        local ok, s = pcall(string.format, fmt, ...)
        logs[#logs + 1] = ok and s or tostring(fmt)
    end
    function LOG(s) logs[#logs + 1] = tostring(s) end

    local TEXT = {
        Science_Swap_Description = "Swap places with a nearby tile.",
        Wall = "Boulder",
    }
    ITBSpeech = {
        say = function() end, sayf = function() end,
        shotPoint = function(x, y) return x, y end,
        hover = function() end, click = function() end,
    }
    ITBScreenText = {
        prev = {}, raw = function(i) return TEXT[i] end,
        visible = function() return false end, hush = function() end,
        quiet = function(f, ...) return f(...) end,
    }
    modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
    modApi.scheduleHook = function() end
    sdlext = { addPreKeyDownHook = function() end }
    SDLKeycodes = {}

    EFFECT_CREATE = 1
    EFFECT_REMOVE = 2
    TERRAIN_ROAD = 0
    TERRAIN_WATER = 2
    TERRAIN_MOUNTAIN = 4

    Board = {
        GetTerrain = function(self, p) return 0 end,
        GetPawn = function() return nil end,
        IsFire = function() return false end,
        IsSmoke = function() return false end,
        IsValid = function() return true end,
        IsBlocked = function() return false end,
    }
    Freeze_Mine = { Tooltip = "freeze_mine" }
    TILE_TOOLTIPS = {
        freeze_mine = { "Freeze Mine",
            "Any unit that stops on this space will be Frozen." },
    }
    function Point(x, y) return { x = x, y = y } end

    origin = { x = 6, y = 3 }
    target = { x = 5, y = 3 }
    fakePawn = {
        GetPoweredWeapons = function() return { "Science_Swap_A" } end,
        GetSpace = function() return origin end,
    }

    function sdList(items)
        return {
            size = function(self) return #items end,
            index = function(self, i) return items[i] end,
        }
    end
    function skillFrom(items)
        return { GetSkillEffect = function(self, p1, p2)
            return { effect = sdList(items) }
        end }
    end
"""


def rig():
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(PRELUDE)
    for name in ("board.lua", "weapons.lua"):
        with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
            runtime.execute(h.read())
    runtime.execute("ITBWeapons.index = 1")
    return runtime


def preview(runtime, entries):
    runtime.globals()["PY_ENTRIES"] = runtime.table_from(
        [runtime.table_from(e) for e in entries])
    runtime.execute("""
        out = ITBWeapons.previewText(fakePawn, skillFrom(PY_ENTRIES),
            origin, target, false)
    """)
    return runtime.eval("out")


print("aimpreview_test: weapons whose effects are not all damage")

# -- the two naming routes ------------------------------------------------
runtime = rig()
check("a spawned pawn type is named from Pawn_Texts",
      runtime.eval('ITBBoard.typeName("Wall")') == "Boulder",
      repr(runtime.eval('ITBBoard.typeName("Wall")')))
check("an item is named from its tooltip, without the explanation",
      runtime.eval('ITBBoard.itemName("Freeze_Mine")') == "Freeze Mine",
      repr(runtime.eval('ITBBoard.itemName("Freeze_Mine")')))

# -- the five fields, each alongside readable damage ----------------------
# Alongside, because that is the case 2.12.0 dropped.
CASES = (
    ("a unit the shot puts on the board",
     {"loc": None, "iDamage": 1, "sPawn": "Wall"}, "puts Boulder on"),
    ("an item it leaves behind",
     {"loc": None, "iDamage": 1, "sItem": "Freeze_Mine"},
     "leaves Freeze Mine on"),
    ("ice it cracks",
     {"loc": None, "iDamage": 1, "iCrack": 1}, "cracks the ice at"),
    ("a pilot it injures",
     {"loc": None, "iDamage": 1, "iInjure": 1}, "injures the pilot at"),
    ("an injury it heals",
     {"loc": None, "iDamage": 0, "iInjure": 2}, "heals the injured pilot at"),
    ("a building it evacuates",
     {"loc": None, "iDamage": 1, "bEvacuate": True},
     "evacuates the building at"),
)

for label, entry, want in CASES:
    runtime = rig()
    runtime.execute("PY_LOC = target")
    e = dict(entry)
    e.pop("loc")
    runtime.globals()["PY_E"] = runtime.table_from(e)
    runtime.execute("""
        PY_E.loc = target
        out = ITBWeapons.previewText(fakePawn, skillFrom({ PY_E }),
            origin, target, false)
    """)
    said = runtime.eval("out")
    check(label + " is reported", said is not None and want in said,
          repr(said))

# -- the leap that rides along with damage --------------------------------
# The Teleporter's shape: one entry per end, nothing in either. Its own
# tile is origin.
runtime = rig()
said = preview(runtime, [
    {"loc": {"x": 6, "y": 3}, "iDamage": 0, "iTerrain": 10},
    {"loc": {"x": 5, "y": 3}, "iDamage": 0, "iTerrain": 10},
])
check("a weapon with no readable effect gives its own description",
      said is not None and "Swap places with a nearby tile" in said,
      repr(said))

runtime = rig()
said = preview(runtime, [
    {"loc": {"x": 6, "y": 3}, "iDamage": 0, "iTerrain": 10},
    {"loc": {"x": 5, "y": 3}, "iDamage": 2, "iTerrain": 10},
])
check("a weapon that damages AND moves the mech reports both",
      said is not None and "2 damage" in said
      and "Swap places with a nearby tile" in said,
      "%r - this is the charge case 2.12.0 dropped" % (said,))

# -- the guard against describing every weapon ---------------------------
# Only an empty entry on the mech's OWN tile means it moves. A plain shot
# must not gain a description line, or every aim grows one.
runtime = rig()
said = preview(runtime, [
    {"loc": {"x": 5, "y": 3}, "iDamage": 2, "iTerrain": 10},
])
check("a plain shot does not gain a description",
      said is not None and "2 damage" in said
      and "Swap places" not in said,
      "%r - the description would be on every weapon" % (said,))

# Damage to one's own tile is a readable effect, not a move.
runtime = rig()
said = preview(runtime, [
    {"loc": {"x": 6, "y": 3}, "iDamage": 3, "iTerrain": 10},
])
check("damage on the mech's own tile is not read as a move",
      said is not None and "3 damage" in said
      and "Swap places" not in said, repr(said))

# -- the terrain default stays filtered throughout -----------------------
runtime = rig()
said = preview(runtime, [
    {"loc": {"x": 5, "y": 3}, "iDamage": 1, "iTerrain": 10},
])
check("iTerrain 10 is still not announced as a terrain change",
      said is not None and "terrain" not in said.lower(), repr(said))

runtime = rig()
said = preview(runtime, [
    {"loc": {"x": 5, "y": 3}, "iDamage": 0, "iTerrain": 2},
])
check("a real terrain write still is",
      said is not None and "turns E3 to water" in said, repr(said))

# -- each new field is written down the first time it is seen ------------
runtime = rig()
runtime.execute("""
    PY_E = { loc = target, iDamage = 1, sPawn = "Wall" }
    out = ITBWeapons.previewText(fakePawn, skillFrom({ PY_E }),
        origin, target, false)
""")
logs = " | ".join(str(v) for v in runtime.eval("logs").values())
check("a field's first appearance is logged, as iTerrain taught",
      "carried sPawn = Wall" in logs, logs[-240:])

print()
if failures:
    print("aimpreview_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("aimpreview_test: ok")
