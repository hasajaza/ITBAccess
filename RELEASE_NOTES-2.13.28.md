Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.28.zip below, unzip it anywhere and press
install.cmd.

Two faults from a 125 per cent session, and a probe that now tells the truth.

PRESSING PROFILE OPENED MOD CONTENT. The main menu holds two anchors at
once. The five rows - Continue, New Game, Options, Credits, Quit - are
centred in the window, and that is proved: on a 1536x865 render the click at
(301,359) raised "You currently have a game in progress". The four below
them are pinned to the BOTTOM edge, and the Mod Loader's own source says so:

    local btn = MainMenuButton("short"):pospx(0, ScreenSizeY() - 186)

with "short" being 345 by 40. On an 865-tall render that button covers
x 0 to 345, y 679 to 719, and the Profile click at (301,681) was two pixels
inside it. Three presses, three Mod Content windows. Mod Content, Profile,
Achievements and Statistics now keep their measured distance from the bottom
left corner, and Mod Content is aimed from the loader's own rect rather than
from any measurement. The five rows above are untouched.

THE LANGUAGE WINDOW IS READ. It had no module at all: the window opened, all
eighteen of its strings reached the mod, and nothing was said - while the
options reader underneath kept the arrows, because Options_Title stays up
behind the modal. Up and down now read the languages in the order the game
draws them, taken from the game rather than from a list here that could go
stale. The rows cannot be pressed yet and Enter says so: the game draws this
window without declaring where anything in it is, and a position the game
never gave up is not one to invent. Shift+F9 clicks at your screen reader's
cursor, which works today, and F9 saves the screenshot it would take to
measure the window properly.

SHIFT+F11 NOW REPORTS THE SCREEN YOU ARE ON. The first version reported all
eleven registered screens on every press - 1453 log lines for six presses -
and two of its numbers were fiction: the island map's mech rows were
reported through the centre anchor while that screen aims them at the game's
own tab rect, and all ten of the hangar's stops came out as "measured (0,0)"
because the hangar keeps keys rather than measurements. Each screen now says
whether it is up and how it aims, and a stop with no point of its own is
named as such instead of being given one.

Confirmed working in that session, from 2.13.27: reputation and cores read
from their own icons (anchored to icon_stars.png at (366,13) and
icon_cores.png at (506,14)), and grid defence straight from the game's
GetResist.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
