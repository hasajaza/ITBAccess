# ITB Access 2.13.43

Shift+F4 now asks a second question, on the mech screen.

## What it asks

On the mech screen, Shift+F4 no longer runs the island probe. It asks
whether the game hands Lua a C++ mech at all:

- Game:GetPawn(0), (1), (2), which nothing in this mod has ever tried
  outside a mission. All 49 modules use Board:GetPawn, which only exists
  during a battle.
- Board:GetPawn, in case the board is still there.
- SquadData.pawn0, pawn1, pawn2 - the saved records the screen reads
  today - and any field inside them (pilot, primary, secondary, reactor)
  that is a userdata rather than flattened text.

For each one it says what it is. A Lua table is reported as no C++
object to place, which is the honest answer and the same wall the
regions were. A userdata gets handed to memedit, and if memedit can
place it the first 256 bytes go into the log through the same guard that
stopped 2.13.38 crashing you.

It also writes down what the save record says about each mech -
health, move, type, and the rest - so the bytes can be read against
numbers we already know.

## The part that matters: two presses

The island hunt searched for values copied out of a stale save. That
was its weakness even when the search itself was sound. This asks the
way memedit itself works instead.

Press Shift+F4 once on the mech screen. Then change something: install
a reactor core, spend a pip, swap a pilot. Press Shift+F4 again. The
second press compares the mech's bytes with the first press and names
every byte that moved, like this:

    MECH   CHANGED in Game:GetPawn(0): +12: 0 -> 2, +13: 0 -> 7

Those offsets are the fields that whatever you just did writes to. No
guessing at the encoding, no dependence on the save being fresh. This
is how grid defence was found in the first place.

## Why this is better ground than the island was

The regions were hopeless for a specific reason: memedit has no
lua_region, no island support, and nobody had ever asked. A mech is a
Pawn, and memedit was built for pawns - lua_pawn is one of its own
source files and its scanners cover pawns.

What it could buy, which is what you asked about: the pilot's level and
experience without the main-menu-and-Continue round trip; the pilot
ability's power state, which the pip row cannot show at all today; and
which upgrades are fitted plus how much reactor power is free, which is
read from pixels right now.

If the answer is that no mech object exists on that screen, it is the
same wall and I will say so.

## What to do

1. Install 2.13.43.
2. Open the mech screen on a mech with a pilot.
3. Press Shift+F4. Wait for it to speak.
4. Install a reactor core, or spend a pip, or swap the pilot.
5. Press Shift+F4 again. Wait for it to speak.
6. Quit and send me modloader.log.

Shift+F4 anywhere else still asks the island question, unchanged.
