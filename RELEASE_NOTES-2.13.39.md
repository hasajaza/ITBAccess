# ITB Access 2.13.39

Replace 2.13.38. That build can crash the game when you press Shift+F4.

## The crash

2.13.38 added a "dig" step to the memory probe: once it had found a
region name in memory, it read the 48 kilobytes around that name to see
what sat beside it. It asked nothing before reading. Your log ends in
the middle of the third dig:

    DIG at 0x1b5178f8, read 49152 byte(s), 0 byte(s) unreadable

and then nothing. The dll that does the reading does not check
addresses; it reads whatever it is handed. The name was its own small
heap block, so the span walked off the end of that block into memory
Windows had not given the game, and the game died on the spot.

Nothing was ever written to memory, in 2.13.38 or any other build, so
your save and your profile were never at risk. The only damage was the
crash itself.

## The fix

The probe now asks before every kilobyte it reads. It calls the dll's
own isAddrNotPointer check on each 1024-byte block, and a block that
the check refuses is skipped and counted as unreadable instead of
being read. A refused span now shows up in the log as "48128 byte(s)
unreadable" rather than as a dead game.

## What the crash still told us

The part of the dig that finished was worth having. The names of the
regions are not an array of fixed-size slots: seven of the eight names
appeared in one stretch of memory at gaps of 280, 1600, 240, 240, 640
and 40 bytes, in region order 0, 1, 3, 7, 4, 5, 6. They are separate
allocations. So the dig no longer expects a name table. It now looks
for four-byte pointers to each name and tests the memory around those
pointers for the region states, which is how a C++ struct array would
actually look.

The dig also now accepts six of the eight names instead of demanding
all eight, logs the names and pointers in address order with the gaps
between them, and runs the state test from both the names and the
pointers.

The control still runs first, and the run says plainly that it proves
nothing if the control fails.

## What to do

1. Install 2.13.39 over 2.13.38.
2. Start a run and open the island map.
3. Press Shift+F4 once, wait for it to say it has finished, then quit
   and send me modloader.log.
