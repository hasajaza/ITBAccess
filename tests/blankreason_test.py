"""Which kind of black a blank capture is.

22 December, the whole session, every reading:

    OCR: the brightest pixel in that box is 0 of 255 - the screen could
         not be captured, so nothing was read
    PIPS: the brightest pixel on any of those 15 line(s) is 0 of 255

The day before, same laptop, same window geometry, the same boxes read
'5', '0', '1' and '3'. Pure black, not dark, so this is not a box in the
wrong place: the picture never arrived at all.

1.32.0 could say that much and no more, and from the picture alone no
more can be said - two different things produce an all-black capture:

  - the game is presenting straight to the display and the desktop never
    sees its pixels (exclusive full screen);
  - the window is composited but presents past the desktop, which
    Windows 11's "optimizations for windowed games" does.

Windows already knows which. SHQueryUserNotificationState answers 3,
QUNS_RUNNING_D3D_FULL_SCREEN, while a Direct3D program holds the screen,
and something else when none does. 1.34.0 asks it and writes the answer
in words beside the blank line, so the next log names the cause.
"""

import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "..", "work", "ITB_Speech", "speak.ps1"),
          encoding="utf-8") as h:
    speak = h.read()

FAILED = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        FAILED.append(label)
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


print("blankreason_test: the question Windows is asked")

check("the shell call is declared beside the other win32 ones",
      '[DllImport("shell32.dll")] public static extern int '
      'SHQueryUserNotificationState(out int state);' in speak)
check("...and is called with a ref, as an out parameter needs",
      "[ItbInput]::SHQueryUserNotificationState([ref]$state)" in speak)
check("...inside the win32 class the companion already compiles",
      speak.index("SHQueryUserNotificationState(out int state)")
      < speak.index("Add-Type -TypeDefinition $win32"),
      "it has to be part of ItbInput, not a second Add-Type")

REASON = speak[speak.index("function Get-BlankReason()"):]
REASON = REASON[:REASON.index("\n}\n")]

check("a non-zero result is reported rather than read as a state",
      "if ($hr -ne 0)" in REASON,
      "hr 0 is S_OK; anything else means the state was not filled in")
check("state 3 is named as exclusive full screen",
      re.search(r"3 \{ return \"a Direct3D program is holding the screen "
                r"exclusively", REASON) is not None)
check("...and says what to do about it",
      "switching the game to windowed" in REASON,
      "the reading is no use without the remedy")
LINE = {int(n): text for n, text in
        re.findall(r"^\s+(\d) \{ return \"(.*)\" \}", REASON, re.M)}
# QUERY_USER_NOTIFICATION_STATE: 1 not present, 2 busy, 3 D3D full screen,
# 4 presentation mode, 5 accepts notifications, 6 quiet time, 7 app.
check("every state Windows documents has an answer",
      sorted(LINE) == [1, 2, 3, 4, 5, 6, 7], sorted(LINE))
check("state 1 is the locked one", "locked" in LINE[1])
check("state 2, which his full-screen session gave, is full screen",
      "full screen" in LINE[2] and "switching the game to windowed" in LINE[2])
check("state 5 is the normal one, not a locked screen",
      "nothing is running full screen" in LINE[5] and "locked" not in LINE[5]
      and "optimizations for windowed games" in LINE[5],
      "that is the other cause, and it needs a different remedy")
check("the asking is inside a try",
      REASON.index("try {") < REASON.index("SHQueryUserNotificationState"))
check("...and catches, so a missing shell32 cannot stop the reading",
      "} catch {" in REASON and "could not be asked for" in REASON)

print()
print("blankreason_test: where it is said")

for who in ("OCR", "PIPS"):
    check("the %s blank line is followed by the reason" % who,
          'Write-Log "%s: $(Get-BlankReason)"' % who in speak)

check("the brightest-pixel figure is still given first",
      speak.index("the brightest pixel in that box is $maxLum of 255")
      < speak.index('Write-Log "OCR: $(Get-BlankReason)"'),
      "the measurement, then what it means")
check("the blank branch still keeps the raw picture",
      "$grab.Save($blankKeep" in speak)
check("and still answers the mod, so nothing is left waiting",
      'Write-Log "OCR: read \'\'"' in speak
      and 'Write-Log "PIPS: blank"' in speak)

print()
if FAILED:
    print("blankreason_test: %d FAILED" % len(FAILED))
    for f in FAILED:
        print("   - %s" % f)
    raise SystemExit(1)
print("blankreason_test: ok")
