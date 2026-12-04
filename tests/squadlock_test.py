#!/usr/bin/env python3
"""
2.11.96: a squad he has bought must not be called locked.

    "after purchacing a squad, I still get the message locked"

His 09:19 log of 5 November. He bought Blitzkrieg - slot 6, page 1,
SQUAD_DETRITUS_A, Profile.squads key "4":

    09:20:21  click at render (877,352)
    09:20:22  burst: Emerging Technologies | Unlock a new Mech Squad |
              Achievement!                     <- the game awarding it
    ...
    09:22:17  click at render (877,352)
    09:22:17  burst: Lightning Mech | Hook Mech | Brute | Boulder Mech
    09:22:18  Slot 6 ... -> window CLOSED       <- the game let him take it

and in between, four times, "Locked, 3 coins", because the only dump of
Profile.squads in that log was taken at 09:19:40 - before the purchase -
and read 4=false for the rest of the session.

So these replay the panels from that log through the real slotTooltip, with
Profile.squads left at the stale value it had, and pin that the decision
comes from the game's mark instead.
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


# The game's own ids, as his log names them, with the squad value each
# global holds (see "the game's squads" at 09:19:40).
NAMES = {
    "Squad_Archive_A": "Rift Walkers",
    "Squad_Rust_A": "Rusting Hulks",
    "Squad_Pinnacle_A": "Zenith Guard",
    "Squad_Detritus_A": "Blitzkrieg",
    "Squad_Archive_B": "Steel Judoka",
    "Squad_Rust_B": "Flame Behemoths",
}


def rig(squads):
    """squadselect.lua with the globals it reads, and Profile.squads as given."""
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_NAMES"] = runtime.table_from(NAMES)
    runtime.globals()["PY_SQUADS"] = runtime.table_from(squads)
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
            scheduleHook = function() end,
        }
        modApi.scheduleHook = function(self, ms, fn) end

        -- The squad globals, with the values his log reports.
        SQUAD_ARCHIVE_A  = 0
        SQUAD_RUST_A     = 1
        SQUAD_PINNACLE_A = 2
        SQUAD_DETRITUS_A = 3
        SQUAD_ARCHIVE_B  = 4
        SQUAD_RUST_B     = 5
        SQUAD_PINNACLE_B = 6
        SQUAD_DETRITUS_B = 7
        SQUAD_SECRET     = 10
        ADVANCED_SQUAD_1 = 11
        ADVANCED_SQUAD_2 = 12
        ADVANCED_SQUAD_3 = 13
        ADVANCED_SQUAD_4 = 14
        ADVANCED_SQUAD_5 = 15

        Profile = { squads = PY_SQUADS }
    """)
    with open(os.path.join(SCRIPTS, "squadselect.lua"), encoding="utf-8") as h:
        runtime.execute(h.read())
    return runtime


def read_slot(runtime, slot, panel, before=None):
    """Put a panel on screen and run the real slotTooltip over it."""
    runtime.globals()["PY_PANEL"] = runtime.table_from(
        {k: runtime.table_from(v) for k, v in panel.items()})
    runtime.globals()["PY_BEFORE"] = runtime.table_from(before or {})
    runtime.globals()["PY_SLOT"] = slot
    runtime.execute("""
        spoken = {}
        ITBScreenText.prev = PY_PANEL
        ITBSquadSelect.focus = PY_SLOT
        ITBSquadSelect.slotTooltipForTest(
            { name = "Slot " .. tostring(PY_SLOT), kind = "slot" },
            PY_BEFORE, PY_SLOT)
    """)
    said = list(runtime.eval("spoken").values())
    return said[0] if said else None


def panel(entries):
    out = {}
    for i, (key, text) in enumerate(entries, start=1):
        out[key] = {"key": key, "id": key, "text": text, "order": i}
    return out


print("squadlock_test: the game's mark decides, not a stale profile")

# Exactly as his log had it at 09:19:40, and never updated after.
STALE = {"1": True, "2": False, "3": False, "4": False, "5": False,
         "6": False, "7": False, "8": False, "9": False, "10": False,
         "11": False, "12": False, "13": False, "14": False, "15": False,
         "16": False}

# -- 1. the squad he bought: no mark on the panel --------------------------
# 09:21:37 Slot 6 - "Blitzkrieg | R.S.T. engineers designed this Squad ..."
# and nothing else. Profile.squads still says 4=false.
runtime = rig(STALE)
said = read_slot(runtime, 6, panel([
    ("Squad_Detritus_A", "Blitzkrieg"),
    ("Squad_Detritus_A_Hint",
     "R.S.T. engineers designed this Squad around the mass destruction "
     "capabilities of harnessed lightning."),
]))
check("a bought squad is not called locked",
      said is not None and "Locked" not in said, repr(said))
check("and it is called unlocked",
      said is not None and said.endswith("Unlocked"), repr(said))

# -- 2. "Click to Purchase!" - locked and affordable ----------------------
# 09:21:15 Slot 4 - "Click to Purchase! | Rusting Hulks | R.S.T. weather ..."
runtime = rig(STALE)
said = read_slot(runtime, 4, panel([
    ("Hangar_Select_Purchase", "Click to Purchase!"),
    ("Squad_Rust_A", "Rusting Hulks"),
    ("Squad_Rust_A_Hint",
     "R.S.T. weather manipulators allow these Mechs to take advantage of "
     "smoke storms everywhere."),
]))
check("a squad the game marks for purchase is locked, with its price",
      said is not None and said.endswith("Locked, 2 coins"), repr(said))

# His log prints the words of a burst, never the ids, so the id of "Earn
# more Coins!" is not known. These use an id the module has no entry for, so
# the mark has to be recognised by its words - which is what the fix adds.
# -- 3. "Earn more Coins!" - locked and not affordable -------------------
# 09:21:41 Slot 7 - "Earn more Coins! | Steel Judoka | These Mechs ..."
runtime = rig(STALE)
judoka = panel([
    ("Hangar_Select_Unknown_Mark", "Earn more Coins!"),
    ("Squad_Archive_B", "Steel Judoka"),
    ("Squad_Archive_B_Hint",
     "These Mechs specialize in positional manipulation to turn the Vek "
     "against each other."),
])
said = read_slot(runtime, 7, judoka)
check("a squad he cannot afford says so, with its price",
      said is not None and "Locked, 3 coins" in said
      and "not enough coins" in said, repr(said))

# -- 4. the mark survives being unchanged between two slots --------------
# 09:21:57 Slot 4 drew only "Rusting Hulks | R.S.T. weather ..." because
# "Earn more Coins!" was still on screen from the slot before, unchanged,
# and the newest-text rule dropped it. It must be taken anyway.
runtime = rig(STALE)
before = {"Hangar_Select_Unknown_Mark": "Earn more Coins!"}
hulks = panel([
    ("Hangar_Select_Unknown_Mark", "Earn more Coins!"),
    ("Squad_Rust_A", "Rusting Hulks"),
    ("Squad_Rust_A_Hint",
     "R.S.T. weather manipulators allow these Mechs to take advantage of "
     "smoke storms everywhere."),
])
said = read_slot(runtime, 4, hulks, before=before)
check("an unchanged 'Earn more Coins!' is still taken",
      said is not None and "Locked" in said,
      "%r - the slot read as unmarked, which is how a locked squad would "
      "be called unlocked" % (said,))

# -- 5. and a profile that agrees changes nothing ------------------------
owned = dict(STALE)
owned["4"] = True
runtime = rig(owned)
said = read_slot(runtime, 6, panel([
    ("Squad_Detritus_A", "Blitzkrieg"),
    ("Squad_Detritus_A_Hint", "R.S.T. engineers designed this Squad."),
]))
check("a fresh profile agreeing with the screen reads the same",
      said is not None and said.endswith("Unlocked"), repr(said))

# -- 6. the disagreement is in the log, not in the speech ---------------
runtime = rig(STALE)
read_slot(runtime, 6, panel([
    ("Squad_Detritus_A", "Blitzkrieg"),
    ("Squad_Detritus_A_Hint", "R.S.T. engineers designed this Squad."),
]))
logs = " | ".join(str(v) for v in runtime.eval("logs").values())
check("the log records what the profile claimed",
      "Profile.squads says false" in logs, logs[:200])

print()
if failures:
    print("squadlock_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("squadlock_test: ok")
