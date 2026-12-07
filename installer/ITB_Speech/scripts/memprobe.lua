-- ITB Access - memory probe (2.13.42)
--
-- ONE QUESTION, ASKED ONCE: IS THE ISLAND'S REGION TABLE INSIDE THE GAME
-- OBJECT?
--
-- ANSWERED, 2026-12-07: NO. IT IS NOT REACHABLE THROUGH MEMEDIT AT ALL.
-- Do not build a sixth probe. The record is at the bottom of this
-- comment, under WHAT THE FIVE RUNS SETTLED, so that nobody - me
-- included - spends another evening on it.
--
-- Everything the island map gets wrong comes back to the same thing. The
-- region names, the states, the mission each region holds and what it
-- pays are made in C++ and reach Lua only when the game writes a save.
-- His 15:41 log, seconds after the island was built:
--
--     RegionData holds { island0=<table> island1=<table> island2=<table>
--         island3=<table> island=-1 secret=false sector=0 }
--     region0 is nil, not a table              (and 1 through 7)
--     the save file is not used for names - it is on island -1, the game
--         is on 0 - that is a save with no island in it
--
-- The mod loader's own modding wishlist names this gap: "modifying game
-- state data that's not included in the lua API. This includes various
-- data stored under GameData, SquadData, RegionData tables in the save
-- file." It is listed as a wish, not as something solved.
--
-- There is one tool that can reach past Lua: memedit, the mod loader
-- extension this mod already uses for grid defence. It does not search
-- the whole process. It takes an object the game hands to Lua and reads
-- inside it - and its shipped calibration for 1.2.93 says
--
--     ["game"]  = { ["Resist"] = { 49524, 2, 0 } }
--     ["vital"] = { ["size_game"] = 65535 }
--
-- so the Game object is 64k of memory, grid defence sits 49524 bytes into
-- it, and that is how GetResist came to exist at all. Its own source
-- files - lua_board, lua_game, lua_pawn, lua_tile, lua_weapon,
-- lua_space_damage - include no lua_region and no lua_island, and its
-- scanners cover pawns, the board, tiles, weapons and exactly one thing
-- in the Game object, which is resist. Nobody has looked for the regions.
--
-- So the question is answerable, and it is one question: are the regions
-- in those 64k?
--
-- WHAT THE FIVE RUNS SETTLED (2.13.35 to 2.13.41)
--
-- The control passed on every run: the four bytes 49524 into the Game
-- object always matched Game:GetResist(), and a whole-object search
-- always found that value at that offset. So the probe was reading the
-- memory it thought it was, and every negative below is a real negative.
--
--   1. The eight region states are nowhere in the Game object. Not at
--      any of 131 strides, not as a byte, not as a four-byte number,
--      and not in any of the ~740 readable 1024-byte windows behind the
--      pointers it holds. Five runs, zero state hits.
--
--   2. Every region NAME the probe found was one of Lua's own interned
--      strings. The 18:19 hex dump put it beyond doubt: each name sat
--      in a 40-byte slot with its length in the four bytes immediately
--      before the characters - a Lua 5.1 string header - and its
--      neighbours were "current_squad", "Squad_Mist_1", "Myra Kirby",
--      "quest_tracker", "iKillCount", "iUndoPower", "primary_damaged",
--      "Mission1", "Mission4". Those are the strings RegionData already
--      hands the mod in Lua. They are not the game's region data, which
--      is why nothing pointed at them, why they failed the std::string
--      length-and-capacity test 0 of 8, and why no state was ever near
--      them. The 40-byte spacing was Lua's string allocator.
--
--   3. Region_Data["island_I_R"] is not a region. getObjAddr placed all
--      eight of them, and the payload is twenty bytes - five 32-bit
--      values - and then the next heap object begins:
--
--        region 0 (21,120) (0,-38) 100     region 4 (259,118) (-4,0) 100
--        region 1 (127,40) (0,0)   180     region 5 (308,131) (-18,0) 100
--        region 2 (98,139) (35,-15) 100    region 6 (102,220) (0,-25) 250
--        region 3 (200,99) (0,0)   100     region 7 (296,249) (4,-32) 180
--
--      Sort those by x and the order is 0,2,6,1,3,4,7,5 - exactly the
--      order of the artwork centres the island map measures on screen
--      (666, 750, 782, 785, 831, 893, 954, 961). It is two points and a
--      size: where to draw the region. The game's own script builds it
--      in Lua - Region_Data["island_I_R"] = RegionInfo(Point(x,y),
--      Point(ox,oy), r) - so there was never any state in it to find.
--
--   4. RegionData.regionN.player, the userdata with no Lua interface,
--      cannot be placed: getObjAddr returned nothing for all four of
--      them. The region row is a plain Lua table, so there is nothing
--      to place.
--
--   5. The eight-element vector at Game offset 504 is real and stable
--      across runs, but its elements are not regions: they are eight
--      scattered heap addresses, none holding a region name.
--
-- CONCLUSION. The Game object memedit hands over does not own the
-- island's regions, and the game exposes no other region object that
-- memedit can place. The region names, states, missions and rewards
-- reach Lua only when the game writes a save - exactly as the mod
-- loader's wishlist says. The island map's design is therefore the
-- right one and stays: the panel on screen answers whether a region
-- still has a mission, and the save file answers the rest.
--
-- The probe stays on Shift+F4 because it costs nothing when unused and
-- because it is the evidence for all of the above.
--
-- This module asks it. After a mission has been played, RegionData holds
-- the truth - eight states and eight names - and the probe searches the
-- Game object for exactly those. Three answers, all of them useful:
--
--   * the names and the states are both in there: the island map can
--     read everything the moment the island is built, with no save
--   * the states are in there and the names are not: states come live,
--     names still wait, which is still better than today
--   * neither: memedit cannot reach the regions as it stands, and this
--     line of work stops here
--
-- WHAT IT DOES NOT DO. It writes nothing - not to the game, not to the
-- save, not to memedit's stored calibration. It reads bytes and writes
-- what it found to the log. It changes no screen and takes no action in
-- the game. If memedit has to be put into debug mode to allow reading,
-- its previous state is put back at the end, from the same file the mod
-- loader itself loads at startup.
--
-- Shift+F4 runs it.

ITBMemProbe = {
	busy    = false,
	lastRun = nil,
}

local P = ITBMemProbe

-- memedit's own cap for the Game object, used when its calibration file
-- cannot be read. Its comment: "Overshoot to be on the safe side."
local GAME_SIZE_FALLBACK = 65535

-- Bytes read per scheduled step, and the gap between steps. 64k of
-- single-byte reads across the dll boundary is fast, but not so fast
-- that it should happen inside one frame.
local READ_CHUNK = 4096
local STEP_MS    = 30

-- Candidate offsets tested per step in the strided search, and pointers
-- dereferenced per step in the name search.
local WORK_CHUNK = 500
local PTR_CHUNK  = 1500

-- How far apart the state field of two neighbouring regions could sit:
-- packed bytes, packed ints, or one field inside a struct.
local function strides()
	local out, seen = {}, {}
	local function add(n)
		if not seen[n] then seen[n] = true; out[#out + 1] = n end
	end
	add(1) add(2) add(3)
	for k = 1, 128 do add(4 * k) end
	return out
end

local MAX_HITS = 20

--[[
	2.13.36: THE FAR END OF EVERY POINTER THE GAME OBJECT HOLDS.

	2.13.35 searched inside the Game object for the states and followed
	its pointers looking for the names. His 17:03 log came back empty on
	both counts - and that left one shape unchecked, which is the shape a
	region array is most likely to have:

	    the Game object holds a POINTER, and at the far end of it sits
	    an array of eight region structs, whose state field is some way
	    into each one

	A pointer like that leads to numbers, not to a name, so the name
	search could never find it, and the state search never left the
	object. So each address is now followed and a window at the far end
	is searched the same way the object itself was.

	The window has to be big enough for eight regions and whatever sits
	before the state field inside the first one; 1024 bytes covers a
	stride of 128 with room to spare. Reading a window costs 1024 reads
	across the dll boundary, so the addresses are filtered first with
	memedit's own readability test - most of those 7563 words are not
	pointers at all - and the number of windows is capped.
--]]
local WINDOW      = 1024
local PROBE_CHUNK = 30
local CHECK_CHUNK = 1200
local MAX_WINDOWS = 2500

--[[
	Every place the eight states sit one after another inside one block,
	at any of the strides a region array could have. The small-block
	primitive: findStates does the same thing to the whole Game object,
	in chunks, and memprobe_test holds the two to the same answers.
--]]
local function statesInBlock(bytes, states)
	local size, hits = #bytes, {}
	local list = strides()
	for at = 1, size do
		if string.byte(bytes, at) == states[1] then
			for _, stride in ipairs(list) do
				if at + 7 * stride <= size then
					local all = true
					for k = 2, 8 do
						if string.byte(bytes, at + (k - 1) * stride)
							~= states[k] then
							all = false
							break
						end
					end
					if all then
						hits[#hits + 1] = { offset = at - 1, stride = stride }
					end
				end
			end
		end
	end
	return hits
end

-- ------------------------------------------------------------- the truth

--[[
	The eight states and the names, from the save data the game has
	already written. This is the thing to search FOR, so it has to be
	certain: all eight regions present, every state a number.

	Returns a table, or nil and the reason.
--]]
function ITBMemProbe.truth()
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then
		return nil, "RegionData is not a table, so there is nothing to look for"
	end

	local states, names, missions, named = {}, {}, {}, {}
	for index = 0, 7 do
		local r = rd["region" .. index]
		if type(r) ~= "table" then
			return nil, string.format(
				"region%d is not in RegionData yet - play one mission on this "
				.. "island first, so the game writes the regions into the save",
				index)
		end
		local state = tonumber(r.state)
		if state == nil then
			return nil, string.format("region%d has no state to search for", index)
		end
		states[index + 1] = state
		local name = r.name
		if type(name) == "string" and name ~= "" then
			names[#names + 1] = name
			--[[
				2.13.38: and which region each name belongs to, because
				the dig below uses the names as anchors and has to know
				whose state to expect beside which one.
			--]]
			named[#named + 1] = { index = index, name = name, state = state }
		end
		local mission = r.mission
		if type(mission) == "string" and mission ~= "" then
			missions[#missions + 1] = mission
		end
	end

	return {
		states   = states,
		names    = names,
		named    = named,
		missions = missions,
	}
end

-- ------------------------------------------------------------- memedit

--[[
	A dll that can read memory, and a way to put memedit back as it was.

	memedit only exposes dll.debug when it was loaded in debug mode. If it
	is already in debug mode - during calibration, say - nothing is
	touched at all. Otherwise it is loaded again WITH its stored addresses
	and debug on, which is exactly what memedit's own scanner does after a
	vital scan (scanner.lua: options = shallow_copy(self.output);
	options.debug = true), and the stored addresses are put back at the
	end.

	Returns dll, restore (a function or nil), reason.
--]]
function ITBMemProbe.openDll()
	local me = rawget(_G, "memedit")
	if type(me) ~= "table" then
		return nil, nil, "memedit is not installed, so memory cannot be read "
			.. "at all. It comes with the mod loader's extensions."
	end

	if type(me.dll) == "table" and type(me.dll.debug) == "table" then
		return me.dll, nil, nil
	end

	local saved = nil
	local okRead = pcall(function() saved = me:loadAddressesFromFile() end)
	if not okRead or type(saved) ~= "table" then
		return nil, nil, "memedit has no stored addresses for this version of "
			.. "the game, so it is not calibrated. Calibrate it from Mod "
			.. "Content first."
	end

	local opts = {}
	for k, v in pairs(saved) do opts[k] = v end
	opts.debug  = true
	opts.silent = true

	local okLoad, errLoad = pcall(function() me:load(opts) end)
	if not okLoad then
		return nil, nil, string.format(
			"memedit would not load in debug mode: %s", tostring(errLoad))
	end

	if type(me.dll) ~= "table" or type(me.dll.debug) ~= "table" then
		pcall(function() me:load(saved) end)
		return nil, nil, "memedit loaded but offers no debug reader, so this "
			.. "build of memedit.dll cannot read raw memory"
	end

	LOG("ITB MemProbe: memedit put into debug mode, with its stored addresses "
		.. "kept - it will be put back at the end")

	local restore = function()
		local ok = pcall(function() me:load(saved) end)
		LOGF("ITB MemProbe: memedit put back as it was: %s",
			ok and "done" or "FAILED")
	end

	return me.dll, restore, nil
end

-- -------------------------------------------------------------- reading

--[[
	The Game object's bytes, read in chunks so the game keeps drawing.

	`done` is called with the bytes as one string, or with nil and a
	reason.
--]]
local function readGame(dll, size, done)
	local game = rawget(_G, "Game")
	if game == nil then
		done(nil, "there is no Game object right now - this has to be run "
			.. "with a run in progress, on the island map or in a mission")
		return
	end

	local base = nil
	local ok = pcall(function() base = dll.debug.getObjAddr(game) end)
	if not ok or type(base) ~= "number" then
		done(nil, "memedit could not say where the Game object is")
		return
	end

	LOGF("ITB MemProbe: the Game object is at 0x%x, reading %d byte(s)",
		base, size)

	local parts, chars, at, failed = {}, {}, 0, 0

	local function step()
		local upto = math.min(at + READ_CHUNK, size)
		local okChunk = pcall(function()
			while at < upto do
				local b = dll.debug.getAddrByte(base + at)
				if type(b) ~= "number" then
					b = 0
					failed = failed + 1
				end
				chars[#chars + 1] = string.char(b % 256)
				at = at + 1
			end
		end)

		if not okChunk then
			done(nil, string.format(
				"reading the Game object stopped after %d byte(s)", at))
			return
		end

		parts[#parts + 1] = table.concat(chars)
		chars = {}

		if at >= size then
			if failed > 0 then
				LOGF("ITB MemProbe: %d byte(s) could not be read and were "
					.. "taken as zero", failed)
			end
			done(table.concat(parts), nil, base)
			return
		end

		modApi:scheduleHook(STEP_MS, function() pcall(step) end)
	end

	step()
end

-- ------------------------------------------------------------ searching

--[[
	Every place the eight states sit one after another, at any of the
	strides a region array could have.

	Anchored on region0's state: an offset whose byte is not that cannot
	be the start of the array, whatever follows it. Chunked, because a
	state of 0 is a common byte and there can be tens of thousands of
	candidates.
--]]
local function findStates(bytes, states, done)
	local size   = #bytes
	local wanted = states[1]
	local list   = strides()

	local candidates = {}
	for at = 1, size do
		if string.byte(bytes, at) == wanted then
			candidates[#candidates + 1] = at
		end
	end

	LOGF("ITB MemProbe: looking for the states %s - %d candidate offset(s) "
		.. "hold %d, across %d stride(s)",
		table.concat(states, ","), #candidates, wanted, #list)

	local hits, i = {}, 1

	local function step()
		local upto = math.min(i + WORK_CHUNK - 1, #candidates)
		while i <= upto do
			local at = candidates[i]
			for _, stride in ipairs(list) do
				local last = at + 7 * stride
				if last <= size then
					local all = true
					for k = 2, 8 do
						if string.byte(bytes, at + (k - 1) * stride)
							~= states[k] then
							all = false
							break
						end
					end
					if all and #hits < MAX_HITS then
						hits[#hits + 1] = { offset = at - 1, stride = stride }
						LOGF("ITB MemProbe: the eight states are at offset %d "
							.. "(0x%x) with stride %d",
							at - 1, at - 1, stride)
					end
				end
			end
			i = i + 1
		end

		if i > #candidates then
			done(hits)
			return
		end
		modApi:scheduleHook(STEP_MS, function() pcall(step) end)
	end

	step()
end

--[[
	Names written straight into the Game object, which is where a short
	std::string keeps its characters.
--]]
local function findNamesInline(bytes, names)
	local hits = {}
	for _, name in ipairs(names) do
		local at = string.find(bytes, name, 1, true)
		if at ~= nil then
			hits[#hits + 1] = { name = name, offset = at - 1 }
			LOGF("ITB MemProbe: the name %q is written inside the Game object "
				.. "at offset %d (0x%x)", name, at - 1, at - 1)
		end
	end
	return hits
end

--[[
	Names the Game object points AT, which is where a longer std::string
	keeps them.

	Every four bytes that could be an address are offered to memedit's
	safe reader - the one its own code calls "much safer than
	getAddrString" - and whatever comes back is compared with the names.
--]]
local function findNamesByPointer(dll, bytes, base, names, done)
	local size = #bytes
	local want = {}
	for _, n in ipairs(names) do want[n] = true end

	local candidates = {}
	for at = 1, size - 3, 4 do
		local b1, b2, b3, b4 = string.byte(bytes, at, at + 3)
		local v = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
		-- Plausible heap addresses only, and never a pointer back into
		-- the stretch just read.
		if v > 0x00010000 and v < 0x7FFFFFFF then
			candidates[#candidates + 1] = { at = at, v = v }
		end
	end

	LOGF("ITB MemProbe: %d of the Game object's four-byte words could be an "
		.. "address - following each one to see whether a region name is "
		.. "behind it", #candidates)

	local hits, i = {}, 1

	local function step()
		local upto = math.min(i + PTR_CHUNK - 1, #candidates)
		while i <= upto do
			local c = candidates[i]
			local value = nil
			pcall(function()
				if dll.debug.isAddrNotPointer ~= nil
					and dll.debug.isAddrNotPointer(c.v, 32) then
					return
				end
				value = dll.debug.getAddrValue(c.v)
			end)
			if type(value) == "string" and want[value] and #hits < MAX_HITS then
				hits[#hits + 1] = { name = value, offset = c.at - 1 }
				LOGF("ITB MemProbe: the Game object points at the name %q "
					.. "from offset %d (0x%x)", value, c.at - 1, c.at - 1)
			end
			i = i + 1
		end

		if i > #candidates then
			done(hits)
			return
		end
		modApi:scheduleHook(STEP_MS, function() pcall(step) end)
	end

	step()
end

--[[
	The states at the far end of a pointer.

	Three steps, each chunked. Collect every four-byte word that could be
	an address; ask memedit which of them can actually be read; then read
	a window at each one and search it for the eight states, and for the
	names while the bytes are in hand - a region struct that holds its
	name as short text would carry it right there.
--]]
local function findStatesByPointer(dll, bytes, names, states, done)
	local size = #bytes
	local seen, words = {}, {}
	for at = 1, size - 3, 4 do
		local b1, b2, b3, b4 = string.byte(bytes, at, at + 3)
		local v = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
		if v > 0x00010000 and v < 0x7FFFFFFF and not seen[v] then
			seen[v] = true
			words[#words + 1] = { at = at, v = v }
		end
	end

	LOGF("ITB MemProbe: %d different address(es) in the Game object - "
		.. "asking memedit which of them can be read", #words)

	local readable, i, hits, namesBehind, anchors = {}, 1, {}, 0, {}

	local function readWindow(addr)
		local chars = {}
		local ok = pcall(function()
			for k = 0, WINDOW - 1 do
				local b = dll.debug.getAddrByte(addr + k)
				if type(b) ~= "number" then error("unreadable") end
				chars[#chars + 1] = string.char(b % 256)
			end
		end)
		if not ok then return nil end
		return table.concat(chars)
	end

	local function sweep()
		local n = 1
		local function step()
			local upto = math.min(n + PROBE_CHUNK - 1, #readable)
			while n <= upto do
				local c = readable[n]
				local block = readWindow(c.v)
				if block ~= nil then
					for _, hit in ipairs(statesInBlock(block, states)) do
						if #hits < MAX_HITS then
							hits[#hits + 1] = {
								fromOffset = c.at - 1, addr = c.v,
								offset = hit.offset, stride = hit.stride,
							}
							LOGF("ITB MemProbe: the eight states are at the "
								.. "far end of the pointer held at offset %d "
								.. "(0x%x): address 0x%x, %d byte(s) in, "
								.. "stride %d", c.at - 1, c.at - 1, c.v,
								hit.offset, hit.stride)
						end
					end
					for _, name in ipairs(names) do
						local found = string.find(block, name, 1, true)
						if found ~= nil then
							namesBehind = namesBehind + 1
							anchors[#anchors + 1] = {
								addr = c.v + found - 1, name = name,
							}
							LOGF("ITB MemProbe: the name %q is %d byte(s) into "
								.. "the block at 0x%x, from the pointer held "
								.. "at offset %d", name, found - 1, c.v,
								c.at - 1)
						end
					end
				end
				n = n + 1
			end

			if n > #readable then
				LOGF("ITB MemProbe: %d window(s) of %d byte(s) read behind "
					.. "pointers, %d state hit(s), %d name(s) found in them",
					#readable, WINDOW, #hits, namesBehind)
				done(hits, namesBehind, anchors)
				return
			end
			modApi:scheduleHook(STEP_MS, function() pcall(step) end)
		end
		step()
	end

	local function check()
		local upto = math.min(i + CHECK_CHUNK - 1, #words)
		while i <= upto do
			local c = words[i]
			local canRead = true
			pcall(function()
				if dll.debug.isAddrNotPointer ~= nil then
					canRead = not dll.debug.isAddrNotPointer(c.v, WINDOW)
				end
			end)
			if canRead and #readable < MAX_WINDOWS then
				readable[#readable + 1] = c
			end
			i = i + 1
		end

		if i > #words then
			LOGF("ITB MemProbe: %d of them can be read%s - reading %d byte(s) "
				.. "at each and searching for the states",
				#readable,
				(#readable >= MAX_WINDOWS) and " (capped)" or "", WINDOW)
			if #readable == 0 then
				done(hits, namesBehind, anchors)
				return
			end
			sweep()
			return
		end
		modApi:scheduleHook(STEP_MS, function() pcall(check) end)
	end

	check()
end

-- ------------------------------------------------------------------ dig

--[[
	2.13.38: DIG AROUND A NAME THAT KEEPS TURNING UP.

	His 17:31 and 17:33 runs, nearly three minutes apart, reported the
	same three lines both times:

	    the name "Renovation Complex" is 160 byte(s) into the block at
	        0x200ef608, from the pointer held at offset 32908
	    ... 132 byte(s) into the block at 0x200ef624, offset 32912
	    ... 124 byte(s) into the block at 0x200ef62c, offset 32916

	Add each address to its offset: 0x200ef608+160, 0x200ef624+132 and
	0x200ef62c+124 are all 0x200ef6a8. One place in memory, reached
	through three pointers that sit in three consecutive words of the
	Game object - and in the same place in both runs, which is exactly
	what the phantom state hit was not.

	So the name of a region is reachable. The question becomes whether
	the other seven are beside it and whether the state sits at a fixed
	distance from each name.

	This pass answers it with the names as anchors, which is what makes
	it trustworthy. The blind search compared sixty million
	combinations; this one, once the eight names are located, tests
	about four thousand offsets, and a match means the same distance
	from EVERY one of the eight names holds exactly that region's
	state. That cannot happen by accident.
--]]
local SPAN_BEFORE = 16384
local SPAN_AFTER  = 32768
local FIELD_RANGE = 2048
--[[
	2.13.40: how much of the memory around each name goes into the log.
	Enough to carry the whole struct either side of the name field.
--]]
local DUMP_BEFORE = 64
local DUMP_AFTER = 112
local MAX_ANCHORS = 3

--[[
	A stretch of memory, read in chunks, ASKED FOR BLOCK BY BLOCK.

	2.13.39: THIS CRASHED HIS GAME, AND THIS IS WHY.

	2.13.38 read 48k from an address without asking whether any of it
	could be read. His 17:47 log simply stops, mid-dig, on the third
	neighbourhood:

	    DIG at 0x1b5178f8 ("Corporate HQ" sits here), reading from
	        0x1b5138f8, 0 byte(s) unreadable
	    DIG   region 0 "Corporate HQ" at 0x1b5178f8
	    ... seven of the eight names ...
	    DIG - 1 of the eight name(s) are not in this span
	    (and nothing more - the process was gone)

	"0 byte(s) unreadable" was the warning I should have read: every
	single byte came back, which means the dll does not check - it reads
	the address it is given. A pcall cannot catch that. When the span
	walked off the end of a heap block into memory Windows had not
	mapped, the game died on the spot.

	The guard was there all along and the window pass above already uses
	it: memedit's isAddrNotPointer says whether a range can be read, and
	896 windows went through it in that same log without trouble. So
	every block is asked about before it is touched, and a block that
	says no is filled with zeros and counted instead of read.
--]]
local BLOCK = 1024

local function readSpan(dll, from, len, done)
	local parts, at, holes = {}, 0, 0

	local function step()
		local upto = math.min(at + READ_CHUNK, len)
		local get = dll.debug.getAddrByte
		local guard = dll.debug.isAddrNotPointer

		while at < upto do
			local take = math.min(BLOCK, upto - at)
			local base = from + at

			--[[
				No guard means no reading: without a way to ask, a wide
				read is a coin flip with the whole process. The window
				pass needs the same tool, so if it is missing there is
				nothing to do here either.
			--]]
			local safe = false
			if guard ~= nil then
				local ok, no = pcall(guard, base, take)
				safe = ok and (no == false)
			end

			if safe then
				local chars = {}
				for k = 0, take - 1 do
					local okB, b = pcall(get, base + k)
					if not okB or type(b) ~= "number" then
						b = 0
						holes = holes + 1
					end
					chars[#chars + 1] = string.char(b % 256)
				end
				parts[#parts + 1] = table.concat(chars)
			else
				parts[#parts + 1] = string.rep("\0", take)
				holes = holes + take
			end

			at = at + take
		end

		if at >= len then
			done(table.concat(parts), holes)
			return
		end
		modApi:scheduleHook(STEP_MS, function() pcall(step) end)
	end

	step()
end

--[[
	2.13.40: an array the Game object owns.

	A std::vector is three pointers in a row: where its elements begin,
	where they end, and where the room for them ends. His 18:05 log held
	three in a row at Game offsets 504, 508 and 512 - 0x1bd0fe48,
	0x1bd0fe68 and 0x1bd0fe6c. The middle one is 32 bytes past the first,
	which is exactly eight elements of four bytes, and the island has
	exactly eight regions.

	So every such triple is written down, and an eight-element one has
	its elements read and followed, because that is what a vector of
	eight region pointers would look like from outside.
--]]
local VEC_MAX_ELEMENTS = 64
local VEC_MAX_TRIPLES = 40

local function findVectorTriples(dll, bytes, names, done)
	local size = #bytes
	local words = {}
	for at = 1, size - 3, 4 do
		local b1, b2, b3, b4 = string.byte(bytes, at, at + 3)
		words[#words + 1] = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
	end

	local function plausible(v)
		return v ~= nil and v > 0x00010000 and v < 0x7FFFFFFF
	end

	local triples = {}
	for i = 1, #words - 2 do
		local a, b, c = words[i], words[i + 1], words[i + 2]
		if plausible(a) and plausible(b) and plausible(c)
			and b >= a and c >= b
			and (b - a) % 4 == 0
			and (b - a) >= 4
			and (b - a) <= VEC_MAX_ELEMENTS * 4
			and (c - b) <= VEC_MAX_ELEMENTS * 4
			and #triples < VEC_MAX_TRIPLES then
			triples[#triples + 1] = {
				offset = (i - 1) * 4, begins = a, ends = b, cap = c,
				count = (b - a) / 4,
			}
		end
	end

	LOGF("ITB MemProbe: VECTOR - %d place(s) in the Game object hold three "
		.. "addresses in a row that could be a vector of 1 to %d "
		.. "four-byte elements", #triples, VEC_MAX_ELEMENTS)

	local eights = {}
	for _, t in ipairs(triples) do
		LOGF("ITB MemProbe: VECTOR   offset %d (0x%x): begins 0x%x, ends "
			.. "0x%x, room to 0x%x - %d element(s)%s",
			t.offset, t.offset, t.begins, t.ends, t.cap, t.count,
			(t.count == 8) and "  <-- eight, like the regions" or "")
		if t.count == 8 then eights[#eights + 1] = t end
	end

	if #eights == 0 then
		LOG("ITB MemProbe: VECTOR - none of them holds eight elements")
		done(0)
		return
	end

	local want = {}
	for _, n in ipairs(names) do want[n] = true end

	local n, named = 1, 0

	local function nextEight()
		if n > #eights then
			done(named)
			return
		end
		local t = eights[n]
		n = n + 1

		readSpan(dll, t.begins, 32, function(block, holes)
			if holes >= 32 then
				LOGF("ITB MemProbe: VECTOR   offset %d - its elements could "
					.. "not be read", t.offset)
				nextEight()
				return
			end
			local parts = {}
			for k = 0, 7 do
				local b1, b2, b3, b4 = string.byte(block, k * 4 + 1,
					k * 4 + 4)
				local v = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
				local note = ""
				pcall(function()
					if not plausible(v) then return end
					local str = dll.debug.getAddrValue(v)
					if type(str) == "string" and #str > 0 then
						if want[str] then
							note = string.format(" = %q A REGION NAME", str)
							named = named + 1
						elseif #str < 40 then
							note = string.format(" = %q", str)
						end
					end
				end)
				parts[#parts + 1] = string.format("[%d] 0x%x%s", k, v, note)
			end
			LOGF("ITB MemProbe: VECTOR   offset %d holds: %s", t.offset,
				table.concat(parts, ", "):sub(1, 900))
			nextEight()
		end)
	end

	nextEight()
end

function ITBMemProbe.dig(dll, truth, anchors, done)
	if type(anchors) ~= "table" or #anchors == 0 then
		done(false)
		return
	end
	if type(truth.named) ~= "table" or #truth.named < 8 then
		LOG("ITB MemProbe: DIG skipped - fewer than eight named regions")
		done(false)
		return
	end

	-- One dig per neighbourhood: three pointers to the same string are
	-- one place, not three.
	local picked, seen = {}, {}
	for _, a in ipairs(anchors) do
		local bucket = math.floor(a.addr / 4096)
		if not seen[bucket] and #picked < MAX_ANCHORS then
			seen[bucket] = true
			picked[#picked + 1] = a
		end
	end

	LOGF("ITB MemProbe: DIG - %d name sighting(s) in %d neighbourhood(s); "
		.. "reading %d byte(s) around each", #anchors, #picked,
		SPAN_BEFORE + SPAN_AFTER)

	local n, anyFound = 1, false
	local bestHave, bestStructs, foundState = 0, 0, false
	local bestLua = 0

	local function nextAnchor()
		if n > #picked then
			done(anyFound, bestHave, bestStructs, foundState, bestLua)
			return
		end
		local a = picked[n]
		n = n + 1

		local from = a.addr - SPAN_BEFORE
		if from < 0x10000 then from = 0x10000 end
		local len = SPAN_BEFORE + SPAN_AFTER

		readSpan(dll, from, len, function(span, holes)
			LOGF("ITB MemProbe: DIG at 0x%x (%q sits here), reading from "
				.. "0x%x, %d byte(s) unreadable",
				a.addr, a.name, from, holes)

			--[[
				Where each region's name sits in this span. First
				sighting only: a name can appear more than once, and the
				first is as good an anchor as any as long as every
				region is anchored the same way.
			--]]
			local at, missing, viaPointer = {}, {}, {}
			local indexOfName = {}
			for _, r in ipairs(truth.named) do indexOfName[r.name] = r.index end

			for _, r in ipairs(truth.named) do
				local hit = string.find(span, r.name, 1, true)
				if hit ~= nil then
					at[r.index] = hit
					LOGF("ITB MemProbe: DIG   region %d %q at 0x%x",
						r.index, r.name, from + hit - 1)
				else
					missing[#missing + 1] = r.name
				end
			end

			local size = #span
			local function byteAt(i)
				if i < 1 or i > size then return nil end
				return string.byte(span, i)
			end
			local function intAt(i)
				if i < 1 or i + 3 > size then return nil end
				local b1, b2, b3, b4 = string.byte(span, i, i + 3)
				return b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
			end
			local function le32(v)
				return string.char(v % 256,
					math.floor(v / 256) % 256,
					math.floor(v / 65536) % 256,
					math.floor(v / 16777216) % 256)
			end

			--[[
				2.13.40: the name a struct keeps somewhere else.

				Seven of his eight names are 15 characters or fewer.
				"Renovation Complex" is 18. MSVC's std::string keeps up
				to 15 characters inside itself and puts 16 or more in a
				block of its own, leaving a pointer to that block where
				the characters would have been. Both of his logs say
				exactly that: the long name is the one the Game object
				points AT, and the one name missing from the stretch
				that holds the other seven.

				So a region whose name is not written in this stretch
				may still have its struct here, holding the pointer
				instead. That pointer sits where the characters would
				start, so a hit counts as the same kind of position as a
				name and goes in the same table.
			--]]
			for _, a in ipairs(anchors) do
				local idx = indexOfName[a.name]
				if idx ~= nil and at[idx] == nil and a.addr ~= nil then
					local hit = string.find(span, le32(a.addr), 1, true)
					if hit ~= nil then
						at[idx] = hit
						viaPointer[idx] = true
						for k = #missing, 1, -1 do
							if missing[k] == a.name then
								table.remove(missing, k)
							end
						end
						LOGF("ITB MemProbe: DIG   region %d %q is not written "
							.. "here, but a pointer to it (0x%x) is, at 0x%x "
							.. "- so this region's struct is in this stretch "
							.. "as well", idx, a.name, a.addr,
							from + hit - 1)
					end
				end
			end

			local have = 0
			for _ in pairs(at) do have = have + 1 end
			if #missing > 0 then
				LOGF("ITB MemProbe: DIG - %d of the eight regions are here, %d "
					.. "are not (%s)", have, #missing,
					table.concat(missing, ", "):sub(1, 200))
			else
				LOG("ITB MemProbe: DIG - ALL EIGHT REGIONS ARE IN THIS STRETCH")
			end
			if have < 6 then
				nextAnchor()
				return
			end
			anyFound = true
			if have > bestHave then bestHave = have end

			--[[
				2.13.39: the names are not an array of their own.

				His 17:47 span held seven of them, and sorted by address
				they go 0x1b5178f8, 0x1b517a10, 0x1b518050, 0x1b518140,
				0x1b518230, 0x1b5184b0, 0x1b5184d8 - gaps of 280, 1600,
				240, 240, 640 and 40 bytes, in the order 0, 1, 3, 7, 4,
				5, 6. The 18:05 span held seven too, at gaps of 320,
				840, 600, 80, 120 and 80 - every one a multiple of 40.
			--]]
			local function spanOrder(pos, what)
				local list = {}
				for index, p in pairs(pos) do
					list[#list + 1] = { index = index, p = p }
				end
				table.sort(list, function(a, b) return a.p < b.p end)
				local parts, prev = {}, nil
				for _, e in ipairs(list) do
					parts[#parts + 1] = string.format("region %d at 0x%x%s",
						e.index, from + e.p - 1,
						(prev == nil) and ""
							or string.format(" (+%d)", e.p - prev))
					prev = e.p
				end
				LOGF("ITB MemProbe: DIG   %s in address order: %s", what,
					table.concat(parts, ", "):sub(1, 700))
			end

			spanOrder(at, "the regions")

			--[[
				2.13.40: proof that each position is a std::string, and
				therefore a field of something rather than a loose copy.

				An MSVC std::string carries its length 16 bytes after
				the characters begin and its capacity 4 bytes after
				that. For a name kept inside the string the capacity is
				always 15. For a name kept in its own block it is at
				least the length. Either way, if those two numbers are
				right, the name is a field and the struct around it
				starts a fixed distance before it.
			--]]
			--[[
				2.13.41: Lua's own string table, which is what all of
				this has been finding.

				His 18:19 dump settled it. Every name sat in a 40-byte
				slot with its length in the four bytes immediately
				before the characters, and its neighbours were
				"current_squad", "Squad_Mist_1", "Myra Kirby",
				"quest_tracker", "iKillCount", "iUndoPower",
				"primary_damaged", "Mission1", "Mission4". That is the
				table of interned strings inside Lua: a Lua 5.1 string
				is a 16-byte header - next, type, mark, reserved, hash,
				length - and then the characters.

				So these are the strings RegionData itself holds, which
				the mod can already read in Lua. They are not the
				game's region structs, there is no state near them, and
				a probe that reports them as a find is lying. It now
				says what they are.
			--]]
			local luaStrings = 0
			for _, r in ipairs(truth.named) do
				local p = at[r.index]
				if p ~= nil and intAt(p - 4) == #r.name then
					luaStrings = luaStrings + 1
				end
			end
			if luaStrings >= 6 then
				LOGF("ITB MemProbe: DIG - %d of these are Lua's own interned "
					.. "strings: the four bytes before the characters hold "
					.. "the length, which is a Lua string header, not a "
					.. "region. This stretch is Lua's string table and "
					.. "holds no state", luaStrings)
			end

			local sigOk = 0
			for _, r in ipairs(truth.named) do
				local p = at[r.index]
				if p ~= nil then
					local len, cap = intAt(p + 16), intAt(p + 20)
					local ok = (len == #r.name) and (cap ~= nil)
						and (cap >= #r.name) and (cap < 0x10000)
					if ok then sigOk = sigOk + 1 end
					LOGF("ITB MemProbe: DIG   region %d %q (%d char%s%s) - "
						.. "length field %s, capacity field %s%s",
						r.index, r.name, #r.name,
						(#r.name == 1) and "" or "s",
						viaPointer[r.index] and ", in its own block" or "",
						tostring(len), tostring(cap),
						ok and " - a std::string, so this is a field"
							or " - not a std::string of the expected shape")
				end
			end
			LOGF("ITB MemProbe: DIG - %d of %d position(s) carry a "
				.. "std::string's own length and capacity", sigOk, have)
			if sigOk > bestStructs then bestStructs = sigOk end
			if luaStrings > bestLua then bestLua = luaStrings end

			--[[
				2.13.40: the bytes themselves.

				Every search so far has asked a yes-or-no question and
				been told no. So the probe now writes down what is
				actually there - 64 bytes before each name and 112
				after - and the struct can be read off the log instead
				of guessed at.
			--]]
			for _, r in ipairs(truth.named) do
				local p = at[r.index]
				if p ~= nil then
					local a1 = p - DUMP_BEFORE
					if a1 < 1 then a1 = 1 end
					local a2 = p + DUMP_AFTER
					if a2 > size then a2 = size end
					local out = {}
					for i = a1, a2 do
						out[#out + 1] = string.format("%02x",
							string.byte(span, i))
					end
					LOGF("ITB MemProbe: DUMP region %d from 0x%x, the name "
						.. "starts %d byte(s) in: %s", r.index,
						from + a1 - 1, p - a1, table.concat(out))
				end
			end

			local ptr = {}
			for index, p in pairs(at) do
				local addr = from + p - 1
				local hit = string.find(span, le32(addr), 1, true)
				if hit ~= nil then ptr[index] = hit end
			end

			local ptrCount = 0
			for _ in pairs(ptr) do ptrCount = ptrCount + 1 end
			if ptrCount > 0 then
				LOGF("ITB MemProbe: DIG - %d of those positions are pointed "
					.. "at from inside this stretch", ptrCount)
				spanOrder(ptr, "the pointers to them")
			else
				LOG("ITB MemProbe: DIG - nothing in this stretch points at "
					.. "any of them, which is what a name written in place "
					.. "rather than allocated looks like")
			end

			--[[
				One distance that holds every region's own state, from
				the names and from the pointers to them. Only the
				regions actually anchored are required, and at least six
				of them, which is still far past coincidence: each has
				to hold ITS OWN state, not just some state.

				2.13.40: when no distance holds every state, the best
				distance is reported anyway, with how many it got. The
				saved states come from a snapshot that can be out of
				date by a mission, so six of eight may be all there is
				to match.
			--]]
			local function constantOffset(pos, what)
				local hits, best, bestOff, bestHow = 0, 0, nil, nil
				for _, how in ipairs({ { "a byte", byteAt },
					{ "a four-byte number", intAt } }) do
					local label, read = how[1], how[2]
					for off = -FIELD_RANGE, FIELD_RANGE do
						local agree, n = 0, 0
						for _, r in ipairs(truth.named) do
							local p = pos[r.index]
							if p ~= nil then
								n = n + 1
								if read(p + off) == r.state then
									agree = agree + 1
								end
							end
						end
						if agree == n and n >= 6 then
							hits = hits + 1
							LOGF("ITB MemProbe: DIG - THE STATE IS %s %d "
								.. "byte(s) from %s: all %d of them hold "
								.. "their own state there", label, off, what,
								n)
						end
						if agree > best then
							best, bestOff, bestHow = agree, off, label
						end
					end
				end
				if hits == 0 then
					LOGF("ITB MemProbe: DIG - no single distance from %s "
						.. "holds every state, within %d byte(s) either "
						.. "side. The closest was %s %s byte(s) away, where "
						.. "%d of them held their own state",
						what, FIELD_RANGE, tostring(bestHow),
						tostring(bestOff), best)
				end
				return hits
			end

			if constantOffset(at, "each region's name") > 0 then
				foundState = true
			end
			if ptrCount >= 6 and constantOffset(ptr,
				"each pointer to a name") > 0 then
				foundState = true
			end

			nextAnchor()
		end)
	end

	nextAnchor()
end

-- --------------------------------------------------------------- control

--[[
	2.13.37: A CONTROL, ASKED FIRST, SO THE ANSWER CAN BE TRUSTED.

	    "how can we check if your method is right? can we do the same in
	     a part that memedit works and test it to be sure that your
	     method is working?"

	Exactly right, and it is the question his last log needed. That log
	reported ten state hits once and none three times, and the ten all
	resolved to the same single byte - 0x2d789088 plus 661, 0x2d789094
	plus 649, 0x2d789058 plus 709 are all 0x2d78931D - so it was one
	accidental match seen through ten pointers, gone twenty-five seconds
	later. "Found nothing" means nothing at all until the method has
	been shown to find something that IS there.

	Grid defence is the thing that is there. memedit's stored
	calibration for this version says

	    ["game"] = { ["Resist"] = { 49524, 2, 0 } }

	- grid defence sits 49524 bytes into the Game object - and the game
	answers the same number through Game:GetResist(), which this mod
	already speaks on the island map. So the probe can check itself
	against a fact it did not invent:

	  1. memedit's own file says which offset to look at - no number
	     hardcoded here, so this keeps working on another version
	  2. the four bytes at that offset, taken from the very block the
	     probe just read, must equal what GetResist says
	  3. the whole-object search for that number must find it at that
	     offset, among wherever else it sits

	If all three hold, the probe is reading the right memory and
	searching it correctly, and "the regions are not here" is worth
	something. If any fails, the region answer is worthless and the log
	says so instead.
--]]
function ITBMemProbe.control(bytes)
	local offset, live = nil, nil

	pcall(function()
		local me = rawget(_G, "memedit")
		local saved = me and me:loadAddressesFromFile() or nil
		local entry = type(saved) == "table" and type(saved.game) == "table"
			and saved.game.Resist or nil
		if type(entry) == "table" then offset = tonumber(entry[1])
		elseif type(entry) == "number" then offset = entry end
	end)

	pcall(function()
		local game = rawget(_G, "Game")
		if game ~= nil then live = game:GetResist() end
	end)

	if offset == nil then
		LOG("ITB MemProbe: CONTROL cannot run - memedit has no stored offset "
			.. "for grid defence on this version, so there is nothing known "
			.. "to check the method against")
		return nil
	end
	if type(live) ~= "number" then
		LOGF("ITB MemProbe: CONTROL cannot run - the game did not answer "
			.. "GetResist (%s)", tostring(live))
		return nil
	end

	LOGF("ITB MemProbe: CONTROL - memedit says grid defence sits %d byte(s) "
		.. "into the Game object, and the game says it is %d",
		offset, live)

	if offset + 4 > #bytes then
		LOGF("ITB MemProbe: CONTROL FAILED - that offset is past the %d "
			.. "byte(s) read", #bytes)
		return false
	end

	local b1, b2, b3, b4 = string.byte(bytes, offset + 1, offset + 4)
	local read = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216

	if read ~= live then
		LOGF("ITB MemProbe: CONTROL FAILED - the bytes there read %d, not "
			.. "%d. The probe is not reading the memory it thinks it is, so "
			.. "nothing else in this run means anything", read, live)
		return false
	end
	LOGF("ITB MemProbe: CONTROL - the four bytes at %d read %d, the same as "
		.. "the game says: the probe is reading the right memory",
		offset, read)

	--[[
		And the search over those same bytes has to find it there. A
		small number sits in a great many places in 64k, so the count is
		not the point; whether the known offset is among them is.
	--]]
	local found, where = 0, false
	for at = 1, #bytes - 3 do
		local c1, c2, c3, c4 = string.byte(bytes, at, at + 3)
		if c1 + c2 * 256 + c3 * 65536 + c4 * 16777216 == live then
			found = found + 1
			if at - 1 == offset then where = true end
		end
	end

	if not where then
		LOGF("ITB MemProbe: CONTROL FAILED - the search found %d as a "
			.. "four-byte number in %d place(s), but not at %d, where it "
			.. "demonstrably is. The search itself is wrong",
			live, found, offset)
		return false
	end

	LOGF("ITB MemProbe: CONTROL PASSED - %d sits in %d place(s) in the "
		.. "object and %d is one of them. The probe reads the right memory "
		.. "and the search finds a known value where it is known to be",
		live, found, offset)
	return true
end

--[[
	2.13.41: stop searching, start asking.

	Three builds of searching found nothing but Lua's own strings, and
	for a good reason: the Game object memedit hands over does not own
	the island's regions, so no amount of looking inside it will turn
	them up.

	But the game does hand Lua two things that ARE C++ objects of its
	own, and the island map has been logging both of them for weeks:

	    RegionInfo island_0_0 { type=userdata }
	    region2.player could not be read: No such operator defined

	Region_Data["island_I_R"] is built by RegionInfo() - a C++ object
	per region - and RegionData.regionN.player is a userdata with no
	Lua interface at all. memedit's getObjAddr takes exactly that kind
	of object: it is how the probe found the Game object in the first
	place.

	So this pass asks memedit where each of them lives, reads the first
	bytes of each, and tests every offset in that stretch for the
	region's own state. Eight objects of the same type, each holding
	its own state at the same offset, is the answer. Nothing found is
	the end of the road, and that is worth knowing too.
--]]
local OBJ_BYTES = 256

local function askForObjects(dll, truth, done)
	local island = 0
	pcall(function()
		local rd = rawget(_G, "RegionData")
		local n = type(rd) == "table" and tonumber(rd.island) or nil
		if n ~= nil then island = n end
	end)

	--[[
		Every region-owned object the mod can already put its hands on,
		named so the log says which is which.
	--]]
	local wanted = {}
	for _, r in ipairs(truth.named) do
		local function add(what, obj)
			if obj == nil then return end
			local t = type(obj)
			if t ~= "userdata" and t ~= "table" then return end
			wanted[#wanted + 1] = {
				index = r.index, state = r.state, obj = obj,
				what = string.format("the %s of region %d", what,
					r.index),
				kind = what,
			}
		end
		pcall(function()
			local reg = rawget(_G, "Region_Data")
			if type(reg) == "table" then
				add("RegionInfo", reg[string.format("island_%d_%d",
					island, r.index)])
			end
		end)
		pcall(function()
			local rd = rawget(_G, "RegionData")
			local row = type(rd) == "table"
				and rd[string.format("region%d", r.index)] or nil
			if type(row) == "table" then
				add("player object", rawget(row, "player"))
				add("region row", row)
			end
		end)
	end

	LOGF("ITB MemProbe: ASK - %d region object(s) the mod can already "
		.. "reach, on island %d", #wanted, island)

	if #wanted == 0 then
		LOG("ITB MemProbe: ASK - the game is handing Lua no region object "
			.. "at all right now, so there is nothing to ask about")
		done(0, nil)
		return
	end

	--[[
		An address for each, from memedit, and then its bytes. Reading
		goes through the guarded reader, so an object memedit misjudges
		costs a hole in the log and not the game.
	--]]
	local i, found, bytesOf = 1, {}, {}

	local function nextOne()
		if i > #wanted then
			--[[
				One offset that holds every region's own state. The
				objects are identified, not guessed at, so every one of
				them has to agree - there is no coincidence to allow
				for here.
			--]]
			local byKind = {}
			for _, e in ipairs(found) do
				byKind[e.kind] = byKind[e.kind] or {}
				byKind[e.kind][e.index] = e
			end

			local where = nil
			for kind, set in pairs(byKind) do
				local n = 0
				for _ in pairs(set) do n = n + 1 end
				if n >= 6 then
					for off = 0, OBJ_BYTES - 4 do
						for _, how in ipairs({ { "a byte", 1 },
							{ "a four-byte number", 4 } }) do
							local label, width = how[1], how[2]
							local all, seen = true, 0
							for _, e in pairs(set) do
								local b = bytesOf[e.addr]
								local v = nil
								if b ~= nil and off + width <= #b then
									if width == 1 then
										v = string.byte(b, off + 1)
									else
										local b1, b2, b3, b4 =
											string.byte(b, off + 1, off + 4)
										v = b1 + b2 * 256 + b3 * 65536
											+ b4 * 16777216
									end
								end
								seen = seen + 1
								if v ~= e.state then all = false break end
							end
							if all and seen >= 6 then
								where = string.format("%s %d byte(s) into "
									.. "the %s", label, off, kind)
								LOGF("ITB MemProbe: ASK - THE STATE IS %s: "
									.. "all %d of them hold their own state "
									.. "there", where, seen)
							end
						end
					end
				end
			end

			if where == nil then
				LOGF("ITB MemProbe: ASK - no offset in the first %d byte(s) "
					.. "of any of these objects holds every region's own "
					.. "state", OBJ_BYTES)
			end
			done(#found, where)
			return
		end

		local e = wanted[i]
		i = i + 1

		local addr = nil
		pcall(function() addr = dll.debug.getObjAddr(e.obj) end)
		if type(addr) ~= "number" or addr <= 0x10000 then
			LOGF("ITB MemProbe: ASK   %s - memedit cannot say where it is",
				e.what)
			nextOne()
			return
		end

		readSpan(dll, addr, OBJ_BYTES, function(block, holes)
			LOGF("ITB MemProbe: ASK   %s is at 0x%x, %d byte(s) unreadable",
				e.what, addr, holes)
			if holes >= OBJ_BYTES then
				nextOne()
				return
			end
			e.addr = addr
			bytesOf[addr] = block
			found[#found + 1] = e
			local out = {}
			for k = 1, #block do
				out[#out + 1] = string.format("%02x", string.byte(block, k))
			end
			LOGF("ITB MemProbe: ASK   %s, state %d, bytes: %s", e.what,
				e.state, table.concat(out))
			nextOne()
		end)
	end

	nextOne()
end

-- ------------------------------------------------- the mech screen

--[[
	2.13.43: THE SAME QUESTION, ASKED ABOUT A MECH INSTEAD OF A REGION.

	"what about the mech screen can we benifit from this method with it,
	 especially pilots, core installed..."

	Half of the mech screen is the same wall the regions were. The mech
	this mod reads there is SquadData.pawn0, pawn1, pawn2 - plain Lua
	tables the save file wrote - which is why mechscreen.lua has to say

	    SquadData carries no pawn tables (skip_pawns=true), so pilot
	      level and experience cannot be read on this screen

	and why the only cure today is the main menu and Continue. A Lua
	table is not a C++ object, so memedit has nothing to take hold of.

	The other half is better ground than the island ever was. A mech is
	a Pawn, and memedit was built for pawns: lua_pawn is one of its own
	source files and its scanners cover pawns, where it has no
	lua_region and no island support at all. So if the game hands Lua a
	Pawn while this screen is open, memedit can read inside it.

	Nothing in this mod has ever asked. Every GetPawn call in all 49
	modules is Board:GetPawn, which exists only inside a mission.

	So this asks, and it asks the way memedit itself works - by changing
	a value and comparing, not by hunting for one copied out of a stale
	save. Press once, install a core or spend a pip or swap a pilot,
	press again: the second press names the bytes that moved. That is
	how grid defence was found, and it does not care whether the save is
	fresh.
--]]
--[[
	2.13.44: HOW MUCH OF A PAWN TO READ.

	2.13.43 read 256 bytes and that was not enough. His 18:44 log gave
	three real Pawn objects, and in those 256 bytes:

	    +72    0, 1, 2            the pawn's own id, and its owner
	    +68    1                  its team, the same for all three
	    +148   "PunchMech",       the mech type, a std::string written
	           "TankMech",        in place, with 3 in the four bytes
	           "ArtiMech"         before it
	    +196   22    +200  31     the same for all three
	    +4,+8,+12,+104,+108,+180  pointers, different for each mech

	but health - 3, 3 and 2 in the save record - was nowhere in them.
	So the Pawn is longer than 256 bytes and the interesting fields are
	past the end of what was read. memedit's own calibration carries the
	size of a pawn; if it is not there, 1024 is read instead.
--]]
local MECH_FALLBACK = 1024

local function pawnSize()
	local n = nil
	pcall(function()
		local me = rawget(_G, "memedit")
		local out = me and me.scanner and me.scanner.output
		local vital = type(out) == "table" and out.vital or nil
		if type(vital) ~= "table" then return end
		n = tonumber(vital.size_pawn) or tonumber(vital.size_Pawn)
	end)
	if n ~= nil and n > 0 and n <= 65535 then return n, true end
	return MECH_FALLBACK, false
end

--[[
	Everything on this screen that could be a C++ mech, in the order of
	how likely it is to be one.
--]]
local function mechCandidates()
	local out = {}

	local function add(what, obj)
		if obj == nil then return end
		out[#out + 1] = { what = what, obj = obj, kind = type(obj) }
	end

	for i = 0, 2 do
		pcall(function()
			local g = rawget(_G, "Game")
			if g ~= nil and g.GetPawn ~= nil then
				add(string.format("Game:GetPawn(%d)", i), g:GetPawn(i))
			end
		end)
		pcall(function()
			local b = rawget(_G, "Board")
			if b ~= nil and b.GetPawn ~= nil then
				add(string.format("Board:GetPawn(%d)", i), b:GetPawn(i))
			end
		end)
		pcall(function()
			local sd = rawget(_G, "SquadData")
			local row = type(sd) == "table"
				and sd[string.format("pawn%d", i)] or nil
			if row == nil then return end
			add(string.format("SquadData.pawn%d", i), row)
			if type(row) ~= "table" then return end
			--[[
				A field of the saved record that is a userdata is a C++
				object the save did not flatten, which is exactly what
				this pass is looking for.
			--]]
			for _, k in ipairs({ "pilot", "primary", "secondary",
				"reactor", "weapon1", "weapon2" }) do
				local v = rawget(row, k)
				if type(v) == "userdata" then
					add(string.format("SquadData.pawn%d.%s", i, k), v)
				end
			end
		end)
	end

	return out
end

--[[
	What the save record says about each mech, so the bytes in the log
	can be read against numbers we already know.
--]]
local function logSavedRecords()
	for i = 0, 2 do
		pcall(function()
			local sd = rawget(_G, "SquadData")
			local row = type(sd) == "table"
				and sd[string.format("pawn%d", i)] or nil
			if type(row) ~= "table" then
				LOGF("ITB MemProbe: MECH   SquadData.pawn%d is %s", i,
					(row == nil) and "not there" or type(row))
				return
			end
			local bits = {}
			for k, v in pairs(row) do
				local t = type(v)
				if t == "number" or t == "string" or t == "boolean" then
					bits[#bits + 1] = tostring(k) .. "=" .. tostring(v)
				else
					bits[#bits + 1] = tostring(k) .. "=<" .. t .. ">"
				end
			end
			table.sort(bits)
			LOGF("ITB MemProbe: MECH   SquadData.pawn%d holds { %s }", i,
				table.concat(bits, " "):sub(1, 600))
		end)
	end
end

--[[
	2.13.44: THE FIELDS WE ALREADY KNOW, WHICH IS WHAT MAKES THIS A
	CALIBRATION RATHER THAN A GUESS.

	The save record gives each mech's health, maximum health, id, owner,
	team and kills. If one offset in the Pawn holds every mech's own
	value for a field, that offset IS the field - the same reasoning as
	the control that stood behind the island runs, and stronger here,
	because the objects are identified rather than searched for.

	A field whose three values are all equal proves little on its own,
	so it is reported as weak. A field whose values differ and still
	lines up at one offset is the real thing.
--]]
local MECH_FIELDS = { "health", "max_health", "id", "iOwner", "iTeamId",
	"iKills" }

local function knownPerMech()
	local known = {}
	for i = 0, 2 do
		pcall(function()
			local sd = rawget(_G, "SquadData")
			local row = type(sd) == "table"
				and sd[string.format("pawn%d", i)] or nil
			if type(row) ~= "table" then return end
			local one = {}
			for _, f in ipairs(MECH_FIELDS) do
				local v = rawget(row, f)
				if type(v) == "number" then one[f] = v end
			end
			one.typeName = (type(rawget(row, "type")) == "string")
				and rawget(row, "type") or nil
			known[i] = one
		end)
	end
	return known
end

--[[
	One offset that holds every mech's own value for a field. Needs all
	the mechs that have the field, and says when their values were all
	the same anyway.
--]]
local function calibrate(bytesOf, known)
	local function intAt(by, off)
		if by == nil or off < 0 or off + 4 > #by then return nil end
		local b1, b2, b3, b4 = string.byte(by, off + 1, off + 4)
		return b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
	end
	local function byteAt(by, off)
		if by == nil or off < 0 or off >= #by then return nil end
		return string.byte(by, off + 1)
	end

	local shortest = nil
	for _, by in pairs(bytesOf) do
		if shortest == nil or #by < shortest then shortest = #by end
	end
	if shortest == nil then return 0 end

	local found = 0
	for _, field in ipairs(MECH_FIELDS) do
		local want, n, distinct = {}, 0, {}
		for i, one in pairs(known) do
			if one[field] ~= nil and bytesOf[i] ~= nil then
				want[i] = one[field]
				distinct[one[field]] = true
				n = n + 1
			end
		end
		local kinds = 0
		for _ in pairs(distinct) do kinds = kinds + 1 end
		if n < 2 then
			LOGF("ITB MemProbe: MECH   %s is known for fewer than two "
				.. "mechs, so it cannot be placed", field)
		else
			local hits = {}
			for _, how in ipairs({ { "a byte", byteAt },
				{ "a four-byte number", intAt } }) do
				local label, read = how[1], how[2]
				for off = 0, shortest - 1 do
					local all = true
					for i, v in pairs(want) do
						if read(bytesOf[i], off) ~= v then
							all = false
							break
						end
					end
					if all and #hits < 12 then
						hits[#hits + 1] = string.format("%s at +%d", label,
							off)
					end
				end
			end
			if #hits == 0 then
				LOGF("ITB MemProbe: MECH   %s (%s) is at no single offset "
					.. "in the first %d byte(s)", field,
					table.concat((function()
						local t = {}
						for i = 0, 2 do
							t[#t + 1] = (want[i] == nil) and "-"
								or tostring(want[i])
						end
						return t
					end)(), "/"), shortest)
			else
				found = found + 1
				LOGF("ITB MemProbe: MECH   %s (%s) sits at %s%s", field,
					table.concat((function()
						local t = {}
						for i = 0, 2 do
							t[#t + 1] = (want[i] == nil) and "-"
								or tostring(want[i])
						end
						return t
					end)(), "/"),
					table.concat(hits, ", "),
					(kinds < 2)
						and "  (every mech has the same value, so this is "
							.. "weak on its own)"
						or "  (the values differ, so this is the field)")
			end
		end
	end

	--[[
		And the map that let the first dump be read by hand: which
		four-byte words differ across the three mechs and which agree.
		A field that differs is per-mech; one that agrees is the class
		or the game.
	--]]
	local differ, agree = {}, {}
	for off = 0, shortest - 4, 4 do
		local seen, vals = 0, {}
		for i = 0, 2 do
			local v = intAt(bytesOf[i], off)
			if v ~= nil then
				seen = seen + 1
				vals[#vals + 1] = v
			end
		end
		if seen == 3 then
			if vals[1] == vals[2] and vals[2] == vals[3] then
				if vals[1] < 1000 and #agree < 60 then
					agree[#agree + 1] = string.format("+%d=%d", off, vals[1])
				end
			elseif #differ < 60 then
				differ[#differ + 1] = string.format("+%d", off)
			end
		end
	end
	LOGF("ITB MemProbe: MECH   word(s) that differ per mech: %s",
		table.concat(differ, " "):sub(1, 700))
	LOGF("ITB MemProbe: MECH   small word(s) the same in all three: %s",
		table.concat(agree, " "):sub(1, 700))

	return found
end

--[[
	2.13.44: THE PILOT, WHICH IS THE OTHER HALF OF WHAT HE ASKED FOR.

	The save record keeps the pilot as a Lua table, so there is no
	userdata to place. But a C++ Pawn owns its pilot, and his 18:44
	dump holds pointer-shaped words at +4, +8, +12, +104, +108 and +180
	that are different for every mech - which is what a pointer to a
	per-mech object looks like.

	So each of those is followed and what comes back is searched for
	what the screen already told us about the pilot: the id
	(Pilot_Original), the name (Ralph Karlsson) and the experience (5,
	with 50 to the next level). A hit names the pilot object and the
	offset of the field in one go.
--]]
local PILOT_WINDOW = 512

local function pilotFacts()
	local facts = { strings = {}, numbers = {} }
	for i = 0, 2 do
		pcall(function()
			local sd = rawget(_G, "SquadData")
			local row = type(sd) == "table"
				and sd[string.format("pawn%d", i)] or nil
			local pilot = (type(row) == "table")
				and rawget(row, "pilot") or nil
			if type(pilot) ~= "table" then return end
			--[[
				2.13.44: when all three pilots carry the same value -
				three fresh pilots all have id Pilot_Original - naming
				one mech's record would be a guess about which one the
				memory belongs to. So a value seen in more than one
				record is labelled without a mech number.
			--]]
			local function note(into, v, k)
				local label = string.format("pawn%d.pilot.%s", i,
					tostring(k))
				if into[v] ~= nil and into[v] ~= label then
					into[v] = string.format("pilot.%s", tostring(k))
				else
					into[v] = label
				end
			end
			for k, v in pairs(pilot) do
				if type(v) == "string" and #v >= 4 and #v < 40 then
					note(facts.strings, v, k)
				elseif type(v) == "number" and v > 0 then
					note(facts.numbers, v, k)
				end
			end
		end)
	end
	return facts
end

local function followPawnPointers(dll, bytesOf, facts, done)
	local wanted = {}
	for i, by in pairs(bytesOf) do
		local upto = math.min(#by, 256)
		for off = 0, upto - 4, 4 do
			local b1, b2, b3, b4 = string.byte(by, off + 1, off + 4)
			local v = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
			if v > 0x00010000 and v < 0x7FFFFFFF then
				wanted[#wanted + 1] = { mech = i, off = off, addr = v }
			end
		end
	end

	local anyString = next(facts.strings) ~= nil
	LOGF("ITB MemProbe: PILOT - following %d pointer-shaped word(s) from "
		.. "the three Pawns, looking for %s",
		#wanted,
		anyString and "what the screen says about the pilot"
			or "anything the pilot record names")

	if #wanted == 0 or not anyString then
		done(0)
		return
	end

	local i, hits = 1, 0

	local function step()
		if i > #wanted then
			if hits == 0 then
				LOG("ITB MemProbe: PILOT - nothing behind those pointers "
					.. "names the pilot")
			end
			done(hits)
			return
		end
		local c = wanted[i]
		i = i + 1

		readSpan(dll, c.addr, PILOT_WINDOW, function(block, holes)
			if holes >= PILOT_WINDOW then
				step()
				return
			end
			for str, where in pairs(facts.strings) do
				local at = string.find(block, str, 1, true)
				if at ~= nil then
					hits = hits + 1
					LOGF("ITB MemProbe: PILOT   mech %d, the pointer at +%d "
						.. "leads to 0x%x, and %q (%s) is %d byte(s) into "
						.. "it", c.mech, c.off, c.addr, str, where, at - 1)
				end
			end
			step()
		end)
	end

	step()
end

function ITBMemProbe.mech()
	if P.busy then
		ITBSpeech.say("The memory probe is already running.", false)
		return
	end

	local dll, restore, whyNoDll = ITBMemProbe.openDll()
	if dll == nil then
		LOGF("ITB MemProbe: MECH - cannot read memory: %s",
			tostring(whyNoDll))
		ITBSpeech.say(tostring(whyNoDll), false)
		return
	end

	P.busy = true
	P.mechSnap = P.mechSnap or {}
	local again = next(P.mechSnap) ~= nil

	LOG("ITB MemProbe: ==== does the game hand Lua a mech on this screen? ====")
	logSavedRecords()

	local size, fromMemedit = pawnSize()
	LOGF("ITB MemProbe: MECH - reading %d byte(s) of each mech, %s", size,
		fromMemedit and "the size memedit has stored for a pawn"
			or "because memedit has no pawn size stored")

	local list = mechCandidates()
	local placed, moved, userdatas = 0, 0, 0
	local bytesOf, fieldsFound, pilotHits = {}, 0, 0
	for _, c in ipairs(list) do
		if c.kind == "userdata" then userdatas = userdatas + 1 end
	end

	LOGF("ITB MemProbe: MECH - %d candidate(s) on this screen, %d of them "
		.. "a userdata (a C++ object the save did not flatten)",
		#list, userdatas)

	local i = 1

	local function finishMech()
		if restore ~= nil then pcall(restore) end
		P.busy = false

		local said
		if placed == 0 and userdatas == 0 then
			said = "The game hands Lua no mech object on this screen, only "
				.. "the tables the save file wrote. This is the same wall "
				.. "as the regions."
		elseif placed == 0 then
			said = string.format("%d mech object(s) are here, but memedit "
				.. "cannot place any of them.", userdatas)
		elseif again and moved > 0 then
			said = string.format("%d byte(s) changed since the last press, "
				.. "across %d mech object(s). The log says which.",
				moved, placed)
		elseif again then
			said = string.format("%d mech object(s) read, and nothing in "
				.. "them changed since the last press.", placed)
		elseif fieldsFound > 0 then
			said = string.format("%d mech object(s) read, and %d field the "
				.. "game already tells us lines up at one offset in all of "
				.. "them%s. Now change something - install a core, spend a "
				.. "pip, swap a pilot - and press again.", placed,
				fieldsFound,
				(pilotHits > 0) and ", and the pilot was found behind one "
					.. "of their pointers" or "")
		else
			said = string.format("%d mech object(s) read and written down. "
				.. "Now change something - install a core, spend a pip, "
				.. "swap a pilot - and press again.", placed)
		end

		LOGF("ITB MemProbe: ==== MECH: %d candidate(s), %d userdata, %d "
			.. "placed, %d byte(s) changed, %d known field(s) placed, %d "
			.. "pilot hit(s) ====", #list, userdatas, placed, moved,
			fieldsFound, pilotHits)
		LOGF("ITB MemProbe: %s", said)
		P.lastRun = said
		ITBSpeech.say(said, false)
	end

	local function nextOne()
		if i > #list then
			local n = 0
			for _ in pairs(bytesOf) do n = n + 1 end
			if n < 2 then
				finishMech()
				return
			end
			fieldsFound = calibrate(bytesOf, knownPerMech())
			followPawnPointers(dll, bytesOf, pilotFacts(),
				function(found)
					pilotHits = tonumber(found) or 0
					finishMech()
				end)
			return
		end
		local c = list[i]
		i = i + 1

		if c.kind ~= "userdata" then
			LOGF("ITB MemProbe: MECH   %s is a %s, so there is no C++ "
				.. "object to place", c.what, c.kind)
			nextOne()
			return
		end

		local addr = nil
		pcall(function() addr = dll.debug.getObjAddr(c.obj) end)
		if type(addr) ~= "number" or addr <= 0x10000 then
			LOGF("ITB MemProbe: MECH   %s is a userdata, but memedit cannot "
				.. "say where it is", c.what)
			nextOne()
			return
		end

		readSpan(dll, addr, size, function(bytes, holes)
			if holes >= size then
				LOGF("ITB MemProbe: MECH   %s is at 0x%x, and none of it "
					.. "could be read", c.what, addr)
				nextOne()
				return
			end
			placed = placed + 1

			local out = {}
			for k = 1, #bytes do
				out[#out + 1] = string.format("%02x", string.byte(bytes, k))
			end
			LOGF("ITB MemProbe: MECH   %s is at 0x%x (%d byte(s) "
				.. "unreadable): %s", c.what, addr, holes,
				table.concat(out))

			--[[
				The comparison, which is the whole point: the bytes that
				moved since the last press are the fields whatever he
				just did in the game writes to.
			--]]
			local before = P.mechSnap[addr]
			if before ~= nil and before.bytes ~= nil then
				local diffs = {}
				local n = math.min(#before.bytes, #bytes)
				for k = 1, n do
					local a, b = string.byte(before.bytes, k),
						string.byte(bytes, k)
					if a ~= b then
						moved = moved + 1
						if #diffs < 40 then
							diffs[#diffs + 1] = string.format(
								"+%d: %d -> %d", k - 1, a, b)
						end
					end
				end
				if #diffs > 0 then
					LOGF("ITB MemProbe: MECH   CHANGED in %s: %s", c.what,
						table.concat(diffs, ", "):sub(1, 700))
				else
					LOGF("ITB MemProbe: MECH   nothing changed in %s",
						c.what)
				end
			end

			P.mechSnap[addr] = { bytes = bytes, what = c.what }
			local which = tonumber(string.match(c.what, "GetPawn%((%d)%)"))
			if which ~= nil then bytesOf[which] = bytes end
			nextOne()
		end)
	end

	nextOne()
end

-- ---------------------------------------------------------------- report

local function finish(found, restore)
	if restore ~= nil then pcall(restore) end
	P.busy = false

	local inside = #found.states > 0
	local behind = #found.behind > 0
	local states = inside or behind
	local names  = (#found.inline + #found.pointed + found.namesBehind) > 0

	--[[
		2.13.37: a "nothing found" with no control behind it is not an
		answer. See ITBMemProbe.control.
	--]]
	local prefix = ""
	if found.control == false then
		prefix = "The control failed, so this run proves nothing: the probe "
			.. "could not read grid defence where memedit says it is. "
	elseif found.control == nil then
		prefix = "The control could not run, so take this with care. "
	end

	local verdict
	if found.objectState ~= nil then
		verdict = "Found it, and not by searching: the state sits at "
			.. found.objectState .. ", in an object the game already hands "
			.. "to Lua. Every region holds its own state there."
	elseif found.laidOut and found.stateFound then
		verdict = string.format("Found it. %d of the eight regions sit "
			.. "together in one stretch of memory, and every one of them "
			.. "holds its own state at the same distance from its name. "
			.. "The log says where.", found.namesInSpan)
	elseif found.laidOut and found.luaStrings >= 6 then
		verdict = "The names found in memory are Lua's own interned "
			.. "strings, which the mod can already read without memedit. "
			.. "They are not the game's region data and no state sits near "
			.. "them."
	elseif found.laidOut then
		verdict = string.format("%d of the eight regions sit together in "
			.. "one stretch of memory, %d of them with a std::string's own "
			.. "length and capacity beside the name. The state is not at "
			.. "any fixed distance from the name; the log carries the raw "
			.. "bytes around each one.",
			found.namesInSpan, found.structs)
	elseif states and names then
		verdict = "The region table is in reach, names and all. The island "
			.. "map can be read without waiting for a save."
	elseif inside then
		verdict = "The eight region states are inside the Game object, but "
			.. "none of the names. States can come live; names still wait "
			.. "for the save."
	elseif behind then
		verdict = "The eight region states are at the far end of a pointer "
			.. "the Game object holds, so they are in reach. The names were "
			.. "not found."
	elseif names then
		--[[
			2.13.42: the names found behind pointers are Lua's own
			interned strings, which the mod reads in Lua already. Five
			runs found no state anywhere. Calling that "in reach" was
			overstating it, so it no longer does.
		--]]
		verdict = "The names found are Lua's own strings, which the mod can "
			.. "already read without memedit, and no state was found "
			.. "anywhere. The regions are not reachable this way."
	else
		verdict = "The regions are neither inside the Game object nor behind "
			.. "any pointer it holds, and no region object the game hands "
			.. "Lua can be placed. Memedit cannot reach them."
	end

	LOGF("ITB MemProbe: ==== control %s: %d state hit(s) inside, %d behind "
		.. "a pointer, %d name(s) written inside, %d name(s) pointed at, "
		.. "%d name(s) in a block behind a pointer, %d in an eight-element "
		.. "vector, %d region object(s) asked about ====",
		(found.control == true) and "passed"
			or (found.control == false) and "FAILED" or "did not run",
		#found.states, #found.behind, #found.inline, #found.pointed,
		found.namesBehind, found.vectorNames, found.objects)
	LOGF("ITB MemProbe: %s%s", prefix, verdict)

	P.lastRun = prefix .. verdict
	ITBSpeech.say("Memory probe finished. " .. prefix .. verdict
		.. " The details are in the log.", false)
end

-- ------------------------------------------------------------------- run

function ITBMemProbe.run()
	if P.busy then
		ITBSpeech.say("The memory probe is already running.", false)
		return
	end

	local truth, whyNot = ITBMemProbe.truth()
	if truth == nil then
		LOGF("ITB MemProbe: nothing to search for - %s", tostring(whyNot))
		ITBSpeech.say("Nothing to search for. " .. tostring(whyNot), false)
		return
	end

	local dll, restore, whyNoDll = ITBMemProbe.openDll()
	if dll == nil then
		LOGF("ITB MemProbe: cannot read memory - %s", tostring(whyNoDll))
		ITBSpeech.say(tostring(whyNoDll), false)
		return
	end

	P.busy = true
	LOG("ITB MemProbe: ==== is the region table inside the Game object? ====")
	LOGF("ITB MemProbe: searching for states %s and the name(s) %s",
		table.concat(truth.states, ","), table.concat(truth.names, ", "))
	ITBSpeech.say("Memory probe started. It takes up to a minute and the "
		.. "game will stutter. Wait for it to speak again.", false)

	local size = GAME_SIZE_FALLBACK
	pcall(function()
		local me = rawget(_G, "memedit")
		local out = me and me.scanner and me.scanner.output
		local vital = type(out) == "table" and out.vital or nil
		local n = type(vital) == "table" and tonumber(vital.size_game) or nil
		if n ~= nil and n > 0 then size = n end
	end)

	local found = {
		states = {}, behind = {}, inline = {}, pointed = {},
		namesBehind = 0, control = nil, laidOut = false,
		namesInSpan = 0, structs = 0, stateFound = false, vectorNames = 0,
		luaStrings = 0, objects = 0, objectState = nil,
	}

	readGame(dll, size, function(bytes, why, base)
		if bytes == nil then
			LOGF("ITB MemProbe: %s", tostring(why))
			if restore ~= nil then pcall(restore) end
			P.busy = false
			ITBSpeech.say("The memory probe could not read the game. "
				.. tostring(why), false)
			return
		end

		--[[
			The control comes first: if the probe is not reading the
			memory it thinks it is, nothing after this is worth
			reading.
		--]]
		pcall(function() found.control = ITBMemProbe.control(bytes) end)

		found.inline = findNamesInline(bytes, truth.names)

		askForObjects(dll, truth, function(objects, where)
		found.objects = tonumber(objects) or 0
		found.objectState = where

		--[[
			Inside the object first, then the far end of its pointers.
			The pointer passes are the expensive ones, so they run last
			and only once the cheap searches are done.
		--]]
		findVectorTriples(dll, bytes, truth.names, function(vecNamed)
		found.vectorNames = tonumber(vecNamed) or 0
		findStates(bytes, truth.states, function(stateHits)
			found.states = stateHits

			local function behindPass()
				findStatesByPointer(dll, bytes, truth.names, truth.states,
					function(behindHits, nameCount, anchors)
						found.behind = behindHits
						found.namesBehind = tonumber(nameCount) or 0
						if found.namesBehind == 0 then
							finish(found, restore)
							return
						end
						ITBMemProbe.dig(dll, truth, anchors,
							function(laidOut, have, structs, stateFound, lua)
								found.laidOut = laidOut
								found.namesInSpan = tonumber(have) or 0
								found.structs = tonumber(structs) or 0
								found.stateFound = stateFound == true
								found.luaStrings = tonumber(lua) or 0
								finish(found, restore)
							end)
					end)
			end

			if #truth.names == 0 then
				behindPass()
				return
			end
			findNamesByPointer(dll, bytes, base, truth.names,
				function(pointerHits)
					found.pointed = pointerHits
					behindPass()
				end)
		end)
		end)
		end)
	end)
end

function ITBMemProbe.install()
	LOG("ITB MemProbe: installed - Shift+F4 asks whether the region table is "
		.. "inside the Game object")
end
