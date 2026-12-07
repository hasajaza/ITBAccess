# ITB Access 2.13.42

The answer is no, and this build writes that down so neither of us
repeats the work.

## The last test

All eight RegionInfo objects were placed, read and dumped. The payload
is twenty bytes - five 32-bit numbers - and then the next heap object
begins:

    region 0  (21,120)  (0,-38)   100      region 4  (259,118) (-4,0)   100
    region 1  (127,40)  (0,0)     180      region 5  (308,131) (-18,0)  100
    region 2  (98,139)  (35,-15)  100      region 6  (102,220) (0,-25)  250
    region 3  (200,99)  (0,0)     100      region 7  (296,249) (4,-32)  180

Sort those by the first number and the order is 0, 2, 6, 1, 3, 4, 7, 5.
That is exactly the order of the artwork centres the island map measures
on your screen: 666, 750, 782, 785, 831, 893, 954, 961. So RegionInfo is
two points and a size - where to draw the region - and nothing else. The
game's own script builds it in Lua:

    Region_Data["island_I_R"] = RegionInfo(Point(x,y), Point(ox,oy), r)

There was never any state in it to find.

The player userdata, the one with no Lua interface, could not be placed
at all: getObjAddr returned nothing for every one of them. The region
row is a plain Lua table, so there is nothing to place.

## What five runs settled

The control passed every time, so every negative is a real negative.

1. The eight states are nowhere in the Game object - not at any of 131
   strides, not as a byte or a four-byte number, and not in any of the
   740-odd readable windows behind its pointers. Zero state hits, five
   runs.
2. Every region name found in memory was one of Lua's own interned
   strings - the ones RegionData already hands the mod.
3. RegionInfo is artwork geometry.
4. The player userdata cannot be placed.
5. The eight-element vector at Game offset 504 is real and stable, but
   its elements are eight scattered addresses, none of them a region.

The Game object memedit hands over does not own the island's regions,
and the game exposes no other region object memedit can reach. The
names, states, missions and rewards reach Lua only when the game writes
a save - exactly what the mod loader's own wishlist says.

## So the island map stays as it is

Which is the right design, and your own logs show it working: the panel
on screen answers whether a region still has a mission, and the save
file answers the rest. Your last three runs all agreed with the screen
on every region.

All of this is now written into the top of memprobe.lua, with the
numbers, so the next version of me reads it instead of starting over.
Shift+F4 stays - it costs nothing unused, and it is the evidence.

Two wording fixes come with it: the probe no longer calls Lua's own
strings "in reach", and no longer says the regions might be reachable
"as it stands".
