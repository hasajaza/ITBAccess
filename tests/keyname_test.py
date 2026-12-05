#!/usr/bin/env python3
"""
2.13.30: no module may invent a key name.

    "in options, select language I clicked on it, but pressing up and
     down is giving me the main menu options new game, continue..."

The language window's hook compared the key against SDLKeycodes.UP. The
Mod Loader's table (sdlext/keycode_lookup.lua:183-184) names them

    t.ARROW_DOWN = 0x40000051
    t.ARROW_UP   = 0x40000052

and has no UP or DOWN at all, so the comparison was against nil and was
never true. The hook took nothing, the key fell through to the next hook
in the chain - the main menu's, registered after it - and the main menu
read out Continue and New Game over a window it was not on.

Nothing about that fails loudly. The module loads, installs, announces
itself and looks perfectly healthy; only the keys do nothing. The same
trap is already written up in mapprobe.lua, which builds its key table a
pair at a time precisely because "a field this install does not have is
nil".

So this suite checks every SDLKeycodes name in all of the mod's modules
against the Mod Loader's own table. It needs the game's scripts next to
the mod (ITB_GAMESRC, or /home/claude/gamesrc) and skips without them.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
GAME = os.environ.get("ITB_GAMESRC", "/home/claude/gamesrc")

LOOKUP = os.path.join(GAME, "scripts", "mod_loader", "sdlext",
                      "keycode_lookup.lua")
if not os.path.isfile(LOOKUP):
    print("keyname_test: skipped - the loader's keycode table is not here")
    sys.exit(0)

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


with open(LOOKUP, encoding="utf-8", errors="replace") as h:
    lookup = h.read()
known = set(re.findall(r"^t\.([A-Za-z_0-9]+)\s*=", lookup, re.M))
known |= set(re.findall(r"^function t\.([A-Za-z_0-9]+)", lookup, re.M))

print(__doc__.strip().splitlines()[0])
print()
check("the loader's keycode table was read",
      len(known) > 100, "%d name(s)" % len(known))
check("and it has ARROW_UP and ARROW_DOWN",
      "ARROW_UP" in known and "ARROW_DOWN" in known, sorted(known)[:5])
check("while UP and DOWN are not names it has",
      "UP" not in known and "DOWN" not in known,
      "if the loader ever adds them this suite's whole point changes")


def code_lines(src):
    """The file with its comments taken out, so a name mentioned in a note
    is not mistaken for one the code uses. mapprobe.lua writes
    '[SDLKeycodes.X]' inside a comment explaining this very trap."""
    src = re.sub(r"--\[\[.*?--\]\]", "", src, flags=re.S)
    return "\n".join(l for l in src.splitlines()
                     if not l.lstrip().startswith("--"))


used, bad = {}, {}
for fn in sorted(os.listdir(SCRIPTS)):
    if not fn.endswith(".lua"):
        continue
    with open(os.path.join(SCRIPTS, fn), encoding="utf-8") as h:
        src = code_lines(h.read())
    for name in sorted(set(re.findall(r"SDLKeycodes\.([A-Za-z_0-9]+)", src))):
        used.setdefault(name, []).append(fn)
        if name not in known:
            bad.setdefault(fn, []).append(name)

print()
check("every key name the mod uses is one the loader defines",
      not bad,
      "; ".join("%s uses %s" % (fn, ", ".join(n)) for fn, n in bad.items()))
check("and there are plenty of them to get wrong",
      len(used) > 15, "%d distinct name(s) across the modules" % len(used))

# The arrows in particular, since a screen that cannot be walked is the
# failure this came from and it is silent.
print()
ARROWS = ("ARROW_UP", "ARROW_DOWN")
walkers = sorted(set(sum((used.get(a, []) for a in ARROWS), [])))
check("the screens that are walked with the arrows all use ARROW_*",
      len(walkers) >= 10,
      "%d module(s): %s" % (len(walkers), ", ".join(walkers)))
check("the language window among them",
      "languagewindow.lua" in walkers,
      "it is the one that had this wrong")

# And a reader that owns a modal must be the only one that does.
print()
with open(os.path.join(SCRIPTS, "mainmenu.lua"), encoding="utf-8") as h:
    mainmenu = h.read()
blocked = re.search(r"local function blocked\(\).*?\nend\n", mainmenu, re.S)
check("the main menu stands aside for the language window",
      blocked is not None and "Language_Title" in blocked.group(0),
      "while that window is up the game stops drawing Options_Title, so "
      "nothing else was holding the main menu back")
for other in ("Options_Title", "Profile_Title", "New_Profile_Title",
              "Delete_Confirm_Title", "Stats_Header"):
    check("and still for %s" % other,
          blocked is not None and other in blocked.group(0),
          "a window that was already handled must not be dropped")

print()
if failures:
    print("keyname_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("keyname_test: ok - %d name(s) across the mod, all of them the "
      "loader's" % len(used))
