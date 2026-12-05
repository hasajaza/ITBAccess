Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.31.zip below, unzip it anywhere and press
install.cmd.

IN ARABIC THE LANGUAGE GRID IS MIRRORED, AND NOW THE MOD FOLLOWS IT.

Four languages were chosen in the last test session. Three landed and one
did not, and the one that missed is the one that matters most - it is how a
player gets stuck in a language they cannot read:

    French  -> Francais   worked
    French  -> Arabic     worked
    Arabic  -> English    gave KOREAN
    Korean  -> English    worked

English is the first row the game draws and Korean the thirteenth. They are
not neighbours in any list, but they are the same row of column one and
column three. So a right-to-left interface fills its columns from the right,
and the mod was clicking the leftmost column expecting the first entry.
Only the press made from Arabic missed, and it missed by exactly a mirrored
column.

Arabic is the one right-to-left language the game has, and it is recognised
from the text the game is drawing rather than from a language number: the
Mod Loader's own table stops at the original ten and answers "English" for
Arabic, and Settings.language is a raw index whose newer values are written
down nowhere. The window's title is drawn in the current language, and
Arabic letters are U+0600 to U+06FF - 0xD8 to 0xDB in UTF-8. That is a
property of the script, not of a build.

THE CHECK AFTER A PRESS WAITS, AND CHECKS THE RIGHT THING. Choosing a
language makes the game reload its whole interface, which took 2.5 seconds
in that session while the mod gave up at 1.2 and said "the window is still
open". It now waits the way the main menu's check does, and it reads
Settings.language before and after: it cannot say which language the game
now is, but it can say whether the setting moved at all - the difference
between a press that did nothing and one that did something.

Not the mod: the Mod Loader throws "bad argument #1 to '__ipairs'" from its
own onSettingsChanged handler every time the language changes, and reloads
the mods. The mod refuses that second load rather than installing every hook
twice, which the log shows it doing.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
