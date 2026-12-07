Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.36.zip below, unzip it anywhere and press
install.cmd.

THE MEMORY PROBE NOW FOLLOWS POINTERS. 2.13.35 asked whether the island's
region table sits inside the game's Game object. His 17:03 log answered no:

    searching for states 2,0,1,0,0,0,1,0 and the name(s) Corporate HQ,
        Research Center, Renovation Complex, Chronology Hall, ...
    the Game object is at 0x1b415008, reading 65535 byte(s)
    141 candidate offset(s) hold 2, across 131 stride(s)
    7563 of the Game object's four-byte words could be an address
    0 state hit(s), 0 name(s) written inside, 0 name(s) pointed at

The read itself worked - no byte failed, and 7563 of the words looked like
real addresses - so it was looking at live data. But that first probe left one
shape unchecked, and it is the shape a region array is most likely to have:
the Game object holds a POINTER, and at the far end sits an array of eight
region structs with the state some way into each one. A pointer like that
leads to numbers, not to a name, so the name search could never find it, and
the state search never left the object.

So each address is followed now. Every distinct four-byte word that could be
an address is offered to memedit's own readability test, and at each one that
passes, 1024 bytes are read and searched exactly as the Game object was - for
the eight states at every stride a region array could have, and for the names
while the bytes are in hand. Capped at 2500 windows, chunked across frames.

It still writes nothing, and it still puts memedit back as it found it, which
the last log confirms: "memedit put back as it was: done".

It now takes up to a minute instead of a second, and says so when it starts.
Wait for it to speak again.

memprobe_test drives the new pass against a planted array behind a planted
pointer, and holds the small-block search and the whole-object search to the
same answers so they cannot drift apart: 27 suites.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
