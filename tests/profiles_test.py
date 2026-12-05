#!/usr/bin/env python3
"""
2.13.29: the last profile could never be deleted from the mod's list.

    "after deleting profile I clicked on create new profile but it didn't
     work, I need to press on profile alpha which should be deleted to
     create a new profile"

His 16:04 log, exactly:

    16:04:20  Dialog: yes closed the dialog
    16:04:21  text burst: None | Profile: None
    16:04:32  Create new profile click at render (731,432)
              -> window still open, profile
    16:04:43  click at render (731,339)
              -> window [New_Profile_Title] shown

Alpha was gone and the window had moved Create New Profile up into the
first row, while the mod went on offering three stops for a profile that
no longer existed. So Create was clicked one row below itself, and the row
the mod called "Profile Alpha" was the thing that worked.

The cause was the mod's own memory. profileNames() narrows the folders on
disk to the names actually drawn on screen - the game does not delete a
profile's folder, so the folder list only ever grows - and when nothing is
drawn it falls back to the last answer, because at the instant the window
opens nothing has been painted yet. "Nothing drawn" also means "there are
no profiles", and the two were not told apart.

Button_Profile is the window's own Create New Profile caption, and his
burst has it the moment the window opened. Once that is on screen the
window has drawn its contents, so a name missing from them is gone rather
than late.

This suite runs the shipped profileNames() and items().
"""
import os
import re
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


with open(os.path.join(SCRIPTS, "profiles.lua"), encoding="utf-8") as h:
    src = h.read()
BLOCK = re.search(r"local ROWS = \{.*?\nlocal function visible\(\)",
                  src, re.S)
if BLOCK is None:
    print("profiles_test: FAIL - profiles.lua no longer holds these")
    sys.exit(1)


def rig(folders, drawn, window_drawn=True, last_seen=None):
    """folders: profile_<name> dirs on disk. drawn: text the game is
    drawing. window_drawn: whether Button_Profile is up."""
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    rt.execute("logged = {}")
    rt.execute("function LOG(s) logged[#logged+1] = s end")
    rt.execute("function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end")
    rt.execute("ITBProfiles = { lastSeen = nil }")
    rt.execute("P = ITBProfiles")
    if last_seen is not None:
        rt.execute("P.lastSeen = { %s }"
                   % ", ".join("%r" % n for n in last_seen))

    # The save folder, as Directory.savedata() gives it. A deleted profile
    # keeps its folder; an emptied one is a leftover.
    dirs = ", ".join(
        '{ name = function() return %r end, '
        'files = function() return { %s } end }'
        % ("profile_" + n, "'a'" if alive else "")
        for n, alive in folders)
    rt.execute("Directory = { savedata = function() return "
               "{ directories = function() return { %s } end } end }" % dirs)

    rt.execute("Settings = { last_profile = 'Alpha' }")
    prev = ", ".join("{ text = %r }" % t for t in drawn)
    vis = "true" if window_drawn else "false"
    rt.execute("""
        ITBScreenText = {
            prev = { %s },
            visible = function(id)
                if id == "Button_Profile" then return %s end
                return false
            end,
        }
    """ % (prev, vis))
    # The locals are lifted out as globals so the harness can call them.
    body = BLOCK.group(0).replace("local function visible()", "")
    body = body.replace("local function profileNames", "function profileNames")
    body = body.replace("local function currentProfile", "function currentProfile")
    body = body.replace("local function items", "function items")
    rt.execute(body)
    rt.execute("""
        function namesNow() return profileNames() end
        function itemsNow() return items() end
    """)
    return rt


def names(rt):
    return [str(v) for v in rt.eval("namesNow()").values()]


def stops(rt):
    return [(str(i["kind"]), str(i["name"]), int(i["sx"]), int(i["sy"]))
            for i in rt.eval("itemsNow()").values()]


print(__doc__.strip().splitlines()[0])
print()

# -- what he had before the delete ---------------------------------------
rt = rig([("Alpha", True)], ["Alpha", "Create New Profile", "Select profile"])
check("one profile on disk and on screen is one profile",
      names(rt) == ["Alpha"], ", ".join(names(rt)))
s = stops(rt)
check("and the window offers it, its delete, and Create below them",
      [k for k, _, _, _ in s] == ["profile", "delete", "create"],
      ", ".join(n for _, n, _, _ in s))
check("with Create on the second row",
      s[2][3] == 539,
      "row y %d - the rows are 400, 539 and 679" % s[2][3])

# -- the delete, which is where it went wrong ----------------------------
#
# The folder survives, the name stops being drawn, and the window is still
# up with its Create New Profile caption on screen.
print()
rt = rig([("Alpha", True)], ["Create New Profile", "Select profile", "None"],
         last_seen=["Alpha"])
check("a profile whose name has stopped being drawn is gone",
      names(rt) == [],
      "%s - the folder is still there, which is why the screen decides"
      % (names(rt),))
s = stops(rt)
check("so the window offers Create and nothing else",
      [k for k, _, _, _ in s] == ["create"],
      ", ".join("%s (%d,%d)" % (n, x, y) for _, n, x, y in s))
check("and Create has moved up into the first row",
      s[0][3] == 400,
      "row y %d - his log has the click at render (731,339), which is "
      "measured y 400, opening the New Profile window" % s[0][3])
check("the log says what it concluded and why",
      any("names nobody" in str(v) for v in rt.eval("logged").values()),
      "; ".join(str(v) for v in rt.eval("logged").values()))

# -- and the case the memory was written for is still safe ---------------
#
# The instant the window opens, nothing has been drawn yet. The old answer
# must stand, or the list would blink empty every time it opened.
print()
rt = rig([("Alpha", True)], ["Profile: Alpha"], window_drawn=False,
         last_seen=["Alpha"])
check("before the window has drawn, the last answer still stands",
      names(rt) == ["Alpha"],
      "%s - Button_Profile is not on screen yet, so nothing is concluded "
      "from an empty screen" % (names(rt),))

rt = rig([("Alpha", True), ("Beta", True)], [], window_drawn=False)
check("and with no memory at all the folders stand",
      names(rt) == ["Alpha", "Beta"], ", ".join(names(rt)))

# -- the rest of what profileNames has always done -----------------------
print()
rt = rig([("Alpha", True), ("Ghost", False)],
         ["Alpha", "Create New Profile"])
check("an emptied folder is not a profile",
      names(rt) == ["Alpha"], ", ".join(names(rt)))

rt = rig([("Alpha", True), ("Beta", True)],
         ["Beta", "Alpha", "Create New Profile"])
check("two profiles come back in name order, not folder order",
      names(rt) == ["Alpha", "Beta"], ", ".join(names(rt)))
s = stops(rt)
check("and Create sits below both of them",
      [k for k, _, _, _ in s] == ["profile", "delete", "profile", "delete",
                                  "create"]
      and s[4][3] == 679,
      ", ".join("%s@%d" % (n, y) for _, n, _, y in s))

rt = rig([("Alpha", True)], ["Alpha", "Create New Profile"])
check("the profile in use is named as such",
      "in use" in stops(rt)[0][1], stops(rt)[0][1])

print()
if failures:
    print("profiles_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("profiles_test: ok")
