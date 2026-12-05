Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.23.zip below, unzip it anywhere and press
install.cmd.

This finishes the display-scaling fix that 2.13.22 started, and anyone whose
Windows scaling is not 150 per cent should take this build rather than that
one.

2.13.22 moved every click onto one rule: the game lays its interface out at
fixed pixel distances from the centre of its window, so a measured position
keeps its distance from the centre instead of its fraction of the screen.
That was right, and it broke two things that had been riding on the old
arithmetic:

- A size or a step is not a place. The island map added a step of zero to
  every target it aimed at, and a step of zero through a centred conversion
  is the top left corner of the screen - 128 right and 72 down at 1536 by
  865. The mech portraits and the region panels stopped answering. Sizes and
  steps now go through their own conversion, which scales and never moves.
- The island map read out regions while the mission results screen was in
  front of it, so after a mission the arrows walked the map and the only
  thing that could be pressed was Continue, which nothing announced. The
  results screen now owns the keys, exactly as the CEO screen, dialogs, the
  menu and the mech screen already did.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log.
