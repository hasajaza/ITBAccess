-- ITB Access - mission results screen (0.47.0)
--
-- The screen after a won mission (Victory_Title "Region Secured",
-- Button_Victory_Done "CONTINUE", text.lua lines 601 and 905): the bonus
-- objectives achieved, the XP each pilot gained, civilians protected, and
-- the CEO's closing line.
--
-- Most of it already reaches the player: the text arrives through GetText
-- and the screen text module reads each burst as it appears, and the CEO's
-- line is spoken by the ceo module ("Vek are not easily defeated..." in the
-- 0.24.0 log). What was missing was a way to LEAVE the screen.
--
-- CONTINUE moves: the panel grows with the number of bonus objectives, so
-- the button sat at y 935 with two objectives and y 990 with three (both
-- measured on 1920 x 1080 screenshots, frame x 1332-1663). A single fixed
-- position missed, as the 0.46.0 log shows.
--
-- So the known positions are tried in turn, stopping as soon as the screen
-- closes, and the one that worked is logged.

ITBMissionEnd = {
	active        = false,
	wasActive     = false,
	standingAside = false,
}

local E = ITBMissionEnd

local function visible()
	if ITBScreenText == nil then return false end

	--[[
		A pilot's promotion opens over this screen, with its own Understood
		button. Keeping the keys here meant Enter went to this screen's
		Continue sweep and the promotion could not be dismissed at all
		(0.97.0 session). Whatever is in front wins.
	--]]
	if ITBScreenText.visible("Button_Pilot_News_Done")
		or ITBScreenText.visible("PilotNews_Promoted") then
		return false
	end

	--[[
		1.71.0, and the same lesson a second time.

		The shop's CONTINUE is not a button like this screen's CONTINUE -
		it IS this screen's button. The game has exactly one of them,
		Buttons["victory_done"] with the label Button_Victory_Done, and it
		draws it again at the bottom of the shop. So the moment the shop
		opened, this module believed the mission results were on screen and
		took the Enter key, which it owns and this module installs first.

		The log caught it in one line. A player pressed Enter on a weapon
		he meant to buy and got "ITB MissionEnd: CONTINUE attempt 1 at
		render (998,661)" - a click 1497 pixels across the screen, square on
		the shop's own CONTINUE - and found himself back on the island map
		with his reputation unspent and nothing to show for it.

		The shop owns its screen, so the shop owns the key. Two tests, and
		each covers the other's blind spot. The store module remembers that
		the shop is open long after its titles stop being drawn - but it
		learns it in its own frame hook, which is installed later than this
		one and therefore runs after it, so on the very frame the shop
		opens its flag is still false. The titles are drawn on exactly that
		frame. Together they leave no gap, which a test of the two modules
		side by side showed was not true of either alone.
	--]]
	--[[
		1.80.0: and for the Island Unlocked panel, for the same reason.

		That panel carries a CONTINUE too, and it is the same button -
		Button_Victory_Done, the only one in the game - so without this
		test the mission results module would sweep its own positions
		across a panel that is nowhere near them.
	--]]
	if ITBScreenText.visible("Island_UnlockedTitle")
		or ITBScreenText.visible("Island_Text")
		or (ITBIslandUnlock ~= nil and ITBIslandUnlock.active) then
		return false
	end

	local shopOpening = ITBScreenText.visible("Store_BuyTitle")
		or ITBScreenText.visible("Store_SellTitle")
		or ITBScreenText.visible("Store_Purchase")

	if shopOpening or (ITBStore ~= nil and ITBStore.active) then
		if not E.standingAside then
			E.standingAside = true
			LOG("ITB MissionEnd: the shop is open, standing aside - its CONTINUE "
				.. "is this screen's button")
		end
		return false
	end
	E.standingAside = false

	--[[
		2.11.49: THE HEAD OFFICE IS NOT A WON MISSION.

		    "there are still 2 messages that I don't understand:
		     region is secured, and oldest message"

		2.11.48 wrote the walkable window into the log and his 10:45
		session named the stray line at once:

		    10:45:20  burst: Archive, Inc. | Archive, Inc. Head Office
		    10:45:21  burst: CONTINUE
		    10:45:30  4 message(s) to walk on this screen: Region
		              secured. Press Enter to continue. F8 repeats the
		              last part, Shift F8 the whole screen. | CONTINUE
		              | Dewey Alms says: Civilizations of the past ...

		It is this module's sentence, spoken on the head office screen
		of a game that had been running for five minutes and had won
		nothing. The office shows CONTINUE and so does the results
		screen, and something fetched a title this module watches for.

		I have not proved WHICH of the two ids did it - raw() mutes
		recording, so the mod's own Victory_Title lookup in
		regionLabel is not the culprit - so the ids are written down
		when this fires, and the next log will say. Meanwhile the one
		collision the log does prove is refused: the head office is in
		front, and a region cannot be secured from it.
	--]]
	if ITBCeo ~= nil and ITBCeo.active then
		if not E.saidOffice then
			E.saidOffice = true
			LOG("ITB MissionEnd: a results title is showing while the head "
				.. "office is in front - the office wins, no announcement")
		end
		return false
	end
	E.saidOffice = false

	local byTitle = ITBScreenText.visible("Victory_Title")
	local byButton = ITBScreenText.visible("Button_Victory_Done")
	if (byTitle or byButton) and not E.wasActive then
		LOGF("ITB MissionEnd: results screen seen - Victory_Title %s, "
			.. "Button_Victory_Done %s", tostring(byTitle), tostring(byButton))
	end
	return byTitle or byButton
end

-- The button's height depends on how tall the panel is, so the whole strip
-- it can occupy is swept, measured positions first. Shift F9 clicks the
-- pointer's own position if even this misses.
local CANDIDATES = { 990, 935, 1015, 960, 1045, 910, 880, 1070 }

local function tryCandidate(i)
	if not visible() then
		LOGF("ITB MissionEnd: screen closed after %d attempt%s", i - 1,
			(i - 1) == 1 and "" or "s")
		return
	end

	if i > #CANDIDATES then
		ITBSpeech.say("Cannot find the Continue button. Put the cursor on it and press "
			.. "Shift F9, or press F9 for a screenshot.", false)
		LOG("ITB MissionEnd: every known Continue position missed")
		return
	end

	local x, y = ITBSpeech.shotPoint(1497, CANDIDATES[i])
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	ITBSpeech.click(point.x, point.y)
	LOGF("ITB MissionEnd: CONTINUE attempt %d at render (%d,%d), screenshot y %d",
		i, point.x, point.y, CANDIDATES[i])

	modApi:scheduleHook(700, function() pcall(tryCandidate, i + 1) end)
end

function ITBMissionEnd.pressContinue()
	ITBSpeech.say("Continuing")
	tryCandidate(1)
end

function ITBMissionEnd.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			E.active = visible()
			if E.active and not E.wasActive then
				-- Queued behind the screen's own text, which is read as it
				-- appears, and behind the CEO's closing line.
				modApi:scheduleHook(1500, function()
					if E.active then
						ITBSpeech.say("Region secured. Press Enter to continue. "
							.. "F8 repeats the last part, Shift F8 the whole screen.", false)
					end
				end)
			end
			E.wasActive = E.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not E.active then return false end
		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBMissionEnd.pressContinue)
			return true
		end
		return false
	end)

	LOG("ITB MissionEnd: installed")
end

return ITBMissionEnd
