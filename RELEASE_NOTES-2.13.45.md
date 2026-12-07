# ITB Access 2.13.45

Two faults from tonight's logs, both of them the mod saying the wrong
thing rather than the game doing anything odd.

## Grid defence: nought per cent, then fifteen

Your log, one second apart:

    grid defence is 0 per cent, from the game's own GetResist
    Base Defense: 15 | Overpower Bonus: +0 / 25 (Next: +2) | Pilot Bonus: +0
    grid defense 15 = base 15, overpower 0, pilot 0

The mod had a note in it claiming "Grid defence IS the resist
percentage", and read the number through memedit's GetResist. That claim
was wrong. GetResist answered 0 while the game's own panel said fifteen,
with all fifteen of it base defence.

The memory probe had already proved the reading itself is sound - the
four bytes memedit points at match GetResist exactly, run after run - so
the number is being read correctly and simply means something narrower
than the total. Most likely the part you have earned, on top of the
difficulty's base.

The game writes its own figure on the screen, so the screen wins. The
grid defence stop now says the panel's total, and GetResist is never
announced as a percentage again. It is still written into the log beside
the three parts:

    grid defence is 15 per cent, from the game's own panel
      (base 15, overpower 0, pilot 0); GetResist says 0

so the next time you overpower the grid, that one line settles exactly
what GetResist counts. If it turns out to be overpower plus pilot, it
can be added to the base for a figure that is live rather than waiting
for the panel.

Until the panel has been read once in a run, the stop now says no
percentage at all rather than a wrong one. The panel follows a moment
later, as your logs show it always does.

## The core count after Install

Your 18:56 log, right after you pressed Install:

    reactor cores on screen reads '' (anchored box)
    reactor cores on screen reads '' (measured box)
    the core count could not be read from the top bar

Both boxes came back empty, so nothing at all was said about a core you
had just spent. SquadData had the answer the whole time - the island
map's own dump that same minute says cores=1.

So when the bar will not read, the saved count is said instead of
silence, and said as what it is:

    The core count could not be read from the top bar. The saved squad
    had 1 spare when this screen opened.

The bar is still the only thing that can tell whether a press moved
anything - SquadData is frozen while the screen is open, which is the
reason 2.10.9 went to the bar in the first place, and that reasoning is
unchanged. This only fills the silence.

If you can send companion.log next time this happens, it holds the OCR
trace for that box and will say why the strip read blank.

## What to do

Install it. Nothing to test deliberately - both fixes show up in normal
play. The grid defence stop is on the island map; the core sentence
comes after an Install.

28 test suites now, 49 modules compile.
