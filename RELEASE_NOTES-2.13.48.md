# ITB Access 2.13.48

For the new laptop: a 1920 x 1200 panel at 125 per cent, which the game
renders at 1536 x 961. That is the first 16:10 window this mod has seen,
and the main menu was unusable on it.

## The main menu, placed by the mod loader's own source

His 21:19 log, each of these twice:

    21:19:23  Continue, resume your game aimed at (301,354) of 1536x961
    21:19:23  window [NewGame_Confirm_Title] shown
    21:19:38  (the same again)

    21:19:53  Options aimed at (301,459) of 1536x961
    21:19:54  text burst of 65 strings: A game from: | SUBSET GAMES | ...

Continue started a new game. Options opened the Credits. Every click
landed exactly one row low.

The five rows were measured on a 1920 x 1080 screenshot and converted
through the centre anchor, so their y moves half a pixel for every pixel
the window grows. The game's menu does not move with the window at all
above a threshold. The mod loader says so in its own source, and it is
the loader's overlay that catches these very clicks, so its rect has to
match the game's to the pixel - modui/mainmenu.lua:

    local yOffset = 0
    if ScreenSizeX() < 1500 or ScreenSizeY() < 800 then
        yOffset = -75
    end
    btnContinue:pospx(0, yOffset + 285)
    btnNewGame:pospx(0, yOffset + 285 + 40 + 10)

The buttons are 345 wide and 40 tall at x 0, so the row centres are
x 172, y yOffset + 305, one every 50. A seventy-five pixel step at a
threshold is not something any anchor or proportional conversion can
produce, which is why this screen was wrong on a window the measurement
had never seen.

Checked against every render size the logs hold - the law, then what the
game actually did:

| render | base | the law says | his click | the game did |
| --- | --- | --- | --- | --- |
| 1280 x 721 | -75 | Continue 230 | 234 | resumed the game, three sessions |
| 1536 x 865 | 0 | New Game 355 | 359 | raised the New Game confirm |
| 1536 x 961 | 0 | New Game 355 | 354 | raised it again, aimed as Continue |
| 1536 x 961 | 0 | Credits 455 | 459 | opened the Credits, aimed as Options |

The last two are what proves the 50-pixel pitch holds out to the fourth
row, which the loader itself only models as far as the second.

The four stops below these keep the bottom anchor from 2.13.28.

## F11 was the game's key all along

    21:18:59  the game has 20 key(s) bound: ... 1073741892=TOGGLE_FULLSCREEN
    21:18:59  no plain mod key collides with one of them
    21:21:04  ITB Options: saved Fullscreen off
    21:21:04  ITB Key: 1073741892
    21:21:06  ITB Options: saved Fullscreen on

1073741892 is F11, which the mod used for the screen-text toggle. Every
press of it also flipped the game in and out of full screen, and
returning true from the mod's handler does not stop that. The clash check
swept the mod's letters and nothing else, so it cleared the key in the
same log that listed it.

That one matters beyond the annoyance: a game in full screen is a game
whose pixels a desktop screen capture comes back black for, which is what
2.13.47 is about - the top bar and the reactor pips stop reading and
nothing says why. One stray F11 could do that for a whole session.

- Shift + F5 now turns automatic reading of new text on or off (was F11).
- Shift + F6 now reports which stops the game places (was Shift + F11).
- The clash check covers F1 to F10 as well as the letters, so a log would
  name this itself.

## Tests

mainmenu_test.py rewritten around the loader's law: every row on the
loader's own rect at 1280x721, 1536x865, 1536x961 and 1920x1081, the
pitch, the threshold step, and each of the four clicks above against the
row the law names - with the old centred answer shown to land in the
wrong row, so the suite cannot pass with the bug back in.

keyclash_test.py gained the function keys, including that the mod no
longer claims F11 and that a function key it does claim is still named
when the game takes it.

29 suites pass. 49 modules compile under Lua 5.1.
