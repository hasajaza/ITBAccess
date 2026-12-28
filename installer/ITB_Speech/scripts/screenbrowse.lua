-- ITB Access - browsing a screen's text (0.85.0)
--
-- Some screens cannot be solved by locating artwork: the mission results
-- panel, for instance, draws its CONTINUE button with no image of its own,
-- so the interface scanner finds nothing there.
--
-- Reading, though, never needed artwork. Every line the game writes passes
-- through GetText and is already captured, so the arrows can walk that list
-- on ANY screen, including ones neither of us has seen.
--
-- This is the last thing to get a key, so it only takes the arrows when no
-- other part of the mod wants them - the board, the maps, the menus and
-- dialogs all come first. It stays out of missions, where the arrows move
-- the board cursor.
--
-- Enter cannot press what it cannot locate, so on an item the mod cannot
-- place it says to use Shift F9, which clicks wherever the cursor is.

ITBScreenBrowse = {
	items = {},
	index = 0,
	takenAt = 0,
}

local B = ITBScreenBrowse

--[[
	Missions belong to the board reader - but only while the board is
	actually what is on screen. The results screen, a pod, the pause menu
	and the tips all appear during a mission, and those are exactly the
	screens this browser is for.
--]]
local function boardHasTheKeys()
	--[[
		A text field being typed into owns the whole keyboard.

		This has to be the FIRST question asked: the panel check below
		returns early, so a guard placed after it never ran and the main
		menu behind the New Profile window was still being read on every
		arrow press (1.23.0 session).
	--]]
	local np = rawget(_G, "ITBNewProfile")
	if type(np) == "table" and np.typing then return true end

	--[[
		A module that drives its own arrows owns them, in a mission or
		out of one.

		The check below returns early for every screen that is not a
		mission, so outside a mission this browser claimed the arrows
		unconditionally and never asked whether the island map, the
		world map or a menu was already handling them. It only ever
		worked by luck: those modules register their key hooks first and
		so answer first. The moment one of them is inactive for a frame,
		or its hook order changes, the browser answers instead - and the
		island map goes dead, which is what the 1.41.0 session reported:
		arrows reading "1 of 3, Inspect Board" on the mission map.

		This list is only the modules that MOVE through something with
		the arrows. The in-mission panels below are deliberately left
		out: a pod, a tip or the results screen have no navigation of
		their own and want this browser to supply it.
	--]]
	for _, name in ipairs({ "ITBIslandMap", "ITBWorldMap", "ITBMainMenu",
	                        "ITBPauseMenu", "ITBHangar", "ITBSquadSelect",
	                        "ITBPilotSelect", "ITBDifficulty", "ITBProfiles",
	                        "ITBNewProfile", "ITBOptions", "ITBMechScreen",
	                        "ITBGameOver", "ITBReward", "ITBStore",
	                        "ITBTutorialPrompt", "ITBModContent", "ITBCeo" }) do
		local m = rawget(_G, name)
		if type(m) == "table" and m.active then return true end
	end

	if ITBBoard == nil or not ITBBoard.inMission() then return false end

	for _, name in ipairs({ "ITBMissionEnd", "ITBPod", "ITBGameOver", "ITBTips",
	                        "ITBPauseMenu", "ITBMechScreen", "ITBOptions", "ITBReward",
	                        "ITBStore", "ITBNewProfile", "ITBTutorialPrompt",
	                        "ITBModContent" }) do
		local m = rawget(_G, name)
		if type(m) == "table" and m.active then return false end
	end

	-- Any panel the mod does not know is exactly what this browser is for.
	if ITBScreens and ITBScreens.panelVisible() then return false end


	local dialog = rawget(_G, "ITBDialog")
	if type(dialog) == "table" and dialog.isOpen and dialog.isOpen() then return false end

	return true
end

--[[
	Everything written on screen, in the order the game drew it.
--]]
--[[
	Strings the game leaves on screen everywhere, which are not part of
	any screen's content.

	Store_Equipped is the clearest case: "Equipped" appears in EVERY
	uiscan dump in every log of this project, on the main menu, on the
	board, in the pause menu. It belongs to the shop and the shop is not
	open. Browsing a screen and being told "Equipped" with nothing
	equipped and no shop in sight is noise, and the 1.38.0 session said
	so: "I keep getting message: equipt which it has no meaning".
--]]
local NOISE = {
	Store_Equipped = true,
}

--[[
	2.11.13: ANOTHER MOD'S DEVELOPER PANEL IS NOT THIS SCREEN.

	    "1 of 6. Inspect Board
	     2 of 6. Opens up the memory of Board for inspection"

	Two of the six lines on his tutorial popup were memedit's, the
	calibration tool that ships with the mod loader. Its strings have ids
	of their own -

	    memedit/localization/english.lua 48-50
	        ["MemInspect_Board_Title"]   = "Inspect Board",
	        ["MemInspect_Board_Tooltip"] = "Opens up the memory of Board
	                                        for inspection",

	- so they are skipped by id rather than by what they happen to say.
--]]
local NOISE_PREFIX = { "MemInspect_", "Memedit_" }

local function isNoise(id)
	if id == nil then return false end
	if NOISE[id] then return true end
	for _, p in ipairs(NOISE_PREFIX) do
		if string.sub(id, 1, #p) == p then return true end
	end
	return false
end

local function collect()
	local out = {}
	if ITBScreenText == nil or ITBScreenText.prev == nil then return out end

	for _, e in pairs(ITBScreenText.prev) do
		if type(e.text) == "string" and e.text ~= "" and e.text ~= e.id
			and not isNoise(e.id) then
			out[#out + 1] = { text = e.text:gsub("[\r\n]+", " "), order = e.order or 0,
				id = e.id, firstSeen = e.firstSeen }
		end
	end

	--[[
		Newest first.

		Everything drawn is captured, including the background: on the
		results screen the reading began with "Equipped", "Rift Walkers"
		and "Archive" - the squad and corporation behind the panel - while
		the results themselves were further down. Text that appeared
		recently is what the player just opened, so it comes first, each
		group still in the order the game drew it.
	--]]
	--[[
		Join the fragments of one label.

		The game draws a label word by word: the top bar's "POWER GRID" and
		"GRID DEFENSE" arrive as four separate strings, which the 0.84.0
		session read out as "10 of 13. POWER", "11 of 13. GRID", "12 of 13.
		GRID", "13 of 13. DEFENSE" - four items that mean nothing on their
		own. Short pieces drawn one after another are parts of the same
		label, so they are put back together.
	--]]
	-- In drawing order first, or neighbouring pieces will not be adjacent.
	table.sort(out, function(a, b) return (a.order or 0) < (b.order or 0) end)

	local function isFragment(text)
		return #text <= 14 and not text:find("[%.%?!,:]")
	end

	local joined = {}
	for _, e in ipairs(out) do
		local prev = joined[#joined]
		-- Judge the incoming piece, not the label built so far, or a label
		-- stops growing as soon as it passes the length of a fragment.
		if prev and prev.fromFragment and isFragment(e.text)
			and (e.order - prev.lastOrder) == 1 and #prev.text + #e.text < 40 then
			prev.text = prev.text .. " " .. e.text
			prev.lastOrder = e.order
		else
			joined[#joined + 1] = { text = e.text, order = e.order,
				lastOrder = e.order, id = e.id, firstSeen = e.firstSeen,
				fromFragment = isFragment(e.text) }
		end
	end
	out = joined

	local fresh, old_ = {}, {}
	local cutoff = os.clock() - 12
	for _, e in ipairs(out) do
		if (e.firstSeen or 0) >= cutoff then fresh[#fresh + 1] = e
		else old_[#old_ + 1] = e end
	end

	table.sort(fresh, function(a, b) return a.order < b.order end)
	table.sort(old_, function(a, b) return a.order < b.order end)

	local ordered = {}
	for _, e in ipairs(fresh) do ordered[#ordered + 1] = e end
	for _, e in ipairs(old_) do
		e.background = (#fresh > 0)    -- only "background" if a panel is up
		ordered[#ordered + 1] = e
	end

	--[[
		2.11.13: A TUTORIAL POPUP IS THE SCREEN WHILE IT IS UP.

		    "1 of 6. Inspect Board
		     2 of 6. Opens up the memory of Board for inspection
		     3 of 6. POWER GRID GRID DEFENSE
		     4 of 6. The Power Grid connects every corporate Island ...
		     5 of 6. Damaged Power Grid
		     6 of 6. (Click to Dismiss)"
		    "can you make arrow keys only read the message and not
		     everything?"

		Six lines, of which three are the popup and the other three are
		a status bar and another mod's panel behind it. Putting the
		newest text first was supposed to separate them and could not:
		the popup arrived in the same second as the map it opened on,
		so everything on screen was equally new.

		Nothing has to be judged by timing. The game names these lines,
		and Global.csv names all 176 of them the same way -

		    Tutorial_PowerGrid_Title  Damaged Power Grid
		    Tutorial_PowerGrid_Text   The Power Grid connects every ...
		    Tutorial_Dismiss          (Click to Dismiss)

		- so when a Tutorial_ line is on screen, the popup is up, and
		while it is up it is the only thing that can be read or pressed.
		It is also the only thing worth reading: everything else is
		behind it. Title first, then the body, then the dismiss line,
		which is the order a person wants rather than the order the game
		happened to draw them in.

		ScreenText.prev is replaced every frame with what was drawn that
		frame, so the moment the popup is dismissed its lines are gone
		and the whole screen comes back on its own.
	--]]
	local tip, dismiss = {}, nil
	for _, e in ipairs(ordered) do
		local id = tostring(e.id or "")
		if id == "Tutorial_Dismiss" then
			dismiss = e
		elseif string.sub(id, 1, 9) == "Tutorial_" then
			tip[#tip + 1] = e
		end
	end
	if #tip > 0 then
		table.sort(tip, function(a, b)
			local at = (string.match(tostring(a.id), "_Title$") ~= nil)
			local bt = (string.match(tostring(b.id), "_Title$") ~= nil)
			if at ~= bt then return at end
			return (a.order or 0) < (b.order or 0)
		end)
		if dismiss then tip[#tip + 1] = dismiss end
		for _, e in ipairs(tip) do e.background = false end
		return tip
	end

	return ordered
end

-- 2.17.0: for the Screen review buffer.
ITBScreenBrowse.collect = collect

function ITBScreenBrowse.refresh()
	B.items = collect()
	B.index = 0
end

--[[
	What identifies an entry across a re-read.
--]]
local function keyOf(e)
	if e == nil then return nil end
	return tostring(e.id or "") .. "|" .. tostring(e.text or "")
end

function ITBScreenBrowse.move(step)
	--[[
		Re-read the screen if it has been a while, so the list matches
		what is actually there now - but DO NOT lose your place.

		refresh() sets the index back to 0, and the stale check only fires
		after a five second pause. So reading quickly worked and pausing
		to think sent you back to the top: "if I stop on 3 of 13 the down
		arrow will put me again on 1 of 13, so to reach 4 of 13 I need to
		press down quickly until I reach it" (1.38.0 session).

		The entry you were on is found again in the new list and the
		index moves to it. Only if that line has genuinely gone from the
		screen do you start over.
	--]]
	if #B.items == 0 or (os.clock() - B.takenAt) > 5 then
		local want = keyOf(B.items[B.index])

		ITBScreenBrowse.refresh()
		B.takenAt = os.clock()

		if want then
			for i, e in ipairs(B.items) do
				if keyOf(e) == want then B.index = i break end
			end
		end
	end

	if #B.items == 0 then
		ITBSpeech.say("Nothing written on this screen")
		return
	end

	B.index = B.index + step
	if B.index > #B.items then B.index = 1 end
	if B.index < 1 then B.index = #B.items end

	local e = B.items[B.index]

	-- Where the panel ends and the screen behind it begins, so a jump into
	-- the status bar is not mistaken for part of the panel.
	local prefix = ""
	if e.background and (B.index == 1 or not B.items[B.index - 1].background) then
		prefix = "Background. "
	end

	ITBSpeech.sayf("%s%d of %d. %s", prefix, B.index, #B.items, e.text)
end

function ITBScreenBrowse.readAll()
	ITBScreenBrowse.refresh()
	B.takenAt = os.clock()

	if #B.items == 0 then
		ITBSpeech.say("Nothing written on this screen")
		return
	end

	local parts = {}
	for _, e in ipairs(B.items) do parts[#parts + 1] = e.text end
	ITBSpeech.sayf("%d lines. %s", #B.items, table.concat(parts, ". "))
end

function ITBScreenBrowse.activate()
	if #B.items == 0 or B.index == 0 then
		ITBSpeech.say("Move to a line first with the arrows.")
		return
	end

	-- Text has no position of its own, so anything the mod cannot locate
	-- has to be clicked by the cursor.
	ITBSpeech.sayf("%s. To press it, put the cursor on it and use Shift F9.",
		B.items[B.index].text)
end

function ITBScreenBrowse.install()
	sdlext.addPreKeyDownHook(function(keycode)
		if boardHasTheKeys() then return false end

		--[[
			Record which screen this is whenever the browser answers.

			A screen with no module of its own falls through to here, and
			until now nothing said what screen it was - the 1.41.0 session
			spent three rounds on "arrows do not move between missions"
			with no line in the log naming the state. Once per state is
			enough to be useful without filling the log.
		--]]
		local okS, st = pcall(function() return modApi:getGameState() end)
		st = okS and tostring(st) or "unknown"
		if B.saidState ~= st then
			B.saidState = st
			local mission = "no"
			pcall(function()
				if GetCurrentMission and GetCurrentMission() ~= nil then mission = "yes" end
			end)
			LOGF("ITB ScreenBrowse: no module owns this screen - game state %s, "
				.. "mission object %s", st, mission)
		end

		if keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBScreenBrowse.move, 1)     return true
		elseif keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBScreenBrowse.move, -1)    return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			--[[
				Enter is spoken about but never taken.

				This browser cannot press anything - it only reads - and a
				screen it reads may well want Enter itself: the New Profile
				screen takes a typed name and Enter accepts it. Swallowing
				the key would make that screen impossible to finish.
			--]]
			if B.index > 0 then pcall(ITBScreenBrowse.activate) end
			return false
		end
		return false
	end)

	LOG("ITB ScreenBrowse: installed")
end

return ITBScreenBrowse
