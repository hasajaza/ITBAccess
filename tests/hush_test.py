#!/usr/bin/env python3
"""
2.11.95: the automatic reader must be silent while another module reads a
panel it raised itself.

    "each squad is read 2 times"
    "the squads are still read 2 times"

and on the achievements screen, where every line the mod speaks is
numbered and these were not:

    1 of 18. Rift Walkers, 2 of 3 done
    Ramming Speed. Kill an enemy 5 or more tiles away with a Dash Punch
    1 of 3. Watery Grave ... done. 2 of 3 ... 3 of 3 ... done
    Watery Grave. Drown 3 enemies in water in a single battle
    1 of 3. Drown 3 enemies in water in a single battle. Watery Grave

2.11.93 tried to fix this by claiming the ids with ownPanel after reading
them. That cannot work: a burst flushes 0.25 s after the game draws, the
squad read happens 500 ms after the hover and the achievements read 1400 ms
after it, so the reader had always spoken first.

This suite pins the gate that does work, and - the part that matters - pins
it being set BEFORE the hover. A hush written after the hover would pass
every behavioural check here and still be a quarter-second too late in the
game, which is the exact mistake 2.11.93 made with the claim.
"""
import os
import re
import sys

import lupa.lua51 as lua51

SCRIPTS = os.path.join(os.path.dirname(__file__), "..", "work",
                       "ITB_Speech", "scripts")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


def load_screentext():
    """The real module, with only the two globals it calls out to stubbed."""
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    runtime.execute("""
        spoken = {}
        function LOGF(...) end
        ITBSpeech = {
            say = function(text, interrupt)
                spoken[#spoken + 1] = tostring(text)
            end,
        }
        ITBSpeech.sayf = function(fmt, ...) ITBSpeech.say(fmt) end
    """)
    with open(os.path.join(SCRIPTS, "screentext.lua"), encoding="utf-8") as h:
        runtime.execute(h.read())
    return runtime


def feed_burst(runtime):
    """One tooltip's worth of new text, flushed on the next frame.

    os.clock is CPU time, so the 0.25 s wait is satisfied by putting the
    burst's start in the past rather than by sleeping.
    """
    runtime.execute("""
        spoken = {}
        local ST = ITBScreenText
        -- The recorder's own shape: see ST.frame[key] in install().
        local function frame()
            return {
                ["Ach_Archive_A_1_Title"] = { key = "Ach_Archive_A_1_Title",
                    id = "Ach_Archive_A_1_Title", text = "Watery Grave",
                    order = 1 },
                ["Ach_Archive_A_1_Text"] = { key = "Ach_Archive_A_1_Text",
                    id = "Ach_Archive_A_1_Text",
                    text = "Drown 3 enemies in water in a single battle",
                    order = 2 },
            }
        end
        ST.prev, ST.burst, ST.lastSaid = {}, nil, {}
        ST.frame = frame()
        ITBScreenText.onFrame()
        ST.burst.started = -1000
        -- The tooltip is still on screen on the next frame, as it is in the
        -- game, so prev keeps it and the open burst flushes.
        ST.frame = frame()
        ITBScreenText.onFrame()
    """)
    return list(runtime.eval("spoken").values())


print("hush_test: the automatic reader is quiet while a module reads")

# -- 1. the rig reaches the speaking path at all -----------------------------
runtime = load_screentext()
runtime.execute("ITBScreenText.quietUntil = 0; ITBScreenText.forceUntil = 0")
said = feed_burst(runtime)
check("control: an unguarded burst IS spoken", len(said) == 1,
      "the rig never reached flushBurst's say, so the rest proves nothing")

# -- 2. hush silences it ----------------------------------------------------
runtime = load_screentext()
runtime.execute("ITBScreenText.hush(1.2)")
said = feed_burst(runtime)
check("a burst raised inside the hush window is NOT spoken", said == [],
      "spoke: %r" % (said,))

# -- 3. and the text is still there to be read ------------------------------
captured = runtime.eval(
    "(function()\n"
    "  local n = 0\n"
    "  for _ in pairs(ITBScreenText.prev or {}) do n = n + 1 end\n"
    "  return n\n"
    "end)()")
check("the hushed text is still captured in prev", captured == 2,
      "prev holds %r entries, so the module that hovered has nothing to read"
      % (captured,))

# -- 4. hush clears a leftover force ---------------------------------------
runtime = load_screentext()
runtime.execute("ITBScreenText.forceUntil = os.clock() + 5; ITBScreenText.hush(1.2)")
check("hush clears forceUntil", runtime.eval("ITBScreenText.forceUntil") == 0,
      "a force from an earlier key press would speak repeats over the list")

# -- 5. hush never shortens a window already open --------------------------
runtime = load_screentext()
runtime.execute("ITBScreenText.hush(5.0); ITBScreenText.hush(0.1)")
long_window = runtime.eval("ITBScreenText.quietUntil - os.clock()") > 1.0
check("a shorter hush does not cut an open window short", long_window)

# -- 6. the callers set it BEFORE the hover --------------------------------
sources = {}
for name in ("squadselect.lua", "achievements.lua"):
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as h:
        sources[name] = h.read()


def strip_comments(text):
    """Block comments only; the notes in these files quote hover and hush."""
    return re.sub(r"--\[\[.*?--\]\]", "", text, flags=re.S)


# Scoped to the read path in question. achievements.lua hovers in two
# places: ITBAchievements.move, where the automatic reader is meant to be
# the only reader and forceUntil is right, and the sweep, where it is not.
# Only the second belongs here.
PATHS = (
    ("squadselect.lua", "the squad hover",
     'if it.kind == "slot" then', "modApi:scheduleHook(500",
     "ITBSpeech.hover(x, y)"),
    ("achievements.lua", "the achievements sweep",
     "local function sweep(i)", "modApi:scheduleHook(400",
     "pcall(ITBSpeech.hover, x, y)"),
)

for name, label, start_at, end_at, call in PATHS:
    body = strip_comments(sources[name])
    start = body.find(start_at)
    end = body.find(end_at, start + 1 if start != -1 else 0)
    if start == -1 or end == -1:
        check("%s: %s was found" % (name, label), False,
              "markers %r / %r" % (start_at, end_at))
        continue
    region = body[start:end]

    hush_at = [m.start() for m in re.finditer(r"ITBScreenText\.hush\(", region)]
    hover_at = region.find(call)
    ordered = bool(hush_at) and hover_at != -1 and any(h < hover_at
                                                       for h in hush_at)
    check("%s hushes before it hovers" % label, ordered,
          "hush at %r, hover at %r within the region" % (hush_at, hover_at))

    # Nothing between them may speak: the window has to cover the draw.
    if ordered:
        before = max(h for h in hush_at if h < hover_at)
        between = region[before:hover_at]
        check("%s does not speak between the hush and the hover" % label,
              "ITBSpeech.say" not in between and "sayf" not in between,
              between.strip()[:120])

# move() is the other side of the same coin: there the automatic reader is
# the only reader, so it must keep its force and must NOT be hushed.
body = strip_comments(sources["achievements.lua"])
move_at = body.find("function ITBAchievements.move(step)")
move_end = body.find("function ITBAchievements.activate()", move_at)
move_body = body[move_at:move_end]
check("move() still forces the reader it relies on",
      "forceUntil" in move_body and "hush" not in move_body,
      "arrowing the list has no reader of its own; quieting it there would "
      "lose the tooltip entirely")

# -- 7. the late claim is gone from both read paths ------------------------
for name in ("squadselect.lua", "achievements.lua"):
    body = strip_comments(sources[name])
    check("%s no longer claims ids after reading" % name,
          "ownPanel" not in body,
          "ownPanel survives, and a claim made after the read cannot "
          "un-say the line")

# -- 8. the achievements sweep drops what the list already said ------------
body = strip_comments(sources["achievements.lua"])
check("the sweep filters its tooltip against the list it just spoke",
      "saidAlready" in body and "saidAlready:find" in body,
      "without this the sweep repeats the title and description that "
      "lineFor has already given")

print()
if failures:
    print("hush_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("hush_test: ok")
