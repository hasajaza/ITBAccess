#!/usr/bin/env python3
"""
The pilot screen: the game names a box or nothing does.

    "where is gana who I am using between the 20 pilots? I can't find him"

She was never one of the twenty. Profile.pilot is the pilot being flown and
his 09:56 log dumps it - "id=Pilot_Warrior name=Gana
name_id=Pilot_Warrior_Name level=2" - so Gana is the Last Traveler box in
the corner, which the mod had never named.

2.11.97 also named locked boxes from their position in PilotList. The same
log says the position is not the box:

    Pilot 7 of 20 ... named Isaac Jones (list position 6), the order here
        says Henry Kwan
    Pilot 11 of 20 ... named Silica (list position 9), the order here says
        Abe Isamu

Isaac Jones is sixth and the game drew him on box seven; Silica is ninth
and the game drew her on box eleven - not even a constant offset. Every
order-derived name was a guess, and his JAWS transcript shows the cost:

    Pilot 6 of 20 / Isaac Jones. Locked
    Pilot 7 of 20 / Isaac Jones. Gain 1 extra 'Reset Turn' ... Unlocked

So these pin two things: the game's own name is spoken when the game draws
it, and nothing is spoken when it does not.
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


# The game's own order and names, as his 09:56 log dumps PilotList.
ORDER = [
    ("Pilot_Original", "Ralph Karlsson"),
    ("Pilot_Soldier", "Camila Vera"),
    ("Pilot_Youth", "Lily Reed"),
    ("Pilot_Warrior", "Gana"),
    ("Pilot_Aquatic", "Archimedes"),
    ("Pilot_Medic", "Isaac Jones"),
    ("Pilot_Hotshot", "Henry Kwan"),
    ("Pilot_Genius", "Bethany Jones"),
    ("Pilot_Miner", "Silica"),
    ("Pilot_Recycler", "Prospero"),
    ("Pilot_Assassin", "Abe Isamu"),
    ("Pilot_Leader", "Chen Rong"),
    ("Pilot_Repairman", "Harold Schmidt"),
    ("Pilot_Arrogant", "Kai Miller"),
    ("Pilot_Caretaker", "Rosie Rivets"),
    ("Pilot_Chemical", "Morgan Lejeune"),
    ("Pilot_Delusional", "Adam"),
]

# His profile, from the same log.
UNLOCKED = ["Pilot_Original", "Pilot_Warrior", "Pilot_Medic", "Pilot_Miner"]
EVERY_NAME = [n for _, n in ORDER]


def rig():
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_IDS"] = runtime.table_from([i for i, _ in ORDER])
    runtime.globals()["PY_NAMES"] = runtime.table_from(
        {i + "_Name": n for i, n in ORDER})
    runtime.globals()["PY_UNLOCKED"] = runtime.table_from(UNLOCKED)
    runtime.execute("""
        spoken = {}
        logs = {}
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function(t, i) spoken[#spoken + 1] = tostring(t) end,
            hover = function() end,
            shotPoint = function(x, y) return x, y end,
            click = function() end,
        }
        ITBSpeech.sayf = function(f, ...) ITBSpeech.say(f) end

        ITBScreenText = {
            prev = {},
            hush = function() end,
            visible = function() return false end,
            raw = function(id) return PY_NAMES[id] end,
        }

        modApi = {
            events = { onFrameDrawStart = { subscribe = function() end } },
        }
        modApi.scheduleHook = function(self, ms, fn) end
        sdlext = { addPreKeyDownHook = function() end }
        SDLKeycodes = {}

        PilotList = PY_IDS
        for _, id in ipairs(PY_IDS) do
            _G[id] = { Name = id .. "_Name" }
        end

        -- Profile.pilot and Profile.pilots exactly as his log dumps them.
        Profile = {
            pilots = PY_UNLOCKED,
            pilot = { id = "Pilot_Warrior", name = "Gana",
                name_id = "Pilot_Warrior_Name", level = 2, exp = 50 },
            last_pilot = 5,
        }
    """)
    with open(os.path.join(SCRIPTS, "pilotselect.lua"), encoding="utf-8") as h:
        runtime.execute(h.read())
    return runtime


def read_box(runtime, focus, panel, before=None, kind="pilot"):
    """focus is the item index: 1 is the Last pilot box, so pilot N is N+1."""
    runtime.globals()["PY_PANEL"] = runtime.table_from(
        {k: runtime.table_from(v) for k, v in panel.items()})
    runtime.globals()["PY_BEFORE"] = runtime.table_from(before or {})
    runtime.globals()["PY_FOCUS"] = focus
    runtime.globals()["PY_KIND"] = kind
    runtime.execute("""
        spoken = {}
        ITBScreenText.prev = PY_PANEL
        ITBPilotSelect.focus = PY_FOCUS
        local label = (PY_KIND == "last") and "Last pilot box"
            or ("Pilot " .. tostring(PY_FOCUS - 1) .. " of 20")
        ITBPilotSelect.boxTooltipForTest(
            { name = label, kind = PY_KIND },
            PY_BEFORE, PY_FOCUS,
            (PY_KIND == "pilot") and (PY_FOCUS - 1) or nil)
    """)
    said = list(runtime.eval("spoken").values())
    return said[0] if said else None


def panel(entries):
    out = {}
    for i, (key, text) in enumerate(entries, start=1):
        out[key] = {"key": key, "id": key, "text": text, "order": i}
    return out


print("pilotname_test: the game names a box, or nothing does")

# -- 1. the Last Traveler box is Gana, and is not locked -----------------
# His log's panel for that box, which carries no name at all:
#   Previous Timelines: 1 | Final Battles: 1 | Requires 1 power | Special |
#   Skills | Experience | Max Level | History
runtime = rig()
said = read_box(runtime, 1, panel([
    ("Hangar_Pilot_History_1", "Previous Timelines: 1"),
    ("Hangar_Pilot_History_2", "Final Battles: 1"),
    ("Hangar_Pilot_Power", "Requires 1 power"),
    ("Hangar_Pilot_Special", "Special"),
]), kind="last")
check("the Last Traveler box is named from Profile.pilot",
      said is not None and "Gana" in said, repr(said))
check("and it is never called locked",
      said is not None and "Locked" not in said,
      "%r - that box holds the pilot he is flying" % (said,))

# -- 2. a pilot the game names ------------------------------------------
runtime = rig()
said = read_box(runtime, 8, panel([
    ("Pilot_Medic_Skill", "Gain 1 extra 'Reset Turn' every mission."),
    ("Pilot_Medic_Name", "Isaac Jones"),
    ("Hangar_Pilot_Special", "Special"),
]))
check("the pilot the game names is spoken, whatever the box",
      said is not None and said.startswith("Isaac Jones"), repr(said))
check("and reads as unlocked",
      said is not None and "Unlocked" in said, repr(said))
check("the name is said once, not twice",
      said is not None and said.count("Isaac Jones") == 1, repr(said))

# -- 3. a box the game does not name is not named either -----------------
# His log, box 6: "the game drew nothing", order says Isaac Jones. 2.11.97
# spoke that name; box 7 then turned out to be the real Isaac Jones.
runtime = rig()
said = read_box(runtime, 7, panel([]))
check("a box the game draws nothing for reads as locked",
      said is not None and "Locked" in said, repr(said))
check("and carries no name from the order",
      said is not None and not any(n in said for n in EVERY_NAME),
      "%r - a name the game did not draw is a guess" % (said,))

# -- 4. nor when the game draws a fragment with no name ------------------
# His log, box 5: "Requires 1 power Special", order says Archimedes.
runtime = rig()
said = read_box(runtime, 6, panel([
    ("Hangar_Pilot_Power", "Requires 1 power"),
    ("Hangar_Pilot_Special", "Special"),
]))
check("a nameless fragment is passed on without a guessed name",
      said is not None and "Locked" in said
      and not any(n in said for n in EVERY_NAME), repr(said))

# -- 5. a standing panel from the box before is not claimed -------------
# The game left Isaac Jones' panel up, so nothing is new on this box. It
# must not inherit him.
runtime = rig()
standing = panel([
    ("Pilot_Medic_Skill", "Gain 1 extra 'Reset Turn' every mission."),
    ("Pilot_Medic_Name", "Isaac Jones"),
])
before = {k: v["text"] for k, v in standing.items()}
said = read_box(runtime, 9, standing, before=before)
check("a box inherits no name from the panel still on screen",
      said is not None and "Isaac Jones" not in said, repr(said))

# -- 6. the order is logged, for the geometry still to be settled -------
runtime = rig()
read_box(runtime, 7, panel([]))
logs = " | ".join(str(v) for v in runtime.eval("logs").values())
check("the order is written to the log and marked as not spoken",
      "would have said Isaac Jones" in logs and "not spoken" in logs,
      logs[:240])

print()
if failures:
    print("pilotname_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("pilotname_test: ok")
