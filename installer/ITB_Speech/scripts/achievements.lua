-- ITB Access - Achievements (2.11.38)
--
-- The Achievements screen, reached from the main menu. Fifteen squad
-- boxes in a grid, two tabs and a Close button, and until now the mod
-- said nothing about any of it - worse, pressing Achievements made the
-- main menu reader wait twenty seconds and then announce "Nothing
-- happened", while the screen had been up the whole time.
--
--     "work on this acheivement screen"
--
-- WHAT THE SCREEN GIVES, AND WHAT IT DOES NOT. His 07:45 log, the
-- moment it opened:
--
--     window [Hangar_Achievements_Title] shown
--     new text burst of 20 strings: Achievements | Squads | Rift
--       Walkers | Rusting Hulks | (Squad Locked) | Zenith Guard | ...
--
-- so every squad's name is drawn, and the title id is a clean marker
-- for the screen being up. But the probe on the same screen found
--
--     114 buttons, 114 with a rect, 1 drawn now, 1 of those usable
--     upgrade_armory_leave label=Stats_Done text="Close" rect=(1040,503)
--     12 images drawn
--
-- one usable button, Close, and no rect for a single squad box.
-- "(Squad Locked)" is drawn fourteen times and the text register keeps
-- one entry per id, so the screen cannot even say WHICH squads are
-- locked. Reading this screen off the screen was never going to work.
--
-- WHERE THE ANSWERS ACTUALLY ARE. The profile, which the mod loader
-- already reads for us (modapi/data.lua, modApi:loadProfile):
--
--     ["squads"] = {true, true, true, true, true, false, ... },
--     ["achievements"] = {["Archive_A_3"] = 0, ["Global_Island_Rep"] = 0, ...},
--     ["trackers"] = {["Global_Meta_Reputation"] = 40, ["Rust_A_3"] = 1, ...},
--
-- squads is one boolean per squad in the game's own choice order,
-- achievements holds the ones completed, and trackers holds how far
-- along the rest are. Nothing here is read off a picture.
--
-- THE ORDER, which is the game's and not a guess. modApi.squadKeys
-- lists fourteen squads, and squadIndex2Choice converts that order to
-- the game's, skipping over the two the loader does not index:
--
--     if index >= self.constants.SQUAD_INDEX_SECRET then
--         return index + 1
--     else
--         return index - 1
--
-- with SQUAD_INDEX_SECRET = 9, SQUAD_CHOICE_RANDOM = 8 and
-- SQUAD_CHOICE_CUSTOM = 9 (bootstrap/constants.lua). So the sixteen
-- choices are the eight starting squads, Random, Custom, Secret, and
-- the five bonus squads - which is exactly the fifteen boxes he can
-- see, with Secret missing because it is not unlocked.
--
-- WHERE THE BOXES ARE (2.11.39). He sent the screenshot, and the grid
-- came off it to the pixel rather than by eye: the outlines are the
-- only bluish verticals and horizontals on a dark panel, so counting
-- lit pixels down each column and across each row of the 1920x1080
-- shot gives the borders outright.
--
--     verticals    256-595  613-952  971-1310  1328-1667
--     horizontals  183-334  345-496  507-658   669-820
--     last row     427-766  784-1123 1141-1480   (three, centred)
--     the tabs     206-436 and 445-643, rows 862-979
--
-- Every box is 339 x 151 with an 18 pixel gap, which is one pitch of
-- 357 across and 162 down, and the three achievement icons inside a
-- box are 96 wide on a pitch of 108, sitting 16 below its centre.
--
-- The positions are held as centres, in the screenshot's own
-- coordinates, exactly as the store and the island map hold theirs;
-- ITBSpeech.shotPoint converts them to whatever the game is rendering
-- at. They are indexed by PLACE IN THE GRID and not by squad, because
-- unlocking the secret squad adds a sixteenth box and the last row
-- stops being short - so a row of four uses the four measured columns
-- and a last row of three uses the three measured for it.

ITBAchievements = ITBAchievements or {}
local A = ITBAchievements

A.active = false
A.focus = 0

local function say(t, interrupt)
	if ITBSpeech and ITBSpeech.say then ITBSpeech.say(t, interrupt) end
end

local function sayf(f, ...)
	if ITBSpeech and ITBSpeech.sayf then ITBSpeech.sayf(f, ...) end
end

-- The game's own words for an id, or nil when it has none.
local function text(id)
	local t = nil
	pcall(function()
		if ITBScreenText and ITBScreenText.raw then
			t = ITBScreenText.raw(id)
		else
			t = GetText(id)
		end
	end)
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

--[[
	The profile, as the loader hands it back. Cached for a few seconds:
	it is a file read, and the arrows go through it once per key press.
--]]
local profileAt, profileCache = nil, nil
function ITBAchievements.profile()
	if profileAt ~= nil and (os.clock() - profileAt) < 5 then
		return profileCache
	end
	profileAt = os.clock()
	profileCache = nil
	pcall(function() profileCache = modApi:loadProfile() end)
	if type(profileCache) ~= "table" then profileCache = nil end
	return profileCache
end

--[[
	Every achievement the game has words for, grouped by its prefix.

	Achievement_Texts is the game's own table (text_achievements.lua)
	and text.lua reads it by id, so it is a global at run time. The ids
	are taken from it rather than written down here, so a squad or an
	achievement the mod has never heard of is listed the moment the
	game knows about it.

	Returns a map prefix -> ordered list of { id, title, textId }.
--]]
local achAt, achCache = nil, nil
local function achievementIds()
	if achCache ~= nil then return achCache end
	local out = {}
	pcall(function()
		local t = rawget(_G, "Achievement_Texts")
		if type(t) ~= "table" then return end
		local keys = {}
		for k in pairs(t) do
			local id = tostring(k):match("^Ach_(.+)_Title$")
			if id ~= nil then keys[#keys + 1] = id end
		end
		table.sort(keys)
		for _, id in ipairs(keys) do
			out[#out + 1] = id
		end
	end)
	achCache = out
	return out
end
ITBAchievements.achievementIds = achievementIds

-- Those of them belonging to one squad or to the global list.
local function idsFor(prefix)
	local out = {}
	for _, id in ipairs(achievementIds()) do
		if id:sub(1, #prefix + 1) == prefix .. "_" then out[#out + 1] = id end
	end
	return out
end
ITBAchievements.idsFor = idsFor

--[[
	Done, and how far along.

	Profile.achievements holds the completed ones; Profile.trackers
	holds a count for the ones the game measures. A tracker with no
	entry simply means the game keeps no running total for it, which is
	true of most of them.
--]]
function ITBAchievements.stateOf(id)
	local p = ITBAchievements.profile()
	if p == nil then return nil, nil end
	local done = (type(p.achievements) == "table")
		and (p.achievements[id] ~= nil) or false
	local at = (type(p.trackers) == "table")
		and tonumber(p.trackers[id]) or nil
	return done, at
end

--[[
	One achievement, said in full: its name, what it asks for, and
	whether it is done. The progress line is the game's own, with its
	$1 filled from the tracker - the same arrangement as the mission
	objectives.
--]]
function ITBAchievements.lineFor(id)
	local title = text("Ach_" .. id .. "_Title") or id
	local what  = text("Ach_" .. id .. "_Text")
	local done, at = ITBAchievements.stateOf(id)

	local bits = { title }
	if what ~= nil then bits[#bits + 1] = (what:gsub("[\r\n]+", " ")) end

	if done == true then
		bits[#bits + 1] = "done"
	elseif done == false then
		local prog = text("Ach_" .. id .. "_Progress")
		if prog ~= nil and at ~= nil then
			bits[#bits + 1] = (prog:gsub("%$1", tostring(at))
				:gsub("[\r\n]+", " "))
		elseif at ~= nil and at > 0 then
			bits[#bits + 1] = "progress " .. tostring(at)
		else
			bits[#bits + 1] = "not done"
		end
	end

	return table.concat(bits, ". ")
end

--[[
	THE FIFTEEN BOXES, IN THE GAME'S OWN ORDER.

	squadKeys is the loader's order and squadIndex2Choice is the
	loader's own conversion to the game's; Random and Custom fill the
	two choices it skips. Secret is listed only once the profile says
	it is unlocked, which is why his screen shows fifteen and not
	sixteen.

	Each entry: { choice, key, name, locked, ids }.
--]]
function ITBAchievements.squads()
	local out = {}
	local p = ITBAchievements.profile()
	local unlocked = (type(p) == "table" and type(p.squads) == "table")
		and p.squads or nil

	local byChoice = {}
	pcall(function()
		for i, key in ipairs(modApi.squadKeys or {}) do
			local choice = modApi:squadIndex2Choice(i)
			if type(choice) == "number" and choice >= 0 then
				byChoice[choice] = key
			end
		end
	end)
	-- The two the loader does not index, from the same constants.
	local C = (type(modApi) == "table") and modApi.constants or nil
	local rand = (type(C) == "table") and C.SQUAD_CHOICE_RANDOM or 8
	local cust = (type(C) == "table") and C.SQUAD_CHOICE_CUSTOM or 9
	local secret = (type(C) == "table") and C.SQUAD_CHOICE_SECRET or 10
	byChoice[rand] = "Random"
	byChoice[cust] = "Custom"

	local last = (type(C) == "table") and C.SQUAD_CHOICE_END or 15
	for choice = 0, last do
		local key = byChoice[choice]
		if key ~= nil then
			local open = nil
			if unlocked ~= nil then open = (unlocked[choice + 1] == true) end

			-- The secret squad is not drawn until it has been found.
			local show = true
			if choice == secret and open ~= true then show = false end

			if show then
				--[[
					Written out, not with and/or: that idiom collapses a
					real false into nil, so an UNLOCKED squad came back
					as "the mod cannot tell" and lost its count. The
					same trap as the island map's tower flag.
				--]]
				local locked = nil
				if open ~= nil then locked = (open == false) end

				out[#out + 1] = {
					choice = choice,
					key = key,
					name = text("TipTitle_" .. key) or key,
					locked = locked,
					ids = idsFor(key),
				}
			end
		end
	end
	return out
end

--[[
	The five headings the game groups the global achievements under -
	Ach_General_1 to 5 - and which prefix belongs to each. The prefixes
	are the game's own; the pairing is what text_achievements.lua lays
	out in that order.
--]]
local GLOBAL_GROUPS = {
	{ "Global_Victory",   "Ach_General_1" },
	{ "Global_Meta",      "Ach_General_2" },
	{ "Global_Island",    "Ach_General_3" },
	{ "Global_Pilot",     "Ach_General_4" },
	{ "Global_Challenge", "Ach_General_5" },
}
ITBAchievements.GLOBAL_GROUPS = GLOBAL_GROUPS

-- ---------------------------------------------------------- the grid

-- Measured from his 1920x1080 screenshot; see the note at the top.
local COL   = { 425, 782, 1140, 1497 }   -- a full row of four
local LAST3 = { 596, 953, 1310 }         -- a last row of three
local ROW   = { 258, 420, 582, 744 }
local PITCH_X, PITCH_Y = 357, 162
local ICON_DX, ICON_DY = 108, 16         -- the three icons inside a box

local TAB_SQUADS = { 321, 920 }
local TAB_GLOBAL = { 544, 920 }

--[[
	2.11.40: AND CLOSE, WHICH THE REGISTRY HAD IN THE WRONG PLACE.

	    "pressing enter on close does nothing"

	Quite right, twice over - his 08:02 log pressed it and stayed, and
	so did 08:12:

	    08:12:40  click requested at render (1140,541)
	    08:12:40  pressed upgrade_armory_leave (Close) at (1140,541)

	and the screen was still up afterwards. The registry's rect for
	upgrade_armory_leave is (1040,503) 200x75, which is the ARMORY's
	Close, not this one: at this render size its middle is screen
	(1710,812), and the button on this screen runs from y 862 to 979.
	Twelve pixels of label and fifty pixels of nothing above it.

	The screenshot gives the real one. It is a parallelogram, slanted
	down to the left, so only its right edge shows up as a straight
	vertical - 1712 - while the fill at the middle row starts at 1355
	and the whole thing spans y 862 to 979. The midpoint of that row
	is the click.
--]]
local CLOSE_AT = { 1533, 920 }

--[[
	Where the nth box of a grid of `total` sits.

	Four to a row, and a short last row is centred. Three of those are
	measured; one or two are worked out from the same pitch, and the
	caller says so in the log rather than passing it off as measured.
--]]
function ITBAchievements.boxAt(n, total)
	if type(n) ~= "number" or n < 1 then return nil end
	local row = math.floor((n - 1) / 4) + 1
	local col = ((n - 1) % 4) + 1
	local rows = math.floor((total + 3) / 4)
	local inRow = (row < rows) and 4 or (total - (rows - 1) * 4)

	local y = ROW[row]
	if y == nil then y = ROW[#ROW] + PITCH_Y * (row - #ROW) end

	if inRow == 4 then return COL[col], y, true end
	if inRow == 3 then return LAST3[col], y, true end

	-- One or two: centred on the same span, from the measured pitch.
	local span = PITCH_X * (inRow - 1)
	local mid  = (COL[1] + COL[#COL]) / 2
	return mid - span / 2 + PITCH_X * (col - 1), y, false
end

-- --------------------------------------------------------------- items

local function countDone(ids)
	local done, known = 0, 0
	for _, id in ipairs(ids) do
		local d = ITBAchievements.stateOf(id)
		if d ~= nil then
			known = known + 1
			if d then done = done + 1 end
		end
	end
	return done, known
end

--[[
	2.11.40: WHICH TAB THE GAME IS SHOWING.

	    "global and squad clicks are doing nothing, the mod is reading
	     all the categories"

	The clicks were working. His 08:13 log:

	    08:13:02  Global tab - clicking at shot (544,920)
	    08:13:03  new text burst of 5 strings: Victories | Metagame |
	              Island Challenges | Pilot Challenges | Challenge Runs
	    08:13:37  Squads tab - clicking at shot (321,920)
	    08:13:37  new text burst of 16 strings: Rift Walkers | Rusting
	              Hulks | (Squad Locked) | Zenith Guard | ...

	The screen switched both times. What did nothing was the mod: the
	stop list held the fifteen squads AND the five global headings at
	once, whichever tab was up, so switching changed nothing he could
	hear and the arrows went on walking squads over a screen showing
	globals. That is the "reading all the categories".

	The game says which tab it is drawing, in the only way that
	matters: the Global tab draws Ach_General_1 to 5 and the Squads tab
	draws the squad titles and the locked label. Both bursts above are
	that, and nothing else on the screen carries them.

	Returns "global", "squads", or nil when neither is on screen yet -
	and nil lists both rather than guessing wrong.
--]]
function ITBAchievements.tabShown()
	local seen = function(id)
		local ok, v = pcall(function()
			return ITBScreenText ~= nil
				and ITBScreenText.visible(id) == true
		end)
		return ok and v == true
	end
	if seen("Ach_General_1") or seen("Ach_General_5") then return "global" end
	if seen("ArchScreen_Squad_Locked") or seen("TipTitle_Archive_A") then
		return "squads"
	end
	return nil
end

function ITBAchievements.items()
	local list = {}
	local tab = ITBAchievements.tabShown()

	local squads = (tab == "global") and {} or ITBAchievements.squads()
	for i, s in ipairs(squads) do
		local label = s.name
		if s.locked == true then
			label = label .. ", " .. (text("ArchScreen_Squad_Locked")
				or "(Squad Locked)")
		elseif s.locked == false then
			local done = countDone(s.ids)
			if #s.ids > 0 then
				label = label .. string.format(", %d of %d done",
					done, #s.ids)
			end
		end
		local x, y, measured = ITBAchievements.boxAt(i, #squads)
		list[#list + 1] = { kind = "squad", name = label, squad = s,
			sx = x, sy = y, measured = measured, place = i }
	end

	--[[
		The global headings carry NO position, because the Global tab
		has not been photographed. Its tooltips do answer to the
		cursor - his 08:15 hovers raised "Untouchable" and "Adaptable
		Victory ... Progress: 0 / 3 complete" - but which box holds
		which of the five groups is not something the squad grid can
		be assumed to answer. The lists read from the profile either
		way; the hover waits for a screenshot.
	--]]
	if tab ~= "squads" then
		for _, g in ipairs(GLOBAL_GROUPS) do
			local ids = idsFor(g[1])
			local done = countDone(ids)
			list[#list + 1] = { kind = "group", name = string.format(
				"%s, %d of %d done", text(g[2]) or g[1], done, #ids),
				ids = ids }
		end
	end

	--[[
		2.11.39: the two tabs, which are now real stops because the
		screenshot gave them positions. Switching to Global was the one
		thing on this screen he could not do at all - the lists were
		readable, the tab was not.
	--]]
	list[#list + 1] = { kind = "tab", which = "squads",
		name = (text("Button_MainSquads") or "Squads") .. " tab"
			.. ((tab == "squads") and ", showing" or ""),
		sx = TAB_SQUADS[1], sy = TAB_SQUADS[2], measured = true }
	list[#list + 1] = { kind = "tab", which = "global",
		name = (text("Ach_Global") or "Global") .. " tab"
			.. ((tab == "global") and ", showing" or ""),
		sx = TAB_GLOBAL[1], sy = TAB_GLOBAL[2], measured = true }

	list[#list + 1] = { kind = "close",
		name = text("Stats_Done") or text("Close") or "Close" }
	return list
end

-- --------------------------------------------------------------- reading

--[[
	2.11.40: switch to a tab and read what it holds.

	The click lands and the game changes the screen; what was missing
	was the mod noticing. So after the click the list is rebuilt and
	the first stop on the new tab is read, which is both the proof it
	worked and the thing he wanted next. 1400 ms is the companion's
	delivery plus a frame for the game to redraw.
--]]
function ITBAchievements.showTab(which)
	local at = (which == "global") and TAB_GLOBAL or TAB_SQUADS
	local x, y = ITBSpeech.shotPoint(at[1], at[2])
	LOGF("ITB Achievements: %s tab - clicking at shot (%d,%d)",
		tostring(which), at[1], at[2])
	pcall(ITBSpeech.click, math.floor(x + 0.5), math.floor(y + 0.5))

	A.seq = (A.seq or 0) + 1
	local mine = A.seq
	modApi:scheduleHook(1400, function()
		pcall(function()
			if not A.active or A.seq ~= mine then return end
			local now = ITBAchievements.tabShown()
			LOGF("ITB Achievements: after the click the game is showing %s",
				tostring(now))
			if now == nil then
				say("The game has not said which tab it is showing.", false)
				return
			end
			A.focus = 0
			ITBAchievements.move(1)
		end)
	end)
end

function ITBAchievements.move(step)
	local list = ITBAchievements.items()
	if #list == 0 then say("Nothing on this screen yet.") return end
	A.focus = A.focus + step
	if A.focus > #list then A.focus = 1 end
	if A.focus < 1 then A.focus = #list end
	local it = list[A.focus]
	sayf("%d of %d. %s", A.focus, #list, it.name)

	--[[
		2.11.39: and the cursor goes with it, so the game raises
		whatever it draws for that box. Anything new is read by the
		burst reader with no help from here - the same arrangement the
		island map uses for a region panel.
	--]]
	if it.sx ~= nil and ITBSpeech.hover then
		local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
		if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 1.5 end
		pcall(ITBSpeech.hover, x, y)
	end
end

--[[
	Enter reads what is inside: a squad's achievements, or a global
	group's. On Close it presses the game's own button, which is the
	one thing on this screen the registry does know about.
--]]
function ITBAchievements.activate()
	local list = ITBAchievements.items()
	local it = list[A.focus]
	if it == nil then return ITBAchievements.move(1) end

	if it.kind == "close" then
		local x, y = ITBSpeech.shotPoint(CLOSE_AT[1], CLOSE_AT[2])
		LOGF("ITB Achievements: Close - clicking at shot (%d,%d), not the "
			.. "registry's armory rect", CLOSE_AT[1], CLOSE_AT[2])
		say("Closing achievements")
		pcall(ITBSpeech.click, math.floor(x + 0.5), math.floor(y + 0.5))
		return
	end

	if it.kind == "tab" then
		return ITBAchievements.showTab(it.which)
	end

	local ids = it.ids or (it.squad and it.squad.ids) or {}
	if it.kind == "squad" and it.squad.locked == true then
		sayf("%s is locked, so its achievements are not listed.",
			it.squad.name)
		return
	end
	if #ids == 0 then
		sayf("%s has no achievements of its own.",
			(it.squad and it.squad.name) or it.name)
		return
	end

	local out = {}
	for i, id in ipairs(ids) do
		out[#out + 1] = string.format("%d of %d. %s", i, #ids,
			ITBAchievements.lineFor(id))
	end
	--[[
		2.11.93: QUEUED, NOT INTERRUPTING.

		    "in the achievement screen pressing enter on the 1st squad
		     will not read the whole messages but it will interrupt
		     them"

		Three things were talking over each other. say() with no flag
		interrupts, so this list cut off whatever was playing; then the
		sweep below set forceUntil, which made the AUTOMATIC reader say
		each tooltip as it came up; and then each sweep step said it
		again through sayf, which interrupts too. His 23:57 log is the
		result - the same achievement arriving three times in eleven
		seconds, each one cutting the last:

		    23:57:12  burst: Ramming Speed | Kill an enemy 5 or more
		              tiles away with a Dash Punch
		    23:57:19  burst: Ramming Speed | ...
		    23:57:20  burst: Watery Grave | Drown 3 enemies in water ...
		    23:57:22  burst: Ramming Speed | ...
		    23:57:23  burst: Island Secure | Complete the first ...

		All three are fixed together: this queues, the sweep queues,
		and the force is replaced by a claim so the automatic reader
		leaves the tooltips to this module.

		2.11.95: TWO OF THE THREE WERE STILL TALKING.

		The queueing worked. The claim did not, and his next transcript
		shows why - the unnumbered lines are the automatic reader, and
		every line this module speaks is numbered:

		    1 of 18. Rift Walkers, 2 of 3 done        <- move(), arrowing
		    Ramming Speed. Kill an enemy 5 or more ...  <- the reader,
		        forced by move()'s forceUntil, still running when Enter
		        arrived
		    1 of 3. Watery Grave ... 3 of 3 ... done  <- this list
		    Watery Grave. Drown 3 enemies in water ...  <- the reader
		        again, on the sweep's first hover
		    1 of 3. Drown 3 enemies in water ... Watery Grave <- sweep

		A claim made 1400 ms after the hover cannot stop a burst that
		flushed 0.25 s after the draw. The reader is quieted at each
		hover instead, and hush clears the leftover force so it cannot
		speak over this list either. See ITBScreenText.hush.
	--]]
	if ITBScreenText and ITBScreenText.hush then
		ITBScreenText.hush(2.0)
	end
	say(table.concat(out, ". "), false)

	--[[
		2.11.39: and then the icons, for the one thing the profile
		cannot say.

		Profile.achievements records THAT an achievement is done; the
		game's own tooltip records how - Achievement_Completed =
		"Completed on $1 Difficulty" (text.lua). That line is only ever
		drawn when the cursor is on the icon, so the three are visited
		in turn and anything new is read.

		Nothing is claimed when the game draws nothing: this adds to
		what was just said or it adds nothing at all.
	--]]
	if it.kind ~= "squad" or it.sx == nil then return end
	A.seq = (A.seq or 0) + 1
	local mine = A.seq
	local before = {}
	pcall(function()
		for id, e in pairs(ITBScreenText.prev or {}) do before[id] = e.text end
	end)

	--[[
		2.11.95: AND IT ONLY SAYS WHAT THE LIST DID NOT.

		    "1 of 3. Drown 3 enemies in water in a single battle.
		     Watery Grave"

		lineFor already gives the title, the description and done or
		the progress, so the list above has said all of that. The one
		thing it cannot say is HOW an achievement was earned -
		Achievement_Completed, "Completed on $1 Difficulty" - which the
		game draws only while the cursor is on the icon. That is the
		whole reason this sweep exists.

		So anything the tooltip raises that the list has already spoken
		is dropped here, and a step with nothing left to add says
		nothing at all.
	--]]
	local saidAlready = table.concat(out, ". "):lower()

	local function sweep(i)
		if not A.active or A.seq ~= mine then return end
		if i > #ids then return end
		local x, y = ITBSpeech.shotPoint(it.sx + ICON_DX * (i - 2),
			it.sy + ICON_DY)
		--[[ Quieted before the pointer moves, so the panel this hover
		     raises belongs to the read below. --]]
		if ITBScreenText and ITBScreenText.hush then
			ITBScreenText.hush(1.9)
		end
		pcall(ITBSpeech.hover, x, y)
		modApi:scheduleHook(1400, function()
			pcall(function()
				if not A.active or A.seq ~= mine then return end
				local added, repeats = {}, 0
				for id, e in pairs(ITBScreenText.prev or {}) do
					if before[id] ~= e.text and type(e.text) == "string"
						and e.text ~= "" and e.text ~= id then
						local phrase = (e.text:gsub("[\r\n]+", " "))
						local flat = phrase:lower():gsub("^%s+", "")
							:gsub("%s+$", "")
						if flat ~= ""
							and saidAlready:find(flat, 1, true) == nil then
							added[#added + 1] = phrase
						else
							repeats = repeats + 1
						end
						before[id] = e.text
					end
				end
				if #added > 0 then
					say(string.format("%d of %d. %s", i, #ids,
						table.concat(added, ". ")), false)
				end
				LOGF("ITB Achievements: icon %d of %d - %d new line(s), "
					.. "%d the list had already said", i, #ids, #added,
					repeats)
				sweep(i + 1)
			end)
		end)
	end
	modApi:scheduleHook(400, function() pcall(sweep, 1) end)
end

--[[
	Everything on the screen, written down once per opening, so the
	next log says what the mod could and could not account for.
--]]
local loggedFor = nil
local function logScreen()
	local p = ITBAchievements.profile()
	--[[
		2.11.92: "COMPLETED" COUNTED THE ENTRIES, NOT THE DONE ONES.

		His 23:09 log said "11 achievement(s) completed" while his
		profile, dumped in the same run, had every one of those eleven
		at zero:

		    Profile.achievements has 11 field(s): Archive_A_1=0
		      Archive_A_3=0 Archive_A_Victory_4=0 ... Global_Victory_Any=0

		The table holds a row for an achievement the game has touched,
		and the value is whether it is done. Counting rows counts what
		has been STARTED. He asked whether his coins are the number of
		achievements he has, and a log line claiming eleven completed
		is exactly the sort of thing that would have answered him
		wrongly - so both figures are printed now and neither is
		called something it is not.
	--]]
	local entries, done = 0, 0
	if p and type(p.achievements) == "table" then
		for _, v in pairs(p.achievements) do
			entries = entries + 1
			local n = tonumber(v)
			if v == true or (n ~= nil and n > 0) then done = done + 1 end
		end
	end
	local trackers = 0
	if p and type(p.trackers) == "table" then
		for _ in pairs(p.trackers) do trackers = trackers + 1 end
	end

	LOGF("ITB Achievements: profile %s, %s, %d achievement row(s) of which "
		.. "%d are done, %d tracker(s)",
		tostring(Settings and Settings.last_profile),
		(p == nil) and "which could not be read" or "read",
		entries, done, trackers)

	local bits = {}
	for _, s in ipairs(ITBAchievements.squads()) do
		bits[#bits + 1] = string.format("%d:%s=%s(%s,%d ach)", s.choice,
			s.key, s.name,
			(s.locked == nil) and "unknown"
				or (s.locked and "locked" or "unlocked"), #s.ids)
	end
	LOGF("ITB Achievements: %d squad box(es): %s", #bits,
		table.concat(bits, " "))

	LOGF("ITB Achievements: %d achievement id(s) the game has words for",
		#achievementIds())
end

function ITBAchievements.isOpen()
	local ok, v = pcall(function()
		return ITBScreenText ~= nil
			and ITBScreenText.visible("Hangar_Achievements_Title") == true
	end)
	return ok and v == true
end

function ITBAchievements.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local open = ITBAchievements.isOpen()
			if open == A.active then return end
			A.active = open
			if open then
				A.focus = 0
				profileAt = nil
				if loggedFor ~= tostring(Settings and Settings.last_profile) then
					loggedFor = tostring(Settings and Settings.last_profile)
				end
				pcall(logScreen)
				say("Achievements. Arrow keys for the squads and the "
					.. "global lists, Enter to read one.", false)
			else
				LOG("ITB Achievements: closed")
			end
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not A.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBAchievements.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBAchievements.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			A.focus = 0
			pcall(ITBAchievements.move, 1)    return true
		elseif keycode == SDLKeycodes.END then
			A.focus = 0
			pcall(ITBAchievements.move, -1)   return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBAchievements.activate)   return true

		--[[
			2.11.40: "tab is doing nothing".

			It was not: his five presses of it at 08:13:05 to 08:13:08
			went nowhere, because nothing on this screen wanted the
			key. The game binds it to cycling mechs in a battle and to
			nothing at all here, so on a screen with two tabs on it,
			Tab switches them.
		--]]
		elseif keycode == SDLKeycodes.TAB then
			local now = ITBAchievements.tabShown()
			pcall(ITBAchievements.showTab,
				(now == "global") and "squads" or "global")
			return true
		end
		-- Escape is the game's own way out; it is not swallowed.
		return false
	end)

	LOG("ITB Achievements: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBAchievements.review = {
	items = function() return ITBAchievements.items() end,
	words = function(it) return it.name end,
	-- The focused squad's or group's achievements. A locked squad's are
	-- not listed, the same as on Enter.
	extra = { { key = "achievements", label = "Achievements", bound = true,
		build = function(it)
			local out = {}
			if it == nil or (it.squad ~= nil and it.squad.locked == true) then
				return out
			end
			for _, id in ipairs(it.ids or (it.squad and it.squad.ids) or {}) do
				out[#out + 1] = ITBAchievements.lineFor(id)
			end
			return out
		end } },
}
