-- ITB Access - world map (1.29.0)
--
-- The map of the four corporate islands, shown between islands. Active
-- while the mod loader's game state is "Map" (modapi/gameState.lua sets it
-- on entering a game and on leaving an island; "Island" once one is picked).
--
-- Each island is spoken from the game's data plus its own tooltip:
--   * RegionData.island0..3 give corporation and secured (confirmed in the
--     earlier probe dump: Corp_Grass, Corp_Desert, Corp_Snow, Corp_Factory)
--   * hovering the island makes the game draw its tooltip - the 0.18.0 log
--     shows it for Detritus: "... Island Locked. Complete 3 Islands to
--     unlock!" - so availability comes from the game, not from a guess
--
-- The status bar (reputation, cores, power grid, grid defense, people) and
-- the three mech portraits are drawn as pictures; they are hovered too, and
-- whatever tooltip the game draws is read. Whether they have tooltips is
-- NOT YET KNOWN.
--
-- Positions measured on a 1920 x 1080 screenshot of this map; each island
-- point was checked to be land, not sea. The islands keep fixed places.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBWorldMap = {
	active    = false,
	wasActive = false,
	focus     = 0,
	logged    = false,
}

local W = ITBWorldMap

--[[
	2.11.12: TWO ISLANDS WERE CALLED BY EACH OTHER'S NAMES.

	    "Detritus island, bottom centre. Environment, Desert. ...
	     Terraforming specialists, R.S.T. turned the environment against
	     the Vek and nearly destroyed their Island in the process."
	    "R.S.T. island, bottom right. Environment, Industrial. ...
	     Detritus tech can break down any matter into its base elements."

	The description, the climate and the Vek list were all right, because
	they come from the game's own corporation table. Only the name was
	wrong, because it came from the list below - and the list had it
	backwards. corporations.lua, which is not ambiguous:

	    Corp_Desert  ... Bark_Name = "R.S.T."    Tileset = "sand"
	    Corp_Factory ... Bark_Name = "Detritus"  Tileset = "acid"

	So the island at bottom centre is R.S.T. and the one at bottom right
	is Detritus, and the mod had been saying each one's name over the
	other's description since the day this list was written.

	The names below are now only a last resort. The name a corporation
	goes by is the game's to state - Bark_Name is exactly the short name
	the map uses - so it is read from the game like everything else in
	the panel, and a list in this file can no longer be wrong about it.

	The positions are not affected: they are measured from the island
	artwork, and his 22:09 log confirms each one sits where this table
	puts it - island1x_1 at render (504,374) is the bottom-centre island,
	which is Corp_Desert, island0 .. island3 in the game's own order.
--]]
local CORP = {
	Corp_Grass   = { name = "Archive",  sx = 500,  sy = 330, where = "top left" },
	Corp_Desert  = { name = "R.S.T.",   sx = 625,  sy = 640, where = "bottom centre" },
	Corp_Snow    = { name = "Pinnacle", sx = 1220, sy = 470, where = "centre right" },
	Corp_Factory = { name = "Detritus", sx = 1650, sy = 790, where = "bottom right" },
}

-- island0 .. island3, in the order corporations.lua defines them, which
-- is the order his 22:09 world map read back: Archive top left, R.S.T.
-- bottom centre, Pinnacle centre right, Detritus bottom right.
local CORP_ORDER = { "Corp_Grass", "Corp_Desert", "Corp_Snow", "Corp_Factory" }

--[[
	The island panel, in a useful order.

	Hovering an island makes the game draw its panel, and until 1.29.0 the
	mod simply let the screen text module read whatever appeared. That read
	it in DRAWING order, which puts every caption before the value it
	belongs to. The 1.28.0 session heard:

		"... Archive, Inc. CEO. ENVIRONMENT. Dewey Alms. Temperate.
		 Threat Scanner. VEK:"

	- two captions, then their two values, then a caption whose value is
	drawn as pictures and so never arrives at all.

	None of it has to be scraped. The corporation is a Lua table the game
	keeps in the open, and ITB-Easy-Edit confirms its fields (modules/
	corporation.lua 25-71: Name, Description, Bark_Name, CEO_Name,
	CEO_Personality) and two more lookups the panel is built from:
	GetText(corpId .. "_Environment") for the climate (alter.lua 512) and
	GAME.Enemies[slot] for the Vek the Threat Scanner lists (alter.lua 711).
	Those are read directly here and said in the order a player needs them:
	who, where, what is coming, and the flavour text last.
--]]
local function text(id)
	if type(id) ~= "string" or id == "" then return nil end
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) else t = GetText(id) end
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

-- The Vek the Threat Scanner shows for this island. GAME.Enemies counts
-- its slots from 1, RegionData counts its islands from 0.
local function threatScanner(index)
	local ok, list = pcall(function()
		local g = rawget(_G, "GAME")
		return g and g.Enemies and g.Enemies[index + 1]
	end)
	if not ok or type(list) ~= "table" then return nil end

	local seen, names = {}, {}
	for _, id in ipairs(list) do
		local n = text(id) or tostring(id)
		if not seen[n] then seen[n] = true; names[#names + 1] = n end
	end
	if #names == 0 then return nil end
	return table.concat(names, ", ")
end

-- Join spoken pieces without doubling punctuation: the corporation names
-- already end in a full stop ("Archive, Inc."), which gave "Archive, Inc.."
local function joinParts(parts)
	local out = {}
	for i, t in ipairs(parts) do
		if i < #parts and not t:find("[%.%?!:,]$") then t = t .. "." end
		out[#out + 1] = t
	end
	return table.concat(out, " ")
end

-- noLock: before RegionData arrives the game has not settled which
-- islands are open, so nothing is said about locking rather than a guess
-- being read out as fact.
local function islandDetail(corpId, index, secured, noLock)
	local corp = rawget(_G, corpId)
	if type(corp) ~= "table" then return nil, nil end

	local parts = {}

	local company = text(corp.Name)
	if company then parts[#parts + 1] = company end

	local ceo = text(corp.CEO_Name)
	if ceo then parts[#parts + 1] = "CEO " .. ceo end

	local climate = text(corpId .. "_Environment")
	if climate then parts[#parts + 1] = "Environment, " .. climate end

	local vek = threatScanner(index)
	if vek then parts[#parts + 1] = "Threat scanner, " .. vek end

	-- "Secured" is already part of the item's name, so it is not repeated
	-- here; only the locked state is news.
	local locked = false
	if not secured and not noLock then
		-- Later islands stay locked until enough are finished.
		local ok, unlocked = pcall(function() return Game:IsIslandUnlocked(index) end)
		if ok and unlocked == false then
			locked = true
			parts[#parts + 1] = "Locked"
		end
	end

	-- The flavour paragraph is long and says nothing a decision turns on,
	-- so it goes last rather than ahead of the facts.
	return joinParts(parts), text(corp.Description), locked
end

-- The short name a corporation goes by, from the game. Bark_Name is a
-- plain word in corporations.lua rather than a text id, so text() hands
-- it straight back when there is no translation for it.
local function shortName(corpId, fallback)
	local corp = rawget(_G, corpId)
	local n = (type(corp) == "table") and corp.Bark_Name or nil
	if type(n) == "string" and n ~= "" then return text(n) or n end
	return fallback
end

local function islandItems()
	local list = {}
	local rd = rawget(_G, "RegionData")

	for i = 0, 3 do
		local isl = type(rd) == "table" and rd["island" .. i] or nil
		local corp = type(isl) == "table" and isl.corporation or nil
		local c = corp and CORP[corp]
		if c then
			local detail, flavour, locked = islandDetail(corp, i, isl.secured)
			list[#list + 1] = {
				kind = "island",
				name = string.format("%s island, %s%s", shortName(corp, c.name),
					c.where, isl.secured and ", secured" or ""),
				detail = detail, flavour = flavour, locked = locked,
				sx = c.sx, sy = c.sy,
			}
		end
	end

	--[[
		No region data yet, which is where his 22:09 world map started:

		    ITB WorldMap: Archive island, top left -> nil | flavour false

		four islands and not a word about any of them, until he had been
		to the mech screen and back. The corporations themselves are
		ordinary Lua tables loaded at startup, so the company, the CEO,
		the climate and the flavour can all be read before RegionData
		arrives; only what the save knows - secured, locked, the Vek the
		scanner lists - has to wait. So the fall-back says everything it
		can rather than only a name and a corner.
	--]]
	if #list == 0 then
		for i, key in ipairs(CORP_ORDER) do
			local c = CORP[key]
			local detail, flavour = islandDetail(key, i - 1, false, true)
			list[#list + 1] = {
				kind = "island",
				name = shortName(key, c.name) .. " island, " .. c.where,
				detail = detail, flavour = flavour,
				sx = c.sx, sy = c.sy,
			}
		end
	end
	return list
end

--[[
	2.10.29: THE FIFTH ISLAND, AND 2.10.30: AIMED PROPERLY.

	    "I finished the 4 ilands and there is a 5th iland ... but it's
	     not availible"
	    "I pressed enter on the last stand but nothing happened"

	WHICH PICTURE IT IS. His 21:33:04 world map drew five island
	pictures for four corporations:

	    island1x_0.png (420,234) 173x139
	    island1x_1.png (504,374) 147x131
	    island1x_2.png (653,315) 183x113
	    island1x_3.png (797,413) 170x115
	    island1x_4.png (600,239)  81x84

	island1x_4 is the volcano on four counts: corporations.lua defines
	exactly four corporations, so one picture is spare; it is far the
	smallest; the other four are each drawn twice, plain and as
	island1x_N_out.png, the outline a corporate island carries, and
	this one has no _out; and nothing else on the map is left over.

	WHERE IT IS - AND WHY THE SCANNER CANNOT SAY. 2.10.29 aimed at the
	rectangle uiscan reported, which came to render (641,281), and his
	log has five presses of it doing nothing:

	    21:42:17  click at render (641,281), state Map -> Map
	    21:42:25  click at render (641,281), state Map -> Map
	    21:42:36  ... and three more

	His screenshot says why. Segmenting it on sea colour puts the
	volcano at x 833 to 982, y 179 to 354, and render (641,281) is
	screenshot (961,421) - in open water, 67 pixels below the island.

	THE SCANNER'S NUMBERS ARE NOT SCREEN POSITIONS HERE. Fitting all
	five reported centres against the five islands measured off that
	screenshot:

	    screenshot x = 2.95 * reported - 989
	    screenshot y = 2.98 * reported - 576

	A screen position would be a plain 1.50 with no offset. The world
	map draws these sprites through a camera, so what the surface
	reports is a position in the map's own space, scaled and shifted on
	its way to the screen. uiscan is right about everything it has been
	used for so far - the mech screen's arrows, the shop's stars - and
	wrong here, because only this screen has a camera in the way.

	So the aim is a measurement again, like the other four: (900,251),
	the deepest point of the volcano in that screenshot, 58 pixels
	clear of the sea on every side. The picture is still what decides
	whether the stop EXISTS - that part the scanner answers correctly.

	And the four corporate stops were never wrong. 2.10.29's note
	doubted them by comparing them with the same misread rectangles;
	against the screenshot all four land on their own island.

	WHETHER IT CAN BE ENTERED IS THE GAME'S BUSINESS. The stop is
	offered whenever the picture is drawn, and what it says about being
	open comes from counting secured islands against the game's own
	rule. The mod reports; the game decides.
--]]
local FINAL_IMG = "strategy/island1x_4"

local function securedCount()
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then return nil end
	local n = 0
	for i = 0, 3 do
		local isl = rd["island" .. i]
		if type(isl) == "table" and isl.secured == true then n = n + 1 end
	end
	return n
end

--[[
	Where to point for a stop, in the game's own coordinates.

	Every stop on this screen is a measured screenshot point. There is
	no live route here: the island sprites report map-space positions,
	not screen ones (see above), so asking the scanner where to click
	would put the cursor in the sea.
--]]
local function aimOf(it)
	if it.tab ~= nil and ITBIslandMap ~= nil and ITBIslandMap.tabPoint then
		local ok, tx, ty = pcall(ITBIslandMap.tabPoint, it.tab)
		if ok and type(tx) == "number" then return tx, ty end
	end
	if ITBAim ~= nil and ITBAim.convert then
		return ITBAim.convert(it.sx, it.sy, it.family)
	end
	return ITBSpeech.shotPoint(it.sx, it.sy)
end

local function items()
	local list = islandItems()

	--[[
		Only when the game is drawing it. WHERE the scanner says that
		picture is cannot be used on this screen, but WHETHER it is
		being drawn can: a map without a volcano on it should not
		offer a stop for one.
	--]]
	local drawn = false
	if ITBUiScan ~= nil and ITBUiScan.rectOf then
		local ok, x = pcall(ITBUiScan.rectOf, FINAL_IMG, 6)
		drawn = (ok and type(x) == "number")
	end

	if drawn then
		local done = securedCount()

		--[[
			2.11.65: THE GAME SAID IT WAS OPEN. THE TABLE HAD NOT
			CAUGHT UP.

			    "leaving the finished iland, I got a message that only
			     one iland is cleared and I need 2 for the last stand
			     altohough I had 2 regions cleared. loading the game
			     solved this"

			His 20:14 log, in order:

			    20:14:15  the island unlocked panel is up
			    20:14:15  burst: Secured | Unavailable | Island
			              Unlocked! | ONE Island | TWO Islands |
			              THREE Islands | By comple...
			    20:14:17  1 of 4 islands secured; the game opens the
			              Final Mission at 2
			    20:14:21  burst: FINAL MISSION | After securing two
			              corporate islands, the Final Mission is
			              available to complete.
			    ...he reloads...
			    20:15:01  2 of 4 islands secured

			The game had just put up its own panel saying the Final
			Mission was available, and RegionData still read
			island1.secured = false - the same staleness that bites
			the regions, now on the island list. "Loading the game
			solved this" is the same cure, and the same evidence that
			the table was the only thing wrong.

			text.lua names what the game drew:

			    Tutorial_Final = "FINAL MISSION",
			    Tutorial_FinalText = "After securing two corporate
			      islands, the Final Mission is available to
			      complete.",

			so when that is on screen the mission is open, whatever
			the count says, and the count is not quoted against it.
			This is the island-level version of 2.11.57: the screen
			outranks the table.
		--]]
		local gameSaysOpen = false
		pcall(function()
			if ITBScreenText == nil then return end
			gameSaysOpen = ITBScreenText.visible("Tutorial_Final") == true
				or ITBScreenText.visible("Tutorial_FinalText") == true
		end)

		local note
		if gameSaysOpen then
			note = "The game has just said it is open to you."
			if done ~= nil and done < 2 then
				LOGF("ITB WorldMap: the game drew its FINAL MISSION panel "
					.. "while RegionData still counts %d island(s) secured - "
					.. "the screen wins", done)
			end
		elseif done == nil then
			note = "Whether it is open cannot be read just now."
		elseif done >= 2 then
			note = string.format("%d islands secured, so it is open to you.", done)
		else
			note = string.format("%d of the 2 islands needed are secured, so "
				.. "the game has not opened it yet.", done)
		end

		list[#list + 1] = {
			kind = "island", final = true,
			name = "The Last Stand, the final mission, the volcano in "
				.. "the middle",
			detail = note,
			sx = 900, sy = 251,
		}
	end

	local extra = {
		--[[ 2.13.25: the same five readouts and the same three tabs as the
		     island map, so the same two anchors. family = "bar" is the top
		     resource bar, pinned to the top of the window; tab is the mech
		     column, pinned to its left. Neither follows the centre, and on
		     a 1536 x 865 render the centred answer put the readouts 72
		     pixels below the bar and the tabs 182 to the right of it. --]]
		{ kind = "info", name = "Reputation", sx = 372,  sy = 37, family = "bar" },
		{ kind = "info", name = "Cores",      sx = 582,  sy = 37, family = "bar" },
		{ kind = "info", name = "Power grid", sx = 987,  sy = 37, family = "bar" },
		{ kind = "info", name = "Grid defense", sx = 1262, sy = 33, family = "bar" },
		{ kind = "info", name = "People",     sx = 1437, sy = 37, family = "bar" },
		{ kind = "mech", name = "Mech 1",     sx = 150,  sy = 343, tab = 1 },
		{ kind = "mech", name = "Mech 2",     sx = 150,  sy = 538, tab = 2 },
		{ kind = "mech", name = "Mech 3",     sx = 150,  sy = 733, tab = 3 },
	}
	for _, e in ipairs(extra) do list[#list + 1] = e end
	return list
end

-- The harness reads the same list the arrows walk, rather than a copy of
-- the way it is built.
ITBWorldMap.itemsForTest = items
-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the world map", function() return items() end, "centre",
		{
		  active = function() return ITBWorldMap.active end,
		  aim = function(it) return aimOf(it) end })
end

-- The power grid is also readable directly (the game reads it this way in
-- missions/missions.lua).
local function powerText()
	local ok, v = pcall(function() return Game:GetPower():GetValue() end)
	if ok and type(v) == "number" then return tostring(v) end
	return nil
end

local function focusItem()
	local list = items()
	if W.focus > #list then W.focus = 1 end
	local it = list[W.focus]

	local words = it.name
	if it.kind == "info" and it.name == "Power grid" then
		local p = powerText()
		if p then words = words .. " " .. p end
	end

	--[[
		2.13.26: grid defence from the game rather than from a tooltip.

		Grid defence is the resist percentage, and the Mod Loader's
		memedit extension adds Game:GetResist() for it
		(modLoaderExtensions/mods/memedit/functions/game.lua). It raises
		when memedit has not calibrated, hence the pcall, and the
		tooltip the hover raises is still the fallback.
	--]]
	if it.kind == "info" and it.name == "Grid defense" then
		--[[ A percentage, so 0 to 100 and nothing else. memedit reads an
		     address, and an address read on a screen the scan was never
		     calibrated against can hold anything; a figure outside the
		     range is not grid defence and the tooltip is asked instead.
		     Saying a wrong number confidently is worse than saying none. --]]
		local ok, v = pcall(function() return Game:GetResist() end)
		if ok and type(v) == "number" and v >= 0 and v <= 100 then
			words = string.format("%d per cent grid defence", v)
			LOGF("ITB WorldMap: grid defence is %d per cent, from the "
				.. "game's own GetResist", v)
		end
	end

	--[[ The two figures the top bar draws as pictures. The anchored
	     reader finds the icon each one sits beside and reads from there;
	     see the note in islandmap.lua. --]]
	if it.kind == "info" and it.name == "Reputation"
		and ITBSpeech.readReputation then
		pcall(ITBSpeech.readReputation, function(n)
			if n ~= nil then ITBSpeech.sayf("%d reputation", n) end
		end)
	elseif it.kind == "info" and it.name == "Cores"
		and ITBSpeech.readCores then
		pcall(ITBSpeech.readCores, function(n)
			if n ~= nil then
				ITBSpeech.sayf("%d reactor core%s", n, (n == 1) and "" or "s")
			end
		end)
	end

	if it.kind == "island" then
		local parts = { words }
		if it.detail  then parts[#parts + 1] = it.detail  end
		if it.flavour then parts[#parts + 1] = it.flavour end
		words = joinParts(parts)
	end

	ITBSpeech.say(words)

	local x, y = aimOf(it)
	if ITBScreenText then
		if it.kind == "island" and not it.locked then
			-- The panel the hover raises has just been said properly, so
			-- the unordered version of it is kept quiet. Shift F8 still
			-- reads the raw panel for anything this missed. A LOCKED island
			-- is the exception: its panel carries the game's own note on
			-- what unlocks it, which no table here can supply.
			ITBScreenText.forceUntil = 0
			ITBScreenText.quietUntil = os.clock() + 2.5
		else
			-- The status bar and the mechs have no data behind them here,
			-- so whatever tooltip the game draws is still wanted.
			ITBScreenText.forceUntil = os.clock() + 1.0
		end
	end
	ITBSpeech.hover(x, y)
end

function ITBWorldMap.move(step)
	local n = #items()
	W.focus = W.focus + step
	if W.focus > n then W.focus = 1 end
	if W.focus < 1 then W.focus = n end
	focusItem()
end

local function state()
	local ok, s = pcall(function() return modApi:getGameState() end)
	if ok then return s end
	return nil
end

local function verify(it, point, before)
	local after = state()
	LOGF("ITB WorldMap: %s click at render (%d,%d) of %dx%d, state %s -> %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		tostring(before), tostring(after))
end

--[[
	2.10.31: THE VOLCANO IS HOVERED BUT NOT ENTERED, SO THE ISLAND IS
	SWEPT RATHER THAN AIMED AT ONCE.

	    "it's still not working,"

	2.10.30 fixed the aim and his 21:51 log proves it. The game drew
	its own description of the island under the cursor:

	    21:51:20  The Last Stand | Final Mission | You may complete the
	              Final Mission at any point after securing two
	              Corporate Islands.

	and his screenshot has the volcano outlined in gold with its
	"Volcanic Hive - The Last Stand" panel up. The cursor is on it.

	The press still does nothing:

	    21:51:22  click requested at render (600,168)
	    21:51:24  click at render (600,168), state Map -> Map

	WHAT A WORKING ISLAND CLICK LOOKS LIKE, from his 6 October log:

	    07:44:04  Archive island, top left click at render (333,220),
	              state Map -> Island

	Map -> Island. The state is the test, and on the volcano it does
	not move.

	Why one point hovers and does not click is not something this log
	can answer, and guessing at it is what cost the last two builds. So
	the island is swept instead: a handful of points inside it, one
	every second, stopping the instant the game state leaves Map.

	This is the islandunlock pattern and it is safe for the same
	reason. Every point is inside the volcano's measured outline -
	x 833 to 982, y 179 to 354 on his screenshot - and the nearest
	other island, Pinnacle, starts 400 pixels away at x 904, y 391, so
	a miss lands on open water and the map does nothing. The point that
	works is written to the log, and then it can be the only one.
--]]
local FINAL_TRIES = {
	{ 900, 251 },    -- the deepest point: furthest from any edge
	{ 900, 300 },    -- lower, towards the island's base
	{ 880, 210 },    -- the peak
	{ 940, 270 },    -- right of centre
	{ 865, 275 },    -- left of centre
	{ 905, 330 },    -- the base itself
}

--[[
	2.10.33: THE PRESS WORKED ALL ALONG. THE TEST WAS WRONG.

	    "clicking the last stand opens a message about the last hope but
	     after that maybe I need to click somewhere to start the mission"

	Quite right, and his 22:32 log says so in one line:

	    22:32:01  the volcano pressed at screenshot (900,251), state Map
	    22:32:03  after the volcano press, state Map -> Map
	    22:32:12  burst: Start Mission

	"Start Mission" is Mission_Map_Deploy, and the game only draws it on
	the mission preview panel. So the press opened the briefing - his
	screenshot shows it, the CEO saying "you have a chance to wipe them
	out at their source" over a board with the Super Volcano on it - and
	the mod announced that the game had refused.

	THE STATE WAS THE WRONG TEST, and the island map already knew that.
	Opening a briefing there does not change the state either; its
	header has said since 0.39.0 that "opening a region's briefing lays
	the mission preview panel OVER the map". His 6 October log has both
	halves on one region:

	    15:55:39  Old Town click at render (693,374), state Island -> Island
	    15:55:53  Old Town click at render (693,374), state Island -> Mission

	First press opens the briefing, second starts the mission. I took
	the first of those two for a failure and wrote three builds around
	it, the last one telling him the game was refusing when the game had
	done exactly what was asked.

	WHY PRESSING THE VOLCANO AGAIN DOES NOT START IT. On the island map
	the second press is on the same region, because that map does not
	move. This panel does: his screenshot has the whole world map shifted
	and dimmed behind it, the volcano redrawn elsewhere, so (900,251) is
	no longer the island.

	WHERE START MISSION IS. From the game's own layout, not measured:

	    Location["mission_info_location"] = Point(ScreenSizeX()/2 - 390,
	                                              ScreenSizeY()/2 - 100)
	    Texts["mission_map_deploy"] = Text("Mission_Map_Deploy",
	                                       Point(265,170), 18, ALIGN_CENTER)

	so the words sit at that panel's origin plus (265,170). The origin is
	read from the live Location table where the game has filled it in,
	which is how the mech screen aims at pilot skills, and computed from
	ScreenSizeX and ScreenSizeY only if it is missing.
--]]
--[[
	2.10.34: THE BOARD STARTS IT, NOT THE WORDS.

	    "I used jaws curser to start mission the 2nd time I need to
	     click on pixels (1050, 620) for the mission to start"

	And it worked - his 22:54 log has him on the board with "mission
	true" and the cursor walking tiles, so the Volcanic Hive is running.

	2.10.33 aimed at screenshot (772,646), which is where images.lua
	draws the WORDS "Start Mission":

	    Texts["mission_map_deploy"] = Text("Mission_Map_Deploy",
	                                       Point(265,170), 18, ALIGN_CENTER)

	The words are a label. What takes the click is the board preview
	beside them, and images.lua has that too:

	    Boxes["map_hologram"] = Rect2D(box_width-1, 85, 430, 190)

	with box_width 350, so from the panel's origin that is render
	(599,346) 430 by 190 - screenshot (898,518) to (1544,802). His
	(1050,620) is inside it. The point I chose is not: it is 126 pixels
	left of the box's edge, on the text panel.

	So his measurement is the aim, and the hologram box is why it is
	right rather than another guess. The box is logged beside it, so a
	different resolution shows up as a point outside its own box
	instead of as another silent miss.
--]]
local DEPLOY_POINT = { 1050, 620 }

--[[
	Is the mission preview panel up?

	Mission_Map_Deploy is "Start Mission", and the game draws it on
	that panel and nowhere else - which is how his 22:32 log proved
	the volcano press had worked while the game state said nothing.
--]]
local function briefingUp()
	local up = false
	pcall(function()
		up = ITBScreenText ~= nil
			and ITBScreenText.visible("Mission_Map_Deploy") == true
	end)
	return up
end

--[[
	Where the board preview is, from the game's own layout, for the log.
--]]
local function hologramBox()
	local ox, oy = nil, nil
	local loc = rawget(_G, "Location")
	local p = (type(loc) == "table") and loc["mission_info_location"] or nil
	local ok, px, py = pcall(function() return p.x, p.y end)
	if ok and type(px) == "number" and type(py) == "number"
		and px > 0 and py > 0 then
		ox, oy = px, py
	else
		ox, oy = ScreenSizeX() / 2 - 390, ScreenSizeY() / 2 - 100
	end
	return ox + 349, oy + 85, 430, 190
end

--[[
	Press the board preview on the briefing that is already open.
--]]
local function pressDeploy()
	local before = state()
	local x, y = ITBSpeech.shotPoint(DEPLOY_POINT[1], DEPLOY_POINT[2])
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)

	local hx, hy, hw, hh = hologramBox()
	LOGF("ITB WorldMap: starting the mission at screenshot (%d,%d) = render "
		.. "(%d,%d); the game's own map_hologram box is render (%d,%d) %dx%d, "
		.. "which this point is %s", DEPLOY_POINT[1], DEPLOY_POINT[2], x, y,
		math.floor(hx + 0.5), math.floor(hy + 0.5), hw, hh,
		(x >= hx and x <= hx + hw and y >= hy and y <= hy + hh)
			and "inside" or "OUTSIDE - the layout has moved")

	ITBSpeech.say("Starting the mission.", false)
	ITBSpeech.click(x, y)

	modApi:scheduleHook(1500, function()
		pcall(function()
			local now = state()
			LOGF("ITB WorldMap: after the start, state %s -> %s, briefing "
				.. "still up: %s", tostring(before), tostring(now),
				tostring(briefingUp()))
			if now == before and briefingUp() then
				ITBSpeech.say("The briefing is still up, so that press missed. "
					.. "Put the cursor on the mission board and press Shift F9.",
					false)
			end
		end)
	end)
end

--[[
	Open the volcano's briefing, and say that it opened.
--]]
--[[
	2.11.85: THE GAME DRAWS THE VOLCANO. ASK IT WHERE.

	    "the last stand is not activating with enter, most probabely the
	     curser is not inside the right place"

	His instinct, and the log agrees with him. Six presses, all at the
	same point, all refused:

	    19:14:13  the volcano pressed at screenshot (900,251), state Map
	    19:14:14  after the volcano press, state Map -> Map, briefing up: false
	    19:14:14  no briefing and no state change
	    ... and again at :17, :20, :22, :23, :29

	That point is a measurement from a screenshot taken weeks ago, and
	the comment above FINAL_TRIES already recorded what to do when it
	stops working:

	    "Why one point hovers and does not click is not something this
	     log can answer, and guessing at it is what cost the last two
	     builds. So the island is swept instead: a handful of points
	     inside it, one every second, stopping the instant the game
	     state leaves Map."

	Six points were written down for that sweep. pressFinal then used
	FINAL_TRIES[1] and nothing else - a plan in the comment and a single
	click in the code. So the sweep is actually run now.

	AND THE FIRST CANDIDATE IS NOT A MEASUREMENT. The game draws the
	volcano itself, and the mod can already see it: his 19:10:40 log, in
	the game's own drawn-image list,

	    img/strategy/island1x_4.png (600,239) 81x84

	island1x_0 to _3 are the four corporate islands, so _4 is the
	volcano - and that box is render x 600 to 681, y 239 to 323. The
	point being clicked was render (600,168): on the left edge and
	seventy-one pixels ABOVE the artwork.

	That rect is not proof of a hit box - the island stops are offset
	from their own artwork and still work, so the drawn origin is not
	simply the hit box - which is exactly why it is tried FIRST and the
	measured points are kept behind it rather than deleted. The sweep
	settles it by trying, and writes down which point worked so it can
	become the only one.

	Pinnacle's artwork overlaps the volcano box's bottom-right corner
	(island1x_2 is (653,315) 183x113), so the points taken from the rect
	stay at its centre and above-left of it. A miss elsewhere lands on
	open water and the map does nothing.
--]]
--[[
	2.11.88: THE FIRST PRESS ALWAYS WORKED. THE SECOND NEVER CAME.

	    "I found the right steps: 1st I clicked on the final stand with
	     enter, than I moved the mouse to (1050,620) and I was able to
	     activate the last stand"

	That is the two-press sequence this module was built around, and it
	means the volcano press was never the broken half. Enter opens the
	briefing - it did so in 2.10.33's log too, and it did so in every
	log since while I read the result as a refusal.

	What is broken is the routing. activate() chose between the two
	presses with briefingUp(), which asks whether Mission_Map_Deploy is
	visible, and that test has never once answered true on his install.
	So the second Enter went back to pressFinal and pressed the volcano
	AGAIN - which dismisses the briefing the first press had just
	opened. Two presses, each undoing the other, for as long as he kept
	trying.

	2.11.85 to 2.11.87 then made it worse by turning the first press
	into a sweep: fourteen clicks around the map, every one of them
	landing after the briefing was already up. The sweep is gone. The
	evidence for it was my own misreading of what "no state change"
	meant, and his steps say plainly that one ordinary press is enough.

	WHAT DECIDES WHICH PRESS THIS IS, now that the detector cannot: his
	own previous press. Enter on The Last Stand presses the volcano and
	writes down when; the next Enter within a minute is the start press
	and goes to the board preview at screenshot (1050,620), which is
	the point he just confirmed by hand and which 2.10.34 placed inside
	the game's own Boxes["map_hologram"]. briefingUp() is still asked,
	because if it ever does answer it is the better signal, but it can
	no longer be the only one.
--]]
local FINAL_PRESS_WINDOW = 60

local function pressFinal(it)
	local before = state()
	local p = FINAL_TRIES[1]
	local x, y = ITBSpeech.shotPoint(p[1], p[2])
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)

	LOGF("ITB WorldMap: the volcano pressed at render (%d,%d) = screenshot "
		.. "(%d,%d), state %s", x, y, p[1], p[2], tostring(before))
	ITBSpeech.click(x, y)

	--[[
		Written down before the check, not after it: the second Enter
		is routed by this stamp, and he may press again sooner than the
		check runs.
	--]]
	W.finalPressedAt = os.clock()

	modApi:scheduleHook(1300, function()
		pcall(function()
			local now = state()
			local brief = briefingUp()
			LOGF("ITB WorldMap: after the volcano press, state %s -> %s, "
				.. "briefing up: %s", tostring(before), tostring(now),
				tostring(brief))

			if now ~= before then
				LOG("ITB WorldMap: the volcano opened straight into the "
					.. "mission")
				return
			end

			--[[
				Not "the game refused". The briefing opens without
				changing the state and without this test seeing it -
				that is the whole of 2.11.88. So what is said is what
				to do next, which is what his own steps are.
			--]]
			ITBSpeech.say("The Last Stand briefing should be open. Press "
				.. "Enter again to start the mission, or Escape to go "
				.. "back.", false)
		end)
	end)
end

local function pressTheLastStand(it)
	--[[
		2.11.88: his own previous press decides, because
		briefingUp() has never answered true on this install. See
		the note above FINAL_PRESS_WINDOW.
	--]]
	local since = W.finalPressedAt
		and (os.clock() - W.finalPressedAt) or nil
	local second = briefingUp()
		or (since ~= nil and since >= 0 and since < FINAL_PRESS_WINDOW)

	LOGF("ITB WorldMap: The Last Stand pressed - briefing test %s, "
		.. "%s since the last press, so this is the %s press",
		tostring(briefingUp()),
		since and string.format("%.1f s", since) or "no earlier press",
		second and "START" or "first")

	if second then
		W.finalPressedAt = nil
		pressDeploy()
	else
		pressFinal(it)
	end
end

--[[
	Exposed for the harness: volcanosweep_test.py drives the sweep
	directly rather than building the whole focus list to reach it. Same
	pattern as ITBIslandMap.activeForTest.
--]]
function ITBWorldMap.pressFinalForTest() pressFinal(nil) end
function ITBWorldMap.activateFinalForTest()
	pressTheLastStand({ final = true, name = "The Last Stand" })
end

function ITBWorldMap.activate()
	local it = items()[W.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBWorldMap.move(1) end


	-- Status bar items only re-read.
	if it.kind == "info" then
		focusItem()
		return
	end

	--[[
		Two presses, as on the island map: the first opens the
		briefing, the second starts the mission. They land in
		different places, because the panel moves the map underneath
		it, so which one this is depends on whether the briefing is
		already up.
	--]]
	if it.final then pressTheLastStand(it) return end

	local x, y = aimOf(it)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	local before = state()

	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(1200, function() pcall(verify, it, point, before) end)
end

function ITBWorldMap.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local active = (state() == "Map")
			-- A dialog or menu on top owns the keys.
			if active and ITBDialog and ITBDialog.isOpen() then active = false end
			if active and ITBScreenText and ITBScreenText.visible("Escape_Title") then active = false end
			if active and ITBMechScreen and ITBMechScreen.active then active = false end
			if active and ITBScreens and ITBScreens.panelVisible() then active = false end

			W.active = active
			if W.active and not W.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				W.focus = 0

				-- Once per session: what each island's panel resolved to,
				-- so a field this build reads wrongly shows up in the log
				-- instead of only in the speech.
				if not W.logged then
					W.logged = true
					for _, it in ipairs(islandItems()) do
						LOGF("ITB WorldMap: %s -> %s | flavour %s", it.name,
							tostring(it.detail), tostring(it.flavour ~= nil))
					end

					--[[
						2.10.27: THE FIFTH ISLAND IS NOT IN THIS LIST,
						AND THIS IS HOW IT GETS IN.

						    "I finished the 4 ilands and there is a 5th
						     iland that will be availible after clearing
						     2 or 3 ilands but it's not availible"

						His 21:12:50 log has all four secured:

						    Archive island, top left, secured
						    Detritus island, bottom centre, secured
						    Pinnacle island, centre right, secured
						    R.S.T. island, bottom right, secured

						and text.lua is unambiguous about what that
						earns - "You may complete the Final Mission at
						any point after securing two Corporate
						Islands." So the game has it and the mod does
						not offer it: CORP holds four entries and the
						arrows walk those four, the status bar and the
						mechs. There is no fifth stop to land on.

						It cannot simply be added. The final island is
						not a corporation - corporations.lua has four
						and islands.lua gives it no Region_Data at all,
						only createFinalMission() making Mission_Final,
						"The Last Stand" - so there is no table to take
						a position from, no button in the registry and
						no Location entry. A point would have to be
						measured, and the screenshot that came with this
						report was entirely black.

						So this logs what the world map actually draws
						and where. The volcano is artwork like every
						island, the scanner already tracks img/strategy,
						and one line of a log naming it settles the
						position without a screenshot and without a
						guess. Everything already placed is named here
						too, so the four known points can be checked
						against the same ruler at the same time.
					--]]
					--[[
						2.10.28: HURRY FIRST, THEN LOOK. 2.10.27 DID
						BOTH IN THE SAME INSTANT AND SAW NOTHING.

						What that listing produced on his 21:26:19 map:

						    5 image(s) drawn here, region shapes aside:
						    main_menus/bg0.png (-154,-361) 717x541
						    main_menus/bg1.png (-154,283) 717x219
						    main_menus/bg2.png (-154,271) 717x225
						    main_menus/bg3.png (464,153) 408x284
						    main_menus/title_large.png (25,15) 406x58

						Five backdrop layers and not one island. The
						world map certainly draws islands - earlier logs
						of his have strategy/island1x_archive.png,
						island1x_detritus.png, island1x_pinnacle.png and
						island1x_rst.png in them - so the scan missed
						them rather than the game not drawing them.

						The scanner examines ten images a frame out of
						647, so a full pass takes about 65 frames, a
						second or so. hurry() lifts that to ninety a
						frame, but it only speeds up FUTURE frames, and
						2.10.27 called hurry() and read the answer on
						the same line. The reading was of whatever the
						idle sweep happened to have reached.

						So the hurry goes at the moment the map opens
						and the listing waits. 647 at ninety a frame is
						eight frames, well inside the delay below.
					--]]
					if ITBUiScan ~= nil and ITBUiScan.hurry then
						pcall(ITBUiScan.hurry)
					end

					modApi:scheduleHook(1800, function()
						pcall(function()
							if not W.active then return end
							if ITBUiScan == nil or ITBUiScan.drawn == nil then
								LOG("ITB WorldMap: no scanner, so what this "
									.. "screen draws cannot be listed")
								return
							end

							local seen = {}
							for _, e in ipairs(ITBUiScan.drawn(4) or {}) do
								local p = tostring(e.path)
								--[[
									The eight region shapes of each
									island are islands/island_I_R.png
									and say nothing about the world
									map, so they are left out: 32 of
									them would bury the line.
								--]]
								if not p:find("strategy/islands/") then
									seen[#seen + 1] = string.format("%s (%d,%d) %dx%d",
										p, e.x or 0, e.y or 0, e.w or 0, e.h or 0)
								end
							end
							table.sort(seen)
							LOGF("ITB WorldMap: %d image(s) drawn here, region "
								.. "shapes aside: %s", #seen,
								table.concat(seen, " | "):sub(1, 1400))

							local stops = {}
							for _, it in ipairs(items()) do
								stops[#stops + 1] = string.format("%s (%d,%d)",
									it.name, it.sx, it.sy)
							end
							LOGF("ITB WorldMap: the %d stop(s) the arrows "
								.. "offer, in screenshot pixels: %s",
								#stops, table.concat(stops, " | "))
						end)
					end)
				end

				modApi:scheduleHook(500, function()
					if W.active then
						ITBSpeech.say("World map. Arrows move through the islands, "
							.. "the status bar and your mechs. Each island's details are "
							.. "read as you reach it. Enter selects.", false)
					end
				end)

				--[[
					2.10.27: the final mission, counted rather than
					hunted for.

					text.lua: "You may complete the Final Mission at any
					point after securing two Corporate Islands." That is
					a rule about a number the mod can read - island0..3
					each carry `secured` - so whether it is available is
					a fact, not a guess, even though where it is drawn
					is not known yet.

					Saying so is the difference between a player who
					knows the fifth island is there and one who thinks
					the game has not given it to him.
				--]]
				modApi:scheduleHook(2600, function()
					pcall(function()
						if not W.active then return end

						local rd = rawget(_G, "RegionData")
						if type(rd) ~= "table" then return end

						local done = 0
						for i = 0, 3 do
							local isl = rd["island" .. i]
							if type(isl) == "table" and isl.secured == true then
								done = done + 1
							end
						end

						LOGF("ITB WorldMap: %d of 4 islands secured; the game "
							.. "opens the Final Mission at 2", done)
						if done < 2 then return end

						ITBSpeech.sayf("%d islands secured, so The Last Stand, "
							.. "the final mission, is open to you. It is the "
							.. "volcano in the middle of the map, and the "
							.. "arrows now stop on it after the four islands.",
							done)
					end)
				end)
			end
			W.wasActive = W.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not W.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBWorldMap.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBWorldMap.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			W.focus = 0
			pcall(ITBWorldMap.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			W.focus = 0
			pcall(ITBWorldMap.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBWorldMap.activate)   return true
		end
		return false
	end)

	LOG("ITB WorldMap: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBWorldMap.review = {
	items = items,
	words = function(it)
		return it.name .. (it.locked and ", locked" or "")
			.. (it.final and (". " .. it.detail) or "")
	end,
}

return ITBWorldMap
