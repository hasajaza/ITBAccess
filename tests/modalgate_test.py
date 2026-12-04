#!/usr/bin/env python3
"""
2.12.6: while the mod loader's own dialog is up, it owns the keyboard.

    "I got a message create a new profile, I pressed enter nothing
     happened, I used ocr I found this message that I need to click it
     before creating the profile"

His 17:26 log, the first launch of a fresh install. The mod loader shows
two dialogs the first time it runs, and they are modal:

    17:26:04  window "New Mode - Debug Mode" ... holds 2 pressable
              widget(s): OK@(109,295) | GOT IT, DON'T TELL ME AGAIN@(254,295)
    17:26:04  window "News" ... holds 2 pressable widget(s)
    17:26:04  window [Profile_Title] shown
    17:26:21  Create new profile click ... -> window still open
    17:26:4x  Create new profile click ... -> window still open
    17:26:5x  Create new profile click ... -> window still open

loaderui saw both dialogs and wrote their buttons down. It could not get
a key. sdlext runs pre-key-down hooks in registration order and load()
requires loaderui after thirty of the thirty-one modules that take keys,
so profiles.lua answered Enter first and clicked a button under a modal
three times.

The fix is one gate registered at the top of load(), before any module
exists. These pin that it is registered there, that it hands keys to
loaderui only while a dialog is open, and that it leaves Escape alone so
the loader can still close its own window.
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


def rig(dialog_up):
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.globals()["PY_OPEN"] = dialog_up
    runtime.execute("""
        logs = {}
        spoken = {}
        hushed = 0
        function LOGF(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            logs[#logs + 1] = ok and s or tostring(fmt)
        end
        function LOG(s) logs[#logs + 1] = tostring(s) end

        ITBSpeech = {
            say = function(t) spoken[#spoken + 1] = tostring(t) end,
            shotPoint = function(x, y) return x, y end,
            hover = function() end, click = function() end,
        }
        ITBSpeech.sayf = function(f, ...)
            local ok, s = pcall(string.format, f, ...)
            spoken[#spoken + 1] = ok and s or tostring(f)
        end
        ITBScreenText = {
            prev = {}, raw = function() return nil end,
            visible = function() return false end,
            hush = function(n) hushed = hushed + 1 end,
            quiet = function(f, ...) return f(...) end,
        }
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } } }
        modApi.scheduleHook = function() end

        hookCount = 0
        sdlext = {
            addPreKeyDownHook = function(fn) hookCount = hookCount + 1 end,
            dialogVisible = function() return PY_OPEN end,
            getUiRoot = function() return nil end,
        }
        SDLKeycodes = { ARROW_UP = 1, ARROW_DOWN = 2, ARROW_LEFT = 3,
            ARROW_RIGHT = 4, HOME = 5, END = 6, RETURN = 13, RETURN2 = 14,
            ESCAPE = 27 }
    """)
    with open(os.path.join(SCRIPTS, "loaderui.lua"), encoding="utf-8") as h:
        runtime.execute(h.read())
    return runtime


print("modalgate_test: the loader's dialog owns the keyboard")

# -- 1. the module offers the two things the gate needs -----------------
runtime = rig(True)
for name in ("isOpen", "handleKey"):
    check("loaderui exposes %s" % name,
          runtime.eval("type(ITBLoaderUi.%s)" % name) == "function",
          "the gate in init.lua calls it by name")

# -- 2. with a dialog open it takes the keys it owns --------------------
runtime = rig(True)
runtime.execute("ITBLoaderUi.active = true")
for key, what in (("RETURN", "Enter"), ("RETURN2", "the keypad Enter"),
                  ("ARROW_DOWN", "Down"), ("ARROW_UP", "Up"),
                  ("HOME", "Home"), ("END", "End")):
    took = runtime.eval("ITBLoaderUi.handleKey(SDLKeycodes.%s)" % key)
    check("%s is taken while a dialog is up" % what, took is True,
          "it would fall through to the screen behind the modal")

# -- 3. but not Escape --------------------------------------------------
# The loader closes its own dialogs with Escape; taking it would trap him
# in a window with no way out if a button ever failed to press.
took = runtime.eval("ITBLoaderUi.handleKey(SDLKeycodes.ESCAPE)")
check("Escape is left to the loader", took is not True, repr(took))

# -- 4. with no dialog open it takes nothing ---------------------------
runtime = rig(False)
runtime.execute("ITBLoaderUi.active = false")
for key in ("RETURN", "ARROW_DOWN", "HOME"):
    took = runtime.eval("ITBLoaderUi.handleKey(SDLKeycodes.%s)" % key)
    check("%s is left alone when no dialog is up" % key, took is not True,
          "every other screen would stop working")

# -- 5. the gate is registered before any module is required -----------
with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
body = re.sub(r"--\[\[.*?--\]\]", "", init, flags=re.S)

load_at = body.find("function speechMod:load(")
guard_at = body.find("ITBSpeech.modulesInstalled = true", load_at)
first_require = body.find('require(self.scriptPath ..', load_at)
gate_at = body.find("ITBLoaderUi.handleKey(keycode)", load_at)

check("the gate is inside load()", gate_at != -1 and gate_at > load_at,
      "offsets: load %r gate %r" % (load_at, gate_at))
check("it is registered after the install-once guard",
      guard_at != -1 and gate_at > guard_at,
      "a second load() would otherwise register it twice")
check("and before the first module is required",
      first_require != -1 and gate_at < first_require,
      "hooks run in registration order, so a gate registered after a "
      "module never sees the key first: offsets gate %r, first require %r"
      % (gate_at, first_require))

# -- 6. loaderui no longer carries a second copy of the handling -------
with open(os.path.join(SCRIPTS, "loaderui.lua"), encoding="utf-8") as h:
    loader = h.read()
lbody = re.sub(r"--\[\[.*?--\]\]", "", loader, flags=re.S)
check("loaderui's own hook delegates rather than repeating the body",
      "addPreKeyDownHook(ITBLoaderUi.handleKey)" in lbody,
      "two copies of a key chain drift apart")
check("and there is one handleKey",
      lbody.count("function ITBLoaderUi.handleKey") == 1, "")

# -- 7. the dialog is not talked over ----------------------------------
# The profile screen opened behind the dialogs in the same second, and its
# panel buried the announcement.
check("the open branch quiets the automatic reader",
      "ITBScreenText.hush" in lbody,
      "the screen behind the modal reads its own panel over the dialog")

print()
if failures:
    print("modalgate_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("modalgate_test: ok")
