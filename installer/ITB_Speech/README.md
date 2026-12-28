# ITB Access Speech

A screen-reader accessibility mod for Into the Breach. It speaks the board,
the menus and every screen the game draws, and gives you a keyboard
interface for playing without sight.

Version 2.17.0. For Into the Breach 1.2.93 with the Into the Breach Mod
Loader 2.9.5 or newer.


## Status: beta

Read this part before anything else.

This mod has been developed and used by one blind player on one machine. It
works there, through full campaigns: missions, island maps, the store, squad
and pilot selection, achievements, the final island. It has not been tried
by anyone else.

Where that matters most is screen geometry. A handful of things the game
draws as pictures rather than text, such as the deploy button, the coin
total, the Close buttons and the squad and pilot grids, can only be reached
by position, and those positions were measured on one screen.

2.13.22 to 2.13.31 fixed the biggest consequence of that. The game lays its interface
out at fixed pixel distances from the centre of its window, which is what
its own scripts/images.lua does in all 55 places it reads the screen size,
and the mod used to treat those distances as fractions of the window
instead. The two agree only when the game renders at the size the
measurements were taken at. They do not agree when Windows display scaling
differs: at 150 per cent on a 1920 by 1080 screen the game renders 1280
by 721,
at 125 per cent it renders 1536 by 865, and every button near an edge was
missed by tens of pixels. If you tried this mod before 2.13.22 and nothing
would activate, that is why, and your scaling is probably not 150 per cent.

2.13.31 finishes the job for the parts of the interface that are not
centred at all. Some of what the game draws is pinned to an edge of the
window instead: the top resource bar sits at the top whatever the window
is (its own box is Rect2D(0,0,750,50)), the mech screen is pinned to the
left, and the combat furniture hangs off the board box. At 1280 by 721,
which is the render every measurement here was taken on, a pinned point
and a centred one work out to the same number, so the difference could
not be seen until somebody ran the game at another scaling. That is why
reputation and cores read as nothing, why the Health stat read out the
Move tooltip, and why DONE TESTING would not leave the simulator.

What is still untested: aspect ratios other than 16 by 9, such as ultrawide
or 16 by 10; a window rather than fullscreen; and screens whose render
height is 1032 pixels or more, where both this mod and the Mod Loader know
the hangar shifts but neither has ever been able to measure by how much.

So please try it, and please report what does not work. A bug report with
your resolution AND your Windows display scaling in it is worth more than
any amount of further testing here.


## What you need

- Into the Breach 1.2.93, the Steam version.
- Into the Breach Mod Loader 2.9.5 or newer.
- Windows. The speech companion is PowerShell and Win32, so there is no
  Linux or macOS version.
- Optional: memedit, which ships with Mod Loader Extensions. The mod reads
  a few things through it that the game does not otherwise expose, namely
  how many uses a limited weapon has left and whether a mech has already
  moved. Without it those are simply not spoken, and nothing breaks.

Nothing else to install. The companion uses Windows' own OCR to read
numbers drawn as pictures, so there is no Tesseract to set up, and speech
goes through whichever screen reader you already use.


## Installing, the easy way

Unzip the download anywhere and press install.cmd.

That is all. It finds your copy of Into the Breach by asking Steam where
its libraries are, installs the Mod Loader and this mod and NVDA's
controller client, and says out loud what it is doing at each step. It
takes a few seconds.

If Windows asks you to allow it to make changes, answer yes. Into the
Breach usually lives in Program Files, which needs permission to write to.
The installer asks for that permission itself rather than failing part way
through.

If it cannot find the game it will ask you to type the folder. You can also
give it the folder straight away and skip the search. Open a Command Prompt
in the installer's folder and type:

    install.cmd "D:\Games\Into the Breach"

Everything the installer said is written to install.log beside it, so a
failed run is one file to send.


## Installing, by hand

If you would rather do it yourself, or the installer cannot find your game:

1. Install the Into the Breach Mod Loader. Extract its zip into the game's
   base directory, the folder that holds resources and scripts, letting it
   overwrite what it asks to. On Steam that folder is usually
   C:\Program Files (x86)\Steam\steamapps\common\Into the Breach

2. Put this mod's ITB_Speech folder into the Mod Loader's mods folder, so
   that you end up with

       ...\Into the Breach\mods\ITB_Speech\

   holding scripts, speak.ps1, run_hidden.vbs and start_speech.cmd.

   The folder name matters. The mod and the speech companion talk to each
   other through a file at mods\ITB_Speech\speech.txt, and that path is
   fixed in the mod's own code. A folder called ITB_Speech (1) or
   ITB_Speech-2.17.0 will load and then stay completely silent.

3. If you use NVDA, copy nvdaControllerClient.dll out of NVDA's own folder
   and into mods\ITB_Speech, beside speak.ps1. JAWS needs nothing. See
   Speech output below.

4. Start the game.

Nothing needs enabling in the Mod Loader's configuration screen, and you do
not need to change PowerShell's execution policy. The launcher sets what it
needs for its own process only.

To uninstall, run uninstall_modloader.bat in the game folder. It came with
the Mod Loader and restores the game to its unmodded state. Your profiles,
saves and the mods folder are left alone.


## First run

The very first start after installing loads no mods and says nothing at
all. That is normal and it is not a fault. The mod loader has to repack
the game's resources once and it can only do that while the game is
running, so the change takes effect on the next start. Start the game,
wait for it to open, quit, and start it again.

From the second start onwards, about a second and a half after the mods
finish loading you should hear:

    Into the Breach accessibility ready

Also on that first proper start, the mod loader shows two dialogs of its
own, titled New Mode - Debug Mode and News, each with OK and GOT IT,
DON'T TELL ME AGAIN. They sit on top of everything, including the profile
screen that opens behind them, so nothing else will respond until they are
dealt with. They are read out when they appear; use the arrows to pick a
button and Enter to press it. GOT IT, DON'T TELL ME AGAIN stops them
coming back.

If you hear nothing:

- Run start_speech.cmd from the ITB_Speech folder by hand. That starts the
  same companion in the same way; the mod only does it for you.
- Check whether mods\ITB_Speech\companion.log exists. It is written by the
  companion, so if the file is not there the companion never started.
- Press Shift and F7 in game for the last 40 lines of that log, read aloud,
  or F7 for a self-test.


## Speech output

Your own screen reader is used when it is there. Each line is offered to
three backends in turn and the first that answers speaks it:

1. JAWS, through its FreedomSci.JawsApi interface. Nothing to install or
   configure.
2. NVDA, through its controller client. This one needs a file; see below.
3. SAPI, the voice built into Windows, using whatever voice and rate you
   have set in Windows' speech settings.

So JAWS and NVDA users hear their own reader in their own voice, and
interruption works the way it does everywhere else. Anyone with neither
still gets working speech.

JAWS is retried every three seconds rather than written off, and that is
deliberate. The game will not start while JAWS is running, so the order
that works is: close JAWS, start the game, start JAWS again. The companion
is launched by the game, which means it always starts before JAWS exists.
It picks JAWS up as soon as it appears, and if JAWS later stops answering
it drops to the next backend and keeps retrying.

For NVDA, copy nvdaControllerClient.dll from NVDA's own folder into the
ITB_Speech folder. The installer does this for you.

Use the 32-bit build, even on 64-bit Windows. Into the Breach is a 32-bit
program, which you can see from the mod loader's own proxies: opengl32.dll,
lua5.1.dll, itb_io.dll and ftldat.dll are all x86, and a proxy DLL has to
match the process it is loaded into. The game is what launches the speech
companion, and a 32-bit program launching PowerShell by name gets the
32-bit PowerShell through WOW64 redirection. So the companion is 32-bit and
wants the 32-bit client.

Every file matching nvdaControllerClient*.dll in the folder is tried in
turn, so an extra one does no harm. companion.log names the one that
loaded, and says "PowerShell is 32-bit" so you can confirm it for yourself.

companion.log records which backend is speaking, so if you are not sure,
look for a line like "JAWS is now answering - speech switched to JAWS".


## The keys

The game keeps all of its own keys. Nothing here takes a key the game uses
for selecting mechs, for deploying units, for muting, or for weapons,
repair, undo, reset and end turn. On startup the mod reads your own
Settings.hotkeys and writes to the log any mod key that lands on one of
yours, so if you have rebound something your log will say so.

A rule that holds on every screen: the arrow keys move, Enter chooses, and
Escape goes back and is left to the game.

### Reading the board

| Key | What it says |
| --- | --- |
| Arrows | Move the cursor one tile |
| I | The tile under the cursor in full: unit, health, status, everything |
| B | A summary of the whole board |
| U | The mech that is selected now |
| E | Every enemy on the board |
| T | What is threatening you this turn |
| O | The mission and its objectives |
| N | Move to the next vek |
| L | Where you are in deployment |

### Reading the board, second layer

The game binds nothing to Ctrl, so the second layer lives there.

| Key | What it says |
| --- | --- |
| Ctrl + arrows | Move the cursor four tiles at a time |
| Ctrl + R | Read the cursor's row |
| Ctrl + C | Read the cursor's column |
| Ctrl + B | Jump to the next building |
| Ctrl + O | Jump to the next objective |
| Ctrl + H | Jump to the next hazard |
| Ctrl + S | Where vek will emerge, and whether a mech is blocking it |
| Ctrl + J | Jump to the next spawn point |
| Ctrl + N | Trains, pods and anything else the mission placed |
| Ctrl + T | The time pod |
| Ctrl + E | The environment and what it is about to do |
| Ctrl + F | Special tiles |
| Ctrl + G | Ground a mission has singled out |
| Ctrl + M | Select the next mech |
| Ctrl + P | Take command of whatever is on this tile |
| Ctrl + U | Your squad: reputation, cores, grid |
| Ctrl + A | The attack order, which vek strikes first |
| Ctrl + L | The distance from the cursor to the selected mech |

### Review buffers, during a fight

The same idea as on the island map: short lists, read one line at a time.
The keys for changing buffer are different here, because Ctrl with the
arrows already jumps the cursor.

| Key | What it does |
| --- | --- |
| Page Down, Page Up | Next and previous line of this buffer |
| End, Home | Next and previous buffer |
| Ctrl + Page Down, Ctrl + Page Up | Lines again, for while you are aiming, moving or landing |

There are six: Tile (the one under the cursor), Threats, Enemies, Your
units, Selected unit (with its weapons) and Mission. Moving the cursor goes
back to Tile; the others keep their place.

Enemies are in the order they attack, with the number Ctrl + A gives. Your
units say whether they have moved and whether their turn is over. When the
board changes, the list you are in is worked out again on the next press.

While a weapon is armed, a move is being chosen or mechs are being landed,
Page Down and Page Up step through the legal tiles, as they always have.

### Moving and shooting

The keys in the first group are the game's own and are passed straight
through; the mod only says what happened. The rest are the mod's.

| Key | What it does |
| --- | --- |
| A, S, D | Select the first, second and third mech |
| Z, X, C | Select mechs, the game's second set |
| F, G, H | Select a unit during deployment |
| 1 | Arm this mech's first weapon |
| 2 | Arm its second weapon |
| R | Repair |
| W | Arm the next weapon, or step to the next one while already aiming |
| V | Start a move with the cursor |
| P | Move to the tile under the cursor |
| Y | Fire at the tile under the cursor |
| Enter | The same as P while moving, and the same as Y while aiming |
| K | Cancel what you are doing |
| I | While aiming, describe the shot in full |

So a whole attack is: press 1 or 2 to arm the weapon, move the cursor with
the arrows, press I to hear exactly what the shot would do, then Enter or Y
to take it. Arrows also step through the weapon's legal targets once it is
armed, so you can hear each one in turn rather than hunting for them.

While a weapon is armed, I describes the shot in full: what it damages,
what it pushes, what it sets alight or freezes, what it changes the ground
to, what it puts on the board, and what the weapon itself does.

### The mech screen

Opened from the hangar or by pressing a mech's own button. The arrows walk
every slot on it and Enter presses whatever you are on. The slots are:

| Slot | What Enter does |
| --- | --- |
| Pilot | Opens pilot selection for this mech |
| Pilot power | Spends a power pip on the pilot's skill |
| Pilot skill 1, Pilot skill 2 | Reads the skill; these are not buttons |
| Reactor | Reads how much reactor power this mech has |
| Install | Puts a reactor core into this mech, which gives you a pip to spend |
| Undo | Takes that core back out and returns it |
| Health, Move | Read the current value |
| Health upgrade | Spends a pip on more health |
| Move upgrade | Spends a pip on more movement |
| Weapon 1, Weapon 2 | Moves that weapon into storage, freeing the slot |
| Weapon 1 power, Weapon 2 power | Spends a pip to power that weapon |
| Weapon 1 upgrade 1 and 2 | Spends a pip on that weapon's upgrade |
| Weapon 2 upgrade 1 and 2 | The same for the second weapon |
| Storage 1, Storage 2, Storage 3 | Fits that stored weapon into a free slot |
| Storage next page, previous page | More stored weapons |
| Test mech | Opens the test simulator |

How the three common jobs go:

To install an upgrade, you need a pip. Arrow to Install and press Enter,
which spends one reactor core and gives this mech a pip. Then arrow to the
thing you want it on, such as Health upgrade, Move upgrade, Weapon 1 power
or Weapon 1 upgrade 1, and press Enter. If you change your mind, Undo
returns the core.

To change a pilot, arrow to Pilot and press Enter. The game's pilot
selection opens, and the arrows and Enter work there too.

To change a weapon, arrow to the weapon you want rid of, Weapon 1 or
Weapon 2, and press Enter to move it into storage. Then arrow down to
Storage 1, 2 or 3, find the one you want with the arrows, and press Enter
to fit it. Storage next page and previous page reach the rest.

After any press the mod re-reads the screen and says what actually changed,
including when nothing did, so a press that did not take is not mistaken
for one that did.

### The hangar

The screen you start a run from. The arrows walk its buttons.

| Key | What it does |
| --- | --- |
| Arrows | Move through the buttons |
| Enter | Press the one under the cursor |
| Escape | Back; left to the game |

The stops are Start, your squad's description, Change Squad, the Time
Traveler's description, Change Time Traveler, the traveler's starting
mech, and Back.

Three stops read the squad's achievements, above Change Squad.

One stop reads which mech the Time Traveler flies, from the small framed
picture beside the pilot's portrait, and Enter on it changes that mech.
The mech is named, not just counted: the mod asks the game which of your
three mech pictures it drew in that box and reads that mech's own name,
so the stop says something like "Time Traveler's mech, Lightning Mech.
Enter to change it". After a press it looks again and says "Starting
mech is now Combat Mech." - or "No change. Still Combat Mech." if the
game left it alone. If the game draws a picture the mod cannot place,
the stop falls back to "Time Traveler's mech. Enter to change it" rather
than naming the wrong one.

The name comes from the game itself. While the hangar is on screen the
mod listens at the two doors the game uses as it draws: it asks each
mech for its artwork, and it asks each piece of artwork for its file. A
mech drawn in a small frame uses the icon variant of its artwork, which
the squad panel and the platform do not, so an icon asked for while the
hangar is up is the Time Traveler's box asking. Failing that, a mech
asked for more often than the others in one frame is the one drawn
twice, once on the platform and once in the box. Failing both, the stop
says nothing rather than guessing, and the log records everything the
hangar drew and asked for.

Those same calls stand in for the squad when the Mod Loader does not
know it. Its own list is only filled after the squad window has been
opened and closed, so on a New Game that goes straight to the hangar it
has nothing; the mechs the hangar is drawing are used instead, and only
when its list is empty.

The squad's three mechs are read out separately, in the squad
description, from the game's own words.

Two more appear only when the game draws them. Edit Squad appears after
you choose Custom Squad, and is how you pick that squad's mechs; without
it a custom squad stays empty. Randomize appears beside Change Time
Traveler and picks a traveler at random.

### Customize Squad

Opened by Edit Squad in the hangar, for a custom squad. Seventeen stops:
four class tabs, twelve mech slots in two rows of six, and Confirm.

| Key | What it does |
| --- | --- |
| Arrows | Move through the tabs, the slots and Confirm |
| Enter | Add the mech under the cursor to your squad |
| Delete | Take that mech back out |
| Escape | Back; left to the game |

Enter and Delete are the game's own two mouse buttons, which it states
across the top of that screen: left-click to add a mech, right-click to
remove one. You need three mechs before Confirm will do anything.

A mech the game will not give you is announced as locked before anything
else, because the game states that in the middle of a sentence and the
mech's own name comes last.

After every press you are told what it did. A mech the game refuses
reports "Locked, not added", so a press that could never work is never
mistaken for one that did.

A count of how many are chosen is given only when the game can be asked
for it. Its own on-screen line reads "You must select 3 Mechs to
Continue" and does not appear to count down, so it is not used as a
counter.

A slot the game draws nothing for reads as "nothing here" rather than
being given a name. The order the game lays its mechs out in is not
written down anywhere the mod can read, so it reports what is drawn and
guesses nothing.

The positions on this screen were measured from a screenshot and have not
yet been used in play. If a press lands on the wrong slot, send the log;
the line to look for says UNVERIFIED.

### The hotkeys screen

Options, then Edit Hotkeys. The arrows walk the twenty actions and the two
buttons under them. Each action is read with its label, the key it is on
now, and what it does, so you can hear the whole binding list without
changing anything.

| Key | What it does |
| --- | --- |
| Arrows | Move through the actions |
| Enter | Change the key for the action under the cursor |
| Escape | Back; left to the game |
| Home, End | First and last item |

After Enter the game waits for you to press the new key. The mod takes no
keys at all while it is waiting, so the key you press reaches the game, and
the action is read back afterwards with its new binding. Escape cancels.

Changing a key is the one part of this screen that is not yet confirmed
working. Reading it is read from the game's own tables and cannot be wrong,
but the rows are reached by position and nothing in the game says how tall
a row is, so the first attempt is worked out from the panel the game
reports and written to the log. If Enter lands on the wrong action, send
the log; the line to look for says UNVERIFIED.

### Every other screen

Squad selection, pilot selection, the store, the island map, achievements,
the options, the profile list and the rest all work the same way.

| Key | What it does |
| --- | --- |
| Arrows | Move through whatever is on this screen |
| Enter | Choose it |
| Escape | Back; left to the game |
| Home, End | First and last item |

Each item is read as you reach it, along with whatever the game draws for
it, such as a squad's description and price or a pilot's ability.

### Review buffers, everywhere outside a fight

A buffer is a short list about whatever you are on, or about the screen as
a whole, and it is read one line at a time. The idea comes from Say the
Spire.

| Key | What it does |
| --- | --- |
| Page Down, Page Up | Next and previous line of this buffer |
| Ctrl + Down, Ctrl + Up | The same, if your screen reader lets them through |
| Ctrl + Right, Ctrl + Left | Next and previous buffer |

The island map has four: Region (threat, each objective with what it pays, the
total, the borders), Available missions, CEO briefings, and Resources.
Moving to another region goes back to its Region buffer.

The mech screen has six: Mech (everything at a glance), Pilot, Reactor,
Weapon 1, Weapon 2 and Storage. You start in the one your stop belongs to:
standing on "Weapon 1, upgrade 2", Page Down reads weapon 1. The game's own
record does not move while this screen is open, so after you install or move
something the lines that depend on it say so, and say where to stand to hear
the new figure.

Every other screen has these, with the same keys. One with nothing in it is
left out.

| Buffer | What is in it |
| --- | --- |
| Item | What was said about the thing you are on, a sentence to a line |
| Message | The same, on a panel or a dialog with nothing to move through |
| Weapon | When that names a weapon: damage, range, power, upgrades |
| Mechs | Hangar, squad window, custom squad: each mech and its weapon |
| Achievements | On the achievements screen, those of the squad you are on |
| Unlocked pilots | In the pilot window, each with its ability |
| List | Everything the arrows can reach. In the shop, called On offer, with prices |
| Squad, as saved | Your three mechs: world map, shop, rewards, head office |
| Resources | On those same screens: reputation, cores, power |
| Screen | Every line of text the game is drawing |

In Options, Page Down and Page Up still move a slider while you are on one;
Ctrl + Page Down and Ctrl + Page Up read there. On a panel with no list, End
and Home change buffer too, as in a fight.

At either end the line is said again. Nothing here moves the pointer or
reads the screen.

JAWS has its own use for Ctrl + Up and Down, and the game may then get plain
arrows instead, which move the focus. Page Up and Page Down avoid
that. To have Ctrl + Up and Down as well, run `jaws_keys.cmd` from the
installer's folder. It adds one small key map that applies in Into the
Breach only, and `jaws_keys.cmd remove` takes it out.

### Anywhere

| Key | What it does |
| --- | --- |
| F1 | Say the last thing again |
| Shift + F1 | Forward through what has been said |
| Ctrl + F1 | Back through what has been said |
| F2 | Where you are and what is going on |
| F3 | Stop talking |
| F8 | The most recent window on screen |
| Shift + F8 | Everything on screen |
| Shift + F5 | Turn automatic reading of new text on or off |

### For reporting bugs

| Key | What it does |
| --- | --- |
| F4 | Read a diagnosis of the board |
| F5 | The islands and what is available |
| F6 | Your squad: reputation, cores, grid |
| F7 | A self-test |
| Shift + F7 | The last 40 lines of the companion log |
| F9 | Save a screenshot into the mod folder |
| Shift + F9 | Click wherever the pointer already is |
| F10 | What the interface scanner can see |
| Shift + F10 | What the button prober can see |
| Shift + F6 | Which stops the game places and which are still measured |
| Shift + F4 | On the mech screen: ask whether the game hands Lua a C++ mech object, and compare its bytes with the last press, so a change like installing a core names the bytes it wrote. Anywhere else: ask whether the island's region table is inside the game's own Game object, or behind a pointer it holds. Both are diagnostics: they read memory through memedit, write nothing, and the island one takes up to a minute |

### The language window

Options, then Select language. Up and down read the list of languages in
the order the game draws them, Enter chooses one, and Close is the last
row after the languages. Escape also closes the window.

The window is three columns of six. Up and down walk it down the first
column, then the second, then the third, which is the order the game
itself draws them in; left and right move a whole column at a time.

If the game is already in Arabic the window is laid out right to left,
and the mod follows it: the first entry is then in the rightmost column.
Up and down still read the languages in the same order, so picking
English from an Arabic interface works.


## Reporting a bug

What helps, in order:

1. What you heard, in your own words, and what you expected instead.
2. modloader.log. It lives in the game's own save folder, which on Steam is
   usually Documents\My Games\Into the Breach\modloader.log. It carries the
   mod's own running commentary and is almost always enough to find the
   cause.
3. Your resolution, and whether you play fullscreen or windowed. For
   anything that will not activate or reads the wrong thing on a menu, this
   is the first question.
4. A screenshot, if a screen reads wrongly. F9 saves one into the
   ITB_Speech folder.
5. companion.log from the ITB_Speech folder, if the problem is speech
   itself: nothing spoken, speech cut off, or a number read wrongly. Shift
   and F7 reads its last 40 lines aloud if you want to check first.

The log is written fresh each time the game starts, so take a copy before
restarting.


## Known limits

- One machine, one resolution. See Status above. This is the big one.
- The pilot selection grid is not aligned. The twenty boxes are read in the
  wrong order relative to what the game draws, so a pilot the game has not
  named is reported as locked without a name rather than guessed at. The
  Last Traveler box and every unlocked pilot are named correctly.
- The achievements Global tab is read less well than the Squads tab.
- Some screens are reached by position. If a button will not activate, that
  is why.
- The mod reports rather than decides. Where the game allows something, the
  mod does not refuse it; where the game refuses, the mod does not grant
  it. If the game will not let you do something, the mod tells you what the
  game said rather than working around it.


## Licence

Not yet chosen. Until one is added here, treat this as all rights reserved
and ask before redistributing.
