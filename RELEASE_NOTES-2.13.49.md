# ITB Access 2.13.49

Companion 1.33.0. Three faults out of the 21 December session, each with
its own log line.

## 1. The island had no names at all

Fifteen times between 21:48 and 22:31:

    islandmap.lua:1881: the save file is not used for names - there is no
    file at C:/Users/player/OneDrive/Documents/My Games/Into The Breach/
    profile_Alpha/saveData.lua, and reading it anyway gave:
    itb_io.lua:142: Failed to read file ... as string: callback error

and with it, every region, every time the map opened:

    nil at the top left reads region1, name nil
    nil at the left, middle reads region0, name nil
    ... all eight

So the map said "Region at the top left" for all of them. The names are
in that file and nothing else has them - the five memory probes settled
that, and the game's own panel names only the region under the pointer.

"callback error" is the loader's own Rust reader giving up, not Windows
refusing the file: the same OneDrive path read fine on the old laptop,
and the 2.11.31 note in that function has it opening 31 seconds after
exists() said it was not there. So plain Lua io is now asked as a second
door onto the same file - it is already how this mod reads companion.log
every second. The chunk runs in an environment of its own, as
loadIntoEnv does, so the save's globals land in a table of ours and
nothing of it touches _G. The loader's reader is still tried first.

This also takes the fifteen 24-line tracebacks out of the log, which
were 180 of its 6134 lines.

## 2. Eight had no pattern, so reputation kept falling back

The star box, seven times between 22:13:47 and 22:15:18, identical every
time:

    OCR: glyph 18x28 matches no digit (nearest '5' at 22, next 25)
    OCR: glyph shape .######.###########...#####...##########.######.###
                     ########...#####...#####...##########.######.

As the 8 by 12 grid it is compared on, that is a closed top loop, a
waist, and a closed bottom loop one row deeper - an eight. The saved
squad said 8 reputation at 22:14:27. The 1.72.0 note in speak.ps1 says
exactly what to do with this: "a digit with no pattern is left to
recognition, and if that fails too its shape is written to this log,
which is all anyone needs to add it." It is added, from his own log,
cell for cell. It sits 22 cells from the nearest pattern of any other
digit, so it cannot take a reading from one.

Six and nine still have none, and are still not guessed at: a wrong
pattern mis-reads a figure, which is worse than failing to read one.

## 3. The People box never read, for two reasons at once

Eight times:

    OCR: game (1021,7) 147x37 -> screen (1276,9) 184x46
    OCR: ink 33-165, icon ends 59, digits from 76, strip 184 of 184, 1 cop(ies)
    OCR: '' holds no figure, discarded

The narrowing had already found the figure - icon to column 59, digits
from 76 to 165, a strip 94 wide. Then two guards written for one and two
digit prices threw it away:

- the four-copy test asks whether the strip is no wider than 1.2 times
  its height; a four-figure population is twice the width of a price, so
  it said no, and the next line widened the strip back to all 184
  columns, people icon included. The copies are what that test was
  about, and they still work exactly as before; widening back was never
  part of it and only ever cost a reading.
- the shape reader refused more than two digit groups. The belt there is
  the test on each glyph - within eight cells of a pattern and at least
  three cells further from the nearest different digit - which is the
  one that was measured against 133 letters and symbols without a single
  false digit. It now allows up to six groups, applied to every group,
  with the whole read refused if any group fails.

## Tests

tests/topbarocr_test.py, 37 checks: his glyph reading as an exact 8,
every existing pattern still reading as its own digit, six and nine
still absent, the People box's strip arithmetic over the shipped
constants against the star and cores boxes which must not move, the
group cap, and the plain-Lua fallback being second, sandboxed and
pcalled.

30 suites pass. 49 modules compile under Lua 5.1.
