-- ITB Access - the Island Unlocked panel (1.80.0)
--
-- Leaving a secured island puts a panel over the world map:
--
--   Island Unlocked!
--   ONE Island   Secured
--   TWO Islands  Unavailable
--   THREE Islands
--   By completing ONE Island you've unlocked ... In future games, you
--   will be able to visit unlocked Islands in any order.
--   R.S.T. Corporation
--   [ CONTINUE ]
--
-- It is modal, and nothing behind it can be used until CONTINUE is
-- pressed. A session proved that the hard way: the panel went up at
-- 13:52:11, the world map took the keys two seconds later, and three
-- presses of Enter on an island produced
-- "click at render (417,427), state Map -> Map" - the click landing
-- exactly where it was aimed and the game ignoring it, three times, with
-- no way forward.
--
-- WHERE THE BUTTON IS. Not known, and not guessed. The game's own
-- images.lua builds it as Buttons["victory_done"] with the rectangle
-- Rect2D(Point(0,0), Point(245,49)) and lets the C++ side place it, so
-- the registry reports (0,0) and the probe agrees: "victory_done
-- label=Button_Victory_Done text=CONTINUE rect=(0,0) 245x49". The panel
-- is laid out nowhere in Lua.
--
-- So the known positions are tried in turn and the sweep stops the moment
-- the panel goes, which is the same answer this mod already gives for the
-- mission results screen. It is safe here precisely because the panel is
-- modal: a click that misses lands on a world map that is not listening,
-- which is what those three Enters already demonstrated. The position
-- that worked is written to the log, so it can be pinned down.

ITBIslandUnlock = {
	active    = false,
	wasActive = false,
}

local U = ITBIslandUnlock

--[[
	Is the panel up?

	Live, with no stickiness needed. Unlike the mech screen and the shop,
	this panel asks for its strings every frame: a scan taken a full
	minute after it appeared still found Island_UnlockedTitle and
	Button_Victory_Done among the text drawn on the last frame.
--]]
local function visible()
	if ITBScreenText == nil then return false end
	return ITBScreenText.visible("Island_UnlockedTitle")
		or ITBScreenText.visible("Island_Text")
end

local function text(id)
	if ITBScreenText and ITBScreenText.raw then
		local t = ITBScreenText.raw(id)
		if type(t) == "string" and t ~= "" and t ~= id then return t end
	end
	return nil
end

--[[
	Everything the panel says, in the order it is laid out.

	The island rows carry their own state - Secured, Unavailable - and the
	game draws them against the island names, so the names are given first
	and the states after them rather than pretending to pair them up.
--]]
local function spoken()
	local bits = {}
	bits[#bits + 1] = text("Island_UnlockedTitle") or "Island unlocked"

	local body = text("Island_Text")
	if body then bits[#bits + 1] = (body:gsub("[\r\n]+", " "):gsub("%s+", " ")) end

	return table.concat(bits, ". ")
end

--[[
	Candidate positions for CONTINUE, on a 1920 x 1080 screen.

	The panel is centred, so the middle column is tried from the bottom of
	a tall box upwards, and the mission results position last in case the
	same layout is reused there.
--]]
local CANDIDATES = {
	{ 960, 860 }, { 960, 900 }, { 960, 820 }, { 960, 940 },
	{ 960, 780 }, { 960, 980 }, { 960, 740 }, { 960, 700 },
	{ 1497, 990 },
}

local function tryCandidate(i)
	if not visible() then
		if i > 1 then
			local hit = CANDIDATES[i - 1]
			LOGF("ITB IslandUnlock: the panel went after the click at screenshot "
				.. "(%d,%d) - attempt %d", hit[1], hit[2], i - 1)
			ITBSpeech.say("Continuing.", false)
		end
		return
	end

	if i > #CANDIDATES then
		LOG("ITB IslandUnlock: every known Continue position missed")
		ITBSpeech.say("I cannot find the Continue button on this panel. Put the "
			.. "cursor on it and press Shift F9, or press F9 for a screenshot.", false)
		return
	end

	local p = CANDIDATES[i]
	local x, y = ITBSpeech.shotPoint(p[1], p[2])
	ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))
	LOGF("ITB IslandUnlock: CONTINUE attempt %d at screenshot (%d,%d)", i, p[1], p[2])

	modApi:scheduleHook(800, function() pcall(tryCandidate, i + 1) end)
end

function ITBIslandUnlock.pressContinue()
	ITBSpeech.say("Continuing")
	tryCandidate(1)
end

function ITBIslandUnlock.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			U.active = visible()
			if U.active and not U.wasActive then
				LOG("ITB IslandUnlock: the island unlocked panel is up")
				modApi:scheduleHook(900, function()
					if U.active then
						ITBSpeech.sayf("%s. Press Enter to continue.", spoken())
					end
				end)
			elseif U.wasActive and not U.active then
				LOG("ITB IslandUnlock: the island unlocked panel has gone")
			end
			U.wasActive = U.active
		end)
	end)

	--[[
		The panel is modal, so it takes the keys while it is up.

		This module is loaded before the world map on purpose. The world
		map owns the keys in this game state and answers Enter by clicking
		an island, which is precisely the press that did nothing three
		times over while this panel was in the way.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if not U.active then return false end

		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2
			or keycode == SDLKeycodes.SPACE or keycode == SDLKeycodes.ESCAPE then
			pcall(ITBIslandUnlock.pressContinue)
			return true
		end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_DOWN
			or keycode == SDLKeycodes.ARROW_LEFT or keycode == SDLKeycodes.ARROW_RIGHT then
			ITBSpeech.sayf("%s. Press Enter to continue.", spoken())
			return true
		end
		return false
	end)

	LOG("ITB IslandUnlock: installed")
end

return ITBIslandUnlock
