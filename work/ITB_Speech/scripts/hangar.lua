-- ITB Access - hangar (new game) screen (0.17.0)
--
-- The screen before a run: Start, Back, the squad with its three mechs,
-- Change Squad, the Time Traveler pilot, Change Time Traveler, and the
-- Time Traveler's starting mech.
--
-- Everything spoken comes from the game's data rather than the screen:
--   * squad: modApi.hangar:getSelectedSquad() gives the id ("Archive_A"),
--     named by GetText("Squad_" .. id) = "Rift Walkers" (text_pawns.lua 22)
--   * mechs: modApi.hangar:getSelectedMechs() gives the types; each type's
--     definition holds Class, Health, MoveSpeed and SkillList (pawns.lua),
--     named by GetText(type) and GetText(weapon .. "_Name")
--   * Time Traveler: the lines the game draws between the heading
--     (Hangar_Traveler_Heading) and the Change button (Button_Hangar_Pilot)
--
-- Where to click: the mod loader states the hangar is drawn at a fixed size
-- anchored to the screen centre for any screen at least 1032 pixels tall
-- (modui/hangar.lua getOrigin). The buttons were measured on a 1920 x 1080
-- screenshot and are stored as offsets from the centre.
--
-- CONFIRMED in the 0.15.0 log: this game renders at 1280 x 720 and Windows
-- scales it to 1920 x 1080. Scaling the offsets by 720 / 1080 put the
-- Change Squad click at render (900, 667) = screen (1350, 1000), exactly
-- the measured button, and the squad window opened.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBHangar = {
	active = false,
	focus  = 0,
	wasActive = false,
}

local H = ITBHangar

-- Button centres relative to the screen centre, from the 1920 x 1080
-- screenshot (border-colour measurement of each frame).
--[[
	2.13.1: AND THE TWO BUTTONS THAT WERE NEVER HERE.

	    "the custom squad whcih is not working"

	Picking Custom Squad works. His 20:35 log:

	    click requested at render (877,152)
	    new text burst of 1 strings: Edit Squad
	    Slot 2, row 1 right click ... page 1 -> window CLOSED

	The squad screen closed and the hangar grew an Edit Squad button,
	which is how a custom squad is chosen. The mod had no stop for it,
	so there was no way to reach it and the squad stayed empty. The same
	was true of Randomize, next to Change Time Traveler.

	Asking the game where they are does not work. uiprobe, in that same
	log, gets a rectangle for two of the six hangar buttons and (0,0)
	for the rest:

	    hangar_squad   ... text="Change Squad"  rect=(702,608) 412x40
	    hangar_start   ... text="Start"         rect=(872,620) 225x65
	    hangar_recustom... text="Edit Squad"    rect=(0,0) 412x40
	    hangar_random_pilot ... "Randomize"     rect=(0,0) 412x40

	So both were measured from his screenshot instead - but measured,
	not estimated. The method was checked against a button whose offset
	is already known to work: Change Squad's borders in that screenshot
	put its centre at y 999, and the offset in this table has said 460,
	that is y 1000, since 1.57.0. One pixel out on a known-good button
	is good enough to trust the same reading of the others.

	    Edit Squad   borders y 616 and 720 -> centre 668 -> offset 128
	    Randomize    borders y 906 and 960 -> centre 933 -> offset 393

	Both share the x of the button they sit above, which is why they
	reuse those columns rather than carrying a second measurement.
--]]
local OFFSETS = {
	--[[
		2.13.10: START IS AT THE TOP RIGHT, WHERE IT ALWAYS WAS.

		2.13.9 moved it to (516,438) on the strength of the rect the
		game's Buttons table declares for it, (872,620) 225x65. That
		rect is not where the button is. The result, in his 09:00 log:

		    09:00:41  click requested at render (985,653)
		    09:00:42  window [Hangar_Select] shown

		Start opened Change Squad. Twice. The same declared-rect trap
		this file already had written down for Change Squad - whose
		rect says y 608 to 648 while the button answers at 668 - and I
		moved Start on that evidence anyway.

		His own screenshot settles it. Behind the Customize window, at
		the top of the screen, the hangar draws BACK on the left and
		START on the right, the latter across x 1405 to 1600 with its
		top at y 85. That is (1005,67) in render pixels: exactly the
		position below, which has been here since 0.16.0.

		Nothing in this file is moved again without a picture of the
		screen it is on.
	--]]
	start      = {  546, -439 },
	back       = { -531, -439 },
	squad      = {  390,  460 },
	recustom   = {  390,  128 },
	traveler   = { -375,  464 },
	randomPilot= { -375,  393 },

	--[[
		2.13.3: THOSE THREE ARE ACHIEVEMENTS, NOT MECHS.

		2.13.2 read the row above Change Squad off a screenshot and
		took the three framed pictures in it for the squad's mechs.
		His 21:43 log says what they really are, because the game drew
		a tooltip for each one as the pointer arrived:

		    travMech1 click at render (908,244) ... NO visible effect
		      burst: Mech Specialist | Beat the game with 3 of the
		             same Mech
		    travMech2 click at render (982,244) ... NO visible effect
		      burst: Class Specialist | Beat the game with 3 different
		             Mechs from the same class
		    travMech3 click at render (1057,244) ... NO visible effect
		      burst: Island Secure | Complete the first Corporate Island

		Those are the squad's achievements. Clicking an achievement
		does nothing, which is exactly what the log reports three times.

		The positions are good; only the name was wrong, so they stay
		and say what they are. Where the squad's actual mechs sit is
		still unknown: the screenshot that was measured showed a custom
		squad with none chosen yet, so there was nothing there to find.
		The mechs themselves are still read out, from the game's own
		words, by the squad description stop.
	--]]
	--[[ The small framed mech beside the pilot's portrait, measured
	     from his 09:43 screenshot: client (318,813). --]]
	travelMech = { -642,  273 },
	--[[ Empty sky between Back and Start, for the pointer to wait in
	     while a picture is read. --]]
	park       = {    0, -340 },
	squadAch1  = {  402, -175 },
	squadAch2  = {  513, -175 },
	squadAch3  = {  624, -175 },
}

local function text(id)
	if id == nil then return nil end
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) else t = GetText(id) end
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

-- --------------------------------------------------------- descriptions

local function squadName()
	local ok, id = pcall(function() return modApi.hangar:getSelectedSquad() end)
	if ok and type(id) == "string" then
		return text("Squad_" .. id) or id
	end
	return "your squad"
end

local function mechLine(mechType)
	local def  = rawget(_G, mechType)
	local bits = { text(mechType) or tostring(mechType) }

	if type(def) == "table" then
		if def.Class then
			bits[#bits + 1] = text("Skill_Class" .. def.Class) or def.Class
		end
		if def.Health    then bits[#bits + 1] = def.Health .. " health" end
		if def.MoveSpeed then bits[#bits + 1] = def.MoveSpeed .. " move" end
		if type(def.SkillList) == "table" and def.SkillList[1] then
			local w = def.SkillList[1]
			bits[#bits + 1] = text(w .. "_Name") or w
		end
	end
	return table.concat(bits, ", ")
end

--[[
	2.13.11: WHAT THE HANGAR IS ACTUALLY HOLDING.

	Start is not broken. His 09:20 log proves it: with a random squad,
	one press of it opened Difficulty Setup -

	    09:20:10  click requested at render (1005,67)
	    09:20:10  window [Toggle_NewEquipment] shown
	    09:20:11  start click ... WORKED

	Eleven minutes later, with a custom squad he had just built and
	confirmed, the same press did nothing, twice. The difference is not
	the button. His screenshot of that moment shows the hangar's panel
	with no mechs in it at all, where a working custom squad draws three.

	The Mod Loader keeps that list itself - selectedMechs, filled in
	modui/hangar.lua - and hands it over through getSelectedMechs. So
	the mod can say, before the press, whether there is anything to
	start, instead of leaving him pressing a button the game is right to
	ignore.
--]]
--[[
	2.13.18: AND WHEN IT KNOWS NOTHING, THE MECHS IT IS DRAWING.

	Its list is empty on a New Game that goes straight to the hangar -
	"the game reports 0 selected mech(es)" in his 21:31 and 21:46 logs -
	because it is only filled when the squad window closes. The mechs
	the hangar is drawing are known from their own GetImage calls, so
	that answer stands in when the loader has none.

	Only when it has none, and only when the drawing gives exactly
	three: a half-read frame must not become a wrong squad.
--]]
local function selectedMechIds()
	local ok, mechs = pcall(function()
		return modApi.hangar:getSelectedMechs()
	end)
	if not ok or type(mechs) ~= "table" then return nil end

	local ids = {}
	for _, m in ipairs(mechs) do
		if type(m) == "string" and m ~= "" then ids[#ids + 1] = m end
	end
	if #ids > 0 then return ids end

	--[[ Through the table: written further down the file. --]]
	if ITBHangar.drawnMechIds == nil then return ids end
	local okd, drawn = pcall(ITBHangar.drawnMechIds)
	if okd and type(drawn) == "table" and #drawn == 3 then return drawn end
	return ids
end
ITBHangar.selectedMechIds = selectedMechIds

local function heldMechs()
	local ids = selectedMechIds()
	if ids == nil then return nil, nil end

	local names = {}
	for _, m in ipairs(ids) do
		names[#names + 1] = text(m) or m
	end
	return #names, names
end
--[[ Public, because the Customize screen needs to know whether the
     squad it just confirmed actually reached the hangar. --]]
ITBHangar.heldMechs = heldMechs
ITBHangar.heldMechsForTest = heldMechs

local function squadDescription()
	local parts = { "Squad " .. squadName() }
	local mechs = selectedMechIds()
	if type(mechs) == "table" then
		for _, m in ipairs(mechs) do parts[#parts + 1] = mechLine(m) end
	end
	return table.concat(parts, ". ")
end

-- The Time Traveler's name and perk, as the game draws them.
local function travelerDescription()
	local entries = {}
	for _, e in pairs(ITBScreenText.prev) do entries[#entries + 1] = e end
	table.sort(entries, function(a, b) return a.order < b.order end)

	local lines, inside = {}, false
	for _, e in ipairs(entries) do
		if e.id == "Hangar_Traveler_Heading" then
			inside = true
		elseif e.id == "Button_Hangar_Pilot" then
			break
		elseif inside then
			local t = e.text:gsub("[\r\n]+", " ")
			if t ~= "" then lines[#lines + 1] = t end
		end
	end

	if #lines == 0 then return "Time Traveler" end
	return "Time Traveler " .. table.concat(lines, ". ")
end

-- --------------------------------------------------------------- items

--[[
	Whether the game is drawing a button right now, asked by the text id
	it draws it under - which uiprobe names: hangar_recustom carries
	Button_Hangar_Recustom, hangar_random_pilot carries
	Button_Hangar_Random_Pilot.

	Edit Squad only exists while the squad is the custom one, so the
	stop only exists then too. The game decides whether the button is
	there; this only reports it.
--]]
local function drawn(id)
	if ITBScreenText == nil or ITBScreenText.visible == nil then
		return false
	end
	local ok, v = pcall(ITBScreenText.visible, id)
	return ok and v == true
end

local function items()
	local list = {
		{ key = "start",    label = function()
			local n = heldMechs()
			if n ~= nil and n < 3 then
				return string.format(
					"Start. The hangar is holding %s, not three, so the "
					.. "game will not begin. Pick a squad or edit this "
					.. "one until it has three mechs",
					n == 0 and "no mechs" or (n .. " mech"
						.. (n == 1 and "" or "s")))
			end
			return "Start, begin the timeline with " .. squadName()
		end },
		{ key = nil,        label = squadDescription },
		{ key = "squad",    label = function() return "Change Squad button" end },
	}

	if drawn("Button_Hangar_Recustom") then
		list[#list + 1] = { key = "recustom", label = function()
			return "Edit Squad, choose the mechs for your custom squad"
		end }
	end

	list[#list + 1] = { key = nil,        label = travelerDescription }

	--[[
		2.13.13: WHICH MECH THE TIME TRAVELER FLIES.

		"there is no way to change the mech that my pilot with start
		with" - and there was not, because this stop did not exist.

		The game keeps it in the small framed picture to the left of the
		pilot's portrait. In his screenshot that box is x 280 to 357 and
		y 767 to 860, so 77 by 93, and the game's own button for it is
		Buttons.hangar_travelmech at 50 by 65 render pixels - 75 by 97
		at his scale. Same button, to within two pixels.

		Its position in that table is the usual (0,0) placeholder, so
		the measurement is what there is. The stop hovers before it
		speaks, so the game names the mech itself rather than the mod
		guessing, and it does the same after a press - whatever the
		click does, what you hear afterwards is the game's own word for
		what is in there now.
	--]]
	list[#list + 1] = { key = "travelMech", hover = true, picture = true,
		label = function()
			local word = ITBHangar.mechInTravelBox
				and ITBHangar.mechInTravelBox() or nil
			if word ~= nil then
				return "Time Traveler's mech, " .. word
					.. ". Enter to change it"
			end
			return "Time Traveler's mech. Enter to change it"
		end }

	list[#list + 1] = { key = "traveler", label = function() return "Change Time Traveler button" end }

	if drawn("Button_Hangar_Random_Pilot") then
		list[#list + 1] = { key = "randomPilot", label = function()
			return "Randomize, pick a Time Traveler at random"
		end }
	end

	for n = 1, 3 do
		list[#list + 1] = { key = "squadAch" .. n, hover = true,
			noClick = true, label = function()
				return string.format("Squad achievement %d", n)
			end }
	end
	list[#list + 1] = { key = "back",     label = function() return "Back, return to the main menu" end }
	return list
end

--[[
	2.13.12: THE THREE PICTURES BESIDE THE MEDALS ARE ACHIEVEMENTS.

	He asked whether they are achievements or the mechs he starts with,
	which is a fair question when the mod calls them "Squad achievement
	2" and says nothing else. The game answered it in his own log, the
	moment the pointer reached one:

	    09:42:56  Ramming Speed | Kill an enemy 5 or more tiles away
	              with a Dash Punch | Note: Achievements earn you Coins
	              to unlock new Mech Squads!

	So the stop now hovers and reads that out, the way the Customize
	slots do, and the standing note about coins is dropped after the
	first time rather than said three times over.

	They are not buttons. Pressing one clicked and reported "NO visible
	effect" twice in that log; now it just says the achievement again.
--]]
local function readAfterHover(it, before, mine)
	if H.focus ~= mine then return end

	local fresh = {}
	if ITBScreenText ~= nil and type(ITBScreenText.prev) == "table" then
		for id, e in pairs(ITBScreenText.prev) do
			if type(e) == "table" and type(e.text) == "string"
				and e.text ~= "" and e.text ~= id
				and before[id] ~= e.text then
				fresh[#fresh + 1] = { text = e.text,
					order = tonumber(e.order) or 0 }
			end
		end
	end
	table.sort(fresh, function(a, b) return a.order < b.order end)

	local parts = {}
	for _, e in ipairs(fresh) do
		local t = e.text:gsub("[\r\n]+", " ")
		--[[ The same footnote hangs under every achievement in the
		     game; once is plenty. --]]
		if t:lower():find("earn you coins", 1, true) then
			if not H.toldOfCoins then
				H.toldOfCoins = true
				parts[#parts + 1] = t
			end
		else
			parts[#parts + 1] = t
		end
	end

	if #parts == 0 then return end
	LOGF("ITB Hangar: %s - the game drew %s", it.key,
		table.concat(parts, " / "))
	ITBSpeech.say(table.concat(parts, ". "), false)
end

local function announce()
	local list = items()
	if H.focus > #list then H.focus = 1 end
	local it = list[H.focus]
	local ok, words = pcall(it.label)
	ITBSpeech.say(ok and words or "Unreadable item")

	--[[ Only the stops that have nothing to say for themselves are
	     hovered; everything else is read from the game's own data and
	     the pointer is left where it is. --]]
	if it.hover and ITBSpeech.hover ~= nil then
		local before = {}
		if ITBScreenText ~= nil and type(ITBScreenText.prev) == "table" then
			for id, e in pairs(ITBScreenText.prev) do
				if type(e) == "table" then before[id] = e.text end
			end
		end

		--[[ Through the table, not the local: this function is written
		     above pointFor's own declaration, and a local captured
		     before it exists is a nil global at run time. --]]
		local point = ITBHangar.pointFor(it.key)
		pcall(ITBSpeech.hover, point.x, point.y)

		local mine = H.focus
		modApi:scheduleHook(600, function()
			pcall(readAfterHover, it, before, mine)
		end)
	end
end

--[[ So the suite can land on one stop and hear what it says. --]]
ITBHangar.focusForTest = function(want)
	local list = items()
	for i, it in ipairs(list) do
		if it.key == want.key then H.focus = i break end
	end
	announce()
end

function ITBHangar.move(step)
	local n = #items()
	H.focus = H.focus + step
	if H.focus > n then H.focus = 1 end
	if H.focus < 1 then H.focus = n end
	announce()
end

-- ---------------------------------------------------------------- clicks

--[[
	2.13.9: ASK THE GAME WHERE ITS BUTTONS ARE.

	Start had been measured off a screenshot as (546,-439) from the
	middle of the screen, which is the TOP right. The game keeps it at
	the bottom, and said so plainly in a probe dump from the 14th:

	    hangar_start label=Button_Hangar_Start text="Start"
	        rect=(872,620) 225x65

	That is render pixels, so its middle is (984,652) and the mod was
	clicking (1005,67) - the same side of the screen, the wrong end of
	it. Three presses of Start in his 08:37 log, three times "NO visible
	effect", and no way into the game.

	The game's own Buttons table carries a live rect for some of them,
	and where it does it is taken over any measurement of mine. Where it
	is a bare placeholder - (0,0) with the default size, which is what
	Back, Edit Squad and the pilot buttons hold - the measurement below
	is all there is.
--]]
local function liveRect(key)
	local buttons = rawget(_G, "Buttons")
	if type(buttons) ~= "table" then return nil end

	local btn = buttons[key]
	if btn == nil then return nil end

	local ok, x, y, w, h = pcall(function()
		return btn.pos.x, btn.pos.y, btn.hitstats.w, btn.hitstats.h
	end)
	if not ok or type(x) ~= "number" or type(y) ~= "number"
		or type(w) ~= "number" or type(h) ~= "number" then return nil end
	if w <= 0 or h <= 0 then return nil end
	if x <= 0 and y <= 0 then return nil end   -- a placeholder, not a place

	return math.floor(x + w / 2 + 0.5), math.floor(y + h / 2 + 0.5)
end
ITBHangar.liveRectForTest = liveRect

--[[ Which of the game's buttons each stop is. Only the ones the game
     really positions are listed. --]]
--[[
	2.13.10: EMPTY, AND IT STAYS EMPTY.

	The game's Buttons table holds a rect for hangar_start and for
	hangar_squad, and neither is where the button is: Change Squad
	answers 20 pixels below its rect, and Start is not at its rect at
	all - it is at the top of the screen while its rect says the bottom.
	The Mod Loader says the same thing in its own words, at
	modui/hangar.lua: "Associated entries in Buttons global are not
	updated to reflect changing dimensions, need to hardcode them."

	So no stop here takes its position from that table. The reader below
	is kept because it is how the probe reports what the game thinks,
	which is worth knowing even when it is wrong.
--]]
local LIVE = {}

--[[ Change Squad is NOT read live. The game's rect for it is
     (702,608) 412x40, and the click his log proves works is (900,668),
     twenty pixels below the bottom of that rect. So for this one the
     declared rect is not where the button answers, and a proven
     position is not traded for a theory. Start is 65 tall and its
     middle, (984,652), survives the same twenty-pixel doubt. --]]

local function pointFor(key)
	local live = LIVE[key]
	if live ~= nil then
		local x, y = liveRect(live)
		if x ~= nil then
			return { x = x, y = y, measured = true, fromGame = true }
		end
	end

	--[[
		2.13.22: ONE RULE, AND THE LOADER'S OWN NUMBER FOR THE TALL CASE.

		This used to divide the offsets by the render height over 1080,
		which is a fraction of the screen, and the game does not lay its
		interface out in fractions - see the note on ITBSpeech.shotPoint,
		and his 5 Dec log where Start missed by 56 pixels at 125 per cent
		Windows scaling. Offsets now go through shotPoint like every
		other screen's.

		The screens 1032 pixels tall and over are a second regime, and
		the only thing known about it is in the Mod Loader's own source:

		    if ScreenSizeY() < 1032 then
		        origin.x = origin.x - 460
		        origin.y = origin.y - 335
		    else
		        origin.x = origin.x - 385
		        origin.y = origin.y - 285
		    end
		    (modui/hangar.lua 57-63)

		The hangar's origin is the screen centre plus a constant in both,
		and above the threshold that constant is 75 to the right and 50
		down. So the stops move with it. Its author adds "I can't test
		resolutions greater than 1920x1080, and it's difficult to
		extrapolate from one data point", and neither can I: nobody has
		played this mod at a render that tall. What was here before was
		not a better guess, it was the offsets used raw, which assumed a
		measured pixel and a render pixel are the same thing - true of no
		screen the mod has ever run on.
	--]]
	local o = OFFSETS[key]
	local x, y = ITBSpeech.shotPoint(960 + o[1], 540 + o[2])
	if ScreenSizeY() >= 1032 then
		x, y = x + 75, y + 50
	end
	return { x = math.floor(x + 0.5), y = math.floor(y + 0.5),
		measured = false }
end

--[[ So the suite can walk the real stop list and the real points.
     Placed below pointFor, not above it: a closure written before a
     local's own declaration captures a nil global, silently. --]]
ITBHangar.pointFor = pointFor
ITBHangar.itemsForTest = function() return items() end
-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	--[[ This screen keeps no measurements: each stop carries a key and
	     pointFor answers with the game's own rect where there is one and
	     the loader's own offsets where there is not. So the probe is
	     given names and asks pointFor for the point. --]]
	ITBAim.register("the hangar", function()
		local out = {}
		for _, it in ipairs(items()) do
			out[#out + 1] = { name = it.key or "a reading with no button",
			                  key = it.key }
		end
		return out
	end, "centre", {
		  active = function() return ITBHangar.active end,
		  aim = function(it)
			if it.key == nil then return nil end
			local p = pointFor(it.key)
			if type(p) == "table" then return p.x, p.y end
			return nil
		  end })
end
ITBHangar.pointForTest = function(key) return pointFor(key) end

local function windowOpen()
	local ok, v = pcall(function() return modApi.hangar:isWindowState() end)
	return ok and v == true
end

--[[
	2.13.14: THE TIME TRAVELER'S MECH, JUDGED BY THE PICTURE.

	The stop is on the right button - the game said so itself the moment
	the pointer arrived:

	    19:53:05  travelMech - the game drew
	              Click to change starting Mech for the Time Traveler

	And then five presses in a row came back "had NO visible effect",
	which is my own verify talking, not the game. Look at what it asks:
	for anything that is not Start or Back it decides by whether a
	WINDOW opened. Changing which mech the pilot flies opens no window
	and writes no text - it swaps a small picture. So the press could
	not have been reported as working even if it worked perfectly.

	That picture is the only thing that answers, so it is read before
	the click and again after, with the pointer parked out of the way
	both times, and what he hears is whichever of the two it is.
--]]
--[[
	2.13.15: THE GAME NAMES THE MECH, BY NAMING THE PICTURE.

	His 20:13 log settled the first half: the press works every time and
	the picture cycles through three colours in a fixed order -

	    was 65,68,54/90,255,249   now 90,84,56/244,242,150   (309)
	    was 90,84,56/244,242,150  now 83,79,56/255,253,157   (41)
	    was 83,79,56/255,253,157  now 65,68,54/90,255,249    (290)

	and round again, twice. Three mechs, three pictures, no misses.

	    "I still don't know which mech is the pilot change to"

	Nor could the mod, from a colour. I tried matching that picture
	against the three mech pictures in the squad panel, on his own
	screenshot, where the answer was known to be the Combat Mech: the
	nearest match came out as the Artillery Mech. Colour cannot do this.

	What can is the picture's own name. Every mech's artwork is a file -
	ElectricMech's Image field is MechElec, and the MechElec animation
	is units/player/mech_electric.png - and UiScan can be told to watch
	a handful of images and report which of them the game drew, and
	where. So the three mechs of the squad are watched, the box is
	asked what is in it, and the answer is the game's own.
--]]
--[[
	2.13.16: EVERY PLAYER MECH IS WATCHED, NOT THE SQUAD'S THREE, AND
	THE WATCH STARTS WHEN THE HANGAR OPENS.

	2.13.15 shipped the idea above and his 21:02 log named nothing. It
	also carried none of the lines this file writes when the watch is
	set up, which is the proof of where it stopped:

	    21:01:43  hangar entered
	    21:01:52  travelMech - the game drew Click to change starting
	              Mech for the Time Traveler
	    (no "watching N mech sprite(s)" line, at any point)

	So watchSquadSprites returned before its own log line, and the only
	way out above it is an empty mech list. The Mod Loader's source says
	why. selectedMechs is filled in exactly two places -

	    modApi.events.onSquadSelectionWindowHidden:subscribe(populateSelectedSquad)
	    modApi.events.onCustomizeSquadWindowHidden:subscribe(populateSelectedSquad)
	    (scripts/mod_loader/modui/hangar.lua, 362-363)

	- so getSelectedMechs() answers with three mechs only after the
	squad selection window has been opened and closed. He came in from
	New Game straight to the hangar, never opened it, and the list was
	empty. Every earlier log that worked had been through squad select.

	Two things follow, and both are fixed here rather than worked
	around. The mech list cannot come from the squad: it is built from
	the game's own pawn tables, every one whose artwork lives in
	img/units/player, which is a list that does not depend on how the
	hangar was entered. And the watch cannot start when the stop is
	read: U.seen is only filled by UiScan's per-frame sample, so asking
	the same instant the watch is set up asks a cache that no frame has
	written to yet. The watch now starts when the hangar becomes active
	and is given back when it stops being active.
--]]
--[[
	2.13.17: THE ANIMATIONS ARE NOT GLOBALS. THEY LIVE IN ANIMS.

	Two builds looked for them in _G and found nothing, and because an
	empty answer writes no line, both were silent in a way that looked
	like the pictures were never drawn. The game's own scripts settle
	it. scripts/animations.lua line 24 is

	    setfenv(1, ANIMS)

	before a single animation is defined, so MechElec at line 1296 is
	ANIMS.MechElec and rawget(_G, "MechElec") is nil. Run against the
	game's real animations.lua and pawns.lua:

	    ANIMS.MechElec.Image       units/player/mech_electric.png
	    ANIMS.MechElec_ns.Image    units/player/mech_electric_ns.png
	    rawget(_G, "MechElec")     nil
	    ElectricMech.Image         MechElec

	The pawn IS a global; only its artwork is in the other table. ANIMS
	is looked at first and _G after it, because a mod that adds a mech
	may well put its animation in either.
--]]
local function animationNamed(key)
	local anims = rawget(_G, "ANIMS")
	if type(anims) == "table" then
		local found = anims[key]
		if type(found) == "table" then return found end
	end
	return rawget(_G, key)
end
ITBHangar.animationNamedForTest = animationNamed

local function spritePathsFor(mechId)
	local pawn = rawget(_G, tostring(mechId))
	if type(pawn) ~= "table" or type(pawn.Image) ~= "string" then
		return {}
	end

	local out = {}
	--[[ The sprite itself, and the icon variant a small box is likely
	     to draw: MechElec and MechElec_ns both point at a file. --]]
	for _, key in ipairs({ pawn.Image, pawn.Image .. "_ns" }) do
		local anim = animationNamed(key)
		if type(anim) == "table" and type(anim.Image) == "string"
			and anim.Image ~= "" then
			out[#out + 1] = "img/" .. anim.Image
		end
	end
	return out
end
ITBHangar.spritePathsForTest = spritePathsFor

--[[
	Which of the game's pawns are player mechs: every one that passes
	the Mod Loader's own test for a pawn (a table with Health and an
	Image, modui/hangar.lua 190) and whose artwork lives in
	img/units/player. The veks and the buildings have Health and an
	Image too, and only a mech can be in the hangar.

	Nothing here asks which squad is in the hangar, which is the point:
	the squad is not reliably known from the hangar, and this list does
	not depend on it.

	2.13.18: EVERY MECH, EVEN ONE THAT SHARES ITS ARTWORK.

	This used to keep a file -> mech map and read the mechs back out of
	it, so a file could only belong to one of them. The game has pawns
	that share artwork - RockMech's Image is MechJudo, the same as
	JudoMech's - and one of each such pair was quietly left out. The
	mechs are collected in their own right now; the map is kept because
	it is what says a pawn is a mech at all.
--]]
local MECH_PATHS = nil         -- path -> one mech id that uses it
local MECH_PATH_LIST = nil     -- the same paths as a list
local MECH_ID_LIST = nil       -- every player mech id
local MECH_COUNT = 0           -- how many mechs there are

local function buildMechPaths()
	if MECH_PATHS ~= nil then return MECH_PATHS end

	local map, list, ids = {}, {}, {}
	for id, v in pairs(_G) do
		local ok, paths = pcall(function()
			if type(id) ~= "string" or type(v) ~= "table" then return nil end
			--[[ Not rawget: a pawn written as X:new{...} inherits
			     Health through its metatable, and the Mod Loader's own
			     scan reads it the same way. --]]
			if v.Health == nil then return nil end
			if type(v.Image) ~= "string" then return nil end
			return spritePathsFor(id)
		end)
		if ok and type(paths) == "table" and #paths > 0 then
			local kept = false
			for _, path in ipairs(paths) do
				if path:find("^img/units/player/") then
					kept = true
					if map[path] == nil then
						map[path] = id
						list[#list + 1] = path
					end
				end
			end
			if kept then ids[#ids + 1] = id end
		end
	end

	--[[ An empty answer is not kept. Asked once before the game's pawn
	     tables exist, a cached nothing would be the answer for the rest
	     of the session. --]]
	if #list == 0 then return map end

	MECH_PATHS, MECH_PATH_LIST = map, list
	MECH_ID_LIST, MECH_COUNT = ids, #ids
	return MECH_PATHS
end
ITBHangar.buildMechPathsForTest = buildMechPaths

--[[
	2.13.18: THE GAME IS ASKED WHICH MECH IT IS DRAWING, BECAUSE THE
	SCANNER CANNOT SEE MECHS AT ALL.

	2.13.17 found the artwork and watched it, and his 21:46 log says
	plainly that watching it is useless:

	    21:46:11  built 54 surface(s) outside the tracked set
	    21:46:11  watching 54 file(s) of artwork for 27 mech(es)
	    21:46:20  the box is unnamed and no mech artwork has been seen
	              drawn at all, of 54 file(s) watched
	    ... and the same line fourteen more times, over two minutes,
	        across two different squads

	Interface images are seen drawn every frame by the same mechanism,
	so the scanner works; it cannot see UNIT artwork. The likely reason
	is in the game's own animation data - MechUnit carries
	Height = MechColors and ANIMS.MechColors = GetMechColorsInTexture(),
	so a mech png is a strip of colour variants and what reaches the
	screen is not the file the way a button is - but the reason does not
	matter. Fifteen log lines say the answer is not there.

	What does work is the door the Mod Loader itself uses. The game asks
	each pawn for its artwork while it draws the hangar:

	    v.GetImage = function(self)
	        ... table.insert(fetchedMechs, k) ...
	    end
	    (scripts/mod_loader/modui/hangar.lua 199-207)

	That is how the loader learns which three mechs the hangar holds, so
	every mech the hangar draws announces itself by name, every frame,
	in the order it is drawn. The mod listens to the same calls. Nothing
	is measured, nothing is matched by colour, and the names are the
	game's own pawn ids.

	The wrapper is written to be invisible: it records inside a pcall
	and always returns what the function underneath returns, so a fault
	in the mod cannot stop a mech being drawn.
--]]
local function playerMechIds()
	buildMechPaths()
	if MECH_ID_LIST == nil or #MECH_ID_LIST == 0 then return nil end
	return MECH_ID_LIST
end
ITBHangar.playerMechIdsForTest = playerMechIds

--[[ What the hangar drew, by name. H.frame is this frame so far and
     H.drew is the last frame that drew anything, because the question
     is always asked between frames. The anim pair is the same for the
     artwork objects rather than the pawns. --]]
H.frame = {}
H.drew = {}
H.animFrame = {}
H.animDrew = {}

--[[
	The wrappers, and what they replaced.

	2.13.19: DECLARED BEFORE EVERYTHING THAT USES THEM.

	MINE was written below the artwork hook that reads it, so inside
	that hook the name was a nil global, indexing it threw, the pcall
	around it swallowed the error and the log said "0 piece(s) of
	artwork" with no reason given. That is the fourth time a local
	used above its own declaration has bitten in this file - announce
	and pointFor, label and mechInTravelBox, items and pointFor - and
	the first three are each written down where they happened.
--]]
local HOOKED = {}             -- mech id -> the function that was there
local ART_HOOKED = {}         -- art name -> { own = its own, or nil }
local MINE = {}               -- our wrappers, so they are never stacked

local function recordDrawnMech(id)
	if #H.frame < 24 then H.frame[#H.frame + 1] = id end
end

local function recordDrawnArt(key)
	if #H.animFrame < 32 then H.animFrame[#H.animFrame + 1] = key end
end

--[[ Called at the start of every frame while the hangar is up. --]]
local function rollFrame()
	if #H.frame > 0 then
		H.drew = H.frame
		H.frame = {}
	end
	if #H.animFrame > 0 then
		H.animDrew = H.animFrame
		H.animFrame = {}
	end
end
ITBHangar.rollFrameForTest = rollFrame

--[[
	2.13.19: THE ARTWORK OBJECTS ARE ASKED TOO, NOT ONLY THE PAWNS.

	His 22:05 log settles what the pawn calls can and cannot do:

	    22:05:21  listening to 52 mech(es) as the hangar draws them
	    22:05:31  the box is unnamed; the hangar drew PunchMech,
	              TankMech, ArtiMech
	    ... the same three, once each, in all seven frames it reported,
	        including every frame right after a press

	Three calls, never four, so the squad is named - which is what the
	Mod Loader built those calls for, and it is why the squad list and
	the Start warning work again - but the Time Traveler's box is not
	drawn by asking a pawn for its artwork.

	A pawn's answer is only the NAME of an animation ("MechPunch"); the
	artwork itself is the animation object, and animations.lua line 16
	is CreateClass(Animation), which gives every animation a GetImage
	of its own. So there is a second door at the level the box is
	actually drawn from, and the icon variant - MechPunch_ns, the
	MechIcon class a small framed box would use - is the one that would
	only ever be asked for by a box like this one.

	This listens at that door as well. Both sequences go to the log
	whether or not the box is named, so one log says which door the box
	goes through instead of another round of this.
--]]
local ART_OF = nil            -- animation name -> mech id

local function buildArtNames()
	if ART_OF ~= nil then return ART_OF end
	local ids = playerMechIds()
	if ids == nil then return nil end

	local map = {}
	for _, id in ipairs(ids) do
		local pawn = rawget(_G, id)
		local base = type(pawn) == "table" and pawn.Image or nil
		if type(base) == "string" and base ~= "" then
			for _, key in ipairs({ base, base .. "_ns" }) do
				if animationNamed(key) ~= nil then map[key] = id end
			end
		end
	end
	ART_OF = map
	return ART_OF
end
ITBHangar.buildArtNamesForTest = buildArtNames

--[[ An animation gets GetImage from its class, so ART_HOOKED remembers
     whether the object had one of its own: putting the inherited
     function onto the object would leave a copy behind that a later
     change to the class could not reach. --]]
local function hookMechArt()
	local map = buildArtNames()
	if map == nil then return 0 end

	local hooked = 0
	for key in pairs(map) do
		local anim = animationNamed(key)
		if type(anim) == "table" and not MINE[anim.GetImage] then
			local under = anim.GetImage          -- inherited or its own
			local own = rawget(anim, "GetImage") -- nil when inherited
			local wrapper = function(self, ...)
				pcall(recordDrawnArt, key)
				if under ~= nil then return under(self, ...) end
				return self.Image
			end
			MINE[wrapper] = true
			ART_HOOKED[key] = { own = own }
			anim.GetImage = wrapper
			hooked = hooked + 1
		end
	end
	return hooked
end

local function unhookMechArt()
	for key, was in pairs(ART_HOOKED) do
		local anim = animationNamed(key)
		if type(anim) == "table" and MINE[anim.GetImage] then
			anim.GetImage = was.own    -- nil puts the class's back in reach
		end
		ART_HOOKED[key] = nil
	end
	H.animFrame, H.animDrew = {}, {}
end

local function hookMechImages()
	local ids = playerMechIds()
	if ids == nil then
		LOG("ITB Hangar: no player mechs were found, so the Time "
			.. "Traveler's box cannot be named")
		return
	end

	local hooked = 0
	for _, id in ipairs(ids) do
		local pawn = rawget(_G, id)
		if type(pawn) == "table" and not MINE[pawn.GetImage] then
			local under = pawn.GetImage
			local wrapper = function(self, ...)
				pcall(recordDrawnMech, id)
				if under ~= nil then return under(self, ...) end
				return self.Image
			end
			--[[ Not stacked on a reentry: the loader restores the
			     function it captured when the hangar opened, which may
			     be one of ours, and a wrapper on a wrapper would deepen
			     every time he walks in and out. --]]
			MINE[wrapper] = true
			HOOKED[id] = under
			pawn.GetImage = wrapper
			hooked = hooked + 1
		end
	end

	local art = 0
	local oka, n = pcall(hookMechArt)
	if oka and type(n) == "number" then art = n end

	if hooked > 0 or art > 0 then
		LOGF("ITB Hangar: listening to %d mech(es) and %d piece(s) of "
			.. "their artwork as the hangar draws them", hooked, art)
	end
end
ITBHangar.hookMechImages = hookMechImages

local function unhookMechImages()
	pcall(unhookMechArt)

	for id, under in pairs(HOOKED) do
		local pawn = rawget(_G, id)
		if type(pawn) == "table" and MINE[pawn.GetImage] then
			pawn.GetImage = under
		end
		HOOKED[id] = nil
	end
	H.frame, H.drew = {}, {}
end
ITBHangar.unhookMechImages = unhookMechImages

--[[
	Which mech is in the Time Traveler's box.

	The hangar draws the squad's three mechs on the platform and one of
	those same three, again, in the box beside the pilot. So in one
	frame one name arrives more often than the others, and that name is
	the one in the box. Three drawn once each and one drawn twice is the
	shape to look for; anything else is reported as it is rather than
	guessed at, and the order is written to the log either way so the
	next log can settle what the shape really is.
--]]
local function boxFromFrame(seq)
	if type(seq) ~= "table" or #seq < 2 then return nil end

	local count, order = {}, {}
	for _, id in ipairs(seq) do
		if count[id] == nil then
			count[id] = 1
			order[#order + 1] = id
		else
			count[id] = count[id] + 1
		end
	end

	local top, topId, second = 0, nil, 0
	for _, id in ipairs(order) do
		local n = count[id]
		if n > top then
			second = top
			top, topId = n, id
		elseif n > second then
			second = n
		end
	end

	--[[ One name ahead of the rest, or nothing: every mech drawn the
	     same number of times says only that the box is drawn some other
	     way, and naming one of them would be a coin toss. --]]
	if topId ~= nil and top > second then return topId end
	return nil
end
ITBHangar.boxFromFrameForTest = boxFromFrame

local function describeFrame(seq)
	local parts = {}
	for i, id in ipairs(seq or {}) do parts[i] = tostring(id) end
	if #parts == 0 then return "nothing" end
	return table.concat(parts, ", ")
end

--[[
	Which mech the artwork calls say is in the box.

	The icon variant first. MechPunch_ns is the MechIcon the game keeps
	for drawing a mech in a small frame, and the squad panel and the
	platform do not use it, so an icon asked for while the hangar is on
	screen is the box asking.

	Failing that, the same count rule as the pawns: one name asked for
	more often than the others. And failing that, nothing - with both
	sequences in the log.
--]]
local function boxFromArt(seq)
	local map = ART_OF
	if map == nil or type(seq) ~= "table" or #seq == 0 then return nil end

	for _, key in ipairs(seq) do
		if map[key] ~= nil and key:find("_ns$") then return map[key] end
	end

	local plain = {}
	for _, key in ipairs(seq) do
		if map[key] ~= nil then plain[#plain + 1] = map[key] end
	end
	return boxFromFrame(plain)
end
ITBHangar.boxFromArtForTest = boxFromArt

local function mechInTravelBox()
	local ok, word = pcall(function()
		local id = boxFromArt(H.animDrew) or boxFromFrame(H.drew)
		if id == nil then
			LOGF("ITB Hangar: the box is unnamed; the hangar drew %s, "
				.. "and asked for the artwork %s",
				describeFrame(H.drew), describeFrame(H.animDrew))
			return nil
		end
		LOGF("ITB Hangar: the box holds %s; the hangar drew %s, and "
			.. "asked for the artwork %s", text(id) or id,
			describeFrame(H.drew), describeFrame(H.animDrew))
		return text(id) or id
	end)
	if ok then return word end
	return nil
end

--[[ Through the table: items() is written above this, and a local
     captured before its declaration is a nil global at run time. Third
     time this trap has bitten in this file's history, so it is named
     here as well as in pointFor. --]]
ITBHangar.mechInTravelBox = mechInTravelBox

--[[
	The three mechs the hangar is holding, when the Mod Loader does not
	know them.

	Its own list is filled in two places only -

	    modApi.events.onSquadSelectionWindowHidden:subscribe(populateSelectedSquad)
	    modApi.events.onCustomizeSquadWindowHidden:subscribe(populateSelectedSquad)
	    (scripts/mod_loader/modui/hangar.lua 362-363)

	- so a New Game that goes straight to the hangar leaves it empty,
	which his 21:31 and 21:46 logs both show:

	    entered; the game reports 0 selected mech(es)

	The same calls that name the box name the squad: the distinct names
	in a frame ARE the mechs the hangar is drawing. This is only used
	when the loader has nothing, so nothing that already works changes.
--]]
local function drawnMechIds()
	local seq, seen, out = H.drew, {}, {}
	for _, id in ipairs(type(seq) == "table" and seq or {}) do
		if not seen[id] then
			seen[id] = true
			out[#out + 1] = id
		end
	end
	return out
end
--[[ Public, and used from above this line through the table: the squad
     list falls back to it. --]]
ITBHangar.drawnMechIds = drawnMechIds
ITBHangar.drawnMechIdsForTest = drawnMechIds

local function colourAt(offset, onDone)
	if ITBSpeech == nil or ITBSpeech.readColours == nil then
		pcall(onDone, nil)
		return
	end

	--[[ The tooltip follows the pointer and would be read instead of
	     the picture, so the pointer waits in the empty strip between
	     Back and Start. --]]
	local px, py = ITBHangar.pointFor("park").x, ITBHangar.pointFor("park").y
	pcall(ITBSpeech.hover, px, py)

	modApi:scheduleHook(350, function()
		ITBSpeech.readColours({ { 960 + offset[1], 540 + offset[2] } },
			function(cols)
				if type(cols) ~= "table" or type(cols[1]) ~= "table" then
					pcall(onDone, nil)
					return
				end
				pcall(onDone, cols[1])
			end)
	end)
end

local function sameColour(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return nil end
	local d = 0
	for _, part in ipairs({ "avg", "peak" }) do
		local x, y = a[part], b[part]
		if type(x) ~= "table" or type(y) ~= "table" then return nil end
		for i = 1, 3 do
			d = d + math.abs((x[i] or 0) - (y[i] or 0))
		end
	end
	return d < 12, d
end
ITBHangar.sameColourForTest = sameColour

local function describeColour(c)
	if type(c) ~= "table" or type(c.avg) ~= "table" then return "?" end
	return string.format("%d,%d,%d/%d,%d,%d", c.avg[1], c.avg[2],
		c.avg[3], (c.peak or {})[1] or 0, (c.peak or {})[2] or 0,
		(c.peak or {})[3] or 0)
end

local function verify(key, point)
	local left = not sdlext.isHangar()
		or not ITBScreenText.visible("Button_Hangar_Start")

	local worked
	if key == "start" then
		-- Start opens Difficulty Setup first (0.16.0 log: the click worked
		-- but was wrongly reported, because only leaving counted).
		worked = left or ITBScreenText.visible("Toggle_NewEquipment")
	elseif key == "back" then
		worked = left
	else
		worked = windowOpen()
	end

	LOGF("ITB Hangar: %s click at render (%d,%d) of %dx%d (%s) %s",
		key, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		point.measured and "direct" or "scaled from 1920x1080",
		worked and "WORKED" or "had NO visible effect")

	if not worked then
		ITBSpeech.say("That did not seem to work. The log has the details.", false)
	end
end

--[[ So the suite can press one stop without walking the list. --]]
ITBHangar.activateForTest = function(want)
	local list = items()
	for i, it in ipairs(list) do
		if it.key == want.key then H.focus = i break end
	end
	return ITBHangar.activate()
end

function ITBHangar.activate()
	local item = items()[H.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if item == nil then return ITBHangar.move(1) end

	-- Information items: Enter repeats them.
	if item.key == nil then
		announce()
		return
	end

	--[[
		A stop whose only answer is a picture: read it, click, read it
		again. No window opens and no text changes when the Time
		Traveler's mech is swapped, so nothing else can tell him
		whether the press did anything.
	--]]
	if item.picture then
		local point = pointFor(item.key)
		colourAt(OFFSETS[item.key], function(before)
			pcall(ITBSpeech.click, point.x, point.y)
			modApi:scheduleHook(900, function()
				colourAt(OFFSETS[item.key], function(after)
					local same, distance = sameColour(before, after)
					LOGF("ITB Hangar: %s press - picture was %s, now %s "
						.. "(distance %s)", item.key,
						describeColour(before), describeColour(after),
						tostring(distance))

					--[[ The picture says whether it changed; its name
					     says what to. Either answer is the game's. --]]
					local word = mechInTravelBox()

					if same == nil and word == nil then
						ITBSpeech.say("I could not read the picture, so "
							.. "I cannot tell whether that changed.",
							false)
					elseif same == true then
						ITBSpeech.say(word ~= nil
							and ("No change. Still " .. word .. ".")
							or "No change. The starting mech is the same "
							.. "one.", false)
					else
						ITBSpeech.say(word ~= nil
							and ("Starting mech is now " .. word .. ".")
							or "The starting mech changed.", false)
					end
				end)
			end)
		end)
		return
	end

	--[[ What the hangar holds at the moment of the press, written down
	     so that a Start that does nothing can be told apart from a
	     Start that landed in the wrong place. --]]
	if item.key == "start" then
		local n, names = heldMechs()
		LOGF("ITB Hangar: pressing Start with %s mech(es): %s",
			tostring(n), names and table.concat(names, ", ") or "-")
	end

	--[[ An achievement is a picture, not a button. Two presses of one
	     in his 09:42 log clicked and reported "NO visible effect". --]]
	if item.noClick then
		announce()
		return
	end

	local point = pointFor(item.key)
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(1200, function() pcall(verify, item.key, point) end)

	--[[ A stop that reads itself reads itself again afterwards, so what
	     he hears after the press is the game's account of what is there
	     now, not the mod's idea of what the click should have done. --]]
	if item.hover and not item.picture then
		modApi:scheduleHook(1900, function() pcall(announce) end)
	end
end

-- ---------------------------------------------------------------- install

local function isActive()
	if not sdlext.isHangar() then return false end
	if ITBScreenText == nil or not ITBScreenText.visible("Button_Hangar_Start") then
		return false
	end
	-- A sub-window such as squad selection is open: not this menu. Checked
	-- by the window's own text as well, because this module's key handler
	-- runs before the squad selection one and must never take its arrows.
	if ITBScreenText.visible("Hangar_Select") or ITBScreenText.visible("Hangar_Pilot")
		or ITBScreenText.visible("Toggle_NewEquipment") then
		return false
	end
	return not windowOpen()
end

function ITBHangar.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			H.active = isActive()

			--[[ A new frame: what the last one drew is now the answer to
			     "what is on this screen", and this frame starts empty.
			     First thing in the frame, before the game draws a single
			     mech. --]]
			if H.active then pcall(rollFrame) end

			if H.active and not H.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				H.focus = 0

				--[[ From here on every mech the hangar draws says its own
				     name as it is drawn, which is the only thing on this
				     screen that knows what is in the Time Traveler's box.
				  --]]
				pcall(hookMechImages)

				--[[ How many mechs the Mod Loader will admit to. Zero on
				     a New Game that goes straight to the hangar, because
				     its list is only filled when the squad window
				     closes - the fault that made 2.13.15 silent. Logged
				     so the next log says whether the squad description
				     is reading from an empty list as well. --]]
				local held = heldMechs()
				LOGF("ITB Hangar: entered; the game reports %s selected "
					.. "mech(es)", tostring(held))
				-- Queued so the screen's own announcement comes first.
				modApi:scheduleHook(300, function()
					if H.active then
						ITBSpeech.say("Hangar, " .. squadName()
							.. ". Up and down arrows move through the options. Enter activates. "
							.. "Down arrow starts at Start.", false)
					end
				end)
			elseif H.wasActive and not H.active then
				--[[ Off this screen the wrapper is given back, so that
				     nothing of the mod stands between the game and its
				     own artwork during a mission. --]]
				pcall(unhookMechImages)
			end
			H.wasActive = H.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not H.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBHangar.move, -1)      return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBHangar.move, 1)       return true
		elseif keycode == SDLKeycodes.HOME then
			H.focus = 0
			pcall(ITBHangar.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			H.focus = 0
			pcall(ITBHangar.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBHangar.activate)      return true
		end
		return false
	end)

	LOG("ITB Hangar: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBHangar.review = {
	items = items,
	words = function(it) return it.label() end,
	mechs = function() return selectedMechIds() end,
}

return ITBHangar
