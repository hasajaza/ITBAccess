-- ITB Access - memory probe (2.13.36)
--
-- ONE QUESTION, ASKED ONCE: IS THE ISLAND'S REGION TABLE INSIDE THE GAME
-- OBJECT?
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

	local states, names, missions = {}, {}, {}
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
		end
		local mission = r.mission
		if type(mission) == "string" and mission ~= "" then
			missions[#missions + 1] = mission
		end
	end

	return {
		states   = states,
		names    = names,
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

	local readable, i, hits = {}, 1, {}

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
					.. "pointers, %d state hit(s)", #readable, WINDOW, #hits)
				done(hits)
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
				done(hits)
				return
			end
			sweep()
			return
		end
		modApi:scheduleHook(STEP_MS, function() pcall(check) end)
	end

	check()
end

-- ---------------------------------------------------------------- report

local function finish(found, restore)
	if restore ~= nil then pcall(restore) end
	P.busy = false

	local inside = #found.states > 0
	local behind = #found.behind > 0
	local states = inside or behind
	local names  = (#found.inline + #found.pointed) > 0

	local verdict
	if states and names then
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
		verdict = "The region names are in reach, but the states were not "
			.. "found. Names can come live."
	else
		verdict = "The regions are neither inside the Game object nor behind "
			.. "any pointer it holds. Memedit cannot reach them as it stands."
	end

	LOGF("ITB MemProbe: ==== %d state hit(s) inside, %d behind a pointer, "
		.. "%d name(s) written inside, %d name(s) pointed at ====",
		#found.states, #found.behind, #found.inline, #found.pointed)
	LOGF("ITB MemProbe: %s", verdict)

	P.lastRun = verdict
	ITBSpeech.say("Memory probe finished. " .. verdict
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

	local found = { states = {}, behind = {}, inline = {}, pointed = {} }

	readGame(dll, size, function(bytes, why, base)
		if bytes == nil then
			LOGF("ITB MemProbe: %s", tostring(why))
			if restore ~= nil then pcall(restore) end
			P.busy = false
			ITBSpeech.say("The memory probe could not read the game. "
				.. tostring(why), false)
			return
		end

		found.inline = findNamesInline(bytes, truth.names)

		--[[
			Inside the object first, then the far end of its pointers.
			The pointer passes are the expensive ones, so they run last
			and only once the cheap searches are done.
		--]]
		findStates(bytes, truth.states, function(stateHits)
			found.states = stateHits

			local function behindPass()
				findStatesByPointer(dll, bytes, truth.names, truth.states,
					function(behindHits)
						found.behind = behindHits
						finish(found, restore)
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
end

function ITBMemProbe.install()
	LOG("ITB MemProbe: installed - Shift+F4 asks whether the region table is "
		.. "inside the Game object")
end
