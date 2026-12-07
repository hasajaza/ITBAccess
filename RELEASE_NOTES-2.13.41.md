# ITB Access 2.13.41

The hex dump answered the question, and the answer is no.

## What the bytes said

I decoded the dumps from your 18:19 log. Here is what sits around
each region name:

    region 0   ... 'current_squad' ... 'Corporate HQ' ... 'Myra Kirby'
                   ... 'quest_tracker' ...
    region 1   ... 'Squad_Mist_1' ... 'Research Center' ... 'Mission1'
                   ... 'Mission4' ...
    region 5   ... 'iKillCount' ... 'Storage Vaults' ... 'iUndoPower'
                   ... 'primary_damaged' ...

Every one of them sits in a 40-byte slot with its length written in the
four bytes immediately before the characters. That is a Lua string
header: a Lua 5.1 string is 16 bytes of header - next, type, mark,
reserved, hash, length - and then the text.

So the memory the probe has been digging through all along is Lua's own
table of strings, and the names in it are the strings RegionData itself
holds. The mod can already read those in Lua without memedit. They are
not the game's regions, which is why nothing pointed at them, why they
failed the std::string test 0 out of 8, and why no state was ever beside
them.

The 40-byte spacing I called a clue was Lua's string allocator, not a
region struct.

This build makes the probe say that instead of calling it a find: it
checks the four bytes before each name and reports a Lua string table
as a Lua string table.

## The one route left, which this build takes

Searching inside the Game object cannot work, because that object does
not own the island's regions. But the game hands Lua two things that
are its own C++ objects, and the island map has been writing both into
your log for weeks without either of us noticing:

    RegionInfo island_0_0 { type=userdata }
    region2.player could not be read: No such operator defined

Region_Data["island_0_0"] through island_0_7 are built by the game's own
RegionInfo(), and RegionData.regionN.player is a userdata with no Lua
interface at all. memedit's getObjAddr takes exactly that kind of
object - it is how the probe finds the Game object in the first place.

So the probe now stops searching and asks. For every region it collects
the RegionInfo, the player object and the region row, asks memedit
where each lives, reads the first 256 bytes through the same guard, puts
them in the log, and tests every offset for the region's own state. All
eight holding their own state at one offset is the answer.

If this comes back empty, the memory route is finished and I will say
so rather than build a sixth probe.

## Worth saying

Your 18:19 run worked. The save file was there, it agreed with the live
table on every region, and eight names were read from it. The panel and
the table agreed about region 4. The memory hunt was only ever about
shaving the few seconds right after a mission when no save exists yet -
not about anything that is broken today.

## What to do

1. Install 2.13.41.
2. Open the island map.
3. Press Shift+F4 once, wait for it to speak, quit, send me
   modloader.log.
