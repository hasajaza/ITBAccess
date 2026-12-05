Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.30.zip below, unzip it anywhere and press
install.cmd.

THE LANGUAGE WINDOW'S ARROWS WORK. 2.13.29 could read the window and press a
row, but up and down read out the main menu instead - Continue, New Game,
and so on, over a window the main menu was not even on.

The cause was a key name that does not exist. The Mod Loader's keycode table
(sdlext/keycode_lookup.lua:183) is

    t.ARROW_DOWN = 0x40000051
    t.ARROW_UP   = 0x40000052

with no UP and no DOWN at all, and the new module compared the key against
SDLKeycodes.UP. That is nil, so the comparison was never true, the hook took
nothing, and the key fell through to the next hook in the chain - the main
menu's, which is registered after it. Nothing fails loudly when this
happens: the module loads, installs, announces itself and looks healthy, and
only the keys do nothing.

Every other screen in the mod had it right. keyname_test now checks every
SDLKeycodes name in all 48 modules against the loader's own table, so a name
cannot be invented again. The same trap was already written up inside
mapprobe.lua, which builds its key table a pair at a time precisely because
"a field this install does not have is nil".

The language window's own test was part of the problem and has been fixed
too: it stubbed SDLKeycodes with the invented names and so tested them
against themselves. It now drives the real key hook with the loader's real
values.

Also in this build: left and right move a whole column in that window, since
it is a three by six grid rather than a list, and Home and End work as they
do everywhere else. And the main menu now stands aside for the language
window - while that window is up the game stops drawing Options_Title, so
nothing else was holding the main menu back.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
