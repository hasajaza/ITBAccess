Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.27.zip below, unzip it anywhere and press
install.cmd.

The top bar's three figures, each from a better source than before.

GRID DEFENCE COMES FROM THE GAME NOW. It was read by pointing the cursor at
the bar and waiting for a tooltip, which says nothing if the cursor is not
exactly on it. There is no getter for it in the game's own Lua - Game offers
GetSquad, GetCorp, GetSector and GetPower and that is all - but the Mod
Loader's memedit extension adds one:

    GameClass.GetResist = function(self)
        return memedit:require().game.getResist()
    end

and grid defence IS the resist percentage. So the figure is spoken from the
game's own memory, with the tooltip kept as the fallback for when memedit
has not calibrated. A reading outside 0 to 100 is refused rather than said,
because an uncalibrated address can hold anything.

REPUTATION AND CORES ARE ANCHORED TO THEIR OWN ICONS. init.lua has had an
icon-anchored reader since 1.84.0: it finds the star or the reactor core the
figure sits beside, from the game's own drawn surface, and reads from there.
The island map never used it - it used a point measured once on one
screenshot. The mech screen did use it, which is exactly why its cores
reading worked at 125 per cent in the same session where the island map's
came back blank:

    OCR: game (501,8) 100x32  ink 9-63, icon ends 28 -> '0'     mech screen
    OCR: game (363,81) 112x32 ink -1--1 ... '' no figure        island map

Both maps now use the anchored route, with the measured box - corrected in
2.13.25 - behind it, so there are two independent sources where there was
one guess. The mod also says the figure in a sentence rather than the
companion reading a bare number aloud.

The world map gets all three of these as well; it had only the power grid.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
