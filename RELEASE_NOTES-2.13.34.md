Screen-reader accessibility for Into the Breach 1.2.93 on Windows, built on
the Into the Breach Mod Loader.

Download ITB_Access_Installer-2.13.34.zip below, unzip it anywhere and press
install.cmd.

THE SHIELD BANNER IS SAID AGAIN. A shielded region's panel draws two banners
at once, and the mod was keeping only one of them. His 15:45 log, one region:

    15:45:17  claimed 5 panel id(s) for Region at the left, middle, lower,
              mission available
    15:45:23  text on screen: Mission_Easy=Defensive Shields Active! |
              Mission_Normal=Vek Threat Detected!
    15:46:25  ids Bonus_Simple_Kill_Five Mission_Normal Mission_Easy
              Bonus_Objetives_Title

Mission_Normal, Mission_Hard and Mission_Easy all rank the same, so which of
the two was kept came down to the order the table happened to be walked.
Either way the mod claimed all five ids so the screen reader would not repeat
them, and then said only "mission available" - so "Defensive Shields Active!"
was taken off the screen and never put back. The one time in that session the
mod did not claim the panel, the reader said it in full.

Every banner the panel drew is now kept beside the one that wins the ranking,
and read out with the region: "Region at the left, middle, lower, mission
available, Defensive Shields Active!". The verdict still comes from the winner
alone - two banners that both mean "there is a mission here" cannot disagree
about that.

AND MORE THAN ONE BANNER NO LONGER REFUSES THE 2.13.33 FALLBACK. That fallback
wanted exactly one banner on screen, on the grounds that two could not both
belong to one region. The same log says otherwise. It now accepts them when
they agree about what they mean, and still refuses when they do not, because
then one of them belongs to the region the cursor just left and there is no
telling which.

BANNER_MEANS moved up beside PANEL_BANNERS. The panel reader is a thousand
lines above where it used to be declared, and a local declared below is a nil
global above - the trap that has cost five bugs in this mod already.

banner_test now drives all three shipped blocks - the fallback, what it keeps,
and what the region is read out as: 27 suites.

WHAT IS NOT FIXED, AND WHY. "Rewards withheld" on a brand new island is the
same missing save as the region names. Reward amounts come from the mission,
the mission is found either from a Mission_..._Obj id on the panel or from
RegionData's region-to-mission mapping, and on a new island the panel drew
only generic bonus ids and RegionData holds no regions at all. The mod still
names the kinds it can see from the icons - "pays rewards of these kinds:
power grid, reputation" - and will not invent the numbers.

Beta: developed and used by one blind player on one machine. If something
will not activate, report your resolution AND your Windows display scaling,
and send modloader.log - and Shift+F11 on the screen that failed.
