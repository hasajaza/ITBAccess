"""Where the island's names are read from when OneDrive has the folder.

His 21 December log, fifteen times:

    the save file is not used for names - there is no file at
    C:/Users/player/OneDrive/Documents/My Games/Into The Breach/
    profile_Alpha/saveData.lua, and reading it anyway gave:
    itb_io.lua:142: Failed to read file ... as string: callback error

and every region nameless with it. Two different things produce that
line and the log cannot tell them apart: the file is there and the
loader's own reader will not open it, or the file is not there at all
because Windows moved Documents into OneDrive - or did not, and the game
believes it did.

2.13.49 answered the first with plain Lua io. 2.13.50 answers the second
by trying the same path with OneDrive taken out of it, or put into it.
Both only after the loader's reader has already failed.

The swap is lifted out of the shipped islandmap.lua and run.
"""

import os
import re

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "..", "work", "ITB_Speech", "scripts",
                       "islandmap.lua"), encoding="utf-8") as h:
    island = h.read()

FAILED = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        FAILED.append(label)
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


SWAP = island[island.index("\t\t\tlocal tries = { file }"):]
SWAP = SWAP[:SWAP.index("\t\t\tfor _, path in ipairs(tries) do")]

L = lua51.LuaRuntime(unpack_returned_tuples=True)
L.execute("function swapOf(file)\n" + SWAP.replace("\t", "") + "\nreturn tries\nend")


def tries(path):
    t = L.globals().swapOf(path)
    return [t[i] for i in range(1, len(t) + 1)]


print("savepath_test: the path it tries when the first one fails")

HIS = ("C:/Users/player/OneDrive/Documents/My Games/Into The Breach/"
       "profile_Alpha/saveData.lua")
got = tries(HIS)
check("his own path is tried first, unchanged", got[0] == HIS, got[0])
check("...then the same path without OneDrive",
      len(got) == 2 and got[1] == ("C:/Users/player/Documents/My Games/"
                                   "Into The Breach/profile_Alpha/"
                                   "saveData.lua"),
      str(got))

PLAIN = "C:/Users/player/Documents/My Games/Into The Breach/saveData.lua"
got = tries(PLAIN)
check("a path without OneDrive gets the OneDrive one as its second",
      len(got) == 2
      and got[1] == ("C:/Users/player/OneDrive/Documents/My Games/"
                     "Into The Breach/saveData.lua"),
      str(got))

BACK = ("C:\\Users\\player\\OneDrive\\Documents\\My Games\\Into The Breach"
        "\\saveData.lua")
got = tries(BACK)
check("backslashes are swapped the same way",
      len(got) == 2
      and got[1] == ("C:\\Users\\player\\Documents\\My Games\\"
                     "Into The Breach\\saveData.lua"),
      str(got))

ODD = "C:/Games/ITB/saveData.lua"
got = tries(ODD)
check("a path with neither is left alone, and tried once",
      got == [ODD], str(got))

check("the swap never drops the folder it is looking for",
      all("My Games" in p or "ITB" in p
          for p in tries(HIS) + tries(PLAIN) + tries(BACK) + tries(ODD)))
check("and never produces OneDrive twice",
      "OneDrive/Documents/OneDrive" not in " ".join(tries(PLAIN)),
      str(tries(PLAIN)))

print()
print("savepath_test: it stays a last resort")

check("the loader's own reader is still tried first",
      island.index("modApi:loadIntoEnv(file)") < island.index("local tries = { file }"))
check("the extra paths are only reached when that failed",
      island.index("if not okLoad or type(loaded) ~= \"table\" then")
      < island.index("local tries = { file }"))
check("every read is inside a pcall with an environment of its own",
      "setfenv(chunk, box)" in island
      and island.count("local okPlain, plain = pcall(function()") == 1)
check("whichever path opened is named, once",
      "so plain Lua opened %s instead" in island
      and "I.saidPlainRead" in island)
check("and when none of them open, the list is logged once",
      "I.saidTriedPaths" in island
      and 'tried %d path(s)' in island,
      "so the next report says where to look instead of guessing again")

print()
if FAILED:
    print("savepath_test: %d FAILED" % len(FAILED))
    for f in FAILED:
        print("   - %s" % f)
    raise SystemExit(1)
print("savepath_test: ok")
