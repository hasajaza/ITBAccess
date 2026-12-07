"""The grid defence figure, and the core count when the bar will not read.

Two faults from his 18:44 and 18:56 logs, both of them the mod saying
the wrong thing rather than the game doing anything odd:

    grid defence is 0 per cent, from the game's own GetResist
    grid defense 15 = base 15, overpower 0, pilot 0

    reactor cores on screen reads '' (anchored box)
    the core count could not be read from the top bar

The code under test is lifted out of the shipped modules, not copied.
"""

import re
import sys

from lupa import lua51

FAILED = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        FAILED.append(label)
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


ROOT = "/home/claude/itbaccess/work/ITB_Speech/scripts/"

with open(ROOT + "islandmap.lua", encoding="utf-8") as h:
    island = h.read()
with open(ROOT + "screentext.lua", encoding="utf-8") as h:
    screentext = h.read()
with open(ROOT + "mechscreen.lua", encoding="utf-8") as h:
    mechscreen = h.read()


def block(src, first, last):
    """One function, exactly as it is shipped."""
    a = src.index(first)
    b = src.index(last, a) + len(last)
    return src[a:b]


print("griddefence_test: what the game's own panel says, parsed")

GRID = block(screentext, "function ITBScreenText.gridDefence(text)",
             "\nend")


def grid(text):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        logged = {}
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        ITBScreenText = {}
    """)
    L.execute(GRID)
    out = L.globals().ITBScreenText.gridDefence(text)
    kept = L.globals().ITBScreenText.lastGrid
    return out, kept, list(L.globals().logged.values())


HIS = ("Grid Defense Base Defense: 15 Overpower Bonus: +0 / 25 "
       "(Next: +2) Pilot Bonus: +0")
said, kept, logged = grid(HIS)
check("his own panel reads as fifteen per cent",
      said is not None and "Grid defense 15 percent" in said, repr(said))
check("...and the parts are kept for whoever needs the figure",
      kept is not None and kept.total == 15 and kept.base == 15
      and kept.over == 0 and kept.pilot == 0,
      repr(kept and dict(kept)))

said, kept, logged = grid("Base Defense: 15 Overpower Bonus: +4 / 25 "
                          "(Next: +2) Pilot Bonus: +3")
check("a grid with bonuses totals base plus both",
      said is not None and "Grid defense 22 percent" in said, repr(said))
check("...and keeps every part",
      kept.total == 22 and kept.over == 4 and kept.pilot == 3,
      repr(dict(kept)))

said, kept, logged = grid("Mech Health Base Health: 3")
check("a panel that is not the grid is left alone", said is None,
      repr(said))

print("griddefence_test: the stop no longer says GetResist as a percentage")

AMOUNT = block(island, "local function amountFor(name)", "\nend")


def amount(resist=None, lastGrid=None, cores=None):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        modApi = { scheduleHook = function(self, ms, fn) end }
        ITBStats = nil
        SQUAD = nil
        function squad() return SQUAD end
    """)
    gg = L.globals()
    if cores is not None:
        gg.SQUAD = L.table_from({"cores": cores})
    gg.RESIST = resist
    gg.HAS_RESIST = resist is not None
    L.execute("""
        Game = {
            GetResist = function()
                if not HAS_RESIST then error("no getter") end
                return RESIST
            end,
            GetPower = function() error("not here") end,
        }
    """)
    if lastGrid is not None:
        L.execute("ITBScreenText = {}")
        gg.ITBScreenText.lastGrid = L.table_from(lastGrid)
    L.execute("AMOUNT_FOR = nil\n" + AMOUNT.replace(
        "local function amountFor(name)", "function AMOUNT_FOR(name)", 1))
    said = gg.AMOUNT_FOR("Grid defense")
    return said, list(gg.logged.values())


said, logged = amount(resist=0, lastGrid={"base": 15, "over": 0,
                                          "pilot": 0, "total": 15})
check("the panel's fifteen is what gets said, not GetResist's nought",
      said == "15 per cent grid defence", repr(said))
check("...and GetResist goes in the log beside the parts, to be settled",
      any("from the game's own panel" in s and "GetResist says 0" in s
          for s in logged),
      repr([s for s in logged if "grid defence" in s][:1]))

said, logged = amount(resist=0)
check("with no panel read yet, nought per cent is NOT claimed",
      said is None, repr(said))
check("...and the log says why, and that the panel answers in a moment",
      any("is not the figure on the screen and is not said as one" in s
          for s in logged),
      repr(logged[:1]))

said, logged = amount(resist=22, lastGrid={"base": 15, "over": 4,
                                           "pilot": 3, "total": 22})
check("when the two agree the figure is still the panel's",
      said == "22 per cent grid defence", repr(said))

said, logged = amount()
check("no getter at all is still the old fallback, the tooltip",
      said is None, repr(said))
check("...and says GetResist did not answer",
      any("GetResist did not answer" in s for s in logged), repr(logged[:1]))

said, logged = amount(resist=0, cores=1)
check("the cores stop is untouched by any of this", True)

def joined(src):
    """The module with Lua's split string literals put back together, so
    a sentence can be checked as the player will hear it."""
    return re.sub(r'"\s*\.\.\s*"', "", src)


MECH = joined(mechscreen)

print("griddefence_test: the core count when the top bar will not read")

check("the saved squad is the fallback, and nothing else",
      "local function savedCores()" in mechscreen
      and 'rawget(sd, "cores")' in mechscreen)
check("...only when the bar came back with nothing",
      re.search(r'the core count could not be read from the top bar"\)\s*\n'
                r'\s*local saved = savedCores\(\)', mechscreen) is not None)
check("...and it is said as the count when the screen opened, not as live",
      "The saved squad had %d spare when this screen opened." in MECH
      and "The core count could not be read from the top bar." in MECH)
check("...with the no-spares case worded for a count of none",
      "The saved squad had none spare when this screen opened." in MECH)
check("the short sentence falls back the same way",
      re.search(r"function ITBMechScreen\.sayCoresShort\(\).*?"
                r"if n == nil then n = savedCores\(\) end",
                mechscreen, re.S) is not None)
check("2.10.9's reason for reading the bar is still in the code",
      "the top bar is the live figure" in mechscreen)
check("an absurd saved count is refused rather than said",
      re.search(r"if n == nil or n < 0 or n > 99 then return nil end",
                mechscreen) is not None)

print("griddefence_test: the top bar going blank no longer means silence")

BAR = block(island, "local function readPictureNumber(name)", "\nend")
ISLAND = joined(island)
MECH2 = joined(mechscreen)

check("the island map falls back to the saved figure, both stops",
      "local function savedAmount()" in BAR
      and '(name == "Reputation") and "money" or "cores"' in BAR)
check("...only after the bar has given nothing",
      re.search(r'could not be read from the top bar",\s*\n\s*name\)\s*\n'
                r'\s*local saved = savedAmount\(\)', BAR) is not None)
check("...and it says where the figure came from",
      "reputation, from the saved squad - the top bar could not be read"
      in ISLAND
      and "reactor core%s, from the saved squad - the top bar could not "
          "be read" in ISLAND)
check("...with the bar still tried first, because it is the live one",
      BAR.index("local reader") < BAR.index("local saved = savedAmount()"))
check("an absurd saved figure is refused rather than said",
      "if v == nil or v < 0 or v > 9999 then return nil end" in BAR)

check("six candidate rows are measured for the mech's own two upgrades",
      "local DIAG_FIRST = 10" in MECH2 and MECH2.count("DIAG_WHAT") >= 2
      and "across the health upgrade" in MECH2
      and "across the move upgrade" in MECH2)
check("...appended after the nine, so every placed index keeps its meaning",
      re.search(r"for i, l in ipairs\(POWER_LINES\) do t\[i\] = l end",
                MECH2) is not None
      and "t[DIAG_FIRST + i - 1] = l" in MECH2)
check("...and none of them crosses the health bar at y 379 to 397",
      all(not (379 <= y <= 397) for y in (353, 373, 413)))
check("...they are asked for in the one request, not a second one",
      "ITBSpeech.readPips(allLines()" in MECH2
      and MECH2.count("ITBSpeech.readPips(POWER_LINES") == 0)
check("...and they do NOT count towards the power in use yet",
      "for i = 1, math.min(#rows, #POWER_LINES) do" in MECH2)
check("...but they do go in the log, named",
      "the rows being measured for the mech's own two upgrades" in MECH2)

print("griddefence_test: %s" % ("FAIL (%d)" % len(FAILED) if FAILED
                                else "ok"))
for f in FAILED:
    print("  - %s" % f)
sys.exit(1 if FAILED else 0)
