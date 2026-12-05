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

#[[ sdlext/keycode_lookup.lua, read from the game when it is here so the
#   values cannot drift, and otherwise the SDL constants themselves. ]]
KEYS = {"ARROW_RIGHT": 0x4000004F, "ARROW_LEFT": 0x40000050,
        "ARROW_DOWN": 0x40000051, "ARROW_UP": 0x40000052,
        "HOME": 0x4000004A, "END": 0x4000004D,
        "RETURN": 13, "RETURN2": 0x40000058, "ESCAPE": 27}
LOOKUP = os.path.join(os.environ.get("ITB_GAMESRC", "/home/claude/gamesrc"),
                      "scripts", "mod_loader", "sdlext", "keycode_lookup.lua")
if os.path.isfile(LOOKUP):
    with open(LOOKUP, encoding="utf-8", errors="replace") as h:
        table = h.read()
    for k in list(KEYS):
        m = re.search(r"^t\.%s\s*=\s*(0x[0-9A-Fa-f]+|\d+)" % k, table, re.M)
        if m:
            KEYS[k] = int(m.group(1), 0)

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


def rig(up=True, burst=None, shuffle=False, title="Language"):
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("said = {}")
    rt.execute("logged = {}")
    rt.execute("function LOG(s) logged[#logged+1] = s end")
    rt.execute("function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end")
    rt.execute("""
        clicked, hovered = {}, {}
        W, H = 1536, 865
        function ScreenSizeX() return W end
        function ScreenSizeY() return H end
        ITBSpeech = {
            say = function(s) said[#said+1] = s end,
            sayf = function(f, ...) said[#said+1] = string.format(f, ...) end,
            click = function(x, y) clicked[#clicked+1] = { x = x, y = y } end,
            hover = function(x, y) hovered[#hovered+1] = { x = x, y = y } end,
            -- the shipped conversion, so the places are the real ones
            shotPoint = function(sx, sy)
                return W/2 + (sx - 960)/1.5, H/2 + (sy - 540)/1.5
            end,
        }
        modApi = { events = { onFrameDrawStart = { subscribe = function() end } },
                   scheduleHook = function(self, ms, fn) hooked = fn end }
        sdlext = { addPreKeyDownHook = function(fn) keyhook = fn end }
    """)
    #[[
    #  The REAL key names and the REAL values, from the Mod Loader's own
    #  table. 2.13.28 stubbed SDLKeycodes = { UP = 1, DOWN = 2 } here and
    #  so tested the module's invented names against themselves, which is
    #  how "up and down give me the main menu" got shipped. The harness
    #  must never define a name the loader does not.
    #]]
    rt.execute("SDLKeycodes = { %s }"
               % ", ".join("%s = %d" % (k, v) for k, v in KEYS.items()))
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
            textFor = function(id) return titles[id] end,
        }
        Settings = { language = 0 }
    """)
    rt.execute("titles = { Language_Title = %r }" % title)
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
# The last row is Close, which the mod adds; the languages come first.
rt.execute("list = ITBLanguage.rowsForTest()")
got = [str(r["text"]) for r in rt.eval("list").values()][:-1]
check("every language row is found",
      len(got) == len(BURST),
      "%d of %d: %s" % (len(got), len(BURST), ", ".join(got)))
check("and they come out in the order the game drew them",
      got == [t for _, t in BURST],
      " | ".join(got))

rt = rig(shuffle=True)
rt.execute("list = ITBLanguage.rowsForTest()")
got = [str(r["text"]) for r in rt.eval("list").values()][:-1]
check("the order survives whatever order the text table is walked in",
      got == [t for _, t in BURST],
      "pairs() has no order of its own, which is why the rows carry one: "
      + " | ".join(got))

check("the window's own title is not mistaken for a choice",
      "Language" not in got, " | ".join(got))

# -- walking it ----------------------------------------------------------
print()
rt = rig()
rt.execute("ITBLanguage.install()")
check("the module installs a key hook at all",
      rt.eval("keyhook") is not None,
      "without one nothing it does can ever be reached")


def press(rt, name):
    rt.execute("took = keyhook(%d)" % KEYS[name])
    return bool(rt.eval("took"))


check("and it takes the down arrow, by the loader's own name for it",
      press(rt, "ARROW_DOWN"),
      "SDLKeycodes.UP and .DOWN do not exist; a hook that does not take "
      "the key lets it fall through to the main menu's")
check("down reads the first row and says where it is in the list",
      said(rt) and said(rt)[-1] == "English, 1 of 9", said(rt)[-1:])
press(rt, "ARROW_DOWN")
check("and the next",
      said(rt)[-1].startswith("简体中文, 2 of 9"),
      said(rt)[-1])
press(rt, "ARROW_UP")
press(rt, "ARROW_UP")
check("up from the first wraps round to Close, the last row",
      "Close" in said(rt)[-1], said(rt)[-1])
press(rt, "ARROW_UP")
check("and once more reaches the last language",
      said(rt)[-1].endswith("9 of 9"), said(rt)[-1])

# -- the grid, measured off his screenshot --------------------------------
#
# The button borders were found in the shot by colour, not by eye: three
# columns centred at screen x 660, 960 and 1260 and six rows at y 359, 434,
# 509, 584, 659, 735, each button 271 by 61, on a 1920x1080 shot of a
# 1536x865 render. In the mod's measurement space that is columns 600, 960
# and 1320 and rows 323 + 90 per row.
print()
rt = rig()
rt.execute("list = ITBLanguage.rowsForTest()")
places = [(str(r["text"]), int(r["sx"]), int(r["sy"]))
          for r in rt.eval("list").values()]
WANT = [
    ("English", 600, 323), ("\u7b80\u4f53\u4e2d\u6587", 600, 413),
    ("\u7e41\u9ad4\u4e2d\u6587", 600, 503), ("Fran\u00e7ais", 600, 593),
    ("Deutsch", 600, 683), ("Italiano", 600, 773),
    ("Polski", 960, 323), ("Portugu\u00eas (Brasil)", 960, 413),
    ("\u0420\u0443\u0441\u0441\u043a\u0438\u0439", 960, 503),
]
for i, (name, wx, wy) in enumerate(WANT):
    got = places[i]
    check("%s is placed at (%d,%d)" % (name, wx, wy),
          got[1] == wx and got[2] == wy,
          "(%d,%d) - column %d, row %d of the grid"
          % (got[1], got[2], i // 6 + 1, i % 6 + 1))
check("the seventh row starts the second column",
      places[6][1] == 960 and places[6][2] == 323,
      "six to a column, which is what his screenshot shows: English "
      "through Italiano down the left, then Polski at the top of the next")
check("and a Close row is offered after the languages",
      places[-1][0] == "Close", places[-1][0])

# The shape of the thing, independent of the numbers: no two rows may
# share a place, or one of them can never be pressed.
seen, dupes = set(), []
for p in places:
    if (p[1], p[2]) in seen:
        dupes.append(p)
    seen.add((p[1], p[2]))
check("no two rows are placed on top of each other",
      not dupes,
      "the game's own Button registry puts eleven of them at (668,594), "
      "which is why those rects were not followed; these clash: %s"
      % (dupes[:3],))

# -- Arabic mirrors the columns -------------------------------------------
#
#     16:36:35  ITB Language: English clicked at render (528,288)
#     16:36:38  new text burst: 설정 | 게임플레이 | 비디오 ...
#
# He asked for English, with the game already in Arabic, and got Korean.
# English is the first row the game draws and 한국어 the thirteenth - not
# neighbours in any list, but the same row of column one and column three.
# The other three presses that session were all made from a left-to-right
# interface and all three landed.
print()
ARABIC_TITLE = "\u0627\u0644\u0644\u063a\u0629"      # اللغة
rt = rig(title=ARABIC_TITLE)
rt.execute("list = ITBLanguage.rowsForTest()")
places = [(str(r["text"]), int(r["sx"]), int(r["sy"]))
          for r in rt.eval("list").values()]
check("in Arabic the first row is in the rightmost column",
      places[0][1] == 1320 and places[0][2] == 323,
      "(%d,%d) - the game fills its columns from the right"
      % (places[0][1], places[0][2]))
check("and the seventh is in the middle one, as before",
      places[6][1] == 960, "%d" % places[6][1])
check("while the rows do not move",
      [p[2] for p in places[:6]] == [323, 413, 503, 593, 683, 773],
      "%s" % [p[2] for p in places[:6]])
rt.execute("ITBLanguage.announceForTest()")
check("the log says the columns were mirrored",
      any("MIRRORED" in str(v) for v in rt.eval("logged").values()),
      "a silent mirror is worse than none")
check("and the announcement still counts only the languages",
      any("17 choices" in v or "9 choices" in v for v in said(rt)),
      "; ".join(said(rt)[-1:]))

# Korean is not right to left, whatever its script looks like.
rt = rig(title="\uc5b8\uc5b4")                            # 언어
rt.execute("list = ITBLanguage.rowsForTest()")
first = list(rt.eval("list").values())[0]
check("Korean is not mirrored",
      int(first["sx"]) == 600,
      "x %d - his last press, English from a Korean interface, landed"
      % int(first["sx"]))

for title, want in (("Language", False), (ARABIC_TITLE, True),
                    ("\uc5b8\uc5b4", False), ("Fran\u00e7ais", False),
                    ("\u7b80\u4f53\u4e2d\u6587", False)):
    rt = rig(title=title)
    rt.execute("m = ITBLanguage.mirroredForTest()")
    check("%r is %sright to left" % (title, "" if want else "not "),
          bool(rt.eval("m")) == want,
          "Arabic is U+0600 to U+06FF, which is 0xD8 to 0xDB in UTF-8")

# -- left and right move a column, because this is a grid -----------------
print()
rt = rig()
rt.execute("ITBLanguage.install()")
press(rt, "ARROW_DOWN")
press(rt, "ARROW_RIGHT")
check("right moves a whole column, not a row",
      said(rt)[-1].startswith("Polski"),
      "%s - English is at the top of column one, Polski at the top of "
      "column two" % said(rt)[-1])
press(rt, "ARROW_LEFT")
check("and left comes back",
      said(rt)[-1].startswith("English"), said(rt)[-1])
check("Home and End are taken too",
      press(rt, "HOME") and press(rt, "END"),
      "every other screen in this mod offers them")

# -- Enter presses the row ------------------------------------------------
print()
rt = rig()
rt.execute("ITBLanguage.install()")
press(rt, "ARROW_DOWN")
check("Enter is taken by the hook",
      press(rt, "RETURN"), "it must not fall through either")
clicked = [(int(c["x"]), int(c["y"])) for c in rt.eval("clicked").values()]
check("Enter clicks the row it is standing on",
      len(clicked) == 1, "%d click(s)" % len(clicked))
# measured (600,323) at 1536x865 -> render (528,432.5-144.67)
check("at the render point the measurement converts to",
      clicked and clicked[0] == (528, 288),
      "%s - English is at render (528,288) on this screen" % (clicked[:1],))
check("and says which language it is choosing",
      any("Choosing English" in v for v in said(rt)), said(rt)[-2:])
check("while the log records the aim and where it came from",
      any("English clicked at render (528,288)" in str(v)
          for v in rt.eval("logged").values()),
      "; ".join(str(v) for v in rt.eval("logged").values())[-160:])

# Moving reads the row and points at it, so the game lights it up.
rt = rig()
rt.execute("ITBLanguage.install()")
press(rt, "ARROW_DOWN")
hovered = [(int(c["x"]), int(c["y"])) for c in rt.eval("hovered").values()]
check("moving points the cursor at the row as well as reading it",
      hovered and hovered[-1] == (528, 288), "%s" % (hovered[-1:],))

# -- an empty window still offers the way out ---------------------------
rt = rig(burst=[])
rt.execute("list = ITBLanguage.rowsForTest()")
only = [str(r["text"]) for r in rt.eval("list").values()]
check("a window with no language rows offers Close and nothing else",
      only == ["Close"], ", ".join(only))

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
