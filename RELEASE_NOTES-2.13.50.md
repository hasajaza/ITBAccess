# ITB Access 2.13.50

One change: the save file is looked for at the OneDrive path and at the
plain one, not only at whichever the loader hands over.

His log said this fifteen times, and every region on the island map was
nameless with it:

    the save file is not used for names - there is no file at
    C:/Users/player/OneDrive/Documents/My Games/Into The Breach/
    profile_Alpha/saveData.lua, and reading it anyway gave:
    itb_io.lua:142: Failed to read file ... as string: callback error

Two different things produce that line and the log cannot tell them
apart:

1. The file is there and the loader's own reader will not open it.
   2.13.49 answered that one: plain Lua io is a second door onto the
   same file, and it is already how this mod reads companion.log.
2. The file is not there at all, because Windows moved Documents into
   OneDrive - or did not, and the game believes it did. Then there is
   nothing at the path the loader hands over, and the save is sitting at
   the same path with OneDrive added or taken out.

Rather than ask which, both are now tried. The loader's reader goes
first, as before; then plain Lua on that path; then plain Lua on the
same path with /OneDrive/Documents/ swapped for /Documents/, or the
reverse, with backslash paths handled the same way. Whichever one opens
is named in the log, so the next report says plainly where the saves
actually are. When none of them open, the list of paths tried is logged
once, which is more use than the same failure fifteen times.

Each read is in a pcall and runs the chunk in an environment of its own,
as modApi:loadIntoEnv does, so nothing in the save touches _G.

## Tests

tests/savepath_test.py, 12 checks, with the swap lifted out of the
shipped file and run: his own path first and unchanged, the OneDrive and
the plain form of it each producing the other, backslashes, a path with
neither left alone, no path losing the folder it is looking for, no path
gaining OneDrive twice, and the whole thing staying behind the loader's
own reader.

31 suites pass. 49 modules compile under Lua 5.1.
