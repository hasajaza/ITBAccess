# ITB Access 2.13.40

The probe stops asking yes-or-no questions and writes down what is
actually in memory.

## What your 18:05 run settled

No crash: the guard held through all three digs. The control passed for
the third time. And one line decided the whole picture:

    DIG - 7 of the eight names are here, 1 are not (Renovation Complex)

Count the characters in your eight region names:

    Corporate HQ        12      Retrospect Park     15
    Research Center     15      Storage Vaults      14
    Renovation Complex  18      Old Earth Park      14
    Chronology Hall     15      Preserved Farms     15

Exactly one is over 15. A C++ std::string built by Microsoft's compiler
keeps up to 15 characters inside itself and puts 16 or more in a block
of its own. That is why "Renovation Complex" is the one name the Game
object points AT, and the one name missing from the stretch holding the
other seven.

So those seven names are not loose copies of text. They are the name
field of whatever owns them, written in place - and whatever owns them
is the region. The stretch from 0x1cc208b8 to 0x1cc210b0 is 2040 bytes
holding seven regions, and every gap between them (320, 840, 600, 80,
120, 80) is a multiple of 40.

That also explains the line that looked discouraging:

    DIG - nothing in this stretch points at any of the names

Nothing points at them because they are not allocated. A name written
in place has no pointer.

## What this build adds

1. Proof, not inference. For each name found, the probe reads the two
   numbers a std::string keeps right after its characters - the length,
   16 bytes along, and the capacity, 4 bytes after that. If the length
   equals the name's own length, the name is a field and the struct
   around it starts a fixed distance before it.

2. The region with the long name is no longer lost. Its struct holds a
   pointer where the characters would be, so the probe now searches the
   stretch for a pointer to that name and counts that region in. All
   eight, not seven.

3. The raw bytes. 64 bytes before each name and 112 after go straight
   into the log as hex. Whatever the state field is - a byte, a number,
   a pair of flags, an encoding we have not guessed - it is in those
   bytes, and I can read it off the log instead of guessing at it.

4. An array the Game object owns. A std::vector is three addresses in a
   row: where the elements start, where they end, where the room ends.
   Your log had three in a row at Game offsets 504, 508 and 512, and the
   middle one was 32 bytes past the first - exactly eight four-byte
   elements, and the island has exactly eight regions. The probe now
   finds every such triple, writes it down, and for an eight-element one
   reads its elements and follows each.

5. When no distance holds every state, the closest distance is reported
   with how many regions it did match, instead of just "no".

The verdict no longer says "all eight names" when seven were found.

## What to do

Same as last time, one press:

1. Install 2.13.40.
2. Start a run and open the island map.
3. Press Shift+F4 once, wait for it to speak, then quit and send me
   modloader.log.

The log will be longer than before - that is the point.
