-- ITB Access - generic screen navigation (0.82.0)
--
-- Arrow through the buttons of ANY screen and press them, using the rects
-- the game itself keeps, with no measurement and no per-screen code.
--
-- This sits between the screens the mod handles itself and the plain text
-- browser:
--   * a screen with its own module keeps its keys, as before
--   * otherwise, if the game reports buttons on screen, the arrows walk
--     them and Enter presses one
--   * otherwise the text browser reads the screen, as it already does
--
-- Proven by the 0.81.0 probe: the pause menu reports all six of its
-- buttons with exact rects, the hangar four, the mech screen four. Screens
-- with no entries - the main menu, the island map - simply fall through,
-- so nothing that works today is disturbed.

ITBUiNav = {
	index = 0,
	takenAt = 0,
}

local N = ITBUiNav

--[[
	Does a module already own this screen? Those come first: they know
	more about their screen than a list of buttons can.
--]]
local function claimed()
	-- A text field has the whole keyboard while it is being typed in.
	local np = rawget(_G, "ITBNewProfile")
	if type(np) == "table" and np.typing then return true end
	for _, name in ipairs({ "ITBMainMenu", "ITBHangar", "ITBSquadSelect",
	                        "ITBPilotSelect", "ITBDifficulty", "ITBWorldMap",
	                        "ITBIslandMap", "ITBPauseMenu", "ITBOptions",
	                        "ITBProfiles", "ITBMechScreen", "ITBGameOver",
	                        "ITBCeo", "ITBPod", "ITBTips", "ITBMissionEnd",
	                        "ITBReward", "ITBStore", "ITBNewProfile",
	                        "ITBTutorialPrompt", "ITBModContent" }) do
		local m = rawget(_G, name)
		if type(m) == "table" and m.active then return true end
	end

	local dialog = rawget(_G, "ITBDialog")
	if type(dialog) == "table" and dialog.isOpen and dialog.isOpen() then return true end

	-- The board owns a mission, unless something covers it. Shift plus the
	-- arrows asks for these buttons deliberately, and that path calls
	-- move() and activate() directly rather than through this test.
	if ITBBoard and ITBBoard.inMission() then return true end

	return false
end

function ITBUiNav.buttons()
	if ITBUiButtons == nil then return {} end
	local ok, list = pcall(ITBUiButtons.visible)
	if ok and type(list) == "table" then return list end
	return {}
end

function ITBUiNav.move(step)
	local list = ITBUiNav.buttons()
	if #list == 0 then return false end

	-- Start again if the screen has had time to change.
	if (os.clock() - N.takenAt) > 5 then N.index = 0 end
	N.takenAt = os.clock()

	N.index = N.index + step
	if N.index > #list then N.index = 1 end
	if N.index < 1 then N.index = #list end

	local e = list[N.index]
	ITBSpeech.sayf("%d of %d. %s", N.index, #list, e.text)
	return true
end

function ITBUiNav.activate()
	local list = ITBUiNav.buttons()
	if #list == 0 or N.index < 1 or N.index > #list then return false end

	local e = list[N.index]
	ITBSpeech.sayf("Pressing %s", e.text)
	ITBUiButtons.press(e)
	N.index = 0
	return true
end

function ITBUiNav.install()
	-- A screen whose only control is one button announces it, so the
	-- player knows Enter will do something.
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			if claimed() then N.announced = nil return end

			local list = ITBUiNav.buttons()
			local only = (#list == 1) and list[1].text or nil
			if only ~= N.announced then
				N.announced = only
				if only then
					ITBSpeech.sayf("%s. Press Enter.", only)
				end
			end
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if claimed() then return false end

		local list = ITBUiNav.buttons()
		if #list == 0 then return false end    -- the text browser takes over

		if keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			return ITBUiNav.move(1)
		elseif keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			return ITBUiNav.move(-1)
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			-- With a single button there is nothing to choose between, so
			-- Enter presses it: a promotion's "Understood", a popup's
			-- "Continue". Arrowing first would be pointless ceremony.
			if N.index == 0 and #list == 1 then N.index = 1 end
			if N.index > 0 then return ITBUiNav.activate() end
		end
		return false
	end)

	LOG("ITB UiNav: installed")
end

return ITBUiNav
