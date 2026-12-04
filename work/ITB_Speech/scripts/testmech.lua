-- ITB Access - virtual simulator (0.27.0)
--
-- The Test Mech simulator has a DONE TESTING button in the top left
-- (Button_Done_Testing, text.lua line 489) and no keyboard way out, so the
-- only escape was OCR.
--
-- Escape cannot be used here: in a mission it opens the game menu. So the
-- J key leaves the simulator. Button measured on a 1920 x 1080 screenshot:
-- frame x 125-383, y 16-97, centre (254, 56).

ITBTestMech = {
	active    = false,
	wasActive = false,
}

local T = ITBTestMech

local function visible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Button_Done_Testing")
end

local function verify(point)
	local still = visible()
	LOGF("ITB TestMech: DONE TESTING click at render (%d,%d) of %dx%d -> %s",
		point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		still and "still testing" or "LEFT the simulator")
	if still then
		ITBSpeech.say("Still in the simulator.", false)
	else
		ITBSpeech.say("Left the simulator.", false)
	end
end

function ITBTestMech.done()
	local x, y = ITBSpeech.shotPoint(254, 56)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	ITBSpeech.say("Done testing")
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(1000, function() pcall(verify, point) end)
end

function ITBTestMech.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			T.active = visible()
			if T.active and not T.wasActive then
				modApi:scheduleHook(800, function()
					if T.active then
						ITBSpeech.say("Virtual simulator. Play as normal. Press J when you are done testing.", false)
					end
				end)
			end
			T.wasActive = T.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not T.active then return false end
		if keycode == SDLKeycodes.j then
			pcall(ITBTestMech.done)
			return true
		end
		return false
	end)

	LOG("ITB TestMech: installed")
end

return ITBTestMech
