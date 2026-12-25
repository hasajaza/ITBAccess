"""A screen the companion cannot capture, told apart from an empty one.

His 20:28 session reported two faults:

    1- reputation and cores are not read now.
    2- in the mech screen the core installed and free are not read
       correctly while they were read before.

One cause, and not a fault in the mod. Thirty-two readings of the top bar
were asked for and thirty-two came back "ink -1--1" - not one pixel above
140 of 255 anywhere in the box, across three different boxes covering the
whole top strip. The pip reading in the same session came back byte for
byte identical sixteen times running, every line "0,0,1": one run of
near-black, which a scanner whose empty-pip colour is (13,15,23) cannot
tell from a row of pips holding nothing. The 17:56 session - same
companion version, same window geometry, same machine - read '4', '0' and
'1000' and moved its pips about between presses.

So the capture itself came back black and every screen reading died with
it, while the mod reported "Nothing readable there" and "0 free, 0 in
use". Those are readings. A reading that did not happen is not a figure
of nothing, and this suite is what holds that line.

The code under test is lifted out of the shipped files, not copied.
"""

import re

from lupa import lua51

FAILED = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        FAILED.append(label)
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


ROOT = "/home/claude/itbaccess/work/ITB_Speech/"
SCRIPTS = ROOT + "scripts/"

with open(SCRIPTS + "init.lua", encoding="utf-8") as h:
    init = h.read()
with open(SCRIPTS + "mechscreen.lua", encoding="utf-8") as h:
    mechscreen = h.read()
with open(SCRIPTS + "islandmap.lua", encoding="utf-8") as h:
    island = h.read()
with open(ROOT + "speak.ps1", encoding="utf-8") as h:
    speak = h.read()


def block(src, first, last):
    a = src.index(first)
    b = src.index(last, a) + len(last)
    return src[a:b]


# ----------------------------------------------------------------------
print("blankcapture_test: the flag, and how long it lasts")

FLAG = block(init, "function ITBSpeech.captureIsBlank()",
             "\treturn \"\"\nend")


def flagged(at=None, clock=100.0):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("ITBSpeech = {}")
    L.globals().NOW = clock
    L.execute("os = { clock = function() return NOW end }")
    if at is not None:
        L.globals().ITBSpeech.screenBlankAt = at
    L.execute(FLAG)
    return (L.globals().ITBSpeech.captureIsBlank(),
            L.globals().ITBSpeech.blankTail())


blank, tail = flagged(at=None)
check("nothing reported, so nothing is claimed", blank is False, repr(blank))
check("...and no reason is tacked onto the sentence", tail == "", repr(tail))

blank, tail = flagged(at=99.0, clock=100.0)
check("a blank capture a second ago counts", blank is True, repr(blank))
check("...and the sentence says the screen could not be captured",
      "could not capture the screen" in tail, repr(tail))
check("...and points at the likeliest cause, which he can check",
      "full screen" in tail, repr(tail))

blank, tail = flagged(at=10.0, clock=100.0)
check("a blank capture ninety seconds ago is stale and silent",
      blank is False and tail == "", repr(blank))

blank, tail = flagged(at=71.0, clock=100.0)
check("...and one twenty-nine seconds ago still counts", blank is True,
      repr(blank))


# ----------------------------------------------------------------------
print("blankcapture_test: a blank pip answer is not a row of empty pips")

PIPS = block(init, "local function lastPipsLine()",
             "\tmodApi:scheduleHook(500, function() pcall(look) end)\nend")


def pips(answer):
    """readPips against a companion log holding one PIPS line."""
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        logged, written, got = {}, {}, {}
        ANSWER = nil
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        function ScreenSizeX() return 1280 end
        function ScreenSizeY() return 721 end
        function writeLine(a, b) written[#written + 1] = a .. "|" .. b end
        -- 2.15.0: requests go out through here; gamepicture_test covers the
        -- second route, this one has none to offer.
        function sendCapture(a, b) writeLine(a, b) end
        os = { clock = function() return 500.0 end }
        ITBSpeech = {
            shotPoint = function(x, y) return x, y end,
            useOwnPicture = function() return false end,
        }
        -- the companion's log, as the mod reads it back
        io = { open = function(path, mode)
            if ANSWER == nil then return nil end
            local lines = { "PIPS: " .. ANSWER }
            return {
                lines = function()
                    local i = 0
                    return function() i = i + 1 return lines[i] end
                end,
                close = function() end,
            }
        end }
        HOOKS = {}
        modApi = { scheduleHook = function(self, ms, fn)
            HOOKS[#HOOKS + 1] = fn
        end }
    """)
    gg = L.globals()
    L.execute(PIPS)
    out = []
    gg.CB = lambda rows: out.append(rows)
    gg.LINES = L.table_from([L.table_from([1, 2, 3, 4])])
    # The answer is already in the log when the first look runs, which is
    # the "before" line being nil and the "now" line being the answer.
    gg.ANSWER = None
    L.execute("ITBSpeech.readPips(LINES, CB)")
    gg.ANSWER = answer
    L.execute("for _, fn in ipairs(HOOKS) do pcall(fn) end")
    return out, list(gg.logged.values()), gg.ITBSpeech.screenBlankAt


out, logged, at = pips("blank")
check("a blank answer hands back nothing at all",
      len(out) > 0 and out[0] is None, repr(out))
check("...and sets the flag so the next stop can say why",
      isinstance(at, (int, float)), repr(at))
check("...and says so in the log in plain words",
      any("could not capture the screen" in s for s in logged),
      repr(logged))

out, logged, at = pips("2,1,3@p810:s912:h1020")
check("a real reading still comes back as pips",
      len(out) > 0 and out[0] is not None, repr(out))
check("...with the counts the companion sent",
      out[0] is not None and out[0][1].power == 2
      and out[0][1].spent == 1 and out[0][1].hollow == 3,
      repr(out[0] and dict(out[0][1])))
check("...and no blank flag on a session that is reading fine",
      at is None, repr(at))

check("the old all-hollow answer is still read as pips, not as blank",
      pips("0,0,1@h1040")[0][0] is not None,
      "a hollow row is a legitimate reading when the capture is alive")


# ----------------------------------------------------------------------
print("blankcapture_test: the three sentences carry the reason")

check("the reactor's own failure sentence asks for the reason",
      re.search(r'The reactor could not be read\.%s"\s*,\s*why',
                mechscreen) is not None)
check("the mech screen's core fallback asks for it too",
      mechscreen.count("ITBSpeech.blankTail ~= nil then why") >= 2,
      "expected it in sayPower and sayCores")
check("and the island map's reputation and cores fallback",
      "ITBSpeech.blankTail ~= nil then why" in island)
check("every one of them survives an older companion that lacks it",
      mechscreen.count('if ITBSpeech.blankTail ~= nil')
      + island.count('if ITBSpeech.blankTail ~= nil') >= 3,
      "the call is guarded, so a mod folder with an old speak.ps1 still "
      "speaks the sentence without the tail")


# ----------------------------------------------------------------------
print("blankcapture_test: the companion measures the brightest pixel")

ocr = speak[speak.index("$step = 'mask'"):]
ocr = ocr[:ocr.index("$step = 'find the digits'")]
check("the OCR mask records the brightest pixel it saw",
      "if ($lum -gt $maxLum) { $maxLum = $lum }" in ocr)
check("...and gives up when nothing in the box is above 60 of 255",
      "if ($maxLum -lt 60) {" in ocr)
check("...keeping the RAW picture, not the black-on-white copy",
      "$grab.Save($blankKeep" in ocr,
      "a binarised blank capture is a plain white rectangle")
check("...and still writes a read line, so the mod is not left waiting",
      'Write-Log "OCR: read \'\'"' in ocr)
check("...and frees both bitmaps on the way out",
      "$mask.Dispose()" in ocr and "$grab.Dispose()" in ocr)

dopips = speak[speak.index("function DoPips([string]$payload) {"):]
dopips = dopips[:dopips.index("\n}\n", dopips.index("PIPS: blank"))]
check("the pip scanner measures every pixel it classifies",
      "if ($plum -gt $maxLum) { $maxLum = $plum }" in dopips)
check("...and answers 'blank' rather than a row of hollow pips",
      'Write-Log "PIPS: blank"' in dopips)
check("...naming the brightest pixel it found, so the log can be checked",
      "the brightest pixel on any of those" in dopips)
check("...with no number in that line for the mod's parser to mistake "
      "for a pip count",
      re.search(r'Write-Log "PIPS: blank"', dopips) is not None
      and not re.search(r"PIPS: blank.*\d", dopips))

check("the colour is held in a name of its own, never pinned to [int]",
      "$pcol = $grab.GetPixel" in dopips
      and "[int]$pcol" not in dopips
      and "[int]$plum" in dopips,
      "1.85.0 was killed by exactly this - an [int] name reused for a "
      "colour class threw on 'hollow' and killed the whole reading")


# ----------------------------------------------------------------------
if FAILED:
    print("\nblankcapture_test: %d FAILED" % len(FAILED))
    for f in FAILED:
        print("   - %s" % f)
    raise SystemExit(1)
print("\nblankcapture_test: ok")
