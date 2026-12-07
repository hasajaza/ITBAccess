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
def lua_code_only(text):
    """The module with its comments taken out, so a check reads the code
    and not the notes in it."""
    out, i, n = [], 0, len(text)
    while i < n:
        if text.startswith("--[[", i):
            end = text.find("]]", i)
            i = n if end < 0 else end + 2
        elif text.startswith("--", i):
            end = text.find("\n", i)
            i = n if end < 0 else end
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


code = lua_code_only(src)
check("it only ever reads RegionData through rawget",
      'rawget(_G, "RegionData")' in code
      and re.search(r'(?<!")RegionData\s*[.\[]', code) is None)
check("it puts memedit back when it changed its mode",
      "memedit put back as it was" in src)
check("every state it reports comes from a stride it names",
      "with stride %d" in src)


def harness():
    """The probe's constants and its two searches, as shipped."""
    start = src.index("-- memedit's own cap")
    global SLICE
    end = src.index("-- ------------------------------"
                     "---------------------------------- report")
    slice_ = src[start:end]
    SLICE = slice_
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
        VECTORS = findVectorTriples
        ASK = askForObjects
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


def put32(mem, at, value):
    for k in range(4):
        mem[at + k] = (value >> (8 * k)) & 0xFF


def region_array(states, stateIn=STATE_IN, withNames=8, sso=True, skip=()):
    """Eight region structs, as the game might lay them out: the name a
    std::string that keeps its characters in place, so its length sits
    16 bytes past them and its capacity, 15, four bytes after that."""
    mem = {}
    for i in range(8):
        at = BASE + i * STRUCT
        if stateIn is not None:
            mem[at + stateIn] = states[i]
        if i < withNames and i not in skip:
            for k, ch in enumerate(NAMES[i].encode()):
                mem[at + NAME_IN + k] = ch
            # A name of 16 characters or more cannot be kept in place:
            # its characters would run over the length field. That is
            # why "Renovation Complex" is the odd one out in his logs.
            if sso and len(NAMES[i]) <= 15:
                put32(mem, at + NAME_IN + 16, len(NAMES[i]))
                put32(mem, at + NAME_IN + 20, 15)
    return mem


def dig(memory, anchorRegion=2, states=None, named=None, noGuard=False,
        extraAnchors=()):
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
    for i, (addr, name) in enumerate(extraAnchors):
        gg.ANCHORS[len(gg.ANCHORS) + 1] = L2.table_from(
            {"addr": addr, "name": name})
    if noGuard:
        L2.execute("FAKE.debug.isAddrNotPointer = nil")
    out = []
    gg.ITBMemProbe.dig(gg.FAKE, gg.TRUTH, gg.ANCHORS,
                       lambda *a: out.append(a))
    return (out[0] if out else (None,)), list(gg.logged.values())


res, logged = dig(region_array(STATES))
check("all eight regions in one stretch are reported as such",
      res[0] is True and any("ALL EIGHT REGIONS ARE IN THIS STRETCH" in s
                             for s in logged), repr(logged[-3:]))
check("...and the count, the struct count and the find come back",
      res[1:] == (8, 7, True, 0), repr(res))
check("...and the one distance that holds every state is found",
      any("THE STATE IS a byte -48 byte(s) from each region's name: all 8"
          in s for s in logged),
      repr([s for s in logged if "STATE IS" in s]))
check("...and the regions are listed in address order with their gaps",
      any("the regions in address order" in s and "(+256)" in s
          for s in logged),
      repr([s for s in logged if "address order" in s]))
check("...and each region's name is logged with its address",
      sum(1 for s in logged if "DIG   region" in s and " at 0x" in s) == 8,
      repr([s for s in logged if "DIG   region" in s][:2]))
check("...and each short name is shown to be a std::string field",
      sum(1 for s in logged
          if "a std::string, so this is a field" in s) == 7,
      repr([s for s in logged if "std::string" in s][:2]))
check("...while the one too long to be kept in place is not",
      any('"Renovation Complex" (18 chars)' in s
          and "not a std::string of the expected shape" in s
          for s in logged),
      repr([s for s in logged if "Renovation" in s][:2]))
check("...with how many carried the string's own length and capacity",
      any("7 of 8 position(s) carry a std::string" in s for s in logged),
      repr([s for s in logged if "position(s) carry" in s]))
check("...and the raw bytes around every name go into the log",
      sum(1 for s in logged if "DUMP region" in s) == 8,
      repr([s for s in logged if "DUMP region" in s][:1]))
check("...dumped from 64 bytes before the name, 176 bytes in all",
      all("the name starts 64 byte(s) in: " in s
          and len(s.split("in: ")[1]) == 177 * 2
          for s in logged if "DUMP region" in s),
      repr([len(s.split("in: ")[1]) for s in logged
            if "DUMP region" in s][:3]))

res, logged = dig(region_array(STATES, sso=False))
check("a name with no length and capacity beside it is not called a field",
      any("not a std::string of the expected shape" in s for s in logged)
      and res[2] == 0, repr(res))

res, logged = dig(region_array(STATES, stateIn=None))
check("names together but no state field is said plainly",
      res[0] is True and any("no single distance from each region's name "
                             "holds every state" in s for s in logged),
      repr(logged[-2:]))
check("...and the closest distance is reported, with how many it got",
      any("The closest was" in s and "of them held their own state" in s
          for s in logged),
      repr([s for s in logged if "closest" in s]))
check("...and no state found is handed back", res[3] is False, repr(res))

res, logged = dig(region_array(STATES, withNames=7))
check("seven regions out of eight is still worth testing",
      res[0] is True and any("7 of the eight regions are here" in s
                             for s in logged), repr(logged[:3]))
check("...and the state test says how many it checked",
      any("all 7 of them hold their own state" in s for s in logged),
      repr([s for s in logged if "STATE IS" in s]))

res, logged = dig(region_array(STATES, withNames=5))
check("five regions is too few to mean anything", res[0] is False,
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
        put32(mem, at + 8, where)               # the pointer to it
        put32(mem, at + 8 + 16, len(NAMES[i]))  # its length
        put32(mem, at + 8 + 20, 31)             # and the room it has
        mem[at + 4] = states[i]                 # and the state
    return mem


res, logged = dig(pointer_array(STATES), anchorRegion=None)
check("pointers to the names are found and listed",
      any("of those positions are pointed at" in s for s in logged),
      repr([s for s in logged if "pointed at" in s]))
check("...and the state beside each pointer is found at one distance",
      any("byte(s) from each pointer to a name: all 8" in s
          for s in logged),
      repr([s for s in logged if "from each pointer" in s]))
check("...with the pointers evenly spaced, which the log shows",
      any("the pointers to them in address order" in s and "(+64)" in s
          for s in logged),
      repr([s for s in logged if "pointers to them" in s]))

res, logged = dig({})
check("nothing readable at all is not a layout", res[0] is False,
      repr(res))

res, logged = dig(region_array(STATES), noGuard=True)
check("with no guard to ask, it reads nothing rather than risk the game",
      res[0] is False, repr(res))
check("...and counts the whole span as unreadable",
      any("49152 byte(s) unreadable" in s for s in logged), repr(logged[:2]))

res, logged = dig(region_array(STATES), anchorRegion=0)
check("any of the eight names works as the anchor",
      res[0] is True and any("THE STATE IS a byte -48" in s
                             for s in logged), repr(logged[-2:]))

# ---- the long name: in its own block, with the struct holding a pointer
LONG_AT = BASE + 0x4000
LONG = 2            # "Renovation Complex", the only name over 15 chars


def array_with_long_name(states):
    """Seven names written in place and the eighth, too long for a
    std::string to keep, in a block of its own - which is what his
    18:05 log shows the game actually doing."""
    mem = region_array(states, skip=(LONG,))
    for k, ch in enumerate(NAMES[LONG].encode()):
        mem[LONG_AT + k] = ch
    at = BASE + LONG * STRUCT + NAME_IN
    put32(mem, at, LONG_AT)
    put32(mem, at + 16, len(NAMES[LONG]))
    put32(mem, at + 20, 23)
    return mem


res, logged = dig(array_with_long_name(STATES), anchorRegion=0,
                  extraAnchors=((LONG_AT, NAMES[LONG]),))
check("a name kept in its own block is still found by its pointer",
      any("is not written here, but a pointer to it" in s for s in logged),
      repr([s for s in logged if "pointer to it" in s]))
check("...so all eight regions are counted", res[1] == 8, repr(res))
check("...and the state is still found at the same distance",
      res[3] is True and any("all 8 of them hold their own state" in s
                             for s in logged),
      repr([s for s in logged if "STATE IS" in s]))
check("...and its own block is seen to be a std::string too",
      any('"Renovation Complex" (18 chars, in its own block)' in s
          and "a std::string, so this is a field" in s for s in logged),
      repr([s for s in logged if "in its own block" in s]))

print("memprobe_test: an array the Game object owns")


def le(v):
    return bytes([(v >> (8 * k)) & 0xFF for k in range(4)])


def vectors(blob, elements=None, named=None):
    """The shipped vector pass. elements is what sits at the vector's
    begin; named maps an address to the string behind it."""
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        ITBMemProbe = {}
        modApi = { scheduleHook = function(self, ms, fn) fn() end }
    """)
    L2.execute("""
        local P = ITBMemProbe
%s
        VECTORS = findVectorTriples
        ASK = askForObjects
    """ % SLICE)
    gg = L2.globals()
    gg.ELEMENTS = L2.table_from(
        {ELEM_AT + i: b for i, b in enumerate(elements or b"")})
    gg.NAMED = L2.table_from({a: n for a, n in (named or {}).items()})
    L2.execute("""
        FAKE = { debug = {
            getAddrByte = function(a)
                local b = ELEMENTS[a]
                if b == nil then error("access violation at " .. a) end
                return b
            end,
            isAddrNotPointer = function(a, size)
                return ELEMENTS[a] == nil
            end,
            getAddrValue = function(a) return NAMED[a] end,
        } }
    """)
    out = []
    gg.VECTORS(gg.FAKE, blob, L2.table_from(NAMES),
               lambda n: out.append(n))
    return (out[0] if out else None), list(gg.logged.values())


ELEM_AT = 0x1bd0fe48
# His own triple: Game offsets 504, 508 and 512, eight elements apart.
blob = (b"\x00" * 504 + le(ELEM_AT) + le(ELEM_AT + 32) + le(ELEM_AT + 36)
        + b"\x00" * 2000)
named = {ELEM_AT + 0x100 + i * 4: NAMES[i] for i in range(8)}
elements = b"".join(le(ELEM_AT + 0x100 + i * 4) for i in range(8))
count, logged = vectors(blob, elements=elements, named=named)
check("three addresses in a row are read as a vector",
      any("offset 504 (0x1f8): begins 0x1bd0fe48, ends 0x1bd0fe68" in s
          for s in logged),
      repr([s for s in logged if "offset 504" in s][:1]))
check("...and eight elements are called out as the region count",
      any("8 element(s)" in s and "eight, like the regions" in s
          for s in logged),
      repr([s for s in logged if "element(s)" in s][:1]))
check("...and its elements are followed and named",
      count == 8 and all(("A REGION NAME" in s) for s in logged
                         if "offset 504 holds" in s),
      repr([s for s in logged if "holds" in s][:1]))

count, logged = vectors(b"\x00" * 2000)
check("a Game object with no such triple claims none",
      count == 0 and any("0 place(s)" in s for s in logged),
      repr([s for s in logged if "VECTOR" in s][:1]))

short = (b"\x00" * 100 + le(ELEM_AT) + le(ELEM_AT + 12) + le(ELEM_AT + 12)
         + b"\x00" * 500)
count, logged = vectors(short)
check("a triple of another size is written down but not followed",
      count == 0 and any("3 element(s)" in s for s in logged)
      and any("none of them holds eight" in s for s in logged),
      repr([s for s in logged if "element(s)" in s][:1]))

elements_unreadable = None
count, logged = vectors(blob)
check("elements that cannot be read are said to be unreadable, not guessed",
      count == 0 and any("its elements could not be read" in s
                         for s in logged),
      repr([s for s in logged if "could not be read" in s]))

print("memprobe_test: asking the game where its own region objects are")

OBJ = 0x2a000000
OBJ_STEP = 0x200


def ask(stateIn=24, kinds=("RegionInfo",), regions=range(8), noAddr=False,
        unreadable=False):
    """The shipped asking pass: eight region objects the mod can already
    reach, each read through memedit and tested for its own state."""
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        ITBMemProbe = {}
        modApi = { scheduleHook = function(self, ms, fn) fn() end }
    """)
    L2.execute("local P = ITBMemProbe\n%s\nASK = askForObjects" % SLICE)
    gg = L2.globals()

    mem = {}
    for i in regions:
        at = OBJ + i * OBJ_STEP
        if stateIn is not None:
            mem[at + stateIn] = STATES[i]
    gg.MEMORY = L2.table_from(mem)
    gg.ADDR_OF = L2.eval("{}")
    gg.RegionData = L2.eval('{ island = 0 }')
    gg.Region_Data = L2.eval("{}")
    for i in regions:
        row = L2.eval("{}")
        if "the player object" in kinds:
            player = L2.eval("{}")
            row.player = player
            gg.ADDR_OF[player] = OBJ + i * OBJ_STEP
        gg.RegionData["region%d" % i] = row
        if "RegionInfo" in kinds:
            info = L2.eval("{}")
            gg.Region_Data["island_0_%d" % i] = info
            gg.ADDR_OF[info] = OBJ + i * OBJ_STEP
    gg.OBJ_LO, gg.OBJ_HI = OBJ, OBJ + 8 * OBJ_STEP
    gg.NO_ADDR = noAddr
    gg.UNREADABLE = unreadable
    L2.execute("""
        FAKE = { debug = {
            getObjAddr = function(o)
                if NO_ADDR then return nil end
                return ADDR_OF[o]
            end,
            getAddrByte = function(a)
                return MEMORY[a] or 0
            end,
            isAddrNotPointer = function(a, size)
                if UNREADABLE then return true end
                return not (a >= OBJ_LO and a + size <= OBJ_HI)
            end,
        } }
    """)
    gg.TRUTH = L2.eval("{ named = {} }")
    for i, name in enumerate(NAMES):
        gg.TRUTH.named[len(gg.TRUTH.named) + 1] = L2.table_from(
            {"index": i, "name": name, "state": STATES[i]})
    out = []
    gg.ASK(gg.FAKE, gg.TRUTH, lambda *a: out.append(a))
    return (out[0] if out else (None, None)), list(gg.logged.values())


res, logged = ask()
check("every region object the mod can reach is asked about",
      any("16 region object(s) the mod can already reach" in s
          for s in logged),
      repr([s for s in logged if "ASK -" in s][:1]))
check("...the region row itself among them",
      any("the region row of region 0" in s for s in logged),
      repr([s for s in logged if "region row" in s][:1]))
check("...each one's address and bytes go into the log",
      sum(1 for s in logged if "is at 0x" in s) == 8
      and sum(1 for s in logged if ", bytes: " in s) == 8,
      repr([s for s in logged if "is at 0x" in s][:1]))
check("...and the state is found at one offset in all eight",
      res[1] is not None and "24 byte(s) into the RegionInfo" in res[1],
      repr(res))
check("...and said plainly in the log",
      any("THE STATE IS a byte 24 byte(s) into the RegionInfo" in s
          for s in logged),
      repr([s for s in logged if "THE STATE IS" in s]))

res, logged = ask(stateIn=None)
check("objects with no state in them are not claimed to have one",
      res[0] == 8 and res[1] is None
      and any("no offset in the first 256 byte(s)" in s for s in logged),
      repr(res))

res, logged = ask(regions=range(5))
check("five objects are too few to conclude from",
      res[1] is None, repr(res))

res, logged = ask(noAddr=True)
check("an object memedit cannot place is said so, not guessed at",
      res[0] == 0 and any("memedit cannot say where it is" in s
                          for s in logged),
      repr([s for s in logged if "cannot say" in s][:1]))

res, logged = ask(unreadable=True)
check("an object memedit misjudges costs a hole, not the game",
      res[0] == 0 and any("256 byte(s) unreadable" in s for s in logged),
      repr([s for s in logged if "unreadable" in s][:1]))

res, logged = ask(kinds=("the player object",))
check("the player object the game hands Lua is asked about too",
      any("the player object of region 0 is at 0x" in s for s in logged)
      and res[1] is not None and "into the player object" in res[1],
      repr(res))

L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
L2.execute("""
    logged = {}
    function LOG(s) logged[#logged + 1] = s end
    function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
    ITBMemProbe = {}
    modApi = { scheduleHook = function(self, ms, fn) fn() end }
""")
L2.execute("local P = ITBMemProbe\n%s\nASK = askForObjects" % SLICE)
gg = L2.globals()
gg.TRUTH = L2.eval("{ named = {} }")
out = []
gg.ASK(L2.eval("{ debug = {} }"), gg.TRUTH, lambda *a: out.append(a))
check("with no region object at all it says so and stops",
      out and out[0][0] == 0
      and any("handing Lua no region object" in s
              for s in gg.logged.values()),
      repr(list(gg.logged.values())))

print("memprobe_test: the mech screen - is a mech a C++ object here?")

MECH_AT = 0x3b000000


def mech(pawns=("userdata",), fields=None, placeable=True, readable=True,
         memory=None, snap=None, getPawn=True, board=False, records=None,
         pilotRecord=None):
    """The shipped mech pass. pawns says what Game:GetPawn hands back,
    fields what the saved record carries."""
    L2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    L2.execute("""
        logged = {}
        function LOG(s) logged[#logged + 1] = s end
        function LOGF(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
        said = {}
        ITBSpeech = { say = function(s) said[#said + 1] = s end }
        ITBMemProbe = {}
        modApi = { scheduleHook = function(self, ms, fn) fn() end }
    """)
    L2.execute("local P = ITBMemProbe\n%s" % SLICE)
    gg = L2.globals()
    gg.MEMORY = L2.table_from(memory or {})
    gg.ADDR_OF = L2.eval("{}")
    gg.PLACEABLE, gg.READABLE = placeable, readable
    gg.LO, gg.HI = MECH_AT, MECH_AT + 0x10000

    # the three saved records, and what the game hands back for each
    gg.SquadData = L2.eval("{}")
    for i in range(3):
        row = L2.eval("{ health = 3, move = 4, type = 'PunchMech' }")
        if records:
            for k, per in records.items():
                row[k] = per[i]
        if pilotRecord:
            pil = L2.eval("{}")
            for k, v in pilotRecord.items():
                pil[k] = v
            row.pilot = pil
        if fields:
            for k, v in fields.items():
                row[k] = L2.eval("newproxy()") if v == "userdata" else v
                if v == "userdata":
                    gg.ADDR_OF[row[k]] = MECH_AT + i * 0x1000 + 0x40
        gg.SquadData["pawn%d" % i] = row
    gg.PAWNS = L2.eval("{}")
    for i in range(3):
        if pawns and pawns[0] == "userdata":
            u = L2.eval("newproxy()")
            gg.PAWNS[i] = u
            gg.ADDR_OF[u] = MECH_AT + i * 0x1000
        elif pawns and pawns[0] == "table":
            gg.PAWNS[i] = L2.eval("{}")
    if getPawn:
        L2.execute("Game = { GetPawn = function(self, i) return PAWNS[i] end }")
    if board:
        L2.execute("Board = { GetPawn = function(self, i) return nil end }")
    L2.execute("""
        FAKE = { debug = {
            getObjAddr = function(o)
                if not PLACEABLE then return nil end
                return ADDR_OF[o]
            end,
            getAddrByte = function(a) return MEMORY[a] or 0 end,
            isAddrNotPointer = function(a, size)
                if not READABLE then return true end
                return not (a >= LO and a + size <= HI)
            end,
        } }
        ITBMemProbe.openDll = function() return FAKE, nil, nil end
    """)
    if snap is not None:
        gg.ITBMemProbe.mechSnap = L2.eval("{}")
        for addr, by in snap.items():
            gg.ITBMemProbe.mechSnap[addr] = L2.table_from(
                {"bytes": by, "what": "earlier"})
    gg.ITBMemProbe.mech()
    return (list(gg.logged.values()), list(gg.said.values()))


logged, said = mech()
check("a mech handed over as a userdata is placed and written down",
      sum(1 for s in logged if "is at 0x" in s) == 3,
      repr([s for s in logged if "is at 0x" in s][:1]))
check("...and the saved record goes in too, to read the bytes against",
      any("SquadData.pawn0 holds {" in s and "health=3" in s
          for s in logged),
      repr([s for s in logged if "holds {" in s][:1]))
check("...and the first press asks him to change something and press again",
      said and "press again" in said[0], repr(said))

logged, said = mech(pawns=("table",))
check("a mech that is only a Lua table is said to be no C++ object",
      any("is a table, so there is no C++ object to place" in s
          for s in logged),
      repr([s for s in logged if "no C++ object" in s][:1]))
check("...and the verdict says it is the same wall as the regions",
      said and "same wall as the regions" in said[0], repr(said))

logged, said = mech(getPawn=False)
check("with no GetPawn at all only the save tables are found",
      any("SquadData.pawn0 is a table" in s for s in logged)
      and said and "same wall" in said[0], repr(said))

logged, said = mech(placeable=False)
check("a userdata memedit cannot place is said so, not guessed at",
      any("memedit cannot say where it is" in s for s in logged)
      and said and "cannot place any of them" in said[0], repr(said))

logged, said = mech(readable=False)
check("a mech memedit misjudges costs a hole, not the game",
      any("none of it could be read" in s for s in logged), repr(said))

logged, said = mech(fields={"pilot": "userdata"})
check("a userdata inside the saved record is asked about as well",
      any("SquadData.pawn0.pilot is at 0x" in s for s in logged),
      repr([s for s in logged if "pawn0.pilot" in s][:1]))

# the second press: the bytes that moved are what the change wrote
before = {MECH_AT: bytes(256), MECH_AT + 0x1000: bytes(256),
          MECH_AT + 0x2000: bytes(256)}
after = {MECH_AT + 12: 2, MECH_AT + 13: 7}
logged, said = mech(memory=after, snap=before)
check("the second press names every byte that moved",
      any("CHANGED in Game:GetPawn(0): +12: 0 -> 2, +13: 0 -> 7" in s
          for s in logged),
      repr([s for s in logged if "CHANGED" in s][:1]))
check("...and says how many moved, over how many objects",
      said and "2 byte(s) changed since the last press" in said[0],
      repr(said))
check("...and an object that did not move is said to be unchanged",
      any("nothing changed in Game:GetPawn(1)" in s for s in logged),
      repr([s for s in logged if "nothing changed" in s][:1]))

logged, said = mech(snap=before)
check("a second press with nothing touched says nothing changed",
      said and "nothing in them changed" in said[0], repr(said))

# ---- the calibration: a field we already know, found at one offset
HEALTH_AT, ID_AT = 40, 72
MECH_HEALTH = [3, 3, 2]


def calibration(healthAt=HEALTH_AT, pilot=None, pilotAt=None):
    """Three Pawn objects with the health and id where the game would
    keep them, and optionally a pilot object behind a pointer."""
    mem, snap = {}, None
    for i in range(3):
        at = MECH_AT + i * 0x1000
        put32(mem, at + healthAt, MECH_HEALTH[i])
        put32(mem, at + ID_AT, i)
        if pilot is not None:
            put32(mem, at + 104, MECH_AT + 0x8000)
    if pilot is not None:
        for k, ch in enumerate(pilot.encode()):
            mem[MECH_AT + 0x8000 + (pilotAt or 0) + k] = ch
    return mem


RECORDS = {"health": MECH_HEALTH, "max_health": MECH_HEALTH,
           "id": [0, 1, 2], "iTeamId": [1, 1, 1]}
logged, said = mech(memory=calibration(), records=RECORDS)
check("a field the game already tells us is placed at one offset",
      any("health (3/3/2) sits" in s and "at +40" in s for s in logged),
      repr([s for s in logged if "health (" in s][:1]))
check("...and said to be the field, because the values differ",
      any("health (3/3/2)" in s and "the values differ, so this is the "
          "field" in s for s in logged),
      repr([s for s in logged if "health (" in s][:1]))
check("...while a field that reads the same in all three is called weak",
      any("iTeamId" in s and "weak on its own" in s for s in logged)
      or not any("iTeamId" in s and "sits at" in s for s in logged),
      repr([s for s in logged if "iTeamId" in s][:1]))
check("...and the id is found as well",
      any("id (0/1/2) sits" in s and "at +72" in s for s in logged),
      repr([s for s in logged if "id (0/" in s][:1]))
check("...and the verdict counts the fields it placed",
      said and "field the game already tells us lines up" in said[0],
      repr(said))
check("...and the word map says which words differ per mech",
      any("word(s) that differ per mech" in s and "+40" in s and "+72" in s
          for s in logged),
      repr([s for s in logged if "differ per mech" in s][:1]))

logged, said = mech(memory={}, records=RECORDS)
check("a field that is nowhere is reported as nowhere, not forced",
      any("health (3/3/2) is at no single offset" in s for s in logged),
      repr([s for s in logged if "health (" in s][:1]))

# ---- the pilot: found behind one of the Pawn's own pointers
PILOT_IN = 24
logged, said = mech(memory=calibration(pilot="Pilot_Original",
                                       pilotAt=PILOT_IN),
                    records=RECORDS,
                    pilotRecord={"id": "Pilot_Original", "exp": 5})
check("the pilot is looked for behind the Pawn's own pointers",
      any("PILOT - following" in s and "pointer-shaped word(s)" in s
          for s in logged),
      repr([s for s in logged if "PILOT -" in s][:1]))
check("...and a hit names the mech, the pointer, the field and the offset",
      any("the pointer at +104 leads to 0x" in s
          and '"Pilot_Original" (pilot.id) is 24 byte(s) into it' in s
          for s in logged),
      repr([s for s in logged if "PILOT   " in s][:1]))
check("...labelled without a mech number, since all three pilots match",
      not any("pawn0.pilot.id" in s or "pawn2.pilot.id" in s
              for s in logged),
      repr([s for s in logged if "PILOT   " in s][:1]))
check("...and the verdict says the pilot was found",
      said and "the pilot was found behind one of their pointers" in said[0],
      repr(said))

logged, said = mech(memory=calibration(pilot="Someone Else"),
                    records=RECORDS,
                    pilotRecord={"id": "Pilot_Original", "exp": 5})
check("a pointer that leads nowhere useful is not claimed as the pilot",
      any("nothing behind those pointers names the pilot" in s
          for s in logged),
      repr([s for s in logged if "PILOT" in s][-1:]))

logged, said = mech(memory=calibration(), records=RECORDS)
check("with no pilot record there is nothing to look for, and it says so",
      not any("PILOT   " in s for s in logged), repr(said))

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
