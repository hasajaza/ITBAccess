# ITB Access 2.13.44

Your 18:44 press found the thing the island never had: a real C++ mech
object we can read. This build reads enough of it to be useful.

## What your log proved

Game:GetPawn(0), (1) and (2) hand Lua a userdata on the mech screen,
memedit placed all three, and the bytes are unmistakably the game's own
Pawn objects. I decoded the 256 bytes by hand:

    +72    0, 1, 2                      the pawn's own id, and its owner
    +68    1                            its team, same for all three
    +148   "PunchMech" "TankMech"        the mech type, a std::string
           "ArtiMech"                    written in place, with 3 in the
                                         four bytes before it
    +196   22      +200  31              the same in all three
    +4 +8 +12 +104 +108 +180             pointers, different per mech

Three mechs, each holding its own id, each naming its own type. That is
a C++ Pawn, identified rather than guessed at. The region hunt never got
within reach of anything like it.

Two things were missing, and both are fixable:

Health - 3, 3 and 2 - was nowhere in those 256 bytes. The Pawn is
longer than that, so the fields worth having were simply past the end of
what 2.13.43 read.

And nothing moved when you installed a core or took the +2 Health
upgrade. That may be because the change lands further into the Pawn than
256 bytes, or because the mech screen holds its edits elsewhere until it
closes - your own log says the record is frozen while the screen is
open. Reading more will tell us which.

## What this build does

It reads the whole Pawn, not 256 bytes: the size memedit has stored for
a pawn if it has one, otherwise 1024.

It calibrates against what the game already tells us. The save record
gives each mech's health, maximum health, id, owner, team and kills. The
probe looks for one offset where every mech holds its own value, and
says so:

    MECH   health (3/3/2) sits at a byte at +40  (the values differ, so
           this is the field)

A field whose three values happen to be equal is reported as weak on its
own, because it would match any constant. One whose values differ and
still lines up is the field. This is the same reasoning as the control
that stood behind all five island runs, and stronger here, because these
objects are identified rather than searched for.

It also writes out the map that let me read your dump by hand - which
four-byte words differ per mech and which are the same in all three.

And it goes after the pilot. The save keeps the pilot as a Lua table, so
there is nothing to place, but a C++ Pawn owns its pilot, and your dump
has six pointer-shaped words that differ per mech. Each is followed and
what comes back is searched for what the screen already told us: the
pilot id, the name, the experience. A hit names the mech, the pointer,
the field and the offset in one line.

The two-press comparison still works the same way.

## What to do

1. Install 2.13.44.
2. Open the mech screen on a mech with a pilot.
3. Press Shift+F4. Wait for it to speak.
4. Install a reactor core, or take a health upgrade.
5. Press Shift+F4 again. Wait for it to speak.
6. Quit and send me modloader.log.
