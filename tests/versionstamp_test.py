#!/usr/bin/env python3
"""
Every version stamp in init.lua must agree.

The loader reads the version field; the two LOG lines are what his
modloader.log opens with, and they are how a bug report is matched to a
build. A stamp left behind sends me looking at the wrong source.
"""
import os
import re
import sys

INIT = os.path.join(os.path.dirname(__file__), "..", "work", "ITB_Speech",
                    "scripts", "init.lua")

with open(INIT, encoding="utf-8") as handle:
    source = handle.read()

field = re.search(r'version\s*=\s*"(\d+\.\d+\.\d+)"', source)
if field is None:
    print("versionstamp_test: FAIL - init.lua has no version field")
    sys.exit(1)
want = field.group(1)

found = set(re.findall(r"\b(\d+\.\d+\.\d+)\b", source))
header = re.search(r"^--\s*ITB Speech (\d+\.\d+\.\d+)", source, re.M)
init_log = re.search(r'LOG\("ITB Speech (\d+\.\d+\.\d+): initialization', source)
load_log = re.search(r'LOG\("ITB Speech: loading successful \((\d+\.\d+\.\d+)\)', source)

problems = []
for label, match in (("the file header", header),
                     ("the initialization log line", init_log),
                     ("the loading log line", load_log)):
    if match is None:
        problems.append("%s is missing" % label)
    elif match.group(1) != want:
        problems.append("%s says %s, the version field says %s"
                        % (label, match.group(1), want))

if problems:
    print("versionstamp_test: FAIL")
    for p in problems:
        print("  " + p)
    sys.exit(1)

print("versionstamp_test: ok - init.lua is %s throughout" % want)
