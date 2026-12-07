# ITB Access 2.13.46

Both of the things you reported, and you were right about both.

## Reputation and cores going silent

Your log, fourteen attempts, every one of them blank:

    reputation anchored to icon_stars.png at (239,13) 21x22
    reputation on screen reads '' (anchored box)
    reputation on screen reads '' (measured box)
    Reputation could not be read from the top bar

The companion found nothing in those boxes. That is a separate fault and
I still need companion.log to see why - it holds the OCR trace and will
say whether the strip was blank, in the wrong place, or full of ink it
could not split into digits.

But the silence was mine, and that part is fixed. 2.13.26 put the
anchored reader in front of these two stops. When it comes back with
nothing, the stop said nothing at all - while SquadData had the answer
the whole time. The dump in the same log says money=2 and cores=1.

Both stops now fall back to the saved figure, said as what it is:

    2 reputation, from the saved squad - the top bar could not be read
    1 reactor core, from the saved squad - the top bar could not be read

The bar is still tried first, because it is the live figure and the save
lags by a mission. Silence was simply the worst of the three answers.
Same rule as the mech screen got in 2.13.45.

## The mech screen's core count

You were right here too, and the log proves it rather than hints at it.
The health upgrade went in, and the game said so itself:

    after Health upgrade - Health is 5, base 3 plus the 2 upgrade,
      already installed

and nine lines later:

    Health upgrade left every pip exactly as it was
      (0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1)

A core was spent and not one measured pip moved. The reason: none of the
nine pip lines crosses the health row or the move row. Lines 2 to 5 are
the two WEAPONS' upgrade rows, 6 and 7 are the weapons' own power, 8 and
9 are the buttons you press. The mech's own two stat upgrades were never
measured at all, so a core spent there is invisible, and the count of
power in use is short by whatever went into them.

Where those rows are is a measurement, not something to guess - the nine
that exist were placed by sweeping the screen, not by eye. So this build
asks for six more rows in the same request: three across the health
upgrade and three across the move upgrade, above, on and below. They
come back in the ordinary log, named:

    the rows being measured for the mech's own two upgrades,
    power/spent/hollow: above the health upgrade 10:0/0/1 | across the
    health upgrade 11:0/1/0 | ...

They are appended after the nine, so every existing line keeps its
number, and they deliberately do NOT count towards the power in use yet.
Until one of them is shown to be the real row, a pip read there could be
anything - the mech's health bar is the same green as a filled pip, which
is a trap already recorded in the code.

None of the six crosses that health bar band.

## What to do

1. Install 2.13.46.
2. Open the mech screen, install a core into the health or the move
   upgrade so one of them is lit.
3. Send me modloader.log, and companion.log with it this time. The six
   rows in the first will place the upgrade pips for good; the OCR trace
   in the second will explain the blank top bar.

28 test suites, 49 modules compile.
