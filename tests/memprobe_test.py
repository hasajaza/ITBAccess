#!/usr/bin/env python3
"""
The memory probe: one question, asked once - is the island's region table
inside the Game object?

The probe exists because of this, his 15:41 log, seconds after the island
was built:

    RegionData holds { island0=<table> ... island=-1 secret=false }
    region0 is nil, not a table              (and 1 through 7)
    the save file is not used for names - it is on island -1, the game is
        on 0 - that is a save with no island in it

and because memedit's shipped calibration for 1.2.93 says the Game object
is 65535 bytes and grid defence sits 49524 bytes into it, which is how
GetResist came to exist. Nobody has looked in there for the regions.

This suite runs the probe's own code against bytes it plants itself: the
eight states at a known offset and stride, and a region name written in.
It also holds the probe to its promise of writing nothing.
"""
import os
import re
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(HERE, "..", "work", "ITB_Speech", "scripts")
MODULE = os.path.join(SCRIPTS, "memprobe.lua")

failures = []


def check(label, condition, detail=""):
    if condition:
        print("  ok   %s" % label)
    else:
        failures.append(label + ((" - " + detail) if detail else ""))
        print("  FAIL %s%s" % (label, (" - " + detail) if detail else ""))


with open(MODULE, encoding="utf-8") as h:
    src = h.read()

print("memprobe_test: it reads and never writes")

for forbidden in ("setAddr", "saveAddressesToFile", "recalibrate",
                  "persistence.store", "ModifyPowerGrid", "SetResist"):
    check("it never calls %s" % forbidden, forbidden not in src)
check("it never assigns to a game global", "rawset" not in src
      and re.search(r"\bRegionData\s*=", src) is None
      and re.search(r"\bGame\s*=", src) is None)
check("it only ever reads RegionData through rawget",
      src.count('rawget(_G, "RegionData")') == 1)
check("it puts memedit back when it changed its mode",
      "memedit put back as it was" in src)
check("every state it reports comes from a stride it names",
      "with stride %d" in src)


def harness():
    """The probe's constants and its two searches, as shipped."""
    start = src.index("-- memedit's own cap")
    end = src.index("--[[\n\tNames the Game object points AT")
    slice_ = src[start:end]
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        ITBMemProbe = {}
        -- Every chunk runs at once here, so a search finishes inside the
        -- call instead of over several frames.
        modApi = { scheduleHook = function(self, ms, fn) fn() end }
    """)
    L.execute("""
        local P = ITBMemProbe
%s
        STRIDES, FIND_STATES, FIND_INLINE = strides, findStates, findNamesInline
    """ % slice_)
    return L, L.globals()


L, g = harness()

print("memprobe_test: the strides it tries")

stride_list = sorted(g.STRIDES().values())
check("a packed byte array", 1 in stride_list)
check("a packed int array", 4 in stride_list)
check("a field inside a 64-byte struct", 64 in stride_list)
check("a field inside a 512-byte struct", 512 in stride_list)
check("and it stops there", max(stride_list) == 512, repr(max(stride_list)))

print("memprobe_test: finding the eight states")

STATES = [1, 0, 2, 1, 3, 0, 1, 2]


def find_states(blob, states=None):
    hits = []
    L.execute("logged = {}")
    g.FIND_STATES(blob, L.table_from(states or STATES),
                  lambda h: hits.append([(e.offset, e.stride)
                                         for e in h.values()]))
    return (hits[0] if hits else []), list(g.logged.values())


def plant(states, offset, stride, size=None, filler=b"\xaa"):
    # Lua strings are bytes, so the blob is passed as bytes: a str would
    # be re-encoded on the way in and every offset would shift.
    size = size or (offset + 8 * stride + 64)
    buf = bytearray(filler * size)
    for k, v in enumerate(states):
        buf[offset + k * stride] = v
    return bytes(buf)


hits, logged = find_states(plant(STATES, 100, 1))
check("a packed byte array is found at its offset",
      (100, 1) in hits, repr(hits))

hits, _ = find_states(plant(STATES, 256, 4))
check("a packed int array is found with stride 4",
      (256, 4) in hits, repr(hits))

hits, _ = find_states(plant(STATES, 1024, 48))
check("one field of a 48-byte struct array is found",
      (1024, 48) in hits, repr(hits))

hits, _ = find_states(plant(STATES, 2000, 512))
check("and of a 512-byte struct array", (2000, 512) in hits, repr(hits))

hits, _ = find_states(plant(STATES, 100, 7))
check("a stride it does not try is not claimed to be found",
      hits == [], repr(hits))

hits, _ = find_states(plant([1, 0, 2, 1, 3, 0, 1, 9], 100, 1))
check("seven of the eight states in a row is not a hit", hits == [],
      repr(hits))

# The first three states fit, the rest would be past the end.
tail = bytearray(b"\xaa" * 4096)
for k, v in enumerate(STATES[:3]):
    tail[4093 + k] = v
hits, _ = find_states(bytes(tail))
check("an array that would run off the end is not read past it",
      hits == [], repr(hits))

hits, _ = find_states(plant([0] * 8, 50, 1, size=512, filler=b"\x00"),
                      states=[0] * 8)
check("eight zeroes in a sea of zeroes still report every start",
      len(hits) > 0, repr(hits[:3]))

print("memprobe_test: finding the names")


def find_inline(blob, names):
    L.execute("logged = {}")
    out = g.FIND_INLINE(blob, L.table_from(names))
    return ([(e.name, e.offset) for e in out.values()],
            list(g.logged.values()))


blob = (b"\x00" * 300) + b"Remembrance Point" + (b"\x00" * 300)
hits, logged = find_inline(blob, ["Remembrance Point", "Corporate HQ"])
check("a name written into the object is found at its offset",
      hits == [("Remembrance Point", 300)], repr(hits))
check("...and the log says where",
      any("offset 300" in s for s in logged), repr(logged))

hits, _ = find_inline(b"\x00" * 600, ["Remembrance Point"])
check("a name that is not there is not claimed", hits == [], repr(hits))

print("memprobe_test: what it searches for, and when it refuses")


def truth(regions):
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        function LOG(s) end
        function LOGF(fmt, ...) end
        modApi = { scheduleHook = function(self, ms, fn) end }
        ITBSpeech = { say = function() end }
    """)
    L2.execute(open(MODULE, encoding="utf-8").read())
    gg = L2.globals()
    if regions is None:
        gg.RegionData = None
    else:
        gg.RegionData = L2.table_from(
            {("region%d" % i): L2.table_from(r)
             for i, r in enumerate(regions)})
    res = gg.ITBMemProbe.truth()
    if isinstance(res, tuple):
        return res[0], res[1]
    return res, None


probe = None


def openDll(withMemedit):
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        function LOG(s) end
        function LOGF(fmt, ...) end
        modApi = { scheduleHook = function(self, ms, fn) end }
        ITBSpeech = { say = function() end }
    """)
    L2.execute(open(MODULE, encoding="utf-8").read())
    if withMemedit:
        L2.execute("memedit = { loadAddressesFromFile = function() return nil end }")
    res = L2.globals().ITBMemProbe.openDll()
    return res if isinstance(res, tuple) else (res, None, None)


dll, restore, why = openDll(False)
check("with no memedit it reads nothing and says why",
      dll is None and why is not None and "not installed" in why, repr(why))

dll, restore, why = openDll(True)
check("with memedit uncalibrated it reads nothing and says why",
      dll is None and why is not None and "not calibrated" in why, repr(why))

full = [{"state": s, "name": "Region %d" % i, "mission": "Mission%d" % i}
        for i, s in enumerate(STATES)]

got, why = truth(full)
check("eight regions give eight states to search for",
      got is not None and list(got.states.values()) == STATES,
      repr(why))
check("...and their eight names",
      got is not None and len(list(got.names.values())) == 8)

got, why = truth(full[:7])
check("seven regions searches for nothing", got is None)
check("...and says to play a mission first",
      why is not None and "play one mission" in why, repr(why))

got, why = truth(None)
check("no RegionData at all searches for nothing", got is None)
check("...and says so plainly",
      why is not None and "nothing to look for" in why, repr(why))

nameless = [dict(r) for r in full]
for r in nameless:
    r.pop("name")
got, why = truth(nameless)
check("regions with states but no names are still worth searching for",
      got is not None and len(list(got.names.values())) == 0, repr(why))

broken = [dict(r) for r in full]
broken[3]["state"] = "soon"
got, why = truth(broken)
check("a state that is not a number searches for nothing", got is None)
check("...and names the region", why is not None and "region3" in why,
      repr(why))

if failures:
    print("memprobe_test: FAIL (%d)" % len(failures))
    for f in failures:
        print("  - " + f)
    sys.exit(1)
print("memprobe_test: ok")
