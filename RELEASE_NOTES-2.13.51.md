# ITB Access 2.13.51

Companion 1.34.0.

## The OneDrive save problem is solved

The 22 December log has all eight regions with their names, no failed
read, and not one traceback:

    Corporate HQ at the top centre, upper reads region1, name Corporate HQ
    The Pasture at the left, middle, lower reads region2, name The Pasture
    Archival Flats at the top centre, lower reads region3, name Archival Flats
    ... all eight

No "plain Lua opened it instead" line either, which means the loader's
own reader opened it this time and the two extra routes added in 2.13.49
and 2.13.50 were not needed. They stay, because the failure was real and
nothing says it cannot come back - and if it does, the log will now name
the path that worked, or list the paths it tried.

## The whole session's screen reading was black

Every single capture, from the first to the last:

    PIPS: the brightest pixel on any of those 15 line(s) is 0 of 255 -
          the screen could not be captured, so no pip was read
    OCR:  the brightest pixel in that box is 0 of 255 - the screen could
          not be captured, so nothing was read

Not dark. Zero. The day before, on the same laptop with the same window
geometry, the same boxes read '5', '0', '1' and '3'. So this is not a
box in the wrong place or a figure the matcher does not know: the
picture never arrived.

The reporting added in 2.13.47 did its job - the mod said so, fell back
to the saved squad for reputation and cores, and the player was told
why. But "the screen could not be captured" has two causes and the
picture cannot tell them apart:

- the game is presenting straight to the display and the desktop never
  sees its pixels - exclusive full screen;
- the window is composited but presents past the desktop, which Windows
  11's "optimizations for windowed games" does.

Windows knows which. SHQueryUserNotificationState answers 3,
QUNS_RUNNING_D3D_FULL_SCREEN, while a Direct3D program holds the screen
exclusively, and something else when none does. The companion now asks
it on every blank capture and writes the answer in words beside the
measurement:

    OCR: a Direct3D program is holding the screen exclusively (state 3)
         - the game is in full screen, and a desktop capture of it is
         black by design; switching the game to windowed gives the
         pixels back

or

    OCR: Windows reports nothing special on screen (state 0) - the game
         is NOT in exclusive full screen, so the black is the window
         presenting past the desktop, which Windows 11's optimizations
         for windowed games does

The locked screen, the low-power display and a non-Direct3D full screen
program each have their own answer. The whole thing is in a try, so a
shell32 that will not answer cannot stop the reading that was already
failing.

## Tests

tests/blankreason_test.py, 15 checks: the declaration inside the win32
class the companion already compiles, the ref for the out parameter, a
non-zero result reported rather than read as a state, state 3 named with
its remedy, anything else named as the other cause with its own, and
both blank branches still keeping the raw picture and still answering
the mod.

32 suites pass. 49 modules compile under Lua 5.1.
