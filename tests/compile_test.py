#!/usr/bin/env python3
"""
Every module must COMPILE under Lua 5.1 - the runtime the mod loader uses.

Lua 5.1 has no goto, no //, no <close>, no <const>. A module that uses one
of those loads fine in 5.4 and dies in the game, where the only sign is a
line in modloader.log that nobody is reading at the time.

It also enforces two comment rules the harness itself depends on. The
strippers in the other suites read a block comment as starting at --[[ and
ending at --]]; a block closed with a bare ]] swallows the rest of the file
and makes present code look missing. coins_test.py reported exactly that
once, and the bug was a bare ]] forty lines earlier.
"""
import glob
import os
import re
import sys

import lupa.lua51 as lua51

SCRIPTS = os.path.join(os.path.dirname(__file__), "..", "work",
                       "ITB_Speech", "scripts", "")

failures = []
checked = 0

for path in sorted(glob.glob(SCRIPTS + "*.lua")):
    name = os.path.basename(path)
    checked += 1
    with open(path, encoding="utf-8") as handle:
        source = handle.read()

    runtime = lua51.LuaRuntime(unpack_returned_tuples=True)
    loader = runtime.eval(
        "function(src, name)\n"
        "  local f, e = loadstring(src, name)\n"
        "  if f then return true, '' else return false, tostring(e) end\n"
        "end")
    ok, err = loader(source, name)
    if not ok:
        failures.append("%s does not compile under Lua 5.1: %s" % (name, err))
        continue

    lines = source.split("\n")
    for i, line in enumerate(lines, start=1):
        if "--[[" not in line:
            continue
        # A block that opens and closes on one line is fine either way.
        after = line.split("--[[", 1)[1]
        if "]]" in after:
            continue
        # Multi-line: find its close.
        close_at = None
        for j in range(i, len(lines)):
            if "]]" in lines[j]:
                close_at = j + 1
                break
        if close_at is None:
            failures.append("%s:%d opens --[[ and never closes it" % (name, i))
        elif "--]]" not in lines[close_at - 1]:
            failures.append(
                "%s:%d opens --[[ but line %d closes it with a bare ]] - "
                "the harness strippers need --]]" % (name, i, close_at))

    for i, line in enumerate(lines, start=1):
        if re.search(r"(^|\s)goto\s", line) and "--" not in line.split("goto")[0]:
            failures.append("%s:%d uses goto, which Lua 5.1 has not got"
                            % (name, i))

if not checked:
    print("compile_test: FAIL - no .lua files found under %s" % SCRIPTS)
    sys.exit(1)

if failures:
    print("compile_test: FAIL (%d module(s) checked)" % checked)
    for f in failures:
        print("  " + f)
    sys.exit(1)

print("compile_test: ok - %d module(s) compile under Lua 5.1" % checked)
