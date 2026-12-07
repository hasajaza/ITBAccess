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
    end = src.index("-- ------------------------------"
                     "---------------------------------- report")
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
        IN_BLOCK, FIND_BEHIND = statesInBlock, findStatesByPointer
        WINDOW_SIZE = WINDOW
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

print("memprobe_test: the small-block search agrees with the big one")


def in_block(blob, states=None):
    out = g.IN_BLOCK(blob, L.table_from(states or STATES))
    return sorted((e.offset, e.stride) for e in out.values())


for off, stride in ((100, 1), (256, 4), (600, 48)):
    blob = plant(STATES, off, stride)
    big, _ = find_states(blob)
    check("both searches find the array at offset %d stride %d"
          % (off, stride),
          (off, stride) in in_block(blob) and (off, stride) in big,
          repr((in_block(blob), big)))

blob = plant(STATES, 100, 7)
check("and both refuse a stride that is not tried",
      in_block(blob) == [] and find_states(blob)[0] == [], repr(blob[:8]))

print("memprobe_test: the far end of a pointer")

ADDR = 0x200000


def behind(words, memory, readable=True):
    """The shipped pointer pass, against a planted block at ADDR."""
    L.execute("logged = {}")
    g.MEMORY = L.table_from({a: b for a, b in memory.items()})
    g.READABLE = readable
    L.execute("""
        FAKE = { debug = {
            getAddrByte = function(addr) return MEMORY[addr] end,
            isAddrNotPointer = function(addr, size)
                if not READABLE then return true end
                return MEMORY[addr] == nil
            end,
        } }
    """)
    hits = []
    g.FIND_BEHIND(g.FAKE, words, L.table_from(["Old Earth Park"]),
                  L.table_from(STATES),
                  lambda h, n=None, a=None: hits.append(
                      ([(e.fromOffset, e.addr, e.offset, e.stride)
                        for e in h.values()], n)))
    got, names = hits[0] if hits else ([], 0)
    return got, list(g.logged.values()), names


def block_at(addr, blob):
    return {addr + i: blob[i] for i in range(len(blob))}


def word(addr):
    return bytes([addr & 0xFF, (addr >> 8) & 0xFF,
                  (addr >> 16) & 0xFF, (addr >> 24) & 0xFF])


WIN = int(g.WINDOW_SIZE)
inner = bytearray(b"\x77" * WIN)
for k, v in enumerate(STATES):
    inner[100 + k * 4] = v
inner[600:600 + 14] = b"Old Earth Park"

hits, logged, names = behind(word(ADDR) + b"\x00" * 60,
                             block_at(ADDR, bytes(inner)))
check("an array behind a pointer is found",
      hits == [(0, ADDR, 100, 4)], repr(hits))
check("...and the log names the pointer's offset and the address",
      any("far end of the pointer held at offset 0" in s for s in logged),
      repr(logged))
check("...and a name in the same block is reported too",
      any("Old Earth Park" in s and "byte(s) into the block" in s
          for s in logged), repr(logged))
check("...and counted, so the verdict cannot call it zero",
      names == 1, repr(names))

empty = bytearray(b"\x77" * WIN)
hits, logged, names = behind(word(ADDR) + b"\x00" * 60,
                             block_at(ADDR, bytes(empty)))
check("a readable block with nothing in it reports nothing", hits == [],
      repr(hits))
check("...but says how many windows it read",
      any("window(s) of %d byte(s) read" % WIN in s for s in logged),
      repr(logged))

hits, logged, names = behind(word(ADDR) + b"\x00" * 60,
                             block_at(ADDR, bytes(inner)), readable=False)
check("an address memedit will not read is never read", hits == [],
      repr(hits))
check("...and the log says none could be read",
      any("0 of them can be read" in s for s in logged), repr(logged))

hits, logged, names = behind(b"\x05\x00\x00\x00" * 16, {})
check("words too small to be an address are not followed", hits == [],
      repr(logged))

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

print("memprobe_test: digging around a name that keeps turning up")

NAMES = ["Corporate HQ", "Research Center", "Renovation Complex",
         "Chronology Hall", "Retrospect Park", "Storage Vaults",
         "Old Earth Park", "Preserved Farms"]
BASE = 0x400000
STRUCT = 256
NAME_IN = 64        # where the name sits inside a region struct
STATE_IN = 16       # and where its state sits


def region_array(states, stateIn=STATE_IN, withNames=8):
    """Eight region structs, as the game might lay them out."""
    mem = {}
    for i in range(8):
        at = BASE + i * STRUCT
        if stateIn is not None:
            mem[at + stateIn] = states[i]
        if i < withNames:
            for k, ch in enumerate(NAMES[i].encode()):
                mem[at + NAME_IN + k] = ch
    return mem


def dig(memory, anchorRegion=2, states=None, named=None, noGuard=False):
    """The shipped dig, against a planted array."""
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        modApi = { scheduleHook = function(self, ms, fn) fn() end }
        ITBSpeech = { say = function() end }
    """)
    L2.execute(open(MODULE, encoding="utf-8").read())
    gg = L2.globals()
    gg.MEMORY = L2.table_from(memory)
    gg.READ_FROM, gg.READ_TO = BASE - 4096, BASE + 0x2000 + 8 * 96 + 4096
    L2.execute("""
        -- A guard like memedit's: false means "this range can be read".
        -- Only the planted neighbourhood is mapped; everything else
        -- would kill the real game, which is what 2.13.38 did.
        FAKE = { debug = {
            getAddrByte = function(a)
                if a < READ_FROM or a >= READ_TO then
                    error("access violation at " .. a)
                end
                return MEMORY[a]
            end,
            isAddrNotPointer = function(a, size)
                return not (a >= READ_FROM and a + size <= READ_TO)
            end,
        } }
    """)
    st = states or STATES
    gg.TRUTH = L2.eval("{ named = {}, names = {}, states = {} }")
    for i, name in enumerate(NAMES if named is None else named):
        gg.TRUTH.named[i + 1] = L2.table_from(
            {"index": i, "name": name, "state": st[i]})
        gg.TRUTH.names[i + 1] = name
        gg.TRUTH.states[i + 1] = st[i]
    gg.ANCHORS = L2.eval("{}")
    if anchorRegion is None:
        # the pointer layout keeps its strings apart from the structs
        gg.ANCHORS[1] = L2.table_from(
            {"addr": BASE + 0x2000 + 2 * 96, "name": NAMES[2]})
    else:
        gg.ANCHORS[1] = L2.table_from(
            {"addr": BASE + anchorRegion * STRUCT + NAME_IN,
             "name": NAMES[anchorRegion]})
    if noGuard:
        L2.execute("FAKE.debug.isAddrNotPointer = nil")
    out = []
    gg.ITBMemProbe.dig(gg.FAKE, gg.TRUTH, gg.ANCHORS,
                       lambda laidOut: out.append(laidOut))
    return (out[0] if out else None), list(gg.logged.values())


laid, logged = dig(region_array(STATES))
check("all eight names in one stretch are reported as such",
      laid is True and any("ALL EIGHT NAMES ARE IN THIS STRETCH" in s
                           for s in logged), repr(logged[-3:]))
check("...and the one distance that holds every state is found",
      any("THE STATE IS a byte -48 byte(s) from each name: all 8" in s
          for s in logged), repr([s for s in logged if "STATE IS" in s]))
check("...and the names are listed in address order with their gaps",
      any("the names in address order" in s and "(+256)" in s
          for s in logged),
      repr([s for s in logged if "address order" in s]))
check("...and each region's name is logged with its address",
      sum(1 for s in logged if "DIG   region" in s) == 8,
      repr(sum(1 for s in logged if "DIG   region" in s)))

laid, logged = dig(region_array(STATES, stateIn=None))
check("names together but no state field is said plainly",
      laid is True and any("no single distance from each name holds the "
                           "states" in s for s in logged), repr(logged[-2:]))

laid, logged = dig(region_array(STATES, withNames=7))
check("seven names out of eight is still worth testing",
      laid is True and any("7 of the eight names are here" in s
                           for s in logged), repr(logged[:3]))
check("...and the state test says how many it checked",
      any("all 7 of them hold their own state" in s for s in logged),
      repr([s for s in logged if "STATE IS" in s]))

laid, logged = dig(region_array(STATES, withNames=5))
check("five names is too few to mean anything", laid is False,
      repr(logged[-1:]))

def pointer_array(states):
    """What a real region array would look like: structs holding a
    pointer to a separately allocated name, with the state beside it."""
    mem = {}
    strings = BASE + 0x2000
    for i in range(8):
        at = BASE + i * 64                      # the struct
        where = strings + i * 96                # its name, allocated apart
        for k, ch in enumerate(NAMES[i].encode()):
            mem[where + k] = ch
        for k in range(4):                      # the pointer to it
            mem[at + 8 + k] = (where >> (8 * k)) & 0xFF
        mem[at + 4] = states[i]                 # and the state
    return mem


laid, logged = dig(pointer_array(STATES), anchorRegion=None)
check("pointers to the names are found and listed",
      any("of those names are pointed at" in s for s in logged),
      repr([s for s in logged if "pointed at" in s]))
check("...and the state beside each pointer is found at one distance",
      any("byte(s) from each pointer to a name: all 8" in s
          for s in logged),
      repr([s for s in logged if "from each pointer" in s]))
check("...with the pointers evenly spaced, which the log shows",
      any("the pointers to them in address order" in s and "(+64)" in s
          for s in logged),
      repr([s for s in logged if "pointers to them" in s]))

laid, logged = dig({})
check("nothing readable at all is not a layout", laid is False, repr(laid))

laid, logged = dig(region_array(STATES), noGuard=True)
check("with no guard to ask, it reads nothing rather than risk the game",
      laid is False, repr(laid))
check("...and counts the whole span as unreadable",
      any("49152 byte(s) unreadable" in s for s in logged), repr(logged[:2]))

laid, logged = dig(region_array(STATES), anchorRegion=0)
check("any of the eight names works as the anchor",
      laid is True and any("THE STATE IS a byte -48" in s for s in logged),
      repr(logged[-2:]))

print("memprobe_test: the control, which decides whether to believe the rest")


def control(blob, offset=49524, resist=7, haveOffset=True, haveGame=True):
    """The shipped control, against memedit's own stored offset."""
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        modApi = { scheduleHook = function(self, ms, fn) end }
        ITBSpeech = { say = function() end }
    """)
    L2.execute(open(MODULE, encoding="utf-8").read())
    gg = L2.globals()
    gg.OFFSET, gg.RESIST = offset, resist
    if haveOffset:
        L2.execute("""
            memedit = { loadAddressesFromFile = function()
                return { game = { Resist = { OFFSET, 2, 0 } } }
            end }
        """)
    else:
        L2.execute("memedit = { loadAddressesFromFile = function() return {} end }")
    if haveGame:
        L2.execute("Game = { GetResist = function(self) return RESIST end }")
    else:
        L2.execute("Game = { GetResist = function(self) error('no') end }")
    res = gg.ITBMemProbe.control(blob)
    return res, list(gg.logged.values())


def object_with(value, at, size=65535):
    buf = bytearray(b"\x33" * size)
    buf[at:at + 4] = int(value).to_bytes(4, "little")
    return bytes(buf)


got, logged = control(object_with(7, 49524))
check("it passes when the bytes agree with the game", got is True, repr(got))
check("...and says so in the log",
      any("CONTROL PASSED" in s for s in logged), repr(logged[-1:]))
check("...naming the offset memedit gave it",
      any("49524 byte(s) into the Game object" in s for s in logged),
      repr(logged[:1]))

got, logged = control(object_with(9, 49524), resist=7)
check("it fails when the bytes disagree", got is False, repr(got))
check("...and says the probe is not reading the right memory",
      any("not reading the memory it thinks" in s for s in logged),
      repr(logged))

got, logged = control(object_with(7, 49524), haveOffset=False)
check("no stored offset means it cannot run", got is None, repr(got))
check("...and the log says there is nothing known to check against",
      any("nothing known" in s for s in logged), repr(logged))

got, logged = control(object_with(7, 49524), haveGame=False)
check("no GetResist means it cannot run", got is None, repr(got))
check("...and the log says the game did not answer",
      any("did not answer GetResist" in s for s in logged), repr(logged))

got, logged = control(object_with(7, 100, size=1024), offset=70000)
check("an offset past the block read fails", got is False, repr(got))
check("...and says it is past the bytes read",
      any("past the" in s for s in logged), repr(logged))

got, logged = control(object_with(0, 49524), resist=0)
check("a grid defence of zero still controls",
      got is True, repr(got))
check("...and the log says how many places hold it, not just one",
      any("place(s) in the object and 49524 is one of them" in s
          for s in logged), repr(logged[-1:]))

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
