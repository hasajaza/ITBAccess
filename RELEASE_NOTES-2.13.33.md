Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.33.zip below, unzip it anywhere and press
install.cmd.

A BRAND NEW ISLAND NO LONGER REPORTS NO PLAYABLE REGION. One log, eight
regions walked in the order the arrows take them, minutes after arriving on
Archive:

    10:58:38  region=4 banner=Mission_Normal
    10:58:46  region 5 - no banner line at all
    10:58:50  region=7 banner=Mission_None
    10:58:54  regions 1, 0, 2, 3, 6 - nothing
    10:59:15  CEO briefings=2, playable regions=0

Region 4 was captured because its banner text was new to the screen reader.
Region 5 draws the same "Vek Threat Detected!", and the panel does not come
down while the cursor crosses between two neighbours, so neither test the mod
made could see it: the text had not changed and its first appearance was
region 4's. Region 7 was new again, and the five "No Vek Detected" regions
walked after it were invisible for the same reason. The island reported no
playable region anywhere while the game was drawing a threat banner on two of
them.

"Is this text new" was the wrong question. When it comes back empty the mod
now asks whether a banner is on screen at all, because the game draws a
region panel only for the region under the cursor - the sweep with nothing
hovered lists no Mission id on screen, and the one taken while hovering a
secured region lists exactly Mission_None. The cursor has been on this region
since the hover and the mod has already waited for its panel.

Two guards. It runs only where the old test found nothing, so no region that
works today changes. And it needs exactly one banner on screen: with two
there is no telling which is this region's, and a wrong verdict would offer a
region with nothing to fight, which is worse than no verdict.

WHY THE NAMES ARE STILL MISSING ON A NEW ISLAND, AND WHOSE FAULT IT IS.
The same log settles this. Arriving on the island, RegionData holds island0
to island3 and nothing else - region0 to region7 are not stale, they do not
exist - and the save file on disk is a save with no island in it. The names
are generated in C++ and reach Lua only when the game next writes a save;
they are not in the game's own scripts anywhere. After the first mission the
same table carries all eight, names and states, and the save file agrees. So
until that first save there is no name to read, and the mod keeps saying each
region's position and what its panel says instead - which is what the fix
above is for.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
