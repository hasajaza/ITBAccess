# ITB Access 2.16.0

Review buffers during a fight. Companion unchanged at 1.36.0. Not yet run in
the game.

Page Down and Page Up read a line, End and Home change buffer: Tile,
Threats, Enemies, Your units, Selected unit, Mission.

- Threats: one attack to a line, vek in the order their attacks appeared.
- Enemies: in the order they attack, with the number Ctrl + A gives, health,
  status, and what each is about to hit and for how much. No number is given
  once a turn has contradicted the order.
- Your units: health, status, and whether each has moved or finished.
- Selected unit: its weapons, damage with fitted upgrades, uses left.
- Mission: turn, grid, vek left, each objective, the environment, spawns.

The lines come out of the same functions as T, O, Ctrl + E, Ctrl + S and I.
Those keys say what they said before, but for the weapon names below.

Ctrl with the arrows still jumps the cursor. While aiming, moving or
landing, Page Down and Up still step the legal tiles, and Ctrl with them
reads the lines.

## Fixed

- The mech screen said "Won by promotion, ??" for a pilot with no promotion.
  "??" is how the game draws a skill not won yet.
- I on a mech gave its weapons by code name, such as Prime_Punchmech_B.

## From the 26 December log

Full screen was read from the desktop without trouble in that session, so
the picture from inside the game (2.15.0) has still not been needed or tried.

38 suites pass; 52 modules compile under Lua 5.1.
