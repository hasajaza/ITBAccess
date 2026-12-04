#!/usr/bin/env python3
"""
The one-step installer, run for real.

A blind player presses install.cmd once and everything has to land in the
right place: the mod loader in the game's base folder (its own README says
"extract the zip file into the game's base directory"), the speech mod in
mods\\ITB_Speech, and NVDA's controller client beside the companion.

Nothing here can be checked by eye on the day, so these drive install.ps1
against a fake game folder and inspect what came out. The installer builds
every path from parts rather than writing backslashes, which is what makes
that possible off Windows.

Needs PowerShell. If pwsh is not on this machine the suite says so and
passes, rather than failing for a missing tool - but then the installer is
UNTESTED, which the message says plainly.
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
INSTALLER = os.path.join(HERE, "..", "installer")
TMP = "/tmp/installer_test"

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


def find_pwsh():
    for cand in ("/opt/pwsh/pwsh", "pwsh", "powershell"):
        if os.path.isfile(cand) and os.access(cand, os.X_OK):
            return cand
        found = shutil.which(cand)
        if found:
            return found
    return None


PWSH = find_pwsh()

print("installer_test: the one-step installer")

if PWSH is None:
    print("  SKIP - no PowerShell on this machine, so the installer is")
    print("         UNTESTED here. Install pwsh to check it:")
    print("         curl -sSL -o /tmp/p.tar.gz https://github.com/PowerShell/"
          "PowerShell/releases/download/v7.4.6/"
          "powershell-7.4.6-linux-x64.tar.gz")
    print("         mkdir -p /opt/pwsh && tar -xzf /tmp/p.tar.gz -C /opt/pwsh")
    print("installer_test: skipped")
    sys.exit(0)


def fake_game(path):
    """A game folder is recognised by resources/resource.dat plus scripts,
    which the mod loader's own uninstaller proves are in every install."""
    shutil.rmtree(path, ignore_errors=True)
    os.makedirs(os.path.join(path, "resources"))
    os.makedirs(os.path.join(path, "scripts"))
    with open(os.path.join(path, "resources", "resource.dat"), "w") as h:
        h.write("x")
    with open(os.path.join(path, "scripts", "modloader.lua"), "w") as h:
        h.write("y")


def run(game, cwd=None, stdin="", env=None):
    full = dict(os.environ)
    full.update(env or {})
    proc = subprocess.run(
        [PWSH, "-NoProfile", "-File", "./install.ps1"] +
        ([game] if game else []),
        cwd=cwd or INSTALLER, input=stdin, capture_output=True, text=True,
        timeout=300, env=full)
    return proc.returncode, proc.stdout + proc.stderr


# -- 0. it parses -------------------------------------------------------
proc = subprocess.run(
    [PWSH, "-NoProfile", "-Command",
     '$e=$null; [void][System.Management.Automation.Language.Parser]'
     '::ParseFile("./install.ps1",[ref]$null,[ref]$e); '
     'if($e.Count){$e|%{"L$($_.Extent.StartLineNumber): $($_.Message)"};'
     'exit 1}'],
    cwd=INSTALLER, capture_output=True, text=True, timeout=120)
check("install.ps1 parses", proc.returncode == 0,
      (proc.stdout + proc.stderr)[:300])

# -- 1. a clean install -------------------------------------------------
game = os.path.join(TMP, "clean")
fake_game(game)
code, out = run(game)
check("a clean install finishes", "Everything is in place." in out,
      out[-400:])

WANT = [
    ("lua5.1.dll", "the mod loader's Lua proxy"),
    ("lua5.1-original.dll", "the original it replaced, for uninstalling"),
    ("opengl32.dll", "the loader's other proxy"),
    ("ftldat.dll", "the loader's archive DLL"),
    ("itb_io.dll", "the loader's io DLL"),
    ("uninstall_modloader.bat", "the loader's own uninstaller"),
    (os.path.join("scripts", "mod_loader"), "the loader's Lua"),
    (os.path.join("mods", "ITB_Speech", "scripts", "init.lua"), "the mod"),
    (os.path.join("mods", "ITB_Speech", "speak.ps1"), "the companion"),
    (os.path.join("mods", "ITB_Speech", "run_hidden.vbs"),
     "the hidden launcher"),
    (os.path.join("mods", "ITB_Speech", "start_speech.cmd"),
     "the manual fallback"),
    (os.path.join("mods", "ITB_Speech", "README.md"), "the README"),
]
missing = [why for rel, why in WANT
           if not os.path.exists(os.path.join(game, rel))]
check("everything it has to install is there", not missing,
      "missing: %s" % ", ".join(missing))

# The folder name is load-bearing: the mod and the companion talk through
# mods\\ITB_Speech\\speech.txt, a path fixed in the mod's own code.
check("the mod folder is named exactly ITB_Speech",
      os.path.isdir(os.path.join(game, "mods", "ITB_Speech")),
      "any other name loads and stays silent")

# -- 2. the NVDA client, named for what it actually is -------------------
mod_dir = os.path.join(game, "mods", "ITB_Speech")
dlls = [f for f in os.listdir(mod_dir)
        if f.lower().startswith("nvdacontrollerclient")]
check("an NVDA client is installed", bool(dlls), str(os.listdir(mod_dir)))
check("and is named for the architecture it is built for",
      dlls and dlls[0] in ("nvdaControllerClient32.dll",
                           "nvdaControllerClient64.dll"),
      "%r - the companion tries every nvdaControllerClient*.dll and logs "
      "which one loaded, so the suffix is what makes its log readable"
      % (dlls,))
# 2.12.3 checked here that a 32-bit client was "called out" against
# 64-bit PowerShell. That check is gone with its premise: the installer
# is not what loads the DLL, so its own bitness was never the right
# comparison. See check 11 below for what replaced it.

# -- 3. running it twice is safe ----------------------------------------
code, out2 = run(game)
check("a second run finishes too", "Everything is in place." in out2,
      out2[-300:])
check("and says it is replacing what was there",
      "already here" in out2, out2[:400])
missing = [why for rel, why in WANT
           if not os.path.exists(os.path.join(game, rel))]
check("with everything still in place after it", not missing,
      "missing: %s" % ", ".join(missing))

# -- 4. a stale module from an older copy cannot survive ----------------
# Scripts are wiped before copying, so a module deleted in a later version
# is not left behind to be loaded.
stale = os.path.join(mod_dir, "scripts", "zz_removed_module.lua")
with open(stale, "w") as h:
    h.write("-- left over from an older version\n")
run(game)
check("a module left over from an older copy is removed",
      not os.path.exists(stale),
      "it would still be required by the loader")

# -- 5. the wrong folder is refused ------------------------------------
code, out = run("/tmp")
check("a folder that is not the game is refused",
      code != 0 and "does not look like Into the Breach" in out,
      out[-300:])

# -- 6. a half-unzipped download is refused ----------------------------
stage = os.path.join(TMP, "stage")
shutil.rmtree(stage, ignore_errors=True)
os.makedirs(stage)
shutil.copy(os.path.join(INSTALLER, "install.ps1"), stage)
code, out = run(game, cwd=stage)
check("a missing mod loader zip is refused before anything is changed",
      code != 0 and "ITB-ModLoader" in out, out[-300:])

shutil.copy(os.path.join(INSTALLER, "ITB-ModLoader-2.9.6.zip"), stage)
code, out = run(game, cwd=stage)
check("a missing ITB_Speech folder is refused too",
      code != 0 and "ITB_Speech folder" in out, out[-300:])

# -- 7. it finds the game when told nothing, by asking -----------------
game2 = os.path.join(TMP, "typed")
fake_game(game2)
code, out = run(None, stdin=game2 + "\n")
check("with no argument it searches, then asks, then installs",
      "Looking for Into the Breach" in out
      and "Everything is in place." in out, out[-300:])

# -- 8. and refuses to go on if nothing is typed -----------------------
code, out = run(None, stdin="\n")
check("pressing Enter on its own changes nothing",
      code != 0 and "Nothing was typed" in out, out[-300:])

# -- 9. the launcher the player actually presses -----------------------
with open(os.path.join(INSTALLER, "install.cmd"), "rb") as h:
    cmd = h.read()
check("install.cmd has Windows line endings",
      b"\r\n" in cmd, "a cmd file with bare newlines can misparse")
check("install.cmd runs install.ps1 beside it, not from the current folder",
      b'"%~dp0install.ps1"' in cmd,
      "pressed from Explorer the working folder may be anywhere")
check("install.cmd passes an argument through",
      b"%*" in cmd, "so the game folder can be typed to skip the search")
check("install.cmd does not need the execution policy changed first",
      b"-ExecutionPolicy Bypass" in cmd, "")

# -- 10. the installer speaks the way the mod does ----------------------
#
# 2.12.7: the first version went straight to SAPI, so a JAWS user heard
# the Windows voice talking over JAWS reading the same console. The mod has
# spoken through JAWS since 0.98.0; the thing that installs it should not
# differ.
with open(os.path.join(INSTALLER, "install.ps1"), encoding="utf-8") as h:
    ps = h.read()

jaws_at = ps.find("FreedomSci.JawsApi")
sapi_at = ps.find("SAPI.SpVoice")
check("the installer tries JAWS", jaws_at != -1,
      "it would speak over a JAWS user in the Windows voice")
check("and tries it before SAPI", jaws_at != -1 and sapi_at != -1
      and jaws_at < sapi_at,
      "offsets jaws %r sapi %r" % (jaws_at, sapi_at))
check("SAPI is only built when JAWS did not answer",
      'if ($jaws -eq $null) {' in ps,
      "two voices otherwise")
check("JAWS is tested with a real call, not just created",
      "$jaws.SayString" in ps,
      "the COM object exists before JAWS is running; only a call tells")

# -- NVDA gets a turn before the Windows voice --------------------------
#
#     "sapi was reading the steps and not NVDA (not a big problem)"
#
# Same mistake as 2.12.7, one screen reader along: this installs a client
# for NVDA and then talked over NVDA in the Windows voice.
nvda_at = ps.find("nvdaController_testIfRunning")
check("the installer tries NVDA too",
      nvda_at != -1,
      "it installs NVDA's own client and then spoke over it")
check("after JAWS and before SAPI",
      nvda_at != -1 and jaws_at < nvda_at < sapi_at,
      "offsets jaws %r nvda %r sapi %r" % (jaws_at, nvda_at, sapi_at))
check("NVDA is tested for running, not just loaded",
      "nvdaController_testIfRunning() -eq 0" in ps,
      "the client loads whether or not NVDA is there, exactly like the "
      "JAWS COM object")
check("SAPI is only built when neither answered",
      "if ($nvda -eq $null) {" in ps,
      "two voices otherwise")
check("and a client of the wrong architecture is explained, once",
      "$nvdaNote" in ps and "makes no difference to the mod" in ps,
      "a silence where NVDA should be is a fault to him; a sentence is "
      "not")

# -- 11. the bitness measured is the game's, not the installer's ---------
#
# 2.12.8: "I tryed NVDA with this 32 build and it works normally with the
# game". He was right. 2.12.3 compared the client against [IntPtr]::Size,
# the bitness of the installer itself, which Explorer starts as 64-bit.
# But the installer does not load that DLL - the companion does, and the
# companion is started by the game. Into the Breach is 32-bit, which the
# mod loader's own x86 proxies prove, and a 32-bit parent launching
# PowerShell by name gets 32-bit PowerShell through WOW64 redirection.
def ps_code(text):
    """install.ps1 with its comments removed, so a check cannot match the
    note that explains why something was taken out."""
    out = []
    for line in text.split("\n"):
        stripped = line.lstrip()
        if stripped.startswith("#"):
            continue
        out.append(line.split(" #")[0] if " #" in line else line)
    return "\n".join(out)

# 2.13.21 narrows this. [IntPtr]::Size is the right question for the
# client THIS window loads to speak through NVDA, and the wrong one for
# the client the companion loads, which is the game's business. So the
# rule is not "never ask" - it is that the companion's bitness never
# comes from here.
code = ps_code(ps)
own = [l for l in code.split("\n") if "[IntPtr]::Size" in l]
check("the companion's bitness is never taken from this script's",
      all("$hereBits" in l for l in own)
      and "$psBits = [IntPtr]::Size" not in code,
      "lines asking it: %r" % ([l.strip() for l in own],))
check("and this script's own bitness is only used for its own voice",
      len(own) <= 1 and "$hereBits" in code
      and "nvdaController_speakText" in code,
      "the installer speaks through NVDA when the client matches it")
check("it measures the game's own DLL instead",
      "lua5.1-original.dll" in ps and "Get-DllBits $path" in ps,
      "a proxy DLL has to match the process it is loaded into")
check("and it says so out loud",
      "so the speech companion is too" in ps, "")

# The 32-bit client is the right one, so a clean install must not call it
# a problem. This is the message he questioned.
game32 = os.path.join(TMP, "bits")
fake_game(game32)
code, out = run(game32)
check("a 32-bit client on a 32-bit game is reported as working",
      "The game is 32-bit" in out and "NVDA is set up as well" in out
      and "cannot load" not in out,
      out[-400:])

# A JAWS user does not need to be told an NVDA DLL will not load. Being
# told something "cannot load" reads as a fault in the install.
check("the NVDA note is tailored to who is listening",
      "does not affect you while you use JAWS" in ps,
      "he asked whether the 64-bit message was even true, which is a sign "
      "it was alarming rather than informative")
check("and it points at companion.log for checking",
      "companion.log" in ps, "that is where the real answer is recorded")

shutil.rmtree(TMP, ignore_errors=True)

# -- the game's own settings -------------------------------------------
#
# 4 Dec. A fresh install left the game on a box that cannot be pressed
# without a mouse, and his log of that launch ends at "Initialized mod
# [ITB Access Speech] ... successfully!" with no "LOADING MODS" line
# after it. The loader loads mods when the main-menu robot is first seen
# drawn (mod_loader.lua 185, modui/root.lua 248), and popup_opengl.lua
# says that detection does not work while OpenGL 1.0 is disabled - the
# state a fresh settings.lua is in. So no mod is running to read or
# press that box, and the installer settles the setting instead, while
# the game is closed.

SETTINGS = os.path.join(TMP, "savedata")


def settings_with(line):
    shutil.rmtree(SETTINGS, ignore_errors=True)
    os.makedirs(SETTINGS)
    path = os.path.join(SETTINGS, "settings.lua")
    with open(path, "w") as f:
        f.write('Settings = {\n\t["language"] = 0,\n'
                + ("\t" + line + "\n" if line else "")
                + '\t["sound"] = 1,\n}\n')
    return path


def settings_text(path):
    with open(path) as f:
        return f.read()


game = os.path.join(TMP, "settings_game")
fake_game(game)

path = settings_with('["force_opengl_1"] = 0,')
code, out = run(game, env={"ITB_SETTINGS_DIR": SETTINGS})
after = settings_text(path)
check("a fresh settings.lua has OpenGL 1.0 turned on for the player",
      '["force_opengl_1"] = 1' in after
      and '["force_opengl_1"] = 0' not in after,
      "without this the loader never loads a single mod, so nothing of "
      "the mod is running to read the box that says so")
check("and the rest of the file is left exactly as it was",
      '["language"] = 0' in after and '["sound"] = 1' in after,
      after.replace("\n", " "))
check("the original is kept beside it",
      os.path.exists(path + ".bak")
      and '["force_opengl_1"] = 0' in settings_text(path + ".bak"),
      "it is the player's own file, not ours")
check("and it says what it did and why",
      "OpenGL one" in out and "Restart Required" in out,
      "he cannot see the window, so it is spoken")

path = settings_with('["force_opengl_1"] = 1,')
code, out = run(game, env={"ITB_SETTINGS_DIR": SETTINGS})
check("a file that is already right is not touched",
      "already right" in out
      and not os.path.exists(path + ".bak"),
      out[-200:])

path = settings_with(None)
code, out = run(game, env={"ITB_SETTINGS_DIR": SETTINGS})
check("a file without the line is left alone, with a word of warning",
      '["force_opengl_1"]' not in settings_text(path)
      and "OK QUIT" in out,
      "guessing at the shape of someone's settings file is worse than "
      "telling him which button to press")

shutil.rmtree(SETTINGS, ignore_errors=True)
code, out = run(game, env={"ITB_SETTINGS_DIR": SETTINGS})
check("and with no settings file at all it says how to press the box",
      "NVDA and numpad slash" in out and "JAWS cursor" in out,
      "the box is mouse-only, so the way out is the screen reader's own "
      "mouse")

# -- what it promises about the first start -----------------------------
#
#     "everything worked without the need to restart the game. but ...
#      at the end the message about the need to restart the game is
#      still present"
#
# His 08:31 log is a fresh install whose first launch loaded the mods by
# itself - "Loading ftldat.dll" at 08:32:03 and "LOADING MODS" at
# 08:32:17 - so an installer that says the mods WILL not load and he
# MUST restart is telling him something untrue about his own machine.
check("the first-start advice is a warning, not a promise",
      "may load no mods" in ps and "can take longer" in ps
      and "the mods will not load" not in ps,
      "the repack can finish inside the same launch, and usually does")
check("and it says what to do only if it does go quiet",
      "If you hear nothing on that first start" in ps,
      "the useful half of the old message is the what-if")

print()
if failures:
    print("installer_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("installer_test: ok")
