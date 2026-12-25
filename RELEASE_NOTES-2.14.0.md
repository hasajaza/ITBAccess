# ITB Access 2.14.0

Review buffers, after Bradley Renshaw's Say the Spire, on the island map
first. The companion is unchanged at 1.35.0.

On the island map, Ctrl + Down and Up read the lines of a buffer, and
Ctrl + Right and Left change buffer:

- Region: the name, the threat, the weather, each objective with what it
  pays, the total, the borders.
- Available missions: every open region and what it pays.
- CEO briefings: one mission to a line.
- Resources: reputation, cores, power, grid defence.

The plain arrows, Enter, N, R, O, Home and End are unchanged. Ctrl with an
arrow used to do the same as the arrow alone on this screen. On the board
during a mission, Ctrl with the arrows still jumps the cursor.

Each objective's reward comes from the game's own Objective, which holds a
text id, a count, a category and a potential. Nothing in the buffers moves
the pointer, reads the screen or re-reads the save. Reputation and cores
are the figures the arrows last read from the top bar, or the saved ones,
and the line says which.

## Fixed on the way

A region's remembered objectives were kept when the island changed, so
region 3 of a new island could be read with the last island's objectives.

## Tests

tests/buffers_test.py loads and installs the whole of islandmap.lua and
presses keys through its real hook. 34 suites pass; 50 modules compile
under Lua 5.1. Not yet run in the game.
