#!/usr/bin/env python3
"""
2.13.2: the Customize Squad screen, and the traveler's mech.

    "fix picking the custom squad, and picking the mech for the traveler"

2.13.1 made Edit Squad reachable and his 21:27 log shows it working:

    21:27:26  window [Customize_Instructions] shown
    21:27:27  burst of 8 strings: Left-click to add a Mech, Right-click to
              remove a Mech | Customize Squad | Prime | Brute | Ranged |
              Science | CONFIRM | You must select 3 Mechs to Continue
    21:27:27  recustom click at render (900,446) WORKED

So the screen opened and nothing owned it. And the traveler's mech stop
was pointing at the pilot's portrait:

    21:28:31  travMech click at render (211,587) had NO visible effect

Positions here were measured from his two screenshots, and both
measurements were checked against a point already known to work.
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


def rig(open_screen=True):
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_OPEN"] = open_screen
    runtime.execute("""
        logs = {}
        spoken = {}
        clicks = {}
        rights = {}
        hovers = {}
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function(t) spoken[#spoken + 1] = tostring(t) end,
            click = function(x, y) clicks[#clicks + 1] = x .. "," .. y end,
            rightClick = function(x, y) rights[#rights + 1] = x .. "," .. y end,
            hover = function(x, y) hovers[#hovers + 1] = x .. "," .. y end,
        }
        ITBSpeech.sayf = function(f, ...)
            local ok, s = pcall(string.format, f, ...)
            spoken[#spoken + 1] = ok and s or tostring(f)
        end
        ITBScreenText = {
            prev = {}, raw = function() return nil end,
            visible = function(id)
                return id == "Customize_Instructions" and PY_OPEN or false
            end,
            hush = function() end,
            quiet = function(f, ...) return f(...) end,
        }
        ITBBoard = {}
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
        --[[ The real one runs the work a moment later; here it runs
             it at once, so a press can be followed all the way to what
             it says. delays records what was asked for. --]]
        delays = {}
        modApi.scheduleHook = function(self, ms, fn)
            delays[#delays + 1] = ms
            fn()
        end
        modApi.hangar = { isWindowState = function() return true end }
        sdlext = { addPreKeyDownHook = function() end }
        SDLKeycodes = { ARROW_UP = 1, ARROW_DOWN = 2, ARROW_LEFT = 3,
            ARROW_RIGHT = 4, HOME = 5, END = 6, RETURN = 13, RETURN2 = 14,
            ESCAPE = 27, DELETE = 127, BACKSPACE = 8 }

        function ScreenSizeX() return 1280 end
        function ScreenSizeY() return 721 end

        --[[ The game's own squad list, copied from scripts/squad.lua,
             gaps and all: ret[1] the name, mechs at 3, 6 and 9. The Mod
             Loader's replacement packs them instead, and the module has
             to read either. --]]
        local SQUADS = {
            [0]  = { "Squad_Archive_A",  "PunchMech", "TankMech", "ArtiMech" },
            [1]  = { "Squad_Rust_A",     "JetMech", "RocketMech", "PulseMech" },
            [2]  = { "Squad_Pinnacle_A", "LaserMech", "ChargeMech", "ScienceMech" },
            [3]  = { "Squad_Detritus_A", "ElectricMech", "WallMech", "RockartMech" },
            [4]  = { "Squad_Archive_B",  "JudoMech", "DStrikeMech", "GravMech" },
            [5]  = { "Squad_Rust_B",     "FlameMech", "IgniteMech", "TeleMech" },
            [6]  = { "Squad_Pinnacle_B", "GuardMech", "MirrorMech", "IceMech" },
            [7]  = { "Squad_Detritus_B", "LeapMech", "UnstableTank", "NanoMech" },
            [10] = { "Squad_Secret",     "BeetleMech", "HornetMech", "ScarabMech" },
            [11] = { "Squad_Bomber",     "PierceMech", "BomblingMech", "ExchangeMech" },
            [12] = { "Squad_Spiders",    "BulkMech", "ScorpioMech", "FourwayMech" },
            [13] = { "Squad_Mist",       "NeedleMech", "SmokeMech", "SupermanMech" },
            [14] = { "Squad_Heat",       "InfernoMech", "DoubletankMech", "NapalmMech" },
            [15] = { "Squad_Cataclysm",  "BottlecapMech", "TrimissileMech", "HydrantMech" },
        }
        function getStartingSquad(choice)
            local s = SQUADS[choice]
            if s == nil then return { "" } end
            local ret = { s[1] }
            for i = 1, 3 do ret[3 + (i - 1) * 3] = s[1 + i] end
            return ret
        end

        --[[ Class comes from the pawn's own table, as in pawns.lua. --]]
        local CLASSES = {
            PunchMech = "Prime",    TankMech = "Brute",      ArtiMech = "Ranged",
            JetMech = "Brute",      RocketMech = "Ranged",   PulseMech = "Science",
            LaserMech = "Prime",    ChargeMech = "Brute",    ScienceMech = "Science",
            ElectricMech = "Prime", WallMech = "Brute",      RockartMech = "Ranged",
            JudoMech = "Prime",     DStrikeMech = "Ranged",  GravMech = "Science",
            FlameMech = "Prime",    IgniteMech = "Ranged",   TeleMech = "Science",
            GuardMech = "Prime",    MirrorMech = "Brute",    IceMech = "Ranged",
            LeapMech = "Prime",     UnstableTank = "Brute",  NanoMech = "Science",
            BeetleMech = "TechnoVek", HornetMech = "TechnoVek", ScarabMech = "TechnoVek",
            PierceMech = "Brute",   BomblingMech = "Ranged", ExchangeMech = "Science",
            BulkMech = "Brute",     ScorpioMech = "Ranged",  FourwayMech = "Science",
            NeedleMech = "Brute",   SmokeMech = "Ranged",    SupermanMech = "Science",
            InfernoMech = "Prime",  DoubletankMech = "Brute", NapalmMech = "Science",
            BottlecapMech = "Prime", TrimissileMech = "Ranged", HydrantMech = "Science",
        }
        for id, class in pairs(CLASSES) do _G[id] = { Class = class } end

        --[[ Display names, from text_pawns.lua and text.lua. --]]
        local WORDS = {
            PunchMech = "Combat Mech",   TankMech = "Cannon Mech",
            ArtiMech = "Artillery Mech", LaserMech = "Laser Mech",
            ElectricMech = "Lightning Mech", JudoMech = "Judo Mech",
            RocketMech = "Rocket Mech",  RockartMech = "Boulder Mech",
            DStrikeMech = "Siege Mech",  IgniteMech = "Meteor Mech",
            FlameMech = "Flame Mech",    GuardMech = "Aegis Mech",
            LeapMech = "Leap Mech",
            TipTitle_Archive_A = "Rift Walkers",
            TipTitle_Rust_A = "Rusting Hulks",
            TipTitle_Pinnacle_A = "Zenith Guard",
            TipTitle_Detritus_A = "Blitzkrieg",
            TipTitle_Archive_B = "Steel Judoka",
            TipTitle_Rust_B = "Flame Behemoths",
            TipTitle_Pinnacle_B = "Frozen Titans",
            TipTitle_Detritus_B = "Hazardous Mechs",
        }
        function GetText(id) return WORDS[id] or id end

        --[[ The game's own unlock record. Rift Walkers is squads[1]:
             modApi:squadChoice2Index turns choice 0 into index 1. --]]
        --[[ His own record, from the 18:37 log, and it matches his
             screenshot on all nine Prime slots: Rift Walkers, Zenith
             Guard, Blitzkrieg and Flame Behemoths in colour, Steel
             Judoka, Frozen Titans, Hazardous Mechs, Heat Sinkers and
             Cataclysm as black silhouettes. --]]
        Profile = { last_custom = {}, squads = {
            true,  true,  true,  true,  false, true,  false,
            false, true,  true,  false, false, false, false } }
        modApi.squadChoice2Index = function(self, choice)
            if choice >= 10 then return choice - 1 end
            return choice + 1
        end
        modApi.squadIndices = {}
    """)
    runtime.execute(real_shot_point())
    for name in ("customize.lua", "hangar.lua"):
        with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
            runtime.execute(h.read())
    return runtime


print("customize_test: the Customize Squad screen")

runtime = rig()

# -- 1. the stops are the ones the screen has ---------------------------
# Four tabs, twelve slots, CONFIRM. Two rows and not three: a third row
# would fall at y 647 and the tabs start at 613.
n = runtime.eval("#ITBCustomize.items()")
check("seventeen stops: four tabs, twelve slots, confirm", n == 17,
      "%r" % (n,))

runtime.execute("""
    kinds = {}
    for _, it in ipairs(ITBCustomize.items()) do
        kinds[it.kind] = (kinds[it.kind] or 0) + 1
    end
""")
for kind, want in (("tab", 4), ("slot", 12), ("confirm", 1)):
    got = runtime.eval("kinds.%s" % kind)
    check("%d %s stop(s)" % (want, kind), got == want, repr(got))

runtime.execute("""
    tabs = {}
    for _, it in ipairs(ITBCustomize.items()) do
        if it.kind == "tab" then tabs[#tabs + 1] = it.label end
    end
""")
tabs = [str(v) for v in runtime.eval("tabs").values()]
check("the tabs are the four the game drew",
      tabs == ["Prime class", "Brute class", "Ranged class",
               "Science class"],
      "%r - the burst says Prime | Brute | Ranged | Science" % (tabs,))

# -- 2. every stop lands on the screen ----------------------------------
runtime.execute("""
    offs = {}
    for i, it in ipairs(ITBCustomize.items()) do
        offs[i] = it.dx .. "," .. it.dy
    end
""")
pairs_ = [str(v) for v in runtime.eval("offs").values()]
bad = []
for p in pairs_:
    dx, dy = (int(v) for v in p.split(","))
    # Scaled to his 1280 by 721 the way the hangar scales.
    x = 640 + dx * (721 / 1080.0)
    y = 360.5 + dy * (721 / 1080.0)
    if not (0 < x < 1280 and 0 < y < 721):
        bad.append((p, round(x), round(y)))
check("every stop falls inside the screen", not bad, str(bad))

# -- 3. the columns keep the pitch the screenshot showed ----------------
# Slot frames at x 356-519 and 558-722 give centres 437.5 and 640, a
# pitch of 202.5 across six columns.
runtime.execute("""
    cols = {}
    for _, it in ipairs(ITBCustomize.items()) do
        if it.kind == "slot" and it.row == 1 then cols[#cols+1] = it.dx end
    end
""")
cols = [int(v) for v in runtime.eval("cols").values()]
gaps = [cols[i + 1] - cols[i] for i in range(len(cols) - 1)]
check("six columns at an even pitch", len(cols) == 6 and
      all(200 <= g <= 205 for g in gaps), "cols %r gaps %r" % (cols, gaps))

# -- 4. Enter adds, Delete removes -------------------------------------
runtime.execute("ITBCustomize.focus = 5; ITBCustomize.press(false)")
check("Enter sends a left click",
      len(list(runtime.eval("clicks").values())) == 1
      and len(list(runtime.eval("rights").values())) == 0, "")

runtime.execute("rights = {}; clicks = {}; ITBCustomize.press(true)")
check("Delete sends a right click",
      len(list(runtime.eval("rights").values())) == 1
      and len(list(runtime.eval("clicks").values())) == 0,
      "the game says: Right-click to remove a Mech")

with open(os.path.join(SCRIPTS, "customize.lua"), encoding="utf-8") as h:
    body = re.sub(r"--\[\[.*?--\]\]", "", h.read(), flags=re.S)
check("Backspace is not taken",
      "SDLKeycodes.BACKSPACE" not in body,
      "his Settings.hotkeys has 8=RESET_TURN")
check("a slot with no mech in it is called empty, not 'nothing here'",
      "nothing here" not in body and "empty" in body,
      "the order the game lays mechs out in is the game's own squad "
      "order, so a slot is only empty when the class runs out")

# -- 5. the right click exists at all ----------------------------------
with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
check("ITBSpeech.rightClick was added",
      "function ITBSpeech.rightClick" in init, "")
check("and it sends its own command, not the click one",
      'writeLine("b"' in init, "")

companion = os.path.join(SCRIPTS, "..", "speak.ps1")
with open(companion, encoding="utf-8") as h:
    ps = h.read()
check("the companion understands that command",
      "'b'     { DoClick $parts[2] $false $true }" in ps, "")
check("and really presses the right button",
      "RIGHTDOWN = 0x0008" in ps and "RightClickAt" in ps, "")

# -- 6. the three stops above Change Squad ------------------------------
#
# 2.13.2 called them the squad's mechs, measured off a screenshot of a
# custom squad that had none chosen yet. His 21:43 log says what they
# really are, because the game drew a tooltip as the pointer arrived:
#
#   travMech1 click at render (908,244) ... NO visible effect
#     burst: Mech Specialist | Beat the game with 3 of the same Mech
#   travMech3 click at render (1057,244) ... NO visible effect
#     burst: Island Secure | Complete the first Corporate Island
#
# Achievements. Clicking one does nothing, three times over.
runtime = rig()
runtime.execute("""
    keys = {}
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key then keys[#keys + 1] = it.key end
    end
""")
keys = [str(v) for v in runtime.eval("keys").values()]
check("nothing claims to be the traveler's mech any more",
      not any(k.startswith("travMech") for k in keys),
      "%r - clicking an achievement will never place a pilot" % (keys,))
check("the three stops say what the log proves they are",
      all(("squadAch%d" % n) in keys for n in (1, 2, 3)), "%r" % (keys,))

runtime.execute("""
    labels = {}
    for _, it in ipairs(ITBHangar.itemsForTest()) do
        if it.key and it.key:find("squadAch") then
            local ok, w = pcall(it.label)
            labels[#labels + 1] = ok and w or "?"
        end
    end
    a1 = ITBHangar.pointForTest("squadAch1")
    a3 = ITBHangar.pointForTest("squadAch3")
""")
labels = [str(v) for v in runtime.eval("labels").values()]
check("and they are called achievements",
      all("achievement" in l.lower() for l in labels), str(labels))

# The positions were never the problem: the game answered every one of
# them with a tooltip. Only the name was wrong.
# 2.13.22 rounds a pixel differently - 1056 where the log says 1057 -
# so the check is that they are still on those two pictures, not that
# the rounding is unchanged.
a1x, a3x = int(runtime.eval("a1.x")), int(runtime.eval("a3.x"))
check("the positions his log reached are kept",
      abs(a1x - 908) <= 2 and abs(a3x - 1057) <= 2,
      "(%d and %d) - log: travMech1 at render (908,244), travMech3 at "
      "(1057,244)" % (a1x, a3x))

# -- 7. the unlock line is not evidence of anything --------------------
#
# 2.13.6. His 18:37 log hovered Combat Mech and the game drew:
#   Locked Mech. Unlock the Squad "Rift Walkers" to use this Mech.
#   Combat Mech
# The screenshot from that same screen shows Combat Mech sitting in his
# squad, framed in green with an x1 badge. So the game formats that line
# for every slot, and reading it as a refusal called every available mech
# locked and every successful press a failure.
runtime = rig()
runtime.execute("""
    ITBScreenText.prev = {
        a = { text = 'Locked Mech', order = 1 },
        b = { text = 'Unlock the Squad "Rift Walkers" to use this Mech',
              order = 2 },
        c = { text = 'Combat Mech', order = 3 },
        d = { text = 'PASSIVE', order = 4 },
    }
    ITBCustomize.active = true
    ITBCustomize.focus = 5
    spoken = {}
    local slot
    for _, it in ipairs(ITBCustomize.items()) do
        if it.kind == "slot" then slot = it break end
    end
    ITBCustomize.readAfterHoverForTest(slot, {}, 5)
""")
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("a mech his profile owns is not called locked by the tooltip",
      "Locked" not in said,
      "%r - Combat Mech was in his squad when the game drew that line"
      % (said,))
check("the unlock line itself is never read out",
      "Unlock the Squad" not in said, repr(said))
check("but the rest of the tooltip still comes through",
      "PASSIVE" in said,
      "%r - that is the mech's own weapon, and it is worth hearing"
      % (said,))

# The verdict comes from the record instead, at the stop itself.
runtime.execute("""
    ITBCustomize.focus = 0
    spoken = {}
    ITBCustomize.move(5)     -- the four tabs, then slot 1
""")
first = [str(v) for v in runtime.eval("spoken").values()]
check("slot one is named and not called locked",
      first and "Combat Mech, Rift Walkers" in first[0]
      and "Locked" not in first[0],
      "%r - squads[1] is true" % (first,))

runtime.execute("""
    ITBCustomize.focus = 0
    spoken = {}
    ITBCustomize.move(8)     -- four tabs, then slot 4: Judo Mech
""")
fourth = [str(v) for v in runtime.eval("spoken").values()]
check("slot four is called locked, from Profile.squads",
      fourth and "Judo Mech" in fourth[0] and "Locked" in fourth[0],
      "%r - squads[5] is false, and his screenshot draws that one as a "
      "black silhouette" % (fourth,))

# -- 8. a press answers with what the screen did -----------------------
#
# He pressed Combat Mech at 18:37:43 and Flame Mech at 18:38:04. Both
# went in, and both were reported as "Locked. Not added".
with open(os.path.join(SCRIPTS, "customize.lua"), encoding="utf-8") as h:
    body = re.sub(r"--\[\[.*?--\]\]", "", h.read(), flags=re.S)

check("nothing is decided from the tooltip's refusal any more",
      "lastLockedAt" not in body,
      "the game draws that line over slots that are in the squad")
check("a press compares the frames before and after",
      "readChosen" in body and "added" in body and "removed" in body,
      "the green frame is the only thing that says what happened")
check("and it never claims to know when the screen could not be read",
      "I could not read the screen" in body, "")

# The false claim of success. In 2.13.3 it fired three times with
# nothing chosen, read off a line the game had simply not redrawn. It is
# allowed back only because the squad's own three slots now answer it.
check("a full squad is claimed from the squad's own slots",
      "squadCount >= 3" in body,
      "17:23:47, 17:24:35 and 17:24:38 all claimed three mechs were "
      "chosen when none were")
check("and nothing is decided from visible() on one frame",
      'visible("Hangar_Num_Mech_Error")' not in body,
      "a line not redrawn this frame is not a finished squad")

check("a press is never silent",
      '"No change"' in body,
      "silence is what made him press the same slot six times")

# -- 9. the count comes from the game or not at all --------------------
runtime = rig()
runtime.execute("Profile = { last_custom = { 'a', 'b' } }")
check("two chosen reads as two",
      runtime.eval("ITBCustomize.chosenCount()") == 2, "")
runtime.execute("Profile = { last_custom = {} }")
check("an empty one gives no number at all",
      runtime.eval("ITBCustomize.chosenCount()") is None,
      "his 20:13 log has last_custom empty on opening and empty after "
      "all six presses, so a zero from it proves nothing")
runtime.execute("Profile = { }")
check("with nothing to read it gives no number rather than a wrong one",
      runtime.eval("ITBCustomize.chosenCount()") is None,
      "the game's own counter never changed in his log, so it cannot be "
      "trusted to count down either")
runtime.execute("Profile = { last_custom = { 1, 2, 3, 4, 5 } }")
check("a shape that cannot be a squad of three is refused",
      runtime.eval("ITBCustomize.chosenCount()") is None,
      "last_custom is engine-side and its shape is not yet known")

check("and it is written to the log so the shape can be learned",
      "Profile.last_custom" in body and "logCustom" in body, "")

# -- 10. the slots are named from the game's own squad list -------------
#
# 2.13.5. A tab holds one entry per squad that owns a mech of that
# class, in squad order. Both of his logs are predicted by it.
runtime = rig()

runtime.execute("""
    prime = {}
    for i, e in ipairs(ITBCustomize.classListForTest("Prime")) do
        prime[i] = e.mechWord .. " / " .. e.squadWord
    end
    ranged = {}
    for i, e in ipairs(ITBCustomize.classListForTest("Ranged")) do
        ranged[i] = e.mechWord .. " / " .. e.squadWord
    end
""")
prime = [str(v) for v in runtime.eval("prime").values()]
ranged = [str(v) for v in runtime.eval("ranged").values()]

# 20:13 log, Prime tab:
#   Mech 1 ... Rift Walkers ... Combat Mech
#   Mech 2 ... Zenith Guard ... Laser Mech
#   Mech 3 ... Blitzkrieg ... Lightning Mech
#   Mech 4 ... Steel Judoka
for n, want in ((1, "Combat Mech / Rift Walkers"),
                (2, "Laser Mech / Zenith Guard"),
                (3, "Lightning Mech / Blitzkrieg"),
                (4, "Judo Mech / Steel Judoka")):
    got = prime[n - 1] if len(prime) >= n else None
    check("Prime slot %d is %s, as his 20:13 log read it" % (n, want),
          got == want, repr(got))

# The four his screenshot draws in colour, and only those four.
runtime.execute("""
    mine = {}
    for i, e in ipairs(ITBCustomize.classListForTest("Prime")) do
        if e.unlocked ~= false then mine[#mine + 1] = i .. "=" .. e.mechWord end
    end
""")
mine = [str(v) for v in runtime.eval("mine").values()]
check("the record says four Prime mechs are his, as the screenshot draws",
      mine == ["1=Combat Mech", "2=Laser Mech", "3=Lightning Mech",
               "5=Flame Mech"],
      "%r - slots 4, 6, 7, 8 and 9 are black silhouettes in his "
      "screenshot" % (mine,))

check("Rusting Hulks is not in the Prime tab at all",
      not any("Rusting Hulks" in e for e in prime),
      "JetMech is a Brute, so that squad has no Prime mech - which is "
      "why the game put Zenith Guard at slot 2")

# 17:23 log, a different tab:
#   Mech 2 ... Rusting Hulks ... Rocket Mech
#   Mech 3 ... Blitzkrieg ... Boulder Mech
#   Mech 5 ... Flame Behemoths ... Meteor Mech
for n, want in ((2, "Rocket Mech / Rusting Hulks"),
                (3, "Boulder Mech / Blitzkrieg"),
                (5, "Meteor Mech / Flame Behemoths")):
    got = ranged[n - 1] if len(ranged) >= n else None
    check("Ranged slot %d is %s, as his 17:23 log read it" % (n, want),
          got == want, repr(got))

# No tab can hold more than the twelve slots the screen has.
runtime.execute("""
    sizes = {}
    for _, c in ipairs({ "Prime", "Brute", "Ranged", "Science" }) do
        sizes[c] = #ITBCustomize.classListForTest(c)
    end
""")
sizes = {k: int(v) for k, v in runtime.eval("sizes").items()}
check("every tab fits in the twelve slots",
      all(0 < n <= 12 for n in sizes.values()), str(sizes))

# A stop says the mech and its squad before the cursor even gets there.
runtime.execute("""
    first = nil
    for _, it in ipairs(ITBCustomize.items()) do
        if it.kind == "slot" then first = it.label break end
    end
""")
check("a slot is named before it is hovered",
      str(runtime.eval("first")) == "Combat Mech, Rift Walkers",
      repr(runtime.eval("first")))

# -- 11. the green frame, read off his own screenshot ------------------
#
# 2.13.6. The frame of a chosen mech is at the slot centre minus 82, and
# these are the colours his 18:38:43 screenshot really holds there:
#
#   slot 1 Combat Mech   avg 45,86,55   peak 100,225,100   chosen
#   slot 5 Flame Mech    avg 44,83,54   peak 100,225,100   chosen
#   every other slot     avg 23,28,40   peak  47,60,79     not chosen
runtime = rig()

g = runtime.eval("ITBCustomize.greennessForTest")
chosen_peak = g(runtime.eval("({100, 225, 100})"))
plain_peak = g(runtime.eval("({47, 60, 79})"))
chosen_avg = g(runtime.eval("({45, 86, 55})"))
check("a chosen frame reads as green",
      chosen_peak > 40 and chosen_avg > 0,
      "peak %r avg %r" % (chosen_peak, chosen_avg))
check("an empty frame does not",
      plain_peak < 0, "%r" % (plain_peak,))
check("and the two are nowhere near each other",
      chosen_peak - plain_peak > 100,
      "%r against %r leaves no room for a threshold argument"
      % (chosen_peak, plain_peak))

# The points sampled are the frames, in his 1920 by 1080 measurements.
runtime.execute("pts = ITBCustomize.framePointsForTest(9)")
pts = [[int(v) for v in pt.values()]
       for pt in runtime.eval("pts").values()]
check("nine slots give nine points", len(pts) == 9, repr(pts))
check("slot one is sampled at 356,259, where his screenshot has the "
      "green frame",
      pts[0] == [356, 259],
      "%r - the frame runs x 355 to 520 with its centre at 437" % (pts[0],))
check("slot five is sampled at 1166,259, the other chosen one",
      pts[4] == [1166, 259],
      "%r - that frame runs x 1166 to 1330" % (pts[4],))
check("the second row is sampled too",
      pts[6] == [356, 453], repr(pts[6]))

# The whole read, driven through a stand-in companion.
runtime.execute("""
    --[[ The last three points of any ask are the squad's own slots.
         His screenshot has two mechs in them and the third flat. --]]
    SQUAD_FULL = { avg = {73, 80, 68}, peak = {131, 101, 98} }
    SQUAD_EMPTY = { avg = {35, 42, 59}, peak = {35, 42, 59} }
    ITBSpeech.readColours = function(points, onDone)
        local out = {}
        local frames = #points - 3
        for i = 1, frames do
            if i == 1 or i == 5 then
                out[i] = { avg = {45, 86, 55}, peak = {100, 225, 100} }
            else
                out[i] = { avg = {23, 28, 40}, peak = {47, 60, 79} }
            end
        end
        out[frames + 1] = SQUAD_FULL
        out[frames + 2] = SQUAD_FULL
        out[frames + 3] = SQUAD_EMPTY
        onDone(out)
    end
    ITBCustomize.active = true
    got = nil
    ITBCustomize.readChosen(function(chosen, count)
        got = count
        inOne = chosen[1]; inTwo = chosen[2]; inFive = chosen[5]
    end)
""")
check("the read finds the two mechs his screenshot shows",
      runtime.eval("got") == 2, repr(runtime.eval("got")))
check("and it is the right two",
      runtime.eval("inOne") is True and runtime.eval("inFive") is True
      and runtime.eval("inTwo") is False, "")

# A stop then says so without waiting for anything.
runtime.execute("""
    ITBCustomize.focus = 0
    spoken = {}
    ITBCustomize.move(5)
""")
said = [str(v) for v in runtime.eval("spoken").values()]
check("a mech already in the squad says so at the stop",
      said and "In your squad" in said[0], repr(said))

# The squad's own slots answer the count, whichever tab is showing.
check("two mechs in the squad slots read as two of three",
      "2 of three chosen" in str(runtime.eval("ITBCustomize.tabSummary()")),
      repr(runtime.eval("ITBCustomize.tabSummary()")))
runtime.execute("ITBCustomize.squadCount = 3")
check("and three is where Confirm is called ready",
      "Confirm is ready" in str(runtime.eval("ITBCustomize.tabSummary()")),
      repr(runtime.eval("ITBCustomize.tabSummary()")))

# With the screen unreadable it falls back to adding up the tabs, and
# still never counts a tab it has not seen.
runtime.execute("ITBCustomize.squadCount = nil")
check("one tab read is not three tabs guessed",
      runtime.eval("ITBCustomize.totalChosen()") is None,
      "Brute, Ranged and Science have not been looked at")
runtime.execute("""
    ITBCustomize.chosenByTab = { Prime = 2, Brute = 1, Ranged = 0,
        Science = 0 }
""")
check("and once every tab is read the whole squad is known",
      runtime.eval("ITBCustomize.totalChosen()") == 3, "")

# -- 12. the pointer's own colours, and what a press really did -------
#
# 2.13.7. His 22:08 log, with the cursor resting on the slot he had just
# pressed and the game's tooltip spilling over the two beside it:
#
#   22:08:48  1=5D6038/FFFF64  2=0D0F17/0E1018  3=191E2B/495C79
#   22:09:21  3=2B5435/64E164  (cursor down on Confirm)
#
# FFFF64 is the yellow a frame goes under the pointer. 64E164 is the
# green of a mech in the squad.
runtime = rig()
g = runtime.eval("ITBCustomize.greennessForTest")
green = g(runtime.eval("({100, 225, 100})"))
yellow = g(runtime.eval("({255, 255, 100})"))
dark = g(runtime.eval("({14, 16, 24})"))
blue = g(runtime.eval("({73, 92, 121})"))
check("the green of a chosen mech still counts",
      green > 60, "%r" % (green,))
check("the yellow under the pointer does not",
      yellow < 60,
      "%r - this is the one that called every press a success" % (yellow,))
check("nor the tooltip the pointer drags over its neighbours",
      dark < 60 and blue < 60, "%r %r" % (dark, blue))

# The pointer is moved out of the grid for the read and put back.
runtime.execute("""
    hovers = {}
    ITBSpeech.hover = function(x, y) hovers[#hovers + 1] = x .. "," .. y end
    ITBSpeech.readColours = function(points, onDone)
        atRead = hovers[#hovers]
        local out = {}
        for i = 1, #points - 3 do out[i] = { avg = {24, 29, 41},
            peak = {47, 60, 79} } end
        for i = #points - 2, #points do
            out[i] = { avg = {35, 42, 59}, peak = {35, 42, 59} }
        end
        onDone(out)
    end
    ITBCustomize.active = true
    ITBCustomize.focus = 5
    ITBCustomize.readChosen(function() end)
""")
park = str(runtime.eval("atRead"))
back = str(runtime.eval("hovers")[len(runtime.eval("hovers"))])
# Within a pixel: 180,121 where the old arithmetic gave 179,120.
def near_pair(text, want, tol=2):
    try:
        gx, gy = [float(v) for v in str(text).split(",")]
    except ValueError:
        return False
    return abs(gx - want[0]) <= tol and abs(gy - want[1]) <= tol


check("the pointer is out of the grid when the colours are taken",
      near_pair(park, (179, 120)),
      "%r - the panel's empty top left, in render pixels" % (park,))
check("and it goes back to the slot afterwards",
      near_pair(back, (292, 173)),
      "%r - slot one, where the arrows had left it" % (back,))

# A press on an empty slot says what it did.
runtime = rig()
runtime.execute("""
    ITBSpeech.readColours = function(points, onDone)
        local out = {}
        local frames = #points - 3
        for i = 1, frames do
            if i == 1 and pressed then
                out[i] = { avg = {43, 84, 53}, peak = {100, 225, 100} }
            else
                out[i] = { avg = {24, 29, 41}, peak = {47, 60, 79} }
            end
        end
        --[[ The squad holds whatever has been pressed into it. --]]
        for i = 1, 3 do
            if pressed and i == 1 then
                out[frames + i] = { avg = {73, 80, 68},
                    peak = {131, 101, 98} }
            else
                out[frames + i] = { avg = {35, 42, 59},
                    peak = {35, 42, 59} }
            end
        end
        onDone(out)
    end
    ITBCustomize.active = true
    ITBCustomize.focus = 5          -- slot one
    pressed = false
    ITBCustomize.readChosen(function() end)   -- nothing in the squad yet
    spoken = {}
    pressed = true                  -- the click lands
    ITBCustomize.press(false)
""")
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("a mech the game took is reported as added",
      "Combat Mech added" in said,
      "%r - 2.13.6 said 'In your squad' for every press, because "
      "(was ~= nil) and (was[idx] == true) or nil is nil when the slot "
      "was empty" % (said,))

runtime.execute("""
    spoken = {}
    ITBCustomize.press(false)       -- again, with nothing changing
""")
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("and a press the game ignored is not dressed up",
      "No change" in said and "added" not in said, repr(said))

# What it says about the squad as a whole.
check("the squad slots are what the count comes from",
      "1 of three chosen" in str(runtime.eval("ITBCustomize.tabSummary()")),
      repr(runtime.eval("ITBCustomize.tabSummary()")))
runtime.execute("ITBCustomize.squadCount = nil")
check("and with them unreadable the unseen tabs are named, not counted "
      "as empty",
      "not seen the" in str(runtime.eval("ITBCustomize.tabSummary()")),
      repr(runtime.eval("ITBCustomize.tabSummary()")))

# A mech that disappears with nothing pressed on it.
runtime.execute("""
    ITBCustomize.stateByTab = { Prime = { [1] = true } }
    ITBCustomize.pressedAt = nil
    pressed = false
    spoken = {}
    ITBCustomize.readChosen(function() end)
""")
said = " ".join(str(v) for v in runtime.eval("spoken").values())
check("a mech that leaves the squad on its own is reported",
      "dropped Combat Mech" in said,
      "%r - he put one mech on each of three tabs and the game took "
      "only the last" % (said,))

# -- 13. Confirm, and the mech it used to click on --------------------
#
# 2.13.8. (520,303) is (1480,843) on his 1920 by 1080 screen, and that
# is the middle one of the three pictures the game keeps the squad in.
# Clicking there takes that mech out of the squad, which is why three
# sessions in a row ended with three mechs picked, Confirm pressed, and
# "You must select 3 Mechs to Continue".
runtime = rig()
runtime.execute("""
    confirmAt = nil
    for _, it in ipairs(ITBCustomize.items()) do
        if it.kind == "confirm" then
            confirmAt = (960 + it.dx) .. "," .. (540 + it.dy)
        end
    end
""")
where = str(runtime.eval("confirmAt"))
check("Confirm is where he found it with the JAWS cursor",
      where == "1086,846",
      "%r - he clicked there by hand and the hangar came back holding "
      "Pulse Mech, Defense Mech and Swap Mech" % (where,))
check("not the middle picture of the squad",
      where != "1480,843",
      "2.13.8 clicked there and it removed that mech")
check("and not the box under the tabs either",
      where != "1351,715",
      "2.13.11 clicked there and its own log line read: Confirm closed "
      "the screen with 3 mech(es) chosen; the hangar now holds 0")

# The squad's three pictures, measured off his screenshot.
runtime.execute("""
    sq = {}
    ITBSpeech.readColours = function(points, onDone)
        for i = #points - 2, #points do
            sq[#sq + 1] = points[i][1] .. "," .. points[i][2]
        end
        onDone(nil)
    end
    ITBCustomize.active = true
    ITBCustomize.readChosen(function() end)
""")
sq = [str(v) for v in runtime.eval("sq").values()]
check("the squad's own slots are asked about every time",
      sq == ["1337,835", "1480,835", "1623,835"],
      "%r - the two filled ones in his screenshot spread 109 and 376 "
      "between average and strongest pixel, the empty one exactly 0"
      % (sq,))

spread = runtime.eval("ITBCustomize.spreadForTest")
full = spread(runtime.eval("({avg = {73, 80, 68}, peak = {131, 101, 98}})"))
empty = spread(runtime.eval("({avg = {35, 42, 59}, peak = {35, 42, 59}})"))
check("a slot with a mech in it is not flat",
      full > 40, "%r" % (full,))
check("an empty one is",
      empty == 0, "%r" % (empty,))

check("the screen is written to the log on the way in",
      "logScreen" in body and "squadIndices" in body,
      "a broken squad list and a wrong unlock flag look the same from "
      "the outside, and the log tells them apart")

print()
if failures:
    print("customize_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("customize_test: ok")
