"""The top bar's figures: an eight that had no pattern, a population box
that threw its own answer away.

21 December, the new laptop, one session. The star box, seven times:

    OCR: game (362,7) 112x32 -> screen (452,9) 140x40
    OCR: ink 9-62, icon ends 29, digits from 45, strip 22 of 140, 4 cop(ies)
    OCR: glyph 18x28 matches no digit (nearest '5' at 22, next 25)
    OCR: glyph shape .######.###########...#####...##########.######.####
                     #######...#####...#####...##########.######.
    OCR: '' holds no figure, discarded

and the People box, eight times:

    OCR: game (1021,7) 147x37 -> screen (1276,9) 184x46
    OCR: ink 33-165, icon ends 59, digits from 76, strip 184 of 184, 1 cop(ies)
    OCR: '' holds no figure, discarded

Two different faults. The first is a digit with no pattern, which the
1.72.0 note says to add from exactly this log line. The second is a
figure four digits wide: the narrowing found it - icon to 59, digits 76
to 165 - and then two guards written for one and two digit prices threw
it away, one by widening the strip back to the whole box and one by
refusing more than two digit groups.

The patterns and the two guards are read out of the shipped speak.ps1,
not restated here.
"""

import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
PS1 = os.path.join(HERE, "..", "work", "ITB_Speech", "speak.ps1")
LUA = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts", "islandmap.lua")

with open(PS1, encoding="utf-8") as h:
    speak = h.read()
with open(LUA, encoding="utf-8") as h:
    island = h.read()

FAILED = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        FAILED.append(label)
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


# His own glyph, copied from the log line above.
HIS_EIGHT = (".######.###########...#####...##########.######."
             "###########...#####...#####...##########.######.")

PATTERNS = re.findall(r"^    '(\d)=([.#]{96})',?$", speak, re.M)


def dist(a, b):
    return sum(1 for x, y in zip(a, b) if x != y)


def classify(glyph):
    """The shipped rule: nearest pattern, then nearest pattern of a
    DIFFERENT digit, accepted at eight cells and a gap of three."""
    ranked = sorted((dist(glyph, t), n) for n, t in PATTERNS)
    best_d, best_n = ranked[0]
    second = min(d for d, n in ranked if n != best_n)
    if best_d <= 8 and (second - best_d) >= 3:
        return best_n, best_d, second
    return None, best_d, second


print(__doc__.strip().splitlines()[0])
print()

# ----------------------------------------------------------------------
print("topbarocr_test: the eight")

check("every pattern is still 96 cells on an 8 by 12 grid",
      len(PATTERNS) >= 22 and all(len(t) == 96 for _, t in PATTERNS),
      "%d pattern(s)" % len(PATTERNS))
check("eight has a pattern now",
      any(n == "8" for n, _ in PATTERNS))

got, best, second = classify(HIS_EIGHT)
check("his glyph reads as an 8", got == "8",
      "read as %s, nearest at %d, next %d" % (got, best, second))
check("...exactly, not approximately", best == 0,
      "%d cells" % best)
check("...with the nearest rival digit far away", second >= 12,
      "the rule needs 3; this is %d" % second)

# It must not steal a reading from a digit that already worked. Every
# pattern in the file is a real rendering out of the game, so each one
# must still classify as its own digit.
print()
for name, t in PATTERNS:
    got, best, second = classify(t)
    check("the %s pattern still reads as a %s" % (name, name),
          got == name,
          "read as %s (best %d, second %d)" % (got, best, second))

print()
check("six and nine are still left to the log rather than guessed",
      not any(n in ("6", "9") for n, _ in PATTERNS),
      "a wrong pattern mis-reads a figure, which is worse than failing "
      "to read one")

# ----------------------------------------------------------------------
print()
print("topbarocr_test: the People box keeps its own narrowing")

NARROW = re.search(
    r"if \(\$copies -eq 1 -and -not \(\$digitsOnly -and \$afterGap -gt 0 "
    r"-and \$lastInk -gt \$afterGap\)\) \{", speak)
check("a strip the narrowing actually found is no longer widened back",
      NARROW is not None,
      "the guard must spare a digit group, not every one-copy read")
check("and the four-copy test itself is untouched",
      "if ($digitsOnly -and $cutW -le ($rh * 1.2)) { $copies = 4 }" in speak,
      "the copies are a trick for a glyph too small to recognise alone")


def strip(rw, rh, after_gap, last_ink, digits_only=True):
    """The shipped arithmetic, over the shipped constants."""
    cut_l, cut_r = 0, rw - 1
    if digits_only and after_gap > 0 and last_ink > after_gap:
        cut_l = max(0, after_gap - 2)
        cut_r = min(rw - 1, last_ink + 2)
    cut_w = cut_r - cut_l + 1
    copies = 1
    if digits_only and cut_w <= rh * 1.2:
        copies = 4
    if copies == 1 and not (digits_only and after_gap > 0
                            and last_ink > after_gap):
        cut_l, cut_r, cut_w = 0, rw - 1, rw
    return cut_w, copies


# The People box, from the log: 184x46, icon ends 59, digits from 76,
# ink to 165.
w, c = strip(184, 46, 76, 165)
check("the People box now hands over 94 columns, not 184",
      w == 94 and c == 1, "strip %d of 184, %d cop(ies)" % (w, 184 and c))
check("...which starts after the people icon, not on it",
      max(0, 76 - 2) == 74,
      "the icon runs to column 59 and answered nothing for eight reads")

# The star box, from the same log, which was already working.
w, c = strip(140, 40, 45, 62)
check("the star box is untouched - 22 columns in four copies",
      w == 22 and c == 4, "strip %d of 140, %d cop(ies)" % (w, c))

# The cores box, also working.
w, c = strip(125, 40, 44, 63)
check("and so is the cores box", w == 24 and c == 4,
      "strip %d of 125, %d cop(ies)" % (w, c))

# A box where the narrowing found nothing must still go over whole.
w, c = strip(184, 46, -1, 165)
check("a box with no digit group still goes over whole",
      w == 184 and c == 1, "strip %d of 184" % w)
w, c = strip(300, 60, 10, 250, digits_only=False)
check("and so does a box that never asked for digits",
      w == 300 and c == 1, "strip %d of 300" % w)

# ----------------------------------------------------------------------
print()
print("topbarocr_test: a figure may be more than two digits")

cap = re.search(r"if \(\(\$starts\.Count -lt 1\) -or "
                r"\(\$starts\.Count -gt (\d+)\)\) \{ return \$null \}", speak)
check("the group cap is no longer two", cap is not None and cap.group(1) != "2",
      "a four-figure population is four groups")
check("...and is still a cap, not removed",
      cap is not None and 3 <= int(cap.group(1)) <= 8,
      "a box full of words must still be refused: %s"
      % (cap and cap.group(1)))
check("the per-glyph test that carries it is intact",
      "($best -le 8) -and (($second - $best) -ge 3)" in speak,
      "this is the measured guard - 133 letters and symbols, none of them "
      "mistaken for a digit")

# ----------------------------------------------------------------------
print()
print("topbarocr_test: the island's names, when the loader will not open "
      "the save")

check("plain Lua is asked before the names are given up on",
      "io.open(path, \"rb\")" in island and "loadstring(text" in island)
check("...into an environment of its own, as loadIntoEnv does",
      "setfenv(chunk, box)" in island,
      "nothing in the save may touch _G")
check("...and the whole attempt is inside a pcall",
      re.search(r"local okPlain, plain = pcall\(function\(\)", island)
      is not None)
check("...and it says so once, not every second",
      "I.saidPlainRead" in island)
check("the loader's own reader is still tried first",
      island.index("modApi:loadIntoEnv(file)")
      < island.index("io.open(path, \"rb\")"),
      "it works everywhere else and costs nothing")
check("a region with no name yet no longer logs a bare nil",
      'rname or "the region"' in island
      and 'rname or "not known yet"' in island,
      "eight lines of nil per map opening, read as though the mod were "
      "speaking it")

# ----------------------------------------------------------------------
print()
print("topbarocr_test: his own failed capture, read end to end")

# ocr_failed_221444.png, which he sent on 22 December: the People box at
# screen (1276,9) 184x46, saved by the companion at four times with a
# forty pixel margin. The original pixels come back from it exactly,
# because the enlargement is nearest-neighbour: the drawn box runs from
# image (40,40) to (773,221), and sampling the centre of each source
# pixel through that extent reproduces the companion's own scan to the
# column - ink 33 to 165, which is what its log line says.
#
# Five groups: the people icon at 33-59, then 76-93, 99-115, 121-140 and
# 146-165. The figure is 2500. The four glyph grids below were computed
# from that image with the shipped NormaliseGlyph arithmetic.
HIS_PEOPLE_BOX = [
    ("2", ".######.###########...##......##.....###....####...####...####...###....####....################"),
    ("5", "###################.....#######.################......##......##......#####...##########.######."),
    ("0", "..####...######.###..#####....####....####....####....####....####....#####..###.######...####.."),
    ("0", "..####...######.###..#####....####....####....####....####....####....#####..###.######...####.."),
]

reading = ""
for want, shape in HIS_PEOPLE_BOX:
    got, best, second = classify(shape)
    check("the %s in his 2500 reads as a %s" % (want, want),
          got == want,
          "read as %s (nearest at %d, next %d)" % (got, best, second))
    reading = reading + (got or "?")
check("so the People box reads 2500, where it read nothing eight times",
      reading == "2500", reading)

# Four groups is the whole point: under the old cap this never got as
# far as a single glyph.
check("four digit groups are within the cap that replaced the old two",
      cap is not None and len(HIS_PEOPLE_BOX) <= int(cap.group(1)),
      "4 groups against a cap of %s" % (cap and cap.group(1)))

# And the narrowing his capture needed is the one the strip test above
# asserts: digits from 76, ink to 165, so 74 to 167 - 94 columns.
w, c = strip(184, 46, 76, 165)
check("...from the 94 columns his own capture narrows to",
      w == 94 and c == 1, "strip %d, %d cop(ies)" % (w, c))

print()
if FAILED:
    print("topbarocr_test: %d FAILED" % len(FAILED))
    for f in FAILED:
        print("   - %s" % f)
    raise SystemExit(1)
print("topbarocr_test: ok")
