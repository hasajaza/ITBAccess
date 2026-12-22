"""Whether the game is full screen, asked of the window instead of a setting.

    "I think you have a problem with full screen it's giving me on when
     it's really off and off when its full screen"

He is right that the figure cannot be trusted, and it is not the game's
figure. The mod loader keeps Settings.fullscreen itself, in
modui/root.lua, and its own comment says why:

    if keycode == Settings.hotkeys[HOTKEY.TOGGLE_FULLSCREEN] then
        local oldSettings = copy_table(Settings)
        Settings.fullscreen = 1 - Settings.fullscreen
        -- Game doesn't update settings.lua with new fullscreen status...
        -- Only writes to the file once the options menu is dismissed.
        modApi.events.onSettingsChanged:dispatch(oldSettings, Settings)

So F11 flips the loader's own copy as the key goes past, before the game
has done anything, and the game writes the real value only when the
options menu is dismissed. Flip a stale copy once and every reading
after it is inverted and stays inverted. His 20:02 session is three F11
presses in seven seconds with no options menu open:

    20:02:15  ITB Options: saved Fullscreen off
    20:02:15  ITB Key: 1073741892
    20:02:20  ITB Options: saved Fullscreen on
    20:02:20  ITB Key: 1073741892
    20:02:22  ITB Options: saved Fullscreen off
    20:02:22  ITB Key: 1073741892

The window cannot be stale, and the companion's own geometry from that
same session is the proof of what full screen looks like here:

    20:02:12  client(1920x1201) origin(0,0)      - full screen
    20:02:24  client(1600x900)  origin(160,90)   - not
    20:14:10  client(1920x1201) origin(0,0)      - full screen again

and the screen capture is black in the first and works in the second.
"""

import os
import re

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "work", "ITB_Speech")
with open(os.path.join(ROOT, "speak.ps1"), encoding="utf-8") as h:
    speak = h.read()
with open(os.path.join(ROOT, "scripts", "options.lua"), encoding="utf-8") as h:
    options = h.read()
with open(os.path.join(ROOT, "scripts", "init.lua"), encoding="utf-8") as h:
    init = h.read()

FAILED = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        FAILED.append(label)
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


# ----------------------------------------------------------------------
print("fullscreen_test: what the companion calls full screen")

COVERS = speak[speak.index("function DoFullscreenCheck()"):]
COVERS = COVERS[:COVERS.index("\n}\n")]

check("the window is found through the running game, not a setting",
      "$w = GetWindowInfo" in COVERS)
check("...and measured against the monitor it is sitting on",
      "[System.Windows.Forms.Screen]::FromPoint($pt).Bounds" in COVERS,
      "a second screen must not decide the first one's answer")
check("a missing window answers unknown rather than guessing",
      "FULLSCREEN: unknown - the game window could not be found" in COVERS)
check("the whole check is in a try",
      COVERS.index("try {") < COVERS.index("GetWindowInfo"))
check("the figures are written out, so the answer can be checked",
      "on a $($mon.Width)x$($mon.Height) screen" in COVERS)
check("the companion takes the question on a verb of its own",
      "'f'     { DoFullscreenCheck }" in speak)


def covers(ox, oy, w, h, mx, my, mw, mh):
    """The shipped comparison, over his own measurements."""
    return (ox <= mx and oy <= my
            and ox + w >= mx + mw and oy + h >= my + mh)


# Straight out of his companion log, both states, same session.
check("1920x1201 at 0,0 on a 1920x1200 screen is full screen",
      covers(0, 0, 1920, 1201, 0, 0, 1920, 1200) is True)
check("1600x900 at 160,90 on the same screen is not",
      covers(160, 90, 1600, 900, 0, 0, 1920, 1200) is False)
check("a window exactly the size of the screen counts",
      covers(0, 0, 1920, 1200, 0, 0, 1920, 1200) is True,
      "the comparison has to be at least, not more than")
check("a maximised window under a taskbar does not",
      covers(0, 0, 1920, 1152, 0, 0, 1920, 1200) is False)
check("full screen on a second monitor counts there",
      covers(1920, 0, 2560, 1440, 1920, 0, 2560, 1440) is True)

# ----------------------------------------------------------------------
print()
print("fullscreen_test: the mod asks, and believes the answer")

ASK = init[init.index("function ITBSpeech.askFullscreen(onDone)"):]
ASK = ASK[:ASK.index("\nend\n")]
check("yes and no are the only answers taken as an answer",
      'if word == "yes"' in ASK and 'elseif word == "no"' in ASK
      and "pcall(onDone, nil)" in ASK,
      "unknown must reach the caller as nil, not as false")
check("it waits for a line that was not there before",
      "now ~= before" in ASK)
check("...and gives up rather than waiting forever",
      "tries < 8" in ASK and "did not say whether the game is" in init)

check("the saved figure is still said at once",
      options.index('ITBSpeech.say("Saved: "')
      < options.index("ITBSpeech.askFullscreen(function(isOn)"),
      "it is what the player pressed for and it is usually right")
check("the window is asked only about the fullscreen row",
      'if it.key == "fullscreen" then fullWord = words end' in options)
check("a correction is spoken only when the two disagree",
      re.search(r'if truth ~= said then\s*\n\s*ITBSpeech\.sayf\("Correction, '
                r'fullscreen is %s", truth\)', options) is not None)
# Lua splits a long literal across lines; join them so the sentence can
# be checked as it will be written.
joined = re.sub(r'"\s*\.\.\s*\n?\s*"', "", options)
check("...and both figures are logged either way",
      "the setting says %s and the window says %s" in joined)
check("an older companion that cannot answer changes nothing",
      "ITBSpeech.askFullscreen ~= nil" in options
      and "if isOn == nil then return end" in options)

# ----------------------------------------------------------------------
print()
print("fullscreen_test: a toggle check that can fail")

VERIFY = options[options.index("local function verifyToggle(item, before)"):]
VERIFY = VERIFY[:VERIFY.index("\nend\n")]
check("the prediction is set aside before the game is read",
      VERIFY.index("pending[item.name] = nil")
      < VERIFY.index("local after = stateWords(item)"),
      "stateWords reads pending first, so the check used to confirm its "
      "own guess whatever the game had done")
check("...and put back when the game has nothing to say",
      "pending[item.name] = held" in VERIFY)
check("a disagreement is logged, with the game believed",
      "so the game is believed" in VERIFY)
check("the inverted ticks are still inverted when comparing",
      "if item.invert then predicted = not predicted end" in VERIFY)

# The Lua runs, which is the point of lifting it.
L = lua51.LuaRuntime(unpack_returned_tuples=True)
L.execute("""
    pending = {}
    FRESH = { fullscreen = 0 }
    ITEM = { name = "Fullscreen", kind = "check", key = "fullscreen" }
    function rawValue(it) return FRESH[it.key] end
    function stateWords(it)
        local v = pending[it.name]
        if v == nil then v = rawValue(it) end
        if v == nil then return nil end
        local on
        if type(v) == "boolean" then on = v else on = (tonumber(v) or 0) ~= 0 end
        if it.invert then on = not on end
        return on and "on" or "off"
    end
""")
L.execute("pending['Fullscreen'] = 1")
check("with the prediction in place the old check reads 'on'",
      L.eval("stateWords(ITEM)") == "on",
      "which is why it could never contradict itself")
L.execute("pending['Fullscreen'] = nil")
check("with it set aside it reads the game's own 'off'",
      L.eval("stateWords(ITEM)") == "off")

print()
if FAILED:
    print("fullscreen_test: %d FAILED" % len(FAILED))
    for f in FAILED:
        print("   - %s" % f)
    raise SystemExit(1)
print("fullscreen_test: ok")
