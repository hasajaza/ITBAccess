Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.29.zip below, unzip it anywhere and press
install.cmd.

THE LANGUAGE WINDOW CAN BE USED. 2.13.28 could read the list but not press
a row, because the game declares nothing about this window. The Shift+F10
probe showed what its registry does hold:

    English  rect=(668,218) 200x40      Korean   rect=(668,594) 200x40
    French   rect=(668,312) 200x40      Swedish  rect=(668,594) 200x40
    German   rect=(668,359) 200x40      Thai     rect=(668,594) 200x40
    ...                                 Turkish  rect=(668,594) 200x40

one column at x 668, with eleven of the seventeen on the same spot. That is
the pause menu's own language list, not this window, and following it would
have put nearly every click on the wrong row.

So this one is measured, from the screenshot, and measured by finding the
button borders by colour rather than by eye: three columns and six rows,
600, 960 and 1320 across, 323 and 90 apart down. The window's middle works
out to render (767.6, 432.5) on a screen whose centre is (768, 432.5), so it
is centred and the ordinary conversion carries it to any resolution.

Up and down read the languages in the order the game draws them - down the
first column, then the second, then the third, which is what the screenshot
shows - Enter chooses one, and Close is the last row after them.

THE LAST PROFILE COULD NEVER BE DELETED FROM THE MOD'S LIST. After deleting
a profile, Create New Profile moves up into the first row, and the mod went
on offering three stops for a profile that was gone - so Create was clicked
one row below itself and the row the mod still called "Profile Alpha" was
the thing that worked.

The mod narrows the profile folders on disk to the names actually drawn on
screen, because the game does not delete a profile's folder. When nothing is
drawn it fell back to the last answer, since at the instant the window opens
nothing has been painted yet. "Nothing drawn" also means "there are no
profiles", and the two were not told apart. Button_Profile is the window's
own Create New Profile caption, so once that is on screen the window has
drawn its contents and a missing name is gone rather than late.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
