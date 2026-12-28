-- ITB Access - pause menu (0.82.0)
--
-- The in-game MENU (window id Escape_Title): Continue, Options,
-- Achievements, Main Menu, Save and Quit, Abandon Timeline, plus a panel
-- with squad achievements, island progress, playtime and difficulty.
--
-- The text is read through GetText; the buttons need clicks. Positions
-- measured on a 1920 x 1080 screenshot from button frame lines: all
-- centred at x 735; rows at y 333, 430, 526, 621, 718, 844.
--
-- Abandon Timeline opens the game's own confirmation (Abandon_Confirm_Title),
-- which the dialog module reads.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBPauseMenu = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local P = ITBPauseMenu

local BUTTONS = {
	{ name = "Continue, back to the game", sy = 333 },
	{ name = "Options",                    sy = 430 },
	{ name = "Achievements",               sy = 526 },
	{ name = "Main menu",                  sy = 621 },
	{ name = "Save and quit",              sy = 718 },
	{ name = "Abandon timeline. The game asks you to confirm.", sy = 844 },
}

local function items()
	local list = {}
	for _, b in ipairs(BUTTONS) do list[#list + 1] = { kind = "button", name = b.name, sx = 735, sy = b.sy } end
	list[#list + 1] = { kind = "info", name = "Run summary: island progress, playtime and difficulty" }
	return list
end

local function visible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Escape_Title")
end

function ITBPauseMenu.move(step)
	local n = #items()
	P.focus = P.focus + step
	if P.focus > n then P.focus = 1 end
	if P.focus < 1 then P.focus = n end
	local it = items()[P.focus]
	ITBSpeech.say(it.name)
	if it.sx then
		local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
		ITBSpeech.hover(x, y)
	end
end

local function verify(it, point)
	LOGF("ITB PauseMenu: %s click at render (%d,%d) of %dx%d -> menu %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		visible() and "still open" or "CLOSED")
end

function ITBPauseMenu.activate()
	local it = items()[P.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBPauseMenu.move(1) end

	--[[
		Press it where the game says it is.

		The 0.81.0 probe reported every button of this menu with a live
		rect - escape_continue at (402,197) 175x50, whose centre is the
		same point that was measured by hand from a screenshot. Using the
		game's own figure means this keeps working at any resolution, and
		in any language, without measuring anything.
	--]]
	if it.kind == "button" and ITBUiButtons then
		local labels = {
			["Continue, back to the game"] = "Button_Escape_Continue",
			["Options"] = "Button_Escape_Options",
			["Achievements"] = "Button_Escape_Ach",
			["Main menu"] = "Button_Escape_Menu",
			["Save and quit"] = "Button_Escape_Quit",
			["Abandon timeline. The game asks you to confirm."] = "Button_Escape_Abandon",
		}
		local entry = labels[it.name] and ITBUiButtons.byLabel(labels[it.name])
		if entry then
			ITBSpeech.sayf("Pressing %s", entry.text)
			ITBUiButtons.press(entry)
			modApi:scheduleHook(900, function()
				pcall(verify, it, { x = entry.cx, y = entry.cy })
			end)
			return
		end
	end
	if it.kind == "info" then
		-- The menu's own text, as drawn when it opened.
		if ITBScreenText then ITBScreenText.readLatest() end
		return
	end
	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(900, function() pcall(verify, it, point) end)
end

function ITBPauseMenu.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			-- A confirmation raised from the menu owns the keys instead.
			P.active = visible()
				and not (ITBDialog and ITBDialog.isOpen())
				and not (ITBOptions and ITBOptions.active)
			if P.active and not P.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				P.focus = 0
				modApi:scheduleHook(300, function()
					if P.active then
						ITBSpeech.say("Menu. Arrows move through the buttons, Enter presses. Down arrow starts at Continue.")
					end
				end)
			end
			P.wasActive = P.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not P.active then return false end
		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBPauseMenu.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBPauseMenu.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			P.focus = 0
			pcall(ITBPauseMenu.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			P.focus = 0
			pcall(ITBPauseMenu.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBPauseMenu.activate)   return true
		end
		return false   -- Escape stays with the game
	end)

	LOG("ITB PauseMenu: installed")
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the pause menu", function() return items() end, "centre",
		{
		  active = function() return ITBPauseMenu.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBPauseMenu.review = { items = items, words = function(it) return it.name end }

return ITBPauseMenu
