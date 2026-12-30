# Building ITB Access 3

## Folders

- mod/ITB_Access: the mod as it goes into the game. scripts holds the Lua modules, native the three libraries, licenses their licences.
- native: C source of the helper library itb_access.dll and the build script.
- third_party: Universal Speech, unchanged source, the NVDA controller client of NV Access, and the archive of ITB-ModLoader for players who have no mod loader yet.
- installer: install.cmd, remove.cmd and check_start.cmd with their scripts.
- docs: this file, the key list and a description of the inner workings.

## Build

On Debian or Ubuntu:

    apt-get install gcc-mingw-w64-i686 zip
    ./native/build.sh
    ./package.sh

build.sh compiles itb_access.dll and UniversalSpeech.dll for 32-bit Windows and puts them into the mod. The version of the library is in native/version.h; F7 says it. scene.c and matrix.c run inside the drawing functions of the game and are compiled without SSE, so that they leave the registers alone that the game is using at that moment. package.sh writes the archive for players to dist. The Lua files need no build. Everything is 32-bit because the game is.

nvdaControllerClient.dll is the official file of NV Access from the controller client package of NVDA 2026.2, folder x86. It is not built here.

## Changing something

Close the game, build, copy mod/ITB_Access over mods\ITB_Access in the folder of the game and start it again. Alt+F7 writes what the mod sees on the present screen into its log.

## A new version of the game

The helper knows the program by the time stamp and size in its header, and refuses to touch any other. The addresses are in native/game_1_2_93.h and, in mod/ITB_Access/scripts/itb_access, in game.lua, campaign.lua, workshop.lua, popups.lua, board.lua, tell.lua, aim.lua, maps.lua, screens/tips.lua and screens/profiles.lua. In battles the layout of a tile, a unit, a weapon and a step of an attack stands at the top of board.lua, with a name for each value.
