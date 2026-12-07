# ITB Access 2.13.47

Companion 1.32.0.

## A screen the companion cannot capture now says so

Both faults reported after 2.13.46 were one cause, and it was not in the
mod:

    1- reputation and cores are not read now.
    2- in the mech screen the core installed and free are not read
       correctly while they were read before.

His 20:28 session asked for thirty-two readings of the top bar and got
thirty-two empty ones, every single one of them:

    OCR: game (373,8) 100x32 -> screen (560,12) 150x48
    OCR: ink -1--1, icon ends -1, digits from -1, strip 150 of 150
    OCR: '' holds no figure, discarded

`ink -1--1` means no pixel anywhere in that box was brighter than 140 of
255. The same answer came back for the reputation box at screen (351,10)
and the People box at (1340,10) - the whole top strip, three separate
boxes.

The power pips in the same session came back byte for byte identical
sixteen times running, including across an upgrade press:

    PIPS: 0,0,1@h1040|0,0,1@h920|0,0,1@h1176| ... (x16, unchanged)

One run of near-black on every line. An empty pip reads (13,15,23) and so
does a black picture, so the scanner called every line hollow and the mech
screen reported "0 free, 0 in use" on a reactor that had just paid for a
Health upgrade.

The 17:56 session - same companion version, same window geometry, same
machine - read '4', '0' and '1000' off the top bar and moved its pips
about between presses. So the capture itself came back black for that one
session, and every reading taken off the screen died with it.

What changed:

- The companion measures the brightest pixel in whatever it captured. If
  nothing in the box is above 60 of 255 it stops there, logs the figure it
  found, and keeps the RAW picture as `capture_blank_HHMMSS.png`. The
  picture it used to keep was the black-on-white copy, which for a blank
  capture is a plain white rectangle.
- The pip scanner does the same across all of its lines at once and
  answers `PIPS: blank` instead of a row of hollow pips.
- The mod treats a blank answer as no reading rather than as a reading of
  nothing, and the stops that would otherwise go quiet say why: "The
  companion could not capture the screen at all, so nothing can be read
  off it - the game may have gone to full screen."
- The saved-squad fallback added in 2.13.46 still answers with the figure
  it has; the reason is appended to it.

## What was NOT changed

The Health and Move upgrade reading is correct and was left alone. The
same log proves it, across the press at 20:31:22:

    20:31:20  Mech Health | Base Health: 3
    20:31:20  Health reads base 3, upgrade nil, so the stop says 3
    20:31:23  Triggering voice id Upgrade_PowerGeneric
                 -> "Mech upgrades complete."
    20:31:24  Mech Health | Base Health: 3 | Health Upgrade: +2
    20:31:25  after Health upgrade - Health is 5, base 3 plus the 2
              upgrade, already installed

The game's own tooltip gained its upgrade line across the press and the
game's own voice announced the upgrade. `healthPower { 1=0 }` in the same
seconds is the saved record, which does not move while this screen is
open - the reason the record-based check was replaced in 1.64.0.

## Tests

`tests/blankcapture_test.py`, 29 checks: the flag and its thirty seconds,
a blank pip answer handed back as nothing, a real reading and an
all-hollow reading both still read as pips, the reason reaching all three
sentences, and the companion's two measurements including the PowerShell
name collision that killed 1.85.0.

29 suites pass. 49 modules compile under Lua 5.1.
