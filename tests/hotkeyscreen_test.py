#!/usr/bin/env python3
"""
2.13.0: the game's Hotkeys screen, read action by action.

    "make the hot keys screen accessible"

Options, then Edit Hotkeys. No module owned it, so the automatic reader
said the whole thing in one breath and none of it carried a key - which is
the one thing the screen exists to show. From his 19:27 log:

    window [Hotkeys_Title] shown
    new text burst of 23 strings: Hotkeys | Mute Volume | Undo Move |
    Reset Turn | Select Mech 1 | ... | Reset to Defaults | Confirm Hotkeys

The twenty actions are pinned against two independent lists, so the
pairing of a label to a HOTKEY constant is not a matter of names looking
alike: text.lua gives the order from line 1007, and the same log names all
twenty constants the game has bound.

These drive the real module with his own bindings out of that log.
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


# His own bindings, copied from the log line "the game has 20 key(s) bound".
BOUND = {
    "MUTE": 109, "UNDO_MOVE": 1073742049, "RESET_TURN": 8,
    "SELECT_MECH1": 97, "SELECT_MECH2": 115, "SELECT_MECH3": 100,
    "SELECT_DEPLOYED1": 102, "SELECT_DEPLOYED2": 103,
    "SELECT_DEPLOYED3": 104,
    "SELECT_MISSION_UNIT1": 122, "SELECT_MISSION_UNIT2": 120,
    "CYCLE_UNITS": 9, "DESELECT_WEAPON": 113,
    "INFO_OVERLAY": 1073742048, "ATTACK_ORDER_OVERLAY": 1073742050,
    "WEAPON1": 49, "WEAPON2": 50, "REPAIR": 114, "END_TURN": 32,
    "TOGGLE_FULLSCREEN": 1073741892,
}

# The labels the game drew, in the order of the burst.
LABELS = [
    ("Mute_Title", "Mute Volume"), ("Undo_Title", "Undo Move"),
    ("Reset_Title", "Reset Turn"),
    ("SelectMech1_Title", "Select Mech 1"),
    ("SelectMech2_Title", "Select Mech 2"),
    ("SelectMech3_Title", "Select Mech 3"),
    ("SelectDeploy1_Title", "Select Deployed 1"),
    ("SelectDeploy2_Title", "Select Deployed 2"),
    ("SelectDeploy3_Title", "Select Deployed 3"),
    ("SelectMission1_Title", "Select Mission Unit 1"),
    ("SelectMission2_Title", "Select Mission Unit 2"),
    ("Cycle_Title", "Cycle Units"),
    ("Deselect_Title", "Deselect / Disarm Weapon"),
    ("Info_Title", "Info Overlay"),
    ("Overlay_Title", "Attack Order Overlay"),
    ("Weapon1_Title", "Weapon 1"), ("Weapon2_Title", "Weapon 2"),
    ("Repair_Title", "Repair"), ("EndTurn_Title", "End Turn"),
    ("Fullscreen_Title", "Toggle Fullscreen"),
]


def rig():
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_BOUND"] = runtime.table_from(BOUND)
    text = {k: v for k, v in LABELS}
    text["SelectMech1_Description"] = \
        "Select your first Mech (based on list order)"
    runtime.globals()["PY_TEXT"] = runtime.table_from(text)
    runtime.execute("""
        logs = {}
        spoken = {}
        clicks = {}
        hushed = 0
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function(t) spoken[#spoken + 1] = tostring(t) end,
            shotPoint = function(x, y) return x, y end,
            hover = function() end,
            click = function(x, y) clicks[#clicks + 1] = x .. "," .. y end,
        }
        ITBSpeech.sayf = function(f, ...)
            local ok, s = pcall(string.format, f, ...)
            spoken[#spoken + 1] = ok and s or tostring(f)
        end

        drawn = {}
        ITBScreenText = {
            prev = drawn,
            raw = function(id) return PY_TEXT[id] end,
            visible = function() return true end,
            hush = function() hushed = hushed + 1 end,
            quiet = function(f, ...) return f(...) end,
        }
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
        modApi.scheduleHook = function(self, ms, fn) end
        sdlext = { addPreKeyDownHook = function() end }

        SDLKeycodes = {}
        for i = 0, 25 do SDLKeycodes[string.char(97 + i)] = 97 + i end
        SDLKeycodes.BACKSPACE = 8
        SDLKeycodes.TAB = 9
        SDLKeycodes.RETURN = 13
        SDLKeycodes.ESCAPE = 27
        SDLKeycodes.SPACE = 32
        SDLKeycodes.ARROW_UP = 1073741906
        SDLKeycodes.ARROW_DOWN = 1073741905
        SDLKeycodes.HOME = 1073741898
        SDLKeycodes.END = 1073741901
        SDLKeycodes.CTRL_LEFT = 1073742048
        SDLKeycodes.SHIFT_LEFT = 1073742049
        SDLKeycodes.ALT_LEFT = 1073742050
        for i = 1, 12 do SDLKeycodes["F" .. i] = 1073741881 + i end

        HOTKEY = {}
        Settings = { hotkeys = {} }
        local n = 0
        for name, code in pairs(PY_BOUND) do
            HOTKEY[name] = n
            Settings.hotkeys[n] = code
            n = n + 1
        end

        -- Boxes is a game global; his log reports this entry for it.
        Boxes = { escape_hotkeys_box = { x = 90, y = 110, w = 1100, h = 450 } }
    """)
    for name in ("hotkeys.lua", "hotkeyscreen.lua"):
        with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
            runtime.execute(h.read())
    return runtime


def say_all(runtime):
    return [str(v) for v in runtime.eval("spoken").values()]


print("hotkeyscreen_test: the Hotkeys screen, action by action")

# -- 1. a keycode becomes a word ----------------------------------------
runtime = rig()
for code, want in ((97, "A"), (49, "1"), (8, "Backspace"), (9, "Tab"),
                   (32, "Space"), (1073741892, "F11"),
                   (1073742048, "Left Ctrl"), (1073742049, "Left Shift"),
                   (1073742050, "Left Alt"), (0, "nothing")):
    got = runtime.eval("ITBHotkeys.keyWord(%d)" % code)
    check("keycode %d reads as %s" % (code, want), got == want, repr(got))

# -- 2. twenty actions and two buttons ----------------------------------
runtime = rig()
count = runtime.eval("#ITBHotkeyScreen.items()")
check("the screen has 22 items", count == 22,
      "%r - twenty actions plus Reset to Defaults and Confirm Hotkeys"
      % (count,))

# -- 3. every HOTKEY constant the game binds is used exactly once -------
# This is what makes the pairing evidence rather than resemblance.
used = runtime.eval("""
    (function()
        local out = {}
        for _, it in ipairs(ITBHotkeyScreen.items()) do
            if it.kind == "action" then out[#out + 1] = it.hotkey end
        end
        return table.concat(out, " ")
    end)()
""").split()
check("all twenty constants from his log are used",
      sorted(used) == sorted(BOUND.keys()),
      "unused: %s; invented: %s"
      % (sorted(set(BOUND) - set(used)), sorted(set(used) - set(BOUND))))
check("and none of them twice", len(used) == len(set(used)),
      "repeats: %s" % [u for u in used if used.count(u) > 1])

# -- 4. each action says its label and its key --------------------------
runtime = rig()
runtime.execute("""
    said = {}
    for _, it in ipairs(ITBHotkeyScreen.items()) do
        said[#said + 1] = ITBHotkeyScreen.phraseFor(it)
    end
""")
said = [str(v) for v in runtime.eval("said").values()]

for want in ("Select Mech 1, A", "Select Deployed 1, F",
             "Mute Volume, M", "Weapon 1, 1", "Repair, R",
             "End Turn, Space", "Reset Turn, Backspace",
             "Cycle Units, Tab", "Toggle Fullscreen, F11",
             "Info Overlay, Left Ctrl"):
    check("it says %r" % want, any(s.startswith(want) for s in said),
          "closest: %r" % ([s for s in said if s.split(",")[0]
                            == want.split(",")[0]],))

check("a description follows when the game has one",
      any("based on list order" in s for s in said),
      "the row says what the action does as well as its key")

# -- 5. an unbound action is not read as bound --------------------------
no_mute = dict(BOUND)
del no_mute["MUTE"]
BOUND_SAVE, BOUND = BOUND, no_mute
runtime = rig()
BOUND = BOUND_SAVE
runtime.execute("""
    muteSays = nil
    for _, it in ipairs(ITBHotkeyScreen.items()) do
        if it.hotkey == "MUTE" then
            muteSays = ITBHotkeyScreen.phraseFor(it)
        end
    end
""")
mute = runtime.eval("muteSays")
check("an action with no key says so",
      mute is not None and "not bound" in mute, repr(mute))

# -- 6. moving reads the item, with its place in the list ---------------
runtime = rig()
runtime.execute("ITBHotkeyScreen.focus = 0; ITBHotkeyScreen.move(1)")
first = say_all(runtime)
check("the first arrow press reads item 1 of 22",
      first and first[0].startswith("1 of 22. Mute Volume, M"),
      repr(first[:1]))

runtime.execute("spoken = {}; ITBHotkeyScreen.move(-1)")
check("stepping back from the top wraps to the last item",
      say_all(runtime)[0].startswith("22 of 22."), repr(say_all(runtime)))

# -- 7. the row point comes from the game's own box ---------------------
runtime = rig()
x, y, where = runtime.eval("ITBHotkeyScreen.rowPoint(1, 22)")
check("a row point is worked out from Boxes.escape_hotkeys_box",
      x is not None and 90 < x < 1190 and 110 < y < 560,
      "(%r,%r) must fall inside the box the game reports" % (x, y))
check("and the box it used is in the message",
      where is not None and "90,110" in where, repr(where))

runtime.execute("Boxes = {}")
x2, _, _ = runtime.eval("ITBHotkeyScreen.rowPoint(1, 22)")
check("with no box it refuses rather than inventing a position",
      x2 is None, repr(x2))

# -- 7b. a box that is userdata, which is what the game actually gives --
#
# 2.13.1. His 20:33 log said three times "the game has no
# Boxes.escape_hotkeys_box", and two minutes later uiprobe printed that
# very box from the same table: escape_hotkeys_box (90,110) 1100x450. The
# check asked for type(box) == "table". The game's UI objects are not all
# tables - the same probe says "a Button is a userdata" - and userdata
# answers box.x perfectly well while failing that test every time.
#
# lupa puts a Python object into Lua as userdata, so this is the real
# shape rather than a stand-in for it.
class Box(object):
    def __init__(self):
        self.x, self.y, self.w, self.h = 90, 110, 1100, 450


runtime = rig()
runtime.globals()["PY_BOX"] = Box()
runtime.execute("Boxes = { escape_hotkeys_box = PY_BOX }")
check("the game's box really is userdata in this rig",
      runtime.eval('type(Boxes.escape_hotkeys_box)') == "userdata", "")

x, y, where = runtime.eval("ITBHotkeyScreen.rowPoint(1, 22)")
check("a userdata box is read, not refused",
      x is not None and 90 < x < 1190 and 110 < y < 560,
      "(%r,%r) %r - this is the bug he hit" % (x, y, where))

# And the two failures it used to be confused with are told apart.
runtime.execute("Boxes = nil")
_, _, why = runtime.eval("ITBHotkeyScreen.rowPoint(1, 22)")
check("no Boxes table at all says so",
      why is not None and "no Boxes table" in why, repr(why))

runtime.execute("Boxes = {}")
_, _, why = runtime.eval("ITBHotkeyScreen.rowPoint(1, 22)")
check("a Boxes table without the key says that instead",
      why is not None and "no escape_hotkeys_box" in why, repr(why))

runtime.execute("Boxes = { escape_hotkeys_box = { x = 1 } }")
_, _, why = runtime.eval("ITBHotkeyScreen.rowPoint(1, 22)")
check("a box whose fields will not read reports what it saw",
      why is not None and "read as" in why,
      "%r - one message for three causes is how the first one hid" % (why,))

check("the type check that caused it is gone",
      'type(box) ~= "table"' not in open(
          os.path.join(SCRIPTS, "hotkeyscreen.lua"), encoding="utf-8").read(),
      "")

# -- 8. the press is logged as unverified -------------------------------
# The rows' height is not in any Lua file, so this is a first attempt and
# must say so in the log rather than look settled.
runtime = rig()
runtime.execute("ITBHotkeyScreen.focus = 1; ITBHotkeyScreen.activate()")
logs = " | ".join(str(v) for v in runtime.eval("logs").values())
check("pressing a row is logged with its point",
      "pressing item 1 of 22" in logs and "render (" in logs, logs[:200])
check("and marked unverified",
      "UNVERIFIED" in logs,
      "2.11.97 shipped a guessed layout that read as settled")
check("a click actually went out",
      len(list(runtime.eval("clicks").values())) == 1,
      str(list(runtime.eval("clicks").values())))

# -- 9. while the game waits for the new key, the mod takes none --------
with open(os.path.join(SCRIPTS, "hotkeyscreen.lua"), encoding="utf-8") as h:
    body = re.sub(r"--\[\[.*?--\]\]", "", h.read(), flags=re.S)
check("the key hook stands down while a rebind is in progress",
      "if H.waiting ~= nil then" in body and "return false" in body,
      "an arrow taken here would be bound to the action he was setting")
check("Escape is left to the game",
      "-- Escape closes the screen; it is the game's." in body, "")
check("the panel is quieted when it opens",
      "ITBScreenText.hush" in body,
      "twenty-three strings would be read before the first arrow press")

print()
if failures:
    print("hotkeyscreen_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("hotkeyscreen_test: ok")
