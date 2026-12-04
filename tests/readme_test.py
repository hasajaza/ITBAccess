#!/usr/bin/env python3
"""
2.12.3: the README's key table must match the code.

A key list that has drifted is worse than no key list: a blind player has no
way to discover the real binding by looking. So the plain-letter table is
checked against ITBHotkeys.MOD_PLAIN_KEYS, which is the list the clash
report reads, and every Ctrl letter is checked against the Ctrl block in
init.lua.

It also pins the two things the install depends on - the version and the
folder name - because the mod and the companion talk through a fixed path,
mods/ITB_Speech/speech.txt, and a renamed folder loads but stays silent.
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "work", "ITB_Speech")
SCRIPTS = os.path.join(ROOT, "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


readme_path = os.path.join(ROOT, "README.md")
if not os.path.isfile(readme_path):
    print("readme_test: FAIL - there is no README.md to ship")
    sys.exit(1)

with open(readme_path, encoding="utf-8") as h:
    readme = h.read()
with open(os.path.join(SCRIPTS, "init.lua"), encoding="utf-8") as h:
    init = h.read()
with open(os.path.join(SCRIPTS, "hotkeys.lua"), encoding="utf-8") as h:
    hotkeys = h.read()

readme_low = readme.lower()

print("readme_test: the README matches the code")

# -- the version and the folder name -------------------------------------
version = re.search(r'version\s*=\s*"(\d+\.\d+\.\d+)"', init).group(1)
check("the README names the version in init.lua",
      ("Version %s" % version) in readme,
      "init.lua is %s; the README says something else" % version)

channel = re.search(r'local CHANNEL\s*=\s*"([^"]+)"', init).group(1)
check("the README names the folder the channel path requires",
      "ITB_Speech" in channel and "ITB_Speech" in readme,
      "the channel is %r, so the folder name is not free" % channel)

GAME_KEYS = {"a", "s", "d", "z", "x", "c", "f", "g", "h", "m", "r"}

# -- the plain letters ----------------------------------------------------
# Rows like "| I | ... |" in the mission and acting tables.
rows = re.findall(r"^\|\s*([A-Za-z])\s*\|", readme, re.M)
claimed = set(r.lower() for r in rows) - GAME_KEYS

listed = re.search(r"MOD_PLAIN_KEYS\s*=\s*\{(.*?)\}", hotkeys, re.S).group(1)
bound = set(re.findall(r'"([a-z])"', listed))

check("every plain key the README claims is in MOD_PLAIN_KEYS",
      claimed <= bound,
      "the README claims %s, which the code does not list"
      % sorted(claimed - bound))
check("every plain key the code binds is in the README",
      bound <= claimed,
      "the code binds %s, which the README does not mention"
      % sorted(bound - claimed))

# -- and none of them is the game's --------------------------------------
# "no also f,g,h are used by the game to select deploid units, and m is
#  used to mute so stop using keys that the game uses"
check("the code takes no key the game uses",
      not (bound & GAME_KEYS),
      "binds %s" % sorted(bound & GAME_KEYS))
check("the README says which keys are the game's own",
      "the game's own" in readme_low or "passed straight" in readme_low,
      "a player needs to know which keys the mod did not invent")

# -- the Ctrl layer ------------------------------------------------------
# Everything after "if ctrlHeld() then" in the board chain.
ctrl_at = init.find("if ctrlHeld() then")
ctrl_block = init[ctrl_at:ctrl_at + 6000] if ctrl_at != -1 else ""
ctrl_bound = set(re.findall(r"keycode == SDLKeycodes\.([a-z])\b", ctrl_block))

ctrl_claimed = set(m.lower() for m in
                   re.findall(r"^\|\s*Ctrl \+ ([A-Za-z])\s*\|", readme, re.M))
check("the Ctrl keys the README lists are bound behind ctrlHeld()",
      ctrl_claimed and ctrl_claimed <= ctrl_bound,
      "README claims %s; the Ctrl block binds %s"
      % (sorted(ctrl_claimed), sorted(ctrl_bound)))

# -- the beta warning has to survive -------------------------------------
# The single most important thing in it: this is one machine, one
# resolution, and a bug report needs the reporter's own.
for phrase, why in (
        ("beta", "a first release must say what it is"),
        ("1920", "the measured resolution is the main risk"),
        ("resolution", "a bug report without it cannot be acted on"),
        ("modloader.log", "the log is what makes a report usable"),
):
    check("the README still mentions %r" % phrase,
          phrase.lower() in readme.lower(), why)

# -- the speech backends the README claims must be the real ones ---------
#
# This check exists because I got it wrong. I grepped speak.ps1 for "jaws"
# in lower case, found nothing, and wrote "there is no direct JAWS support"
# into the README - while he had been playing with JAWS the whole time.
# The file says JAWS thirty times, in capitals. So the search here is
# case-insensitive, and every backend in the code must be named in the
# README rather than the other way round.
with open(os.path.join(ROOT, "speak.ps1"), encoding="utf-8") as h:
    companion = h.read()
low = companion.lower()

# Matched on a word boundary, not as a bare substring: "sapi" occurs
# inside "JawsApi", which made the first version of this check pass for
# the wrong reason - the same carelessness as the case-sensitive grep.
def mentions(text, word):
    return re.search(r"\b" + word + r"\b", text) is not None

BACKENDS = (
    ("JAWS", "freedomsci.jawsapi", "jaws"),
    ("NVDA", "nvdacontrollerclient", "nvda"),
    ("SAPI", "system.speech.synthesis.speechsynthesizer", "sapi"),
)
for name, in_code, in_readme in BACKENDS:
    present = in_code in low
    check("the companion still speaks through %s" % name, present,
          "%r is gone from speak.ps1, so the README is now wrong" % in_code)
    if present:
        check("and the README says so", mentions(readme_low, in_readme),
              "the README does not mention %s at all" % name)

check("the README does not deny a backend the code has",
      not re.search(r"no (direct )?(jaws|nvda|sapi)", readme_low),
      "it says a screen reader is unsupported when speak.ps1 supports it")

# The order matters to what a user hears: Speak() offers each line to JAWS,
# then NVDA, then SAPI, and the first that answers takes it.
order = []
for name, marker in (("jaws", "tryjaws"), ("nvda", "trynvda"),
                     ("sapi", "$sapi -ne $null")):
    at = low.find(marker, low.find("function speak("))
    if at != -1:
        order.append((at, name))
order.sort()
def first_at(text, word):
    m = re.search(r"\b" + word + r"\b", text)
    return m.start() if m else -1

check("the README lists the backends in the order Speak() tries them",
      [n for _, n in order] == ["jaws", "nvda", "sapi"]
      and (lambda sec: first_at(sec, "jaws") < first_at(sec, "nvda")
           < first_at(sec, "sapi"))(
               readme_low[readme_low.find("## speech output"):]),
      "code order %r, README order jaws=%d nvda=%d sapi=%d"
      % ([n for _, n in order], first_at(readme_low, "jaws"),
         first_at(readme_low, "nvda"), first_at(readme_low, "sapi")))

# -- what he asked the README to carry -----------------------------------
#
# "I don't want you to use ** because they are so annowing when using a
#  screen reader"
check("there is no bold markup anywhere in it",
      "**" not in readme,
      "asterisks are read out as characters by a screen reader")

# "change the read me to mention the new installation method and the
#  manual method"
check("both ways of installing are described",
      "install.cmd" in readme_low and "by hand" in readme_low
      and "uninstall_modloader" in readme_low,
      "the installer, the manual steps, and how to undo it")

# "mention also 1,2 to select weapon and enter is used to activate the hit
#  in addition to y"
check("1 and 2 arming the weapons is in the key tables",
      re.search(r"^\|\s*1\s*\|", readme, re.M) is not None
      and re.search(r"^\|\s*2\s*\|", readme, re.M) is not None,
      "these are the game's WEAPON1 and WEAPON2 hotkeys")
check("Enter is given as a way to fire, next to Y",
      re.search(r"^\|\s*Enter\s*\|", readme, re.M) is not None,
      "init.lua:2089 sends Enter to fireHere, or moveHere while moving")

# "in the mech screen explain how to activate an update, or change a pilot
#  or a weapon"
check("the mech screen has a section of its own",
      "### the mech screen" in readme_low, "")
for job in ("install an upgrade", "change a pilot", "change a weapon"):
    check("it explains how to %s" % job, job in readme_low, "")

# "the keys I want you to put them in a table for each screen"
tables = readme.count("| Key | What it")
check("the keys are in tables, one per screen",
      tables >= 5, "only %d key tables" % tables)

# -- the licence question is not silently left open ----------------------
check("the licence position is stated one way or the other",
      "Licence" in readme or "License" in readme,
      "a public release needs this settled")

print()
if failures:
    print("readme_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("readme_test: ok")
