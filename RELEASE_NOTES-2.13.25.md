Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.25.zip below, unzip it anywhere and press
install.cmd.

Four faults reported at 125 per cent Windows scaling, one cause, and the
general rule that covers all of them.

Not everything the game draws is centred in its window. Some of it is
pinned to an edge, and at 1280 by 721 - the render the mod's measurements
were taken on - a pinned point and a centred one come out as the same
number:

    960 / 1.5 = 640 = 1280 / 2        540 / 1.5 = 360 = 721 / 2

So the difference could not be seen at 150 per cent scaling at all. At any
other scaling it is tens of pixels, which is enough to stand on the wrong
button.

Three anchors are now named, each from the game's own layout code:

  The top resource bar is pinned to the TOP of the window.
  Boxes["top_bar"] is Rect2D(0,0,750,50). Reputation and cores were read
  from a strip 72 pixels below the bar, which is why they came back blank,
  and grid defence was hovered in the same empty space. Sideways they do
  follow the centre, and that part was already right.

  The mech screen is pinned to the LEFT. mech_loc_x is
  math.min(12 + (ScreenSizeX()-1024), 45), so the panel does not move
  sideways on any window 1057 wide or more. Buttons["upgrade_health"] and
  Buttons["upgrade_move"] are 122 wide and 169 apart, so a 128-pixel error
  put the cursor on Move while the mod asked about Health - "health is
  reading 3 movement in stead of 3 health". Both stats are now pointed at
  the game's own button rect by name.

  The combat furniture hangs off UI_Box, a box of fixed base size for the
  board scale, centred in what is left over and clamped at zero.
  Buttons["done_testing"] is UI_Box + (70,10) 250 x 40; at 1536 by 865
  UI_Box is (93,32) and the mod was clicking 28 pixels below the button's
  bottom edge, nine presses running. J leaves the simulator again, and
  UNDO MOVE is anchored the same way.

Fixed in this build: reputation and cores read on the island map and the
world map; grid defence read; the Health stat reads Health; J leaves the
virtual simulator; UNDO MOVE pressed where the game drew it.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log.
