-- ITB Access - island map (0.40.0)
--
-- One corporate island split into regions. Some regions offer a mission,
-- one is the Corporate HQ, others are not yet available. Active while the
-- mod loader's game state is "Island" (modapi/gameState.lua).
--
-- Region shapes are FIXED per island: islands.lua defines every region of
-- every island in Region_Data["island_I_R"], and only region names and
-- missions change between games.
--
-- 2.10.14 settled how much of that can be used, because he asked:
-- "see if you can use lua to get the island map before relying on the
-- screenshot". The answer is most of it, but not the pixels. Fitting
-- Region_Data to the measured Archive points gives sx = 2.81*x + 538;
-- the same fit on the desert island gives sx = 1.62*x + 825. The engine
-- scales each island to the screen on its own, so no single formula turns
-- Region_Data into screen coordinates, and the CLICK POINTS still come
-- from one screenshot per island.
--
-- Everything else now comes from islands.lua and is right on every island,
-- measured or not: which region sits where (whereWords, from Region_Data)
-- and which regions border which (neighbourIndices, from Network_Island_I).
-- Both survive the zoom, because an ordering and a border list do not care
-- what scale the island is drawn at. The border list is new - it is not
-- written anywhere on the screen, a sighted player reads it off the shapes.
--
-- All four measured: Archive (Corp_Grass), R.S.T. (Corp_Desert), Pinnacle
-- (Corp_Snow) and, since 2.10.25, Detritus (Corp_Factory).
--
-- Region details come from the game's own tooltips on hover, as on the
-- world map.
--
-- Opening a region's briefing lays the mission preview panel OVER the map,
-- and clicking that panel starts the previewed mission: in the 0.39.0 log a
-- click aimed at a region hit the panel and launched the wrong mission.
--
-- 0.40.0 guarded that by blocking keys whenever the text "Start Mission"
-- was drawn - but the island map draws that text all the time, not only
-- when a briefing is open, so the arrows were blocked permanently
-- (0.53.0 session). The arrows are harmless anyway; only Enter clicks.
-- So the arrows always work, and the mod tracks for itself whether it
-- opened a briefing. The CEO's mission briefings are the lines GetPilotDialog
-- picked when the island was chosen (captured by the ceo module).
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBIslandMap = {
	active    = false,
	wasActive = false,
	focus     = 0,
	logged    = false,
	--[[
		2.13.32: which nested region keys have already refused to be
		read, so one broken key costs one line per session instead of
		one line every time the island map opens.

		His 17:56-19:02 log carries more than fifty copies of

		    ITB IslandMap: region3.player could not be read:
		        No such operator defined

		- the same key, the same error, once per region per map
		opening. RegionData's "player" field is a C++ object, not a
		Lua table, so pairs() on it will never work; repeating that
		buries the lines that matter. The first one is still written
		in full, with a count when it happens again.
	--]]
	unreadable = {},
}

local I = ITBIslandMap

--[[
	2.11.55: how the mod waits for a region's panel.

	PANEL_STEP is how often it looks; PANEL_FLOOR is the longest it
	will wait before reading whatever is there, which is the 700 ms
	that used to be paid on every region whether the panel had
	arrived or not.
--]]
--[[
	2.11.68: THE SIX BANNERS THE GAME PUTS ON A REGION PANEL, DECLARED
	ONCE AND UP HERE.

	text.lua:
	    Mission_Normal = "Vek Threat Detected!",
	    Mission_Easy   = "Defensive Shields Active!",
	    Mission_Hard   = "High Threat Detected!",
	    Mission_Final  = "The Last Stand",
	    Mission_Failed = "Region Destroyed by Vek",
	    Mission_None   = "No Vek Detected",

	The value is how much of an answer each one is, so the strongest on
	screen wins when more than one is drawn: Mission_Failed outranks
	everything, because a destroyed region can still be carrying the
	leftovers of the mission that was offered in it.

	It lives HERE, with the other constants, because the panel reader is
	six hundred lines below and the banner memory two thousand. A table
	declared beside either of them is a nil global to the other at run
	time - an error inside a pcall, so the reading would simply have gone
	quiet with nothing to show why. That trap cost 2.11.37 a whole build
	(isPoint, declared at 3866 and used at 395), and 2.11.66 repeated it
	and was caught only by a suite.
--]]
local PANEL_BANNERS = {
	Mission_Failed = 5, Mission_Final = 4, Mission_Hard = 3,
	Mission_Normal = 3, Mission_Easy = 3, Mission_None = 1,
}

--[[
	2.11.70: ask the game something without the answer being recorded as
	text on screen.

	ITBScreenText.quiet does the muting, but it must not be REQUIRED: a
	module that is missing, or an older screentext without it, would
	otherwise turn every reward enquiry into a failure and send the
	whole thing down its by-hand fallback. So the mute is used when it
	is there and the call is made plainly when it is not - the answer is
	the same either way, only the recording differs.
--]]
local function askGame(fn)
	if ITBScreenText ~= nil and ITBScreenText.quiet ~= nil then
		return ITBScreenText.quiet(fn)
	end
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end

local PANEL_STEP  = 120
local PANEL_FLOOR = 700

-- Screenshot coordinates (1920 x 1080), per corporation.
local LAYOUTS = {
	-- Region index per point. Exhibits Archive = region4, Corporate HQ =
	-- region5 and Artifact Vaults = region7 are confirmed by the names in
	-- the 0.21.0 log against the screenshot; the rest follow the relative
	-- placement of Region_Data["island_0_R"] in islands.lua (region1 is
	-- the topmost, region0 the leftmost, region6 the lowest on the left).
	Corp_Grass = {
		{ region = 4, where = "right, middle",  sx = 1222, sy = 640 },
		{ region = 5, where = "far right",      sx = 1402, sy = 640 },
		{ region = 7, where = "bottom right",   sx = 1418, sy = 900 },
		{ region = 1, where = "top",            sx = 902,  sy = 330 },
		{ region = 0, where = "left",           sx = 545,  sy = 560 },
		{ region = 2, where = "centre left",    sx = 850,  sy = 590 },
		{ region = 3, where = "centre right",   sx = 1040, sy = 560 },
		{ region = 6, where = "bottom",         sx = 893,  sy = 800 },
	},

	--[[
		The desert island, measured on its own screenshot (island 2 in the
		0.89.0 session, which reported "not been measured yet"). Its shape
		is quite different: a hook of land around a bay, with three regions
		on the left and five on the right.

		The region numbers here are a first guess. They do not need to be
		right: since 0.75.0 the mod reads the name in each region's panel
		and corrects the mapping itself, logging every correction.
	--]]
	--[[
		2.10.57: AND THE GUESS ABOVE WAS WRONG, WHICH COST HIM A MISSION.

		    "in addition now the last mission I am pressing enter but
		     nothing happens"

		His 20 October log, the last region left on this island:

		    21:43:18  region6 mission=Mission8 name=Corporate HQ state=1
		    21:43:19  Corporate HQ at the bottom left reads region6
		    21:43:48  click requested at render (753,441)
		    21:43:49  briefing - Corporate HQ ... | Region Destroyed by Vek
		    21:43:56  drew no panel from any of the four tried positions

		Render (753,441) is screenshot (1130,660) - the point this table
		called region 6. But Region_Data puts region 6 at the BOTTOM
		LEFT, and (1130,660) is centre bottom. So Enter was clicking
		region 5, Rust Beach, which his own log lists as state 3 - and
		"Region Destroyed by Vek" is Mission_Failed in text.lua, the
		briefing of a region that is gone. There was nothing there to
		start, so Enter did nothing, over and over.

		THE NUMBERING IS NOW MEASURED, by the method Pinnacle used in
		2.10.14: the eight measured points matched against
		Region_Data["island_1_R"] over all 40,320 possible assignments.

		    this mapping     mean error  35 px
		    next best        mean error  66 px
		    what was here    mean error 243 px

		35 px against regions a couple of hundred pixels across, and
		the runner-up is nearly twice as bad.

		Network_Island_1 confirms the island independently - every one
		of the eight border lists in his log matches it exactly, down to
		["0"] = {6,1} and ["7"] = {6,5,4} - and so do the game's own
		position words: under this mapping region6 is the bottom-left
		point, which is what whereWords was already calling it while the
		click went somewhere else entirely.
	--]]
	Corp_Desert = {
		{ region = 1, where = "top left",      sx = 805,  sy = 320 },
		{ region = 0, where = "left, middle",  sx = 636,  sy = 585 },
		{ region = 6, where = "bottom left",   sx = 810,  sy = 830 },
		{ region = 2, where = "top right",     sx = 1150, sy = 285 },
		{ region = 3, where = "centre",        sx = 1115, sy = 440 },
		{ region = 4, where = "right",         sx = 1365, sy = 550 },
		{ region = 5, where = "centre bottom", sx = 1130, sy = 660 },
		{ region = 7, where = "bottom right",  sx = 1190, sy = 850 },
	},

	--[[
		2.10.14: PINNACLE, AND THE FIRST ISLAND WHOSE NUMBERING WAS NOT
		GUESSED.

		    "see if you can use lua to get the island map before relying
		     on the screenshot"

		Half of it can. Each region's CLICK POINT still has to be
		measured, because the engine zooms each island separately: fitting
		islands.lua's Region_Data to the measured Archive points gives
		sx = 2.81*x + 538, and the same fit on the desert island gives
		sx = 1.62*x + 825. One transform does not serve both, so there is
		no formula that turns Region_Data into screen pixels.

		But WHICH region is which, which has been a guess on every island
		so far, does not need measuring. The eight points below were found
		by segmenting his screenshot - every patch of region colour, with
		each click point placed at the patch's deepest interior pixel
		rather than at a reward icon, so it has 29 to 111 pixels of land
		around it. Those eight points were then matched against
		Region_Data["island_2_R"] over all 40,320 possible assignments.
		This one is the best of them, by a wide margin:

		    this mapping     mean error  54 px
		    next best        mean error  83 px

		and 54 px is small against regions roughly 250 px across.

		Network_Island_2 in islands.lua agrees, independently:

		    ["1"] = {2}        top left touches the HQ and nothing else
		    ["2"] = {1,3,0}    the HQ touches it, the Tundra, the Garden
		    ["7"] = {6}        the far corner hangs off one neighbour

		which is exactly the shape on screen. Two unrelated sources, the
		same answer.

		Region 1 is the one the Combat Mech tooltip was sitting on in his
		screenshot. Its point is taken from the land below the tooltip -
		verified land, 29 px clear - rather than from the fit, which puts
		its centre at (485,375), underneath the panel and unverifiable.

		The "where" words are no longer written here. They are worked out
		from Region_Data at run time (see whereWords), so the next island
		needs eight numbers and nothing else.
	--]]
	Corp_Snow = {
		{ region = 1, sx = 470,  sy = 473 },
		{ region = 2, sx = 596,  sy = 603 },
		{ region = 0, sx = 646,  sy = 819 },
		{ region = 3, sx = 955,  sy = 599 },
		{ region = 4, sx = 1075, sy = 361 },
		{ region = 5, sx = 1135, sy = 565 },
		{ region = 6, sx = 1339, sy = 400 },
		{ region = 7, sx = 1503, sy = 598 },
	},

	--[[
		2.10.25: Detritus, the last island, from his 13:05:37 screenshot.

		The eight numbers are not eyeballed. The island is drawn as eight
		filled shapes with the game's own borders between them - land is
		(55,55,51) unavailable, (149,69,69) available, (70,92,61) the
		green HQ region - so the shapes separate cleanly and each one's
		own extent gives a point that cannot miss it. These are the
		deepest point of each shape, the furthest pixel from any of its
		edges, with 51 to 81 pixels of clearance; two of the eight are
		concave enough that their centre of area falls OUTSIDE them,
		which is why the centre was not used.

		WHICH SHAPE IS WHICH REGION, checked two ways and agreeing.

		First, islands.lua has the anchor of every region of island 3:

		    0 (9,13)    1 (77,11)   2 (175,24)   3 (250,75)
		    4 (77,88)   5 (155,100) 6 (250,136)  7 (317,144)

		Fitted against the eight measured shapes this assignment gives
		sx = 2.95x + 550, sy = 2.91y + 373 with 31 pixels of error - and
		it is the best of all 40320 ways the eight could be assigned, the
		next best being 58.

		Second, and independent of any arithmetic, Network_Island_3 says
		what each region borders, and every one of the eight matches the
		shapes on his screen:

		    0 {1,4}        the big left shape touches two things
		    1 {0,4,5,2}    Disposal Vault
		    2 {1,5,3}      Corporate HQ, the green one
		    3 {2,5,6,7}    Nanite Farms
		    4 {0,1,5}
		    5 {4,1,2,3,6}  Containment Zone J, the one in the middle,
		                   touching five
		    6 {5,3,7}
		    7 {3,6}        the small shape off to the right
	--]]
	Corp_Factory = {
		{ region = 0, sx = 555,  sy = 370 },
		{ region = 1, sx = 870,  sy = 430 },
		{ region = 2, sx = 1098, sy = 497 },
		{ region = 3, sx = 1337, sy = 669 },
		{ region = 4, sx = 743,  sy = 675 },
		{ region = 5, sx = 1098, sy = 724 },
		{ region = 6, sx = 1220, sy = 734 },
		{ region = 7, sx = 1487, sy = 727 },
	},
}

-- ------------------------------------------------ the map, out of the game

--[[
	2.10.14: WHERE EACH REGION SITS, AND WHAT IT BORDERS, FROM islands.lua.

	The game ships the whole map as data. For every island I and region R:

	    Region_Data["island_I_R"] = RegionInfo(Point(x,y), Point(ox,oy), r)
	    Network_Island_I["R"]     = { neighbouring region indices }

	Nothing in there changes between games - only the names and the
	missions do - and it covers all four islands, including the two this
	mod has never seen. So two things that used to be hand-written per
	island are now read:

	  - the position words ("top left", "centre"), which were typed out
	    beside each measured point and were wrong whenever a guessed
	    region number was wrong;
	  - which regions border which, which was not available at all. A
	    sighted player sees that at a glance.

	Both are immune to the zoom problem that stops the click points being
	computed: an ordering and a border list do not care what scale the
	island is drawn at.
--]]
local function islandIndex()
	local g = rawget(_G, "GAME")
	local n = g and tonumber(g.Island)
	-- GAME.Island counts from one, islands.lua from zero.
	if n == nil or n < 1 or n > 4 then return nil end
	return n - 1
end
ITBIslandMap.islandIndex = islandIndex

--[[
	2.10.15: THE NUMBERS ARE COPIED, BECAUSE THE OBJECT CANNOT BE READ.

	2.10.14 asked the live Region_Data for these. It is there, but what it
	holds is a C++ object built by RegionInfo(), which has no Lua
	definition anywhere in the game's scripts - and none of .loc,
	.location or [1] is the field it keeps its point in. The result, all
	through his Pinnacle log:

	    focus 1 of 17, Robotics Repair, island, mission available
	    Robotics Repair at the island reads region1

	"island" is the fallback word, so every region lost its position. A
	guess at a field name that cost him the thing it was meant to give.

	So the points are copied out of the game's own islands.lua instead,
	verbatim, below. That is not the same as the guessing this replaced:
	these are the game's constants, identical in every install and every
	game - the mod's header has said since 0.40.0 that only names and
	missions change between games - and they are now checked rather than
	assumed, because the live object is still probed on the side and any
	disagreement is logged.

	Only the first Point of each RegionInfo is kept. The second is a label
	offset and the number is a radius; neither is needed for an ordering.
--]]
local ISLAND_POINTS = {
	[0] = { [0]={21,120},  [1]={127,40}, [2]={98,139}, [3]={200,99},
	        [4]={259,118}, [5]={308,131},[6]={102,220},[7]={296,249} },
	[1] = { [0]={14,114},  [1]={33,23},  [2]={162,19}, [3]={162,70},
	        [4]={253,96},  [5]={154,145},[6]={42,199}, [7]={171,202} },
	[2] = { [0]={75,138},  [1]={9,14},   [2]={43,84},  [3]={143,53},
	        [4]={212,13},  [5]={212,92}, [6]={287,30}, [7]={341,76} },
	[3] = { [0]={9,13},    [1]={77,11},  [2]={175,24}, [3]={250,75},
	        [4]={77,88},   [5]={155,100},[6]={250,136},[7]={317,144} },
}

--[[
	What the live object actually holds, written once per session so the
	copy above can be dropped the day the right field name is known.
--]]
local function probeRegionInfo(island, index)
	if I.probed then return end
	I.probed = true
	local rd = rawget(_G, "Region_Data")
	if type(rd) ~= "table" then
		LOG("ITB IslandMap: Region_Data is not a table in this build")
		return
	end
	local info = rd[string.format("island_%d_%d", island, index)]
	local shape = { "type=" .. type(info) }
	for _, k in ipairs({ "loc", "location", "pos", "point", "p", "center",
	                     "centre", "x", "y", "size", "radius" }) do
		local v
		pcall(function() v = info[k] end)
		if v ~= nil then shape[#shape + 1] = k .. "=" .. tostring(v) end
	end
	pcall(function()
		for k in pairs(info) do shape[#shape + 1] = "key:" .. tostring(k) end
	end)
	LOGF("ITB IslandMap: RegionInfo island_%d_%d { %s }",
		island, index, table.concat(shape, " "))
end

--[[
	The island-space point of one region, or nil when the island is not
	one of the four the game ships.
--]]
local function regionPoint(island, index)
	probeRegionInfo(island, index)
	local isl = ISLAND_POINTS[island]
	local p = isl and isl[index]
	if p == nil then return nil end
	return p[1], p[2]
end
ITBIslandMap.regionPoint = regionPoint

--[[
	"top left", "centre", "bottom right" - from the island's own layout.

	Each region is placed against the spread of the other seven on that
	island, so a long thin island and a round one both get sensible words
	instead of everything landing in "centre".
--]]
function ITBIslandMap.whereWords(island, index)
	if island == nil then return nil end
	local xs, ys = {}, {}
	for r = 0, 7 do
		local x, y = regionPoint(island, r)
		if x then xs[r], ys[r] = x, y end
	end
	if xs[index] == nil then return nil end

	local minx, maxx, miny, maxy
	for r, x in pairs(xs) do
		local y = ys[r]
		minx = (minx == nil or x < minx) and x or minx
		maxx = (maxx == nil or x > maxx) and x or maxx
		miny = (miny == nil or y < miny) and y or miny
		maxy = (maxy == nil or y > maxy) and y or maxy
	end
	if maxx == minx or maxy == miny then return nil end

	local function base(r)
		local fx = (xs[r] - minx) / (maxx - minx)
		local fy = (ys[r] - miny) / (maxy - miny)
		local across = (fx < 0.34) and "left" or (fx > 0.66) and "right" or nil
		local down   = (fy < 0.34) and "top"  or (fy > 0.66) and "bottom" or nil
		if down and across then return down .. " " .. across end
		if down then return down .. " centre" end
		if across then return across .. ", middle" end
		return "centre"
	end

	--[[
		2.10.14: NO TWO REGIONS MAY SHARE A WORD.

		Nine bands over eight regions guarantees collisions. On Pinnacle
		the first cut gave regions 3 and 4 both "top centre", and a
		player arrowing round the map would hear the same place twice and
		have no way to tell which one he was on - worse than a vague word.

		So a tie is broken by where the tied regions sit relative to each
		other, which is the only thing that distinguishes them: up the
		island first, then across it.
	--]]
	local tied = {}
	local want = base(index)
	for r in pairs(xs) do
		if base(r) == want then tied[#tied + 1] = r end
	end
	if #tied < 2 then return want end

	table.sort(tied, function(a, b)
		if ys[a] ~= ys[b] then return ys[a] < ys[b] end
		return xs[a] < xs[b]
	end)
	local spread = (ys[tied[#tied]] - ys[tied[1]])
	local words2 = { "upper", "lower" }
	local words3 = { "upper", "middle", "lower" }
	if spread == 0 then
		words2 = { "left", "right" }
		words3 = { "left", "middle", "right" }
	end

	for i, r in ipairs(tied) do
		if r == index then
			local w
			if #tied == 2 then w = words2[i]
			elseif #tied == 3 then w = words3[i]
			else w = string.format("number %d of %d", i, #tied) end
			return want .. ", " .. w
		end
	end
	return want
end

--[[
	"Borders Corporate HQ, The Tundra and Pinnacle Garden", or nil.

	Nothing on the screen says this in words - a sighted player reads it
	off the shapes - but islands.lua has it exactly, in Network_Island_I,
	for all four islands. A neighbour the game has not named yet is given
	by its position instead, which is still something to steer by.
--]]
function ITBIslandMap.borderLine(it)
	if it == nil or it.kind ~= "region" or it.index == nil then return nil end
	local island = islandIndex()
	local rd = rawget(_G, "RegionData")
	local names = {}
	for _, n in ipairs(ITBIslandMap.neighbourIndices(island, it.index)) do
		local reg = type(rd) == "table" and rd["region" .. n] or nil
		local nm = type(reg) == "table" and reg.name or nil
		if (nm == nil or nm == "") and I.names then nm = I.names[n] end
		local wh = ITBIslandMap.whereWords(island, n)
		names[#names + 1] = (type(nm) == "string" and nm ~= "" and nm)
			or (wh and ("the region at the " .. wh))
			or ("region " .. n)
	end
	if #names == 0 then return nil end
	if #names == 1 then return "Borders " .. names[1] end
	return "Borders " .. table.concat(names, ", ", 1, #names - 1)
		.. " and " .. names[#names]
end

--[[
	The regions this one borders, by index, from Network_Island_I.
--]]
function ITBIslandMap.neighbourIndices(island, index)
	if island == nil then return {} end
	local net = rawget(_G, "Network_Island_" .. island)
	if type(net) ~= "table" then return {} end
	local list = net[tostring(index)] or net[index]
	if type(list) ~= "table" then return {} end
	local out = {}
	for _, v in ipairs(list) do
		local n = tonumber(v)
		if n then out[#out + 1] = n end
	end
	return out
end

--[[
	The status bar. The numbers are drawn as pictures, so they are read from
	the save instead: SquadData carries cores, money (reputation) and
	repairs, and the power grid comes from the game directly. Without them
	the mod only read the labels and their explanations, never the amounts,
	as the 0.61.0 session showed.
--]]
local function squad()
	local sd = rawget(_G, "SquadData")
	return (type(sd) == "table") and sd or nil
end

--[[
	Numbers the game draws as pictures.

	Saved people is the one figure on this bar that exists nowhere in the
	game's data - not in SquadData, not in GAME, not in RegionData, all of
	which were logged and searched. It only exists on screen, so it is read
	off the screen with Windows' own recognition.

	Measured on the island map screenshot: the figure occupies x 1383 to
	1535, y 21 to 53, so a slightly wider box is used to be safe.
--]]
local PICTURE_NUMBERS = {
	-- Measured on the island map screenshot: reputation occupies x 404 to
	-- 427, cores x 613 to 635, saved people x 1383 to 1535, all on rows
	-- 20 to 53. Slightly wider boxes are used to be safe.
	-- A lone digit in a small box defeats the recognition: saved people
	-- read correctly at 180 wide while reputation and cores, at 60, read
	-- as nothing (1.00.0 log). The icon is included and the box widened,
	-- which gives the engine something to work with; the digits are
	-- picked out of whatever comes back.
	-- 1.72.0: reputation and cores come from the screen after all.
	--
	-- They were taken from the save because a lone digit defeated
	-- recognition, and the save was at least exact - exactly a save old,
	-- which is the trouble. A player spent 3, then 1, then 2 reputation
	-- and the mod kept saying 6, because SquadData.money had not changed.
	-- The companion now reads the game's digits by their shape, so a lone
	-- digit is no obstacle, and the top bar is never out of date.
	--
	-- Measured on 1920 x 1080: the star occupies x 362 to 386 and its
	-- figure x 405 to 425; the reactor icon x 570 to 593 and its figure
	-- x 612 to 635; all on rows 20 to 51. Nothing else is drawn brightly
	-- between them, so each box has room for a figure of several digits.
	["Reputation"] = { sx = 352,  sy = 12, sw = 168, sh = 48, digits = true },
	["Cores"]      = { sx = 560,  sy = 12, sw = 150, sh = 48, digits = true },
	["People"]     = { sx = 1340, sy = 10, sw = 220, sh = 56, digits = true },
}

local function readPictureNumber(name)
	local box = PICTURE_NUMBERS[name]
	if box == nil then return false end

	--[[
		2.13.25: barPoint, because the bar is pinned to the top.

		    OCR: game (363,81) 112x32  ink -1--1, icon ends -1,
		         digits from -1 ... '' holds no figure, discarded

		Three readings in his 14:31 log, all blank, all at y 81 on a
		865-tall render. The bar is 50 render pixels tall starting at
		y 0 (images.lua:967 Boxes["top_bar"] = Rect2D(0,0,750,50)) and
		it does not move down when the window grows. 81 is 8 plus
		(865-721)/2 - the centred conversion's own error.
	--]]
	--[[
		2.13.26: THE ANCHORED READER FOR THE TWO THAT HAVE ONE.

		init.lua has had an icon-anchored route since 1.84.0 and this
		screen never used it. readBoxNumber finds the star or the core
		the figure sits beside - a measurement of the thing itself,
		taken from the game's own drawn surface - reads from there, and
		only falls back to the measured box if the icon is not up. The
		mech screen has been reading its cores that way all along, which
		is why its reading worked at 125 per cent in the same session
		where this screen's came back blank.

		It also means the mod says the figure in a sentence rather than
		the companion reading a bare number aloud, which is what
		readRegionAsk was built for.
	--]]
	local reader = (name == "Reputation" and ITBSpeech.readReputation)
		or (name == "Cores" and ITBSpeech.readCores)
		or nil
	--[[
		2.13.46: AND THE SAVED FIGURE WHEN THE BAR WILL NOT READ.

		"reputation and cores are not read now."

		His 19:17 log, fourteen attempts, every one of them blank:

		    reputation anchored to icon_stars.png at (239,13) 21x22
		    reputation on screen reads '' (anchored box)
		    reputation on screen reads '' (measured box)
		    Reputation could not be read from the top bar

		2.13.26 put the anchored reader in front of these two stops, and
		it returns nothing when the companion finds no digits. The saved
		figure was right there in SquadData the whole time - the dump in
		the same log says money=2 and cores=1 - but amountFor, which
		knows how to say it, is never reached once the reader has taken
		the stop. So the stop fell silent.

		The reader stays first, because the bar is the live figure and
		the save lags by a mission. But silence is the worst of the three
		answers, so the saved one is said when the bar gives nothing, and
		said as the saved one.
	--]]
	local function savedAmount()
		local sd = squad()
		if sd == nil then return nil end
		local field = (name == "Reputation") and "money" or "cores"
		local v = tonumber(rawget(sd, field))
		if v == nil or v < 0 or v > 9999 then return nil end
		if name == "Reputation" then
			return string.format("%d reputation, from the saved squad - the "
				.. "top bar could not be read", v)
		end
		return string.format("%d reactor core%s, from the saved squad - the "
			.. "top bar could not be read", v, (v == 1) and "" or "s")
	end

	if reader ~= nil then
		local ok = pcall(reader, function(n)
			if n == nil then
				LOGF("ITB IslandMap: %s could not be read from the top bar",
					name)
				local saved = savedAmount()
				if saved ~= nil then
					LOGF("ITB IslandMap: the saved squad answers instead - %s",
						saved)
					--[[
						2.13.47: with the reason, when the companion has
						just reported that it could not capture the
						screen at all. That is a different thing from a
						box the engine could not make sense of, and it
						is the thing that was happening in his 20:28
						session from its first reading to its last.
					--]]
					local why = ""
					if ITBSpeech.blankTail ~= nil then why = ITBSpeech.blankTail() end
					ITBSpeech.sayf("%s%s", saved, why)
				end
				return
			end
			-- 2.14.0: kept for the Resources buffer, which reads nothing
			-- off the screen itself.
			I.liveRead = I.liveRead or {}
			I.liveRead[name] = n
			if name == "Reputation" then
				ITBSpeech.sayf("%d reputation", n)
			else
				ITBSpeech.sayf("%d reactor core%s", n, (n == 1) and "" or "s")
			end
		end)
		if ok then return true end
	end

	if ITBSpeech.readRegion == nil then return false end
	local x, y = ITBSpeech.barPoint(box.sx, box.sy)
	local w, h = ITBSpeech.shotSize(box.sw, box.sh)
	ITBSpeech.readRegion(x, y, w, h, box.digits)
	return true
end

local function amountFor(name)
	-- The saved figures go stale; this brings them up to date.
	if ITBStats and ITBStats.refresh then pcall(ITBStats.refresh) end

	local sd = squad()

	--[[
		Reputation and cores come from SquadData, which is the SAVED squad:
		it only changes when the game saves, so after a mission the figures
		lagged until the player went out to the menu and back (0.93.0
		session). The game has no live getter for either - Game exposes
		only GetSquad, GetCorp, GetSector and GetPower - so the saved value
		is spoken as a fallback and the screen is read for the real one.
	--]]
	if name == "Reputation" then
		local v = sd and tonumber(sd.money)
		--[[
			1.51.0: the number the player hears goes in the log.

			The report is "reputation says 1 when it should be 2", and
			this figure comes from SquadData.money - the SAVED squad,
			which only changes when the game writes its save. Nothing in
			any log so far recorded the value, so there was no way to
			tell a stale number from a wrong one. Both the raw field and
			whether the save was re-read are written down now, and a
			second reading is taken shortly afterwards: if the two differ,
			the figure was simply early, and the fix is to wait for the
			save rather than to look somewhere else for it.
		--]]
		LOGF("ITB IslandMap: reputation read as %s (SquadData.money = %s)",
			tostring(v), tostring(sd and sd.money))
		modApi:scheduleHook(2500, function()
			pcall(function()
				if ITBStats and ITBStats.refresh then ITBStats.refresh(true) end
				local sd2 = squad()
				local v2 = sd2 and tonumber(sd2.money)
				if v2 ~= v then
					LOGF("ITB IslandMap: reputation was %s, and 2.5 seconds later "
						.. "the save says %s - the first reading was early",
						tostring(v), tostring(v2))
				else
					LOGF("ITB IslandMap: reputation still %s after a second re-read",
						tostring(v2))
				end
			end)
		end)
		return v and (v .. " reputation") or nil

	elseif name == "Cores" then
		local v = sd and tonumber(sd.cores)
		if v then
			return string.format("%d reactor core%s", v, (v == 1) and "" or "s")
		end

	elseif name == "Power grid" then
		local ok, v = pcall(function() return Game:GetPower():GetValue() end)
		if ok and type(v) == "number" then return v .. " power" end

	elseif name == "Grid defense" then
		--[[
			2.13.26: THE GAME KNOWS THIS ONE AFTER ALL.

			    "15% on grid diffence is not read"

			It was read by pointing the cursor at the bar and waiting
			for the game to draw a tooltip, which is why it said
			nothing the moment the bar was not where the mod thought.
			There is no getter for it in the game's own Lua - Game
			offers GetSquad, GetCorp, GetSector and GetPower and that
			is all - but the Mod Loader's memedit extension adds one:

			    GameClass.GetResist = function(self)
			        return memedit:require().game.getResist()
			    end

			(modLoaderExtensions/mods/memedit/functions/game.lua)

			2.13.45: and that getter does NOT return the figure the
			game draws. His 18:44 log has GetResist at 0 with the
			panel at 15, base 15. So the panel is the answer and this
			is kept only to be compared with it in the log. See the
			note at the read itself.
		--]]
		--[[ A percentage, so 0 to 100 and nothing else. memedit reads an
		     address, and an address read on a screen the scan was never
		     calibrated against can hold anything; a figure outside the
		     range is not grid defence and the tooltip is asked instead.
		     Saying a wrong number confidently is worse than saying none. --]]
		local ok, v = pcall(function() return Game:GetResist() end)
		local resist = (ok and type(v) == "number") and v or nil

		--[[
			2.13.45: GETRESIST IS NOT THE NUMBER ON THE SCREEN.

			"why I get 0% on grid diffence 0% grid diffence 15%?!!"

			His 18:44 log, one second apart:

			    grid defence is 0 per cent, from the game's own GetResist
			    Base Defense: 15 | Overpower Bonus: +0 / 25 (Next: +2)
			      | Pilot Bonus: +0
			    grid defense 15 = base 15, overpower 0, pilot 0

			The comment above this block claimed grid defence IS the
			resist percentage. It is not: GetResist answered 0 while the
			game's own panel said fifteen, with fifteen of it base. The
			memory probe's control had already shown the reading itself
			is sound - the four bytes memedit points at match GetResist
			exactly - so the number is read correctly and means
			something narrower than the total.

			Whatever it means, the game writes its own figure on the
			screen, and the screen wins. So the tooltip's total is said
			when the mod has read one, and GetResist is no longer
			announced as a percentage. It is still written to the log
			beside the parts, so the next run with an overpower bonus on
			the grid settles what it counts - and then it can be added
			to the base for a live total.
		--]]
		local grid = nil
		pcall(function()
			grid = ITBScreenText and ITBScreenText.lastGrid or nil
		end)
		if type(grid) == "table" and type(grid.total) == "number" then
			LOGF("ITB IslandMap: grid defence is %d per cent, from the "
				.. "game's own panel (base %s, overpower %s, pilot %s); "
				.. "GetResist says %s",
				grid.total, tostring(grid.base), tostring(grid.over),
				tostring(grid.pilot), tostring(resist))
			return string.format("%d per cent grid defence", grid.total)
		end

		if resist ~= nil then
			LOGF("ITB IslandMap: GetResist says %s, which is not the "
				.. "figure on the screen and is not said as one. The "
				.. "panel has not been read yet this run, so it answers "
				.. "in a moment", tostring(resist))
			return nil
		end
		LOGF("ITB IslandMap: GetResist did not answer (%s), so grid "
			.. "defence is read from the tooltip", tostring(v))
	end

	return nil
end

--[[
	family = "bar" on the five readouts: they live in the top resource bar,
	which is pinned to the top of the screen. Grid defence is read from
	the tooltip the game draws when the mouse is on it, so a stop 72
	pixels below the bar reads nothing at all - "15% on grid diffence is
	not read". The three mech rows are placed by tabPoint from the game's
	own formula and are not converted here.
--]]
local STATUS = {
	{ kind = "info", name = "Reputation",   sx = 372,  sy = 37, family = "bar" },
	{ kind = "info", name = "Cores",        sx = 582,  sy = 37, family = "bar" },
	{ kind = "info", name = "Power grid",   sx = 987,  sy = 37, family = "bar" },
	{ kind = "info", name = "Grid defense", sx = 1262, sy = 33, family = "bar" },
	{ kind = "info", name = "People",       sx = 1437, sy = 37, family = "bar" },
	--[[ The three mech tabs are not placed from a measurement: tabPoint
	     below works them out from the game's own formula. The measured
	     pair is kept so that a reader of this table sees roughly where
	     they are on screen. --]]
	{ kind = "mech", name = "Mech 1", tab = 1, sx = 150, sy = 343 },
	{ kind = "mech", name = "Mech 2", tab = 2, sx = 150, sy = 538 },
	{ kind = "mech", name = "Mech 3", tab = 3, sx = 150, sy = 733 },
}

-- ---------------------------------------------------------- which island

local function currentCorp()
	-- The CEO chosen with this island, e.g. CEO_Grass -> Corp_Grass.
	if ITBCeo and type(ITBCeo.personality) == "string" then
		local suffix = ITBCeo.personality:match("^CEO_(.+)$")
		if suffix and rawget(_G, "Corp_" .. suffix) then return "Corp_" .. suffix end
	end

	-- Otherwise the island the game tracks. GAME.Island counts from 1 while
	-- RegionData's islands count from 0: the 0.21.0 log had GAME.Island = 1
	-- on Archive, which is RegionData.island0 (Corp_Grass). Using it
	-- unshifted named the island Detritus and hid every region.
	local ok, corp = pcall(function()
		local idx = GAME and GAME.Island
		local isl = idx and RegionData and RegionData["island" .. (idx - 1)]
		return isl and isl.corporation
	end)
	if ok and type(corp) == "string" then return corp end
	return nil
end

-- V19: Accessibility-only mission status shared by the region reader and CEO.
-- GAME.Missions is an indexed mission-name array; RegionData.regionN.mission
-- holds "Mission6" for the sixth entry. Neither game table is modified.
-- V29: GAME.Missions entries are strings on the user's game build, but
-- other builds/mods can expose tables with ID. Read both without mutation.
local function missionEntryId(entry)
    if type(entry) == "string" then return entry end
    if type(entry) == "table" and type(entry.ID) == "string" then return entry.ID end
    return nil
end

--[[
	2.11.83: IS THE FINAL MISSION UP? ASKED IN ONE PLACE.

	    "when the final mission on iland unlocks it should be the only
	     avialible one, ubt I got another one which is wrong"

	Right, and the mod knew it on the very frame it got it wrong. His
	12:33:27 log, three lines apart:

	    12:33:26  open region 2, Robotics Repair - mission Survive
	              (panel nil, saved state 1)
	    12:33:26  open region 4, Corporate HQ - mission nil
	              (panel mission, saved state 2)
	    12:33:27  V30: HQ panel confirms final mission at region 4
	    12:33:27  V34: excluded FreezeBldg ... finalVisible=true
	    12:33:27  V34: excluded FreezeMines ... finalVisible=true

	briefings() has had this rule since V30 and applied it correctly -
	finalVisible=true, everything but the boss excluded. The region walk
	2.11.82 added never asked. So it listed Robotics Repair on a saved
	state of 1 with NO panel ever observed (he had not arrowed to it in
	that pass), and the save table is exactly what goes stale when the
	game locks the other regions to open the HQ.

	The rule was a local inside briefings(), which is how a second reader
	came to be written without it. It lives here now, asked by both, so
	there is one answer on the screen rather than two.

	Returns the tower's region index while the HQ panel itself says a
	mission is there AND the boss briefing has been captured - the two
	halves V30 required - and nil otherwise. Reads only; the panel
	observations it consults are cleared by the map-open handler.
--]]
function ITBIslandMap.finalMissionUp()
	local tower = ITBIslandMap.towerIndex and ITBIslandMap.towerIndex()
	if type(tower) ~= "number" then return nil end
	local verdict = ITBIslandMap.panelVerdict
		and ITBIslandMap.panelVerdict(tower) or nil
	if verdict ~= "mission" then return nil end
	local who = ITBCeo and ITBCeo.personality
	local byEvent = who and ITBCeo.lines and ITBCeo.lines[who] or nil
	if type(byEvent) ~= "table" then return nil end
	if type(byEvent.Mission_BossGeneric_Briefing) ~= "string" then return nil end
	return tower
end

local function missionRegionForBriefing(mission)
    if ITBIslandMap.regionsStale() then return nil end
    local g, rd = rawget(_G, "GAME"), rawget(_G, "RegionData")
    if type(g) ~= "table" or type(rd) ~= "table" or type(g.Missions) ~= "table" then return nil end
    local wanted = "Mission_" .. tostring(mission)
    -- V25: KillAll is a CEO dialogue event used for the playable
    -- Mission_Survive objective (kill at least five enemies). The mission
    -- list uses Survive, so a literal KillAll lookup cannot find its region.
    -- Only alias it when the actual Survive mission is assigned to a region;
    -- normal availability/state checks below still apply.
    if mission == "KillAll" then wanted = "Mission_Survive" end
    for index = 0, 7 do
        local r = rd["region" .. index]
        if type(r) == "table" and type(r.mission) == "string" then
            local number = tonumber(r.mission:match("^Mission(%d+)$"))
            if number and missionEntryId(g.Missions[number]) == wanted then return index, r end
        end
    end
    return nil
end

local function completedBriefingMission(mission)
    local index, region = missionRegionForBriefing(mission)
    if index == nil then return false end
    -- A visible panel is stronger evidence than an old save snapshot.
    if ITBIslandMap.panelVerdict then
        local verdict = ITBIslandMap.panelVerdict(index)
        if verdict == "none" or verdict == "destroyed" then return true end
        if verdict == "mission" then return false end
    end
    if region.state == 2 or region.state == 3 then return true end
    -- The CEO's mission-specific success line was captured when this mission
    -- ended. Only trust it for the battle region and this recent map visit;
    -- otherwise an older timeline's success could hide a playable mission.
    local rd = rawget(_G, "RegionData")
    local who = ITBCeo and ITBCeo.personality
    local times = who and ITBCeo.at and ITBCeo.at[who]
    local at = times and times["Mission_" .. mission .. "_Success"]
    local age = type(at) == "number" and (os.clock() - at) or nil
    if rd and tonumber(rd.iBattleRegion) == index and age and age >= 0 and age < 180 then
        return true
    end
    return false
end

-- V21: the game calls its final boss CEO line BossGeneric, although
-- the actual playable HQ mission is HornetBoss (or another boss type).
-- Match it to the live tower region rather than inventing a BossGeneric
-- region assignment. Never change the mission or any game state.
local function bossBriefingRegion()
    local g, rd = rawget(_G, "GAME"), rawget(_G, "RegionData")
    if type(g) ~= "table" or type(rd) ~= "table" or type(g.Missions) ~= "table" then return nil end
    local tower = ITBIslandMap.towerIndex and ITBIslandMap.towerIndex()
    if type(tower) ~= "number" then return nil end
    local region = rd["region" .. tower]
    if type(region) ~= "table" then return nil end
    local number = type(region.mission) == "string" and tonumber(region.mission:match("^Mission(%d+)$"))
    local entry = number and g.Missions[number]
    local id = missionEntryId(entry)
    if type(id) ~= "string" or not id:match("^Mission_.*Boss$") then return nil end
    return tower, region
end

local function recentBossSuccess()
    local who = ITBCeo and ITBCeo.personality
    local at = who and ITBCeo.at and ITBCeo.at[who]
    local t = at and at["Mission_BossGeneric_Success"]
    local age = type(t) == "number" and (os.clock() - t) or nil
    return age ~= nil and age >= 0 and age < 1800
end

-- --------------------------------------------------------------- briefings


-- Every Mission_*_Briefing line captured for this island's CEO.
--[[
	The CEO's briefings for the missions on THIS island map.

	Every briefing the CEO has ever given was listed, which grows all
	game: the 1.45.0 session heard a briefing about an offshore volcano
	causing tidal waves, for a mission that was not on the island at all.
	Its line had been captured nine minutes earlier, for an island that
	had since been replayed.

	The game fetches a briefing at the moment it creates a mission, so
	the briefings for one island map all arrive within the same instant.
	Only the newest such burst is kept - the two captured at 15:39:32
	rather than the two from 15:30:24.
--]]
-- V20: The CEO is a reader of CURRENT missions, not a history of dialogue.
-- Do not use the newest dialogue burst: a newly unlocked/failed mission can
-- generate a new burst while an older, still available mission remains valid.
local function briefings()
    local out = {}
    if not (ITBCeo and ITBCeo.personality and ITBCeo.lines) then return out end
    local who = ITBCeo.personality
    local byEvent = ITBCeo.lines[who] or {}
    local rd = rawget(_G, "RegionData")
    -- V30: after the final mission unlocks, the visible HQ panel can say
    -- Mission_Normal while RegionData still says locked and has no mission
    -- assignment. This was observed before a main-menu reload in the log.
    -- Only trust a panel observation for the current map; panel observations
    -- are cleared by the existing map-open handler. Never modify game data.
    local tower = ITBIslandMap.towerIndex and ITBIslandMap.towerIndex()
    local finalVisible = ITBIslandMap.finalMissionUp() ~= nil
    if finalVisible then
        LOGF("ITB IslandMap V30: HQ panel confirms final mission at region %s; "
            .. "using captured BossGeneric dialogue despite stale region assignment", tostring(tower))
    end
    for event, _ in pairs(byEvent) do
        local mission = type(event) == "string" and event:match("^Mission_(.+)_Briefing$")
        if mission then
            local index, region = missionRegionForBriefing(mission)
            if mission == "BossGeneric" and index == nil then
                index, region = bossBriefingRegion()
                if index == nil and finalVisible then
                    index = tower
                    region = rd and rd["region" .. tower]
                end
            end
            -- V26: The game can request Mission_Survive_Briefing and
            -- fall back to Mission_Generic_Briefing when no localized
            -- Survive-specific line exists. Only associate Generic with
            -- a live, available Survive mission on the current island.
            -- No game state is changed.
            if mission == "Generic" and index == nil then
                index, region = missionRegionForBriefing("Survive")
            end
            local verdict = index ~= nil and ITBIslandMap.panelVerdict
                and ITBIslandMap.panelVerdict(index) or nil
            -- Only a mission actually assigned to a region may be read.
            -- A verified on-screen panel overrides the stale save table.
            local available = index ~= nil and
                (verdict == "mission" or (verdict == nil and region and region.state == 1))
            -- Once the HQ panel actually confirms the boss mission, the
            -- previously captured ordinary briefings are historical. Do not
            -- suppress them based on the stale HQ save state alone.
            if finalVisible and mission ~= "BossGeneric" then
                available = false
            end
            -- V23: A brand-new island may have NO region0..region7 yet,
            -- while RegionData.island already equals GAME.Island-1.
            -- Thus regionsStale() is false even though no mapping exists.
            -- Use CEO dialogue captured after this island's Region_Names,
            -- rather than requiring a region or a 90-second expiry.
            local unassignedCurrent = false
            if not available then
                local rd = rawget(_G, "RegionData")
                local hasRegions = false
                if type(rd) == "table" then
                    for n = 0, 7 do
                        if type(rd["region" .. n]) == "table" then
                            hasRegions = true; break
                        end
                    end
                end
                if not hasRegions or ITBIslandMap.regionsStale() then
                    local times = ITBCeo.at and ITBCeo.at[who]
                    local when = times and times[event]
                    local islandStart = times and times["Region_Names"]
                    local g = rawget(_G, "GAME")
                    local exists = false
                    if type(g) == "table" and type(g.Missions) == "table" then
                        for _, id in pairs(g.Missions) do
                            if missionEntryId(id) == "Mission_" .. mission then exists = true; break end
                        end
                    end
                    -- KillAll is a game-generated briefing event, even
                    -- though its ID is not always a GAME.Missions entry.
                    if mission == "KillAll" then exists = true end
                    unassignedCurrent = exists and type(when) == "number"
                        and type(islandStart) == "number" and when >= islandStart
                    if unassignedCurrent then
                        LOGF("ITB IslandMap V26: provisional CEO briefing %s (regions not yet available)", mission)
                    end
                end
            end
            -- V33: A state=0 in RegionData is not authoritative immediately
            -- after a mission when iBattleRegion still identifies the prior
            -- battle. Preserve a CURRENT captured briefing as unconfirmed,
            -- rather than silently discarding it. Never claim that its region
            -- is playable; the visible panel remains authoritative.
            local unconfirmedCurrent = false
            if not available and not unassignedCurrent and not finalVisible
                and index ~= nil and verdict == nil and region
                and tonumber(region.state) == 0 then
                local times = ITBCeo.at and ITBCeo.at[who]
                local when = times and times[event]
                local islandStart = times and times["Region_Names"]
                local g = rawget(_G, "GAME")
                local exists = false
                if type(g) == "table" and type(g.Missions) == "table" then
                    local wanted = mission == "KillAll" and "Mission_Survive"
                        or mission == "Generic" and "Mission_Survive"
                        or "Mission_" .. mission
                    for _, entry in pairs(g.Missions) do
                        if missionEntryId(entry) == wanted then exists = true; break end
                    end
                end
                unconfirmedCurrent = exists and type(when) == "number"
                    and type(islandStart) == "number" and when >= islandStart
                if unconfirmedCurrent then
                    LOGF("ITB IslandMap V33: preserving unconfirmed CEO briefing %s "
                        .. "region=%s state=0 (panel not observed)", mission, tostring(index))
                end
            end
            local genericCurrent = true
            if mission == "Generic" then
                local times = ITBCeo.at and ITBCeo.at[who]
                local when = times and times[event]
                local islandStart = times and times["Region_Names"]
                genericCurrent = type(when) == "number" and
                    (type(islandStart) ~= "number" or when >= islandStart)
            end
            if finalVisible and mission ~= "BossGeneric" then
                unassignedCurrent = false
            end
            if (available or unassignedCurrent or unconfirmedCurrent) and genericCurrent
                and not (mission == "BossGeneric" and recentBossSuccess())
                and not completedBriefingMission(mission == "Generic" and "Survive" or mission) then
                local line = ITBCeo.line(who, event)
                if line then
                    if unconfirmedCurrent then
                        line = "Availability not yet confirmed on the region panel. " .. line
                    end
                    out[#out + 1] = { mission = mission, line = line }
                end
            else
                -- V34 diagnostic: record which eligibility gate excluded a briefing.
                -- Read-only; never change the game's region or mission tables.
                local times = ITBCeo.at and ITBCeo.at[who]
                local when = times and times[event]
                local islandStart = times and times["Region_Names"]
                local g = rawget(_G, "GAME")
                local inMissionList = false
                if type(g) == "table" and type(g.Missions) == "table" then
                    for _, entry in pairs(g.Missions) do
                        if missionEntryId(entry) == "Mission_" .. mission then
                            inMissionList = true; break
                        end
                    end
                end
                LOGF("ITB IslandMap V34: excluded CEO briefing %s region=%s state=%s panel=%s "
                    .. "inGAME=%s capturedAt=%s islandNamesAt=%s available=%s provisional=%s "
                    .. "unconfirmed=%s genericCurrent=%s completed=%s finalVisible=%s bossDone=%s",
                    tostring(mission), tostring(index), tostring(region and region.state),
                    tostring(verdict), tostring(inMissionList), tostring(when), tostring(islandStart),
                    tostring(available), tostring(unassignedCurrent), tostring(unconfirmedCurrent),
                    tostring(genericCurrent),
                    tostring(completedBriefingMission(mission == "Generic" and "Survive" or mission)),
                    tostring(finalVisible), tostring(mission == "BossGeneric" and recentBossSuccess()))
            end
        end
    end
    table.sort(out, function(a, b) return a.mission < b.mission end)
    -- V35: a briefing count is not the number of playable regions.
    -- Report both independently, using observed panels ahead of RegionData.
    -- This is diagnostic only: no navigation, game state or save is changed.
    local live, confirmed, unobserved, contradicted = 0, 0, 0, 0
    if type(rd) == "table" then
        for n = 0, 7 do
            local r = rd["region" .. n]
            if type(r) == "table" then
                local v = ITBIslandMap.panelVerdict and ITBIslandMap.panelVerdict(n)
                local saved = tonumber(r.state)
                local playable = v == "mission" or (v == nil and saved == 1)
                if playable then live = live + 1 end
                if v == "mission" then confirmed = confirmed + 1 end
                if v == nil and saved == 1 then unobserved = unobserved + 1 end
                if (v == "mission" and saved ~= 1)
                    or ((v == "none" or v == "destroyed") and saved == 1) then
                    contradicted = contradicted + 1
                    LOGF("ITB IslandMap V35: stale region %d saved=%s visible=%s; "
                        .. "using visible panel for availability", n, tostring(saved), tostring(v))
                end
            end
        end
    end
    LOGF("ITB IslandMap V35: CEO briefings=%d, playable regions=%d "
        .. "(panel-confirmed=%d, unobserved-state1=%d, disagreements=%d)",
        #out, live, confirmed, unobserved, contradicted)
    return out
end

-- ------------------------------------------------------------------ items

--[[
	Has the game written this island's regions yet?

	1.81.0. Arriving at a new island, RegionData holds nothing but the
	four island entries:

	  RegionData holds { island0=<table> island1=<table> island2=<table>
	                     island3=<table> island=-1 secret=false sector=1 }

	- no region0 to region7 at all, island still -1, sector still the one
	just left. Every position then read "name nil, state nil" and the map
	was announced as eight nameless regions. A player found the way out by
	himself: main menu, then Continue, and the next dump had all eight
	with their names, their missions and their states. The game writes
	them when it saves, and before that there is nothing to read.

	So the mod says so rather than reading out an empty map, and keeps
	looking: if they do appear on their own, the map speaks up.
--]]
--[[
	What a region is called when the arrows reach it.

	1.81.0: a region holding a mission that is not offered yet is not a
	region with no mission. A fresh island reads like this, and the
	difference matters to someone deciding where to go:

	  region0 mission=Mission3 name=The Haze        state=0
	  region4 mission=Mission4 name=Blast Bunker    state=1  player
	  region7 mission=         name=Corporate HQ    state=2

	The three with state 1 are the ones that can be attacked now, and they
	are the only ones carrying a player table. Those with state 0 have a
	mission assigned and are not offered yet; calling them "no mission"
	sent a player looking elsewhere for missions that were sitting there.
--]]
--[[
	IS THE REGION TABLE DESCRIBING THE ISLAND ON SCREEN? (2.9.6)

	"After visiting the 2nd map in the mission I got no mission on all
	regions even if they have missions, and this problem was present as
	well in the 1st map."

	RegionData had not moved. The 13 October log dumps it on island one at
	21:16 and again on island two at 21:28, and the two are identical -
	not similar, identical, down to the eight region names and their
	states:

	    21:16  GAME { Island=1 ... currentSector=1 }
	           corporation Corp_Grass
	           region0 mission= name=Corporate HQ state=2
	           ... Historic County, Preserved Farms, Remembrance Point,
	               Excavation Site, Secondary Archives, The Pasture,
	               Renovation Complex

	    21:28  GAME { Island=2 ... currentSector=2 }
	           corporation Corp_Desert
	           region0 mission= name=Corporate HQ state=2
	           ... the same eight, the same states

	A desert corporation does not name its regions after a grass one, so
	that table is the first island's, still sitting there on the second.
	RegionData says so itself: its own island and sector fields both read
	0 throughout, while the game has moved to island 2, sector 2.

	So the states cannot be trusted, and "no mission" - which is what
	every state outside 0 and 1 produces - was the mod asserting something
	it had no basis for. When the two disagree the mod now says nothing
	about the state at all, and leaves the region's own panel, which the
	game draws live when the cursor arrives, to speak for it.

	Returns false when the table can be trusted, or true and the reason.
--]]
--[[
	2.11.30: THE REGION TABLE IS STILL THE ONE FROM INSIDE THE MISSION.

	    "when I finished the mission and went back to the regions, the
	     order of regions was something, than I went to main menu than
	     loaded the game and the order of regions has changed!!"

	It did change, and the second order was the right one. His 13:54 log,
	the map as it opened after he had just secured Colonial Park:

	    RegionData holds { iBattleRegion=4 iTower=7 ... turn=0 }
	    region3 Safeguard Valley state=0
	    region4 Colonial Park   state=1 mission=Mission7
	    region6 Chronology Hall state=0

	and 13:57, after Escape, MAIN MENU, Continue:

	    RegionData holds { iTower=7 ... turn=1 }
	    region3 Safeguard Valley state=1
	    region4 Colonial Park   state=2 mission=
	    region6 Chronology Hall state=1

	Colonial Park secured and its two closed neighbours opened - the
	mission he had just finished. So the first reading was the island as
	it stood when that mission STARTED, and the list was ordered from it:
	items() puts state 1 first, so Colonial Park led the list as a
	mission still to take, and the two regions it had just opened sat at
	the back as "not open yet".

	The marker is in the table, and the mod loader names it in
	modapi/savedata.lua:

	    --  Returns a savedata table holding information about the region
	    --  the player is currently in. Returns nil when not in a mission.
	    if sourceTable and sourceTable.iBattleRegion then

	iBattleRegion is the region being fought in. Standing on the island
	map with one still set means the table is the snapshot that mission
	was started from. His 22 October log says the same thing:
	iBattleRegion=6 with turn=1 through 08:00:33, then gone with turn=2
	at 08:00:41 - the other side of a MAIN MENU click.

	The loader's game state cannot stand in for this. At 13:53:55, with
	the island already drawn, the mod logged "the loader says state
	Mission, but the island artwork is on screen", so the artwork is
	what settles whether the map is up, exactly as the key handler does
	it.

	Returns true and the region index when the live table is that
	snapshot.
--]]
function ITBIslandMap.battleSnapshot()
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then return false end
	local n = tonumber(rd.iBattleRegion)
	if n == nil then return false end

	local onMap = false
	pcall(function()
		if modApi:getGameState() == "Island" then onMap = true end
	end)
	if not onMap and ITBUiScan then
		pcall(function()
			onMap = (ITBUiScan.rectOf("strategy/islands/island_", 2) ~= nil)
		end)
	end
	-- Inside a mission the field is simply the truth about where we are.
	if not onMap then return false end

	return true, n
end

function ITBIslandMap.regionsStale()
	local rd = rawget(_G, "RegionData")
	local g = rawget(_G, "GAME")
	if type(rd) ~= "table" or type(g) ~= "table" then return false end

	local here = tonumber(g.Island)
	local says = tonumber(rd.island)
	if here == nil or says == nil then return false end

	-- GAME.Island counts from one and RegionData.island from zero.
	if says == here - 1 then return false end

	--[[
		2.10.14: AN EMPTY TABLE IS NOT A TABLE ABOUT ISLAND 0.

		Landing on Pinnacle, his log:

		    GAME holds { Island=3 currentSector=3 }
		    RegionData holds { final_region=<table> island0..island3
		                       island=-1 secret=false sector=2 }
		    region0 is nil, not a table   ... through region7
		    no usable regions for this island - the game is on island 3
		      and the region table still describes island 0

		It describes nothing. island = -1 is the game's "between
		islands", and says + 1 turned that into a confident, false claim
		about island 0 - a wrong sentence in the log is a wrong half-hour
		for whoever reads it next.
	--]]
	if says < 0 then
		return true, string.format("the game is on island %d and the "
			.. "region table is empty (island = %d), which is how it "
			.. "sits until the game next saves", here, says)
	end

	return true, string.format("the game is on island %d and the region "
		.. "table still describes island %d", here, says + 1)
end

--[[
	2.11.75: IS THERE STILL A REGION TO PLAY ON THIS ISLAND?

	The game unlocks the final mission when the island's other regions
	are done, so this is what tells a headquarters whose final mission
	is LOCKED from one whose final mission is FINISHED. Both draw the
	same panel - "No Vek Detected" - and the flag that separates them,
	RegionData.island<n>.secured, is written when the game saves and
	not before.

	Each region is asked the way everything else is: the panel verdict
	the mod has read for it, and RegionData only where there is none.
	Returns true, false, or nil when it cannot tell.
--]]
function ITBIslandMap.regionsLeft()
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then return nil end
	local tower = ITBIslandMap.towerIndex()
	local known, left = 0, 0
	for i = 0, 7 do
		if tower == nil or i ~= tower then
			local v = ITBIslandMap.panelVerdict(i)
			local row = rd["region" .. i]
			local st = (type(row) == "table") and tonumber(row.state) or nil
			if v ~= nil then
				known = known + 1
				if v == "mission" then left = left + 1 end
			elseif st ~= nil then
				known = known + 1
				if st == 1 then left = left + 1 end
			end
		end
	end
	if known == 0 then return nil end
	if left > 0 then return true end
	--[[
		Every region answered and none of them has a mission. Said as
		false only when they ALL answered: one unread region could be
		the one still to play.
	--]]
	if known >= 7 then return false end
	return nil
end

function ITBIslandMap.regionLabel(rname, where, st, hasMission, stale,
		tower)
	local label
	if rname and rname ~= "" then
		label = rname .. ", " .. where
	else
		label = "Region at the " .. where
	end

	--[[
		A stale table knows nothing about this island, so no claim is made
		from it - not "no mission" and not "mission available" either.
	--]]
	if stale then return label end

	--[[
		2.10.6: THIS MAPPING IS RIGHT. 2.10.5 TOOK IT OUT ON A WRONG READING.

		I concluded from the 14 October log that state 1 meant a region
		already done and gutted this function. He put it right in one line -
		"I was moving with up arrow key for this reason the regions were read
		in this way" - and the same log proves the mapping was correct all
		along. RegionData before and after he went to the main menu and
		pressed Continue:

		    16:00:42  region2 Sheer County   state=1  mission=Mission4
		    16:14:04  region2 Sheer County   state=2  mission=          <- secured
		    16:00:42  region4 The Blast Garden state=0 mission=Mission1
		    16:14:04  region4 The Blast Garden state=1 mission=Mission1 <- opened

		He had secured Sheer County at 16:00:30 ("REGION SECURED"). So

		    0 = not open yet      1 = mission available      2 = no mission

		and what was actually wrong is that RegionData had not been rewritten
		since before that battle - thirteen minutes describing an island he
		had already changed. The same staleness as the pilot name and
		SquadData.money, with the same cure: the game writes these on save.

		The evidence I built the wrong story on was a run of "no panel for
		Sheer County" sweeps, which I read as the game refusing to draw one.
		It draws one - 16:13:49 "Defend the Prototype Renfield Bombs" for
		that very region. The sweep was a race, not an answer. See the note
		at the retry below.
	--]]

	--[[
		2.10.57: and state 3 is a region the Vek have taken.

		His 21:43 log has QA Division, D-CM Test Site and Rust Beach all
		at state 3, and the panel for one of them read "Region Destroyed
		by Vek" - which is Mission_Failed in text.lua. Calling that "no
		mission" was true and said nothing: a region that is gone is
		worth knowing about, and the words are the game's.
	--]]
	if st == 1 then
		label = label .. (tower == true and ", final mission available" or ", mission available")
	elseif st == 0 then
		label = label .. (tower == true and ", final mission locked" or ", region locked")
	elseif st == 3 then
		local t = nil
		pcall(function()
			if ITBScreenText and ITBScreenText.raw then
				t = ITBScreenText.raw("Mission_Failed")
			end
		end)
		label = label .. ", "
			.. ((type(t) == "string" and t ~= "" and t ~= "Mission_Failed")
				and t or "destroyed by vek")
	--[[
		2.11.32: A REGION YOU HAVE TAKEN IS NOT A REGION WITH NO MISSION.

		    "is it possible to disable the regions that I already did ?
		     or maybe made them more obvious that they are done ?"

		State 2 was read out as "no mission" wherever it appeared, and
		it covers two completely different things. His 13:57 dump:

		    region4 mission= name=Colonial Park state=2 | objectives { 0=<table> }
		    region7 mission= name=Corporate HQ  state=2 | objectives {  }
		    RegionData holds { iTower=7 ... }

		region4 is the mission he had just won. region7 is the island's
		headquarters, which has no mission until the island is secured.
		Both said "no mission", so the one he had finished sounded
		exactly like the one he had never been able to enter.

		iTower is the game naming the headquarters, so the other one is
		a region he took - there is no third way to reach state 2; a
		region the vek destroy is state 3, handled above. And the words
		for it are the game's own, from text.lua:

		    Victory_Title = "Region Secured",

		which is what the screen said at 13:53:54 when he won it.
	--]]
	elseif st ~= nil then
		--[[
			2.11.75: AND A FINISHED FINAL MISSION IS NOT A LOCKED ONE.

			    "what about corpret hq? it's done, what the game rights
			     for it when it is done ?"

			The game writes nothing special for it. There is no
			headquarters string in text.lua at all: a region with
			nothing left to fight draws Mission_None, "No Vek
			Detected", whether it is locked, taken, or the final
			mission he has just finished. The only thing that separates
			them is RegionData.island<n>.secured - and that is written
			when the game saves.

			His 13:29 log, straight out of the Last Stand on island 2:

			    GAME holds { Island=2 ... }
			    RegionData holds { iBattleRegion=6 iTower=6 ...
			      island=1 ... turn=4 }
			    RegionData.island1 { corporation=Corp_Desert id=1
			      secured=false }
			    region6 mission=Mission8 name=Corporate HQ state=1

			- iBattleRegion still 6, so the whole table is the snapshot
			that mission STARTED from: state 1 because that is what it
			was when he began, and secured=false because nothing has
			been written since. His panel said "No Vek Detected", the
			mod turned that into state 2, and with secured false it read

			    Corporate HQ, bottom left, final mission locked

			which is the opposite of the truth and the harmful direction
			of it: it says he has the island still to do when he has
			just finished it.

			So the unlock rule answers instead, which is the game's own
			mechanic: the final mission opens when the island's other
			regions are done. A headquarters drawing no vek while a
			region still has a mission really is locked. One drawing no
			vek with nothing left to play is finished - the panel would
			be offering the mission otherwise, as his 16:25 log shows it
			does ("Destroy the Firefly Leader | Corporate Tower |
			Protect the Corporate Tower | Vek Threat Detected!").

			regionsLeft returns nil when it cannot tell, and then
			nothing is claimed either way.
		--]]
		local islandSecured = false
		pcall(function()
			local rd, g = rawget(_G, "RegionData"), rawget(_G, "GAME")
			local isl = type(rd) == "table" and type(g) == "table"
				and rd["island" .. tostring((tonumber(g.Island) or 1) - 1)]
			islandSecured = (type(isl) == "table" and isl.secured == true)
		end)
		local towerDone = islandSecured
		if tower == true and not towerDone and st == 2 then
			towerDone = (ITBIslandMap.regionsLeft() == false)
		end
		if st == 2 and (tower ~= true or towerDone) then
			local t = nil
			pcall(function()
				if ITBScreenText and ITBScreenText.raw then
					t = ITBScreenText.raw("Victory_Title")
				end
			end)
			label = label .. ", "
				.. ((type(t) == "string" and t ~= "" and t ~= "Victory_Title")
					and t or "region secured")
		elseif tower == true and ITBIslandMap.regionsLeft() == nil then
			--[[
				Not enough read to say whether the island's regions are
				done, so neither "locked" nor "secured" is claimed. The
				name and the position are still given, and the screen's
				own words are appended by the caller where it has them.
			--]]
		else
			label = label .. (tower == true and ", final mission locked" or ", no mission")
		end
	end
	return label
end

--[[
	Which region is the island's headquarters, as the game says.
	RegionData.iTower is the index; nil when it has not been written.
--]]
function ITBIslandMap.towerIndex()
    -- V22: iTower belongs to RegionData's island, not necessarily the map
    -- currently displayed. Never call an ordinary mission a final mission.
    if ITBIslandMap.regionsStale() then return nil end
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then return nil end
	return tonumber(rd.iTower)
end

function ITBIslandMap.regionsReady()
	--[[
		2.11.16: the save file counts, and it is asked first.

		This used to give up here when RegionData was missing, which is
		the exact state the file was brought in to answer - a new
		timeline, where the loader's copy does not exist yet. Asked
		after that bail-out, it could never be reached.
	--]]
	if type(ITBIslandMap.fileRegions) == "function"
		and ITBIslandMap.fileRegions() ~= nil then
		return true
	end

	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then return false end

	--[[
		2.9.6: A TABLE FROM ANOTHER ISLAND IS NOT THIS ISLAND'S REGIONS.

		This test only ever asked whether region0 to region7 were tables,
		and on the second island they are - they are the FIRST island's,
		left behind. So the mod sailed past the one path that already
		knows what to do about regions the game has not written, and read
		out eight stale names with "no mission" after each.

		Which is the same fault, with the same remedy the player found for
		it before: the game writes RegionData when it saves, so Escape to
		the main menu and Continue brings this island's regions in.
	--]]
	if ITBIslandMap.regionsStale() then return false end

	for i = 0, 7 do
		if type(rd["region" .. i]) == "table" then return true end
	end

	return false
end

--[[
	2.11.16: THE NAMES ARE IN THE SAVE FILE BEFORE THEY ARE IN THE MIRROR.

	    "again regions are not named untill I went to main menu and load
	     the game again"

	His 23:05 session, the same island either side of that reload:

	    23:04:55  no usable regions for this island - RegionData holds none yet
	    23:05:35  (Escape, Main Menu, Continue)
	    23:05:43  RegionData holds { iTower=1 island0=<table> ... }
	    23:05:43  region2 mission=Mission7 name=Old Town state=1

	RegionData is the mod LOADER'S copy of the save, and it is only
	refreshed when the engine saves (altered/misc.lua 194-210 schedules
	RestoreGameVariables 50ms after each SaveGame). Choosing Continue
	reloads it, which is why the names turned up then. The names were in
	the file the whole time; nothing was reading it.

	I offered to make the mod ask the game to save, and that was wrong:
	game.lua's SaveGame() does not write anything, it RETURNS the
	serialised GAME for the engine to write, and the loader's wrapper
	around it would schedule a RestoreGameVariables that ASSIGNS
	RegionData, SquadData and GameData from the file. That assignment is
	exactly what broke his game in 2.10.86. modApi's DoSaveGame cannot
	help either: "Game can only be told to save while in a mission".

	So the file is read here instead, with modApi:loadIntoEnv, which
	returns it as a table and assigns no global at all. Nothing live is
	touched, nothing is overwritten, and the worst this can do is read a
	name aloud.

	It is still only believed when it demonstrably describes THIS run,
	because at the one moment it is wanted - a brand new timeline, before
	the first save - the file on disk holds the LAST one. Three tests,
	all of which must pass:

	    the file's RegionData.island is the island the game says we are on
	    that island's corporation is the one the CEO greeted us as
	    the vek the file expects on all four islands are the vek the live
	        GAME expects

	The last is the real one. GAME.Enemies is rolled when a timeline is
	created, so two runs on the same squad and the same island still
	disagree. If it cannot be compared, the file is not used.
--]]
--[[
	2.11.30: and when it fails, WHICH step failed.

	His 13:54 log had one line for the whole of this - "the save file is
	not used for names - it could not be read" - and four things can
	produce it. Three seconds of reading replaced by a guess, every
	time. The reason now travels back with the nil.
--]]
local function readSaveFile()
	local why = nil
	local ok, env = pcall(function()
		local s = rawget(_G, "Settings")
		local prof = (type(s) == "table") and s.last_profile or nil
		if type(prof) ~= "string" or prof == "" then
			why = "the game has not said which profile is in use"
			return nil
		end
		local file = GetSavedataLocation() .. "profile_" .. prof
			.. "/saveData.lua"
		--[[
			2.11.31: fileExists does not get a veto.

			His 15:36 log, the same path 31 seconds apart:

			    15:36:10  there is no file at C:/Users/player/OneDrive/
			              Documents/My Games/Into The Breach/
			              profile_Charlie/saveData.lua
			    15:36:41  the save file holds { GAME GameData RegionData
			              SquadData }

			Nothing created that file in between - he pressed Escape and
			clicked MAIN MENU. modApi:fileExists is File(name):exists(),
			and on a OneDrive path, moments after the game has rewritten
			the save, it answered no for a file that was readable. So
			the load is attempted either way and the answer it gives is
			the one that counts; what exists() said goes in the line.
		--]]
		local exists = modApi:fileExists(file)

		--[[
			2.11.61: AND IT DOES NOT GET VETOED, BUT IT DOES GET
			BELIEVED ONCE BOTH AGREE.

			The rule above stands: exists() alone is not allowed to
			stop the read, because on his OneDrive path it answered no
			for a file that was readable 31 seconds later.

			What it costs shows in his 17:16 log. The loader reads the
			file inside its own try/catch, and a miss prints fifteen
			lines of traceback into modloader.log -

			    [C]: in function 'read_to_string'
			    itb_io.lua:139 ... try_catch.lua:20 ... sandbox.lua:16
			    islandmap.lua:1136 ... readSaveFile ... regionsReady

			- even though this pcall catches it and the mod carries
			on. Six of those in one session, and the retry is every
			second while the map is open.

			So: the first attempt always happens, exactly as before.
			When it fails AND exists() also says the file is not
			there, two independent answers agree and the path is
			treated as genuinely absent - the load is skipped until
			the backoff expires, which is where the tracebacks were
			coming from. Anything that succeeds clears it at once.
		--]]
		if not exists and I.fileAbsentAt ~= nil
			and (os.clock() - I.fileAbsentAt) < 10 then
			why = "there is no file at " .. file
				.. " (not looked at again yet; both the loader and the "
				.. "read agreed it is missing)"
			return nil
		end

		local okLoad, loaded = pcall(function()
			return modApi:loadIntoEnv(file)
		end)

		--[[
			2.13.49: AND IF THE LOADER'S OWN READER WILL NOT OPEN IT,
			PLAIN LUA IS ASKED BEFORE ANYTHING IS GIVEN UP.

			His new laptop, 21:48 to 22:31, fifteen attempts, every one
			of them the same:

			    islandmap.lua:1881: the save file is not used for names -
			    there is no file at C:/Users/player/OneDrive/Documents/
			    My Games/Into The Breach/profile_Alpha/saveData.lua, and
			    reading it anyway gave: itb_io.lua:142: Failed to read
			    file ... as string: callback error

			and with it, every region on the island map:

			    nil at the top left reads region1, name nil
			    nil at the left, middle reads region0, name nil
			    ... all eight, every opening

			So he hears "Region at the top left" for all of them. The
			names are in that file and nothing else has them - the five
			memory probes settled that in December, and the game's own
			panel only names the one region under the pointer.

			"callback error" is the loader's Rust reader giving up, not
			Windows refusing the file: the same OneDrive path read fine
			on the old laptop, and the 2.11.31 note above has it opening
			31 seconds after exists() said it was not there. Plain Lua io
			is a different door onto the same file, it is already how
			this mod reads companion.log every second, and it costs one
			open to try.

			The chunk is run with an empty environment, as loadIntoEnv
			does, so the save's own globals - GAME, GameData, RegionData,
			SquadData - land in a table of ours and nothing of the save
			can touch _G.
		--]]
		if not okLoad or type(loaded) ~= "table" then
			local function plainRead(path)
				local okPlain, plain = pcall(function()
					local h = io.open(path, "rb")
					if h == nil then return nil end
					local text = h:read("*a")
					h:close()
					if type(text) ~= "string" or text == "" then return nil end
					local chunk = loadstring(text, "saveData")
					if chunk == nil then return nil end
					local box = {}
					setfenv(chunk, box)
					local ranOk = pcall(chunk)
					if not ranOk then return nil end
					return box
				end)
				if okPlain and type(plain) == "table" then return plain end
				return nil
			end

			--[[
				2.13.50: AND THE SAME PATH WITH ONEDRIVE TAKEN OUT OF IT,
				OR PUT INTO IT.

				Two different things can put the names out of reach and
				his log cannot tell them apart:

				  - the file is where the loader says and its own reader
				    will not open it. plainRead above answers that.
				  - the file is not there at all, because Windows moved
				    Documents into OneDrive (or did not, and the game
				    thinks it did). Then there is nothing to open at the
				    path the loader hands us, and the file is sitting at
				    the same path with OneDrive added or removed.

				His was C:/Users/player/OneDrive/Documents/My Games/Into
				The Breach/profile_Alpha/saveData.lua, and fileExists
				said no file - which is the second shape, though the
				note from 2.11.31 is that fileExists has lied before.

				Rather than ask him which, both are tried. It costs one
				io.open of a path that usually is not there, only after
				everything else has already failed, and whichever one
				opens is named in the log so the next report says plainly
				where his saves actually live.
			--]]
			local tries = { file }
			local swapped = nil
			if file:find("/OneDrive/Documents/", 1, true) then
				swapped = file:gsub("/OneDrive/Documents/", "/Documents/")
			elseif file:find("\\OneDrive\\Documents\\", 1, true) then
				swapped = file:gsub("\\OneDrive\\Documents\\", "\\Documents\\")
			elseif file:find("/Documents/", 1, true) then
				swapped = file:gsub("/Documents/", "/OneDrive/Documents/")
			elseif file:find("\\Documents\\", 1, true) then
				swapped = file:gsub("\\Documents\\", "\\OneDrive\\Documents\\")
			end
			if swapped ~= nil and swapped ~= file then
				tries[#tries + 1] = swapped
			end

			for _, path in ipairs(tries) do
				local plain = plainRead(path)
				if plain ~= nil then
					if not I.saidPlainRead then
						I.saidPlainRead = true
						LOGF("ITB IslandMap: the loader's own reader could "
							.. "not open %s, so plain Lua opened %s instead "
							.. "and the island's names came from there",
							file, path)
					end
					okLoad, loaded = true, plain
					break
				end
			end
			if not okLoad and not I.saidTriedPaths then
				I.saidTriedPaths = true
				LOGF("ITB IslandMap: plain Lua could not open it either - "
					.. "tried %d path(s): %s", #tries,
					table.concat(tries, " | "))
			end
		end

		if okLoad and type(loaded) == "table" then
			I.fileAbsentAt = nil
		elseif not exists then
			I.fileAbsentAt = os.clock()
		end
		if not okLoad or type(loaded) ~= "table" then
			local gave = okLoad and ("it gave " .. type(loaded))
				or tostring(loaded)
			if exists then
				why = "reading " .. file .. " failed: " .. gave
			else
				why = "there is no file at " .. file
					.. ", and reading it anyway gave: " .. gave
			end
			return nil
		end
		return loaded
	end)
	if ok and type(env) == "table" then return env end
	return nil, why or "the read stopped before it could say why"
end

-- A fingerprint of the run: which vek each island will send, rolled when
-- the timeline was created.
local function enemyPrint(g)
	if type(g) ~= "table" or type(g.Enemies) ~= "table" then return nil end
	local parts, any = {}, false
	for i = 1, 4 do
		local list = g.Enemies[i]
		if type(list) == "table" then
			for _, id in ipairs(list) do
				parts[#parts + 1] = tostring(id)
				any = true
			end
		end
		parts[#parts + 1] = "|"
	end
	if not any then return nil end
	return table.concat(parts, ",")
end

local function refuseFile(why)
	if I.saidFileWhy ~= why then
		I.saidFileWhy = why
		LOGF("ITB IslandMap: the save file is not used for names - %s", why)
	end
	return nil
end

-- The cache is I.fileRows, not I.fileRegions: I is this module's own
-- table, so a field of that name would overwrite the function below it.
function ITBIslandMap.fileRegions()
	--[[
		At most once every few seconds; this reads a file from disk.

		2.11.31: a second, not five, while the last attempt FAILED. The
		save a mission has just been written into appears late - his
		15:36:10 read found nothing where there was something - and
		during those seconds the map is the one thing he is reading.
	--]]
	if I.fileAt ~= nil
		and (os.clock() - I.fileAt) < ((I.fileRows == nil) and 1 or 5) then
		return I.fileRows
	end
	I.fileAt = os.clock()
	I.fileRows = nil

	local env, why = readSaveFile()
	if env == nil then return refuseFile(why or "it could not be read") end

	if not I.saidFileKeys then
		I.saidFileKeys = true
		local keys = {}
		for k in pairs(env) do keys[#keys + 1] = tostring(k) end
		table.sort(keys)
		LOGF("ITB IslandMap: the save file holds { %s }", table.concat(keys, " "))
	end

	local rd = env.RegionData
	if type(rd) ~= "table" then return refuseFile("it holds no RegionData") end

	local island = islandIndex()
	if island == nil then return refuseFile("the game has not said which island") end
	if tonumber(rd.island) ~= island then
		--[[
			2.11.58: AN ISLAND OF -1 IS A SAVE WITH NO ISLAND IN IT.

			    "and seriousely why the mod is keep telling me that the
			     regions are not loaded or whatever although I went to
			     main menu many times and loaded the game many times"

			Because the advice was wrong for the case he was hearing it
			in, and he did as he was told and nothing happened.

			The remedy - Escape, Main Menu, Continue - came from his
			23:04 session, where it worked and was logged working. That
			was MID-ISLAND: there was a save of this island on disk and
			reloading refreshed the loader's copy of it.

			A brand-new timeline is a different thing. His 10:45 log:

			    the save file is not used for names - it is on island
			      -1, the game is on 0
			    ... no usable regions ... x4
			    the regions never arrived

			island -1 means the file holds NO island at all. There is
			nothing on disk to reload, so going to the main menu and
			back cannot help, however many times it is done. The names
			appear when the game first writes this island, which is
			after the first mission on it.

			So the two cases are told apart and the advice is only
			given where it can work.
		--]]
		local fresh = (tonumber(rd.island) or -1) < 0
		I.saveHasNoIsland = fresh
		return refuseFile(string.format("it is on island %s, the game is on %d%s",
			tostring(rd.island), island,
			fresh and " - that is a save with no island in it, so there is "
				.. "nothing on disk to reload" or ""))
	end
	I.saveHasNoIsland = false

	local isl = rd["island" .. island]
	local corp = (type(isl) == "table") and isl.corporation or nil
	if corp ~= currentCorp() then
		return refuseFile(string.format("its corporation is %s, the game's is %s",
			tostring(corp), tostring(currentCorp())))
	end

	local live = enemyPrint(rawget(_G, "GAME"))
	local mine = enemyPrint(env.GAME) or enemyPrint(env.GameData)
	if live == nil then return refuseFile("the live vek lists cannot be read") end
	if mine == nil then return refuseFile("the file has no vek lists to compare") end
	if live ~= mine then return refuseFile("its vek are another timeline's") end

	local out, n = {}, 0
	for i = 0, 7 do
		local r = rd["region" .. i]
		if type(r) == "table" and type(r.name) == "string" and r.name ~= "" then
			out[i] = { name = r.name, state = tonumber(r.state),
				mission = r.mission }
			n = n + 1
		end
	end
	if n == 0 then return refuseFile("it holds no region names") end

	--[[
		2.11.30: the file beside the live table, whenever the two differ.

		The disagreement that cost him an afternoon had to be read out of
		two dumps three minutes apart, either side of a reload. Written
		here it is one line, at the moment both are in hand, and it is
		what says whether preferring the file was right.
	--]]
	local liveRd = rawget(_G, "RegionData")
	if type(liveRd) == "table" then
		local diff = {}
		for i = 0, 7 do
			local a = liveRd["region" .. i]
			local b = out[i]
			if type(a) == "table" and b ~= nil then
				local as = tonumber(a.state)
				local bs = tonumber(b.state)
				local am = (type(a.mission) == "string") and a.mission or ""
				local bm = (type(b.mission) == "string") and b.mission or ""
				if as ~= bs or am ~= bm then
					diff[#diff + 1] = string.format(
						"region%d live state %s mission %s, file state %s "
						.. "mission %s", i, tostring(as),
						(am ~= "") and am or "none", tostring(bs),
						(bm ~= "") and bm or "none")
				end
			end
		end
		--[[
			2.11.35: and this answer is kept, because it is the one that
			says whether the file is worth anything.

			A file that DISAGREES is newer - it is the only way the two
			can differ, since the live table only goes stale. A file
			that agrees while the live table is a snapshot is the SAME
			snapshot, and believing it is how 2.11.30 to 2.11.34 went on
			reading an island a mission out of date while reporting that
			all was well. See the use in items().
		--]]
		I.fileFresh = (#diff > 0)
		if #diff > 0 then
			LOGF("ITB IslandMap: the save file disagrees with the live table "
				.. "on %d region(s), so it is the newer of the two: %s",
				#diff, table.concat(diff, " | "))

			--[[
				2.11.52 CONSIDERED RestoreGameVariables HERE AND MUST
				NOT. Written down because the idea is a good-looking
				one and will occur again.

				The loader offers it (modapi/savedata.lua) and it
				would repair the stale global for every reader, not
				just this module:

				    GameData = env.GameData
				    RegionData = env.RegionData
				    SquadData = env.SquadData

				Those three assignments are what broke his game in
				2.10.86. savenames_test.py has pinned them out ever
				since, and it is the reason the file is read with
				modApi:loadIntoEnv into a private table instead. The
				disagreement is reported and worked around; nothing
				live is touched.
			--]]
		else
			LOG("ITB IslandMap: the save file and the live table agree on "
				.. "every region's state, so it is no fresher than the live "
				.. "one")
		end
	else
		I.fileFresh = nil
	end

	I.fileRows = out
	if I.saidFileCount ~= n then
		I.saidFileCount = n
		LOGF("ITB IslandMap: %d region name(s) read from the save file, which "
			.. "matches this run on island, corporation and vek", n)
	end
	return out
end

local function items()
	local list = {}
	local layout = LAYOUTS[currentCorp() or ""]

	if layout then
		local rd = rawget(_G, "RegionData")
		-- 2.11.31: one list, in the island's own order. See the note
		-- beside the push below for why the available-first split went.
		local others = {}

		--[[
			Region names, kept once seen.

			The 0.71.0 log had every name present when the map opened
			(region4 was OhmTown), yet a name read moments later came back
			missing and the region was announced by position alone. The
			game rebuilds this data as it goes, so a name that has been
			seen is remembered rather than lost.
		--]]
		I.names = I.names or {}
		I.namesFor = I.namesFor or ""
		local corpNow = currentCorp() or ""
		if I.namesFor ~= corpNow then
			I.names, I.namesFor, I.remap = {}, corpNow, nil
		end

		--[[
			2.11.30: when the live table is the mission's own snapshot -
			see battleSnapshot - the file the game loads FROM is asked
			for every region, not only for a missing name.

			Preferring it cannot make this worse. If the file is the same
			snapshot, its rows equal the live ones and nothing changes;
			if it is current, the whole list is right. The one line
			written in fileRegions says which of those happened.

			And if the file cannot be read at all, the mod stops making
			claims it knows are a mission out of date: no state words,
			and no reordering by availability, so the list he learned by
			position does not shuffle itself on bad data.
		--]]
		local snap, battleAt = ITBIslandMap.battleSnapshot()
		local fileRows = nil
		if snap then
			fileRows = ITBIslandMap.fileRegions()
			--[[
				2.11.35: A FILE THAT AGREES WITH THE SNAPSHOT IS THE
				SNAPSHOT.

				    "here I finished 4 missions in the iland and now the
				     i should do the last mission but the mod doesn't
				     open it and it's still mentioning other regions as
				     if they have missions which is wrong"

				His 20:50 log, the map opening after his fourth mission:

				    RegionData holds { iBattleRegion=1 iTower=7 ... }
				    the save file and the live table agree on every
				      region's state
				    OhmTown ... state 1
				    Research Center ... state 1
				    Secondary Archives ... state 1
				    Corporate HQ ... state 2

				and the saveData.lua he sent minutes later, once the
				game had written it:

				    region0 OhmTown            state 3
				    region2 Research Center    state 3
				    region5 Secondary Archives state 3
				    region7 Corporate HQ       state 1  mission Mission8

				Three regions lost to the vek, the headquarters open
				with the boss mission in it, and the mod reading the
				island as it stood before the mission he had just
				played. 2.11.30 made the file the better source and it
				IS - but only when it has something the live table does
				not. Here it held the same snapshot, so there was no
				fresh source at all, and the mod said the stale states
				out loud as though they were facts.

				That case is now blind: no state is claimed, and he is
				told once, because he already knows the cure - main
				menu, then Continue, and the game writes the island out.

				The only way the two tables can differ is the file being
				newer, since the live one only goes stale, so a
				disagreement still means the file wins.
			--]]
			if fileRows ~= nil and I.fileFresh == false then fileRows = nil end
			if I.snapAt ~= battleAt then
				I.snapAt = battleAt
				I.snapSaid = false
				LOGF("ITB IslandMap: RegionData still carries iBattleRegion "
					.. "= %d while the map is open, so it is the snapshot "
					.. "that mission started from; the save file %s",
					battleAt,
					fileRows and "is newer and is used for every region"
						or "is no fresher, so no state is claimed and the "
						.. "order is left alone")
			end
		else
			I.snapAt = nil
			I.snapSaid = false
		end
		local blind = snap and (fileRows == nil)

		--[[
			Said once per snapshot, not per key press: he is arrowing
			through eight regions and does not need it eight times.
		--]]
		--[[
			2.11.62: NOT SAID OUT LOUD ANY MORE.

			    "I keep getting this message after each mission and
			     it's so annowying and I don't want to hear it any
			     more: The game has not written the island out since
			     your last mission, so which regions still have
			     missions cannot be read"

			Fair, and it had also stopped being true. When it was
			written the table was the only source there was, so being
			blind to it meant being blind.

			2.11.57 changed that. A region's panel carries the game's
			own banner - Mission_Normal, Mission_Failed, Mission_None
			- and the mod now believes that over the table, so
			arrowing onto a region answers the very question this
			sentence said could not be answered. It announced a
			problem the mod had already solved, once after every
			mission.

			Nothing false is said in its place: a stale table makes
			NO claim about a region, which regionLabel has handled
			since 2.10.6 ("if stale then return label end") - the
			region gives its name and where it is, and the panel
			fills in the rest. The reason stays in the log, which is
			where it belongs.
		--]]
		if blind and not I.snapSaid then
			I.snapSaid = true
			LOG("ITB IslandMap: no state is claimed for this island until "
				.. "the game writes it out; each region's own panel answers "
				.. "whether it still has a mission")
		end

		for _, r in ipairs(layout) do
			-- A position corrected by the panel wins over the measured one.
			local index = (I.remap and I.remap[r.region]) or r.region
			local data = type(rd) == "table" and rd["region" .. index] or nil
			local rname = type(data) == "table" and data.name or nil
			local st = type(data) == "table" and data.state or nil
			local missionId = (type(data) == "table"
				and type(data.mission) == "string") and data.mission or nil

			-- Island-reader boundary: previous-island RegionData is never
			-- allowed to provide a name, state or mission for this map.
			-- The current panel and current-island layout remain usable.
			if ITBIslandMap.regionsStale() then
				rname, st, missionId = nil, nil, nil
			end

			-- The file wins outright while the live table is a snapshot.
			local row = (not ITBIslandMap.regionsStale()) and fileRows and fileRows[index] or nil
			if row ~= nil then
				if type(row.name) == "string" and row.name ~= "" then
					rname = row.name
				end
				if row.state ~= nil then st = row.state end
				missionId = (type(row.mission) == "string"
					and row.mission ~= "") and row.mission or nil
			end

			if type(rname) == "string" and rname ~= "" then
				I.names[index] = rname
			elseif I.names[index] and not ITBIslandMap.regionsStale() then
				rname = I.names[index]
				LOGF("ITB IslandMap: region%d had no name this time, using %s",
					index, rname)
			else
				--[[
					2.11.16: and if the loader's copy has nothing, the
					file it is a copy OF is asked. Only ever to fill a
					gap: a name the live table does have is never
					replaced by one off the disk.
				--]]
				local fromFile = (not ITBIslandMap.regionsStale()) and ITBIslandMap.fileRegions() or nil
				local e = fromFile and fromFile[index] or nil
				if e ~= nil then
					rname = e.name
					I.names[index] = rname
					if st == nil then st = e.state end
				end
			end

			--[[
				state 0 is not open yet, 1 is a mission to take and 2 is
				none - confirmed by the 14 October log, where securing a
				region moved it from 1 to 2 and opened a 0 into a 1. See
				regionLabel.

				The 1.45.0 note below - "finished Central Museums and the
				map still called it mission available" - is the SAME
				staleness, not a mapping error: the table is not rewritten
				until the game saves.

				"Region 4" means nothing to a player; the position does.
			--]]
			local hasMission = (missionId ~= nil)
			local stale = select(1, ITBIslandMap.regionsStale()) or blind

			--[[
				2.10.14: the position words come from islands.lua now.

				They used to be typed beside each measured point, which
				made them a second guess on top of the region number: get
				the number wrong and the player is told the wrong corner
				of the island as well. Region_Data knows where every
				region of every island sits, so the words follow whatever
				index is in force - including one the panel has just
				corrected. The hand-written word is kept only as a
				fallback for a build with no Region_Data.
			--]]
			local where = ITBIslandMap.whereWords(islandIndex(), index)
				or r.where or "island"

			--[[
				2.11.32: tower is false only when the game has named a
				DIFFERENT region as the headquarters. Unknown stays nil,
				and an unknown headquarters claims nothing either way.
			--]]
			local tower = ITBIslandMap.towerIndex()
			-- Written out rather than with and/or: that idiom collapses
			-- a real false into nil, which is the opposite answer here.
			local isTower = nil
			if tower ~= nil then isTower = (tower == index) end
			local label = ITBIslandMap.regionLabel(rname, where, st,
				hasMission, stale, isTower)

			--[[
				2.11.57: and where the screen has already contradicted
				the table, the screen's word goes in the name.

				So the list stops calling Relic Preserves a mission
				and stops calling the Corporate HQ empty, from the
				moment he has hovered each once. Said in the game's
				own words, which is what he heard when he was there.
			--]]
			local verdict = ITBIslandMap.panelVerdict(index)
			-- V14: the live RegionData can remain stale until a save/reload.
			-- A visible mission banner is authoritative for accessibility.
			-- "none" only upgrades a previously available mission (state 1)
			-- to secured; it never upgrades a locked state 0.
			local effectiveState = st
            -- V19: a mission-specific success dialogue for the battle region
            -- can correct a stale saved state before its panel is visited.
            local g = rawget(_G, "GAME")
            local rd = rawget(_G, "RegionData")
            local missionNumber = type(rd) == "table" and type(rd["region" .. index]) == "table"
                and tostring(rd["region" .. index].mission or ""):match("^Mission(%d+)$")
            local missionId = missionNumber and type(g) == "table" and type(g.Missions) == "table"
                and g.Missions[tonumber(missionNumber)]
            local missionKey = missionEntryId(missionId) and missionEntryId(missionId):match("^Mission_(.+)$")
            if verdict == nil and st == 1 and missionKey and completedBriefingMission(missionKey) then
                effectiveState = 2
            end
            -- Final boss success is named BossGeneric in CEO dialogue,
            -- while the mission itself is HornetBoss. Update speech status
            -- immediately on success, even before the save table refreshes.
            if verdict == nil and st == 1 and isTower == true
                and missionEntryId(missionId) and missionEntryId(missionId):match("^Mission_.*Boss$")
                and recentBossSuccess() then
                effectiveState = 2
            end
			if verdict == "mission" then
				effectiveState = 1
			elseif verdict == "destroyed" then
				effectiveState = 3
			elseif verdict == "none" and st == 1 then
				effectiveState = 2
			end
			--[[
				2.11.74: whether the label was rebuilt matters below. A
				rebuilt one was built with stale = false, so it already
				carries the state in the game's own words and must not
				be told again.
			--]]
			local relabelled = false
			if effectiveState ~= st or effectiveState == 2 or effectiveState == 3 then
				label = ITBIslandMap.regionLabel(rname, where, effectiveState,
					(effectiveState == 1), false, isTower)
				relabelled = true
				-- V16: correction is cached by the panel; avoid logging it on every list rebuild.
			end
			if verdict ~= nil then
				local sameAsTable =
					(verdict == "mission"   and effectiveState == 1) or
					(verdict == "destroyed" and effectiveState == 3) or
					(verdict == "none"      and (effectiveState == 0 or effectiveState == 2))
				--[[
					2.11.71: AGREEING WITH A TABLE THAT SAYS NOTHING IS
					NOT AGREEMENT.

					    "the 1st region didn't say locked after
					     finishing the mission"

					His 09:34 island, straight out of a mission, so
					RegionData still carried iBattleRegion and the whole
					table was the snapshot that mission STARTED from.
					regionLabel refuses to claim a state from a stale
					table - 2.10.6's rule, and right - so a region's
					words came only from the panel correcting it. Razor
					Shore is state 0 in the stale table and its panel
					says "No Vek Detected", and "none" against a state 0
					counted as AGREEMENT, so nothing was corrected and
					nothing was said:

					    Razor Shore, top left
					    Crater Bay, left, middle
					    R.S.T. Quake Fence, top centre, lower

					all three with no state at all, while Fox Plateau and
					the others - whose panels disagreed with the stale
					table - were read in full.

					But the table said nothing, so there was nothing to
					agree WITH. When it is stale, the screen is the only
					witness there is and its words go in whatever it
					says. What the mod still does not do is guess which
					KIND of nothing it is: a locked region and a region
					he has taken both draw "No Vek Detected", and saying
					"region secured" for a locked one is the mistake that
					would send him past a region he can still play. The
					game's own words say neither.
				--]]
				--[[
					2.11.74: ONLY WHERE THE LABEL SAYS NOTHING YET.

					    "Razor Shore, top left, Region Destroyed by Vek,
					     the screen says Region Destroyed by Vek
					     Region Destroyed by Vek"

					Three times, and 2.11.71 added the middle one. Its
					point was a region whose stale table left it with NO
					state word at all, and that part was right - but it
					forced the disagreement for every region, including
					the ones whose label had just been REBUILT from the
					verdict a few lines above. Those already carry the
					game's own word, so "the screen says" repeated it.

					So it applies only where nothing was rebuilt, which
					is the case it was written for: a stale state 0 whose
					panel says "No Vek Detected", where the mod cannot
					tell a locked region from one he has taken and says
					what the screen says instead of guessing.
				--]]
				if stale and verdict ~= nil and not relabelled then
					sameAsTable = false
				end
				if not sameAsTable then
					local words = ITBScreenText
						and ITBScreenText.raw(I.banners[index])
					if type(words) ~= "string" or words == ""
						or words == I.banners[index] then
						words = (verdict == "mission") and "a mission"
							or (verdict == "destroyed") and "destroyed by vek"
							or "no mission"
					end
					label = label .. ", the screen says " .. words
				end
			end


			--[[
				Which region each position actually read from.

				The 1.45.0 session finished Central Museums and the map
				still called it "mission available". Two positions
				reported state 1 while only one region had it, which
				points at the position-to-region mapping rather than at
				the state itself - but the log recorded only the three
				regions that had data, never which position read which
				index. Recorded once per map opening so the mapping can
				be checked against what the player hears.
			--]]
			if I.logged and not I.mapLogged then
				-- 2.13.49: "nil at the top left reads region1, name nil"
				-- was eight lines of nil per opening and read as though
				-- the mod were speaking it. It never was - regionLabel
				-- says "Region at the top left" - so the log says the
				-- same thing the player hears.
				LOGF("ITB IslandMap: %s at the %s reads region%d, name %s, "
					.. "state %s, borders %s",
					rname or "the region", where, index,
					rname or "not known yet", tostring(st),
					table.concat(ITBIslandMap.neighbourIndices(
						islandIndex(), index), ","))
			end

			local entry = { kind = "region", name = label, sx = r.sx, sy = r.sy,
				region = r.region, where = where, state = effectiveState, index = index }
			--[[
				2.11.31: THE ORDER IS THE ISLAND'S, NOT THE STATES'.

				    "the names are still not read in the same order
				     after finishing the mission and after reloading"

				Right, and 2.11.30 could not have fixed that. Regions
				with a mission were put first, so the order was a
				function of the states - and the states change every
				time a mission is won, whether the mod reads them early
				or late, correctly or not. 2.11.30 made the wrong
				states stop being used; it could not stop the right
				ones from moving the list.

				So the list is the island's own layout order from now
				on, every time. A position he has learned stays where
				it is for the whole island, and which regions have a
				mission is in the words, where it cannot shuffle
				anything.
			--]]
			others[#others + 1] = entry
		end
		--[[
			1.51.0: this was set inside the loop, on the first region, so
			the diagnostic written in 1.46.0 to answer exactly this
			question logged one line of eight - "Storage Vaults at the
			right, middle reads region4" and nothing more. Set after the
			whole pass, it records all eight.
		--]]
		if I.logged then I.mapLogged = true end
		for _, e in ipairs(others) do list[#list + 1] = e end
	else
		local corp = currentCorp() or "unknown"
		list[#list + 1] = { kind = "unmeasured",
			name = string.format("This island, %s, has not been measured yet. "
				.. "Press F9 for a screenshot and send it, and it can be added. "
				.. "Meanwhile F8 reads the screen and Shift F9 clicks where the cursor is.",
				corp:gsub("^Corp_", "")) }
	end

	list[#list + 1] = { kind = "briefings", name = "CEO mission briefings" }
	for _, s in ipairs(STATUS) do list[#list + 1] = s end

	--[[
		Whatever else the game is showing.

		Securing an island adds SPEND REPUTATION and LEAVE ISLAND here, and
		this module owning the screen meant they could not be reached at
		all. They come from the game's own registry, with live rects, so
		they need no measuring - and anything else the game adds later
		appears the same way.
	--]]
	if ITBUiButtons then
		local ok, extras = pcall(ITBUiButtons.extras, {})
		if ok and type(extras) == "table" then
			for _, e in ipairs(extras) do list[#list + 1] = e end
		end
	end

	return list
end

-- The harness walks the same list the arrows walk, rather than a copy
-- of the way it is built.
ITBIslandMap.itemsForTest = items
-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the island map", function() return items() end, "centre",
		{
		  active = function() return ITBIslandMap.active end,
		  --[[ Through the module table on purpose: aimAt is a local
		       declared further down this file, so naming it here would
		       compile to a nil global. Fifth time that trap has been
		       set in this mod and the first time it was caught before
		       shipping. --]]
		  aim = function(it) return ITBIslandMap.aimAt(it) end })
end
function ITBIslandMap.focusedRegionState()
    if not I.active or I.briefing then return nil end
    local it = items()[I.focus]
    if it and it.kind == "region" then return it.state end
    return nil
end
-- Where the arrows are, for the harness to put them before pressing N.
function ITBIslandMap.focusForTest(n) I.focus = tonumber(n) or 0 end
--[[
	2.11.68: the panel reader stands down unless the map is up, so a
	suite that exercises it has to be able to say the map is up. Reading
	a region's panel is the thing he pastes back when it is wrong, so it
	needs to be testable.
--]]
function ITBIslandMap.activeForTest(on) I.active = (on == true) end

--[[
	2.11.82: THE LIST IS BUILT FROM THE REGIONS, NOT FROM THE DIALOGUE.

	    "the ceo brief is not showing all the availible missions"

	briefings() walks ITBCeo.lines - the CEO briefings the game has
	actually FIRED and the mod has captured. A mission whose briefing the
	game never spoke cannot appear in it at all, however plainly its
	region is open. His 08:21 log says so in the mod's own words:

	    08:21:15  CEO briefings=1, playable regions=2

	It knew there were two and named one. Three of the eight missions on
	that island had ever produced a line, and two of those three were
	then excluded for good reasons:

	    excluded Block      region=nil state=nil   (no region assignment)
	    excluded FreezeMines region=0  state=0     (that region is locked)
	    excluded SnowStorm  region=3  state=1 completed=true

	Every one of those exclusions is correct. The list was still wrong,
	because it was the wrong list to start from.

	The regions know. RegionData.region<n>.mission holds "Mission<k>", an
	index into GAME.Missions, which holds "Mission_BotDefense" and the
	rest - the same mapping missionRegionForBriefing already walks, only
	backwards. So the open regions are asked what they are running, and
	the captured dialogue becomes what it should always have been: extra
	words for an entry that exists on its own.

	What is said for each one, in the order he can act on it: the region,
	because that is what he arrows to; the mission's objective from the
	game's own text (Mission_BotDefense_Obj = "Defend the Robots"); then
	the CEO's line when there is one. A mission with no briefing captured
	is now named rather than missing.

	Nothing here changes game state, and a region is counted open only on
	the same test the rest of the module uses: a visible panel saying
	mission, or - when no panel has been seen - a saved state of 1.
--]]
local function regionTitle(n)
	local rd = rawget(_G, "RegionData")
	local reg = type(rd) == "table" and rd["region" .. n] or nil
	local nm = type(reg) == "table" and reg.name or nil
	if (nm == nil or nm == "") and I.names then nm = I.names[n] end
	if type(nm) == "string" and nm ~= "" then return nm end
	local wh = ITBIslandMap.whereWords(islandIndex(), n)
	if wh then return "the region at the " .. wh end
	return "region " .. tostring(n)
end

-- The open regions and the mission each one is running, from the game.
local function openMissions()
	local out = {}
	local g, rd = rawget(_G, "GAME"), rawget(_G, "RegionData")
	if type(rd) ~= "table" then return out end
	--[[
		A pre-mission snapshot describes the board he just left, not the
		map in front of him. The old path already refuses to read one and
		so does this.
	--]]
	if ITBIslandMap.regionsStale() then return out end

	--[[
		2.11.83: the final mission closes the island.

		When the HQ panel itself shows a mission and the boss briefing
		has been captured, the game has locked every other region to
		open that one - so the tower is the whole list, whatever the
		save table still says about the rest. His 12:33 log is the cost
		of asking the regions one at a time instead: Robotics Repair on
		a saved state of 1, with no panel ever observed, read out as a
		second available mission.

		Its own mission assignment is usually stale here (the log says
		"mission nil"), which is the condition V30 was written for, so
		the entry is named from the briefing rather than from the
		assignment and the captured boss line attaches to it instead of
		trailing the sentence.
	--]]
	local finalAt = ITBIslandMap.finalMissionUp()
	if finalAt ~= nil then
		out[1] = { index = finalAt, key = "BossGeneric",
			name = regionTitle(finalAt), final = true }
		LOGF("ITB IslandMap: the final mission is up at region %d, %s - "
			.. "it is the only one available, whatever the saved states say",
			finalAt, out[1].name)
		return out
	end

	for n = 0, 7 do
		local r = rd["region" .. n]
		if type(r) == "table" then
			local verdict = ITBIslandMap.panelVerdict
				and ITBIslandMap.panelVerdict(n) or nil
			local saved = tonumber(r.state)
			if verdict == "mission" or (verdict == nil and saved == 1) then
				local key = nil
				if type(g) == "table" and type(g.Missions) == "table"
					and type(r.mission) == "string" then
					local num = tonumber(r.mission:match("^Mission(%d+)$"))
					local id = num and missionEntryId(g.Missions[num]) or nil
					key = type(id) == "string"
						and id:match("^Mission_(.+)$") or nil
				end
				out[#out + 1] = { index = n, key = key,
					name = regionTitle(n) }
				LOGF("ITB IslandMap: open region %d, %s - mission %s "
					.. "(panel %s, saved state %s)", n, out[#out].name,
					tostring(key), tostring(verdict), tostring(saved))
			end
		end
	end
	return out
end

--[[
	Exposed for the harness: briefinglist_test.py drives these directly
	rather than rebuilding the whole focus list to reach them. Same
	pattern as ITBIslandMap.activeForTest.
--]]
ITBIslandMap.openMissions = openMissions

local function speakBriefings()
	local b = briefings()

	-- The captured lines, by mission, so an entry can pick up its own.
	local lineFor = {}
	for _, e in ipairs(b) do lineFor[e.mission] = e.line end

	local open = openMissions()
	if #open == 0 then
		--[[
			No region could be read - a stale table, or the game has not
			written this island yet. The captured dialogue is then all
			there is, and it is better than silence.
		--]]
		if #b == 0 then
			ITBSpeech.say("No briefings for currently available missions.")
			return
		end
		local parts = {}
		for _, e in ipairs(b) do
			parts[#parts + 1] = e.mission .. " mission: " .. e.line
		end
		ITBSpeech.say(tostring(#b) .. " current CEO mission briefings. "
			.. table.concat(parts, " "))
		return
	end

	local parts = {}
	local used = {}
	for _, e in ipairs(open) do
		local bit = e.name
		--[[
			2.11.83: the final mission is called the final mission.

			There is no Mission_BossGeneric_Obj, and the HQ's own
			mission assignment is stale at this point, so neither the
			objective lookup nor the assignment can name it. The game
			has told us what it is by putting the boss briefing on the
			HQ panel; that is what is said.
		--]]
		if e.final then
			bit = bit .. ": the final mission"
		else
			local obj = e.key and ITBScreenText and ITBScreenText.raw
				and ITBScreenText.raw("Mission_" .. e.key .. "_Obj") or nil
			if type(obj) == "string" and obj ~= ""
				and not obj:match("^Mission_") then
				bit = bit .. ": " .. (obj:gsub("[\r\n]+", " "))
			elseif e.key then
				bit = bit .. ": " .. e.key .. " mission"
			end
		end
		local line = e.key and lineFor[e.key] or nil
		if line then
			bit = bit .. ". " .. line
			used[e.key] = true
		end
		parts[#parts + 1] = bit
	end

	--[[
		A captured briefing the region walk did not account for is still
		said, at the end. The boss line is the one that matters: its
		region assignment can be stale while the HQ panel already shows
		the final mission, which is exactly what V30 above is for.
	--]]
	for _, e in ipairs(b) do
		if not used[e.mission] then
			parts[#parts + 1] = e.mission .. " mission: " .. e.line
		end
	end

	LOGF("ITB IslandMap: briefing list - %d open region(s), %d captured "
		.. "briefing(s), %d line(s) spoken", #open, #b, #parts)
	ITBSpeech.say(string.format("%d mission%s available. %s",
		#open, (#open == 1) and "" or "s", table.concat(parts, ". ")))
end
ITBIslandMap.speakBriefings = speakBriefings

--[[
	2.11.15: THE MEASURED POINTS WERE RIGHT. THE ARTWORK IS NOT ON SCREEN.

	2.11.14 moved every region's aim onto the artwork the scanner reports
	for it. His 23:05 companion log says where that put the cursor, in
	real screen pixels, and his screenshot of the same map says where the
	region actually is:

	    hover: game(751,499) ... -> screen(1126,748)     Old Town
	    the screenshot has Old Town's icons at screen (855,558)
	    the measured table has Old Town at        (850,590)

	So the measured table was right all along and the artwork is not. The
	scanner reports island_0_2.png at render (700,459) 101x80 and the
	whole island, island0.png, at (602,320) 449x356 - a third of the
	screen - while the island in the screenshot fills it. Those numbers
	are positions inside the island's own surface, before the map's own
	transform is applied, not positions on the screen. They are perfectly
	self-consistent, which is what made them convincing, and they are not
	where anything is.

	All eight measured Corp_Grass points check out against his screenshot,
	within about forty pixels:

	    region 1 Corporate HQ    (902,330)   green region, top centre
	    region 2 Old Town        (850,590)   icons at (855,558)
	    region 3 Relic Preserves (1040,560)  icons at (1040,550)
	    region 4                 (1222,640)  two stars at (1222,628)
	    region 7                 (1418,900)  star and bolt at (1420,860)

	So the aim goes back to the table, and regionArtRect stays only to
	write the comparison into the log. The lesson is worth keeping: a
	number the engine hands out is not a screen position just because it
	is a number, and the way to tell is a hover that lands.
--]]
local function regionArtRect(island, index)
	if ITBUiScan == nil or ITBUiScan.rectOf == nil then return nil end
	if island == nil or index == nil then return nil end

	-- The plain image first. island_0_4_OL.png is the same region drawn
	-- again with its outline and sits in the same place, so it answers
	-- just as well when the plain one has not been sampled this moment.
	for _, pattern in ipairs({
		string.format("islands/island_%d_%d%%.png", island, index),
		string.format("islands/island_%d_%d_", island, index),
	}) do
		local ok, x, y, w, h = pcall(ITBUiScan.rectOf, pattern, 4)
		if ok and type(x) == "number" and type(w) == "number" and w > 0 then
			return x, y, w, h
		end
	end
	return nil
end

--[[
	2.11.15: THE MECHS ARE THERE; THE SCANNER SIMPLY CANNOT SEE THEM.

	    "the bigger problem that enter is not doing anything"

	2.11.14 read "0 mech artwork(s) among 31 image(s) drawn" and refused
	to click, which is how Enter stopped doing anything at all on the
	three mech stops - my doing, and worse than the bug it was meant to
	answer.

	The same log disproves it. Arrowing onto each mech hovers the measured
	point and the GAME answers with its own tooltip:

	    23:05:56  hover: game(100,229) -> screen(150,343)
	    23:05:56  new text burst: Combat Mech | Prime
	    23:05:58  hover: game(100,359) -> screen(150,538)
	    23:05:59  new text burst: Cannon Mech | Brute
	    23:06:00  hover: game(100,489) -> screen(150,733)
	    23:06:00  new text burst: Artillery Mech | Ranged

	Three mechs, named by the game, at exactly the three measured points.
	The scanner not listing their artwork says something about the
	scanner, not about the screen, and it is never again allowed to veto
	a click.
--]]
local function mechArtRects()
	local out = {}
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return out, 0 end

	local all = ITBUiScan.drawn(4) or {}
	for _, e in ipairs(all) do
		if string.find(e.path, "units/player/", 1, true) then
			-- One mech is several images - the shadowless copy, the
			-- damaged copy - all drawn in the same place. One stop each.
			local same = false
			for _, k in ipairs(out) do
				if math.abs(k.x - e.x) < 20 and math.abs(k.y - e.y) < 20 then
					same = true
				end
			end
			if not same then out[#out + 1] = e end
		end
	end

	-- A row reads left to right; a column reads top to bottom.
	table.sort(out, function(a, b)
		if math.abs(a.y - b.y) > 30 then return a.y < b.y end
		return a.x < b.x
	end)
	return out, #all
end
ITBIslandMap.mechArtRects = mechArtRects

--[[
	Where to put the cursor for an item, in the game's own coordinates,
	with an optional nudge given in screenshot pixels so the retry
	offsets below mean the same thing however the map is drawn.
--]]
--[[
	THE THREE MECH TABS, FROM THE GAME'S OWN ARITHMETIC.

	2.13.24. These are the only stops on this screen that are not placed
	from the centre, and the two builds before this one each got them
	wrong in a different direction:

	    2.13.22 and earlier   render (356,374) - 128 right of the tab
	    2.13.23               render (228,301) - still 52 right of it

	The game's scripts/images.lua places them like this:

	    local mech_loc = 55 + (ScreenSizeY()-55)/2 - (370)/2 - 25
	    local mech_loc_x = math.min(12 + (ScreenSizeX() - 1024),45)
	    if GetDefaultScale() > 2 then
	        mech_loc_x = mech_loc_x + Default_UI_Box.x
	    end
	    local tab = 130
	    Location["upgrade_tab1"] = Point(mech_loc_x+1,mech_loc+1)
	    Location["upgrade_tab2"] = Point(mech_loc_x+1,mech_loc+tab+1)
	    Location["upgrade_tab3"] = Point(mech_loc_x+1,mech_loc+tab*2+1)
	    Buttons["upgrade_tab1"] = Button(Rect2D(Location["upgrade_tab1"],
	        Point(tab,tab)),"",12)

	So each tab is 130 by 130, its y follows the screen centre, and its x
	is pinned at 45 for any window 1057 pixels wide or more - it does not
	follow the centre at all. At 1280 x 721 the tab covers x 46 to 176,
	which is why a click at x 100 worked there for two months; at 1536 x
	865 it covers the same x 46 to 176, and 228 is outside it.

	    his 27 Oct log   clicking the portrait at render (100,229) ...
	                     the mech screen is open
	    his 14:21 log    clicking the portrait at render (228,301) ...
	                     the click did not open it

	This returns the middle of the tab, computed the game's way, so it is
	right at any window size. Default_UI_Box only enters above scale 2,
	and is rebuilt here from the base sizes the same file uses.
--]]
local function tabPoint(n)
	--[[ The game's own rect first. Buttons["upgrade_tab1"] is computed by
	     images.lua at the real window size and the tabs do not move
	     afterwards, which is why the mech screen already trusts it for
	     the same three tabs (mechscreen.lua, the a/s/d keys). Where it
	     answers, nothing below this is needed. --]]
	if ITBUiButtons ~= nil and ITBUiButtons.liveByKey ~= nil then
		local ok, e = pcall(ITBUiButtons.liveByKey, "upgrade_tab" .. tostring(n or 1))
		if ok and type(e) == "table" and e.cx ~= nil then
			return e.cx, e.cy
		end
	end

	local x = math.min(12 + (ScreenSizeX() - 1024), 45)

	local ok, scale = pcall(function() return GetDefaultScale() end)
	if ok and type(scale) == "number" and scale > 2 then
		local baseX = (scale == 3) and 1800 or 2300
		x = x + math.max(0, ScreenSizeX() - baseX) / 2
	end

	local loc = 55 + (ScreenSizeY() - 55) / 2 - 370 / 2 - 25
	--[[ The middle of a 130 by 130 tab, not its corner. --]]
	return x + 1 + 65, loc + 1 + 130 * ((n or 1) - 1) + 65
end
ITBIslandMap.tabPointForTest = tabPoint
ITBIslandMap.tabPoint = tabPoint

local function aimAt(it, dx, dy)
	--[[ A mech tab knows where it is without a measurement. --]]
	if it ~= nil and it.tab ~= nil then
		local tx, ty = tabPoint(it.tab)
		local sdx, sdy = ITBSpeech.shotSize(dx or 0, dy or 0)
		return tx + sdx, ty + sdy, false
	end

	--[[ A step, not a place: through shotSize. Through shotPoint it was
	     shotPoint(0,0) added to every target, which at 1536 x 865 is 128
	     right and 72 down - the reason the mech portraits stopped
	     answering in his 13:51 log of 5 Dec. --]]
	local sdx, sdy = ITBSpeech.shotSize(dx or 0, dy or 0)

	-- The measured table, for everything. What the scanner reports for a
	-- region is in the island's own space, not the screen's, and the
	-- mechs it cannot see at all.

	--[[ 2.13.25: a stop carrying family = "bar" is in the top resource
	     bar, which the screen does not push down when it grows. 2.13.26
	     asks ITBAim, so every screen converts the same way and the
	     Shift+F11 probe reports the number this returns. --]]
	local x, y
	if ITBAim ~= nil and ITBAim.convert then
		x, y = ITBAim.convert(it and it.sx or 0, it and it.sy or 0,
			it and it.family)
	else
		x, y = ITBSpeech.shotPoint(it and it.sx or 0, it and it.sy or 0)
	end
	return x + sdx, y + sdy, false
end
ITBIslandMap.aimAt = aimAt

local function focusItem(isRetry)
	local list = items()
	if #list == 0 then
		LOG("ITB IslandMap: the item list came back empty")
		ITBSpeech.say("Nothing to move through here")
		return
	end

	if I.focus > #list then I.focus = 1 end
	if I.focus < 1 then I.focus = 1 end

	local it = list[I.focus]
	if it == nil then
		LOGF("ITB IslandMap: no item at %d of %d", I.focus, #list)
		I.focus = 1
		it = list[1]
	end

	-- A retry is the same item again; its name has already been said.
	-- visit: which arrival this is, so the review buffers know the focus
	-- has moved and a retry of the same region does not lose his place.
	if not isRetry then
		I.tryIndex = 0
		I.visit = (I.visit or 0) + 1
	end

	-- Which item the arrows actually landed on, so a stuck cursor can be
	-- told apart from a stuck reading.
	LOGF("ITB IslandMap: focus %d of %d, %s", I.focus, #list, tostring(it.name))

	--[[
		Each focus gets a number. A reading scheduled for one item is
		dropped if the arrows have moved on, so descriptions cannot arrive
		against the wrong item - in the 0.76.0 session the reputation
		explanation landed while the cursor was already on cores.
	--]]
	I.seq = (I.seq or 0) + 1
	local mySeq = I.seq

	if it.kind == "briefings" then
		--[[
			2.11.82: the same count Enter will read out.

			This said how many CEO lines had been captured while Enter
			read the missions, so the two could disagree - and in his
			08:21 log they did: one briefing, two open regions.
		--]]
		local n = #openMissions()
		if n == 0 then n = #briefings() end
		ITBSpeech.say(it.name .. ", " .. tostring(n)
			.. " available. Enter reads them.")
		return
	end

	local words = it.name
	local live = PICTURE_NUMBERS[it.name] ~= nil and ITBSpeech.readRegion ~= nil

	if not live then
		local amount = amountFor(it.name)
		if amount then words = amount end
	end

	-- A retry is the same item at a slightly different point, so its name
	-- is not said again.
	if not isRetry then ITBSpeech.say(words) end

	if it.kind == "gamebutton" then return end

	-- The screen is always current, so it is read in preference to the
	-- saved figures.
	pcall(readPictureNumber, it.name)

	if it.sx then
		local x, y = aimAt(it)

		--[[
			2.10.7: THE STATUS BAR IS READ ONCE, NOT TWICE.

			His grid defense reading arrived as the automatic reader's
			copy of the whole tooltip followed by this module's copy of
			the numbers:

			    The percentage chance any building will resist damage.
			    Gain Power when your Power Grid is full to upgrade its
			    Defense. Grid Defense. Base Defense: 15. Overpower Bonus:
			    +2 / 25 (Next: +2). Pilot Bonus: +3
			    Base Defense: 15. Overpower Bonus: +2 / 25 (Next: +2).
			    Pilot Bonus: +3

			For the five status-bar stops this module can say it better
			than the raw panel reads - see gridDefence - so the automatic
			reader is held off for a moment and this one does the talking.
			Regions are left alone: there the automatic reader leads by
			design, and it reads them more fully than this does.
		--]]
		if it.kind == "info" and ITBScreenText then
			ITBScreenText.quietUntil = os.clock() + 1.4
		end

		--[[
			Read the region's own panel, rather than leaving it to the
			automatic reader.

			That reader speaks text as it APPEARS, which depends on timing:
			in the 0.63.0 session Central Museums lost its objectives
			entirely and only the warning survived. Here the mod notes what
			is on screen before hovering, then reads whatever the hover
			added - so the panel is read in full every time, in the same
			order, however fast the arrows are pressed.
		--]]
		-- Remember the words as well as the ids: the game reuses an id with
		-- different words for the panel of each region, so comparing ids
		-- alone would miss the change.
		--[[
			The automatic reader leads; this only fills gaps.

			Before 0.64.0 the panels were read by the automatic reader,
			which speaks every line as the game draws it, and they came out
			fuller than they did afterwards. 0.64.0 silenced it and read
			only what CHANGED since the hover, which drops anything already
			on screen. So the reader is left alone, and what follows adds
			only the lines it did not speak.
		--]]
		local before = {}
		if ITBScreenText and ITBScreenText.prev then
			for id, e in pairs(ITBScreenText.prev) do before[id] = e.text or true end
		end

		--[[
			2.11.70: AND WHEN THE HOVER HAPPENED, BECAUSE THE SNAPSHOT
			ALONE CANNOT SEE A REGION WHOSE PANEL SAYS THE SAME THING.

			The snapshot asks "has this text changed", which answers
			nothing when the region before this one said the same thing.
			His Fox Plateau is that case:

			    Fox Plateau, right, middle, mission available
			    Protect the Emergency Batteries. Warning, CATACLYSM

			- no threat, and the objective not grouped as one, because
			Crater Bay before it had also drawn Mission_Normal. The text
			had not changed, so as far as the snapshot could tell the
			banner was not this region's; no banner was recorded, and the
			objective grouping, which needs a verdict, never ran.

			screentext.lua records when a line FIRST appeared and keeps
			that only while it stays on screen:

			    local firstSeen = ST.prev[key]
			        and ST.prev[key].firstSeen or now()

			so a panel that came down and went up again is new even when
			its words are identical - and it does come down while the
			cursor crosses to the next region. Either test is enough. The
			same pair settled this for the 2.11.66 sweep, where eight
			regions in a row reading "No Vek Detected" came back as one.
		--]]
		I.hoverAt = os.clock()
		ITBSpeech.hover(x, y)

		--[[
			2.10.6: the look is a named function so it can look TWICE off
			the same `before` snapshot. Re-entering focusItem for a second
			look would take a fresh snapshot, and a panel that had arrived
			in the meantime would already be in it - so the second look
			would find nothing either, every time.
		--]]
		do
			local looks = 0
			local readPanel
			readPanel = function()
				pcall(function()
					if not I.active or ITBScreenText == nil then return end
					if I.seq ~= mySeq then return end     -- the arrows moved on

					local added, env = {}, nil
					local panelChanged = false
					--[[
						2.11.57: WHAT THE GAME SAID ABOUT THIS REGION,
						KEPT.

						    "now I need to do the last mission on tis
						     iland, but pressing n is moving between
						     regions that I can't do anymore"

						His 16:25 log has RegionData wrong in both
						directions at once:

						    region0 mission=Mission7 name=Relic
						      Preserves state=1
						    region7 mission= name=Corporate HQ state=2

						and the game's own panels, hovering those two:

						    Relic Preserves -> "Region Destroyed by Vek"
						    Corporate HQ    -> "Destroy the Firefly
						      Leader | Corporate Tower | Protect the
						      Corporate Tower | Vek Threat Detected!"

						So the region N kept offering him is a ruin,
						and the one he actually needs - the island's
						last stand at the tower - was being skipped
						because its state says 2. Those banners are
						text.lua's own:

						    Mission_Normal = "Vek Threat Detected!",
						    Mission_Easy   = "Defensive Shields Active!",
						    Mission_Hard   = "High Threat Detected!",
						    Mission_Final  = "The Last Stand",
						    Mission_Failed = "Region Destroyed by Vek",
						    Mission_None   = "No Vek Detected",

						and they are the screen saying outright what
						RegionData only guesses at. Every one that
						arrives WITH a panel is remembered against the
						region it belongs to, and from then on the
						screen outranks the table.
					--]]
					-- One table for the whole file; see PANEL_BANNERS.
					local banner = nil
					local RANK = PANEL_BANNERS

					for id, entry in pairs(ITBScreenText.prev) do
						-- Did a panel appear at all? Independent of who
						-- spoke it, so the warning still follows a panel
						-- the automatic reader read.
						if type(id) == "string" and not id:find("^Env_")
							and (before[id] ~= entry.text
							or (tonumber(entry.firstSeen) or 0)
								>= (I.hoverAt or 0))
							and type(entry.text) == "string"
							and entry.text ~= "" then
							panelChanged = true
							--[[
								New WITH the panel, so it is this
								region's and not one of the labels the
								map draws for every region at once.
							--]]
							local r = RANK[id]
							if r ~= nil and (banner == nil or r > RANK[banner]) then
								banner = id
							end
						end
					end

					if banner ~= nil and it.kind == "region" and it.index then
						ITBIslandMap.rememberBanner(it.index, banner, it.state)
						-- V15: correct the focused navigation entry immediately,
						-- rather than waiting for another arrow press or a reload.
						local verdict = ITBIslandMap.panelVerdict(it.index)
						local previous = it.state
						local corrected = previous
						if verdict == "mission" then corrected = 1
						elseif verdict == "destroyed" then corrected = 3
						elseif verdict == "none" and previous == 1 then corrected = 2 end
						if corrected ~= previous then
							it.state = corrected
							local regionData = rawget(_G, "RegionData")
							local region = type(regionData) == "table" and regionData["region" .. tostring(it.index)]
							--[[
								2.11.68: nil, NOT A PREFIX OF THE LABEL.

								V15 rebuilds the label when the panel
								corrects a region's state. Where
								RegionData has no name for the region -
								a brand-new island, which is exactly
								when the correction matters most - the
								existing label is "Region at the right,
								middle, upper", and splitting it on the
								first comma gave "Region at the right"
								as the region's NAME. regionLabel then
								appended the position to it again:

								    Region at the right, right, middle,
								    upper, mission available

								A nameless region has no name to
								recover, so none is invented:
								regionLabel builds "Region at the
								<where>" itself when rname is nil.
							--]]
							local regionName = type(region) == "table"
								and region.name or nil
							if type(regionName) ~= "string" or regionName == "" then
								regionName = nil
							end
							local tower = ITBIslandMap.towerIndex()
							it.name = ITBIslandMap.regionLabel(regionName, it.where or "island",
								corrected, corrected == 1, false, tower ~= nil and tower == it.index or nil)
							LOGF("ITB IslandMap: V15 immediate region%d state %s -> %s (panel %s)",
								it.index, tostring(previous), tostring(corrected), tostring(verdict))
							ITBSpeech.say(it.name)
						end
					end

					-- V16: completed regions may still display old objective text.
					-- Do not turn that residual panel text into a current mission.
					local securedPanel = it.kind == "region"
						and (it.state == 2 or it.state == 3
							or ITBIslandMap.panelVerdict(it.index) == "none"
							or ITBIslandMap.panelVerdict(it.index) == "destroyed")
					local function oldObjectiveId(id)
						local base = type(id) == "string" and (id:match("^([^|]+)") or id) or ""
						return base:find("^Mission_.*_Obj") or base:find("^Misison_.*_Obj")
							or (base:find("^Bonus_") and not base:lower():find("title"))
					end
					if securedPanel and ITBScreenText.markSpoken then
						local ids = {}
						for id in pairs(ITBScreenText.prev or {}) do
							if oldObjectiveId(id) then ids[#ids+1] = id end
						end
						if #ids > 0 then ITBScreenText.ownPanel(ids, 3) end
					end
					for id, entry in pairs(ITBScreenText.prev) do
						-- Skip whatever the automatic reader has just said.
						if not (securedPanel and oldObjectiveId(id))
							and (before[id] ~= entry.text
							or (tonumber(entry.firstSeen) or 0)
								>= (I.hoverAt or 0))
							and type(entry.text) == "string"
							and entry.text ~= "" and entry.text ~= id
							and not ITBScreenText.spokenRecently(id, 3) then
							if type(id) == "string" and id:find("^Env_") then
								env = entry.text
							else
								added[#added + 1] = { id = id, text = entry.text,
									order = entry.order or 0 }
							end
						elseif type(id) == "string" and id:find("^Env_")
							and type(entry.text) == "string" and entry.text ~= "" then
							-- Drawn continuously, so never "added".
							env = env or entry.text
						end
					end

					-- V17: a completed/destroyed region has no ACTIVE mission. The
					-- game can retain its previous mission tooltip in the UI.
					-- Do not narrate those residual panel lines as live objectives.
					if securedPanel then
						added = {}
						if ITBScreenText and ITBScreenText.markSpoken then
							local ids = {}
							for id in pairs(ITBScreenText.prev or {}) do
								if type(id) == "string" and (id:find("^Mission_") or id:find("^Bonus_")
									or id:find("^Misison_")) then ids[#ids+1] = id end
							end
							if #ids > 0 then ITBScreenText.ownPanel(ids, 3) end
						end
					end
					table.sort(added, function(a, b) return a.order < b.order end)

					--[[
						2.11.68: THE THREAT FIRST, AND THE HEADINGS OUT.

						What JAWS read him for one region, pasted
						verbatim on 2 November:

						    End battle with less than 4 Mech Damage.
						    Power Generator. Protect the Power Generator.
						    Vek Threat Detected!. BONUS OBJECTIVES.
						    WARNING!. Warning, AIR SUPPORT. Borders the
						    region at ...

						The order there is GetText call order - the order
						the game happened to ASK for the strings while
						building the panel, which is neither the order
						they appear on screen nor recoverable from
						anything. So the threat is pulled to the front,
						where a player reads it, and three kinds of line
						are dropped because the mod says them itself in
						better words a moment later:

						  Alert_Warning  "WARNING!", said properly as
						                 "Warning, AIR SUPPORT"
						  *_Title        "BONUS OBJECTIVES", which was
						                 arriving AFTER the bonus it heads
						  Str_<x>_Name   "Power Generator" on its own -
						                 the structure's name, already
						                 inside "Protect the Power
						                 Generator" on the next line

						Everything else keeps its screen order, so no
						line the mod has no rule for is lost. The
						objective lines themselves are gathered into one
						utterance just below, which is V10's work and is
						left alone.
					--]]
					local parts = {}
					if it.kind ~= "region" then
						for _, e in ipairs(added) do
							parts[#parts + 1] = e.text:gsub("[\r\n]+", " ")
						end
					else
						--[[
							2.11.69: AND EVERY ID THIS BRANCH TOUCHES IS
							CLAIMED, SAID OR NOT.

							    "amazing except one thing is the
							     repetition"

							His 08:23 log, one region:

							    08:23:52  arrow objective set for Crater
							              Bay: End battle with less than 4
							              Mech Damage | Protect the Coal
							              Plant
							    08:23:52  V12 claimed 1 panel text id(s)
							    08:23:53  new text burst of 4 strings:
							              Coal Plant | LIGHTNING STORM |
							              BONUS OBJECTIVES | WARNING!

							and what he heard was the reading, then a
							second later those four again:

							    Vek Threat Detected!. Bonus objectives,
							    End battle with less than 4 Mech Damage;
							    Protect the Coal Plant. Warning,
							    LIGHTNING STORM
							    Coal Plant. LIGHTNING STORM. BONUS
							    OBJECTIVES. WARNING!

							Those four are exactly the lines this branch
							decides NOT to say - the heading, the alert,
							the structure's bare name - plus the
							environment, which it says in its own words.
							V12 claims the objective ids so the automatic
							reader skips them; nothing claimed the ones
							that were dropped, so the reader treated them
							as new text and read them out.

							Deciding not to say something is a decision
							about it, so it is claimed too. Everything
							this branch looks at is marked, which leaves
							the automatic reader exactly the lines the
							mod never considered.
						--]]
						--[[
							2.11.71b: THE THREAT IS THE BANNER THE READER
							ALREADY SETTLED ON. ONE SELECTION, NOT TWO.

							    "one of the mission has high threat
							     warning but going with downarrow didn't
							     tell me so, hwoever going up to it with
							     uparrow mentioned high threat
							     detected!!!"

							His 09:52 log, Strafe Zone Beta, arrowed
							down to:

							    panel-change region=2 banner=Mission_Hard
							    region 2 - the screen says Mission_Hard
							      (mission), the table says state 1

							- the mod had the right answer. He heard
							"Vek Threat Detected!".

							Because there were TWO selections. The loop
							above picks `banner` out of everything on
							screen, by rank and freshness, and that is
							the one trusted enough to be remembered
							against the region and put in its name. Then
							this branch picked a threat all over again
							out of `added`, which is a different and
							smaller set - it drops anything the reader
							claimed recently - so the region's own
							Mission_Hard could be missing from it while a
							neighbour's lingering Mission_Normal was
							not. Two answers from one panel, and the
							spoken one was the worse of them.

							There is one banner now: the one above. And
							when this hover established none - arrowing
							back onto a region whose panel has not
							changed since, which is why going up said
							nothing at all - the one remembered for this
							region is used, the same answer its name is
							already carrying.
						--]]
						local rest = {}
						local bannerText = {}
						-- Declared here and not inside the loop: it is
						-- added to again further down, for the
						-- environment's id.
						local claim = {}
						for _, e in ipairs(added) do
							local key = tostring(e.id or "")
							local eid = key:match("^([^|]+)") or key
							local t = e.text:gsub("[\r\n]+", " ")
							claim[#claim + 1] = key
							if eid ~= key then claim[#claim + 1] = eid end
							if PANEL_BANNERS[eid] ~= nil then
								bannerText[eid] = t
							elseif eid == "Alert_Warning"
								or eid:lower():find("title")
								or eid:find("^Str_.*_Name$") then
								-- said better by the mod, or already inside
								-- the objective line that follows it
							else
								rest[#rest + 1] = t
							end
						end

						--[[
							2.11.74: AND NOT AT ALL WHEN THERE IS NOTHING
							TO FIGHT THERE.

							    Fox Plateau, right, middle, Region Secured
							    No Vek Detected

							The second line is this one, and the name
							above it already carries the same fact in the
							game's own word - regionLabel puts
							Victory_Title or Mission_Failed's text
							straight into it. On his finished island
							every settled region was read twice over, and
							the whole point of 2.11.66's settled-region
							work was that a region with nothing left in
							it should be its name and no more.

							A threat banner is worth hearing because it
							grades a mission he might enter. "No Vek
							Detected" and "Region Destroyed by Vek" grade
							nothing: they say there is no mission, which
							the name has said already.
						--]]
						local chosen = banner
						if chosen == nil and it.index ~= nil and I.banners then
							chosen = I.banners[it.index]
						end
						local verdictNow = it.index
							and ITBIslandMap.panelVerdict(it.index)
						if verdictNow == "none" or verdictNow == "destroyed" then
							chosen = nil
						end
						local threat = nil
						if chosen ~= nil then
							threat = bannerText[chosen]
							if threat == nil then
								--[[
									Not in `added`, so read the game's own
									words for it rather than leaving the
									threat unsaid.
								--]]
								pcall(function()
									local w = ITBScreenText
										and ITBScreenText.raw(chosen)
									if type(w) == "string" and w ~= ""
										and w ~= chosen then
										threat = w
									end
								end)
							end
						end
						if threat ~= nil then parts[#parts + 1] = threat end
						for _, t in ipairs(rest) do parts[#parts + 1] = t end

						--[[
							The environment is excluded from `added` above
							and said as "Warning, <it>", so its id has to
							be claimed here or the reader says the bare
							words again.
						--]]
						pcall(function()
							for id, entry in pairs(ITBScreenText.prev or {}) do
								if type(id) == "string" and id:find("^Env_")
									and type(entry.text) == "string" then
									claim[#claim + 1] = id
									local base = id:match("^([^|]+)")
									if base and base ~= id then
										claim[#claim + 1] = base
									end
								end
							end
						end)

						--[[
							2.11.70: ownPanel, NOT markSpoken - and the
							same for the other three claims the island
							map makes (V10's objective ids, V13's
							wording, V17's residual lines on a secured
							region). Every one of them exists to stop
							the AUTOMATIC READER echoing a line the map
							has handled; markSpoken
							also feeds spokenRecently, which THIS reader
							consults, so claiming a region's ids made the
							next region's shared ids invisible to it for
							three seconds. See ITBScreenText.ownPanel.
						--]]
						if ITBScreenText and ITBScreenText.ownPanel
							and #claim > 0 then
							ITBScreenText.ownPanel(claim, 3)
							LOGF("ITB IslandMap: claimed %d panel id(s) for "
								.. "%s, said or deliberately dropped",
								#claim, tostring(it.name))
						end
						--[[
							And the exact wording too, because the game
							reuses these ids between panels - V13's
							reason, applied to the dropped lines as well.
						--]]
						if ITBScreenText and ITBScreenText.markSpokenText then
							local words = {}
							for _, e in ipairs(added) do
								words[#words + 1] =
									e.text:gsub("[\r\n]+", " ")
							end
							ITBScreenText.markSpokenText(words, 3)
						end
					end

					-- Region objectives are not necessarily new text: the game
					-- reuses bonus-objective IDs across neighbouring panels. The
					-- automatic text reader may also speak only one line before
					-- another hover replaces it. Collect the complete current
					-- panel's objective lines into ONE ordered utterance.
					--[[
						2.11.71b: AND ON A REVISIT, WHEN panelChanged IS
						FALSE.

						Arrowing back onto a region whose panel has not
						changed since gives the reader nothing new, so
						this used not to run at all and he got the name
						and nothing else. It runs whenever the region's
						verdict is a mission now, and what it says on a
						pass that brought up nothing is what THIS region
						said last time - not whatever objective lines
						happen to be on screen, which is how a
						neighbour's "Kill at least 5 Enemies" got in in
						2.11.70. See I.regionObjs below.
					--]]
					--[[
						2.11.74: or where the TABLE says it has one. A
						region whose panel banner matches its neighbour's
						establishes no verdict of its own, and gating on
						the verdict alone left it with no grouped
						objectives and, on a revisit, nothing to replay -
						which ended in "No details shown for this region"
						on a region whose panel was up.
					--]]
					if it.kind == "region" and it.index ~= nil
						and (ITBIslandMap.panelVerdict(it.index) == "mission"
							or it.state == 1) then
						--[[
							2.11.70: THE ONES THIS HOVER BROUGHT UP, IF
							ANY DID.

							This walks everything on screen rather than
							the difference, deliberately: V10's note says
							the game reuses bonus-objective ids between
							neighbouring panels, and the automatic reader
							may have spoken one line before the next
							hover replaced it, so a strict difference
							loses lines that really are this region's.

							The cost showed up in his 08:39 log. A line
							that is on screen but belongs to no region -
							"Kill at least 5 Enemies", which the mod's
							own reward enquiry had planted (see
							ITBScreenText.quiet) - was read against every
							region he arrowed to.

							So both are kept, in order of trust: lines
							this hover brought up, and if the hover
							brought none, whatever is on screen. A region
							whose panel really did change gets exactly
							its own lines; one whose lines were all
							spoken already still gets them rather than
							silence. The fallback is logged, because it
							is the case where a stale line can still get
							through.
						--]]
						local objectiveLines, seen = {}, {}
						local carried, carriedSeen = {}, {}
						for id, entry in pairs(ITBScreenText.prev or {}) do
							local base = type(id) == "string" and (id:match("^([^|]+)") or id) or ""
							if (base:find("^Bonus_") and not base:lower():find("title"))
								or base:find("^Mission_.*_Obj") or base:find("^Misison_.*_Obj") then
								local value = type(entry.text) == "string" and entry.text:gsub("[\r\n]+", " ") or ""
								if value ~= "" and value ~= id then
									local row = { text = value, id = base,
										order = entry.order or 0 }
									if before[id] ~= entry.text
										or (tonumber(entry.firstSeen) or 0)
											>= (I.hoverAt or 0) then
										if not seen[value] then
											seen[value] = true
											objectiveLines[#objectiveLines+1] = row
										end
									elseif not carriedSeen[value] then
										carriedSeen[value] = true
										carried[#carried + 1] = row
									end
								end
							end
						end
						--[[
							2.11.71b: WHAT THIS REGION SAID LAST TIME
							COMES BEFORE WHAT IS ON SCREEN.

							Three sources, in order of how much they can
							be trusted to be this region's:

							  1. the lines this hover brought up
							  2. the lines this region brought up on an
							     earlier pass, kept in I.regionObjs
							  3. whatever objective lines are on screen

							(3) is what let a neighbour's "Kill at least
							5 Enemies" be read against every region in
							2.11.70, so (2) goes in front of it: arrowing
							back onto a region now repeats its own lines
							rather than the island's. (3) is kept for a
							region never read before whose panel was
							spoken by the automatic reader, which is the
							case V10 added it for, and it is logged.
						--]]
						local remembered = I.regionObjs
							and I.regionObjs[it.index]
						if #objectiveLines > 0 then
							I.regionObjs = I.regionObjs or {}
							local keep = {}
							for i, e in ipairs(objectiveLines) do keep[i] = e end
							I.regionObjs[it.index] = keep
						elseif remembered ~= nil and #remembered > 0 then
							for _, e in ipairs(remembered) do
								seen[e.text] = true
								objectiveLines[#objectiveLines + 1] = e
							end
							LOGF("ITB IslandMap: %s brought up no objective "
								.. "line, so the %d it gave last time are "
								.. "read again", tostring(it.name),
								#remembered)
						elseif #carried > 0 then
							local names = {}
							for _, e in ipairs(carried) do
								names[#names + 1] = e.id
								seen[e.text] = true
								objectiveLines[#objectiveLines + 1] = e
							end
							LOGF("ITB IslandMap: %s brought up no objective "
								.. "line of its own and has none kept, so "
								.. "the %d already on screen are used (%s)",
								tostring(it.name), #carried,
								table.concat(names, ", "))
						end
						if #carried > 0 and #objectiveLines > 0
							and objectiveLines[1] ~= carried[1] then
							local names = {}
							for _, e in ipairs(carried) do
								names[#names + 1] = e.id
							end
							LOGF("ITB IslandMap: %s - %d objective line(s) "
								.. "already on screen were left out, this "
								.. "hover brought up its own (%s)",
								tostring(it.name), #carried,
								table.concat(names, ", "))
						end
						table.sort(objectiveLines, function(a,b) return a.order < b.order end)
						if #objectiveLines > 0 then
							--[[
								2.11.68: WHAT THE MISSION ASKS, AND WHAT
								IS ONLY ON OFFER, ARE NOT THE SAME LINE.

								V10 gathers the panel's objective lines
								into one utterance, which fixed the
								duplication. It reads them all out as
								"Objectives: ..." though, and on the
								region he pasted that came out as

								    End battle with less than 4 Mech
								    Damage. Protect the Power Generator.

								The first of those is Bonus_Simple_Mechs,
								offered on nearly every mission in the
								game; the second is what that mission
								actually is. Reading them as one list
								makes an optional, usually risky bonus
								sound like the job.

								The game keeps the two apart and the ids
								say which is which: Mission_<id>_Obj is
								the mission's own objective, Bonus_* is a
								bonus. So they are said apart. Order
								inside each half stays the screen's.

								A mission whose whole job is defending a
								structure has NO primary line - the game
								files "Protect the $1" as
								Bonus_Simple_Asset - so the bonus half
								may be all there is. That reads as bonus
								objectives, which is what the game says
								it is, rather than one of them being
								promoted to being the mission.
							--]]
							local primeWords, bonusWords = {}, {}
							for _, e in ipairs(objectiveLines) do
								local base = tostring(e.id or "")
								if base:find("^Mission_.*_Obj")
									or base:find("^Misison_.*_Obj") then
									primeWords[#primeWords + 1] = e.text
								else
									bonusWords[#bonusWords + 1] = e.text
								end
							end

							local objectiveWords = {}
							for _, e in ipairs(objectiveLines) do objectiveWords[#objectiveWords+1] = e.text end
							-- Remove individual objective fragments, including ones
							-- spoken by the automatic reader, and speak the set once.
							local filtered = {}
							for _, p in ipairs(parts) do if not seen[p] then filtered[#filtered+1] = p end end
							parts = filtered
							if #primeWords > 0 then
								parts[#parts+1] = "Objectives: "
									.. table.concat(primeWords, ". ")
							end
							if #bonusWords > 0 then
								parts[#parts+1] = ((#bonusWords == 1)
									and "Bonus objective, "
									or "Bonus objectives, ")
									.. table.concat(bonusWords, "; ")
							end
							-- V10: the island-map reader owns these objective lines.
							-- Mark their screen-text IDs as already spoken BEFORE the
							-- automatic burst reader runs on the next frame.
							if ITBScreenText and ITBScreenText.markSpoken then
								local spokenIds = {}
								for id, entry in pairs(ITBScreenText.prev or {}) do
									local base = type(id) == "string" and (id:match("^([^|]+)") or id) or ""
									if ((base:find("^Bonus_") and not base:lower():find("title"))
										or base:find("^Mission_.*_Obj") or base:find("^Misison_.*_Obj"))
										and type(entry.text) == "string" and seen[entry.text:gsub("[\r\n]+", " ")] then
										spokenIds[#spokenIds+1] = id
									end
								end
								ITBScreenText.ownPanel(spokenIds, 3)
                            end
                            -- V13: claim objective WORDING too: the same visible line
                            -- may return under another ID on the next frame.
                            if ITBScreenText and ITBScreenText.markSpokenText then
                                ITBScreenText.markSpokenText(objectiveWords, 2)
                            end
                            LOGF("ITB IslandMap: arrow objective set for %s: %s", tostring(it.name), table.concat(objectiveWords, " | "))
						end
					end

					--[[
						Nothing came back: the point aimed at is slightly
						outside this region's shape, so the game showed no
						panel. The regions are irregular and the measured
						points are one per region, so a near miss is to be
						expected on some. A few nearby points are tried
						before giving up, and giving up is said out loud
						rather than left as silence.
					--]]
					--[[
						1.84.0 cut the sweep short for regions with state
						0, believing the game draws nothing for those. It
						does draw for them - the 14 October log has Turbine
						Cluster, state 0, answering on the first hover with
						its whole panel - so that shortcut is gone.

						2.10.6: AND THE SWEEP ITSELF MUST NOT THROW AWAY A
						PANEL IT ALREADY HAS.

						The same log, with him arrowing upward through the
						regions:

						    16:12:37  focus 1 of 17, Beautiful Corner
						    16:12:38  Defend the Train | Vek Threat
						              Detected! | BONUS OBJECTIVES
						    16:12:38  no panel for Beautiful Corner,
						              trying 0,-45
						    16:12:39  no panel ... trying 0,45
						    16:12:40  no panel ... trying -55,0
						    16:12:41  no panel ... trying 55,0

						The panel was on screen one second after the
						arrow, and the mod declared it missing anyway -
						this check runs on a timer and lost the race. Then
						each retry hovers 45 or 55 pixels AWAY, which
						takes the cursor off the region and closes the
						panel it already had. Four times, four seconds,
						and silence at the end of it.

						So before sweeping, look once more. A panel that
						has arrived since is used, and the cursor stays
						where it is.
					--]]
					--[[
						2.10.16: AN EMPTY LIST IS NOT AN EMPTY SCREEN.

						His Pinnacle log, one second apart:

						    08:07:13  focus 1 of 17, Robotics Repair,
						              top left, mission available
						    08:07:13  new text burst of 3 strings: Defend
						              the Robot Factories | Vek Threat
						              Detected! | BONUS OBJECTIVES
						    08:07:13  nothing yet for Robotics Repair,
						              looking again before moving the cursor
						    08:07:14  no panel for Robotics Repair,
						              trying 0,-45
						    ... and three more, then
						    08:07:21  drew no panel from any of the four
						              tried positions

						The panel was there. It was on screen before the
						mod even looked, and the automatic reader had
						already read it out. Every one of its lines was
						then dropped by the spokenRecently filter two
						loops above - which is correct, that filter exists
						so nothing is said twice - leaving `added` empty.
						And an empty `added` was being read as "the game
						drew nothing".

						So the mod hunted for a panel it already had: four
						hovers, each one taking the cursor off the region
						and closing the panel, six seconds, ending in "No
						details shown for this region" - which he heard
						right after hearing the details. Every region on
						the island, every time.

						panelChanged is the honest test and was already
						being computed right above, for the warning line.
						It asks whether the panel appeared, not whether
						THIS module is the one that gets to say it.
					--]]
					--[[
						2.11.71b: and a region the mod already has a
						verdict for is covered too.

						"No details shown for this region" is for a
						region the game draws nothing at all for. A
						region whose banner has been read before, whose
						state is in its own name because of it, and
						whose panel is on screen right now has details -
						they just did not change on this pass. Saying
						there are none is the one thing that is plainly
						false, and it drags the border list along with
						it.
					--]]
					local knownRegion = false
					if it.kind == "region" and it.index ~= nil then
						knownRegion =
							(ITBIslandMap.panelVerdict(it.index) ~= nil)
					end
					local covered = ((panelChanged or knownRegion)
						and #parts == 0)
						or (it.kind == "region" and it.state ~= 1)

					if #parts == 0 and not covered
						and it.kind == "region" and looks < 1 then
						--[[
							One more look, a beat later, against the SAME
							snapshot and without touching the cursor. Costs
							half a second when the region really is silent,
							and saves the panel every time the game was
							merely a moment behind.
						--]]
						--[[
							key-driven: the arrows. readPanel only runs
							for the stop he has just arrowed onto, and
							gives up the moment I.seq moves on, so every
							look and every retry below sits behind a key
							press of his. Nothing here fires because the
							mod arrived on the map. See
							screenreader_test.py.
						--]]
						looks = looks + 1
						LOGF("ITB IslandMap: nothing yet for %s, looking "
							.. "again before moving the cursor",
							tostring(it.name))
						modApi:scheduleHook(500, function() pcall(readPanel) end)
						return
					end

					if #parts == 0 and not covered
						and it.kind == "region" and not I.retrying then
						local offsets = { { 0, -45 }, { 0, 45 }, { -55, 0 }, { 55, 0 } }
						local try = (I.tryIndex or 0) + 1

						if offsets[try] then
							I.tryIndex = try
							I.retrying = true
							local ox, oy = aimAt(it, offsets[try][1],
								offsets[try][2])
							LOGF("ITB IslandMap: no panel for %s at render "
								.. "(%d,%d), trying %d,%d",
								tostring(it.name), ox, oy,
								offsets[try][1], offsets[try][2])
							ITBSpeech.hover(ox, oy)
							modApi:scheduleHook(600, function()
								pcall(function()
									I.retrying = false
									if I.active and I.seq == mySeq then focusItem(true) end
								end)
							end)
							return
						end

						--[[
							2.10.15: AND THE BORDERS, WHICH ARE OURS TO
							GIVE WHETHER THE GAME DRAWS ANYTHING OR NOT.

							2.10.14 appended them beside the panel's text,
							so they only arrived when the panel did. In
							the whole Pinnacle session the panel never
							did - every region logged "no panel for ...,
							trying 0,-45" - and he heard "No details shown
							for this region" eight times instead. The
							border list comes from islands.lua, not from
							the screen, so it belongs here most of all:
							this is the moment there is nothing else.
						--]]
						local b = (it.kind == "region" and it.state == 1) and ITBIslandMap.borderLine(it) or nil
						ITBSpeech.say("No details shown for this region."
							.. (b and (" " .. b .. ".") or ""), false)
						LOGF("ITB IslandMap: %s drew no panel from any of "
							.. "the four tried positions (state %s)%s",
							tostring(it.name), tostring(it.state),
							b and (" - said " .. b) or "")
					end

					if #parts > 0 or covered then
						I.tryIndex = 0
						if covered then
							LOGF("ITB IslandMap: %s - the panel was on screen "
								.. "and the reader had already said it, so "
								.. "nothing is hunted for",
								tostring(it.name))
						end
					end

					-- The environment is drawn on the map at all times, so it
					-- only belongs to a region that actually opened a panel.
					if env and panelChanged and it.kind == "region"
						and it.index ~= nil then
						-- 2.14.0: kept for the Region buffer, said or not.
						I.regionEnv = I.regionEnv or {}
						I.regionEnv[it.index] = env
					end
					if env and panelChanged and it.kind == "region"
						and not ITBScreenText.spokenRecently("Env", 3) then
						parts[#parts + 1] = "Warning, " .. env
					end

					--[[
						Learn which region this position really is.

						The panel names the region it belongs to. In the
						0.74.0 session a position announced as "Old Earth
						Park, mission available" opened a panel reading "No
						Vek Detected", so the positions and the region
						numbers disagreed. Matching the panel's name against
						the data corrects the mapping for good, on any
						island, without measuring anything.
					--]]
					if it.kind == "region" and it.region then
						local rd = rawget(_G, "RegionData")
						if type(rd) == "table" then
							for _, e in ipairs(added) do
								for i = 0, 7 do
									local reg = rd["region" .. i]
									if type(reg) == "table" and type(reg.name) == "string"
										and reg.name ~= "" and reg.name == e.text then
										if i ~= it.region then
											I.remap = I.remap or {}
											I.remap[it.region] = i
											LOGF("ITB IslandMap: the %s position is region%d, not region%d (panel said %s)",
												it.where or "?", i, it.region, e.text)
										end
									end
								end
							end
						end
					end

					--[[
						2.11.68: THE BORDERS ARE NOT APPENDED TO A PANEL.

						2.10.14 put them beside the panel's text, 2.10.15
						moved them to the no-panel case - "this is the
						moment there is nothing else" - and both ended up
						in the file, so a region WITH a panel still
						closed its reading with

						    Borders the region at the top centre, lower,
						    the region at the bottom left, the region at
						    the right, middle, lower and the region at
						    the bottom right

						after its objectives and its threat. That is the
						longest clause in the reading and the least
						urgent, and he asked for the border lists to
						stop. The state == 1 gate added here only spared
						the regions that have no mission; the one he
						pasted had one. They are still given where the
						screen shows nothing, which is the case 2.10.15
						meant.
					--]]

					if #parts > 0 then
						local whole = table.concat(parts, ". ")
						--[[
							A panel the mod can state better than the game
							wrote it is stated better. Everything else is
							passed through untouched.
						--]]
						local tidy = ITBScreenText and ITBScreenText.tidy
							and ITBScreenText.tidy(whole)
						ITBSpeech.say(tidy or whole, false)
                        if it.kind == "region" and ITBScreenText
                            and ITBScreenText.markSpokenText then
                            ITBScreenText.markSpokenText(parts, 2)
                        end
                        -- V12: the region reader also owns status and descriptive
						-- tooltip lines it has just spoken. V11 only owned
						-- objectives, leaving "Vek Threat Detected!" to be
						-- announced a second time by the forced-hover reader.
						-- Match the exact displayed text, not broad ID prefixes,
						-- and limit ownership to this region's announcement.
						if it.kind == "region" and ITBScreenText
							and ITBScreenText.markSpoken then
							local saidText = {}
							for _, phrase in ipairs(parts) do
								saidText[phrase] = true
							end
							local spokenIds = {}
							for id, entry in pairs(ITBScreenText.prev or {}) do
								if type(id) == "string" and type(entry.text) == "string"
									and saidText[entry.text:gsub("[\r\n]+", " ")] then
									spokenIds[#spokenIds + 1] = id
								end
							end
							if #spokenIds > 0 then
								ITBScreenText.ownPanel(spokenIds, 3)
								LOGF("ITB IslandMap: V12 claimed %d panel text id(s) for %s",
									#spokenIds, tostring(it.name))
							end
						end
					end
				end)
			end
			--[[
				2.11.55: READ IT WHEN IT IS THERE, NOT AT 700 MS.

				The keyboard answer is in: his 15:45 log, with the map
				reader standing aside, has forty arrow presses - 15
				down, 12 up, 9 right, 4 left - and every one of them

				    nothing on the screen changed

				with no pointer move of the mod's own beside it. The
				island map does not navigate by keyboard, so the hover
				stays. What can go is the waiting.

				Seven hundred milliseconds was a guess that had to
				cover the slowest case, and every region paid it
				whether the panel arrived in 120 ms or not at all.
				Eight regions walked is nearly six seconds of silence
				spent on a panel that is usually already drawn.

				So it is asked repeatedly instead, and read the moment
				something new appears. The 700 ms remains as the floor
				- if nothing has arrived by then the look happens
				anyway, exactly as before, and the sweep that follows
				is untouched.
			--]]
			local waited = 0
			local function poll()
				if not I.active or I.seq ~= mySeq then return end
				waited = waited + PANEL_STEP

				--[[
					Anything at all that was not on screen at the
					hover. The same test readPanel makes for
					panelChanged, so a poll can never fire on
					something readPanel will then discard.
				--]]
				local arrived = false
				pcall(function()
					for id, entry in pairs(ITBScreenText.prev or {}) do
						if type(id) == "string" and not id:find("^Env_")
							and before[id] ~= entry.text
							and type(entry.text) == "string" and entry.text ~= ""
						then
							arrived = true
							return
						end
					end
				end)

				if arrived or waited >= PANEL_FLOOR then
					if arrived and waited < PANEL_FLOOR then
						LOGF("ITB IslandMap: %s - the panel was up after "
							.. "%d ms, so it is read now rather than at %d",
							tostring(it.name), waited, PANEL_FLOOR)
					end
					pcall(readPanel)
					return
				end
				modApi:scheduleHook(PANEL_STEP, function() pcall(poll) end)
			end
			modApi:scheduleHook(PANEL_STEP, function() pcall(poll) end)
		end
	end
end

function ITBIslandMap.move(step)
	local n = #items()
	I.focus = I.focus + step
	if I.focus > n then I.focus = 1 end
	if I.focus < 1 then I.focus = n end
	focusItem()
end

--[[
	2.11.32: N, STRAIGHT TO THE NEXT REGION THAT STILL HAS A MISSION.

	    "is it possible to disable the regions that I already did ?"

	Taking them out of the list is the one thing not to do. The list
	stopped reordering itself in 2.11.31 precisely so that a position
	he has learned stays where it is - and a list that loses an item
	every time he wins moves everything after it, which is the same
	complaint with a different cause. Eight regions, always in the same
	eight places.

	What he actually wants from that is to stop walking past the ones
	he has finished, and a key does it without touching the list. N
	steps to the next region whose state is 1, wrapping, and says so
	when there are none left. The arrows still reach everything.

	Returns false when there was nothing to jump to, so the caller can
	decide whether the key was used.
--]]
--[[
	2.11.57: the screen's own verdict on one region, and whether it
	disagrees with the table.

	Kept per island, because every region index means something else
	on the next one. "mission" means the game drew a threat banner
	for it; "destroyed" and "none" mean it drew the banner that says
	there is nothing to fight.
--]]
local BANNER_MEANS = {
	Mission_Failed = "destroyed",
	Mission_None   = "none",
	Mission_Final  = "mission",
	Mission_Hard   = "mission",
	Mission_Normal = "mission",
	Mission_Easy   = "mission",
}

-- Observations are valid only for the current presentation of the map.
-- Re-entering the map (including Main Menu -> Continue) can change region
-- states without changing the island index. Never carry old UI observations
-- across that boundary.
local function clearPanelObservations(reason)
    local here = tostring(islandIndex())
    if I.bannerFor ~= here then
        I.names = {}
        -- 2.14.0: and the objectives. rememberBanner clears them when the
        -- island changes, but only if it is the one that notices - and this
        -- runs first, on map open, and sets bannerFor below. So region 3's
        -- objectives on the last island were still here for region 3 of the
        -- next one, waiting to be read as its own.
        I.regionObjs, I.regionEnv = {}, {}
    end
    I.bannerFor = here
    I.banners = {}
    LOGF("ITB REGION DIAG: cleared panel observations (%s) island=%s",
        tostring(reason), tostring(I.bannerFor))
end

-- If a save/restore refreshes RegionData while the map stays open, invalidate
-- the panel cache as well. This reads data only and does not touch game state.
local function checkPanelDataGeneration()
    local rd = rawget(_G, "RegionData")
    local island = tostring(islandIndex())
    local signature = island
    if type(rd) == "table" then
        signature = signature .. ":" .. tostring(rd.iBattleRegion)
        for index = 0, 7 do
            local r = rd["region" .. index]
            signature = signature .. ":" .. tostring(type(r) == "table" and r.state or nil)
        end
    end
    if I.panelDataSignature ~= signature then
        if I.panelDataSignature ~= nil then
            clearPanelObservations("region data changed")
        end
        I.panelDataSignature = signature
    end
end

function ITBIslandMap.rememberBanner(index, banner, state)
	local here = tostring(islandIndex())
	if I.bannerFor ~= here then
		-- Region indices mean something else on the next island, so what
		-- was learned about them goes with it. regionObjs rides along.
		I.bannerFor, I.banners, I.regionObjs = here, {}, {}
		I.regionEnv = {}
	end
	local was = I.banners[index]
	I.banners[index] = banner
    if was ~= banner then
        local rd = rawget(_G, "RegionData")
        local r = type(rd) == "table" and rd["region" .. tostring(index)] or nil
        LOGF("ITB REGION DIAG: panel-change region=%s banner=%s savedState=%s", 
            tostring(index), tostring(banner), tostring(type(r) == "table" and r.state or "nil"))
    end
	if was ~= banner then
		local means = BANNER_MEANS[banner]
		local agrees =
			(means == "mission"   and state == 1) or
			(means == "destroyed" and state == 3) or
			(means == "none"      and (state == 0 or state == 2))
		LOGF("ITB IslandMap: region %s - the screen says %s (%s), the "
			.. "table says state %s: %s", tostring(index), tostring(banner),
			tostring(means), tostring(state),
			agrees and "they agree" or "THE SCREEN WINS")
	end
end

--[[
	"mission", "destroyed", "none", or nil when this region's panel
	has not been seen on this island yet.
--]]
function ITBIslandMap.panelVerdict(index)
	if I.bannerFor ~= tostring(islandIndex()) then return nil end
	local b = I.banners and I.banners[index]
	return b and BANNER_MEANS[b] or nil
end

--[[
	Is there a mission here to go and fight?

	The screen first, the table only where the screen has not spoken.
	His 16:25 log is the case for that order: state 1 on a region the
	game calls destroyed, and state 2 on the tower holding the
	island's last stand.
--]]
function ITBIslandMap.hasMission(it)
	if type(it) ~= "table" or it.kind ~= "region" then return false end
	local v = it.index and ITBIslandMap.panelVerdict(it.index)
	if v == "mission" then return true end
	if v == "destroyed" or v == "none" then return false end
	return it.state == 1
end

function ITBIslandMap.nextOpen(step)
	step = (tonumber(step) == -1) and -1 or 1
	local list = items()
	local n = #list
	if n == 0 then return false end

	local here = tonumber(I.focus) or 0
	for i = 1, n do
		local idx = ((here - 1 + i * step) % n) + 1
		local it = list[idx]
		if ITBIslandMap.hasMission(it) then
			I.focus = idx
			focusItem()
			return true
		end
	end

	--[[
		None, which is worth hearing: on a finished island it means the
		headquarters is what is left, and before the game has written
		the states it means the mod cannot tell yet.
	--]]
	local know = false
	for _, it in ipairs(list) do
		if type(it) == "table" and it.kind == "region" and it.state ~= nil then
			know = true
		end
	end
	if know then
		ITBSpeech.say("No region on this island still has a mission.")
	else
		ITBSpeech.say("The game has not said which regions have missions yet.")
	end
	return false
end

--[[
	The mission briefing panel.

	Clicking a region opens it: the region's name, a status banner, the
	bonus objectives and a tooltip explaining what the reward is. Until
	now the mod opened it and said nothing about it - the 1.39.0 log
	shows the click landing ("Central Museums ... click at render
	(595,534), state Island -> Island") and then only the hover tooltip
	being read, three times over.

	Its text ids, from that session's scan:

	  Mission_Easy          "Defensive Shields Active!"
	  Mission_Normal        "Vek Threat Detected!"
	  Bonus_Objetives_Title "BONUS OBJECTIVES"   (the game's own typo)
	  Bonus_Simple_Mechs    "End battle with less than 4 Mech Damage"
	  TipTitle_RepObj       "Reputation Objective"
	  TipText_RepObj        "Rewards Corporate Reputation, used to buy
	                         equipment."

	WHICH BANNER IS THIS REGION'S. Both Mission_Easy and Mission_Normal
	were drawn in that frame, because the island map behind the panel is
	still drawing every other region's label too. They are told apart by
	WHEN they appeared: the map's labels have been on screen since the
	map opened, the panel's text arrived with the panel. The screen text
	module records firstSeen for exactly this kind of question.
--]]
--[[
	2.11.22: THE WHOLE PANEL, BY ITS OWN IDS.

	    the mod read:  "1 of 3. Region at the right, middle, upper.
	                    2 of 3. Start Mission.
	                    3 of 3. No bonus objectives"
	    the screen held: Excavation Site. Vek Threat Detected! Two bonus
	                    objectives. TIDAL WAVES. Protect the Power
	                    Generator.

	His 11:15 scan names every line of it, with the game's own ids:

	    Mission_Normal                     = Vek Threat Detected!
	    Env_Tides_StratText                = TIDAL WAVES
	    Warning_Title                      = WARNING!
	    Bonus_Objetives_Title              = BONUS OBJECTIVES
	    Bonus_Simple_Mechs                 = End battle with less than 4
	                                         Mech Damage
	    Bonus_Simple_Asset|Power Generator = Protect the Power Generator
	    Str_Nimbus_Name                    = Power Generator
	    Mission_Map_Deploy                 = Start Mission

	Two faults, both visible there. The banner was matched on "^Mission_"
	and Mission_Map_Deploy matches it, so the heading of the briefing was
	the START MISSION button. And everything was filtered to text first
	seen in the last three seconds, which was right when the panel only
	appeared on a click and is wrong now that hovering a region draws the
	same panel: by the time he pressed Enter the objectives were seconds
	old and were all thrown away.

	Both go. The panel's lines are taken by the family their ids belong
	to, from whatever the game is drawing at that moment - and that is
	safe, because the screen text module rebuilds its list every frame,
	so what is on screen IS this panel.

	One thing the panel does not give is the region's name. "Excavation
	Site" is nowhere in the text the game asks for; it is drawn from the
	C++ directly, which is why it is still the save that has to supply it.

	The difficulty banner is the one id the map behind the panel also
	draws - every region has one - so when more than one is on screen the
	newest wins, which is the panel's.
--]]
local BRIEF_BANNER = {
	Mission_Easy = true, Mission_Normal = true, Mission_Hard = true,
}

--[[
	2.11.23: THE PANEL IS NOT ALL DRAWN IN ONE FRAME.

	    briefing - Colonial Park ... | Vek Threat Detected! | No bonus
	               objectives
	    and twelve seconds later, hovering the same region:
	    new text burst of 3 strings: Defend the Train | Vek Threat
	               Detected! | BONUS OBJECTIVES

	Colonial Park has a bonus objective; the briefing said it had none.
	The region beside it fared better and still lost one:

	    11:30:20  new text burst: Defend the Artillery Support | Coal
	              Plant | Protect the Coal Plant
	    11:30:23  briefing - Secondary Archives ... | 1 bonus objective
	              | Protect the Coal Plant

	The screen text module keeps only what the game drew in the LAST
	frame, and the game does not draw this panel all at once - the
	heading arrives, then the objectives, over several frames while the
	panel slides in. One look at that list is one frame of a panel that
	is still assembling.

	So the panel is sampled a few times over a second and the samples
	merged, keyed by id. What is read out is everything the panel showed
	during that second, which is the panel.
--]]
local function collectPanel(acc)
	if ITBScreenText == nil or ITBScreenText.prev == nil then return acc end
	for _, e in pairs(ITBScreenText.prev) do
		if type(e.text) == "string" and e.text ~= "" and e.text ~= e.id
			and type(e.id) == "string" then
			local old = acc[e.id]
			if old == nil or (e.firstSeen or 0) > (old.firstSeen or 0) then
				acc[e.id] = { id = e.id, text = e.text, order = e.order or 0,
					firstSeen = e.firstSeen or 0 }
			end
		end
	end
	return acc
end
ITBIslandMap.collectPanel = collectPanel

local function briefingLines(regionName, acc)
	local lines = {}
	if regionName then lines[#lines + 1] = regionName end

	if acc == nil then acc = collectPanel({}) end

	local banner, bannerAt = nil, -1
	local env, warned, mission = nil, false, nil
	local objectives, reward, seen = {}, {}, {}

	local all = {}
	for _, e in pairs(acc) do all[#all + 1] = e end
	table.sort(all, function(a, b) return (a.order or 0) < (b.order or 0) end)

	for _, e in ipairs(all) do
		local t = e.text:gsub("[\r\n]+", " "):gsub("%s+", " ")
		local id = e.id

		if BRIEF_BANNER[id] then
			-- The map draws one of these per region; the panel's is the
			-- one that arrived last.
			if (e.firstSeen or 0) > bannerAt then
				banner, bannerAt = t, (e.firstSeen or 0)
			end
		elseif id == "Warning_Title" then
			warned = true
		elseif id:find("^Env_") and id:find("StratText$") then
			env = t
		elseif id == "Bonus_Objetives_Title" then
			-- The heading; the objectives themselves follow.
		elseif id:find("^Mission_.*_Obj") or id:find("^Mission_.*_PreGame") then
			--[[
				2.11.24: THE MISSION'S OWN OBJECTIVE WAS NEVER READ.

				    "the brief screen is still read wrongly"

				    briefing - Colonial Park ... | Vek Threat Detected!
				               | No bonus objectives

				and his 11:42 scan of that very panel:

				    Mission_Train_Obj     = Defend the Train
				    Bonus_Objetives_Title = BONUS OBJECTIVES
				    Mission_Normal        = Vek Threat Detected!
				    Mission_Map_Deploy    = Start Mission

				"No bonus objectives" was true - that heading really has
				nothing under it - and the line that matters was sitting
				right there unread. Defend the Train IS the mission. The
				R reader has taken Mission_*_Obj since 1.46.0; this one
				only ever looked at Bonus_.
			--]]
			if mission == nil then mission = t end
		elseif id:find("^Bonus_") then
			if not seen[t] then
				seen[t] = true
				objectives[#objectives + 1] = t
			end
		elseif id:find("^TipTitle_") or id:find("^TipText_") then
			reward[#reward + 1] = t
		end
	end

	if banner then lines[#lines + 1] = banner end
	if mission then lines[#lines + 1] = mission end

	if env then
		lines[#lines + 1] = (warned and "Warning, " or "") .. env
	elseif warned then
		lines[#lines + 1] = "Warning"
	end

	if #objectives > 0 then
		lines[#lines + 1] = string.format("%d bonus objective%s",
			#objectives, (#objectives == 1) and "" or "s")
		for _, o in ipairs(objectives) do lines[#lines + 1] = o end
	elseif #lines > 0 then
		-- Only when the panel gave something else. "No bonus objectives"
		-- about a panel that said nothing at all is not a reading, it is
		-- a sentence about nothing.
		lines[#lines + 1] = "No bonus objectives"
	end

	for _, r in ipairs(reward) do lines[#lines + 1] = r end

	return lines
end

-- The harness reads the same builder the panel reader uses.
ITBIslandMap.briefingForTest = briefingLines

--[[
	Read the panel, and keep its lines so the arrows can walk them.
--]]
local function readBriefing(regionName)
	--[[
		Three looks over a second, merged, because the game draws this
		panel over several frames and one look catches a panel that is
		still assembling.
	--]]
	local acc = collectPanel({})
	local mine = (I.briefSeq or 0) + 1
	I.briefSeq = mine

	local function finish()
		if I.briefSeq ~= mine then return end
		I.brief = briefingLines(regionName, acc)
		I.briefAt = 0

		local parts = {}
		for i, l in ipairs(I.brief) do
			if i < #I.brief and not l:find("[%.%?!:,]$") then l = l .. "." end
			parts[#parts + 1] = l
		end
		parts[#parts + 1] = "Arrows read the briefing again. Enter starts the "
			.. "mission. Escape closes it."

		LOGF("ITB IslandMap: briefing - %s", table.concat(I.brief, " | "))
		ITBSpeech.say(table.concat(parts, " "), false)
	end

	modApi:scheduleHook(400, function()
		pcall(function() if I.briefSeq == mine then collectPanel(acc) end end)
	end)
	modApi:scheduleHook(800, function()
		pcall(function() if I.briefSeq == mine then collectPanel(acc) end end)
	end)
	modApi:scheduleHook(1100, function() pcall(finish) end)
end
ITBIslandMap.readBriefingForTest = readBriefing

--[[
	Returns false when there is nothing to read, so the caller can let
	the arrows fall through to the map instead of eating them.
--]]
function ITBIslandMap.briefMove(step)
	local list = I.brief or {}
	if #list == 0 then return false end
	I.briefAt = (I.briefAt or 0) + step
	if I.briefAt > #list then I.briefAt = 1 end
	if I.briefAt < 1 then I.briefAt = #list end
	ITBSpeech.sayf("%d of %d. %s", I.briefAt, #list, list[I.briefAt])
	return true
end

local function state()
	local ok, s = pcall(function() return modApi:getGameState() end)
	if ok then return s end
	return nil
end

local function verify(it, point, before)
	LOGF("ITB IslandMap: %s click at render (%d,%d) of %dx%d, state %s -> %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		tostring(before), tostring(state()))
end

--[[
	Click the briefing panel to start the previewed mission.

	1.59.0: lifted out of the key handler so that Enter can reach it by
	either route - the briefing flag being set, or the panel simply being
	found on screen when the flag has slipped.
--]]
function ITBIslandMap.startMission()
	local x, y, w, h = nil, nil, nil, nil
	pcall(function()
		if ITBUiScan == nil then return end
		if ITBUiScan.hurry then ITBUiScan.hurry() end
		x, y, w, h = ITBUiScan.rectOf("minimap_outline", 3.0)
	end)

	if x == nil then
		ITBSpeech.say("Cannot find the mission panel. Put the cursor on it and "
			.. "press Shift F9, or press F10 then send the log.")
		return
	end

	local point = {
		x = math.floor(x + w / 2 + 0.5),
		y = math.floor(y + h / 2 + 0.5),
	}
	local before = state()
	ITBSpeech.say("Starting the mission")
	ITBSpeech.click(point.x, point.y)
	LOGF("ITB IslandMap: start click on the mission panel at (%d,%d), panel %dx%d at (%d,%d)",
		point.x, point.y, w, h, x, y)

	modApi:scheduleHook(1500, function()
		pcall(function()
			if state() == before then
				ITBSpeech.say("It did not start. Press Escape to close the briefing "
					.. "and try again.", false)
			else
				I.briefing = false
			end
		end)
	end)
end

--[[
	Close the mission briefing by clicking off the island.

	The game has no button and no key for this - images.lua's
	select_mission_leave belongs to the island-complete panel, not to
	this one - so the way back is a click on open water. The point is
	not a new measurement: it is taken from the region table that his
	screenshot already verified, one step out from the leftmost region
	and one step below the lowest, then kept clear of the mech column
	down the left edge and of the screen's own border.
--]]
function ITBIslandMap.closeBriefing()
	local minx, maxy
	for _, it in ipairs(items()) do
		if it.kind == "region" and it.sx then
			local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
			minx = (minx == nil or x < minx) and x or minx
			maxy = (maxy == nil or y > maxy) and y or maxy
		end
	end

	local w, h = ScreenSizeX(), ScreenSizeY()
	local x = math.floor(math.max(160, (minx or (w * 0.4)) - 120) + 0.5)
	local y = math.floor(math.min(h - 40, (maxy or (h * 0.7)) + 90) + 0.5)

	LOGF("ITB IslandMap: closing the briefing with a click on open water "
		.. "at render (%d,%d), left of %d and below %d",
		x, y, math.floor(minx or -1), math.floor(maxy or -1))
	ITBSpeech.say("Closing the briefing", false)
	ITBSpeech.click(x, y)

	--[[
		2.11.23: patient, because the click is not instant.

		    11:29:59  closing the briefing with a click on open water
		              at render (243,681)
		    11:30:01  the briefing is still on screen after the click
		    11:30:05  the briefing panel is gone, the map has the arrows

		It closed. The check simply looked a second and a half after a
		click his companion takes a second to deliver, and called a
		working close a failure. waitUntilGone is the same patience the
		tip box already uses.
	--]]
	local function gone()
		if ITBUiScan == nil then return true end
		if ITBUiScan.hurry then ITBUiScan.hurry() end
		return ITBUiScan.rectOf("minimap_outline", 2.0) == nil
	end

	ITBSpeech.waitUntilGone(gone, 5000,
		function(waited)
			I.briefing = false
			I.brief = nil
			LOGF("ITB IslandMap: the briefing closed after %d ms", waited)
			ITBSpeech.say("Briefing closed", false)
		end,
		function()
			I.briefing = true
			LOG("ITB IslandMap: the briefing is still on screen five seconds "
				.. "after the click on open water")
			ITBSpeech.say("The briefing is still open. Press Escape again, "
				.. "or move the cursor off the island and press Shift F9.",
				false)
		end)
end

-- Escape while a briefing may be open. Returns true when the mod has
-- answered the key and false when the game should have it. Named for
-- the harness, which drives the same function the key hook drives.
function ITBIslandMap.escapeForTest()
	local there = nil
	pcall(function()
		if ITBUiScan == nil then return end
		if ITBUiScan.hurry then ITBUiScan.hurry() end
		there = ITBUiScan.rectOf("minimap_outline", 3.0)
	end)

	if there == nil then
		LOG("ITB IslandMap: Escape with no briefing panel on screen, so "
			.. "the game gets the key")
		I.briefing = false
		I.brief = nil
		return false
	end

	pcall(ITBIslandMap.closeBriefing)
	return true
end

function ITBIslandMap.activate()
	--[[
		1.59.0: if the briefing panel is on screen, Enter starts the
		mission, whatever the mod's own flag says.

		The flag is a belief about the world and it was wrong once
		already. The panel itself is the fact, so it is asked for
		directly - at full scanner speed, so the answer is current -
		before anything else is considered. Without this, a flag that
		slips leaves the player unable to start a mission at all, with
		Enter quietly re-opening a briefing that was already open.
	--]]
	if not I.briefing then
		local back = nil
		pcall(function()
			if ITBUiScan == nil then return end
			if ITBUiScan.hurry then ITBUiScan.hurry() end
			back = ITBUiScan.rectOf("minimap_outline", 3.0)
		end)
		if back ~= nil then
			LOG("ITB IslandMap: the briefing panel is on screen after all, "
				.. "so Enter starts the mission")
			I.briefing = true
			I.briefMisses = 0
			return ITBIslandMap.startMission()
		end
	end

	local it = items()[I.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBIslandMap.move(1) end

	if it.kind == "briefings" then speakBriefings() return end

	if it.kind == "gamebutton" then
		-- The registry's rect is already in the game's own coordinates.
		ITBSpeech.sayf("Pressing %s", it.name)
		ITBUiButtons.press(it.entry)
		return
	end
	if it.kind == "info" or it.kind == "unmeasured" then focusItem() return end

	--[[
		2.11.20: THE CLICK WAS WORKING. THE TEST FOR IT WAS NOT.

		2.11.17 swapped the click for the game's own Select Mech key, on
		his 06:23 log reading "three clicks and nothing, then one
		keypress". His 08:19 log says that was the wrong conclusion:

		    08:19:56  Mech 1 - pressing the game's own key for it
		              (Settings.hotkeys[4] = 97, virtual key 65)
		    08:19:56  key tap requested, virtual key 65
		    08:19:57  Mech 1 - the mech screen is still not open
		    08:20:01  Mech 2 ... virtual key 83 ... still not open
		    08:20:03  Mech 3 ... virtual key 68 ... still not open

		Three keys, his own bindings, and the screen never opened once.
		Going back to the earlier log with that in hand, the click at
		06:23:14 and the screen opening at 06:23:15 are a second apart,
		which is exactly how long his companion takes to deliver a click
		- so the CLICK opened it and the A he pressed by hand landed
		after it was already open.

		What was broken was the test. "state Island -> Island" can never
		see this screen: it is drawn over the island map and the game
		state does not change. Three working clicks were reported as
		three failures, and I believed the report.

		So the click comes back, and what is judged is the mech screen
		itself. The key stays as the second try, for a click the game
		does not take.
	--]]
	if it.kind == "mech" then
		local openBefore = (ITBMechScreen ~= nil) and ITBMechScreen.active
		local mx, my = aimAt(it)
		local mp = { x = math.floor(mx + 0.5), y = math.floor(my + 0.5) }

		LOGF("ITB IslandMap: %s - clicking the portrait at render (%d,%d)",
			it.name, mp.x, mp.y)
		ITBSpeech.say("Opening " .. it.name)
		ITBSpeech.click(mp.x, mp.y)

		modApi:scheduleHook(1600, function()
			pcall(function()
				if (ITBMechScreen ~= nil) and ITBMechScreen.active then
					LOGF("ITB IslandMap: %s - the mech screen is open", it.name)
					return
				end

				-- The game's own key for this mech, from his own
				-- settings, as the second try.
				local n = tonumber(string.match(tostring(it.name), "(%d+)%s*$"))
				local keys = modApi and modApi.hotkey and modApi.hotkey.keys
				local code = (n ~= nil and n >= 1 and n <= 3
					and type(keys) == "table") and keys[3 + n] or nil
				local vk = code and ITBSpeech.keyCodeFor(code) or nil
				if vk == nil then
					LOGF("ITB IslandMap: %s - the click did not open it and "
						.. "hotkeys[%s] = %s cannot be tapped", it.name,
						tostring(n and (3 + n)), tostring(code))
					if not openBefore then
						ITBSpeech.say("That did not open the mech screen.", false)
					end
					return
				end

				LOGF("ITB IslandMap: %s - the click did not open it, trying "
					.. "the game's own key (hotkeys[%d] = %s, virtual key %d)",
					it.name, 3 + n, tostring(code), vk)
				ITBSpeech.key(vk)
				modApi:scheduleHook(1200, function()
					pcall(function()
						local open = (ITBMechScreen ~= nil) and ITBMechScreen.active
						LOGF("ITB IslandMap: %s - after the key the mech screen "
							.. "is %s", it.name, open and "open" or "still not open")
						if not open and not openBefore then
							ITBSpeech.say("That did not open the mech screen.", false)
						end
					end)
				end)
			end)
		end)
		return
	end

	local x, y = aimAt(it)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	local before = state()
	ITBSpeech.click(point.x, point.y)
	if it.kind == "region" then
		I.briefing = true
		I.brief = nil
		-- Given a moment to draw before it is read.
		modApi:scheduleHook(900, function()
			pcall(function()
				if I.briefing then readBriefing(it.name) end
			end)
		end)
	end
	modApi:scheduleHook(1200, function() pcall(verify, it, point, before) end)
end

-- --------------------------------------------------------------- logging

-- The per-region save data is not yet understood; record its shape once.
local function logRegions(force)
	-- Logged every time the map opens, not once per session: in the 0.60.0
	-- session the region entries were missing entirely when the map
	-- appeared, so a single early look told us nothing.
	if not force and I.logged and (os.clock() - I.logged) < 20 then return end
	I.logged = os.clock()
	I.mapLogged = nil
	LOGF("ITB IslandMap: ---- region dump (%s) ----",
		force and "settled, a few seconds after the map opened" or "as the map opened")

	-- Where the spendable amounts really live: SquadData read 1 core and
	-- 1 reputation in one session and 0 in the next, so GAME is logged too
	-- in case it holds the current figures.
	local g = rawget(_G, "GAME")
	if type(g) == "table" then
		local kv = {}
		for k, v in pairs(g) do
			if type(v) ~= "table" and type(v) ~= "function" then
				kv[#kv + 1] = tostring(k) .. "=" .. tostring(v)
			end
		end
		table.sort(kv)
		LOGF("ITB IslandMap: GAME holds { %s }", table.concat(kv, " "):sub(1, 700))
	end

	-- What RegionData actually holds right now.
	local rd0 = rawget(_G, "RegionData")
	if type(rd0) == "table" then
		local keys = {}
		for k, v in pairs(rd0) do
			keys[#keys + 1] = tostring(k) .. "=" .. (type(v) == "table" and "<table>" or tostring(v))
		end
		table.sort(keys)
		LOGF("ITB IslandMap: RegionData holds { %s }", table.concat(keys, " "))
	end
	LOGF("ITB IslandMap: corporation %s, GAME.Island %s",
		tostring(currentCorp()), tostring(GAME and GAME.Island))

	--[[
		2.9.6: whether the region table belongs to this island, and what
		is in the four per-island tables beside it.

		RegionData carries island0 to island3 alongside region0 to
		region7, and on 13 October the region0..7 set was still the first
		island's while the game was on the second. If the live regions for
		an island live in its own island table, this line will show it and
		the mod can read from there instead of hedging.
	--]]
	pcall(function()
		local stale, why = ITBIslandMap.regionsStale()
		LOGF("ITB IslandMap: region table %s%s",
			stale and "is STALE - " or "matches this island",
			stale and why or "")

		local rd = rawget(_G, "RegionData")
		if type(rd) ~= "table" then return end
		for i = 0, 3 do
			local t = rd["island" .. i]
			if type(t) == "table" then
				local keys = {}
				for k, v in pairs(t) do
					keys[#keys + 1] = tostring(k) .. "="
						.. (type(v) == "table" and "<table>" or tostring(v))
				end
				table.sort(keys)
				LOGF("ITB IslandMap: RegionData.island%d { %s }", i,
					table.concat(keys, " "):sub(1, 400))
			end
		end
	end)

	--[[
		What Game can actually be asked.

		The comment above amountFor says Game offers only GetSquad,
		GetCorp, GetSector and GetPower, which is why reputation is taken
		from the save and lags. That list was assembled by trying names.
		Listing the method table settles it: if there is a live getter
		for reputation, cores or saved people, its name is in here, and
		the save can stop being the source.
	--]]
	pcall(function()
		local g = rawget(_G, "Game")
		if g == nil then LOG("ITB IslandMap: there is no Game object") return end
		--[[
			1.84.0: listing the methods cannot work. The 8 October log
			answered the question the old code asked - "Game is userdata,
			its __index is function" - and a function __index has no table
			to walk, so no amount of iterating will ever name a method.

			Names have to be tried one at a time instead. Each is asked
			for and called; what comes back goes to the log, so one press
			settles whether the game will tell us the live reputation and
			cores instead of the save, which mid-run holds neither.
		--]]
		local tryNames = {
			"GetSquad", "GetCorp", "GetSector", "GetPower", "GetIsland",
			"GetMoney", "GetReputation", "GetCores", "GetReactorCores",
			"GetSavedPeople", "GetRep", "GetPawn", "GetTeamPawn",
			"GetMech", "GetSquadPawn", "GetDifficulty",
		}
		local found, missing = {}, {}
		for _, name in ipairs(tryNames) do
			local okg, fn = pcall(function() return g[name] end)
			if okg and fn ~= nil then
				local okc, val = pcall(function() return g[name](g) end)
				found[#found + 1] = name .. "=" ..
					(okc and (type(val) == "table" and "<table>" or tostring(val))
					      or "error")
			else
				missing[#missing + 1] = name
			end
		end
		LOGF("ITB IslandMap: Game answers to %d name(s): %s",
			#found, table.concat(found, " "))
		LOGF("ITB IslandMap: Game has no %s", table.concat(missing, " "))
	end)

	-- And what the saved squad holds, since reputation is taken from it.
	pcall(function()
		local sd = rawget(_G, "SquadData")
		if type(sd) ~= "table" then
			LOGF("ITB IslandMap: SquadData is %s", type(sd))
			return
		end
		local kv = {}
		for k, v in pairs(sd) do
			if type(v) ~= "table" and type(v) ~= "function" then
				kv[#kv + 1] = tostring(k) .. "=" .. tostring(v)
			end
		end
		table.sort(kv)
		LOGF("ITB IslandMap: SquadData holds { %s }", table.concat(kv, " "):sub(1, 900))
	end)

	--[[
		2.11.14: where the game is drawing this island, and the mechs.

		His 22:48 session had every hover miss and every mech click land
		on water, and neither was visible in the log until he pressed
		Shift F10 by hand. One line each, every time the map opens.
	--]]
	pcall(function()
		if ITBUiScan and ITBUiScan.hurry then ITBUiScan.hurry() end
		local island, parts = islandIndex(), {}
		for r = 0, 7 do
			local x, y, w, h = regionArtRect(island, r)
			parts[#parts + 1] = x and string.format("%d:(%d,%d)", r,
				x + w / 2, y + h / 2) or string.format("%d:none", r)
		end
		--[[
			2.11.15: kept as a comparison only. These are positions in
			the island's own surface, not on the screen - his 23:05
			companion log hovered Old Town's at screen (1126,748) when
			the region is at (855,558) - so they are written down beside
			the measured points rather than used instead of them.
		--]]
		LOGF("ITB IslandMap: region artwork for island %s (NOT used for "
			.. "aiming, written down for comparison), centres: %s",
			tostring(island), table.concat(parts, " "))

		local aims = {}
		for _, it in ipairs(items()) do
			if it.kind == "region" then
				local ax, ay = aimAt(it)
				aims[#aims + 1] = string.format("%s:(%d,%d)",
					tostring(it.index), ax, ay)
			end
		end
		LOGF("ITB IslandMap: where the arrows will hover, render: %s",
			table.concat(aims, " "))

		local list, drawnNow = mechArtRects()
		local where = {}
		for i, e in ipairs(list) do
			where[#where + 1] = string.format("%d:(%d,%d) %s", i,
				e.x + (e.w or 0) / 2, e.y + (e.h or 0) / 2, e.path)
		end
		LOGF("ITB IslandMap: %d mech artwork(s) among %d image(s) drawn: %s",
			#list, drawnNow, (#where > 0) and table.concat(where, " ") or "none")
	end)
	--[[
		1.51.0: one region must not be able to silence the other seven.

		The 1.50.0 log stops dead after "region2 ... tables: player": the
		inner walk into region2.player threw, the whole dump is inside one
		pcall, and regions 3 to 7 were never written. Region 3 is the one
		the player had just secured - the exact row needed to explain why
		a finished mission still reads as available. Each region, each
		nested table and each mission lookup now gets its own pcall, so a
		failure costs one line and says so.
	--]]
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then return end
	for i = 0, 7 do
		local okRegion, errRegion = pcall(function()
		local r = rd["region" .. i]
		if type(r) == "table" then
			local kv, nested = {}, {}
			for k, v in pairs(r) do
				if type(v) ~= "table" then
					kv[#kv + 1] = tostring(k) .. "=" .. tostring(v)
				else
					nested[#nested + 1] = tostring(k)
				end
			end
			table.sort(kv)
			LOGF("ITB IslandMap: region%d %s | tables: %s", i,
				table.concat(kv, " "), table.concat(nested, ","))

			-- Deeper into any region that actually has more, and into the
			-- mission it names: the rewards shown as icons are not in the
			-- region itself (0.62.0 log), so they must come from the
			-- mission.
			for _, key in ipairs(nested) do
				local okInner, errInner = pcall(function()
					local inner = {}
					for k2, v2 in pairs(r[key]) do
						inner[#inner + 1] = tostring(k2) .. "=" ..
							(type(v2) == "table" and "<table>" or tostring(v2))
					end
					table.sort(inner)
					LOGF("ITB IslandMap: region%d.%s { %s }", i, key,
						table.concat(inner, " "):sub(1, 700))
				end)
				if not okInner then
					local seenKey = key .. "|" .. tostring(errInner)
					local seen = I.unreadable[seenKey]
					if seen == nil then
						I.unreadable[seenKey] = 1
						LOGF("ITB IslandMap: region%d.%s could not be read: "
							.. "%s (further copies of this one are counted, "
							.. "not written)", i, key, tostring(errInner))
					else
						I.unreadable[seenKey] = seen + 1
						if (seen + 1) % 50 == 0 then
							LOGF("ITB IslandMap: %s has now refused to be "
								.. "read %d times: %s", key, seen + 1,
								tostring(errInner))
						end
					end
				end
			end

			if type(r.mission) == "string" and r.mission ~= "" then
				local okm, errm = pcall(function()
					local m = rawget(_G, r.mission)
					if type(m) == "table" then
						local kv2 = {}
						for k2, v2 in pairs(m) do
							kv2[#kv2 + 1] = tostring(k2) .. "=" ..
								(type(v2) == "table" and "<table>" or tostring(v2))
						end
						table.sort(kv2)
						LOGF("ITB IslandMap: mission %s { %s }", r.mission,
							table.concat(kv2, " "):sub(1, 700))
					else
						LOGF("ITB IslandMap: mission %s is not a global (%s)",
							r.mission, type(m))
					end
				end)
				if not okm then
					LOGF("ITB IslandMap: mission %s could not be read: %s",
						r.mission, tostring(errm))
				end
			end
		else
			LOGF("ITB IslandMap: region%d is %s, not a table", i, type(r))
		end
		end)
		if not okRegion then
			LOGF("ITB IslandMap: region%d could not be read: %s", i, tostring(errRegion))
		end
	end

	--[[
		2.11.35: GAME.Missions, which may not be a snapshot at all.

		RegionData, SquadData and GameData are the three the loader
		reassigns from the save (modapi/savedata.lua
		restoreGameVariables), and they are the three that go stale
		between a mission ending and the game writing itself out. GAME
		is not among them.

		So if GAME.Missions already carries the boss mission while
		RegionData still says the headquarters has none - his 20:50
		board, where the save he sent afterwards had region7 holding
		Mission8 - then there IS a fresh source and the reload is
		avoidable. If it carries the same eight slots either way, there
		is not, and the blind path in items() is the honest answer.

		One line per map opening settles it either way.
	--]]
	pcall(function()
		local g = rawget(_G, "GAME")
		if type(g) ~= "table" or type(g.Missions) ~= "table" then
			LOG("ITB IslandMap: GAME.Missions cannot be read")
			return
		end
		local rd = rawget(_G, "RegionData")
		local slotOf = {}
		if type(rd) == "table" then
			for i = 0, 7 do
				local r = rd["region" .. i]
				local slot = (type(r) == "table") and tostring(r.mission or "")
					or ""
				local n = tonumber(slot:match("^Mission(%d+)$"))
				if n ~= nil then slotOf[n] = i end
			end
		end
		local out, count = {}, 0
		for n = 1, 16 do
			local m = g.Missions[n]
			if type(m) == "table" then
				count = count + 1
				out[#out + 1] = string.format("%d=%s%s", n,
					tostring(m.ID),
					(slotOf[n] ~= nil)
						and (" (region" .. slotOf[n] .. ")") or " (no region)")
			end
		end
		LOGF("ITB IslandMap: GAME.Missions holds %d: %s", count,
			table.concat(out, " "))
	end)
end

-- --------------------------------------------------------------- install

--[[
	2.11.52: THE ISLAND IS BUILT IN LUA, SO THE MOD CAN BE TOLD.

	Until now the only sign that an island's content existed was
	RegionData filling in, which it does not do until the game saves -
	so the map watched an empty table for thirty seconds and then gave
	up ("the regions never arrived"). But the missions are made in
	plain Lua, in a plain global (islands.lua):

	    function createIncidents(corporation, island)
	        LOG("---------CREATING INCIDENTS-----------")
	        GAME.Missions = {}
	        GAME.Island = island + 1
	        ...
	        GAME.Missions = incidents

	so wrapping it - the same way ceo.lua wraps GetPilotDialog - gives
	the moment the island's eight missions come into being, with their
	objectives and rewards already on them.

	This does NOT give the region-to-mission mapping; the engine
	decides that and writes it into RegionData. What it gives is a
	truthful "this island has content now", which is a better thing to
	wait for than a save that may not come, and a list of what the
	island holds for the log when a region will not identify itself.
--]]
local function wrapCreateIncidents()
	if I.wrappedIncidents then return end
	local original = rawget(_G, "createIncidents")
	if type(original) ~= "function" then
		LOG("ITB IslandMap: createIncidents is not a global in this build")
		return
	end
	I.wrappedIncidents = true

	createIncidents = function(corporation, island, ...)
		local r = { original(corporation, island, ...) }
		pcall(function()
			I.builtAt = os.clock()
			I.builtIsland = tonumber(island)
			local names = {}
			local g = rawget(_G, "GAME")
			if type(g) == "table" and type(g.Missions) == "table" then
				for i, m in ipairs(g.Missions) do
					names[#names + 1] = string.format("%d=%s", i,
						(type(m) == "table" and tostring(m.ID)) or "?")
				end
			end
			LOGF("ITB IslandMap: the game has built island %s - %d mission(s): %s",
				tostring(island), #names, table.concat(names, " "))
			-- Anything cached from the island before this one is stale.
			I.names, I.namesFor, I.remap = {}, "", nil
			I.waitSaidFor = nil
			I.objDumped = nil
		end)
		return unpack(r)
	end
	LOG("ITB IslandMap: createIncidents is wrapped, so the island's "
		.. "missions are known as soon as the game makes them")
end
ITBIslandMap.wrapCreateIncidents = wrapCreateIncidents

--[[
	Has the game built this island's content yet?

	Separate from regionsReady, which asks whether RegionData has been
	written. The missions can exist for minutes before that happens.
--]]
function ITBIslandMap.islandBuilt()
	local g = rawget(_G, "GAME")
	if type(g) ~= "table" or type(g.Missions) ~= "table" then return false end
	return #g.Missions > 0
end

-- Read-only diagnostic: reports saved states and observed panel banners.
-- It never selects regions, changes the cursor, or writes game data.
local function regionDiagnostic(stage)
    local rd = rawget(_G, "RegionData")
    local g = rawget(_G, "GAME")
    local island = tostring(islandIndex())
    LOGF("ITB REGION DIAG: %s island=%s gameState=%s battleRegion=%s", tostring(stage),
        island, tostring(type(g) == "table" and g.currentGameState or "nil"),
        tostring(type(rd) == "table" and rd.iBattleRegion or "nil"))
    for index = 0, 7 do
        local region = type(rd) == "table" and rd["region" .. index] or nil
        local saved = type(region) == "table" and region.state or nil
        local banner = (I.bannerFor == island and I.banners) and I.banners[index] or nil
        local verdict = ITBIslandMap.panelVerdict(index)
        LOGF("ITB REGION DIAG: %s region=%d savedState=%s banner=%s panelVerdict=%s", 
            tostring(stage), index, tostring(saved), tostring(banner), tostring(verdict))
    end
    local squad = rawget(_G, "SquadData")
    LOGF("ITB REGION DIAG: %s squadMoney=%s squadCores=%s", tostring(stage),
        tostring(type(squad) == "table" and squad.money or "nil"),
        tostring(type(squad) == "table" and squad.cores or "nil"))
end
ITBIslandMap.regionDiagnostic = regionDiagnostic

function ITBIslandMap.install()
	wrapCreateIncidents()

	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			--[[
				Is the island map on screen?

				Asking the mod loader alone was not enough. It tracks the
				state through events - onPreIslandSelection sets "Island",
				onGameEntered restores GAME.currentGameState or falls back
				to "Map" (modapi/gameState.lua 73-83) - so a game resumed
				from a save, or returned to from the Combat Simulation,
				can land on the island map with the loader believing the
				state is something else entirely.

				The 1.41.0 log is that case: the island map was on screen,
				this module never once became active, nothing was ever
				logged about regions, and the arrows fell through to the
				text browser - "1 of 3, Inspect Board".

				So the island's own artwork is accepted as proof. uiscan
				tracks img/strategy/islands/island_<n>_<m>.png and reported
				exactly those while the map was up, which is a fact about
				what is drawn rather than a belief about what state we are
				in.
			--]]
			local byState = (state() == "Island")
			local byArt   = false
			if not byState and ITBUiScan then
				byArt = (ITBUiScan.rectOf("strategy/islands/island_", 2) ~= nil)
			end
			local active = byState or byArt

			if active and not byState and not I.saidArt then
				I.saidArt = true
				LOGF("ITB IslandMap: the loader says state %s, but the island "
					.. "artwork is on screen, so the map is taken as open",
					tostring(state()))
			end
			if byState then I.saidArt = false end
			if active and ITBCeo and ITBCeo.active then active = false end
			if active and ITBDialog and ITBDialog.isOpen() then active = false end
			if active and ITBScreenText and ITBScreenText.visible("Escape_Title") then active = false end
			if active and ITBMechScreen and ITBMechScreen.active then active = false end
			--[[
				2.13.23: AND THE RESULTS SCREEN, WHICH WAS THE ONE PANEL
				NOT IN THIS LIST.

				    "there was a window saying the training is over and I
				     needed to press on continue, but the mod didn't see
				     the window and it was reading the regions and I used
				     jaws ocr to press continue"

				Both modules were awake at once. His 13:50 log:

				    13:50:45  region dump (as the map opened)
				    13:50:47  MissionEnd: results screen seen -
				              Victory_Title false, Button_Victory_Done true
				    13:50:49  focus 1 of 17, Restoration Center ...

				The map is drawn behind that panel, so the artwork test
				said the map was open and the arrows moved regions while
				the only thing he could actually press was Continue. The
				panel in front owns the screen, exactly as it does for
				the CEO, a dialog, the menu and the mech screen.
			--]]
			if active and ITBMissionEnd and ITBMissionEnd.active then
				active = false
			end

			-- A panel covering the map owns the keys: the reward screen
			-- was unreachable because this kept moving between regions.
			if active and ITBScreens then
				local panel = ITBScreens.panelVisible()
				if panel then
					active = false
					if I.wasActive then
						LOGF("ITB IslandMap: standing aside for %s", panel)
					end
				end
			end

			--[[
				Is the briefing panel REALLY still open?

				1.40.0 made the arrows read the briefing instead of
				moving the map, and tied that to a flag that only Escape
				cleared. So any briefing that closed another way - the
				game closing it, a click landing elsewhere - left the
				flag set and the map frozen: "now arrow keys can't move
				between the missions".

				The flag is now only a hint. The panel itself is
				img/strategy/minimap_outline.png, which is what the start
				click already aims at, so the scanner can say whether it
				is on screen. No outline for a second and a half means
				the briefing has gone, whoever closed it.
			--]]
			--[[
				1.59.0: this was closing the briefing on its own.

				The log: the panel opened at 16:57:29 and ONE SECOND
				later the mod announced "the briefing panel is gone" and
				let go of it. The panel had not gone anywhere - the
				scanner reported the very same image still on screen
				eighteen seconds afterwards. The scanner simply had not
				looked at it recently enough.

				It examines ten images a frame out of six hundred and
				eighty four, so a full sweep takes over a second, and
				asking whether minimap_outline was seen in the last 1.5
				seconds is a coin toss. When it came up nil the briefing
				flag was cleared, and the next Enter was treated as a
				fresh region click instead of "start this mission" -
				which is why the mission could not be started.

				So while a briefing is open the scanner is kept at full
				speed, where a sweep takes a tenth of a second, and the
				panel has to be missing for three seconds before the mod
				believes it.
			--]]
			if I.briefing then
				if ITBUiScan and ITBUiScan.hurry then pcall(ITBUiScan.hurry) end
				local seen = nil
				if ITBUiScan then seen = ITBUiScan.rectOf("minimap_outline", 3.0) end
				if seen == nil then
					I.briefMisses = (I.briefMisses or 0) + 1
				else
					I.briefMisses = 0
				end
				-- Several frames in a row, not one unlucky sample.
				if I.briefMisses > 120 then
					LOG("ITB IslandMap: the briefing panel is gone, the map has the arrows again")
					I.briefing = false
					I.brief = nil
					I.briefMisses = 0
				end
			else
				I.briefMisses = 0
			end

			-- When the map stops listening, say what took the keys.
			if I.wasActive and not active then
				local blocker = "unknown"
				if state() ~= "Island" then blocker = "game state " .. tostring(state())
				elseif ITBCeo and ITBCeo.active then blocker = "the CEO screen"
				elseif ITBDialog and ITBDialog.isOpen() then blocker = "a dialog"
				elseif ITBScreenText and ITBScreenText.visible("Escape_Title") then blocker = "the menu"
				elseif ITBMechScreen and ITBMechScreen.active then blocker = "the mech screen"
				elseif ITBMissionEnd and ITBMissionEnd.active then blocker = "the results screen" end
				LOGF("ITB IslandMap: stopped listening, %s has the keys", blocker)
			end

			I.active = active
            if I.active and I.wasActive then
                checkPanelDataGeneration()
            end
			if I.active and not I.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				I.focus = 0
				I.visit = (I.visit or 0) + 1
				I.liveRead = nil
				I.briefing = false
                clearPanelObservations("map opened")
                I.panelDataSignature = nil
                checkPanelDataGeneration()
				pcall(logRegions)
                pcall(regionDiagnostic, "map-open")
                modApi:scheduleHook(2000, function()
                    if I.active then pcall(regionDiagnostic, "map-plus-2s") end
                end)
                modApi:scheduleHook(5000, function()
                    if I.active then pcall(regionDiagnostic, "map-plus-5s") end
                end)

				--[[
					And again once the dust settles.

					The map counts as open the instant the island artwork
					appears, which in the 1.50.0 log was while REGION
					SECURED was still animating - the mod stood aside for
					that panel in the same second. Whatever the regions
					held at that moment is not what the player reads
					eleven seconds later, and the twenty-second gate
					stopped any second look. One forced re-read gives the
					log both pictures, so a region that is still marked
					available can be told apart from one that was only
					read too early.
				--]]
				modApi:scheduleHook(4000, function()
					if I.active then pcall(logRegions, true) end
				end)

				--[[
					1.81.0: an island whose regions the game has not
					written yet.

					Said once, with the remedy the player found himself,
					and then watched: every second for half a minute, and
					the moment the regions appear the map says so and
					reads out what is available.
				--]]
				I.waitedForRegions = nil
				if not ITBIslandMap.regionsReady() then
					local _, why = ITBIslandMap.regionsStale()
					LOGF("ITB IslandMap: no usable regions for this island - %s",
						why or "RegionData holds none yet")
					--[[
						2.11.51: ONCE PER ISLAND, NOT ONCE PER LOOK.

						    "is it a normal each time in the regions map
						     to get the message the game has not loaded
						     the missions or something like this"

						Normal, and said far too often. His 13:37 log
						has it four times in under thirty seconds -
						13:37:14, :35, :39, :42 - because the notice
						hangs off the map OPENING, and every panel he
						dismissed reopened it. The advice does not
						change between one look and the next.

						So it is said once for as long as the game stays
						on this island, and the watch below still speaks
						up the moment the regions do arrive.
					--]]
					modApi:scheduleHook(1200, function()
						pcall(function()
							if not I.active or ITBIslandMap.regionsReady() then return end
							local here = tostring(islandIndex())
							if I.waitSaidFor == here then
								LOG("ITB IslandMap: the regions are still not "
									.. "written, said once already for this island")
								return
							end
							I.waitSaidFor = here
							--[[
								2.11.58: what is actually missing, and
								the remedy only when there is one.

								Since 2.11.49 a region's mission and
								rewards come from its own panel, and
								since 2.11.57 so does whether it still
								has one - none of that needs
								RegionData. The names do. So the
								notice says that it is the names, and
								stops implying the island cannot be
								played.
							--]]
							if I.saveHasNoIsland then
								ITBSpeech.say("This island's regions have no names "
									.. "yet. The game writes them when it first saves "
									.. "this island, which is after the first mission "
									.. "- going to the main menu will not bring them "
									.. "sooner. Everything else reads normally: arrow "
									.. "to a region and it will say its mission and "
									.. "rewards.", false)
							else
								ITBSpeech.say("This island's regions have no names "
									.. "yet. The game writes them when it saves: go to "
									.. "the main menu with Escape and choose Continue, "
									.. "and they will be here. Everything else reads "
									.. "normally in the meantime.", false)
							end
						end)
					end)

					local tries = 0
					local function watch()
						tries = tries + 1
						if not I.active then return end
						if ITBIslandMap.regionsReady() then
							LOGF("ITB IslandMap: the regions arrived after %d second(s)", tries)
							I.names, I.namesFor, I.remap = {}, "", nil
							-- They are here, so the notice may be said
							-- again if a later island is short of them.
							I.waitSaidFor = nil
							ITBSpeech.say("The island's regions are here now.", false)
							local avail = {}
							for _, it in ipairs(items()) do
								if it.kind == "region" and it.name:find("mission available") then
									avail[#avail + 1] = it.name:match("^(.-),")
								end
							end
							if #avail > 0 then
								ITBSpeech.say("Missions available at "
									.. table.concat(avail, " and ") .. ".", false)
							end
							return
						end
						if tries < 30 then
							modApi:scheduleHook(1000, function() pcall(watch) end)
						else
							LOG("ITB IslandMap: the regions never arrived")
						end
					end
					modApi:scheduleHook(1000, function() pcall(watch) end)
				end

				local b = briefings()
				modApi:scheduleHook(500, function()
					if I.active then
						local avail = {}
						for _, it in ipairs(items()) do
							if it.kind == "region" and ITBIslandMap.hasMission(it) then
								avail[#avail + 1] = it.name:match("^(.-),") or it.name
							end
						end
						if #avail > 0 then
							ITBSpeech.say("Missions currently detected at " .. table.concat(avail, " and ") .. ".", false)
						end
						ITBSpeech.say(string.format("Island map. %d missions currently detected; %d CEO briefings captured. "
							.. "Region availability can update as you visit each region. "
							.. "Arrows move through the regions, the briefings, the status bar "
							.. "and your mechs. R reads a region's bonus objectives and what "
							.. "they pay, O reads its whole panel, neither starts it. "
							.. "Enter selects.", #avail, #b), false)
					end
				end)
			end
			I.wasActive = I.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not I.active then return false end

		--[[
			2.11.54: STANDING ASIDE, SO THE QUESTION CAN BE ASKED.

			mapprobe wants to know whether the GAME moves a selection
			on this map, and while this hook takes the arrows there is
			no way to find out: every press in his 15:35 log drew a
			region panel, and every one of them was this module
			hovering the pointer over the next region itself.

			Shift F2 turns the reader off for as long as he wants. The
			arrows then reach the game untouched and the probe's lines
			are evidence rather than an echo. It is a diagnostic, not
			a feature: nothing else changes, and it is off by default.
		--]]
		if ITBMapProbe and ITBMapProbe.observing then return false end

		-- 2.14.0: Ctrl with the arrows reads the review buffers, and so do
		-- Page Up and Page Down (2.14.1). Ahead of the briefing, because
		-- it only reads and works over one too.
		if ITBIslandMap.bufferKey(keycode) then return true end

		-- A briefing this mod opened is still up: the preview panel covers
		-- part of the map, so a click aimed at a region could hit the panel
		-- and start the wrong mission. Enter is handed to the game, which
		-- may start the previewed mission itself.
		if I.briefing then
			if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
				--[[
					The mission starts by clicking the preview panel, not by
					any key: Enter given to the game did nothing. The panel is
					img/strategy/minimap_outline.png, and the interface
					scanner reports where it is, so it no longer has to be
					measured. The accidental start in the 0.39.0 session was a
					click inside exactly this rectangle.
				--]]
				ITBIslandMap.startMission()
				return true
			end

			--[[
				2.11.20: ESCAPE DOES NOT CLOSE THIS PANEL. THE GAME SAYS SO.

				    "after clicking enter on a region I can't press escape
				     to go back"

				His 08:20 log, Enter on a region and then Escape:

				    08:20:07  briefing - Region at the right, middle, upper
				              | Start Mission | No bonus objectives
				    08:20:15  ITB Key: 27
				    08:20:15  ITB Speech: window [Escape_Title] shown

				Escape_Title is the pause menu. The mod cleared its own
				flag, said "Briefing closed" and passed the key to the
				game, which opened the menu over a briefing that was
				still there - so he had a panel he could not leave and a
				menu he did not ask for.

				The game closes this panel on a click elsewhere, not on a
				key, so the key is answered here instead of being handed
				over. Only while the panel is REALLY on screen: that is
				asked of the scanner, not of the mod's own flag, which
				has been wrong before. With no panel, Escape goes to the
				game exactly as it always has, and the pause menu opens.
			--]]
			if keycode == SDLKeycodes.ESCAPE then
				return ITBIslandMap.escapeForTest()
			end

			--[[
				The arrows walk the briefing, not the map. Moving the map
				underneath a panel that covers it is no use, and the
				briefing is the thing the player is reading.
			--]]
			if keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
				local ok, took = pcall(ITBIslandMap.briefMove, 1)
				if ok and took then return true end
			elseif keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
				local ok, took = pcall(ITBIslandMap.briefMove, -1)
				if ok and took then return true end
			end
		end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBIslandMap.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBIslandMap.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			-- Straight to the first item, as the FTL mod does.
			I.focus = 0
			pcall(ITBIslandMap.move, 1)      return true
		elseif keycode == SDLKeycodes.END then
			I.focus = 0
			pcall(ITBIslandMap.move, -1)     return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBIslandMap.activate)   return true

		--[[
			2.11.32: N for the next region that still has a mission.
			Chosen because the game binds nothing to it - its own keys
			are a s d f g h z x q r m 1 2, Tab, Space and Backspace -
			and nothing on this screen wanted it. See nextOpen.
		--]]
		elseif keycode == SDLKeycodes.n then
			pcall(ITBIslandMap.nextOpen, 1)  return true

		--[[
			1.53.0: O reads what the focused region is offering, without
			committing to it.

			"The only way to know the rewards is to pick the mission and
			press O." The game does show them earlier - pointing at a
			region raises its panel, and this session's log has the panel
			text for every region the arrows touched: "Destroy the Dam |
			End battle with less than 4 Mech Damage", "Defend the
			Artillery Support | Coal Plant | Protect the Coal Plant". The
			objectives ARE the rewards on this screen; each bonus one is
			what reputation is paid for.

			Until now that text only arrived on its own, 700 milliseconds
			after the arrows moved, and anything that interrupted it was
			gone for good. O asks for it again on demand, for the region
			the cursor is on, using the same key the player already
			presses for objectives inside a mission.
		--]]
		elseif keycode == SDLKeycodes.o or keycode == SDLKeycodes.r then
			--[[
				1.54.0: R as well as O.

				O is also the mission key inside a battle, and after a
				mission the loader can still believe a mission is running
				while the island map is on screen - this session's log
				has "the loader says state Mission, but the island
				artwork is on screen". A key with one meaning everywhere
				cannot be swallowed by that confusion, so R is the one to
				reach for; O still works when it gets here.
			--]]
			-- R is the rewards alone; O is everything the panel shows.
			pcall(ITBIslandMap.readOffer, keycode == SDLKeycodes.r)
			return true
		end
		return false
	end)

	LOG("ITB IslandMap: installed")
end

--[[
	Read the focused region's mission panel on demand.

	The map is pointed at the region again and whatever text the game
	raises in response is read out. Nothing is clicked, so the mission is
	not started and nothing is committed.
--]]
--[[
	What a region is offering, read before committing to it.

	1.56.0, and this time from the game's own records rather than from
	the words on the panel.

	The log named every line by its text id:

	  Historic County:  Mission_Dam_Obj | Bonus_Simple_Mechs |
	                    Mission_Normal  | Bonus_Objetives_Title
	  Archival Flats:   Mission_Artillery_Obj | Str_Power_Name |
	                    Bonus_Simple_Asset | Mission_Normal |
	                    Bonus_Objetives_Title

	So the bonus objectives are exactly the ids beginning Bonus_, minus
	the heading; Mission_<name>_Obj is the mission's own objective, and
	Mission_Normal is the threat level. Filtering on the id instead of on
	the English of the line means it cannot drift.

	And the REWARD, which was the whole point: every objective record the
	game has produced across these sessions reads the same -

	  Bonus_Simple_Grid   rep=1 potential=1
	  Bonus_Simple_Mechs  rep=1 potential=1
	  Bonus_Simple_Asset  rep=1 potential=1

	One reputation each. So the worth of a region's bonus objectives is
	how many it has, and that can be said before the mission is picked.

	The icons were a dead end, and the log says why: six readings, "0 new
	image(s)" every time. The scanner reports anything drawn in the last
	TWO seconds, while the two snapshots here were half a second apart -
	so the picture taken with the panel down still contained the icons
	from when it was up, and the difference was empty by construction.
	The window is now shorter than the gap, and the gaps are long enough
	for the mouse to have actually moved: the companion can run a couple
	of seconds behind, which is also why the first press of R sometimes
	read nothing at all.
--]]

local REWARD_PER_BONUS = 1       -- the game's own objective records

--[[
	The reward icons, now that the game has named them.

	1.57.0. With the snapshot timing fixed the icons finally came
	through, and they say plainly what each region pays:

	  Historic County     img/ui/star_off.png
	  Archival Flats      img/ui/power_off.png  img/ui/star_off.png
	  Renovation Complex  img/ui/star_off.png

	Archival Flats pays a power grid point as well as reputation, and
	1.56.0 said reputation only - the complaint was exactly right. The
	"off" in the name is the unearned state, so both on and off forms
	match the same word.

	Counts cannot come from here: the scanner keeps one entry per image
	path, so two stars look like one. The number of reputation points is
	taken from the bonus objectives instead, which the game's own records
	put at one each; the icons supply the KINDS of reward, which is the
	part the text never carried.
--]]
local ICON_WORDS = {
	{ "star",  "reputation" },
	{ "rep",   "reputation" },
	{ "power", "power grid" },
	{ "grid",  "power grid" },
	{ "core",  "reactor core" },
}

local function iconWord(path)
	local p = tostring(path):lower():gsub("%.png$", "")
	for _, pair in ipairs(ICON_WORDS) do
		if p:find(pair[1]) then return pair[2] end
	end
	return nil
end

local function isBonusId(id)
	id = tostring(id)
	if not id:find("^Bonus_") then return false end
	return not id:lower():find("title")
end

--[[
	1.58.0: the mission's own objective is a REWARD too.

	A screen description of the island map, region by region, showed what
	a sighted player sees without touching the mouse: two stars on
	Restoration Center, Renovation Complex and Historic County, a star
	and a lightning bolt on Old Town, Storage Vaults and Archival Flats.
	Set beside the panel text already in the log, the pattern is plain -
	each region pays ONE reward per objective line, the mission's own
	objective included, and 1.57.0 was counting only the bonus ones. So
	Historic County, with "Destroy the Dam" and "End battle with less
	than 4 Mech Damage", is worth two, and the mod said one.

	This is the game's own arithmetic, not an assumption: the objective
	records it produces inside a mission give rep=1 to Mission_Volatile_
	PreGame exactly as they do to Bonus_Simple_Grid.
--]]
local function isObjectiveId(id)
	id = tostring(id)
	if id:lower():find("title") then return false end
	-- The base game's Firefly boss objective uses the literal typo
	-- "Misison_FireflyBoss_Obj". Accept it without changing game data.
	return id:find("^Bonus_") ~= nil
		or id:find("^Mission_.*_Obj") ~= nil
		or id:find("^Mission_.*_PreGame") ~= nil
		or id:find("^Misison_.*_Obj") ~= nil
end

local function isMissionObjective(id)
	id = tostring(id)
	return id:find("^Mission_.*_Obj") ~= nil
		or id:find("^Mission_.*_PreGame") ~= nil
		or id:find("^Misison_.*_Obj") ~= nil
end

--[[
	2.11.24: WHAT A REGION PAYS IN REPUTATION, FROM THE GAME'S OWN LISTS.

	    "in the train mission the r told me the reward is one reputation
	     although it's 2"

	    11:42:38  Colonial Park - 1 objective line(s), kinds reputation
	              -> 1 reputation

	It pays two, and the game says so plainly. corporations.lua gives
	every corporation two mission lists, with the rule written in the
	file as a comment:

	    --High Value missions must provide 2 reputation
	    Missions_High = { "Mission_Volatile", "Mission_Train",
	                      "Mission_Satellite", ... }
	    --Low Value missions must provide 1 reputation
	    Missions_Low  = { "Mission_Repair", "Mission_Survive", ... }

	and islands.lua's createIncidents fills an island by drawing two or
	three from the high list and the rest from the low one. Colonial
	Park's mission is Mission7, GAME.Missions[7].ID is Mission_Train,
	and Mission_Train is in Corp_Grass's high list. Two.

	Counting the objective lines on the panel was never going to find
	that: the number of things you can do in a mission is not what the
	mission pays for doing them.
--]]
local function reputationFor(index)
	local rd = rawget(_G, "RegionData")
	local r = (type(rd) == "table") and rd["region" .. tostring(index)] or nil
	local slot = (type(r) == "table") and tostring(r.mission or "") or ""
	local n = tonumber(slot:match("^Mission(%d+)$"))
	if n == nil then return nil, nil end

	local g = rawget(_G, "GAME")
	local m = (type(g) == "table" and type(g.Missions) == "table")
		and g.Missions[n] or nil
	local id = (type(m) == "table") and m.ID or nil
	if type(id) ~= "string" or id == "" then return nil, nil end

	local corp = rawget(_G, currentCorp() or "")
	if type(corp) ~= "table" then return nil, id end

	for _, v in pairs(corp.Missions_High or {}) do
		if v == id then return 2, id end
	end
	for _, v in pairs(corp.Missions_Low or {}) do
		if v == id then return 1, id end
	end
	return nil, id
end
ITBIslandMap.reputationFor = reputationFor

--[[
	2.11.31: WHAT A MISSION PAYS, COUNTED THE WAY THE GAME COUNTS IT.

	    "the rewards are wrong 2 rewards for one objective in the
	     battary mission and only one reward for 2 objective in the
	     destroying the drawn mission"

	Both wrong, and in opposite directions, because the figure was
	assembled out of three guesses: how many objective lines the panel
	drew, which reward icons appeared beside them, and the
	corporation's high/low mission lists. His 15:38 and 15:39 log:

	    Safeguard Valley - ids Mission_Dam_Obj Bonus_Simple_Kill_Five ...
	      2 objective line(s), kinds reputation, mission Mission_Dam
	      worth 1 reputation -> 1 reputation
	    Research Center - ids Str_Battery_Name Bonus_Simple_Asset ...
	      1 objective line(s), kinds power grid, mission Mission_Mines
	      worth 1 reputation -> 1 reputation and 1 power grid

	THE GAME DOES NOT COUNT LINES. Every objective carries its own
	potential and its own category, and the total is their sum
	(missions.lua):

	    function Mission:GetRewardCount(category, primary_only)
	        local objectives = self:GetObjectiveList(primary_only)
	        ...
	        for i,v in ipairs(objectives) do
	            if v.category == category or category == -1 then
	                total = v.potential + total

	with GetObjectiveList being the mission's own Objectives plus one
	per entry in BonusObjs.

	THE DAM. mission_dam.lua declares

	    Objectives = Objective("Mission_Dam_Obj",1),

	and the bonus he drew was BONUS_KILL_FIVE, which GetBonusObjective
	returns as Objective("Bonus_Simple_Kill_Five", ..., 1). One and
	one: two reputation, which is his "2 objective".

	THE BATTERY. Mission_Mines is a Mission_MineBase, which is a
	Mission_Infinite, and not one of them overrides

	    Objectives = { },

	so it has no primary objective at all and pays nothing for itself.
	Its one bonus is BONUS_ASSET over a Str_Battery, and
	GetBonusObjective hands that its own currency:

	    local ret = Objective(text,param1,"",1,1)
	    ret.category = asset.Reward      -- Str_Battery: REWARD_POWER

	One power grid point, and no reputation anywhere. The reputation
	the mod added came from the corporation list, which assumes every
	mission pays some - true of the ones with a primary objective, and
	that is why Mission_Train read correctly in 2.11.23 and these two
	did not.

	islands.lua names the three currencies in order:

	    --0 through 2 is REWARD_REP - REWARD_POWER - REWARD_TECH

	Asked of the live mission first, because its own GetObjectiveList
	is the whole answer; built from the same fields by hand when that
	call wants a Board it cannot have on the map.

	Returns { { n, kind } ... } sorted, the mission id, and a note for
	anything that could not be priced.
--]]
local function rewardWords()
	local out = {}
	local function put(name, word)
		local v = rawget(_G, name)
		if type(v) == "number" then out[v] = word end
	end
	put("REWARD_REP", "reputation")
	put("REWARD_POWER", "power grid")
	put("REWARD_TECH", "reactor core")
	return out
end

local function liveMission(index)
	local rd = rawget(_G, "RegionData")
	local r = (type(rd) == "table") and rd["region" .. tostring(index)] or nil
	local slot = (type(r) == "table") and tostring(r.mission or "") or ""
	local n = tonumber(slot:match("^Mission(%d+)$"))
	if n == nil then return nil, nil end
	local g = rawget(_G, "GAME")
	local m = (type(g) == "table" and type(g.Missions) == "table")
		and g.Missions[n] or nil
	if type(m) ~= "table" then return nil, nil end
	local id = (type(m.ID) == "string" and m.ID ~= "") and m.ID or nil
	return m, id
end

--[[
	2.11.49: THE PANEL NAMES THE MISSION, SO ASK IT.

	    "that is wrong because there are 2 tanks and the rewards are 2
	     reputation"

	It is wrong, and his 10:47 log says why in three lines.

	    Region at the bottom left - ids Mission_Tanks_Obj Mission_Normal
	      Bonus_Objetives_Title | 0 bonus | 1 new image(s): star_off.png
	    Region at the bottom left - 1 objective line(s), icons
	      reputation, MISSION NIL, ... the mission's own objectives say
	      rewards of these kinds: reputation
	    GAME.Missions holds 8: 1=Mission_Mines (no region)
	      2=Mission_Survive (no region) ... 6=Mission_Tanks (no region)

	The mission was never missing. GAME.Missions had all eight of them,
	Mission_Tanks among them, and mission_tanks.lua declares

	    Objectives = Objective("Mission_Tanks_Obj",2),

	- the two reputation he counted as two stars. What was missing is
	the MAPPING: liveMission goes RegionData.region<n>.mission ->
	"Mission6" -> GAME.Missions[6], and on this island RegionData held
	nothing at all ("no usable regions for this island - RegionData
	holds none yet", every region reading name nil, state nil). Every
	entry is logged "(no region)" for the same reason.

	So the region number is a dead end here, but the panel in front of
	him is not: it drew Mission_Tanks_Obj. The game names its objective
	text after the mission - Mission_Dam_Obj, Mission_Tanks_Obj - so
	the id on screen IS the mission's id with _Obj on the end, and
	GAME.Missions can be searched by it.

	The icons cannot answer this. uiscan reads one surface per image
	path (srf:wasDrawn(), srf.x, srf.y), so two stars drawn from the
	same file report once and the count is gone before the mod sees
	it. The game's own objective is the only place the 2 exists.
--]]
local function missionByIds(ids)
	if type(ids) ~= "table" then return nil, nil end
	local g = rawget(_G, "GAME")
	if type(g) ~= "table" or type(g.Missions) ~= "table" then return nil, nil end

	local want = {}
	for _, raw in ipairs(ids) do
		--[[
			Mission_Tanks_Obj, and the variants beside it in
			Objectives.csv - Mission_Tanks_Obj_Damaged,
			Mission_Tanks_Obj_InGame - all carry the same mission.
			Bonus_ ids name no mission and are skipped.
		--]]
		local mid = tostring(raw):match("^(Mission_.-)_Obj")
			or tostring(raw):match("^(Mission_.-)_PreGame")
		if mid ~= nil and mid ~= "" then want[mid] = true end
	end

	for _, m in pairs(g.Missions) do
		if type(m) == "table" and type(m.ID) == "string" and want[m.ID] then
			return m, m.ID
		end
	end
	return nil, nil
end
ITBIslandMap.missionByIds = missionByIds

function ITBIslandMap.missionRewards(index, panelIds)
	-- The objective ID on the current panel takes precedence over the
	-- region slot. RegionData can still describe the PREVIOUS island.
	local m, id = missionByIds(panelIds)
	-- Some mission panels show only generic Bonus_ objective IDs.
	-- When the region table is verified to belong to THIS island,
	-- its MissionN slot is a safe fallback into the current GAME.Missions.
	-- Never use it across an island transition with stale RegionData.
	if m == nil and not ITBIslandMap.regionsStale() then
		local rd = rawget(_G, "RegionData")
		local g = rawget(_G, "GAME")
		local here = type(g) == "table" and tonumber(g.Island) or nil
		local dataIsland = type(rd) == "table" and tonumber(rd.island) or nil
		local region = type(rd) == "table" and rd["region" .. tostring(index)] or nil
		local slot = type(region) == "table" and tostring(region.mission or ""):match("^Mission(%d+)$") or nil
		local candidate = slot and type(g) == "table" and type(g.Missions) == "table"
			and g.Missions[tonumber(slot)] or nil
		if here ~= nil and dataIsland == here - 1 and type(candidate) == "table"
			and type(candidate.ID) == "string" then
			m, id = candidate, candidate.ID
			LOGF("ITB IslandReader: region %s verified current-island mission %s via Mission%s slot", tostring(index), id, slot)
		end
	end
	-- The current panel's specific mission ID always takes precedence.
	--[[
		2.11.49: and when the region number leads nowhere, the panel's
		own objective id does. See missionByIds - RegionData can be
		empty on an island whose GAME.Missions is complete.
	--]]
	if m == nil then
		LOGF("ITB IslandReader: region %s has no verified current-panel mission ID; rewards withheld", tostring(index))
	end
	if m == nil or id == nil then return nil, nil, nil end

	local words = rewardWords()
	local tally, order, unpriced = {}, {}, {}

	local function add(cat, pot)
		local c = tonumber(cat)
		local p = tonumber(pot)
		if c == nil or p == nil or p <= 0 then return false end
		if tally[c] == nil then
			tally[c] = 0
			order[#order + 1] = c
		end
		tally[c] = tally[c] + p
		return true
	end

	--[[
		One objective, or a list of them.

		The game's own test is type(objectives) ~= "table", because an
		Objective comes back from the engine as userdata. That is kept,
		and widened by the potential field so that an Objective which
		IS a table is read as one objective rather than walked as an
		empty list.
	--]]
	local function addList(objs)
		if objs == nil then return false end
		if type(objs) ~= "table" or objs.potential ~= nil then
			return add(objs.category or 0, objs.potential)
		end
		local any = false
		for _, o in ipairs(objs) do
			if o ~= nil and add(o.category or 0, o.potential) then any = true end
		end
		return any
	end

	--[[
		2.11.46: WHAT IS BANKED, AND WHAT IS ONLY ON OFFER.

		A sighted player never sees a total. The hover panel draws a
		ledger - each objective with its own reward icons beside it,
		and a BONUS OBJECTIVES heading partway down:

		    Protect the Coal Plant         *
		    BONUS OBJECTIVES
		      Kill 5 Vek                   *
		      End with less than 4 damage  bolt

		Summing that column into "2 reputation and 1 power grid"
		throws away the distinction the choice actually turns on. One
		of those reputation points is paid for finishing the mission;
		the other is paid only if a bonus goes his way, and bonuses
		are optional and usually risky. Added together they sound like
		a safe two.

		The split needs nothing invented. GetObjectiveList takes the
		flag itself (missions.lua):

		    function Mission:GetObjectiveList(primary_only)
		        ...
		        if not primary_only then
		            ret = add_arrays(ret, self:GetBonusList())

		so asking twice - true, then false - separates them exactly
		where the game separates them, and the bonus half is the
		difference between the two answers.

		The region list stays short on purpose: it is a COMPARISON
		surface, walked region by region to pick one, and a clause
		added here is a clause paid eight times. The objective-by-
		objective ledger belongs in the briefing, which he opens
		deliberately for one region he has already narrowed down to.
	--]]
	local prime, primeKnown = {}, false
	local function takePrime(objs)
		local function one(o)
			local c, p = tonumber(o.category or 0), tonumber(o.potential)
			if c and p and p > 0 then prime[c] = (prime[c] or 0) + p end
		end
		if objs == nil then return end
		if type(objs) ~= "table" or objs.potential ~= nil then one(objs) return end
		for _, o in ipairs(objs) do if o ~= nil then one(o) end end
	end
	--[[
		2.11.70: ASKED WITH THE RECORDER MUTED.

		    "in the defence shield region, the mod was reading that on e
		     of the objective is to kill at least 5 veks although that
		     is not right"

		Building an Objective resolves its text - "Bonus_Simple_Kill_Five"
		with its count becomes "Kill at least 5 Enemies" - and that is a
		GetText call, which screentext.lua records as text on screen.
		So asking a mission what it pays planted its objective lines in
		the screen record, and every region he arrowed to afterwards was
		read against them. His 08:39 log has the bleed starting in the
		second after the R press and following him across the island.

		The mod's questions are not the screen. See ITBScreenText.quiet.
	--]]
	pcall(function()
		local objs = askGame(function() return m:GetObjectiveList(true) end)
		if objs == nil then return end
		takePrime(objs)
		primeKnown = true
	end)

	--[[
		And what the engine will say about one objective, so the next
		log settles whether the full ledger is possible. Objective is
		built as Objective(text, param1, param2, value, potential) and
		category and potential already read back from the userdata; if
		text does too, each line can carry its own words.
	--]]
	pcall(function()
		if I.objDumped then return end
		local objs = askGame(function() return m:GetObjectiveList(false) end)
		if type(objs) ~= "table" then return end
		local o = objs[1]
		if o == nil then return end
		I.objDumped = true
		local bits = {}
		for _, f in ipairs({ "text", "param1", "param2", "value",
		                     "potential", "category", "rep" }) do
			local v
			pcall(function() v = o[f] end)
			bits[#bits + 1] = string.format("%s=%s", f, tostring(v))
		end
		LOGF("ITB IslandMap: an objective reads as { %s } (type %s)",
			table.concat(bits, " "), type(o))
	end)

	-- The game's own list, when it will answer on the map.
	local got = false
	pcall(function()
		got = addList(askGame(function() return m:GetObjectiveList(false) end))
	end)

	if not got then
		--[[
			The same two sources by hand. GetObjectiveList treats a
			non-table Objectives as one objective, so that test is
			copied rather than invented.
		--]]
		tally, order, unpriced = {}, {}, {}
		local def = rawget(_G, id)
		local objs = m.Objectives
		if objs == nil and type(def) == "table" then objs = def.Objectives end
		addList(objs)

		--[[
			2.11.46: this path knows the split without being asked.

			It is built from the same two sources the game adds
			together - Objectives, then BonusObjs - so everything
			counted up to here is the guaranteed half and everything
			after it is bonus. When GetObjectiveList(true) refused,
			this is where the answer comes from.
		--]]
		prime, primeKnown = {}, true
		for c, v in pairs(tally) do prime[c] = v end

		local assetBonus = tonumber(rawget(_G, "BONUS_ASSET")) or 1
		local rep = tonumber(rawget(_G, "REWARD_REP")) or 0
		for _, obj in ipairs(m.BonusObjs or {}) do
			if tonumber(obj) == assetBonus then
				local passive = m.AssetPassive
				local asset = rawget(_G, tostring(m.AssetId))
				if type(passive) == "string" and passive ~= "" then
					-- A passive is not a currency; the game gives no
					-- potential for it, so nothing is claimed.
					unpriced[#unpriced + 1] = "a passive bonus"
				elseif type(asset) == "table" and asset.Reward ~= nil then
					add(asset.Reward, 1)
				else
					unpriced[#unpriced + 1] = "an asset with no reward named"
				end
			else
				add(rep, 1)
			end
		end
	end

	local out = {}
	table.sort(order)
	for _, c in ipairs(order) do
		--[[
			2.11.46: sure is what GetObjectiveList(true) counted for
			this category, and the rest of the tally is the bonus half.
			Clamped, because the primary pass is only trusted as far as
			the total it is a part of.
		--]]
		--[[
			Unknown is not the same as zero. If neither path could say
			which half is which, the whole figure is reported as it was
			before the split existed, rather than demoted to "nothing
			certain" - which would be a claim nothing supports.
		--]]
		local sure = tally[c]
		if primeKnown then
			sure = tonumber(prime[c]) or 0
			if sure > tally[c] then sure = tally[c] end
		end
		out[#out + 1] = { n = tally[c], sure = sure,
			bonus = tally[c] - sure,
			kind = words[c] or ("reward type " .. c) }
	end
	if #out == 0 and #unpriced == 0 then return nil, id, nil end
	return out, id, (#unpriced > 0) and table.concat(unpriced, " and ") or nil
end

-- "2 reputation and 1 power grid", or nil when there is nothing to say.
--[[
	2.11.46: "1 reputation, plus 1 reputation and 1 power grid in
	bonuses" rather than "2 reputation and 1 power grid".

	Two clauses at most, in a line he hears once per region while
	walking eight of them. The guaranteed half comes first because it
	is the half he can count on. A mission paying nothing until a bonus
	lands says so instead of inventing a certainty it does not have.
--]]
function ITBIslandMap.rewardWordsFor(index, panelIds)
	local list, id, note = ITBIslandMap.missionRewards(index, panelIds)
	if list == nil or #list == 0 then return nil, id, note end

	--[[
		2.11.50: THE TOTAL FIRST. HE IS RIGHT.

		    "I like the previous way of saying the rewards better than
		     this one, what do you think?"

		I think he is right, and that I had the order backwards.
		2.11.46 led with the guaranteed half:

		    1 reputation, plus 1 reputation and 1 power grid in bonuses

		where the line before it had simply been

		    2 reputation and 1 power grid

		The split is real and worth knowing - a bonus is optional and
		usually risky, so two currencies added together can sound
		safer than they are. But leading with it means the first thing
		he hears is a number that is NOT the figure on the panel, and
		he has to hold two clauses to work out the one the game drew.
		The total is the headline; the split is the footnote.

		So the total comes first in the game's own terms, and the
		bonus part is named after it in a short tail. Nothing is lost
		and the sentence opens with the figure he is looking for.
	--]]
	local total, bonus, kinds, bkinds = {}, {}, 0, 0
	for _, e in ipairs(list) do
		-- Older callers kept e.n; sure and bonus are the split of it.
		local b = tonumber(e.bonus) or 0
		if e.n > 0 then
			total[#total + 1] = string.format("%d %s", e.n, e.kind)
			kinds = kinds + 1
		end
		if b > 0 then
			bonus[#bonus + 1] = string.format("%d %s", b, e.kind)
			bkinds = bkinds + 1
		end
	end

	if #total == 0 then return nil, id, note end
	local words = table.concat(total, " and ")
	if #bonus == 0 then return words, id, note end

	--[[
		All of it from bonuses is the case worth saying outright: the
		mission itself pays nothing, which "1 power grid" on its own
		would have promised.
	--]]
	local allBonus = true
	for _, e in ipairs(list) do
		if (tonumber(e.sure) or 0) > 0 then allBonus = false break end
	end
	if allBonus then
		return words .. ", all of it from bonus objectives", id, note
	end

	--[[
		One currency throughout, so the unit is already in the first
		half and the tail is a bare number: "2 reputation, 1 of them
		from a bonus objective".
	--]]
	if kinds == 1 and bkinds == 1 then
		local n = tonumber(bonus[1]:match("^(%d+)")) or 0
		return words .. string.format(", %d of %s from %s", n,
			(n == 1) and "them" or "those",
			(n == 1) and "a bonus objective" or "bonus objectives"), id, note
	end
	return words .. ", including " .. table.concat(bonus, " and ")
		.. " from bonus objectives", id, note
end

local function drawnSet(maxAge)
	local set = {}
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return set end
	local ok, list = pcall(ITBUiScan.drawn, maxAge)
	if ok and type(list) == "table" then
		for _, e in ipairs(list) do set[e.path] = true end
	end
	return set
end

function ITBIslandMap.readOffer(rewardsOnly)
	local list = items()
	local it = list[I.focus]
	if it == nil or it.kind ~= "region" then
		ITBSpeech.say("Move to a region first, then press R for its rewards.")
		return
	end

	local name = tostring(it.name):match("^(.-),") or tostring(it.name)
	local requestedIndex = it.index
	local requestedIsland = islandIndex()
	local requestedGameIsland = type(rawget(_G, "GAME")) == "table"
		and tonumber(rawget(_G, "GAME").Island) or nil
	local function stillSelected()
		local g = rawget(_G, "GAME")
		if requestedGameIsland ~= nil and (type(g) ~= "table"
			or tonumber(g.Island) ~= requestedGameIsland) then return false end
		if not I.active or islandIndex() ~= requestedIsland then return false end
		local current = items()[I.focus]
		return current ~= nil and current.kind == "region"
			and current.index == requestedIndex
	end
	I.offerSeq = (I.offerSeq or 0) + 1
	local mine = I.offerSeq

	if ITBUiScan and ITBUiScan.hurry then pcall(ITBUiScan.hurry) end

	-- Empty ground: the bottom left corner is outside the island, so no
	-- region claims it and every panel drops.
	local ax, ay = ITBSpeech.shotPoint(30, 1050)
	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 6.0 end
	ITBSpeech.hover(ax, ay)

	--[[
		1500 milliseconds, not 500. The companion that moves the mouse
		can run well over a second behind, and a snapshot taken before
		the cursor has arrived is a snapshot of the old panel.

		key-driven: R or O. He asked for this reading, so the cursor
		moving twice behind one key press is his doing. The rule that
		matters - and that 2.11.66 broke - is that NOTHING moves the
		pointer because the mod arrived somewhere, because the game
		draws a panel when the cursor lands and screentext.lua reads
		every new text burst aloud. See screenreader_test.py.
	--]]
	modApi:scheduleHook(1500, function()
		pcall(function()
			if not stillSelected() or I.offerSeq ~= mine or ITBScreenText == nil then return end

			local hadText = {}
			for id, e in pairs(ITBScreenText.prev) do hadText[id] = e.text or true end
			local hadArt = drawnSet(1.0)

			if ITBUiScan and ITBUiScan.hurry then pcall(ITBUiScan.hurry) end
			local x, y = aimAt(it)
			ITBSpeech.hover(x, y)

			--[[
				1.58.0: the panel is sampled TWICE and the two merged.

				Restoration Center read as one objective where the map
				shows two rewards, because the second line had not been
				drawn yet when the snapshot was taken - the same half
				drawn panel that made an earlier reading come back empty.
				A second look six hundred milliseconds later costs
				nothing and catches the rest.
			--]]
			local merged = {}
			local function sample()
				for id, entry in pairs(ITBScreenText.prev) do
					if type(entry.text) == "string" and entry.text ~= ""
						and entry.text ~= id
						-- Objective lines may already have been drawn before the
						-- previous panel was cleared. Do not drop them merely
						-- because their text matches the previous snapshot.
						and (hadText[id] ~= entry.text or isObjectiveId(tostring(id):match("^([^|]+)") or tostring(id)))
						and not (type(id) == "string" and id:find("^Env_")) then
						merged[tostring(id)] = { id = tostring(id), text = entry.text,
						                         order = entry.order or 0 }
					end
				end
			end

			modApi:scheduleHook(1500, function()
				pcall(function()
					if not stillSelected() or I.offerSeq ~= mine then return end
					sample()
				end)
			end)

			modApi:scheduleHook(2100, function()
				pcall(function()
					if not stillSelected() or I.offerSeq ~= mine then return end
					sample()

					local added = {}
					for _, e in pairs(merged) do added[#added + 1] = e end
					table.sort(added, function(a, b) return a.order < b.order end)

					local bonus, objectives, all, idList = {}, {}, {}, {}
					for _, e in ipairs(added) do
						-- The id can carry the structure's name after a bar.
						local id = e.id:match("^([^|]+)") or e.id
						local t  = e.text:gsub("[\r\n]+", " ")
						idList[#idList + 1] = id
						all[#all + 1] = t
						if isObjectiveId(id) then
							objectives[#objectives + 1] = t
							if isBonusId(id) then bonus[#bonus + 1] = t end
						end
					end

					local newArt, kinds, seenKind, unknownArt = {}, {}, {}, {}
					local nowArt = drawnSet(1.0)
					for path in pairs(nowArt) do
						if not hadArt[path] then
							newArt[#newArt + 1] = path
							local w = iconWord(path)
							if w == nil then
								unknownArt[#unknownArt + 1] = path
							elseif not seenKind[w] then
								seenKind[w] = true
								kinds[#kinds + 1] = w
							end
						end
					end
					table.sort(newArt)
					table.sort(kinds)

					-- Anything the panel drew that is not a known reward,
					-- so a new icon can be named rather than dropped.
					if #unknownArt > 0 then
						LOGF("ITB IslandMap: %s drew %d image(s) that are not known rewards: %s",
							name, #unknownArt, table.concat(unknownArt, " "):sub(1, 300))
					end

					LOGF("ITB IslandMap: %s - ids %s | %d bonus | %d new image(s): %s",
						name, table.concat(idList, " "), #bonus, #newArt,
						table.concat(newArt, " "):sub(1, 400))

					if rewardsOnly == false then
						if #all == 0 then ITBSpeech.sayf("%s shows nothing.", name)
						else ITBSpeech.sayf("%s. %s", name, table.concat(all, ". ")) end
						return
					end

					--[[
						The heading with nothing under it means the panel
						was caught half drawn, not that the mission has no
						rewards. Saying "none" there would be a confident
						wrong answer about what a mission is worth, so it
						asks for another press instead.
					--]]
					local sawHeading = false
					for _, id in ipairs(idList) do
						if tostring(id):find("^Bonus_") and tostring(id):lower():find("title") then
							sawHeading = true
						end
					end

					if #objectives == 0 then
						if #all == 0 then
							ITBSpeech.sayf("%s did not open its panel. Press R again.", name)
						elseif sawHeading then
							ITBSpeech.sayf("%s listed a rewards heading but nothing under it, "
								.. "so the panel was only half drawn. Press R again.", name)
						else
							ITBSpeech.sayf("%s shows no rewarded objectives.", name)
						end
						return
					end

					--[[
						How many of each kind.

						The scanner keeps one entry per image path, so two
						stars look exactly like one and the icons can only
						say WHICH kinds a region pays. The number of
						rewards comes from the objective lines instead,
						and the two are put together:

						  one kind only            every reward is that kind
						  as many kinds as rewards one of each
						  anything else            the count and the kinds,
						                           without pairing them

						Historic County: two lines, stars only, so two
						reputation - which is the two stars on the map.
						Archival Flats: two lines, a star and a bolt, so
						one reputation and one power grid point. Both
						match what the map shows.
					--]]
					local n = #objectives

					--[[
						2.11.31: the whole figure comes from the game now.
						See missionRewards - the panel's icons and the
						corporation's lists were both being asked a
						question neither of them answers.

						The icons stay in the log beside it, because when
						the two disagree the icons are what he can hear
						the game drawing.
					--]]
					local okRewards, pays, missionId, note = pcall(
						ITBIslandMap.rewardWordsFor, it.index, idList)
					if not okRewards then
						LOGF("ITB IslandMap: reward calculation failed for %s: %s",
							name, tostring(pays))
						pays, missionId, note = nil, nil, nil
					end
					-- Never announce an objective-based reward using an
					-- unrelated region slot after an island transition.
					if ITBIslandMap.regionsStale() and missionId == nil then
						pays = nil
					end
					local rep = select(1, reputationFor(it.index))

					if pays == nil and #kinds == 0 then
						-- A panel may reuse icons already present in the previous
						-- frame. Read currently drawn icons too, without guessing
						-- quantities or claiming they are definitely rewards.
						local current = drawnSet(1.0)
						for path in pairs(current) do
							local word = iconWord(path)
							if word and not seenKind[word] then
								seenKind[word] = true
								kinds[#kinds + 1] = word
							end
						end
						table.sort(kinds)
					end
					if pays == nil and #kinds > 0 then
						--[[
							Nothing from the game: the mission slot is not
							filled in, which happens on a region the game
							has not written yet. The icons can still say
							WHICH kinds, so they do, without a count.
						--]]
						pays = "rewards of these kinds: " .. table.concat(kinds, ", ")
					end
					if note ~= nil and pays ~= nil then
						pays = pays .. ", and " .. note
					end

					LOGF("ITB IslandMap: %s - %d objective line(s), icons %s, "
						.. "mission %s, the corporation's list says %s "
						.. "reputation, the mission's own objectives say %s",
						name, n, table.concat(kinds, ","), tostring(missionId),
						tostring(rep), tostring(pays))

					local head
					if pays then
						head = string.format("%s pays %s, for %d %s: %s",
							name, pays, n, (n == 1) and "objective" or "objectives",
							table.concat(objectives, ". "))
					else
						head = string.format("%s. %d %s: %s", name, n,
							(n == 1) and "objective" or "objectives",
							table.concat(objectives, ". "))
					end
					-- Announce each objective separately. A single long speech
					-- message can be interrupted or truncated by the companion.
					local summary = pays and string.format("%s pays %s. %d objectives.", name, pays, n)
						or string.format("%s. %d objectives.", name, n)
					LOGF("ITB IslandMap: speech summary: %s", summary)
					for oi, objective in ipairs(objectives) do
						LOGF("ITB IslandMap: speech objective %d/%d: %s", oi, n, objective)
					end
					-- Keep a single utterance so the companion cannot overwrite
					-- successive queued messages. Put objectives first, with
					-- explicit numbering, then the reward summary.
					local parts = {}
					for oi, objective in ipairs(objectives) do
						parts[#parts + 1] = string.format("Objective %d: %s.", oi, objective)
					end
					parts[#parts + 1] = summary
					ITBSpeech.say(table.concat(parts, " "))
				end)
			end)
		end)
	end)
end

-- ------------------------------------------------------- review buffers

--[[
	2.14.0: THE ISLAND MAP'S REVIEW BUFFERS. See buffers.lua for the keys.

	    Region               the focused region, one fact to a line
	    Available missions   every open region with what it pays, so they
	                         can be compared without walking the map
	    CEO briefings        the CEO's lines, one mission to a line
	    Resources            reputation, cores, power, grid defence

	Everything comes from the game's own Lua, or from what this module has
	already read while he arrowed. Nothing here points at the map or reads
	the screen, so a capture that comes back black cannot touch it.

	amountFor is deliberately NOT used for the resources: it re-reads the
	save through RestoreGameVariables, and a key that promises only to
	read has no business doing that.
--]]

-- The mission a region is running. The same two routes missionRewards
-- takes: the panel's own objective id first, then the region's slot, and
-- the slot only while the table is about this island.
local function bufferMission(index, ids)
	local m, id = missionByIds(ids)
	if m ~= nil then return m, id end
	if ITBIslandMap.regionsStale() then return nil, nil end
	local rd, g = rawget(_G, "RegionData"), rawget(_G, "GAME")
	local here = type(g) == "table" and tonumber(g.Island) or nil
	local says = type(rd) == "table" and tonumber(rd.island) or nil
	if here == nil or says ~= here - 1 then return nil, nil end
	return liveMission(index)
end

-- One Objective, or a list of them, as a list. One on its own is userdata.
local function objectiveArray(o)
	if o == nil then return {} end
	if type(o) ~= "table" or o.potential ~= nil then return { o } end
	return o
end

local function plainText(id, p1, p2)
	if type(id) ~= "string" or id == "" then return nil end
	local raw = ITBScreenText and ITBScreenText.raw
	if raw == nil then return nil end
	-- "Protect the $1" is given the building's own text id, or its name.
	if type(p1) == "string" and p1:find("^%u%l+_") then
		local name = raw(p1)
		if type(name) == "string" and name ~= "" then p1 = name end
	end
	local t = raw(id, p1, p2)
	if type(t) ~= "string" or t == "" or t == id or t:find("%$%d") then
		return nil
	end
	return (t:gsub("[\r\n]+", " "))
end

--[[
	The objectives of one region, each with what IT pays.

	The game's Objective carries all of it - his own log has one reading
	{ text=Bonus_Simple_Kill_Five param1=5 potential=1 category=0 } - so
	this needs no panel. Where the panel has been read, its wording is
	used, because that is what is on the screen; and if the panel and the
	mission have not one objective in common, the mission is the wrong one
	and the panel is believed alone, with no reward claimed.
--]]
local function bufferObjectives(index)
	local rows = I.bannerFor == tostring(islandIndex())
		and I.regionObjs and I.regionObjs[index] or {}
	local ids, byId = {}, {}
	for _, r in ipairs(rows) do
		ids[#ids + 1] = r.id
		byId[r.id] = r.text
	end

	local out, used, matched = {}, {}, 0
	local m, id = bufferMission(index, ids)
	if m ~= nil then
		local all = objectiveArray(askGame(function()
			return m:GetObjectiveList(false) end))
		-- The game appends the bonuses to the mission's own objectives.
		local prime = askGame(function() return m:GetObjectiveList(true) end)
		local primes = (prime ~= nil) and #objectiveArray(prime) or nil
		local kinds = rewardWords()
		for i, o in ipairs(all) do
			pcall(function()
				local tid = tostring(o.text or "")
				if byId[tid] ~= nil then matched = matched + 1 end
				local words = byId[tid] or plainText(tid, o.param1, o.param2)
				if words == nil then return end
				used[tid] = true
				local bonus
				if primes ~= nil then bonus = i > primes
				else bonus = tid:find("^Bonus_") ~= nil end
				local pays = nil
				local n, kind = tonumber(o.potential), kinds[tonumber(o.category)]
				if n ~= nil and n > 0 and kind ~= nil then
					pays = string.format("%d %s", n, kind)
				end
				out[#out + 1] = { text = words, bonus = bonus, pays = pays }
			end)
		end
	end
	if #rows > 0 and matched == 0 then out, used, m, id = {}, {}, nil, nil end
	for _, r in ipairs(rows) do
		if not used[r.id] then
			out[#out + 1] = { text = r.text,
				bonus = not tostring(r.id):find("^Mis%l+_") }
		end
	end
	return out, m, id, ids
end

-- Kept per mission: rewardWordsFor writes to the log each time it is asked.
local function bufferTotal(index, id, ids)
	if id == nil then return nil end
	local key = tostring(islandIndex()) .. ":" .. tostring(index) .. ":"
		.. id .. ":" .. #ids
	I.bufferPays = I.bufferPays or {}
	if I.bufferPays[key] == nil then
		local ok, words, _, note = pcall(ITBIslandMap.rewardWordsFor, index, ids)
		words = ok and words or nil
		if words ~= nil and note ~= nil then words = words .. ", and " .. note end
		I.bufferPays[key] = words or false
	end
	return I.bufferPays[key] or nil
end

local function regionLines(it)
	local out = { it.name }
	if ITBIslandMap.hasMission(it) then
		local banner = I.bannerFor == tostring(islandIndex())
			and I.banners and I.banners[it.index] or nil
		local threat = banner and plainText(banner) or nil
		if threat ~= nil and not it.name:find(threat, 1, true) then
			out[#out + 1] = threat
		end

		local objs, m, id, ids = bufferObjectives(it.index)

		local env = I.regionEnv and I.regionEnv[it.index] or nil
		local def = id and rawget(_G, id) or nil
		local envId = m and (m.Environment
			or (type(def) == "table" and def.Environment)) or nil
		if env ~= nil and envId ~= "Env_Null" then
			out[#out + 1] = "Warning, " .. env
		end

		for _, o in ipairs(objs) do
			out[#out + 1] = (o.bonus and "Bonus objective, " or "Objective, ")
				.. o.text .. (o.pays and (", pays " .. o.pays) or "")
		end
		if #objs == 0 then
			out[#out + 1] = "The objectives are not known yet."
		end
		local total = bufferTotal(it.index, id, ids)
		if total ~= nil and #objs ~= 1 then
			out[#out + 1] = "In total, " .. total
		end
	end
	local borders = ITBIslandMap.borderLine(it)
	if borders ~= nil then out[#out + 1] = borders end
	return out
end

local function missionLines()
	local out = {}
	local final = ITBIslandMap.finalMissionUp()
	for _, it in ipairs(items()) do
		-- The final mission closes the rest of the island: see 2.11.83.
		if it.kind == "region" and it.index ~= nil
			and ((final ~= nil and it.index == final)
				or (final == nil and ITBIslandMap.hasMission(it))) then
			local objs, _, id, ids = bufferObjectives(it.index)
			local bits = { regionTitle(it.index) }
			if final ~= nil then bits[#bits + 1] = "the final mission" end
			local total = bufferTotal(it.index, id, ids)
			if total ~= nil then bits[#bits + 1] = "pays " .. total end
			local words = {}
			for _, o in ipairs(objs) do words[#words + 1] = o.text end
			out[#out + 1] = table.concat(bits, ", ")
				.. (#words > 0 and (". " .. table.concat(words, ". ")) or "")
		end
	end
	return out
end

local function briefingLinesForBuffer()
	local out = {}
	for _, b in ipairs(briefings()) do
		local index = nil
		if b.mission == "BossGeneric" then index = ITBIslandMap.towerIndex()
		else index = missionRegionForBriefing(b.mission) end
		out[#out + 1] = (index ~= nil and regionTitle(index)
			or (b.mission .. " mission")) .. ". " .. b.line
	end
	return out
end

--[[
	Reputation and cores are pictures on the bar, so the live figure is the
	one the arrows last read there. Failing that the saved one, called what
	it is; and nothing at all while the save has no squad in it, when both
	read 0 whatever he has.
--]]
local function resourceLines()
	local out = {}
	local sd = squad()
	local saved = sd ~= nil and ITBStats ~= nil and ITBStats.saveHasSquad ~= nil
		and ITBStats.saveHasSquad() == true
	for _, r in ipairs({ { "Reputation", "money", "reputation" },
	                     { "Cores", "cores", "reactor core" } }) do
		local live = I.liveRead and I.liveRead[r[1]] or nil
		local n = live or (saved and tonumber(sd[r[2]])) or nil
		if n == nil then
			out[#out + 1] = r[1] .. " not known. The arrows can read it on "
				.. "the status bar."
		else
			local word = r[3]
			if word == "reactor core" and n ~= 1 then word = word .. "s" end
			out[#out + 1] = string.format("%d %s, %s", n, word,
				live and "as last read from the top bar"
					or "from the saved squad, which can be behind")
		end
	end
	local ok, v = pcall(function() return Game:GetPower():GetValue() end)
	if ok and type(v) == "number" then out[#out + 1] = v .. " power" end
	local grid = ITBScreenText and ITBScreenText.lastGrid or nil
	if type(grid) == "table" and type(grid.total) == "number" then
		out[#out + 1] = string.format("%d per cent grid defence, as last read",
			grid.total)
	end
	return out
end

local mapBuffers = nil

function ITBIslandMap.bufferKey(keycode)
	if ITBBuffers == nil then return false end
	if mapBuffers == nil then
		mapBuffers = ITBBuffers.new("island map")
		mapBuffers:add({ key = "region", label = "Region", bound = true,
			live = true, build = regionLines,
			enabled = function(it)
				return it ~= nil and it.kind == "region" and it.index ~= nil
			end })
		mapBuffers:add({ key = "missions", label = "Available missions",
			build = missionLines,
			empty = "Available missions. None is known on this island yet." })
		mapBuffers:add({ key = "ceo", label = "CEO briefings",
			build = briefingLinesForBuffer,
			empty = "CEO briefings. None for the missions now open." })
		mapBuffers:add({ key = "resources", label = "Resources",
			build = resourceLines })
	end
	return ITBBuffers.key(mapBuffers, keycode, function()
		local it = items()[I.focus]
		return I.visit, (it ~= nil and it.kind == "region") and "region" or nil, it
	end)
end

return ITBIslandMap
