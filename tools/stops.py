#!/usr/bin/env python3
"""Every measured screenshot point the mod still holds, with its context.

The mod's positions were measured on a 1920 x 1080 screenshot taken at 150
per cent Windows scaling, where the game renders 1280 x 721. At that one
render size the measurement divided by 1.5 IS the render position, whatever
the element's anchor - which is why a single centred conversion served
everything until somebody ran the game at another scaling. So a stop can be
matched against the game's own layout at 1280 x 721 and nowhere else.
"""
import os
import re
import sys

SCRIPTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                       "work", "ITB_Speech", "scripts")

# sx = N ... sy = N on the same line, which is how every stop table is written
PAIR = re.compile(r"""sx\s*=\s*(-?\d+)\s*,\s*sy\s*=\s*(-?\d+)""")
# slot("Name", 947, 325, ...) - the mech screen's own table
SLOT = re.compile(r"""slot\(\s*"([^"]+)"\s*,\s*(-?\d+)\s*,\s*(-?\d+)""")
# a literal pair handed straight to a conversion
CALL = re.compile(r"""ITBSpeech\.(?:shotPoint|barPoint|panelPoint|combatPoint|pinnedPoint)\(\s*(-?\d+)\s*,\s*(-?\d+)""")
# NAME = { 1050, 620 } - a module-level point
CONST = re.compile(r"""^\s*(?:local\s+)?([A-Z][A-Z_0-9]*)\s*=\s*\{\s*(-?\d+)\s*,\s*(-?\d+)\s*\}""",
                   re.M)
NAME = re.compile(r"""name\s*=\s*"([^"]+)\"""")


def stops():
    out = []
    for fn in sorted(os.listdir(SCRIPTS)):
        if not fn.endswith(".lua"):
            continue
        with open(os.path.join(SCRIPTS, fn), encoding="utf-8") as h:
            lines = h.read().splitlines()
        for i, line in enumerate(lines, 1):
            if line.lstrip().startswith("--"):
                continue
            for m in SLOT.finditer(line):
                out.append((fn, i, m.group(1), int(m.group(2)),
                            int(m.group(3)), "slot"))
            for m in PAIR.finditer(line):
                nm = NAME.search(line)
                key = re.search(r'\["([^"]+)"\]\s*=', line)
                label = (nm.group(1) if nm
                         else key.group(1) if key else line.strip()[:40])
                out.append((fn, i, label, int(m.group(1)), int(m.group(2)),
                            "table"))
            for m in CALL.finditer(line):
                out.append((fn, i, line.strip()[:44], int(m.group(1)),
                            int(m.group(2)), "call"))
        src = "\n".join(lines)
        for m in CONST.finditer(src):
            ln = src[:m.start()].count("\n") + 1
            out.append((fn, ln, m.group(1), int(m.group(2)),
                        int(m.group(3)), "const"))
    return out


if __name__ == "__main__":
    rows = stops()
    print("%d measured stop(s) in %d module(s)"
          % (len(rows), len({r[0] for r in rows})))
    cur = None
    for fn, ln, label, sx, sy, how in sorted(rows):
        if fn != cur:
            print("\n%s" % fn)
            cur = fn
        print("  %4d  %-34s (%5d,%5d)  %s" % (ln, label[:34], sx, sy, how))
