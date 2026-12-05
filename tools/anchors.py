#!/usr/bin/env python3
"""Work out, from the game itself, how every interface element is anchored.

No reading of source and no guessing: images.lua is run at several render
sizes and each element is classified by how it MOVED.

    pinned     the number does not change at all
    centred    its distance from the centre does not change
    right      its distance from the right or bottom edge does not change
    uibox      its distance from UI_Box's own origin does not change
                 (UI_x = max(0, W - base)/2, clamped at zero)
    uiboxfar   its distance from UI_Box's far side does not change -
                 the game writes that side as UI_Box.w, which is
                 ScreenSizeX() - UI_x, so the combat panels on the right
                 of the board hang off it
    other      none of the above - look at it by hand
"""
import json
import os
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dump_layout import dump

# Sizes chosen so no two rules can agree by accident: 1280 x 721 is his own
# 150 per cent, 1536 x 865 is 125 per cent, and the rest spread the centre,
# the right edge and UI_Box's clamp apart.
SIZES = [(1280, 721), (1536, 865), (1600, 900), (1920, 1081), (2560, 1440)]
BASE = {2: (1350, 800), 3: (1800, 900), 4: (2300, 1240)}


def ui_origin(W, H, scale=2):
    bx, by = BASE[scale]
    return max(0, W - bx) / 2.0, max(0, H - by) / 2.0


def classify(values, sizes, axis):
    """values[i] is the coordinate at sizes[i]."""
    def const(seq):
        return max(seq) - min(seq) < 0.75

    size = [s[axis] for s in sizes]
    if const(values):
        return "pinned"
    if const([v - s / 2.0 for v, s in zip(values, size)]):
        return "centred"
    if const([v - s for v, s in zip(values, size)]):
        return "right"
    if const([v - ui_origin(*s)[axis] for v, s in zip(values, sizes)]):
        return "uibox"
    if const([v - (s[axis] - ui_origin(*s)[axis])
              for v, s in zip(values, sizes)]):
        return "uiboxfar"
    if const([v / s for v, s in zip(values, size)]):
        return "fraction"
    return "other"


def main():
    runs = {s: {(r["group"], r["key"]): r for r in dump(*s)} for s in SIZES}
    keys = set(runs[SIZES[0]])
    for s in SIZES[1:]:
        keys &= set(runs[s])

    out = {}
    for k in sorted(keys):
        xs = [runs[s][k]["x"] for s in SIZES]
        ys = [runs[s][k]["y"] for s in SIZES]
        ref = runs[SIZES[0]][k]
        out["%s[%s]" % k] = {
            "group": k[0], "key": k[1], "label": ref.get("label"),
            "x": ref["x"], "y": ref["y"], "w": ref["w"], "h": ref["h"],
            "ax": classify(xs, SIZES, 0), "ay": classify(ys, SIZES, 1),
            "xs": xs, "ys": ys,
        }
    return out


if __name__ == "__main__":
    table = main()
    with open("/tmp/anchors.json", "w") as h:
        json.dump(table, h, indent=1, sort_keys=True)
    pairs = Counter((v["ax"], v["ay"]) for v in table.values())
    print("%d element(s) classified" % len(table))
    for (ax, ay), n in pairs.most_common():
        print("  %6d  x %-8s y %-8s" % (n, ax, ay))
