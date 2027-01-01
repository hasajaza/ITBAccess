# ITB Access 3

Screen reader access for Into the Breach, with JAWS, NVDA or the Windows voice, played with the keyboard alone.

ITB Access reads the menus, the maps, the board and every window of the game aloud and lets you use all of them from the keyboard, from the main menu to the end of a campaign. The game itself stays as it is: the same rules, the same difficulty, the same information that a sighted player has, and no advice.

Version 3 is written anew. It takes the texts, buttons and values straight from the running game. It uses no text recognition, no screenshots and no measured positions on the screen.

This is a public beta. A whole campaign has been played with it, but on few computers. Reports are welcome, see "Reporting a problem" below.

## Download

Get ITB_Access-3.0.0-beta3.zip from https://github.com/hasajaza/ITBAccess/releases

## What it can do

- All menus: the main menu, options, hotkeys and languages, profiles, achievements, statistics, credits, message boxes and the windows of the mod loader.
- The hangar: choosing and buying squads, putting together a squad of your own, names and colours of the mechs, pilots, the difficulty and the start.
- The map of the islands and the map of each island: regions with their objectives, rewards, warnings and neighbours, what you own, the state of your mechs, and what the leaders and pilots say.
- The battle: placing the mechs, moving, aiming, firing, repairing, undoing and ending the turn, and everything the board shows: tiles, units, planned attacks and their order, objectives, and what happens during the turn of the Vek.
- What comes after a mission: results, time pods, lost pilots, the reward of a perfect island, the store and leaving the island.
- The window for upgrades: pilots, weapons, power, reactor cores and the storage, as one list with everything in words. From there a mech can be tried out in the game's own test.
- The combat simulation, the tips and questions of the game, and the end of a campaign with the choice of the pilot who goes on.
- Reading again at any time: the last messages, the whole screen, and lists that you read line by line.
- Your own keys, if you like others better.
- All 17 languages of the game: the mod speaks the language that you have chosen in the options of the game.

## What has changed since version 2

Version 2 had to look at the picture of the game. It read numbers with the text recognition of Windows, looked at colours, and clicked with the real mouse at places that had been measured on one screen. On computers with another resolution or another scaling of Windows the places were wrong, and buttons did not answer. A second program in the background did the speaking.

Version 3 asks the game itself. A small library inside the game reports which windows, buttons and texts are being drawn and what they hold, and hands the game its own controller buttons. So the resolution, the scaling, full screen or window make no difference, every action is the game's own with all its rules, and the mod speaks directly to your screen reader.

The old version is still here, in the branch version-2: https://github.com/hasajaza/ITBAccess/tree/version-2

## What you need

- Windows, and Into the Breach 1.2.93 from Steam. With any other version of the game the mod says so and leaves the game alone.
- JAWS or NVDA. Nothing has to be set up in them. When neither runs, the Windows voice speaks.
- ITB-ModLoader 2.9.7. It is part of the download, and the installer puts it in when the game has no mod loader or an older one. A newer one is left as it is.

## Install

1. Close the game.
2. Unpack the whole archive into a folder of its own.
3. In that folder, press Enter on install.cmd. It speaks its result. If Windows asks for permission, answer yes.
4. If you use JAWS, restart JAWS once.
5. Start the game. After about half a minute you hear "ITB Access 3", then "Main menu" and the focused entry. The mod loader may show a window named News first; the mod reads it, and Enter closes it.

If the installer has put in the mod loader, the first start may show a box named Restart Required. The mod reads it: press Enter on its first button, OK, QUIT, and start the game again. If you hear nothing at all after two minutes, close the game with Alt+F4 and start it again.

The installer finds the game through Steam. If it does not, it asks for the folder. It copies the mod to mods\ITB_Access, moves version 2 out of the mods folder into "ITB Access - set aside", corrects the setting force_opengl_1 if it is wrong, switches the mod on again if it was unticked in the list of the mod loader, and writes a small key file for JAWS, so that Alt with the arrow keys reaches the game. The mod itself changes no file of the game.

By hand: install ITB-ModLoader, copy the folder mod\ITB_Access into the folder mods of the game, and move mods\ITB_Speech, if you have it, somewhere else.

Both versions use the same saved campaign of the game, so you can change between them. Do so on the map, not in the middle of a battle.

## Remove

Close the game and press Enter on remove.cmd. The mod is deleted, and version 2 comes back if you had it. The settings of the mod and its log stay in Documents, My Games, Into The Breach. They can be deleted by hand; their names begin with itb_access. The mod loader stays; to take it out too, start uninstall_modloader.bat in the folder of the game.

## The most important keys

- Up and down arrow move, Enter chooses, Escape or K goes back.
- F1 repeats the last message. Alt+F1 goes back through older messages, Alt+F2 forward.
- F2 reads the whole screen.
- F3 stops speaking.
- F5 opens the settings of the mod.
- F6 lists the keys that work on the present screen.
- Alt+1 says your reputation, Alt+2 the reactor cores in stock, Alt+3 the defense of the grid, Alt+4 the power of the grid. They work on every screen while a campaign runs.
- I gives the information of the game about the focused item.

In a battle:

- The arrows move the cursor over the board, and each tile is read. Alt with an arrow goes four tiles.
- A, S and D choose your mechs. These are keys of the game.
- Enter moves the mech to the tile, or fires at it once a weapon is ready.
- W takes the next weapon. Page Down goes to the next tile you can choose. K puts the weapon away.
- T reads what will happen after your turn. I reads everything about the tile. O reads the mission.
- Alt+A tells the order of what happens after your turn, step by step: fire, the surroundings, the attacks of the Vek, trains and rockets, and where Vek will emerge. Alt+V goes to the next tile that will be hit.
- Alt+W says which of your mechs can still do something, Alt+I tells of the selected one.
- Space ends the turn.

For the upgrades of your mechs, press X on the map of an island, or A, S or D for one of the three mechs. Enter switches the power of an entry on and off or puts something from the storage into a mech, Y puts a core into the reactor, K closes the window.

All keys are in the file KEYS. Please use the left Alt key: on many keyboards the right one is Alt Gr and counts as Ctrl and Alt together.

## Languages

The texts of the game have always been read in the language of the game. The messages of the mod itself follow that language too: English, French, German, Italian, Spanish, Spanish for Latin America, Brazilian Portuguese, Polish, Russian, Swedish, Turkish, Arabic, Thai, Japanese, Korean, and Chinese in simplified and in traditional signs. Choose the language in the game: Options, Select language. The mod changes with it at once. Nothing has to be set in the mod.

If you would rather hear the messages of the mod in English, switch off "Messages of the mod in the language of the game" in its settings, F5.

Your screen reader needs a voice that speaks the language. The mod cannot choose the voice.

The translations are new, and nobody who speaks these languages has checked them while playing. If something sounds wrong, or could be said better, please tell us: the language, what the mod said, and how it should be. F1 says the last message again, and the file itb_access.log holds every message as text, in lines with the word "said", so you can copy it from there.

This file, the file KEYS and the installer are in English only. F6 in the game lists the keys of each screen in your language.

## Screen and display settings

You need not set anything. The mod takes everything from the game itself and never looks at the picture, so none of these makes a difference: the resolution, the scaling of Windows, a window or the full screen, and in the options of the game Larger Fonts, Stretch Scaling, Colorblind Mode, Grid Coordinates and Max Board Scale. Set them as you like, or as somebody who watches likes them, also while the game runs, for example the full screen with F11. For the few buttons that only a mouse can press, the mod asks the game where they are at that moment.

One setting matters, and it is not in the options: force_opengl_1 in the file settings.lua of the game must be 1, or the mod loader loads no mod. The installer sees to it.

F7 says the size in which the game draws its picture. It can be smaller than the screen, because the game does not know about the scaling of Windows: a screen of 1920 by 1200 at 125 percent is 1536 by 961 for the game.

## If something goes wrong

- You hear nothing at all: press Alt+F3. It switches to the next speech program and says its name. If that stays silent too, the loader has probably not loaded the mod. The very first start after installing the mod loader may load no mods; close the game and start it again. If it stays silent, close the game and start install.cmd once more: the mod may have been unticked under Mod Content, Configure Mods, and this ticks it again.
- The game does not start while JAWS is running: close JAWS, start the game, wait half a minute and start JAWS again. The mod finds it within three seconds. This was seen with version 2 and has not been seen with version 3. If it happens to you, check_start.cmd starts the game, watches it and writes the report "start check report.txt". Please send it.
- No key works any more, and only Alt+F4 seems to be left: most likely the console for developers is open. The key left of 1, right below Escape, opens it, and it takes every key. The mod says so when it opens, and Escape closes it. In 3.0.0-beta1 the mod did not say it; there, press the same key once more.
- A box named Restart Required appears: the mod reads it. Press Enter on its first button, OK, QUIT, and start the game again.
- Notepad opens with a message from ITB Access: a file of the mod is missing. A virus scanner may have removed it. Install the mod again.
- The first start after an installation takes longer: once the mod needed nine seconds before its first words, and only one or two at the other starts. The cause is probably that Windows checks the new files.
- A profile that you deleted before you had this version is there again: delete it once more with X, and it stays away. The game takes every folder of a profile for a profile, and two things kept it from removing the folder: the mod loader has a small file named modcontent.lua in there, and OneDrive marks folders as read-only, which Windows does not remove then. Now the mod takes both away right after you have deleted the profile. The file holds what you have reached in that profile with squads of other mods.
- The mod says that the folder of a deleted profile could not be removed yet: something else on the computer holds it. The mod goes on trying while the game runs and tells you when it is removed. If you do not hear that, delete the profile once more at the next start.
- The mod says that the folder of a deleted profile holds other files: close the game and look for yourself in Documents, My Games, Into The Breach. The folder is called profile_ and then the name that the mod has said last. The mod removes a folder only when nothing but the file of the mod loader is in it.
- There is no entry Create New Profile: the game has room for three profiles and offers a new one only while there is room. Delete a profile that you do not need.
- The profile in use is not in the list of the profiles: the game shows only three, and there are more. The mod says so and names it. The arrow keys lead into the list. Delete a profile that you do not need.
- After Continue the end of the last mission comes once more, or something you changed on your mechs is missing: the game saves a campaign only while the map is at rest and no window is open, also when you go to the main menu. This is a rule of the game, not of the mod. Close the window for the mechs with K and wait until the news on the map have been read, then leave.
- Something is read wrongly, or not at all: press Alt+F7 on that screen. The mod writes what it sees into its log. The log is the file itb_access.log in Documents, My Games, Into The Breach. The log of the start before is itb_access_previous.log.

The logs and the report hold texts of the game, the keys you pressed but not the letters of names you typed, the names of your mods and, in the log, the names of your profiles. They hold no folder names of your Windows account, and nothing is ever sent anywhere by itself.

## Reporting a problem

Open an issue at https://github.com/hasajaza/ITBAccess/issues or write in the topic of the mod on the forum of audiogames.net. Please say:

- what you did, what you heard, and what you expected
- which screen reader you use, and its version
- the version of the mod; F7 says it

Press Alt+F7 on the screen where it happened. In an issue, add the file itb_access.log from Documents, My Games, Into The Breach. The forum takes no files: open the log with Notepad and paste its last part into your post. Copy the file before you start the game twice more, because each start begins a new one and only the last two are kept.

## What has been tried, and what has not

Played through on a real Windows, with the full screen and Larger Fonts: a whole campaign from the first island to the closing scene and the choice of the pilot who goes on, the first island with JAWS and the rest with NVDA; the hangar with squads bought and put together, the test of a mech, the combat simulation, the store, time pods and saved campaigns.

Tried in the running game under Wine on Linux: every mission of the four islands, every leader of the Vek, both parts of the last battle, all squads, all windows of the game and of the mod loader, the real NVDA 2025.3.3, a battle in each of the 17 languages, and sizes from 1024 by 768 to 3840 by 2160, also very wide ones, in a window and in full screen.

Not tried yet, so reports about these help most:

- with JAWS: the last battle, the end of a campaign and braille
- a real braille display with NVDA
- on a real Windows, screens other than 1920 by 1200 at a scaling of 125 percent, several screens, and HDR
- closing and starting the screen reader while the game runs
- a controller that is used at the same time as the keyboard
- the messages of the mod in the other languages, heard by somebody who speaks them

## For developers

docs/BUILD.md tells how to build the mod, docs/HOW_IT_WORKS.md how it works inside.

## Credits and licences

The mod is by hasajaza (https://github.com/hasajaza). Into the Breach is by Subset Games; this mod is not connected with them.

- Universal Speech is by Quentin Cosendey and stands under the MIT licence.
- The NVDA controller client is by NV Access and stands under the GNU Lesser General Public License 2.1.
- ITB-ModLoader is by the Into the Breach modding community: https://github.com/itb-community/ITB-ModLoader. The download holds its archive unchanged.

The full texts of the first two are in the folder licenses of the mod. No licence has been chosen for the mod itself yet. Until there is one, all rights are reserved; please ask before you pass on changed versions.
