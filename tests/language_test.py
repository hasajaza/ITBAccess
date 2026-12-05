#!/usr/bin/env python3
"""
2.13.28: the language window, which had no reader at all.

    "in the options language screen is not read"

His 15:42 log:

    15:42:39  window [Language_Title] shown
    15:42:39  new text burst of 18 strings: Language | English |
              简体中文 | 繁體中文 | Français | Deutsch | Italiano |
              Polski | Português (Brasil) | Русский | ...
    15:42:39  ITB Options: Select language clicked, shown as nil -> nil

Every word in the window reached the mod and nothing was said, while the
options reader underneath kept the arrows - Options_Title is still up
behind this modal.

What this suite holds: the rows come out in the order the GAME drew them,
with no table of languages in the mod to go stale; the options reader
stands aside while the window is up; and Enter refuses to click rather
than inventing a position for a window the game declares nothing about.
"""
import os
import re
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
GAME = os.environ.get("ITB_GAMESRC", "/home/claude/gamesrc")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


# The order of his own burst, which is the order the game drew them.
BURST = [
    ("Language_English", "English"),
    ("Language_Chinese_Simplified", "简体中文"),
    ("Language_Chinese_Traditional", "繁體中文"),
    ("Language_French", "Français"),
    ("Language_German", "Deutsch"),
    ("Language_Italian", "Italiano"),
    ("Language_Polish", "Polski"),
    ("Language_Portuguese_Brazil", "Português (Brasil)"),
    ("Language_Russian", "Русский"),
]


def rig(up=True, burst=None, shuffle=False):
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("said = {}")
    rt.execute("logged = {}")
    rt.execute("function LOG(s) logged[#logged+1] = s end")
    rt.execute("function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end")
    rt.execute("""
        ITBSpeech = {
            say = function(s) said[#said+1] = s end,
            sayf = function(f, ...) said[#said+1] = string.format(f, ...) end,
        }
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } },
                   scheduleHook = function(self, ms, fn) hooked = fn end }
        sdlext = { addPreKeyDownHook = function(fn) keyhook = fn end }
        SDLKeycodes = { UP = 1, DOWN = 2, RETURN = 3, RETURN2 = 4 }
    """)
    rows = list(burst if burst is not None else BURST)
    order = list(range(len(rows)))
    if shuffle:                       # the table is a map; order must not
        order = order[::-1]           # come from how pairs() walks it
    rt.execute("prev = {}")
    for slot, i in enumerate(order):
        key, text = rows[i]
        rt.execute('prev[%r] = { id = %r, text = %r, order = %d }'
                   % (key, key, text, i + 1))
    rt.execute('prev["Language_Title"] = { id = "Language_Title", '
               'text = "Language", order = 0 }')
    rt.execute("""
        ITBScreenText = {
            prev = prev,
            visible = function(id) return visibleIds[id] == true end,
        }
    """)
    rt.execute("visibleIds = { Language_Title = %s, Options_Title = true }"
               % ("true" if up else "false"))
    with open(os.path.join(SCRIPTS, "languagewindow.lua"),
              encoding="utf-8") as h:
        rt.execute(h.read())
    rt.execute("ITBLanguage.active = %s" % ("true" if up else "false"))
    return rt


def said(rt):
    return [str(v) for v in rt.eval("said").values()]


print(__doc__.strip().splitlines()[0])
print()

# -- the rows, in the game's order ---------------------------------------
rt = rig()
rt.execute("list = ITBLanguage.rowsForTest()")
got = [str(r["text"]) for r in rt.eval("list").values()]
check("every language row is found",
      len(got) == len(BURST),
      "%d of %d: %s" % (len(got), len(BURST), ", ".join(got)))
check("and they come out in the order the game drew them",
      got == [t for _, t in BURST],
      " | ".join(got))

rt = rig(shuffle=True)
rt.execute("list = ITBLanguage.rowsForTest()")
got = [str(r["text"]) for r in rt.eval("list").values()]
check("the order survives whatever order the text table is walked in",
      got == [t for _, t in BURST],
      "pairs() has no order of its own, which is why the rows carry one: "
      + " | ".join(got))

check("the window's own title is not mistaken for a choice",
      "Language" not in got, " | ".join(got))

# -- walking it ----------------------------------------------------------
print()
rt = rig()
rt.execute("ITBLanguage.move(1)")
check("down reads the first row and says where it is in the list",
      said(rt) and said(rt)[-1] == "English, 1 of 9", said(rt)[-1:])
rt.execute("ITBLanguage.move(1)")
check("and the next",
      said(rt)[-1].startswith("简体中文, 2 of 9"),
      said(rt)[-1])
rt.execute("ITBLanguage.move(-1)")
rt.execute("ITBLanguage.move(-1)")
check("up from the first wraps to the last",
      said(rt)[-1].endswith("9 of 9"), said(rt)[-1])

# -- Enter refuses rather than guessing ----------------------------------
print()
rt = rig()
rt.execute("ITBLanguage.move(1)")
rt.execute("ITBLanguage.activate()")
last = said(rt)[-1]
check("Enter says the row cannot be pressed yet",
      "cannot be pressed" in last, last)
check("and names the two things that do work today",
      "shift F9" in last and "F9 saves a screenshot" in last, last)
check("while nothing is clicked",
      "click" not in last.lower().replace("click there", ""),
      "a position this window never gave up is not one to invent - "
      "that is how the display-scaling faults were made")
check("and the log records the refusal with the row's name",
      any("Enter on English" in str(v) for v in rt.eval("logged").values()),
      "; ".join(str(v) for v in rt.eval("logged").values()))

# -- an empty window says so --------------------------------------------
rt = rig(burst=[])
rt.execute("ITBLanguage.move(1)")
check("a window with no rows does not pretend to have any",
      said(rt) and "Nothing to move through" in said(rt)[-1], said(rt)[-1:])

# -- options stands aside -----------------------------------------------
print()
with open(os.path.join(SCRIPTS, "options.lua"), encoding="utf-8") as h:
    options = h.read()
vis = re.search(r"local function visible\(\).*?\nend\n", options, re.S)
check("the options reader stands aside while this window is up",
      vis is not None and "Language_Title" in vis.group(0)
      and "ITBLanguage" in vis.group(0),
      "Options_Title stays up behind the modal, so the arrows went on "
      "walking the options list under it")

with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
check("the module is loaded, after options so options can see it",
      init.index('require(self.scriptPath .. "languagewindow")')
      > init.index('require(self.scriptPath .. "options")'),
      "options' visible() asks ITBLanguage.active")

# -- the language ids are the game's ------------------------------------
if not os.path.isfile(os.path.join(GAME, "scripts", "text.lua")):
    print("  --   the game's text.lua is not here, so the id check is "
          "skipped")
else:
    with open(os.path.join(GAME, "scripts", "text.lua"), encoding="utf-8",
              errors="replace") as h:
        text = h.read()
    theirs = set(re.findall(r"^\s*(Language_\w+)\s*=", text, re.M))
    with open(os.path.join(SCRIPTS, "languagewindow.lua"),
              encoding="utf-8") as h:
        mine = set(re.findall(r"^\t(Language_\w+) = true,", h.read(), re.M))
    check("every language the game has a string for is recognised",
          theirs == mine,
          "the game has %d and the mod knows %d; missing %s, extra %s"
          % (len(theirs), len(mine), sorted(theirs - mine),
             sorted(mine - theirs)))

print()
if failures:
    print("language_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("language_test: ok")
