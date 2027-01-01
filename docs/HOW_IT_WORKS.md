# How ITB Access 3 works

## The two parts

The mod is a normal mod for ITB-ModLoader: Lua modules in mod/ITB_Access/scripts/itb_access. The Lua of the game can neither see what the interface draws nor speak. A small library, native/itb_access.dll, fills that gap. The Lua side decides what is said; the library only reports and delivers.

## What the library does

- It checks that the running program is version 1.2.93. Otherwise it changes nothing.
- It puts itself in front of 41 drawing functions of windows and controls, of the one function that draws text and of the one that draws whole pictures. From then on it writes down, for each frame, which windows, controls, texts and pictures are drawn, with place, colour, focus, state and value. These changes exist in memory only and end with the game. The functions of the game run unchanged.
- The game moves whole blocks of a window by telling the graphics driver to shift everything that follows. The library listens to these calls, so it knows where a text really is, for example below which of the three pilots a result stands.
- It counts separately when texts only turn grey or bright, because that is how the game shows what cannot be used now, and when a button moves or changes its size. The latter happens after a change of the screen size: the game draws some buttons once in a wrong size and puts them right in the next picture.
- It knows a picture by the name the game itself has for it, such as "img/combat/icons/icon_flying.png". Nothing is recognized from its looks.
- It hands the game controller events. The game has a complete controller mode in which every menu has a focus. A key of the mod becomes the matching button, so every action is the game's own, with all its rules. That is why the mod cannot do anything a player with a controller cannot do.
- On the maps a controller moves a pointer. The library puts this pointer on the island or region that the player has reached in the list, and the A button chooses it. The game itself decides what lies under the pointer.
- In a battle it puts the cursor of the game on the tile that the player has reached with the arrows, and the A button acts there. The game decides what that means: choose a unit, move, fire, place a mech.
- It reads the board, the units and their planned attacks from the objects of the game in blocks, following descriptions that the Lua side gives it, and says whether anything has changed since the last look. So the whole board can be watched in every frame without slowing the game down.
- It asks three functions of the game that only answer questions: which words the game would show for a tile, which statuses for a unit, and which number of moves.
- A few buttons of the game exist for the mouse only. For these the helper hands the game a mouse movement and a click at the place where the game has just drawn that button. The real mouse pointer is not touched.
- It can remove the folder of a deleted profile, when nothing but the file of the mod loader is left in it. It looks through the folder first, and Windows itself refuses to remove a folder that is not empty. It takes the read-only mark off the folder, because Windows does not remove a marked one (error 5) and OneDrive sets such marks. Wine ignores the mark, so this cannot be seen there.
- It speaks through Universal Speech on a thread of its own, so the game never waits for a screen reader. It chooses the engine itself, once a second: the chosen one if it runs, else JAWS, NVDA, the Windows voice. A screen reader that is still starting refuses texts; they are offered to it again until something newer takes their place.

The addresses and object layouts the library uses are in native/game_1_2_93.h. Those the Lua side uses are in game.lua, campaign.lua, workshop.lua, popups.lua and, for battles, in board.lua, tell.lua and aim.lua.

## The Lua modules

- main: puts the modules together and drives them once per frame.
- native: loads the library. If that fails, a text opens in Notepad.
- strings: every message of the mod in English. A text takes its values at numbered places, so that a translation can put them in another order.
- language: gives the messages in the language of the game. It looks in every frame which language that is, by a text of the game that is different in all of them, because the table Settings changes only when the options are closed. It also knows the plural forms and the full stop of each language. A message without a translation is said in English.
- languages: one file for each language with all messages.
- speech: answers to keys interrupt, events wait their turn, repeated lines are dropped, everything goes into the history.
- keys: which key does what, clashes with the keys of the game, changed keys.
- game: everything the Lua side reads from the memory of the game, with names: which squads are unlocked, which medals are won, what a mech carries. It only reads.
- pad: button presses for the game, spread over frames.
- mouse: a click on a button that exists for the mouse only.
- walk: several presses one after the other, each chosen by where the game's focus is now, until the wanted entry is reached. A list that goes by the game's focus counts a new key press from the goal of the walk under way.
- scene: turns the record of a frame into windows with named controls, lines of text and the boxes in which the game explains things.
- loaderview: gives the mod loader the same picture of the hangar as with a mouse. Without it, controller mode would hide from the loader which squad was chosen, and squads of other mods would lose their achievements and medals. It also holds back the warning of the loader that its windows cannot be used in controller mode, without touching the loader's setting for it.
- campaign: what the game knows about the running campaign: islands, regions, objectives, resources, mechs, the store and the rewards. It leaves out what the screen does not show yet, such as the name of a region that is still dark.
- workshop: the window for the upgrades as the game has it in memory: what is in which place, what takes how much power, what the storage offers, and the ways of the game's focus from place to place.
- maps: what both maps have in common: the pointer, the bar at the top, the mechs, and the news after a battle.
- tiles: names of tiles, and a battlefield in words.
- board: a battle as the game has it in memory: tiles, units, weapons, planned attacks, objectives. It only reads.
- tell: a unit or a tile in words.
- threats: what will happen after the player's turn: marks of the surroundings, attacks by tile with all attackers, their order, and where Vek come up.
- aim: the tiles that can be chosen, and what the chosen weapon would do at the cursor. All of it is what the game has worked out for its own preview. The module only follows the steps of a shot one after the other, to say who is pushed where and which attack changes with that, and puts the small pictures into words by which some weapons show that something cannot be done on a tile.
- narrator: watches the battle and tells what has happened. It compares two moments of the board once everything is at rest, so one shot is one message. While a mech about to walk is shown somewhere else, it compares nothing: what the Vek would do then belongs to that tile, not to the events.
- battletexts: the words for all this.
- talk: what leaders and pilots say, once, and in a reading list.
- toggles: the two keys of the game that work everywhere, for the sound and for the whole screen. It says what is on after a press, read from the settings of the game.
- console: the console for developers, which takes all keys. It says when it opens, and Escape closes it. The mod loader counts the presses of its key and can go wrong, so the module gives it the state of the game in place of its own.
- popups: notices of achievements, and the page the game shows after an error of its own or of a mod.
- screens: finds the screen in front and says a new screen, a new focus, a changed state and new text, each once. A screen can wait with its first words while something is about to come in front of it, as the maps do before a tip or an explanation of the game.
- review: the reading lists.
- info: the game's explanation of what has the focus, which it shows as long as the information button is held.
- actions: which key does what in menus and windows, and the list of the keys.
- list: the mod's own spoken lists, used by the settings and the key list.
- screens/window: the general reader for every window of the game without a module of its own. Where the game knows no focus, it keeps a place of its own, so that the arrows go through the text and the buttons. It also gives the frame for the modules of windows that show pictures where others have words.
- screens/mainmenu, screens/options with the hotkeys, screens/language, screens/names, screens/profiles, screens/credits, screens/achievements, screens/statistics, screens/hangar, screens/squads, screens/squadeditor, screens/pilots, screens/difficulty, screens/gamemenu, screens/islandmap, screens/regionmap, screens/mission, screens/victory, screens/ending with the choice of a pilot after a campaign, screens/offers with the store and the reward, screens/choice, screens/tips: one module for each screen that needs more than that.
- screens/entries: the frame for windows that are one list of entries, whatever the game's own focus does.
- screens/workshop: that window as one list, the choice of a weapon or pilot, and what to put where from the storage.
- screens/battle: the battle itself: the cursor, choosing, moving, aiming, firing, placing the mechs, the test of a mech, and why a key has no effect.
- battleinfo and battlekeys: what single keys read in a battle, the ways to the next thing of a kind, the reading lists, and which key does what.
- stock: the keys for reputation, cores, defense and power of the grid. The game does not store the defense as one number: it adds up three parts whenever it draws it, and campaign does the same.
- screens/loader: the windows of the mod loader. They are built from widgets in Lua, so this module reads the widgets themselves and calls the functions a mouse click or dragging would call. It works for the windows of other mods too.

## Adding a screen

Write a file in screens, call A.screens.register with a table as described at the top of screens.lua, and add its name to the list in main.lua. A screen gives its introduction, its focus and its reading lists; saying them at the right moment is done for it. Words of the mod go into strings.lua. Words of the game are never copied, they are read from the screen or through the game's own text table, so they appear in the language of the game.

## Correcting or adding a translation

The translations are in mod/ITB_Access/scripts/itb_access/languages, one file for each language, in UTF-8 without a mark at the beginning. Each line has the name of a message and its text. Places such as %s and %1$s are filled by the mod: each of them must stay, and with numbers they can change their order. A text with a number can have further forms, whose names end in _none, _one, _two or _few; FORMS in language.lua tells which number takes which form. The entry tips pairs words of the game's own tips, which name keys of the mouse or the controller, with what the mod says instead. A file that lacks a message, or cannot be read, does no harm: what is missing is said in English.

Alt+F7 writes everything the library sees on the present screen to the log. This is the place to start. The line "display:" of the log tells the size in which the game draws and its display settings; nothing in the mod depends on them.

## Rules

- No text recognition, no screenshots, no fixed positions.
- Nothing is said that a sighted player could not see or call up, and no advice is given.
- What a shot would do is never worked out by the mod. It says what the game's own preview holds. Where the game shows nothing, the mod says nothing either.
- No key of the game is taken away where the game uses it.
- No file of the game is changed. The only thing the mod ever removes in the save folder is the folder of a profile that the player has just deleted. The game wants to remove it too, but fails, because the mod loader keeps modcontent.lua in there; at the next start it would take the folder for a profile again. The mod waits until the game no longer lists the profile and the loader no longer uses it, and it leaves the folder alone when anything else is in it. It never removes a folder at the start of the game: the game has read the folders by then and counts on them (screens/profiles.lua).
