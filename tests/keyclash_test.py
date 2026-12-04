#!/usr/bin/env python3
"""
2.12.3: the key clash report has to actually run.

2.10.64 added reportKeyClashes so the log would say which plain mod letter
lands on a key the game already uses, read from the player's own
Settings.hotkeys rather than from anyone's memory of the defaults:

    "no also f,g,h are used by the game to select deploid units, and m is
     used to mute so stop using keys that the game uses"

It was called from init(), at init.lua:1284 - about twenty-three seconds
before load() requires hotkeys.lua. So ITBHotkeys was nil every time, the
call sat inside a pcall, and nothing was logged or raised. Across every log
in the project there is not one clash line: the check has been dead since
the day it was written.

That is the check a public release needs most, because other players have
other bindings. These pin that it runs, that it finds a real collision,
and that the call sits after the module exists.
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


def rig(bindings):
    """hotkeys.lua with a HOTKEY enum and Settings.hotkeys as the game has
    them. bindings maps a hotkey name to the letter bound to it."""
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_BIND"] = runtime.table_from(bindings)
    runtime.execute("""
        logs = {}
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function() end, sayf = function() end,
            shotPoint = function(x, y) return x, y end,
            hover = function() end, click = function() end,
        }
        ITBScreenText = { prev = {}, raw = function() return nil end,
            visible = function() return false end, hush = function() end,
            quiet = function(f, ...) return f(...) end }
        ITBBoard = {}
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
        modApi.scheduleHook = function() end
        sdlext = { addPreKeyDownHook = function() end }

        -- The loader's own table: lowercase letters are keys, t.a = 0x61
        -- (sdlext/keycode_lookup.lua:122).
        SDLKeycodes = {}
        for i = 0, 25 do
            SDLKeycodes[string.char(97 + i)] = 97 + i
        end
        SDLKeycodes.RETURN = 13

        -- HOTKEY is the loader's enum; Settings.hotkeys is indexed by it.
        HOTKEY = {}
        Settings = { hotkeys = {} }
        local n = 0
        for name, letter in pairs(PY_BIND) do
            HOTKEY[name] = n
            Settings.hotkeys[n] = string.byte(letter)
            n = n + 1
        end
    """)
    with open(os.path.join(SCRIPTS, "hotkeys.lua"), encoding="utf-8") as h:
        runtime.execute(h.read())
    return runtime


def logs_of(runtime):
    return " | ".join(str(v) for v in runtime.eval("logs").values())


print("keyclash_test: the clash report runs and tells the truth")

# -- 1. it reports at all ------------------------------------------------
# His own keys, from the standing instruction: f, g, h select deployed
# units and m mutes.
GAME = {"SELECT_MECH_1": "a", "SELECT_MECH_2": "s", "SELECT_MECH_3": "d",
        "DEPLOY_1": "f", "DEPLOY_2": "g", "DEPLOY_3": "h", "MUTE": "m"}
runtime = rig(GAME)
runtime.execute("ITBHotkeys.reportKeyClashes()")
out = logs_of(runtime)
check("the game's bound keys are written down",
      "the game has 7 key(s) bound" in out, out[:200])
check("and a verdict is given either way",
      "no plain mod key collides" in out or "COLLIDE" in out, out[:200])

# -- 2. a real collision is found ---------------------------------------
# MOD_PLAIN_KEYS carries "i", the full tile read. If a player has bound
# the game's mute to I, the report must say so.
clash = dict(GAME)
clash["MUTE"] = "i"
runtime = rig(clash)
runtime.execute("ITBHotkeys.reportKeyClashes()")
out = logs_of(runtime)
check("a plain mod key landing on a game key is named",
      "COLLIDE" in out and "I (the game uses it for MUTE)" in out,
      out[-240:])

# -- 3. and his own layout is clean -------------------------------------
runtime = rig(GAME)
runtime.execute("ITBHotkeys.reportKeyClashes()")
out = logs_of(runtime)
check("none of the mod's plain keys collide with the game's defaults",
      "no plain mod key collides" in out, out[-240:])

# -- 4. the list it checks is the mod's plain layer, not the Ctrl one ----
# The Ctrl layer is deliberately absent: the game binds nothing to Ctrl,
# and init.lua gates r, c, h, s, j and the rest behind ctrlHeld().
keys = runtime.eval("ITBHotkeys.MOD_PLAIN_KEYS")
letters = sorted(str(v) for v in keys.values())
check("the plain layer leaves the game's own letters alone",
      not ({"a", "s", "d", "z", "x", "f", "g", "h", "c", "m"}
           & set(letters)),
      "the mod must not take a key the game uses: %r" % (letters,))

# -- 5. the call is made where the module exists ------------------------
with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
body = re.sub(r"--\[\[.*?--\]\]", "", init, flags=re.S)

require_at = body.find('require(self.scriptPath .. "hotkeys")')
calls = [m.start() for m in re.finditer(r"ITBHotkeys\.reportKeyClashes\(\)",
                                        body)]
check("hotkeys.lua is required before the report is asked for",
      require_at != -1 and bool(calls) and all(c > require_at for c in calls),
      "require at %r, call(s) at %r - a call before the require is a nil "
      "module inside a pcall, which is how this went unnoticed for "
      "fifty builds" % (require_at, calls))
check("the report is asked for exactly once in the source",
      len(calls) == 1, "call sites: %r" % (calls,))
check("it is guarded so repeated load() calls do not repeat it",
      "ITBSpeech.clashesReported" in body,
      "the loader calls load() again for every profile and game load")

print()
if failures:
    print("keyclash_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("keyclash_test: ok")
