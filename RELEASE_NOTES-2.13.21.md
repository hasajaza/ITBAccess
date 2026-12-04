Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.21.zip below, unzip it anywhere and press
install.cmd. It finds your copy of the game by asking Steam where its
libraries are, installs the Mod Loader, the mod and NVDA's controller
client, and says out loud what it is doing at each step. Speech goes through
JAWS or NVDA if you have them, and the Windows voice if you have neither.
Numbers the game draws as pictures are read with Windows' own OCR, so there
is nothing further to download.

In this build:

- The installer settles force_opengl_1 in the game's own settings.lua.
  Without that setting the Mod Loader never loads a single mod, and the only
  way out is a Restart Required box that cannot be reached by keyboard.
- The installer speaks through NVDA instead of talking over it in the
  Windows voice.
- Its advice about the first launch is a warning rather than a promise: the
  repack usually finishes inside the same launch.
- The hangar names your squad from the mechs the game draws, so it is right
  even when the Mod Loader does not know the squad yet.

Beta: developed and used by one blind player on one machine at 1920 by 1080.
It works there through full campaigns and has not been tried by anyone else.
The weak point is screen geometry - the few things that can only be reached
by position were measured at that resolution and are scaled to whatever size
the game runs at. If something will not activate or reads the wrong thing,
report your screen resolution and send modloader.log.

The README in the repository has the full key list, how speech output works,
known limits, and what to send with a bug report.
