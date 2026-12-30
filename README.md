# ITB Access

This branch keeps the old version 2. It is no longer developed. The present
version is on the main page: https://github.com/hasajaza/ITBAccess

A screen-reader accessibility mod for **Into the Breach**, built on the Into
the Breach Mod Loader. It speaks the board, the menus and every screen the
game draws, and gives a keyboard interface for playing the whole game
without sight.

For Into the Breach 1.2.93 on Windows, with the Into the Breach Mod Loader
2.9.5 or newer. Current version: 2.17.0.

## Installing

Download **[ITB_Access_Installer-2.17.0.zip](https://github.com/hasajaza/ITBAccess/raw/version-2/ITB_Access_Installer-2.17.0.zip)**,
unzip it anywhere, and press `install.cmd`. It finds
your copy of the game by asking Steam where its libraries are, installs the
Mod Loader, this mod and NVDA's controller client, and says out loud what it
is doing at each step.

Speech goes through whichever screen reader you already use. JAWS needs
nothing installed; NVDA's controller client is put in place for you; if you
use neither, the Windows voice is used. Numbers the game draws as pictures
are read with Windows' own OCR, so there is nothing further to download.

`installer/INSTALL.txt` has the same in more detail, including what to do if
the installer cannot find the game.

## Status: beta

This has been developed and used by one blind player on one machine, through
full campaigns. It has not been tried by anyone else.

Where that matters most is screen geometry: a handful of things the game
draws as pictures rather than text can only be reached by position, and
those positions were measured at 1920 by 1080 and are scaled to whatever
size the game is running at. If something will not activate, your resolution
is the first thing to report.

## What is in here

    work/ITB_Speech     the mod itself: 53 Lua modules and the speech
                        companion. Its README is the full documentation -
                        every key, how speech output works, known limits,
                        and what to send with a bug report
    installer           the one-step installer, the Mod Loader zip it
                        installs, and NVDA's controller client
    tests               39 suites, run with python3 and lupa. compile_test
                        loads every module under Lua 5.1; the others drive
                        the modules against the shapes of real game data
    bump.sh             moves the version stamps

## Reporting a problem

Open an issue with: what you were doing, what you heard, your screen
resolution, and `modloader.log` from the game's save folder. `companion.log`
from the mod folder helps for anything to do with speech, clicks or OCR. The
Reporting a bug section of the mod's own README says where those files are.

## Credits and terms

The mod is written by Hassan (@hasajaza). The installer carries two other
projects' files so that one keypress is enough to get playing:

- the [Into the Breach Mod Loader](https://github.com/itb-community/ITB-ModLoader)
- NVDA's controller client, from [NV Access](https://www.nvaccess.org)

Both belong to their own authors and keep their own terms.

No licence has been chosen for this mod yet. Until one is added, treat it as
all rights reserved and ask before redistributing.
