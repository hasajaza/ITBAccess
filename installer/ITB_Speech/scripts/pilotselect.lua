-- ITB Access - pilot selection window (0.18.0)
--
-- Opened by "Change Time Traveler" in the hangar (window id Hangar_Pilot).
-- A "Last Pilot" box and a grid of 20 portraits, nearly all locked at the
-- start. Portraits carry no names on screen.
--
-- Why pilots are not named by position: the game's PilotList holds 17
-- pilots (13 in pilots.lua plus 4 in advanced/ae_pilots.lua), but this
-- screen shows 20, and the mod loader can reorder the list
-- (modui/pilot_arrange.lua). So, as on the squad screen, each portrait is
-- HOVERED and the game's own tooltip identifies it. Whether the game draws
-- tooltips for locked pilots is NOT YET KNOWN; the log will show it.
--
-- Geometry, measured on a 1920 x 1080 screenshot (frame lines):
--   columns centred at x 378, 610, 843, 1075, 1308, 1540
--   rows centred at y 245, 478, 710, 943
--   row 1: the Last Pilot box (centre 494, 245), then columns 3 to 6
--   rows 2 and 3: all six columns; row 4: columns 1 to 4
--   outside the window: (1800, 540) is plain background
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBPilotSelect = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local P = ITBPilotSelect

local COLS = { 378, 610, 843, 1075, 1308, 1540 }
local ROWS = { 245, 478, 710, 943 }

local function items()
	local list = {
		{ kind = "last", name = "Last pilot box", sx = 494, sy = 245 },
	}

	local layout = {
		{ row = 1, cols = { 3, 4, 5, 6 } },
		{ row = 2, cols = { 1, 2, 3, 4, 5, 6 } },
		{ row = 3, cols = { 1, 2, 3, 4, 5, 6 } },
		{ row = 4, cols = { 1, 2, 3, 4 } },
	}

	local n = 0
	for _, r in ipairs(layout) do
		for _, c in ipairs(r.cols) do
			n = n + 1
			list[#list + 1] = {
				kind = "pilot",
				name = string.format("Pilot %d of 20", n),
				sx = COLS[c], sy = ROWS[r.row],
			}
		end
	end

	-- Outside the window. The mod loader's confirm handling treats a click
	-- outside a box as dismissing it; NOT YET VERIFIED for this window.
	list[#list + 1] = { kind = "close", name = "Close, back to the hangar", sx = 1800, sy = 540 }
	return list
end

local function windowVisible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Hangar_Pilot")
end

--[[
	2.11.97: WHICH PILOT, NOT WHICH BOX.

	    "where is gana who I am using between the 20 pilots? I can't
	     find him"

	She is in the game, and the game's own files say where: text_pawns.lua
	line 8 is Pilot_Warrior_Name = "Gana", and CreatePilot adds a pilot to
	PilotList unless its Rarity is 0 (pilots.lua:71-73). Her definition
	carries no Rarity at all, so she is in the list - fourth, after Ralph
	Karlsson, Camila Vera and Lily Reed.

	What was missing is the mod saying so. This screen had no read of its
	own: focusItem said "Pilot 5 of 20", hovered, and left whatever the
	game drew to the automatic reader. His 09:40 log is what that sounds
	like - seven boxes arrowed through, three named:

	    Gain +2 bonus XP per kill. | Ralph Karlsson
	    Requires 1 power | Special          <- no name at all
	    Requires 1 power | Special          <- nor here
	    Gain 1 extra 'Reset Turn' every mission. | Isaac Jones | Special
	    Mech can act twice if it does not move. | Silica | ...  (x3)

	Ralph Karlsson is first in PilotList, Isaac Jones sixth, Silica ninth.
	Nothing between them was named, and Gana's own words - "Deploy
	anywhere on the map, damaging adjacent enemies.", which the hangar
	draws for her in the same log - never appeared once.

	The reason is the one the squad screen had before 2.11.89: a burst
	only carries text the game was NOT drawing on the previous frame, so
	a box whose tooltip repeats the box before it, or whose panel the game
	leaves standing, produces nothing and is passed in silence.

	So this takes the squadselect route, which his logs have now proven
	twice over: write down what is on screen BEFORE the pointer moves,
	quiet the automatic reader, hover, and read what is new. The game
	names the pilot and the mod says it.
--]]
local PILOT_NAMES = nil

--[[
	The game's own list, read live. Not a table of names kept here: the
	loader can reorder it (modui/pilot_arrange.lua), so a copy would go
	wrong exactly when it mattered.
--]]
local function roster()
	local list = rawget(_G, "PilotList")
	if type(list) ~= "table" then return nil end

	local out = {}
	for i, id in ipairs(list) do
		local name = nil
		if ITBScreenText and ITBScreenText.raw then
			local p = rawget(_G, id)
			local key = (type(p) == "table" and type(p.Name) == "string")
				and p.Name or (tostring(id) .. "_Name")
			local ok, t = pcall(ITBScreenText.raw, key)
			if ok and type(t) == "string" and t ~= "" and t ~= key then
				name = t
			end
		end
		out[i] = { id = id, name = name }
	end
	return out
end

local loggedRoster = false
local function logRosterOnce()
	if loggedRoster then return end
	loggedRoster = true

	local list = roster()
	if list == nil then
		LOGF("ITB PilotSelect: the game has no PilotList, so no box can be "
			.. "named from the order")
		return
	end

	local rows = {}
	for i, e in ipairs(list) do
		rows[#rows + 1] = string.format("%d:%s=%s", i, e.id,
			tostring(e.name))
	end
	LOGF("ITB PilotSelect: the game's PilotList has %d pilot(s) for %d box"
		.. "(es): %s", #list, 20, table.concat(rows, " "))

	-- Whatever the profile keeps about pilots, for the next log to settle.
	local prof = rawget(_G, "Profile")
	if type(prof) == "table" then
		for _, field in ipairs({ "pilots", "pilot", "last_pilot" }) do
			local v = prof[field]
			if type(v) == "table" then
				local kv = {}
				for k, item in pairs(v) do
					kv[#kv + 1] = tostring(k) .. "=" .. tostring(item)
				end
				table.sort(kv)
				LOGF("ITB PilotSelect: Profile.%s has %d field(s): %s",
					field, #kv, table.concat(kv, " "))
			elseif v ~= nil then
				LOGF("ITB PilotSelect: Profile.%s = %s", field, tostring(v))
			end
		end
	end
end

--[[
	Every pilot name the game has words for, so a drawn panel can be
	matched to a pilot by what the game itself called it rather than by
	where the cursor was.
--]]
local function nameTable()
	if PILOT_NAMES ~= nil then return PILOT_NAMES end
	local list = roster()
	if list == nil then return nil end
	PILOT_NAMES = {}
	for i, e in ipairs(list) do
		if e.name ~= nil then
			PILOT_NAMES[#PILOT_NAMES + 1] = { name = e.name, index = i,
				id = e.id }
		end
	end
	return PILOT_NAMES
end

--[[
	Who the Last Traveler is, from the game's own record of him.

	Profile.pilot is the pilot being flown, and his 09:56 log dumps it:

	    Profile.pilot has 13 field(s): exp=50 final=1 id=Pilot_Warrior
	    last_end=1 level=2 name=Gana name_id=Pilot_Warrior_Name ...

	So the box he could not find was never one of the twenty. It is the
	Last Traveler box in the corner, and the game says it is Gana.
--]]
local function lastTraveler()
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" or type(prof.pilot) ~= "table" then
		return nil
	end
	local p = prof.pilot
	if type(p.name) == "string" and p.name ~= "" then return p.name end
	if type(p.name_id) == "string" and ITBScreenText
		and ITBScreenText.raw then
		local ok, t = pcall(ITBScreenText.raw, p.name_id)
		if ok and type(t) == "string" and t ~= "" and t ~= p.name_id then
			return t
		end
	end
	return nil
end

--[[
	Which pilots are his, from Profile.pilots - the game's own list of
	the ones it has unlocked. His log: "1=Pilot_Original 2=Pilot_Warrior
	3=Pilot_Medic 4=Pilot_Miner", which is four, and four is what the
	screen draws a face for. Said when the screen opens, so he knows
	which names are there to be found instead of arrowing twenty boxes
	to discover it.
--]]
local function unlockedNames()
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" or type(prof.pilots) ~= "table" then
		return nil
	end

	local out = {}
	for _, id in pairs(prof.pilots) do
		if type(id) == "string" then
			local name = nil
			if ITBScreenText and ITBScreenText.raw then
				local p = rawget(_G, id)
				local key = (type(p) == "table" and type(p.Name) == "string")
					and p.Name or (id .. "_Name")
				local ok, t = pcall(ITBScreenText.raw, key)
				if ok and type(t) == "string" and t ~= "" and t ~= key then
					name = t
				end
			end
			out[#out + 1] = name or id
		end
	end
	table.sort(out)
	if #out == 0 then return nil end
	return out
end

--[[
	Read the panel this hover raised. The same shape as squadselect's
	slotTooltip, for the same reason.
--]]
local function boxTooltip(it, before, mine, index)
	if P.focus ~= mine then return end
	if ITBScreenText == nil or type(ITBScreenText.prev) ~= "table" then
		return
	end

	local fresh = {}
	for id, e in pairs(ITBScreenText.prev) do
		if type(e) == "table" and type(e.text) == "string"
			and e.text ~= "" and e.text ~= id
			and before[id] ~= e.text then
			fresh[#fresh + 1] = { text = e.text,
				order = tonumber(e.order) or 0 }
		end
	end

	table.sort(fresh, function(a, b) return a.order < b.order end)
	local parts = {}
	for _, e in ipairs(fresh) do parts[#parts + 1] = e.text end
	local drawn = table.concat(parts, " ")

	--[[
		Who the game named, if it named anyone. A locked pilot gets the
		skill badge and no name - his log shows "Requires 1 power |
		Special" on its own - so a name on screen is the game saying
		this one is his.
	--]]
	local named, atIndex = nil, nil
	for _, e in ipairs(nameTable() or {}) do
		if drawn:find(e.name, 1, true) ~= nil then
			named, atIndex = e.name, e.index
			break
		end
	end

	local byOrder = nil
	local list = roster()
	if list ~= nil and index ~= nil and list[index] ~= nil then
		byOrder = list[index].name
	end

	--[[
		2.11.98: AND THE ORDER STOPS NAMING ANYTHING.

		2.11.97 named a box the game had not named from its position in
		PilotList. His 09:56 log says plainly that the position is not
		the box:

		    Pilot 7 of 20 ... named Isaac Jones (list position 6), the
		        order here says Henry Kwan
		    Pilot 11 of 20 ... named Silica (list position 9), the order
		        here says Abe Isamu

		Isaac Jones is sixth in the list and the game drew him on box
		SEVEN; Silica is ninth and the game drew her on box ELEVEN. Not
		even a constant offset. So every "Locked" name that came out of
		the order was invented, and his JAWS transcript shows what that
		sounds like - the same pilot twice, once wrong:

		    Pilot 6 of 20 / Isaac Jones. Locked
		    Pilot 7 of 20 / Isaac Jones. Gain 1 extra 'Reset Turn' ...
		        Unlocked

		A name the game did not draw is a guess, and a guess here is
		worse than silence. The order is logged and never spoken.

		The Last Traveler is the exception, and not a guess: the game
		keeps that pilot in Profile.pilot, and his log dumps it -
		"id=Pilot_Warrior name=Gana name_id=Pilot_Warrior_Name level=2".
		That is the game saying who it is, so it is said, and that box
		is never called locked - it holds the pilot he is flying.
	--]]
	local said = {}
	if it.kind == "last" then
		local who = lastTraveler()
		if who ~= nil then
			said[#said + 1] = who .. ", your Last Traveler"
		else
			said[#said + 1] = "Last Traveler"
		end
		for _, e in ipairs(fresh) do said[#said + 1] = e.text end
	elseif named ~= nil then
		said[#said + 1] = named
		for _, e in ipairs(fresh) do
			if e.text:find(named, 1, true) == nil then
				said[#said + 1] = e.text
			end
		end
		said[#said + 1] = "Unlocked"
	elseif #parts > 0 then
		for _, e in ipairs(fresh) do said[#said + 1] = e.text end
		said[#said + 1] = "Locked"
	else
		said[#said + 1] = "Locked"
	end

	LOGF("ITB PilotSelect: %s - the game drew %s; named %s (list position "
		.. "%s); the order here would have said %s, which is not spoken",
		it.name, (drawn ~= "" and drawn or "nothing"), tostring(named),
		tostring(atIndex), tostring(byOrder))

	ITBSpeech.say(table.concat(said, ". "), false)
end

--[[ So the suite can replay a box from his log through the real decision
     rather than a copy of it. --]]
ITBPilotSelect.boxTooltipForTest = function(it, before, mine, index)
	return boxTooltip(it, before, mine, index)
end

local function focusItem()
	local list = items()
	if P.focus > #list then P.focus = 1 end
	local it = list[P.focus]

	ITBSpeech.say(it.name)

	if it.kind ~= "close" then
		local before = {}
		if ITBScreenText and type(ITBScreenText.prev) == "table" then
			for id, e in pairs(ITBScreenText.prev) do
				if type(e) == "table" then before[id] = e.text end
			end
		end

		--[[ Quieted before the pointer moves: the panel this press is
		     about to raise belongs to boxTooltip. See
		     ITBScreenText.hush. --]]
		if ITBScreenText and ITBScreenText.hush then
			ITBScreenText.hush(1.2)
		end

		local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
		ITBSpeech.hover(x, y)

		local mine = P.focus
		local index = (it.kind == "pilot") and (P.focus - 1) or nil
		modApi:scheduleHook(500, function()
			pcall(boxTooltip, it, before, mine, index)
		end)
	end
end

function ITBPilotSelect.move(step)
	local n = #items()
	P.focus = P.focus + step
	if P.focus > n then P.focus = 1 end
	if P.focus < 1 then P.focus = n end
	focusItem()
end

local function verify(it, point)
	local open = windowVisible()
	LOGF("ITB PilotSelect: %s click at render (%d,%d) of %dx%d -> %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		open and "window still open" or "window CLOSED")

	if open then
		if it.kind == "pilot" then
			ITBSpeech.say("Still on pilot selection. That pilot may be locked.", false)
		elseif it.kind == "close" then
			ITBSpeech.say("The window did not close. Try Escape.", false)
		end
	end
end

function ITBPilotSelect.activate()
	local it = items()[P.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBPilotSelect.move(1) end

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }

	if it.kind == "pilot" then ITBSpeech.say("Selecting") end
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(900, function() pcall(verify, it, point) end)
end

function ITBPilotSelect.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			P.active = windowVisible()
			if P.active and not P.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				loggedRoster = false
				PILOT_NAMES = nil
				pcall(logRosterOnce)

				P.focus = 0
				modApi:scheduleHook(400, function()
					if P.active then
						--[[ Who is actually here, from Profile.pilots and
						     Profile.pilot. A locked box is never named, so
						     this is how he knows what to look for. --]]
						local mine = unlockedNames()
						local who = lastTraveler()
						local head = "Pilot selection. "
						if who ~= nil then
							head = head .. "Your Last Traveler is " .. who
								.. ", in the box on its own. "
						end
						if mine ~= nil then
							head = head .. string.format(
								"%d pilot%s unlocked: %s. ", #mine,
								#mine == 1 and "" or "s",
								table.concat(mine, ", "))
						end
						ITBSpeech.say(head
							.. "Arrows move through the pilots; "
							.. "each one's details are read as you reach it. "
							.. "A box the game does not name is locked. "
							.. "Enter selects. Close is one Up arrow away.",
							false)
					end
				end)
			end
			P.wasActive = P.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not P.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBPilotSelect.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBPilotSelect.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			P.focus = 0
			pcall(ITBPilotSelect.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			P.focus = 0
			pcall(ITBPilotSelect.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBPilotSelect.activate)   return true
		end
		-- Escape is left to the game.
		return false
	end)

	LOG("ITB PilotSelect: installed")
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the pilot window", function() return items() end, "centre",
		{
		  active = function() return ITBPilotSelect.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBPilotSelect.review = {
	items = items,      -- "Pilot 7 of 20" twenty times over is no list
	extra = { { key = "pilots", label = "Unlocked pilots", build = function()
		local out = {}
		local prof = rawget(_G, "Profile")
		if type(prof) ~= "table" or type(prof.pilots) ~= "table" then
			return out
		end
		local function words(id)
			local ok, t = pcall(ITBScreenText.raw, id)
			if ok and type(t) == "string" and t ~= "" and t ~= id then
				return (t:gsub("[\r\n]+", " "))
			end
		end
		for _, id in pairs(prof.pilots) do
			if type(id) == "string" then
				local def = rawget(_G, id)
				def = type(def) == "table" and def or {}
				local bits = { words(def.Name or "") or words(id .. "_Name") or id }
				if type(def.Skill) == "string" and def.Skill ~= "" then
					bits[#bits + 1] = words("Pilot_" .. def.Skill .. "_Title")
					bits[#bits + 1] = words("Pilot_" .. def.Skill .. "_Text")
				end
				out[#out + 1] = table.concat(bits, ". ")
			end
		end
		table.sort(out)
		return out
	end } },
}

return ITBPilotSelect
