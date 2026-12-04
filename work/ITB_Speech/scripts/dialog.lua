-- ITB Access - dialogs (0.68.0)
--
-- 0.13.0 tried to CLICK dialog buttons, locating the dialog through the
-- shadow the game draws around it (onWindowVisible). The log proved that
-- wrong twice over:
--   * that shadow is also drawn around TOOLTIPS - the "dialog" it found was
--     a 221 x 60 box, and it flickered open and shut 523 times in nine
--     seconds, so the arrow keys were only captured half the time
--   * no click was needed: the end turn dialog closed and the enemy turn
--     began straight after Enter reached the GAME. The game accepts Enter
--     as Yes by itself
--
-- 0.13.2: the 0.13.1 log showed Escape does NOT answer No - it opened the
-- game menu on top, leaving the end turn dialog open underneath. So
-- Escape and N now mean No, and are handled here. "No" is a click on
-- empty screen well away from the dialog, because the mod loader's own
-- confirm handling treats a click outside a confirmation box as cancelling
-- it (modui/mainmenu.lua: "elseif not rect_contains(r, x, y) then
-- pendingConfirm = false"). NOT YET VERIFIED for the end turn dialog, so
-- the result is checked: still open, or cancelled with the turn intact.
--
-- Originally, this module no longer takes any key. It detects a Yes/No/OK dialog
-- from the button text the game is drawing (stable on every frame, unlike
-- the shadow), tells the player once how to answer, and logs how each
-- dialog was closed so the Escape behaviour can be confirmed.

ITBDialog = {
	open    = false,
	lastKey = nil,
	buttons = "",
}

local D = ITBDialog

local function currentButtons()
	if ITBScreenText == nil then return nil end
	local names = {}
	if ITBScreenText.visible("Button_Confirm_Yes") then names[#names + 1] = "Yes" end
	if ITBScreenText.visible("Button_Confirm_Ok")  then names[#names + 1] = "OK"  end
	if ITBScreenText.visible("Button_Confirm_No")  then names[#names + 1] = "No"  end
	if #names == 0 then return nil end
	return table.concat(names, ",")
end

--[[
	Answer No. The click goes to the bottom centre of the screen, below the
	board and away from any dialog, which the game centres. Whether it
	worked is judged from the game itself: the dialog gone and the turn
	still the player's means cancelled.
--]]
local function verifyNo(point)
	local stillPlayer = false
	pcall(function() stillPlayer = (Game:GetTeamTurn() == TEAM_PLAYER) end)

	if D.open then
		ITBSpeech.say("That did not close it. Enter still means Yes.", false)
		LOGF("ITB Dialog: No click at (%d,%d) did NOT close the dialog",
			point.x, point.y)
	elseif stillPlayer then
		ITBSpeech.say("Cancelled. Your turn continues.", false)
		LOGF("ITB Dialog: No click at (%d,%d) CANCELLED the dialog, turn intact",
			point.x, point.y)
	else
		ITBSpeech.say("The dialog closed, but the turn ended.", false)
		LOGF("ITB Dialog: No click at (%d,%d) closed the dialog but the turn ENDED",
			point.x, point.y)
	end
end

--[[
	EVERY PLACE THIS BUTTON COULD BE, TRIED UNTIL THE BOX CLOSES.

	2.9.5. Three sources have been used for this and not one of them is
	right for every dialog. The evidence, from two sessions:

	    13 Oct 16:12, End Turn confirmation
	        yes from the measured position -> (567,428)
	        yes button at render (567,428) missed

	    13 Oct 21:00, the shop's Sell Pilot box
	        yes from the game's own confirm_yes button -> (568,378)
	        yes button at render (568,378) missed
	        ... twice, and then the player found it himself:
	        JAWS Cursor 866, 644

	That is render (577,429) - this log records "render(568,378) ->
	screen(852,567)", so screen is render times 1.5. Which puts the
	measured point, (567,429), one pixel away from correct for the dialog
	the registry got wrong by 51, and the registry right for the dialog
	the measurement got wrong.

	The registry is static: images.lua works confirm_point out from the
	screen centre inside InitializeImageList, once, and nothing moves it
	afterwards, so it describes a box of the standard size in the standard
	place and nothing else. This one carries a third button - the burst
	reads "YES | NO | Don't Ask Again" - and sits lower.

	So they are all tried, in turn, and the dialog closing is the proof.
	That is the same answer the Ctrl L probe gave for UNDO MOVE: when no
	single source can be trusted, press each candidate and let the game
	say which was right.

	The shadow rect goes first because it is the only one that follows the
	box that is actually drawn. The candidates for yes and for no are
	always on their own side of the box, so a miss cannot press the other
	one.
--]]
local function candidates(which)
	local out = {}

	-- The box the loader can see, which tracks where it was drawn.
	pcall(function()
		local x, y, w, h = sdlext.getShadowSurfaceRect()
		if type(x) == "number" and type(w) == "number" and w > 60 and h > 30 then
			out[#out + 1] = {
				how = "inside the box",
				x = math.floor(x + w * ((which == "yes") and 0.28 or 0.72) + 0.5),
				y = math.floor(y + h * 0.78 + 0.5),
			}
		end
	end)

	-- The game's own registry entry, right for a standard sized box.
	local key = (which == "yes") and "confirm_yes" or "confirm_no"
	if ITBUiButtons and ITBUiButtons.liveByKey then
		local ok, entry = pcall(ITBUiButtons.liveByKey, key)
		if ok and entry ~= nil then
			local cx, cy = ITBUiButtons.aimPoint(entry)
			out[#out + 1] = { how = "the game's own " .. key, x = cx, y = cy }
		end
	end

	-- Measured on a real dialog, and right for the shop's confirmation.
	local sx = (which == "yes") and 851 or 1067
	local px, py = ITBSpeech.shotPoint(sx, 642)
	out[#out + 1] = { how = "the measured position",
		x = math.floor(px + 0.5), y = math.floor(py + 0.5) }

	return out
end

--[[
	Press the next candidate, and check whether the box went.

	Nothing is said between attempts: the player has already heard "Yes",
	and a running commentary on where the mod is guessing is noise. Only
	the end of the list is worth reporting.
--]]
local function tryNext(which, list, n)
	if not D.open then
		if n > 1 then
			LOGF("ITB Dialog: %s closed the dialog on attempt %d of %d",
				which, n - 1, #list)
		end
		return
	end

	local c = list[n]
	if c == nil then
		LOGF("ITB Dialog: %s - all %d positions missed; this dialog's buttons "
			.. "are somewhere none of them cover", which, #list)
		if which == "no" then
			ITBSpeech.say("Trying another way to cancel", false)
			pcall(ITBDialog.pressNo)
		else
			ITBSpeech.say("I could not find Yes on this box.", false)
		end
		return
	end

	LOGF("ITB Dialog: %s from %s -> (%d,%d), attempt %d of %d",
		which, c.how, c.x, c.y, n, #list)
	ITBSpeech.click(c.x, c.y)
	modApi:scheduleHook(900, function()
		pcall(tryNext, which, list, n + 1)
	end)
end

function ITBDialog.pressYes()
	if not D.open then return false end
	ITBSpeech.say("Yes")
	tryNext("yes", candidates("yes"), 1)
	return true
end

function ITBDialog.pressNoButton()
	if not D.open then return false end
	ITBSpeech.say("No")
	tryNext("no", candidates("no"), 1)
	return true
end

function ITBDialog.pressNo()
	if not D.open or not D.buttons:find("No") then return false end

	local point = {
		x = math.floor(ScreenSizeX() / 2),
		y = ScreenSizeY() - 15,
	}

	D.lastKey = "No (click outside)"
	ITBSpeech.say("No")
	ITBSpeech.click(point.x, point.y)

	modApi:scheduleHook(700, function() pcall(verifyNo, point) end)
	return true
end

-- Kept for other modules; true while a Yes/No/OK dialog is on screen.
function ITBDialog.isOpen()
	return D.open
end

function ITBDialog.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local b = currentButtons()
			local nowOpen = (b ~= nil)

			if nowOpen and not D.open then
				D.buttons = b
				D.lastKey = nil
				LOGF("ITB Dialog: dialog with buttons %s appeared", b)

				-- Queued after the dialog's own text, which screentext reads.
				local hint
				if b:find("Yes") and b:find("No") then
					hint = "Enter or Y for Yes. Escape or N for No."
				elseif b:find("OK") then
					hint = "Enter for OK."
				end
				if hint then
					if ITBScreenText and ITBScreenText.enabled then
						-- Appended to the dialog text when that is read.
						ITBScreenText.pendingHint = hint
					else
						ITBSpeech.say(hint, false)
					end
				end

			elseif D.open and not nowOpen then
				LOGF("ITB Dialog: dialog with buttons %s closed, last key %s",
					D.buttons, tostring(D.lastKey))
			end

			D.open = nowOpen
		end)
	end)

	-- Enter presses Yes by clicking it: the game has no key for these boxes,
	-- so the old habit of passing Enter through did nothing (0.67.0 log).
	-- Escape and N are taken too, because Escape would otherwise open the
	-- game menu on top of the dialog.
	sdlext.addPreKeyDownHook(function(keycode)
		if not D.open then return false end

		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			if D.buttons:find("Yes") then
				D.lastKey = "Enter"
				pcall(ITBDialog.pressYes)
				return true
			end
			D.lastKey = "Enter"
			return false

		elseif keycode == SDLKeycodes.y then
			if D.buttons:find("Yes") then
				D.lastKey = "Y"
				pcall(ITBDialog.pressYes)
				return true
			end

		elseif keycode == SDLKeycodes.ESCAPE or keycode == SDLKeycodes.n then
			if D.buttons:find("No") then
				D.lastKey = "N"
				pcall(ITBDialog.pressNoButton)
				return true
			end
		end

		return false
	end)

	LOG("ITB Dialog: installed (text based, keys pass through)")
end

return ITBDialog
