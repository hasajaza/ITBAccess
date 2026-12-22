# ITB Access 2.13.52

Companion 1.35.0.

## Fullscreen: you were right, and it is not the game's figure

    "I think you have a problem with full screen it's giving me on when
     it's really off and off when its full screen"

Settings.fullscreen is the mod loader's own copy, not the game's. Its
F11 handler, in modui/root.lua, with its own comment:

    if keycode == Settings.hotkeys[HOTKEY.TOGGLE_FULLSCREEN] then
        local oldSettings = copy_table(Settings)
        Settings.fullscreen = 1 - Settings.fullscreen
        -- Game doesn't update settings.lua with new fullscreen status...
        -- Only writes to the file once the options menu is dismissed.
        modApi.events.onSettingsChanged:dispatch(oldSettings, Settings)

So F11 flips the loader's copy as the key goes past, before the game has
done anything, and the game writes the real value only when the options
menu is dismissed. Flip a stale copy once and every reading after it is
inverted, and stays inverted. The 20:02 session is three F11 presses in
seven seconds with no options menu open at all - the menu was not opened
until 20:02:31.

The window cannot be stale. Full screen here is a borderless window the
size of the display, so companion 1.35.0 answers a new question by
comparing the game's client area against the monitor it sits on. His own
geometry, same session, is what the comparison is tested against:

    20:02:12  client(1920x1201) origin(0,0)     -> full screen
    20:02:24  client(1600x900)  origin(160,90)  -> not
    20:14:10  client(1920x1201) origin(0,0)     -> full screen again

The saved figure is still spoken at once, because it is what the press
was for and it is usually right. The window is asked straight after, and
if the two disagree the mod says "Correction, fullscreen is off" and
logs both. An older companion that cannot answer changes nothing.

## A toggle check that was unable to fail

verifyToggle re-reads the setting 700 ms after a press, but it read it
through stateWords, which consults the pending table first - and
flipPending has just written the predicted value there. So it compared
the prediction with the state before the press, which always differ, and
confirmed the prediction out loud whatever the game had done. A click
that missed the box was announced as a successful toggle, twice. The
prediction is now set aside for the length of that read, so what comes
back is the game's own figure, and a disagreement is logged with the
game believed.

## Also in this session

The population box read for the first time:

    OCR: ink 33-165, icon ends 59, digits from 79, strip 91 of 184, 1 cop(ies)
    OCR: glyph 15x27 is '1'  /  17x27 is '5'  /  19x27 is '0'  /  19x27 is '0'
    OCR: read '1500'

That is 2.13.49 working on the box that had never answered once.

And the black capture is settled by the same geometry: every reading
succeeded while the game was windowed at 1600x900, and the whole of the
previous session was black at 1920x1201. Full screen in this game is a
borderless window the size of the display, which Windows 11 presents
past the desktop, so a desktop capture of it is black.

## Tests

tests/fullscreen_test.py, 22 checks: the comparison against his own two
geometries and against a maximised window, a second monitor, an exact
fit and a missing window; the mod taking only yes or no as an answer;
the saved figure still spoken first and the correction only on
disagreement; and the verification with its prediction set aside, run in
Lua both ways.

33 suites pass. 49 modules compile under Lua 5.1.
