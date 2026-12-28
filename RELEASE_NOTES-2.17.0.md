# ITB Access 2.17.0

Review buffers on every screen. Companion unchanged at 1.36.0. Not yet run
in the game.

Page Down and Page Up read a line, Ctrl + Right and Ctrl + Left change
buffer, on all 28 screens and windows that had none, and on any panel the
mod does not know. The island map, the mech screen and the fight keep the
buffers and the keys they had.

- Item (Message on a panel): what was said about the focused thing, one
  sentence to a line, including a tooltip that came late.
- Weapon: when that names one weapon, the game's figures for it.
- Mechs: in the hangar, the squad window and the custom squad.
- List: everything the arrows can reach. In the shop it is On offer: the
  filled slots, with prices.
- Achievements, Unlocked pilots: on their own screens.
- Squad, Resources: world map, shop, rewards, head office.
- Screen: all the text the game is drawing.

One module, screenbuffers.lua, does this for every screen. Its key handler
runs before the screens' own, and takes a key only when it reads something.

Kept: Page Up and Down move a slider in Options (Ctrl with them reads there),
and step the legal tiles while landing or aiming. Typing a profile name and
choosing a hotkey get every key.

Known limits: the Squad buffer is the saved squad and can be behind. In the
shop, once Enter has been pressed, a slot with no picture to confirm it is
given as it was "when the shop opened".

39 suites pass; 53 modules compile under Lua 5.1.
