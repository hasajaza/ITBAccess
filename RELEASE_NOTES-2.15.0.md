# ITB Access 2.15.0

Full screen can be read again when the desktop copy is black, and the mech
screen has review buffers. Companion 1.36.0. Not yet run in the game.

## Full screen

The companion copies the desktop to read digits, power pips and colours. In
full screen that worked in dozens of sessions, and on 21 December on the new
laptop. In other sessions the copy is pure black: on 5 and 7 December on the
old laptop, and in every full-screen reading since 22 December on the new
one. The capture code had not changed. The likely cause is Windows or the
graphics driver sending the game's picture straight to the display.

- After a black copy the mod takes the picture from inside the game, with
  the mod loader's own sdl.screenshot(), and asks again from that. The rest
  of that session goes there at once. In a window the desktop copy is used,
  as before.
- The pixels are read through memedit, and only at an address whose stored
  width and height are the ones the picture says it has.
- A black copy is no longer answered with "tips off" on the new profile
  screen, or with a power reading that had no pips in it.

## Mech screen buffers

Page Down and Up read a line, Ctrl + Right and Left change buffer: Mech,
Pilot, Reactor, Weapon 1, Weapon 2, Storage. The arrows and every other key
are unchanged. Skills a pilot won by promotion are included, in the words the
screen draws. After a press or a move, a line that can no longer be trusted
says so.

The log now names the key that read each line.

## Tests

gamepicture_test runs the module against a frame in made-up memory and then
the companion's real functions on the file it writes, with real screenshots
at 100, 125 and 150 per cent. mechbuffers_test loads the whole mech screen.
37 suites pass; 51 modules compile under Lua 5.1.
