Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.32.zip below, unzip it anywhere and press
install.cmd.

A SMALL BUILD, FROM ONE SESSION'S LOG. Two things it said that were not
true, both found in the 17:56 to 19:02 log rather than reported.

NO FREE REACTOR POWER IS NOW SAID AS SUCH. Pressing the Move or Health
upgrade node with nothing in the reactor used to get the 2.11.56 warning -
"could not be read, so it may have worked; pressing again would take it back
out" - and that sent the player off to check a stat that had not moved.
Three lines of the log, inside one second:

    18:45:27  reactor row shows 0 free, 2 in use
    18:45:27  Move upgrade left every pip exactly as it was
    18:45:28  after Move upgrade the stat could not be read

With no free power the press cannot have put an upgrade in, so there is
nothing for a second press to take back out. The mod now says "No free
reactor power, so nothing was spent. Install a core first."

It says that only when all three hold: the node was Health or Move, the pip
row the companion photographed moments ago reads no free power, and not one
pip moved. Install and Undo reach the same place and a reading of 0 means
something else for them, so they keep the old warning, as does every case
where the pip row could not be read at all. The reading comes from the
screen, not from pawn.reactor - 2.10.60 stopped speaking that record
because it is frozen while this screen is open and was confidently wrong
once already.

FIFTY LOG LINES BECOME ONE. RegionData's "player" field is a C++ object
rather than a Lua table, so walking it with pairs() raises "No such operator
defined" - once per region, every time the island map opens. The same line
appeared more than fifty times in one session and buried the lines that
explained it. The first copy is still written in full, and after that it is
counted, with one line every fiftieth so a runaway is still visible.

Two new test suites run the shipped code for both: 28 in all.

STILL UNSETTLED: THE STORE. Shift+F11 on the shop reports all 24 of its
stops as measured rather than placed by the game, which means they cannot be
checked against any size but the one they were measured at. The panel is
centred horizontally, but at 1280 by 721 a point pinned to the left edge and
a centred one work out to the same number, so one render size cannot tell
them apart. One Shift+F11 on the shop at a different Windows display scaling
would settle it.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
