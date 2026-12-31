# Changes

## 3.0.0-beta2

- The game and the mod loader have a console for developers. The key left of 1, right below Escape, opens it, and from then on it takes every key: no mech could be chosen, the turn could not be ended, F1 and F6 were dead, and the mod did not say why. Now the mod says when the console opens and closes, a key pressed meanwhile tells it again, and Escape closes it.
- After Shift with Enter in that console the mod loader believed it to be closed while the game still had it open. Now the mod and the loader both go by the game.

## 3.0.0-beta1

The first public version of ITB Access 3, written anew.

New in the way it works:

- Texts, buttons, values and planned attacks come straight from the running game. Text recognition, screenshots, colours and measured positions are gone.
- Every action goes through the game's own controller buttons. The real mouse is no longer moved.
- The resolution, the scaling of Windows, a window or the full screen make no difference any more.
- The mod speaks to JAWS, NVDA or the Windows voice through Universal Speech, from inside the game. The second program in the background is gone.
- The mod loader extension Memedit is no longer needed.

New for the player:

- Every screen is read in one way: arrows move, Enter chooses, Escape or K goes back, F2 reads the screen, F6 lists the keys.
- All screens can be used from the keyboard, among them the combat simulation, the squad editor, the test of a mech, the end of a campaign and the windows of the mod loader.
- Before a shot and before a move the mod tells what the game's own preview shows, also when an attack of the Vek changes because of it.
- What happens during the turn of the Vek is told in order and can be read again.
- Keys can be changed in the settings of the mod, F5.
- Everything that was on Ctrl in version 2 is on Alt now, for example Alt with an arrow to go four tiles.
- When a profile is deleted, its folder is removed as well. Before, the mod loader or OneDrive could keep the folder, and the profile was listed again at the next start.

The installer sets version 2 aside, and remove.cmd brings it back. It also puts in ITB-ModLoader 2.9.7 when the game has no mod loader or an older one.
