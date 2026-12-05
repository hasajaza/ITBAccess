Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.26.zip below, unzip it anywhere and press
install.cmd.

The structural build behind 2.13.25's three fixes, and one regression of my
own corrected.

WHERE THE MOD WAS GUESSING, MEASURED RATHER THAN ASSERTED.

The game recomputes its whole interface from the window size every time it
changes, in scripts/images.lua. That file was run at five render sizes -
1280x721, 1536x865, 1600x900, 1920x1081 and 2560x1440 - and all 852 of its
layout entries were classified by how they moved. Five families came out:
centred on the window, pinned sideways with the height following the centre
(the mech screen), hung off the combat UI box, pinned to the bottom edge,
and pinned to the right edge.

The mod's own 173 measured positions were then matched against that layout.
86 stand on centred elements and were always right. 29 stand on the mech
screen's left-pinned panel and 2 on the combat box, which is what 2.13.25
fixed. 54 have no entry in the game's layout tables at all - those are the
ones the game never declares, and no amount of reading its source will
place them.

ONE CHAIN FOR EVERY SCREEN. aim.lua now holds what only the mech screen
had: the game's button registry first, then a Box, then a Location, then
the picture the scanner last saw drawn, and only then the measurement -
converted through the anchor of the thing it was measured on. A stop on a
centred element with no game-side key resolves to exactly the number it
resolved to before, at every render size, so nothing that works has moved.

SHIFT+F11: WHAT THE MOD IS STILL GUESSING. A new diagnostic. On any screen
it reports, for every stop, which source placed it and how far that source
is from the measurement, and names the stops nothing can place. It says the
totals out loud and writes the list to modloader.log. This is how the
remaining 54 get settled - on your machine at your scaling, rather than on
mine.

FIXED: a regression in 2.13.25. The promotion panel's UNDERSTOOD button
shares a table with the combat UNDO MOVE and RESET TURN, and 2.13.25 sent
all three through the combat conversion. The promotion panel is centred, so
that moved a button which was right by 93 pixels at 1536x865. Each entry
now names its own anchor.

Also: UNDO MOVE and RESET TURN are anchored to the combat box rather than
the screen centre, and the world map's five resource readouts and three
mech tabs get the same two anchors the island map got in 2.13.25.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
