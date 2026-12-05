#!/usr/bin/env python3
"""Match every measured stop in the mod to the game's own layout entry.

Two questions, answered from the game and not from memory:

  which element is this stop standing on?   by containment at 1280 x 721,
                                            where a measurement divided by
                                            1.5 is the render position
  how is that element anchored?             by how it MOVES when images.lua
                                            is run at five render sizes

The second answer is the one that matters. A stop on a centred element is
already right everywhere. A stop on a pinned, right-anchored or UI_Box
element is wrong by a predictable amount at every render size but his own,
and the last column says by how much at 1536 x 865 - the size his players
reported.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anchors
from stops import stops

SHOT = 1.5
HIS = (1280, 721)
THEIRS = (1536, 865)

# Modules whose tables hold an offset from the centre of the screenshot
# rather than an absolute measured point.
CENTRE_RELATIVE = {"customize.lua", "hangar.lua"}

#[[
#  images.lua declares EVERY screen's layout in one pass, so a point on the
#  island map sits inside the mech screen's armory box as surely as it sits
#  on the island. Containment alone matched the main menu's Continue to
#  Buttons["upgrade_tab1"], which is nonsense, and acting on that would have
#  broken a screen that works. So a stop is only matched against the keys of
#  the screen it is on. The prefixes are the game's own naming.
#]]
SCREEN_KEYS = {
    "achievements.lua": ("ach", "achievement"),
    "ceo.lua": ("ceo", "strategy"),
    "customize.lua": ("menu_squad", "select", "confirm", "mechs"),
    "deploy.lua": ("deploy", "deployment", "ui_box"),
    "dialog.lua": ("voice", "dialog"),
    "difficulty.lua": ("confirm", "select", "menu"),
    "hangar.lua": ("hangar", "mechs", "select"),
    "init.lua": ("top", "bank", "star", "cores", "repair", "morale"),
    "islandmap.lua": ("top", "bank", "cores", "repair", "morale", "star",
                      "peopleline", "map", "mission", "island", "strategy",
                      "population", "upgrade_tab"),
    "islandunlock.lua": ("island", "map"),
    "mainmenu.lua": ("menu", "main"),
    "mechscreen.lua": ("upgrade", "upgrades", "reactor", "armory",
                       "inventory", "slide", "skill", "stat", "weapon",
                       "xp", "mech_", "repair", "pilot"),
    "missionend.lua": ("victory",),
    "newprofile.lua": ("profile", "new_profile"),
    "options.lua": ("options", "escape"),
    "pausemenu.lua": ("escape", "options"),
    "pilotselect.lua": ("pilot", "select"),
    "pod.lua": ("pod",),
    "profiles.lua": ("profile", "new_profile"),
    "promotion.lua": ("pilot_news",),
    "reward.lua": ("victory", "reward", "star"),
    "squadselect.lua": ("menu_squad", "select", "confirm", "mechs"),
    "store.lua": ("upgrade", "armory", "inventory", "star", "cores"),
    "testmech.lua": ("done", "ui_box"),
    "tutorialprompt.lua": ("tip", "mission", "map"),
    "worldmap.lua": ("top", "bank", "cores", "repair", "morale", "star",
                     "peopleline", "map", "mission", "island", "strategy",
                     "population", "upgrade_tab"),
}


def allowed(module, key):
    pre = SCREEN_KEYS.get(module)
    if pre is None:
        return True
    return any(key.startswith(p) for p in pre)


def render_at_1280(sx, sy, module):
    if module in CENTRE_RELATIVE:
        sx, sy = 960 + sx, 540 + sy
    return sx / SHOT, sy / SHOT


#[[
#  An entry whose numbers never change at ANY render size is not a position
#  on the screen: it is an offset inside a panel the C++ side places, which
#  is how images.lua writes Boxes["top_bar"] = Rect2D(0,0,750,50) and
#  Location["effects/acid_pool0.png"] = Point(-22,7). 583 of the 852 entries
#  are of that kind, and matching a stop against one of them says nothing -
#  containment against a box that is not where it claims to be. So only
#  entries that MOVE are candidates. The top bar is the one place where the
#  drawn position had to come from a log instead: his own cores reading
#  found the core icon at render (506,14) on a 1536 x 865 screen, which is
#  the centre followed sideways and the top edge not at all.
#]]
def real_position(e):
    return e["ax"] != "pinned" or e["ay"] != "pinned"


def where(table, px, py, module):
    """The smallest element containing the point, else the nearest point."""
    table = {n: e for n, e in table.items()
             if allowed(module, e["key"]) and real_position(e)}
    best = None
    for name, e in table.items():
        if e["w"] > 0 and e["h"] > 0:
            if (e["x"] <= px <= e["x"] + e["w"]
                    and e["y"] <= py <= e["y"] + e["h"]):
                area = e["w"] * e["h"]
                if best is None or area < best[1]:
                    best = (name, area, 0.0, e)
    if best is not None:
        return best[0], best[3], best[2]

    near = None
    for name, e in table.items():
        d = ((e["x"] - px) ** 2 + (e["y"] - py) ** 2) ** 0.5
        if near is None or d < near[1]:
            near = (name, d, e)
    if near is not None and near[1] <= 40:
        return near[0], near[2], near[1]
    return None, None, None


def drift(e, axis):
    """How far the centred conversion is wrong at 1536 x 865, this axis."""
    if e is None:
        return None
    key = "ax" if axis == 0 else "ay"
    seq = "xs" if axis == 0 else "ys"
    mode = e[key]
    # where the element really is at 1536 x 865 (index 1 of anchors.SIZES)
    real = e[seq][anchors.SIZES.index(THEIRS)]
    at_his = e[seq][anchors.SIZES.index(HIS)]
    centred = at_his + (THEIRS[axis] - HIS[axis]) / 2.0
    return mode, real - centred


def main():
    table = anchors.main()
    rows = []
    for fn, ln, label, sx, sy, how in sorted(stops()):
        px, py = render_at_1280(sx, sy, fn)
        name, e, dist = where(table, px, py, fn)
        dx = drift(e, 0)
        dy = drift(e, 1)
        rows.append(dict(module=fn, line=ln, label=label, sx=sx, sy=sy,
                         how=how, px=px, py=py, entry=name, dist=dist,
                         ax=dx[0] if dx else None, ay=dy[0] if dy else None,
                         offx=dx[1] if dx else None,
                         offy=dy[1] if dy else None))
    return rows


if __name__ == "__main__":
    rows = main()
    with open("/tmp/match.json", "w") as h:
        json.dump(rows, h, indent=1)

    unmatched = [r for r in rows if r["entry"] is None]
    wrong = [r for r in rows if r["entry"] is not None
             and (abs(r["offx"] or 0) > 2 or abs(r["offy"] or 0) > 2)]
    fine = [r for r in rows if r["entry"] is not None and r not in wrong]

    print("%d stop(s): %d on a centred element and already right, "
          "%d on an element that moves differently, %d with no game entry "
          "at all" % (len(rows), len(fine), len(wrong), len(unmatched)))

    print("\n=== WRONG AT 125 PER CENT ===")
    cur = None
    for r in sorted(wrong, key=lambda r: (r["module"], r["line"])):
        if r["module"] != cur:
            print("\n%s" % r["module"])
            cur = r["module"]
        print("  %4d %-30s (%5d,%5d) -> %-34s x %-8s %+6.0f  y %-8s %+6.0f"
              % (r["line"], r["label"][:30], r["sx"], r["sy"],
                 r["entry"][:34], r["ax"], r["offx"], r["ay"], r["offy"]))

    print("\n=== NO GAME ENTRY ===")
    cur = None
    for r in sorted(unmatched, key=lambda r: (r["module"], r["line"])):
        if r["module"] != cur:
            print("\n%s" % r["module"])
            cur = r["module"]
        print("  %4d %-30s (%5d,%5d) = render (%4.0f,%4.0f)"
              % (r["line"], r["label"][:30], r["sx"], r["sy"],
                 r["px"], r["py"]))
