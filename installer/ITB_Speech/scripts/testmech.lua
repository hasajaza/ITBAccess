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

--[[
	2.13.25: WHERE THE GAME PUT IT, NOT WHERE THE SCREENSHOT HAD IT.

	    "going to the test pressing j is not going out of the test"

	Nine presses in his 14:33 log, every one of them:

	    ITB TestMech: DONE TESTING click at render (297,110)
	                  of 1536x865 -> still testing

	images.lua:729 declares the button, and it is not centred on the
	screen - it hangs off the combat UI box:

	    Buttons["done_testing"] = Button(Rect2D(UI_Box.x+70, UI_Box.y+10,
	                                            250, 40), ...)

	and UI_Box, at line 638, is a box of a fixed base size for the board
	scale, centred in whatever is left over and clamped at zero:

	    local UI_x = math.max(0, ScreenSizeX() - base_x)/2

	At board scale 2 the base is 1350 x 800. On his 1280 x 721 both
	terms clamp to zero, so UI_Box sits at (0,0) and the measured point
	was right. At 1536 x 865 UI_Box is (93,32), the button is (163,42)
	250 x 40 and its middle is (288,62) - and the click went to y 110,
	28 pixels below the bottom edge. Inside the column, below the box:
	the one miss that reads like a dead key rather than a wrong aim.

	Three answers, in the order of how much each knows: the button
	registry, which has the live rect; the UI box itself plus the
	offsets the game writes beside it; and last the measurement, which
	is only ever right on a 1280-wide render.
--]]
local function donePoint()
	if ITBUiButtons ~= nil and ITBUiButtons.liveByKey then
		local ok, e = pcall(ITBUiButtons.liveByKey, "done_testing")
		if ok and type(e) == "table" and type(e.cx) == "number" then
			LOGF("ITB TestMech: DONE TESTING from the game's own rect "
				.. "(%d,%d) %dx%d", e.x, e.y, e.w, e.h)
			return e.cx, e.cy
		end
	end

	local box = nil
	pcall(function()
		local boxes = rawget(_G, "Boxes")
		local b = (type(boxes) == "table") and boxes["ui_box"] or nil
		if type(b.x) == "number" and type(b.y) == "number" then
			box = { x = b.x, y = b.y }
		end
	end)
	if box ~= nil then
		local x, y = box.x + 70 + 125, box.y + 10 + 20
		LOGF("ITB TestMech: DONE TESTING from Boxes[ui_box] at (%d,%d) "
			.. "plus the game's own (70,10) 250x40 -> (%d,%d)",
			box.x, box.y, x, y)
		return x, y
	end

	local x, y = ITBSpeech.combatPoint(254, 56)
	LOGF("ITB TestMech: DONE TESTING from the measurement -> (%d,%d)",
		math.floor(x + 0.5), math.floor(y + 0.5))
	return x, y
end

function ITBTestMech.done()
	local x, y = donePoint()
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
