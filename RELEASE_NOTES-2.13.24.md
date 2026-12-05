Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.24.zip below, unzip it anywhere and press
install.cmd.

The third and last of the display-scaling fixes. If your Windows scaling is
not 150 per cent, take this build.

2.13.22 put every click on one rule - the game places its interface at fixed
pixel distances from the centre of its window - and 2.13.23 fixed the sizes
and steps that the old arithmetic had been carrying. This build handles the
one part of the game that follows neither: the three mech tabs down the left
of the island map. The game pins their x and lets only their y follow the
centre:

    local mech_loc = 55 + (ScreenSizeY()-55)/2 - (370)/2 - 25
    local mech_loc_x = math.min(12 + (ScreenSizeX() - 1024),45)
    Buttons["upgrade_tab1"] = Button(Rect2D(Point(mech_loc_x+1,
        mech_loc+1), Point(130,130)),"",12)

So each tab is 130 by 130 at x 46 on every window 1057 pixels wide or more.
The mod now asks the game for that rect and, if it will not answer, works it
out the same way, so pressing Enter on Mech 1, 2 or 3 opens the mech screen
at any window size.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log.
