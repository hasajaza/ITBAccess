Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.35.zip below, unzip it anywhere and press
install.cmd.

2.13.33 and 2.13.34 are withdrawn. They changed the island map and he asked
for 2.13.32 back; 2.13.35 is 2.13.32 with one new diagnostic added beside it
and nothing else touched.

A MEMORY PROBE, ON SHIFT+F4. It asks one question and answers it in the log:
is the island's region table inside the game's own Game object?

Everything the island map gets wrong comes back to one thing. Seconds after an
island is built:

    RegionData holds { island0=<table> island1=<table> island2=<table>
        island3=<table> island=-1 secret=false sector=0 }
    region0 is nil, not a table              (and 1 through 7)
    the save file is not used for names - it is on island -1, the game is on
        0 - that is a save with no island in it

The names, the states, the mission each region holds and what it pays are made
in C++ and reach Lua only when the game writes a save. The mod loader's own
modding wishlist names the gap: "modifying game state data that's not included
in the lua API. This includes various data stored under GameData, SquadData,
RegionData tables in the save file." It is listed as a wish, not as something
solved.

One tool can reach past Lua, and this mod already uses it for grid defence.
memedit's shipped calibration for 1.2.93 says the Game object is 65535 bytes
and that grid defence sits 49524 bytes into it. Its own source files -
lua_board, lua_game, lua_pawn, lua_tile, lua_weapon, lua_space_damage -
include no lua_region and no lua_island, and its scanners cover pawns, the
board, tiles, weapons and exactly one thing in the Game object, which is
resist. Nobody has looked in there for the regions.

So the probe looks. After one mission, RegionData holds the truth - eight
states and eight names - and it searches those 65535 bytes for exactly those:
the states at every stride a region array could have, the names written in
place, and the names behind any pointer the object holds. It reports one of
four answers: both found, states only, names only, or neither.

It writes nothing - not to the game, not to the save, not to memedit's stored
calibration. If memedit has to be put into debug mode to allow reading, its
previous state is put back from the same file the mod loader loads at startup.
memprobe_test holds it to that and runs its searches against planted bytes:
27 suites.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
