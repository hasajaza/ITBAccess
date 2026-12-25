"""Review buffers on the island map: Ctrl and the arrows, after Say the Spire.

The WHOLE of islandmap.lua and buffers.lua are loaded and installed, and
every press below goes through the key hook the map really installs. The
island is the one in his 22 December log: Old Earth Park (region 4) with
"Kill at least 5 Enemies" and "Protect the Coal Plant", The Pasture
(region 2) with "Protect the Emergency Batteries", Corporate HQ (region 1)
closed.
"""
import os
import re

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")


def read(name):
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
        return h.read()


BUFFERS, ISLAND, INIT = read("buffers.lua"), read("islandmap.lua"), read("init.lua")
FAILED = []


def check(label, ok, detail=""):
    print("  %s %s%s" % ("ok  " if ok else "FAIL", label,
                         "" if ok else " - " + str(detail)))
    if not ok:
        FAILED.append(label)


WORLD = r"""
CLOCK = 100
os = { clock = function() CLOCK = CLOCK + 0.01 return CLOCK end }
said, logged, pointer, hooks, keyhooks, restored = {}, {}, {}, {}, {}, 0
function LOG(s) logged[#logged+1] = s end
function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end
function RestoreGameVariables() restored = restored + 1 end
function ScreenSizeX() return 1536 end
function ScreenSizeY() return 961 end
REWARD_REP, REWARD_POWER, REWARD_TECH = 0, 1, 2
SDLKeycodes = setmetatable({ ARROW_UP=1, ARROW_DOWN=2, ARROW_LEFT=3,
    ARROW_RIGHT=4, n=5, o=6, r=7, HOME=8, END=9, RETURN=10, RETURN2=11,
    ESCAPE=12, PAGEUP=13, PAGEDOWN=14, CTRL_LEFT=15, CTRL_RIGHT=16 }, { __index = function() return -1 end })
CTRL = false
sdlext = { isCtrlDown = function() return CTRL end,
    isShiftDown = function() return false end,
    isConsoleOpen = function() return CONSOLE == true end,
    addPreKeyDownHook = function(f) keyhooks[#keyhooks+1] = f end }
modApi = { scheduleHook = function(_, ms, f) hooks[#hooks+1] = f end,
    getGameState = function() return "Island" end,
    events = setmetatable({}, { __index = function() return {
        subscribe = function() end } end }) }
sdlext.addFrameDrawnHook = function() end
modApi.addFrameDrawnHook = function() end
local function point(k) return function(x, y)
    pointer[#pointer+1] = k return x or 0, y or 0 end end
ITBSpeech = setmetatable({
    say = function(t) said[#said+1] = t end,
    sayf = function(f, ...) said[#said+1] = string.format(f, ...) end,
    hover = point("hover"), click = point("click"),
    readRegion = point("read"), readReputation = function(cb) pointer[#pointer+1]="read" cb(REP) end,
    readCores = function(cb) cb(CORES) end,
}, { __index = function() return function(x, y) return x or 0, y or 0 end end })
TEXT = {
    Mission_Normal = "Vek Threat Detected!", Mission_None = "No Vek Detected",
    Mission_Failed = "Region Destroyed by Vek", Victory_Title = "Region Secured",
    Bonus_Simple_Kill_Five = "Kill at least $1 Enemies",
    Bonus_Simple_Asset = "Protect the $1",
    Str_Power_Name = "Coal Plant", Str_Battery_Name = "Emergency Batteries",
    Mission_Dam_Obj = "Destroy the Dam",
}
ITBScreenText = { prev = {}, muted = 0,
    raw = function(id, a, b)
        local t = TEXT[id] or id
        return (t:gsub("%$1", function() return tostring(a) end)) end,
    quiet = function(f) local ok, v = pcall(f) return ok and v or nil end,
    ownPanel = function() end, markSpoken = function() end,
    markSpokenText = function() end, spokenRecently = function() return false end,
    visible = function() return false end }
ITBStats = { saveHasSquad = function() return SAVED end,
    refresh = function() RestoreGameVariables() end }
SAVED = true
SquadData = { money = 5, cores = 1 }
Game = { GetPower = function() return { GetValue = function() return 6 end } end }
-- An Objective comes back from the engine as userdata, not a table.
function objective(text, p1, potential, category)
    local u = newproxy(true)
    getmetatable(u).__index = { text = text, param1 = p1, param2 = "",
        potential = potential, category = category }
    return u
end
local function mission(id, prime, bonus, env)
    return { ID = id, Environment = env, GetObjectiveList = function(_, only)
        local all = {}
        for _, o in ipairs(prime) do all[#all+1] = o end
        if not only then for _, o in ipairs(bonus) do all[#all+1] = o end end
        return all end }
end
GAME = { Island = 1, Missions = {
    mission("Mission_Survive", {}, {
        objective("Bonus_Simple_Kill_Five", 5, 1, 0),
        objective("Bonus_Simple_Asset", "Str_Power_Name", 1, 1) }, "Env_Tides"),
    mission("Mission_Mines", {}, {
        objective("Bonus_Simple_Asset", "Str_Battery_Name", 1, 1) }, "Env_Null"),
    mission("Mission_Dam", { objective("Mission_Dam_Obj", "", 1, 0) }, {
        objective("Bonus_Simple_Kill_Five", 5, 1, 0) }, "Env_Null") } }
RegionData = { island = 0, iTower = 1 }
local names = { [0]="Colonial Park", "Corporate HQ", "The Pasture",
    "Archival Flats", "Old Earth Park", "Remembrance Point",
    "Storage Vaults", "Archivist Hall" }
for i = 0, 7 do RegionData["region"..i] = { name = names[i], state = 2, mission = "" } end
RegionData.region4.state, RegionData.region4.mission = 1, "Mission1"
RegionData.region2.state, RegionData.region2.mission = 1, "Mission2"
Network_Island_0 = { ["4"] = {3, 5}, ["2"] = {0, 3} }
Corp_Grass = { Missions_High = {}, Missions_Low = {} }
ITBCeo = { line = function(w, e) return ITBCeo.lines[w][e] end, active = false, personality = "CEO_Grass",
    lines = { CEO_Grass = { Mission_Mines_Briefing = "Those batteries matter." } },
    at = { CEO_Grass = { Mission_Mines_Briefing = 90, Region_Names = 80 } } }
"""


def world(extra="", buffers=True):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute(WORLD)
    if buffers:
        L.execute(BUFFERS)
    L.execute(ISLAND)
    L.execute(extra)
    L.execute("pcall(ITBIslandMap.install) ITBIslandMap.activeForTest(true)")
    L.execute("""
        function press(code, ctrl)
            CTRL = ctrl == true
            local n = #said
            local took = keyhooks[#keyhooks](code)
            CTRL = false
            local out = {}
            for i = n + 1, #said do out[#out+1] = said[i] end
            return took, table.concat(out, " / ")
        end
        -- run what is due now, not what those schedule in turn
        function tick() local now = hooks hooks = {}
            for _, f in ipairs(now) do pcall(f) end end
    """)
    return L


UP, DOWN, LEFT, RIGHT = 1, 2, 3, 4


def ctrl(L, k):
    took, words = L.eval("function(k) return press(k, true) end")(k)
    assert took is True
    return words


def plain(L, k):
    return L.eval("function(k) return press(k, false) end")(k)[1]


print("buffers_test: the focused region, line by line")
L = world()
check("the map installed its key hook", L.eval("#keyhooks") >= 1)
first = plain(L, DOWN)
check("a plain arrow still moves the focus", "Old Earth Park" in first, first)
lines = []
for _ in range(9):
    w = ctrl(L, DOWN)
    if lines and w == lines[-1]:
        break
    lines.append(w)
for x in lines:
    print("       | " + x)
check("the first Ctrl+Down does not repeat the name just heard",
      "Old Earth Park" not in lines[0], lines[0])
check("each objective is a line of its own, with what it pays",
      "Bonus objective, Kill at least 5 Enemies, pays 1 reputation" in lines, lines)
check("...the building named, and its own currency",
      "Bonus objective, Protect the Coal Plant, pays 1 power grid" in lines, lines)
check("...then the total", any(x.startswith("In total, 1 reputation and 1 power grid")
                               for x in lines), lines)
check("the borders come last",
      lines[-1] == "Borders Archival Flats and Remembrance Point", lines[-1])
check("at the end the last line is said again", ctrl(L, DOWN) == lines[-1])
back = [ctrl(L, UP) for _ in range(len(lines))]
check("Ctrl+Up walks back to the name", back[-1] == first, back)

print("buffers_test: it only reads")
moved = L.eval("#pointer")
hooked = L.eval("#hooks")
L.execute("restored, CLOCK = 0, CLOCK + 60")
for k in (DOWN, RIGHT, DOWN, RIGHT, DOWN, RIGHT, DOWN, DOWN, RIGHT, UP, LEFT):
    ctrl(L, k)
check("no hover, click or screen read on any buffer key",
      L.eval("#pointer") == moved, L.eval("#pointer") - moved)
check("nothing left running afterwards", L.eval("#hooks") == hooked)
# The plain arrows do re-read it, through amountFor; these must not.
check("the save is never re-read", L.eval("restored") == 0, L.eval("restored"))
check("the focus has not moved", L.eval("ITBIslandMap.focus") == 1)

print("buffers_test: the other buffers")
L = world()
plain(L, DOWN)
m = ctrl(L, RIGHT)
print("       | " + m)
check("Ctrl+Right names the buffer and reads its first line",
      m.startswith("Available missions. Old Earth Park, pays 1 reputation "
                   "and 1 power grid"), m)
m2 = ctrl(L, DOWN)
print("       | " + m2)
check("the next line is the next open region",
      m2.startswith("The Pasture, pays 1 power grid"), m2)
check("a closed region is not in it", ctrl(L, DOWN) == m2)
c = ctrl(L, RIGHT)
print("       | " + c)
check("the CEO's line is filed under its region",
      c == "CEO briefings. The Pasture. Those batteries matter.", c)
r = ctrl(L, RIGHT)
print("       | " + r)
check("a saved figure is called saved",
      r == "Resources. 5 reputation, from the saved squad, which can be behind", r)
check("one core is a core", ctrl(L, DOWN).startswith("1 reactor core,"))
check("power is the game's own", ctrl(L, DOWN) == "6 power")
check("the buffers wrap round to the region",
      ctrl(L, RIGHT).startswith("Region. Old Earth Park"))
check("and wrap the other way", ctrl(L, LEFT).startswith("Resources. "))
nxt = plain(L, DOWN)
w = ctrl(L, DOWN)
check("moving the focus goes back to that region's own buffer",
      not w.startswith("Resources") and "reactor" not in w, (nxt, w))

print("buffers_test: Page Up and Page Down, for when Ctrl never arrives")
PGUP, PGDN, CTRL_KEY = 13, 14, 15
A, B = world(), world()
plain(A, DOWN), plain(B, DOWN)
walk_a = [ctrl(A, k) for k in (DOWN, DOWN, DOWN, UP, RIGHT, DOWN, UP)]
walk_b = [ctrl(B, k) if k == RIGHT else plain(B, k)
          for k in (PGDN, PGDN, PGDN, PGUP, RIGHT, PGDN, PGUP)]
check("they read the very lines Ctrl+Down and Up read", walk_a == walk_b,
      (walk_a, walk_b))
check("and leave the focus where it was",
      B.eval("ITBIslandMap.focus") == A.eval("ITBIslandMap.focus") == 1)
L = world()
plain(L, DOWN)
moved = L.eval("#pointer")
took, _ = L.eval("function() return press(14, false) end")()
check("they are taken, and nothing is pointed at",
      took is True and L.eval("#pointer") == moved)
L.execute("CONSOLE = true")
took, words = L.eval("function() return press(14, false) end")()
check("the loader's console keeps them", not took and words == "", words)

# His log: one Ctrl+Up came as three plain arrows, up up down.
L = world()
for _ in range(3):
    plain(L, DOWN)
at = L.eval("ITBIslandMap.focus")
took, _ = L.eval("function() return press(15, false) end")()
check("Ctrl on its own is left to the game", not took)
for k in (UP, UP, DOWN):
    plain(L, k)
notes = [x for x in L.eval("logged").values() if "WITHOUT Ctrl" in x]
check("the burst in his log is named in the log", len(notes) == 3, notes)
print("       | " + notes[0])
check("and moves the focus as it did for him",
      L.eval("ITBIslandMap.focus") == at - 1)
L.execute("CLOCK = CLOCK + 60")
plain(L, DOWN)
check("an ordinary arrow is not logged", len([
    x for x in L.eval("logged").values() if "WITHOUT Ctrl" in x]) == 3)

L = world("""T = ITBBuffers.new("t")
  T:add({ key = "a", label = "Missions", build = function()
      return { "the region at the left. Protect it", "6 power" } end })""")
L.execute("T:moveItem(1) T:moveItem(1)")
got = list(L.eval("said").values())[-2:]
check("an unnamed region starts its line with a capital, nothing else moves",
      got == ["Missions. The region at the left. Protect it", "6 power"], got)

print("buffers_test: figures that cannot be trusted")
L = world("SAVED = false")
ctrl(L, LEFT)
r = ctrl(L, DOWN)
check("a save with no squad in it claims no figure", "not known" in r, r)
L = world("REP, CORES = 8, 2")
for _ in range(10):
    plain(L, DOWN)
got = [ctrl(L, LEFT)] + [ctrl(L, DOWN) for _ in range(2)]
check("the figure the arrows read off the bar is preferred",
      "8 reputation, as last read from the top bar" in " ".join(got), got)

print("buffers_test: nothing focused yet")
L = world()
w = ctrl(L, DOWN)
check("the first press names a buffer and its first line",
      w.startswith("Available missions. Old Earth Park"), w)

print("buffers_test: the panel and the mission")
L = world("""ITBIslandMap.rememberBanner(4, "Mission_Normal", 1)
  ITBIslandMap.regionObjs = { [4] = { { id = "Mission_Train_Obj",
      text = "Defend the Train", order = 1 } } }""")
plain(L, DOWN)
got = []
for _ in range(6):
    got.append(ctrl(L, DOWN))
check("a mission with nothing in common with the panel is not believed",
      "Objective, Defend the Train" in got
      and not any("Kill at least" in x or "pays" in x for x in got), got)
L = world()
plain(L, DOWN)
L.execute("""ITBIslandMap.rememberBanner(4, "Mission_Normal", 1)
  ITBIslandMap.regionObjs = { [4] = { { id = "Bonus_Simple_Kill_Five",
      text = "Kill at least 5 Enemies", order = 1 } } }
  ITBIslandMap.regionEnv = { [4] = "TIDAL WAVES" }""")
got = [ctrl(L, DOWN) for _ in range(6)]
check("the weather is a line of its own", "Warning, TIDAL WAVES" in got, got)
check("an objective the panel and the mission share is said once",
      len([x for x in set(got) if "Kill at least" in x]) == 1, got)
L = world("RegionData.region4.state = 2 ITBIslandMap.regionObjs = "
          "{ [4] = { { id = 'Bonus_Simple_Kill_Five', text = 'old' } } }")
plain(L, DOWN)
got = [ctrl(L, DOWN) for _ in range(4)]
check("a region that is done has no objectives",
      not any("bjective" in x for x in got), got)

print("buffers_test: the next island")
L = world("""ITBIslandMap.rememberBanner(4, "Mission_Normal", 1)
  ITBIslandMap.regionObjs = { [4] = { { id = "x", text = "last island" } } }""")
fn = ISLAND[ISLAND.index("local function clearPanelObservations(reason)"):]
fn = fn[:fn.index("\nend\n")]
check("objectives and weather are dropped when the island changes",
      fn.index("I.regionObjs, I.regionEnv = {}, {}") < fn.index("I.bannerFor = here"))

print("buffers_test: what must not change")
L = world(buffers=False)
took, words = L.eval("function() return press(2, true) end")()
check("without the module Ctrl+arrow does what it always did",
      took is True and "Old Earth Park" in words, words)
check("init loads it before the island map",
      INIT.index('"buffers")') < INIT.index('require(self.scriptPath .. "islandmap")'))
code = re.sub(r"--\[\[.*?\]\]|--[^\n]*", "", BUFFERS, flags=re.S)
check("the shared module cannot point, click or capture",
      not re.search(r"hover|click|readRegion|readPips|scheduleHook", code))

print()
if FAILED:
    print("buffers_test: %d FAILED" % len(FAILED))
    raise SystemExit(1)
print("buffers_test: ok")
