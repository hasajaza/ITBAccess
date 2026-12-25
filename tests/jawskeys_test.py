"""jaws_keys.ps1, run for real against a made-up JAWS settings tree."""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "installer", "jaws_keys.ps1")
PWSH = next((p for p in ("/opt/pwsh/pwsh", shutil.which("pwsh") or "")
             if p and os.access(p, os.X_OK)), None)
print("jawskeys_test: the optional JAWS key map")
if PWSH is None:
    print("  SKIP - no PowerShell here; see installer_test for how to get it")
    print("jawskeys_test: skipped")
    sys.exit(0)

TMP = "/tmp/jawskeys_test"
FAILED = []


def check(label, ok, detail=""):
    print("  %s %s%s" % ("ok  " if ok else "FAIL", label,
                         "" if ok else " - " + str(detail)))
    if not ok:
        FAILED.append(label)


def run(appdata, *args):
    env = dict(os.environ, APPDATA=appdata, ITB_NO_WAIT="1",
               DOTNET_SYSTEM_GLOBALIZATION_INVARIANT="1")
    p = subprocess.run([PWSH, "-NoProfile", "-File", SCRIPT, *args], env=env,
                       capture_output=True, text=True, timeout=100)
    return p.returncode, p.stdout + p.stderr


def tree(name, *langs):
    base = os.path.join(TMP, name)
    for v, lang in langs:
        os.makedirs(os.path.join(base, "Freedom Scientific", "JAWS", v,
                                 "Settings", lang))
    return base


def jkm(base, v, lang):
    return os.path.join(base, "Freedom Scientific", "JAWS", v, "Settings",
                        lang, "Breach.jkm")


def files(base):
    return sorted(f for _, _, fs in os.walk(base) for f in fs)


shutil.rmtree(TMP, ignore_errors=True)
base = tree("two", ("2025", "enu"), ("2026", "enu"), ("2026", "VoiceProfiles"))
other = os.path.join(os.path.dirname(jkm(base, "2026", "enu")), "Default.jkm")
open(other, "w").write("his own")
code, out = run(base)
check("it finishes", code == 0, out)
check("each version and language gets the file", os.path.exists(
    jkm(base, "2025", "enu")) and os.path.exists(jkm(base, "2026", "enu")), out)
check("a folder that is not a language does not",
      not os.path.exists(jkm(base, "2026", "VoiceProfiles")))
raw = open(jkm(base, "2026", "enu"), "rb").read()
lines = raw.decode("ascii").split("\r\n")
check("the two keys, with nothing after the equals sign",
      lines[0] == "[Common Keys]" and lines[2:] ==
      ["Control+UPARROW=", "Control+DOWNARROW=", ""], lines)
check("his own JAWS files are untouched", open(other).read() == "his own")
code, out = run(base)
check("running it twice is harmless", code == 0
      and open(jkm(base, "2026", "enu"), "rb").read() == raw, out)
code, out = run(base, "remove")
check("remove takes out both, and only those",
      code == 0 and files(base) == ["Default.jkm"], (out, files(base)))

base = tree("mine", ("2026", "enu"))
open(jkm(base, "2026", "enu"), "w").write("[Common Keys]\nControl+A=Mine\n")
for args in ((), ("remove",)):
    code, out = run(base, *args)
    check("a Breach.jkm of his own is left alone %s" % (args,),
          code == 1 and "left alone" in out
          and "Mine" in open(jkm(base, "2026", "enu")).read(), out)

code, out = run(tree("none") + "x")
check("no JAWS: it says so and changes nothing",
      code == 1 and "Page Up and Page Down" in out, out)
code, out = run(base, "rubbish")
check("an unknown word changes nothing", code == 1 and "Nothing was changed"
      in out, out)

print()
if FAILED:
    print("jawskeys_test: %d FAILED" % len(FAILED))
    sys.exit(1)
print("jawskeys_test: ok")
