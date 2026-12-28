"""Review buffers on every other screen (2.17.0).

    "now introduce this to all screens"

The real screen modules are loaded and installed in the order init.lua does
it, and every press goes through all the hooks they registered, in that
order, behind the one screenbuffers.lua puts first. Shop stock is from his
log; the mechs and weapons are the game's own.
"""
import os
import sys

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
sys.path.insert(0, HERE)
FAILED = []


def read(name):
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
        return h.read()


def check(label, ok, detail=""):
    print("  %s %s%s" % ("ok  " if ok else "FAIL", label,
                         "" if ok else " - " + str(detail)))
    if not ok:
        FAILED.append(label)


WORLD = open(os.path.join(HERE, "mechbuffers_test.py"), encoding="utf-8")\
    .read().split('WORLD = r"""')[1].split('"""')[0]

MODULES = [  # file, global, in the order init.lua installs them
    ("mainmenu", "ITBMainMenu"), ("hangar", "ITBHangar"),
    ("squadselect", "ITBSquadSelect"), ("difficulty", "ITBDifficulty"),
    ("pilotselect", "ITBPilotSelect"), ("islandunlock", "ITBIslandUnlock"),
    ("worldmap", "ITBWorldMap"), ("ceo", "ITBCeo"),
    ("pausemenu", "ITBPauseMenu"), ("missionend", "ITBMissionEnd"),
    ("options", "ITBOptions"), ("languagewindow", "ITBLanguage"),
    ("hotkeyscreen", "ITBHotkeyScreen"), ("profiles", "ITBProfiles"),
    ("newprofile", "ITBNewProfile"), ("pod", "ITBPod"), ("tips", "ITBTips"),
    ("tutorialprompt", "ITBTutorialPrompt"), ("gameover", "ITBGameOver"),
    ("store", "ITBStore"), ("reward", "ITBReward"),
    ("promotion", "ITBPromotion"), ("modcontent", "ITBModContent"),
    ("loaderui", "ITBLoaderUi"), ("testmech", "ITBTestMech"),
    ("dialog", "ITBDialog"), ("achievements", "ITBAchievements"),
    ("customize", "ITBCustomize"), ("uinav", "ITBUiNav"),
    ("screenbrowse", "ITBScreenBrowse"),
]
ALL = [g for _, g in MODULES if g not in ("ITBUiNav", "ITBScreenBrowse")]

SETUP = r"""
KEYS = { "ARROW_UP","ARROW_DOWN","ARROW_LEFT","ARROW_RIGHT","HOME","END","RETURN",
  "RETURN2","ESCAPE","PAGEUP","PAGEDOWN","CTRL_LEFT","CTRL_RIGHT","SHIFT_LEFT",
  "SHIFT_RIGHT","ALT_LEFT","ALT_RIGHT","TAB","F1","F2","F8","p","w","a","s","d" }
SDLKeycodes = setmetatable({}, { __index = function() return -1 end })
for i, k in ipairs(KEYS) do SDLKeycodes[k] = i end
frames, dialogUp = {}, false
sdlext.dialogVisible = function() return dialogUp end
sdlext.getSquadSelectionPage = function() return 1 end
sdlext.isMainMenu = function() return false end
modApi = setmetatable({ scheduleHook = function(_, ms, f) hooks[#hooks+1] = f end,
    events = setmetatable({}, { __index = function(_, name) return {
        subscribe = function(_, f)
            if name == "onFrameDrawStart" then frames[#frames+1] = f end end } end }) },
    { __index = function() return function() end end })
modApi.squadIndices = { 1 }
modApi.getSquadForChoice = function(_, c)
    if c ~= 0 then error("Invalid squad choice") end
    return { name = "Rift Walkers", mechs = { "PunchMech", "TankMech", "ArtiMech" } } end
modApi.hangar = { getSelectedMechs = function() return { "PunchMech", "TankMech", "ArtiMech" } end,
    getSelectedSquad = function() return "Archive_A" end }
function getStartingSquad() error("must not be called by a review key") end
-- The one way anything is spoken, as init.lua has it.
ITBSpeech = setmetatable({
    say = function(t)
        said[#said+1] = t
        if ITBScreenBuffers then ITBScreenBuffers.heard(t) end
    end,
    shotPoint = function(x, y) return x, y end,
    hover = function() pointer[#pointer+1] = "hover" end,
    click = function() pointer[#pointer+1] = "click" end,
    readReputation = function() pointer[#pointer+1] = "read" end,
    readCores = function() pointer[#pointer+1] = "read" end,
    readRegionAndSay = function() pointer[#pointer+1] = "read" end },
    { __index = function() return function(x, y) return x or 0, y or 0 end end })
ITBSpeech.sayf = function(f, ...) ITBSpeech.say(string.format(f, ...)) end
ITBScreenText.visible = function(id)
    for _, e in pairs(ITBScreenText.prev) do if e.id == id then return true end end
    return false end
ITBScreenText.spokenRecently = function() return false end
MISSION = false
ITBBoard = { inMission = function() return MISSION end, typeName = function() return nil end }
TEXT.Squad_Archive_A = "Rift Walkers" TEXT.TipTitle_Archive_A = "Rift Walkers"
SQUAD_ARCHIVE_A = 0
TEXT.Ranged_BackShot_Name = "Rock Accelerator"
TEXT.Ranged_BackShot_Description = "Throw a rock at a tile."
Ranged_BackShot = { Class = "Ranged", Damage = 2, PowerCost = 1, Upgrades = 0 }
function getWeaponList() return { "Prime_Punchmech", "Prime_Smash", "Ranged_BackShot" } end
PunchMech.SkillList = { "Prime_Punchmech" } TankMech.SkillList = { "Brute_Tankmech" }
ArtiMech.SkillList = {}
Profile = { pilots = { "Pilot_Original", "Pilot_Warrior" }, squads = { true } }
SquadData.money = 6
local function entry(t) for _, k in ipairs({"money","cores","power","repair","stock"}) do t[k] = t[k] or 0 end
    t.weapon = t.weapon or "" t.pilot = t.pilot or "" return t end
SquadData.CorpStore = { entry{ weapon="Ranged_BackShot", money=-2 }, entry{ weapon="Prime_Smash", money=-2 },
    entry{}, entry{}, entry{ money=-3, cores=1 }, entry{ money=-1, power=1 } }
Game = { GetPower = function() return { GetValue = function() return 5 end } end,
         GetResist = function() error("no") end }
Settings = { speed = 500, grid = 1 }
"""


def world(up=None, extra=""):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute(WORLD)
    L.execute(SETUP)
    # The gate at the top of load(), then the loader's, then the screens.
    L.execute("""keyhooks[1] = function(k)
        if ITBScreenBuffers == nil then return false end
        local ok, t = pcall(ITBScreenBuffers.key, k) return ok and t == true end
      keyhooks[2] = function(k)
        if ITBLoaderUi and ITBLoaderUi.isOpen() then return ITBLoaderUi.handleKey(k) == true end
        return false end""")
    for f in ("buffers.lua", "weapons.lua", "stats.lua"):
        L.execute(read(f))
    for f, g in MODULES:
        L.execute(read(f + ".lua"))
        L.execute("%s.install()" % g)
    L.execute(read("screenbuffers.lua"))
    L.execute("""OVER = false ITBScreenBuffers.overlay = function() return OVER end
      ITBScreenBuffers.install()
      ONLY = nil
      -- Which screen is up is set here, not worked out from drawn text.
      local mine = frames[#frames]
      function frame() mine() end
      function open(name)
        for _, g in ipairs(ALLMODS) do _G[g].active = false _G[g].focus = 0 end
        ITBDialog.isOpen = function() return name == "ITBDialog" end
        if _G[name or ""] then _G[name].active = true end
        dialogUp = name == "ITBLoaderUi"
        CLOCK = CLOCK + 1 frame() end
      function press(k, ctrl)
        local n, p = #said, #pointer
        local code = SDLKeycodes[k]
        if ctrl then keyhooks[1](SDLKeycodes.CTRL_LEFT) end
        CTRL = ctrl == true
        local by = 0
        for i, h in ipairs(keyhooks) do if h(code) == true then by = i break end end
        CTRL = false frame()
        local out = {} for i = n + 1, #said do out[#out+1] = said[i] end
        return by, table.concat(out, " / "), #pointer - p end""".replace(
        "ALLMODS", "{%s}" % ",".join('"%s"' % g for g in ALL)))
    L.execute(extra)
    if up:
        L.execute("open('%s')" % up)
    return L


def press(L, key, ctrl=False):
    return L.globals().press(key, ctrl)


def buffer(L, label):
    """Ctrl + Right until a buffer called this answers; its first line."""
    for _ in range(12):
        by, said, _ = press(L, "ARROW_RIGHT", True)
        if said.startswith(label + "."):
            return said
    return None


def lines(L):
    out, last = [], None
    for _ in range(60):
        _, said, _ = press(L, "PAGEDOWN")
        if said == last:
            break
        out.append(said)
        last = said
    return out


print("every screen: the keys are taken, read something and press nothing")
for g in ALL:
    L = world(g)
    L.execute("draw({'Some words','More words. '})")
    errs = []
    for key, ctrl in (("PAGEDOWN", 0), ("PAGEUP", 0), ("ARROW_RIGHT", 1),
                      ("ARROW_LEFT", 1), ("ARROW_DOWN", 1), ("ARROW_UP", 1)):
        by, said, moved = press(L, key, bool(ctrl))
        if by != 1 or said == "" or moved != 0 or "could not be read" in said:
            errs.append((key, by, said, moved))
    bad = [x for x in L.globals().logged.values()
           if "failed" in x or "could not be built" in x]
    check(g, not errs and not bad, (errs, bad))
    labels = set()
    for _ in range(12):
        labels.add(press(L, "ARROW_RIGHT", True)[1].split(".")[0])
    print("        " + ", ".join(sorted(labels)))

print("every screen: the plain keys still go where they went")
for g in ALL:
    a, b = world(g), world(g)
    b.execute("keyhooks[1] = function() return false end")
    same = []
    for key in ("ARROW_DOWN", "ARROW_DOWN", "HOME", "ARROW_UP", "END", "p"):
        x, y = press(a, key), press(b, key)
        if g in ("ITBDialog", "ITBTips", "ITBPod", "ITBMissionEnd", "ITBCeo",
                 "ITBPromotion", "ITBIslandUnlock", "ITBTestMech") \
                and key in ("HOME", "END"):
            continue        # a panel: these change buffer there
        if x != y:
            same.append((key, x, y))
    check(g, not same, same)

print("options: a slider keeps the page keys")
L = world("ITBOptions")
press(L, "ARROW_DOWN")
by, said, moved = press(L, "PAGEUP")
check("Page Up moves the slider", by > 1 and "percent" in said and moved == 1,
      (by, said, moved))
by, said, moved = press(L, "PAGEDOWN", True)
check("Ctrl + Page Down reads", by == 1 and moved == 0, (by, said, moved))
press(L, "ARROW_DOWN")
by, said, moved = press(L, "PAGEDOWN")
check("on a tick box Page Down reads", by == 1 and moved == 0, (by, said))

print("the shop")
L = world("ITBStore")
press(L, "ARROW_DOWN")
L.execute("ITBSpeech.say('Rock Accelerator. Throw a rock at a tile. Damage 2')")
got = lines(L)
check("Item is the last thing said, a sentence to a line",
      got == ["Rock Accelerator", "Throw a rock at a tile", "Damage 2"], got)
check("the slot itself is the first line",
      press(L, "PAGEUP") and press(L, "PAGEUP") and
      "Buy weapon 1" in press(L, "PAGEUP")[1], "")
w = buffer(L, "Weapon")
check("Weapon names it", w == "Weapon. Rock Accelerator", w)
got = lines(L)
check("and gives the game's figures", "Damage 2" in got
      and "Needs 1 point of power" in got, got)
o = buffer(L, "On offer")
got = [o] + lines(L)
check("On offer: the filled slots with their prices", got == [
    "On offer. Buy weapon 1, Rock Accelerator, costs 2 reputation",
    "Buy weapon 2, Mercury Fist, costs 2 reputation",
    "Buy supply 1, Reactor Core, costs 3 reputation",
    "Buy supply 2, 1 grid power, costs 1 reputation"], got)
r = [buffer(L, "Resources")] + lines(L)
check("Resources says where a saved figure is from",
      r == ["Resources. 6 reputation, from the saved squad, which can be behind",
            "1 reactor core, from the saved squad, which can be behind",
            "5 power"], r)
L.execute("open(nil) open('ITBStore') ITBStore.repLatest = 4")
r = buffer(L, "Resources")
check("and prefers the one read in the shop",
      r == "Resources. 4 reputation, as last read from the top bar", r)
press(L, "RETURN")
o = buffer(L, "On offer")
check("after an Enter the saved list says it is from before",
      "when the shop opened" in (o or ""), o)

print("moving away and back")
L = world("ITBStore")
press(L, "ARROW_DOWN")
L.execute("ITBSpeech.say('First thing.')")
press(L, "ARROW_DOWN")
L.execute("ITBSpeech.say('Second thing.')")
got = lines(L)
check("the item before is gone", got == ["Second thing"], got)
press(L, "ARROW_RIGHT", True)
press(L, "ARROW_DOWN")
L.execute("ITBSpeech.say('Third thing.')")
by, said, _ = press(L, "PAGEDOWN")
check("moving goes back to the Item buffer", said == "Third thing", said)
L.execute("ITBSpeech.say('Fourth thing.')")
by, said, _ = press(L, "PAGEDOWN")
check("a line that comes late is added", said == "Fourth thing", said)

print("choosing a squad")
L = world("ITBHangar")
m = [buffer(L, "Mechs")] + lines(L)
check("each mech, then its weapon", m[0] ==
      "Mechs. Combat Mech, Prime Class Weapon, 3 health, 3 move"
      or m[0].startswith("Mechs. Combat Mech"), m)
check("with the weapon's own lines", any(
    x.startswith("Titan Fist.") and "Upgrade 1." in x for x in m), m)
L = world("ITBSquadSelect")
for _ in range(3):
    press(L, "ARROW_DOWN")
m = buffer(L, "Mechs")
check("the squad window describes the squad in slot 3",
      (m or "").startswith("Mechs. Combat Mech"), m)
press(L, "ARROW_DOWN")
check("a squad it cannot look up has no Mechs buffer",
      buffer(L, "Mechs") is None, "")

print("pilots")
L = world("ITBPilotSelect")
p = [buffer(L, "Unlocked pilots")] + lines(L)
check("name, ability and what it does", len(p) == 2 and p[0].startswith(
    "Unlocked pilots. Gana. Preemptive Strike. Deploy anywhere"), p)

print("achievements")
L = world("ITBAchievements", """
  ITBAchievements.items = function() return {
    { kind = "squad", name = "Rift Walkers, 1 of 2 done", squad = { ids = { "A", "B" } } },
    { kind = "squad", name = "Rusting Hulks, locked", squad = { locked = true, ids = { "C" } } } } end
  ITBAchievements.lineFor = function(id) return "Achievement " .. id end
  function ITBAchievements.move(step) ITBAchievements.focus = ITBAchievements.focus + step end""")
press(L, "ARROW_DOWN")
a = [buffer(L, "Achievements")] + lines(L)
check("the focused squad's own", a == ["Achievements. Achievement A",
                                       "Achievement B"], a)
press(L, "ARROW_DOWN")
check("and none for a locked squad", buffer(L, "Achievements") is None, "")

print("wired into init.lua")
init = read("init.lua")
load = init.index("function speechMod:load(")
gate = init.index("pcall(ITBScreenBuffers.key, keycode)")
check("ahead of the loader's gate and every module", load < gate
      < init.index("ITBLoaderUi.handleKey(keycode)", load)
      < init.index("require(self.scriptPath ..", load), gate)
check("what is spoken reaches it",
      "pcall(ITBScreenBuffers.heard, text)" in init, "")

print("a panel")
L = world()
L.execute("""ITBMissionEnd.active = true
  ITBSpeech.say('Mission complete. 3 of 4 objectives. The grid held.') frame()""")
by, said, _ = press(L, "PAGEDOWN")
check("what it said as it opened starts at its first line",
      said == "Message. Mission complete", said)
check("then the next", press(L, "PAGEDOWN")[1] == "3 of 4 objectives", "")
by, said, _ = press(L, "END")
check("End changes buffer there", by == 1 and "." in said, (by, said))

print("in a mission")
L = world(None, "MISSION = true")
L.execute("open(nil)")
for key, ctrl in (("PAGEDOWN", 0), ("END", 0), ("HOME", 0), ("ARROW_RIGHT", 1)):
    by, said, _ = press(L, key, bool(ctrl))
    check("%s%s is left to the fight" % ("Ctrl + " if ctrl else "", key),
          by != 1, (by, said))
L.execute("OVER = true draw({'Vek Emerging', 'Press on'})")
by, said, _ = press(L, "PAGEDOWN")
check("an unknown panel over the board is read", by == 1 and
      said == "Screen. Vek Emerging Press on", (by, said))
L.execute("ITBDeploy = { ready = function() return true end } ")
check("while landing, Page Down still steps the tiles",
      press(L, "PAGEDOWN")[0] != 1, "")

print("the screens with buffers of their own")
for g in ("ITBMechScreen", "ITBIslandMap"):
    L = world("ITBTips")
    L.execute("%s = { active = true }" % g)
    check(g + " keeps its keys", press(L, "PAGEDOWN")[0] != 1, "")

print("typing and binding")
L = world("ITBNewProfile", "ITBNewProfile.typing = true")
check("a name being typed keeps every key", press(L, "PAGEDOWN")[0] != 1, "")
L = world("ITBHotkeyScreen", "ITBHotkeyScreen.waiting = {}")
check("so does a hotkey being chosen",
      press(L, "ARROW_RIGHT", True)[0] != 1, "")

print("what is not about the item")
L = world("ITBStore")
press(L, "ARROW_DOWN")
press(L, "F8")
L.execute("ITBSpeech.say('Everything on the screen.')")
got = lines(L)
check("what a function key read is left out",
      not any("Everything" in x for x in got), got)
got2 = lines(L)
check("and so is what the buffers said", len(got2) <= len(got), got2)

print("sentences")
L = world()
f = L.globals().ITBScreenBuffers.sentencesForTest
for t, want in (
    ("8 of 24. Titan Fist, Buy weapon 1", 1),
    ("R.S.T. Weather manipulators. They fly.", 2),
    ("Archive, Inc. CEO Dewey Alms. Environment, Temperate", 3),
    ("Detonate it, e.g. here", 1),
    ("Range 1.5 tiles! Ready?", 2),
    ("1. Start Simulation", 1)):
    n = len(list(f(t).values()))
    check(t, n == want, list(f(t).values()))

if FAILED:
    print("screenbuffers_test: FAIL (%d)" % len(FAILED))
    sys.exit(1)
print("screenbuffers_test: ok")
