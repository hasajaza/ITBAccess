"""Review buffers on the mech screen.

The whole of mechscreen.lua, weapons.lua and buffers.lua are loaded, and
the keys go through the hook the screen really installs. The three mechs are
from his logs: Ralph Karlsson at level 2 in the Combat Mech with the Titan
Fist, Gana unpowered in the Cannon Mech, and a mech with a passive.
"""
import os
import sys

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
FAILED = []


def read(name):
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
        return h.read()


def check(label, ok, detail=""):
    print("  %s %s%s" % ("ok  " if ok else "FAIL", label,
                         "" if ok else " - " + str(detail)))
    if not ok:
        FAILED.append(label)


WORLD = r"""
CLOCK = 100
os = { clock = function() CLOCK = CLOCK + 0.01 return CLOCK end }
said, logged, pointer, hooks, keyhooks = {}, {}, {}, {}, {}
function LOG(s) logged[#logged+1] = s end
function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end
function RestoreGameVariables() error("must not be called") end
function ScreenSizeX() return 1536 end
function ScreenSizeY() return 961 end
SDLKeycodes = setmetatable({ ARROW_UP=1, ARROW_DOWN=2, ARROW_LEFT=3,
    ARROW_RIGHT=4, HOME=8, END=9, RETURN=10, RETURN2=11, ESCAPE=12, PAGEUP=13,
    PAGEDOWN=14, CTRL_LEFT=15, CTRL_RIGHT=16 }, { __index = function() return -1 end })
CTRL = false
sdlext = setmetatable({ isCtrlDown = function() return CTRL end,
    isConsoleOpen = function() return false end,
    addPreKeyDownHook = function(f) keyhooks[#keyhooks+1] = f end },
    { __index = function() return function() end end })
local ev = { subscribe = function() end }
modApi = setmetatable({ scheduleHook = function(_, ms, f) hooks[#hooks+1] = f end,
    events = setmetatable({}, { __index = function() return ev end }) },
    { __index = function() return function() end end })
local function point(k) return function(x, y) pointer[#pointer+1] = k return x or 0, y or 0 end end
ITBSpeech = setmetatable({ say = function(t) said[#said+1] = t end,
    sayf = function(f, ...) said[#said+1] = string.format(f, ...) end,
    hover = point("hover"), click = point("click"), drag = point("drag"),
    readPips = point("pips"), readCores = point("cores"),
    readRegion = point("read") },
    { __index = function() return function(x, y) return x or 0, y or 0 end end })
TEXT = { PunchMech = "Combat Mech", TankMech = "Cannon Mech", ArtiMech = "Artillery Mech",
    Prime_Punchmech_Name = "Titan Fist",
    Prime_Punchmech_Description = "Punch an adjacent tile, damaging and pushing it.",
    Prime_Punchmech_Upgrade1 = "Dash", Prime_Punchmech_Upgrade2 = "+2 Damage",
    Prime_Punchmech_A_UpgradeDescription = "Charge any distance before punching.",
    Prime_Punchmech_B_UpgradeDescription = "Increases damage by 2.",
    Brute_Tankmech_Name = "Taurus Cannon", Brute_Tankmech_Description = "Fires a projectile.",
    Prime_Smash_Name = "Mercury Fist", Prime_Smash_Description = "Smash the ground.",
    Passive_Burrows_Name = "Stabilizers", Passive_Burrows_Description = "Mechs no longer take damage when blocking.",
    Skill_ClassPrime = "Prime Class Weapon", Skill_ClassPassive = "Passive Effect",
    Pilot_Original_Name = "Ralph Karlsson", Pilot_Warrior_Name = "Gana",
    Pilot_Extra_XP_Title = "Experienced", Pilot_Extra_XP_Text = "Gain +2 bonus XP per kill.",
    Pilot_Deploy_Anywhere_Title = "Preemptive Strike",
    Pilot_Deploy_Anywhere_Text = "Deploy anywhere on the map,\ndamaging adjacent enemies." }
ITBScreenText = setmetatable({ prev = {}, lastBurst = {}, muted = 0,
    raw = function(id) return TEXT[id] or id end },
    { __index = function() return function() end end })
ITBUiScan = nil
function draw(list)
    ITBScreenText.prev, ITBScreenText.lastBurst = {}, {}
    for i, t in ipairs(list) do
        local e = { id = "t" .. i, text = t, order = i, firstSeen = 0 }
        ITBScreenText.prev["t" .. i] = e
        ITBScreenText.lastBurst[i] = e
    end
end
PunchMech = { Health = 3, MoveSpeed = 3, Class = "Prime" }
TankMech = { Health = 3, MoveSpeed = 3, Class = "Brute" }
ArtiMech = { Health = 2, MoveSpeed = 3, Class = "Ranged" }
Prime_Punchmech = { Class = "Prime", Damage = 2, PowerCost = 0, Upgrades = 2, UpgradeCost = { 2, 3 } }
Brute_Tankmech = { Damage = 1, PowerCost = 0, Upgrades = 0 }
Prime_Smash = { Class = "Prime", Damage = 4, Limited = 1, PowerCost = 1, Upgrades = 0 }
Passive_Burrows = { Passive = "x", PowerCost = 1, Upgrades = 0 }
Pilot_Original = { Skill = "Extra_XP", PowerCost = 0 }
Pilot_Warrior = { Skill = "Deploy_Anywhere", PowerCost = 1 }
PilotList = { "Pilot_Original", "Pilot_Warrior" }
function getWeaponList() return { "Prime_Punchmech", "Prime_Smash", "Brute_Tankmech", "Passive_Burrows" } end
ITBStats = { saveHasSquad = function() return true end }
SquadData = { cores = 1, money = 0,
  pawn0 = { type = "PunchMech", health = 5, max_health = 5, primary = "Prime_Punchmech",
    healthPower = { 1 }, movePower = { 0 }, primary_power = {},
    primary_mod1 = { 1, 1 }, primary_mod2 = { 0, 0, 0 },
    reactor = { iNormalPower = 1, iUsedPower = 2, iBonusPower = 0, iUsedBonus = 1 },
    pilot = { id = "Pilot_Original", name = "Ralph Karlsson", exp = 50, level = 2 } },
  pawn1 = { type = "TankMech", health = 3, max_health = 3, primary = "Brute_Tankmech",
    healthPower = { 0 }, movePower = { 1 }, primary_power = {},
    reactor = { iNormalPower = 0, iUsedPower = 1 },
    pilot = { id = "Pilot_Warrior", name = "Gana", exp = 17, level = 0 } },
  pawn2 = { type = "ArtiMech", health = 2, max_health = 2, primary = "Prime_Punchmech",
    secondary = "Passive_Burrows", healthPower = { 0 }, movePower = { 0 },
    primary_power = {}, secondary_power = { 0 }, primary_mod1 = { 0, 0 },
    primary_mod2 = { 0, 0, 0 }, reactor = {} } }
"""
RALPH = """{ "UNDO", "INSTALL", "Titan Fist", "Dash", "+2 Damage", "Ralph Karlsson",
  "STATS", "+2 Health", "+1 Move", "REACTOR", "PILOT", "+1 Mech Reactor",
  "+1 Mech Move", "Experienced", "50 / 50 xp", "Max Level", "Combat Mech",
  "STORAGE", "Page 1 of 1", "Mercury Fist", "TEST MECH" }"""
GANA = """{ "Taurus Cannon", "Gana", "STATS", "REACTOR", "PILOT",
  "Preemptive Strike", "(Unpowered)", "17 / 25 xp", "Cannon Mech", "STORAGE", "Page 1 of 1" }"""
ARTI = """{ "Titan Fist", "STATS", "REACTOR", "PILOT", "Artillery Mech", "STORAGE" }"""


def world(drawn=RALPH, kind="PunchMech", extra=""):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute(WORLD)
    for f in ("buffers.lua", "weapons.lua", "mechscreen.lua"):
        L.execute(read(f))
    L.execute("draw(%s)" % drawn)
    L.execute("ITBMechScreen.install() ITBMechScreen.forgetMech() "
              "ITBMechScreen.active = true ITBMechScreen.mechType = '%s' "
              "ITBMechScreen.captureScreen() " % kind + extra)
    L.execute("""function press(code, ctrl)
        CTRL = ctrl == true
        local n = #said
        local took = keyhooks[#keyhooks](code)
        CTRL = false
        local out = {}
        for i = n + 1, #said do out[#out+1] = said[i] end
        return took, table.concat(out, " / ")
    end
    function goto_(name)
        for i, it in ipairs(ITBMechScreen.itemsForTest()) do
            if it.name == name then ITBMechScreen.focus = i - 1
                ITBMechScreen.move(1) return true end end
        error("no stop " .. name) end""")
    return L


DOWN, UP, RIGHT = 14, 13, 4


def key(L, k, ctrl=False):
    took, words = L.eval("press")(k, ctrl)
    assert took is True, k
    return words


def stand(L, name):
    L.eval("goto_")(name)


def whole(L, name):
    """Page Down from a stop until a line repeats."""
    stand(L, name)
    out = [key(L, DOWN)]
    for _ in range(30):
        w = key(L, DOWN)
        if w == out[-1]:
            break
        out.append(w)
    print("       %s:" % name)
    for x in out:
        print("       | " + x)
    return out


print("mechbuffers_test: Ralph Karlsson's Combat Mech")
L = world()
b = whole(L, "Health")
check("the mech at a glance", b == [
    "Mech. Combat Mech, Prime", "Health 5, base 3, upgrade installed",
    "Move, base 3, no upgrade installed", "Pilot, Ralph Karlsson",
    "Reactor, 4 points of power, 3 in use, 1 free", "Weapon 1, Titan Fist",
    "Weapon 2, empty"], b)
b = whole(L, "Pilot")
check("the pilot, with what he won by promotion", b == [
    "Pilot. Ralph Karlsson", "Ability, Experienced", "Gain +2 bonus XP per kill",
    "Won by promotion, +1 Mech Reactor and +1 Mech Move",
    "50 / 50 experience"], b)
check("a promoted skill's stop belongs to the pilot",
      whole(L, "Pilot skill 1")[0] == "Pilot. Ralph Karlsson")
b = whole(L, "Reactor")
check("the reactor, where the power went, and the spare core",
      b[0] == "Reactor. 4 points of power, 3 in use, 1 free"
      and b[1] == "1 of them from the pilot" and "Health upgrade" in b[2]
      and b[3] == "1 core not installed, from the saved squad", b)
b = whole(L, "Weapon 1, upgrade 2")
check("an upgrade's stop opens its own weapon", b[0] == "Weapon 1. Titan Fist", b)
check("the class, the damage and the power", "Prime Class Weapon" in b
      and "Damage 2" in b and "Needs no power" in b, b)
check("each upgrade says first whether it is in", b[-2:] == [
    "Upgrade 1, installed. Dash, 2 cores, Charge any distance before punching",
    "Upgrade 2, not installed. +2 Damage, 3 cores, Increases damage by 2"], b)
check("an empty slot", whole(L, "Weapon 2")[0] == "Weapon 2. Empty")
check("the shelf", whole(L, "Storage 1")[0] == "Storage. 1, Mercury Fist")

print("mechbuffers_test: moving about")
stand(L, "Pilot")
names = [key(L, RIGHT, True).split(". ")[0] for _ in range(6)]
check("Ctrl+Right goes round all six", names == [
    "Reactor", "Weapon 1", "Weapon 2", "Storage", "Mech", "Pilot"], names)
at = L.eval("ITBMechScreen.focus")
n = L.eval("#pointer")
for k in (DOWN, DOWN, UP, DOWN):
    key(L, k)
check("no key here moves the focus, points, clicks or reads the picture",
      L.eval("ITBMechScreen.focus") == at and L.eval("#pointer") == n)
took, w = L.eval("press")(2, False)
check("a plain arrow still moves", took and L.eval("ITBMechScreen.focus") == at + 1, w)
check("and the log names the key", any(
    "mech screen, Page Down, pilot 2 of 5" in x for x in L.eval("logged").values()))

print("mechbuffers_test: the other two mechs")
L = world(GANA, "TankMech")
b = whole(L, "Pilot power")
check("an ability that needs power says whether it has it",
      "Needs 1 point of power, not powered" in b
      and "Deploy anywhere on the map, damaging adjacent enemies" in b, b)
check("(Unpowered) is not a promotion", "Nothing won by promotion yet" in b, b)
L = world(GANA.replace('"Preemptive Strike", "(Unpowered)"',
                       '"??", "Preemptive Strike"'), "TankMech")
b = whole(L, "Pilot")
check("nor is ??, which is a skill not won yet (his 26 December log)",
      "Nothing won by promotion yet" in b, b)
L = world(GANA.replace('"Preemptive Strike", "(Unpowered)"',
                       '"+3 Grid DEF", "??", "Preemptive Strike"'), "TankMech")
check("one won and one to come", "Won by promotion, +3 Grid DEF" in whole(L, "Pilot"))
L = world(GANA, "TankMech")
b = whole(L, "Move upgrade")
check("the move upgrade, with no total made up",
      "Move, base 3, upgrade installed" in b and "Health 3, no upgrade installed" in b, b)
L = world(ARTI, "ArtiMech")
check("no pilot", whole(L, "Pilot")[0] == "Pilot. No pilot. The mech flies itself")
b = whole(L, "Weapon 2 power")
check("a passive with no power in it", b[0] == "Weapon 2. Stabilizers"
      and "Needs 1 point of power, not powered" in b and b[-1] == "No upgrades", b)
check("an empty reactor", "No power in this reactor yet" in whole(L, "Reactor")[0])

print("mechbuffers_test: after something has changed, nothing old is given as new")
L = world(extra="ITBMechScreen.pressedAt = os.clock()")
b = whole(L, "Health")
check("health is not claimed", "Something has changed" in b[1]
      and "Reactor, The power has changed" in b[4], b)
b = whole(L, "Weapon 1")
check("nor the upgrades", b[-2].startswith(
    "Upgrade 1, not known whether it is installed"), b)
L.execute("""ITBMechScreen.heard = { Health = { at = os.clock(),
    text = "Health 3, no upgrade installed" } }
  local r = {} for i = 1, 14 do r[i] = { power = 0, spent = 0, hollow = 1 } end
  r[1].power = 2 r[2].spent = 2
  ITBMechScreen.pips, ITBMechScreen.pipsAt = r, os.clock()""")
b = whole(L, "Health")
check("what a stop has said since is used",
      b[1] == "Health 3, no upgrade installed"
      and b[4] == "Reactor, 2 free, as the screen shows it", b)
b = whole(L, "Weapon 1")
check("and the pips read since", b[-2].startswith("Upgrade 1, installed")
      and b[-1].startswith("Upgrade 2, not installed"), b)
L = world(extra="ITBMechScreen.movedAt = os.clock() ITBMechScreen.storageList = nil")
b = whole(L, "Weapon 1")
check("a weapon that may have been moved is not named", "Titan Fist" not in b[0]
      and "Not known" in b[0], b)
L.execute("ITBMechScreen.slotWid = { { id = 'Prime_Smash', at = os.clock() } }")
stand(L, "Pilot")
b = whole(L, "Weapon 1")
check("...until its stop has been read", b[0] == "Weapon 1. Mercury Fist"
      and "1 use per battle" in b, b)
check("the shelf after a move", "Not known" in whole(L, "Storage 1")[0])
L = world(extra="ITBMechScreen.pilotPut = 'Gana' ITBMechScreen.pilotMoveSeq = 1")
b = whole(L, "Pilot")
check("a new pilot is not given the old one's experience",
      b[0] == "Pilot. Gana" and not any("experience" in x or "promotion" in x
                                        for x in b), b)

print()
if FAILED:
    print("mechbuffers_test: %d FAILED" % len(FAILED))
    sys.exit(1)
print("mechbuffers_test: ok")
