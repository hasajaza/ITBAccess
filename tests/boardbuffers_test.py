"""Review buffers during a fight.

board.lua, weapons.lua, buffers.lua and boardbuffers.lua are loaded whole,
and every press goes through init.lua's own mission key handler, cut out of
the file as it stands. The board: his Combat Mech and Cannon Mech, a Firefly
and a Scorpion that both have an attack queued, and a Psion that has none.
The Scorpion queued first although its id is the higher one.
"""
import os
import re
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


INIT = read("init.lua")
start = INIT.index("\tsdlext.addPreKeyDownHook(function(keycode)\n"
                   "\t\tif sdlext.isConsoleOpen() then return false end")
HOOK = INIT[start:INIT.index("\n\tend)\n", start) + 6]

WORLD = r"""
CLOCK = 100
os = { clock = function() CLOCK = CLOCK + 0.01 return CLOCK end }
said, logged, acted, keyhooks = {}, {}, {}, {}
function LOG(s) logged[#logged+1] = tostring(s) end
function LOGF(f, ...) local ok, s = pcall(string.format, f, ...) logged[#logged+1] = ok and s or f end
SDLKeycodes = setmetatable({ ARROW_UP=1, ARROW_DOWN=2, ARROW_LEFT=3, ARROW_RIGHT=4,
    HOME=8, END=9, RETURN=10, RETURN2=11, ESCAPE=12, PAGEUP=13, PAGEDOWN=14,
    CTRL_LEFT=15, CTRL_RIGHT=16, t=116, e=101, o=111, i=105 },
    { __index = function(_, k) return "no key " .. tostring(k) end })
CTRL = false
sdlext = { isCtrlDown = function() return CTRL end, isShiftDown = function() return false end,
    isConsoleOpen = function() return false end, isGame = function() return true end,
    addPreKeyDownHook = function(f) keyhooks[#keyhooks+1] = f end }
modApi = { events = { onFrameDrawStart = { subscribe = function() end } },
    scheduleHook = function() end }
local function act(k) return function(x, y) acted[#acted+1] = k return x or 0, y or 0 end end
ITBSpeech = setmetatable({ say = function(t) said[#said+1] = t end,
    sayf = function(f, ...) said[#said+1] = string.format(f, ...) end,
    hover = act("hover"), click = act("click"), readRegion = act("read"),
    readColours = act("read"), key = act("key") },
    { __index = function() return function() end end })
TEXT = { Firefly1 = "Firefly", Scorpion1 = "Scorpion", Jelly_Health1 = "Soldier Psion",
    PunchMech = "Combat Mech", TankMech = "Cannon Mech",
    Prime_Punchmech_Name = "Titan Fist", Prime_Punchmech_Description = "Punch an adjacent tile.",
    Prime_Punchmech_Upgrade2 = "+2 Damage", Prime_Smash_Name = "Mercury Fist",
    Prime_Smash_Description = "Smash the ground.", Brute_Tankmech_Name = "Taurus Cannon",
    Bonus_Simple_Asset = "Protect the $1", Kill = "Kill the Vek" }
ITBScreenText = { prev = {}, raw = function(i) return TEXT[i] end,
    visible = function() return false end, hush = function() end, saying = function() end,
    textFor = function() end, quiet = function(f, ...) return f(...) end }
TERRAIN_ROAD, TERRAIN_BUILDING, TERRAIN_WATER, TERRAIN_MOUNTAIN = 0, 1, 3, 4
TERRAIN_FOREST, TERRAIN_SAND, TERRAIN_ICE, TERRAIN_HOLE = 6, 7, 5, 9
TERRAIN_RUBBLE, TERRAIN_LAVA, TERRAIN_FIRE, TERRAIN_ACID = 2, 14, 10, 11
TEAM_MECH, TEAM_PLAYER, TEAM_ENEMY, TEAM_ANY = 1, 1, 6, -1
REWARD_REP, REWARD_POWER = 0, 1
local meta = { __eq = function(a, b) return a.x == b.x and a.y == b.y end }
function Point(x, y) return setmetatable({ x = x, y = y }, meta) end
function extract_table(t) return t end
-- "C4" as the point the game has for it
function at(s) return Point(8 - tonumber(s:sub(2)), 7 - (s:byte(1) - 65)) end
local function sds(l) return { size = function() return #l end, index = function(_, i) return l[i] end } end
function weapon(dmg) return { Damage = dmg, GetTargetArea = function(_, p) return { AIM[Pawn.id] } end,
    GetSkillEffect = function(_, p, t) return { effect = sds({}),
        q_effect = sds({ { loc = t, iDamage = dmg } }) } end } end
FireflyAtk1, ScorpionAtk1 = weapon(1), weapon(3)
Firefly1 = { SkillList = { "FireflyAtk1" }, Health = 3, MoveSpeed = 2 }
Scorpion1 = { SkillList = { "ScorpionAtk1" }, Health = 3, MoveSpeed = 3 }
Jelly_Health1 = { SkillList = {}, Health = 2, Flying = true }
PunchMech, TankMech = { Health = 3 }, { Health = 3 }
Prime_Punchmech = { Damage = 2 } Prime_Punchmech_B = { Damage = 4 }
Prime_Smash = { Damage = 4 } Brute_Tankmech = { Damage = 1 }
local P = {}
P.__index = P
function P:GetId() return self.id end
function P:GetType() return self.kind end
function P:GetSpace() return self.p end
function P:GetHealth() return self.hp end
function P:GetTeam() return self.team end
function P:GetMoveSpeed() return self.move end
function P:IsMech() return self.team == 1 end
function P:GetMechName() return TEXT[self.kind] end
function P:IsFlying() return self.fly == true end
function P:IsFire() return self.fire == true end
function P:IsDead() return self.hp <= 0 end
function P:IsActive() return self.active ~= false end
function P:IsMovementSpent() return self.spent == true end
function P:GetPoweredWeapons() return self.w or {} end
function P:GetQueuedTarget() return AIM[self.id] or Point(-1, -1) end
function P:GetQueued() return AIM[self.id] and { piTarget = AIM[self.id], piOrigin = self.p } or nil end
function P:GetWeaponLimitedUses(i) return (self.uses or {})[i] or 0 end
function P:GetWeaponLimitedRemaining(i) return (self.left or {})[i] or 0 end
function P:FireWeapon() acted[#acted+1] = "fire" end
PAWNS, AIM = {}, {}
function add(id, kind, where, team, hp, more)
    local w = setmetatable({ id = id, kind = kind, p = at(where), team = team, hp = hp }, P)
    for k, v in pairs(more or {}) do w[k] = v end
    PAWNS[id] = w
end
add(0, "PunchMech", "D4", 1, 3, { move = 3, w = { "Prime_Punchmech_B", "Prime_Smash" },
    uses = { 0, 1 }, left = { 0, 1 } })
add(1, "TankMech", "F6", 1, 2, { move = 3, spent = true, fire = true, w = { "Brute_Tankmech" } })
add(20, "Firefly1", "C2", 6, 3) add(31, "Scorpion1", "D5", 6, 2) add(33, "Jelly_Health1", "G7", 6, 2, { fly = true })
AIM[20], AIM[31] = at("C4"), at("D4")
FIRE, SPAWN, BUILD = {}, { F2 = true }, { C4 = 2 }
SELECTED = 0
TURN = 2
local function name(p) return string.char(65 + 7 - p.y) .. (8 - p.x) end
Board = { GetSize = function() return Point(8, 8) end,
    GetPawn = function(_, k) if type(k) == "number" then return PAWNS[k] end
        for _, w in pairs(PAWNS) do if w.p == k then return w end end end,
    GetPawns = function(_, team) local o = {} for id = 0, 40 do local w = PAWNS[id]
        if w and (team == -1 or w.team == team) then o[#o+1] = id end end return o end,
    GetSelectedPawnId = function() return SELECTED end,
    IsTargeted = function(_, p) for _, t in pairs(AIM) do if t == p then return true end end return false end,
    IsDangerous = function() return false end,
    IsBuilding = function(_, p) return BUILD[name(p)] ~= nil end,
    IsPowered = function() return true end,
    GetHealth = function(_, p) return BUILD[name(p)] or 0 end,
    GetTerrain = function(_, p) return BUILD[name(p)] and 1 or 0 end,
    IsFire = function(_, p) return FIRE[name(p)] == true end,
    IsSpawning = function(_, p) return SPAWN[name(p)] == true end,
    IsSmoke = function() return false end, IsAcid = function() return false end,
    IsValid = function() return true end, IsBlocked = function() return false end,
    GetEnemyCount = function() return 3 end }
Game = { GetTurnCount = function() return TURN end, GetTeamTurn = function() return 1 end,
    GetPower = function() return { GetValue = function() return 5 end } end }
local mission = { AssetId = "Str_Power", AssetLoc = at("C4"), GetObjectiveList = function()
    return { { text = "Kill", potential = 1, category = 0 },
             { text = "Bonus_Simple_Asset", potential = 1, category = 1 } } end,
    GetKilledVek = function() return 0 end, LiveEnvironment = nil }
TEXT.Str_Power_Name = "Coal Plant"
function GetCurrentMission() return mission end
function GetText(i) return TEXT[i] or i end
-- what init.lua's handler has around it
function ctrlHeld() return CTRL end
OVERLAY = false
function overlayShowing() return OVERLAY end
function inMission() return true end
function tracePress() end
function describeSituation() return "" end
DEPLOY = false
ITBDeploy = { ready = function() return DEPLOY end, isActive = function() return DEPLOY end,
    next = act("deploy step") }
"""


def world(extra=""):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute(WORLD)
    for f in ("board.lua", "weapons.lua", "buffers.lua", "boardbuffers.lua"):
        L.execute(read(f))
    L.execute("ITBWeapons.nextTarget = function(n) acted[#acted+1] = 'target ' .. n end")
    L.execute("ITBBoard.attackOrder.seenAt = { [31] = 1, [20] = 2 } "
              "ITBBoard.cursor = at('D4')" + "\n" + extra)
    L.execute(HOOK)
    L.execute("""function press(code, ctrl)
        CTRL = ctrl == true
        local n = #said
        local took = keyhooks[#keyhooks](code)
        CTRL = false
        local out = {}
        for i = n + 1, #said do out[#out+1] = said[i] end
        return took, table.concat(out, " / ")
    end""")
    return L


DOWN, UP, END, HOME = 14, 13, 9, 8


def key(L, k, ctrl=False):
    took, words = L.eval("press")(k, ctrl)
    if took is not True:
        FAILED.append("key %s was not taken" % k)
    return words


def buffer_(L, times, show=True):
    """End so many times, then down to where a line repeats."""
    out = [""]
    for _ in range(times):
        out = [key(L, END)]
    for _ in range(30):
        w = key(L, DOWN)
        if out[-1].endswith(w):
            break
        out.append(w)
    out = [x for x in out if x]
    if show:
        for x in out:
            print("       | " + x)
    return out


print("boardbuffers_test: the six buffers")
L = world()
b = buffer_(L, 0)
check("it starts on the tile under the cursor, past what the arrow said",
      any("about to hit" in x.lower() or "3 of 3" in x for x in b)
      and not any(x.startswith("Threats") for x in b), b)
check("weapons by the names the game shows", "Weapons Titan Fist, Mercury Fist" in b, b)
b = buffer_(L, 1)
check("threats: one attack to a line, in the order they were queued",
      "Scorpion at D5 attacks D4, hitting Combat Mech" in b[0]
      and "Firefly at C2 attacks C4, hitting a building" in b[1], b)
check("...and the vek about to emerge", any("1 emerging next turn" in x for x in b), b)
b = buffer_(L, 1)
check("enemies: numbered from 0 as Ctrl A does, first queued first",
      b[0] == "Enemies. 0, Scorpion at D5, 2 of 3. About to hit D4 where "
              "Combat Mech stands for 3 damage"
      and b[1].startswith("1, Firefly at C2, 3 of 3. About to hit C4, a building "
                          "for 1 damage"), b)
check("...the one with nothing queued last, and it says so",
      b[2] == "Soldier Psion, flying, at G7, 2 of 2. No attack queued", b)
b = buffer_(L, 1)
check("your units: where, how much health, and whether they can still act",
      b == ["Your units. Combat Mech, move 3, at D4, 3 of 3. Has not moved",
            "Cannon Mech, move 3, on fire, at F6, 2 of 3. Has moved, can still act"], b)
b = buffer_(L, 1)
check("the selected unit's weapons, with the upgrade counted in the damage",
      "Weapon 1, Titan Fist, damage 4" in b and any("+2 Damage" in x for x in b), b)
check("...and the uses left", "Weapon 2, Mercury Fist, damage 4, 1 of 1 use left" in b, b)
b = buffer_(L, 1)
check("the mission: turn, grid, each objective on its own", b[0] == "Mission. Turn 2"
      and "Power grid 5" in b and "Objective 1, Kill the Vek, reward up to 1 reputation" in b
      and any(x.startswith("Objective 2, Protect the Coal Plant at C4") for x in b), b)
check("...what the environment does and where vek emerge",
      any("environment" in x.lower() for x in b) and any("F2, open" in x for x in b), b)
check("End wraps to the tile and Home goes back", key(L, END).startswith("Tile. ")
      and key(L, HOME).startswith("Mission. "))
check("nothing was hovered, clicked, fired or read off the screen",
      L.eval("#acted") == 0, list(L.eval("acted").values()))

print("boardbuffers_test: the same facts as the keys give")
L = world()
t = L.eval("press")(116, False)[1]
lines = L.eval("ITBBoard.threatLines()")
check("every threat line is in what T says", len(lines) >= 3 and all(
    x in t for x in lines.values()), (t, list(lines.values())))
t2 = L.eval("press")(116, False)[1]
check("and T is not changed by it", t == t2 and t.startswith("2 attacks. "), t)
o = L.eval("press")(111, False)[1]
check("O still says it all in one", "turn 2. power grid 5" in o and "Objective 2" in o, o)

print("boardbuffers_test: the board changes")
L = world()
buffer_(L, 2, False)
built = L.eval("#logged")
key(L, UP), key(L, DOWN)
quiet = [x for x in list(L.eval("logged").values())[built:] if "ITB Buffers" not in x]
check("nothing is worked out twice while nothing changes", quiet == [], quiet[:3])
L.execute("AIM[31] = nil PAWNS[31].p = at('E5')")
w = [key(L, UP) for _ in range(4)][-1]
check("after a push the list is new at once, with no buffer change needed",
      w.startswith("0, Firefly at C2"), w)
L = world("PAWNS[20], PAWNS[31], PAWNS[33], AIM = nil, nil, nil, {}")
b = buffer_(L, 1)
check("a quiet board says so", "No threats this turn" in b[0]
      or "No attacks queued" in b[0], b)
check("no vek", buffer_(L, 1)[0] == "Enemies. No vek on the board")
L = world("PAWNS[20], AIM[20] = nil, nil")
L.execute("ITBBoard.attackOrder.beaten = true")
b = buffer_(L, 2)
check("once the order has been wrong no number is given",
      b[0].startswith("Enemies. Scorpion at D5"), b)
L = world("SELECTED = -1 ITBBoard.cursor = at('A1')")
check("nothing selected", "No unit of yours is selected" in buffer_(L, 4)[0])
L = world("FIRE.H1 = true")
check("fire goes ahead of the vek, so they count from 1",
      buffer_(L, 2)[0].startswith("Enemies. 1, Scorpion"))
L = world("PAWNS[1].hp = 0 PAWNS[0].active = false")
b = buffer_(L, 3)
check("destroyed, and turn over", b[0].endswith("Turn over")
      and b[1] == "Cannon Mech, destroyed", b)

print("boardbuffers_test: the keys that were there first")
L = world()
at = L.eval("ITBBoard.label(ITBBoard.cursor)")
took, w = L.eval("press")(4, True)
check("Ctrl and an arrow still jump four", took and L.eval(
    "ITBBoard.label(ITBBoard.cursor)") == "H4", (at, w))
L = world("ITBWeapons.isActive = function() return true end ITBWeapons.mode = 'target'")
key(L, DOWN), key(L, UP)
check("while aiming, Page Down and Up step the targets",
      list(L.eval("acted").values()) == ["target 1", "target -1"])
w = key(L, END)
check("...End still changes buffer", w.startswith("Threats. "), w)
w2 = key(L, DOWN, True)
check("...and Ctrl with Page Down reads the lines",
      w2.startswith("Firefly at C2 attacks C4") and L.eval("#acted") == 2, w2)
L = world("DEPLOY = true")
key(L, DOWN)
check("while landing, Page Down steps the landing tiles",
      list(L.eval("acted").values()) == ["deploy step"])
L = world("OVERLAY = true")
took, w = L.eval("press")(END, False)
check("a panel over the mission keeps its keys", not took and w == "", w)
L = world()
key(L, END)
L.eval("press")(2, False)
check("moving the cursor goes back to the tile", key(L, HOME).startswith("Mission. "))
check("the log names key and buffer", any(
    "ITB Buffers: fight, End, threats 1 of" in x for x in L.eval("logged").values()))

print()
if FAILED:
    print("boardbuffers_test: %d FAILED" % len(FAILED))
    for f in FAILED:
        print("   - " + f)
    sys.exit(1)
print("boardbuffers_test: ok")
