Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.22.zip below, unzip it anywhere and press
install.cmd. It finds your copy of the game by asking Steam where its
libraries are, installs the Mod Loader, the mod and NVDA's controller
client, and says out loud what it is doing at each step.

If you tried 2.13.21 and nothing on any screen would activate, this is the
build to try. The mod was placing its clicks as fractions of the game's
window, and the game lays its interface out at fixed pixel distances from
the centre of that window - all 55 screen-size terms in the game's own
scripts/images.lua are the centre plus or minus a constant, with no
proportional term anywhere in the file. The two only agree when the game
renders at the size the mod's positions were measured at, which happens at
150 per cent Windows display scaling and nowhere else. At 125 per cent the
game renders 1536 by 865 instead of 1280 by 721 and every button near an
edge was missed by tens of pixels.

So this is one fix in one function, and every screen goes through it. At
150 per cent nothing moves by more than a pixel; at any other scaling the
clicks land where the buttons are.

Also in this build: the board's colour reads use the exact inverse of that
conversion, so they stay on the tile at any render size, and there is a new
test suite that holds the conversion to the points his own logs prove -
Start, Change Squad, Confirm, the Time Traveler's picture - at four render
sizes at once.

Beta: developed and used by one blind player on one machine. Still untested
are aspect ratios other than 16 by 9, playing windowed, and render heights
of 1032 pixels or more. If something will not activate, report your
resolution AND your Windows display scaling, and send modloader.log.
