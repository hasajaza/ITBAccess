Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.38.zip below, unzip it anywhere and press
install.cmd.

THE CONTROL PASSED, SO THE PROBE CAN BE BELIEVED. His 17:31 and 17:33 runs:

    CONTROL - memedit says grid defence sits 49524 byte(s) into the Game
        object, and the game says it is 0
    CONTROL - the four bytes at 49524 read 0, the same as the game says:
        the probe is reading the right memory
    CONTROL PASSED - 0 sits in 24621 place(s) in the object and 49524 is
        one of them

Both runs. The method reads the right memory and the search finds a known
value where it is known to be.

AND A REGION NAME IS REACHABLE, REPEATABLY. The same two runs, three minutes
apart, each reported the same three sightings:

    the name "Renovation Complex" is 160 byte(s) into the block at
        0x200ef608, from the pointer held at offset 32908
    ... 132 byte(s) into the block at 0x200ef624, offset 32912
    ... 124 byte(s) into the block at 0x200ef62c, offset 32916

0x200ef608+160, 0x200ef624+132 and 0x200ef62c+124 are all 0x200ef6a8. One
place in memory, reached through three pointers sitting in three consecutive
words of the Game object, in the same place both times - which is exactly
what the earlier phantom state hit was not.

SO THE PROBE NOW DIGS AROUND IT. When a name turns up behind a pointer, it
reads 48k around that address and asks two questions: are the other seven
names in the same stretch, and is there one distance from every name that
holds that region's own state.

That second test is what makes this trustworthy. The blind search compared
sixty million combinations against eight small numbers, which is how the
phantom hit happened. This one tests about four thousand offsets, and a match
means the same distance from every one of the eight names holds exactly that
region's state - 2,0,1,1,1,0,2,0 in his run, in region order. That does not
happen by accident.

Still read-only, still restores memedit, and the control still runs first.

memprobe_test plants eight region structs with their names and states and
drives the shipped dig against them - including names together with no state
field, and seven names out of eight: 27 suites.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
