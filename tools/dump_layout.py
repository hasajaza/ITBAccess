#!/usr/bin/env python3
"""Run the game's own images.lua and print its layout tables as JSON.

usage: dump_layout.py W H [BOARD_SCALE]

Nothing here invents a position. Every rect printed is one
InitializeImageList() computed from ScreenSizeX() and ScreenSizeY(), which
is the only authority on where the game draws its interface.
"""
import json
import os
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.environ.get("ITB_GAMESRC", "/home/claude/gamesrc")


def dump(W, H, scale=2):
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    with open(os.path.join(HERE, "layout.lua"), encoding="utf-8") as h:
        rt.execute(h.read())
    rt.eval("SetScreen")(W, H, scale)
    with open(os.path.join(GAME, "scripts", "images.lua"),
              encoding="utf-8", errors="replace") as h:
        rt.execute(h.read())
    rt.eval("InitializeImageList")()
    rows = []
    for item in rt.eval("DumpLayout()").values():
        rows.append({k: (v if not hasattr(v, "values") else None)
                     for k, v in item.items()})
    return rows


if __name__ == "__main__":
    W = int(sys.argv[1]) if len(sys.argv) > 1 else 1280
    H = int(sys.argv[2]) if len(sys.argv) > 2 else 721
    S = int(sys.argv[3]) if len(sys.argv) > 3 else 2
    rows = dump(W, H, S)
    print(json.dumps(rows, indent=1, sort_keys=True))
