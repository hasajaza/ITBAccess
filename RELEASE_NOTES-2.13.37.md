Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.37.zip below, unzip it anywhere and press
install.cmd.

THE MEMORY PROBE NOW CHECKS ITSELF FIRST. His question, and it is the right
one: "how can we check if your method is right? can we do the same in a part
that memedit works and test it to be sure that your method is working?"

"Found nothing" means nothing at all until the method has been shown to find
something that IS there. So before it looks for the regions, the probe now
checks itself against a fact it did not invent.

Grid defence is that fact. memedit's own stored calibration for this version
says

    ["game"] = { ["Resist"] = { 49524, 2, 0 } }

- grid defence sits 49524 bytes into the Game object - and the game answers
the same number through Game:GetResist(), which this mod already speaks on
the island map. Three checks, in order:

  1. memedit's file says which offset to look at, so no number is hardcoded
     and this keeps working on another version of the game
  2. the four bytes at that offset, taken from the very block the probe just
     read, must equal what GetResist says
  3. the whole-object search for that number must find it at that offset,
     among wherever else it sits

If all three hold, the log says CONTROL PASSED and the region answer is worth
something. If any fails, the log says CONTROL FAILED and every sentence after
it is marked as proving nothing.

WHY THIS WAS NEEDED. The 17:15 log reported ten state hits once and none
three times. All ten resolved to the same single byte - 0x2d789088 plus 661,
0x2d789094 plus 649 and 0x2d789058 plus 709 are all 0x2d78931D - so it was
one accidental match seen through ten pointers, and it was gone twenty-five
seconds later. A search that compares sixty million combinations against
eight small numbers will do that. The control is what tells the difference
between that and a finding.

ALSO FIXED: the probe counted the names it found in blocks behind pointers as
zero, so earlier runs said "0 name(s) pointed at" on the line below three
lines naming them. It changed no conclusion, but it was wrong.

memprobe_test drives the control too - it passes, it fails, it cannot run,
and the offset lies past the block: 27 suites.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
