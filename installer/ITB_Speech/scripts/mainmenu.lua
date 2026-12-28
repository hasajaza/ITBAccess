-- ITB Access - main menu (0.35.0)
--
-- The title screen: Continue, New Game, Options, Credits, Quit, then Mod
-- Content, the profile, Achievements and Statistics.
--
-- Rows measured on a 1920 x 1080 screenshot, evenly spaced 78 apart. They
-- agree with the mod loader's own menu geometry (modui/mainmenu.lua puts
-- Continue at yOffset + 285 and New Game 50 lower, which at this render
-- size lands on the same rows), so two independent sources match.
--
-- New Game raises the game's "Start New Game" confirmation, which the
-- dialog module reads and answers.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBMainMenu = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local M = ITBMainMenu

--[[
	TWO ANCHORS ON ONE SCREEN.

	2.13.28. The five rows are centred in the window and the four below
	them are pinned to its bottom edge, which is why pressing Profile on
	a 1536 x 865 render opened Mod Content: see the note on
	ITBSpeech.bottomPoint for the loader's own source and his log.

	Each stop names its own family, so the two live side by side.
--]]
local ITEMS = {
	{ name = "Continue, resume your game",  menuRow = 0 },
	{ name = "New Game",                    menuRow = 1 },
	{ name = "Options",                     menuRow = 2 },
	{ name = "Credits",                     menuRow = 3 },
	{ name = "Quit",                        menuRow = 4 },
	{ name = "Mod content",                 sx = 260, sy = 830, family = "bottom",
	  loaderButton = true },
	{ name = "Profile",                     sx = 260, sy = 913, family = "bottom" },
	{ name = "Achievements",                sx = 222, sy = 979, family = "bottom" },
	{ name = "Statistics",                  sx = 190, sy = 1035, family = "bottom" },
}

--[[
	2.13.48: THE FIVE TOP ROWS, FROM THE LOADER'S OWN SOURCE.

	    "I baught a new laptop and this one has resolution 1920x1200 and
	     scale 125% and the mod is not working well"

	On his new screen - render 1536 x 961, a 16:10 panel where every
	screen before it was 16:9 - Continue started a new game and Options
	opened the Credits. His 21:19 log, twice each:

	    21:19:23  Continue, resume your game aimed at (301,354)
	    21:19:23  window [NewGame_Confirm_Title] shown
	    21:19:53  Options aimed at (301,459)
	    21:19:54  text burst of 65 strings: A game from: | SUBSET GAMES

	Every click landed one row low. The measurement was taken through
	the centre anchor, so its y drifts half a pixel for every pixel the
	window grows - and the game's menu does not move with the window at
	all above a threshold. The mod loader says exactly where it is, in
	modui/mainmenu.lua, and it is the loader's own overlay that catches
	these clicks so its rect has to match the game's to the pixel:

	    local yOffset = 0
	    if ScreenSizeX() < 1500 or ScreenSizeY() < 800 then
	        yOffset = -75
	    end
	    btnContinue:pospx(0, yOffset + 285)
	    btnNewGame:pospx(0, yOffset + 285 + 40 + 10)

	The buttons are 345 wide and 40 tall at x 0, so the row centres are
	x 172 and y yOffset + 305, one every 50. A step of seventy-five
	pixels at a threshold is not something a proportional conversion or
	any anchor can produce, which is why this screen was wrong on a
	window the measurement had never seen.

	Checked against every render size his logs hold - the law, then what
	the game actually did:

	    1280 x 721   base -75   Continue 230   his click at 234 resumed
	                                           the game, three sessions
	    1536 x 865   base   0   NewGame  355   his click at 359 raised
	                                           the New Game confirm
	    1536 x 961   base   0   Credits  455   his click at 459 opened
	                                           the Credits
	    1536 x 961   base   0   NewGame  355   his click at 354 raised
	                                           the New Game confirm

	The last two are what proves the 50-pixel pitch holds out to the
	fourth row, which the loader itself only models as far as the
	second. All four land inside the 40-tall row the law names, and the
	one that was far enough out to cross into the next row is the one he
	reported.

	The four stops below these keep the bottom anchor from 2.13.28: the
	loader pins its own button to ScreenSizeY() - 166 and the game's
	Profile, Achievements and Statistics sit in the same stack.
--]]
local LOADER_BTN_X     = 172    -- a 345-wide button at x 0
local LOADER_ROW_FIRST = 305    -- yOffset + 285, 40 tall
local LOADER_ROW_PITCH = 50     -- 40 + 10, the loader's own step
local LOADER_SMALL_Y   = -75    -- the loader's yOffset below the threshold

local function menuRowPoint(row)
	local base = 0
	if ScreenSizeX() < 1500 or ScreenSizeY() < 800 then
		base = LOADER_SMALL_Y
	end
	return LOADER_BTN_X, base + LOADER_ROW_FIRST + LOADER_ROW_PITCH * row
end
ITBMainMenu.menuRowPointForTest = menuRowPoint

--[[
	Where to point for a stop.

	Mod Content is the Mod Loader's own button and the loader says where
	it is to the pixel - MainMenuButton("short") is 345 by 40 at
	(0, ScreenSizeY() - 186), so its middle is (172, ScreenSizeY() - 166).
	That beats any measurement, and it is used in preference to one.
--]]
local function pointFor(it)
	--[[
		2.13.48: the five top rows come from the loader's own geometry,
		which is the game's. See the note on menuRowPoint above.
	--]]
	if it.menuRow ~= nil then
		local x, y = menuRowPoint(it.menuRow)
		return x, y, "the mod loader's own button rect"
	end
	if it.loaderButton then
		local x = 172
		local y = ScreenSizeY() - 166
		return x, y, "the loader's own button rect"
	end
	if ITBAim ~= nil and ITBAim.convert then
		local x, y = ITBAim.convert(it.sx, it.sy, it.family)
		return x, y, "the measurement through the "
			.. tostring(it.family or "centre") .. " anchor"
	end
	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	return x, y, "the measurement"
end
ITBMainMenu.pointForTest = pointFor

local function blocked()
	if ITBDialog and ITBDialog.isOpen() then return true end
	if ITBScreenText == nil then return false end
	--[[ 2.13.30: Language_Title among them. While that window is up the
	     game stops drawing Options_Title, so nothing else was holding
	     this reader back and it walked its own rows underneath it. --]]
	for _, id in ipairs({ "Options_Title", "Profile_Title", "Stats_Header",
	                      "New_Profile_Title", "Delete_Confirm_Title",
	                      "Language_Title" }) do
		if ITBScreenText.visible(id) then return true end
	end
	return false
end

local function isActive()
	-- The Mod Content list is layered on top and owns the arrows.
	if ITBModContent and ITBModContent.active then return false end
	--[[
		2.11.38: and so does the Achievements screen.

		    "work on this acheivement screen"

		It is drawn over the main menu without changing the game state,
		so sdlext.isMainMenu stays true and this reader thought the
		Achievements button had done nothing. His 07:45 log has the
		window opening at 07:45:43 and the verdict at 07:46:03:

		    window [Hangar_Achievements_Title] shown
		    Achievements - still on the main menu after 1200 ms, waiting
		    ... 3000 ... 6000 ... 10000 ... 15000 ...
		    Achievements click -> still on the main menu after 20000 ms

		followed by "Nothing happened", about a screen that had been up
		for twenty seconds. The title id says otherwise, so it is asked.
	--]]
	if ITBAchievements and ITBAchievements.active then return false end
	--[[
		2.11.43: and so does any window the mod loader has open.

		    "after clicking mod content and than cofigure mod loader
		     pressing up and down is moving in the main menu continue,
		     new game, options...."

		His 08:58 log has ITBLoaderUi holding the window he was standing
		in at the moment he pressed the arrows:

		    08:58:51  calling ConfigureModLoader()
		    08:58:51  window under root child 2 holds 2 pressable
		              widget(s): Mod Loader Configuration@(0,0) |
		              Popups Options@(270,690)

		A loader dialog is drawn OVER the main menu without changing the
		game state, so sdlext.isMainMenu stays true - the same trap the
		Achievements note above describes. This module's key hook is
		installed before ITBLoaderUi's, so it saw the arrows first and
		swallowed them, and he heard Continue, New Game, Options from
		behind the window he was looking at. The window in front owns
		the arrows.
	--]]
	if ITBLoaderUi and ITBLoaderUi.active then return false end
	local ok, main = pcall(function() return sdlext.isMainMenu() end)
	return ok and main == true and not blocked()
end

function ITBMainMenu.move(step)
	M.focus = M.focus + step
	if M.focus > #ITEMS then M.focus = 1 end
	if M.focus < 1 then M.focus = #ITEMS end

	local it = ITEMS[M.focus]
	ITBSpeech.say(it.name)

	local x, y = pointFor(it)
	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 1.0 end
	ITBSpeech.hover(x, y)
end

--[[
	2.10.85: ONE AND A TWELFTH SECONDS IS NOT LONG ENOUGH TO LOAD A GAME.

	    "when picking new game, it needs many attampts to click it"

	His 17:20 log:

	    17:20:08  Continue click  -> still on the main menu
	    17:20:10  New Game click  -> still on the main menu
	    17:20:24  window [Button_Hangar_Start] shown, hangar entered

	Between those last two lines the log holds no further click of any
	kind. So the ONE New Game press worked, and the game took FOURTEEN
	SECONDS to answer it - and the mod had already called it dead after
	1.2, and said so twice.

	Saying "Nothing happened" while something is happening is worse than
	saying nothing at all: it invites the press again, and a second press
	during a load lands wherever the loading screen puts it. So the check
	now keeps looking - 1.2, 3, 6, 10, 15 and 20 seconds - and only speaks
	if the last of them still finds the main menu. Twenty seconds is set
	by his own log plus room to spare, not by a guess at how long a load
	"should" take.

	The main menu has no Button the game will own up to, so none of
	this can be aimed from its tables: his 17:19 probe reports "114
	buttons, 114 with a rect, 0 drawn now" there. The coordinates stay
	measured, and the honest change is to stop mistaking slow for
	broken.
--]]
local VERIFY_AT = { 1200, 3000, 6000, 10000, 15000, 20000 }

local function verify(it, point, step)
	step = step or 1

	-- A dialog seen since the click counts as the item working, even if it
	-- has already been answered and we are back on the menu.
	if M.sawDialog then
		LOGF("ITB MainMenu: %s opened a dialog", it.name)
		return
	end

	local stillHere = isActive()
	if not stillHere then
		LOGF("ITB MainMenu: %s click at render (%d,%d) of %dx%d -> left the "
			.. "main menu after %d ms", it.name, point.x, point.y,
			ScreenSizeX(), ScreenSizeY(), VERIFY_AT[step] or 0)
		return
	end

	if step < #VERIFY_AT then
		LOGF("ITB MainMenu: %s - still on the main menu after %d ms, "
			.. "waiting", it.name, VERIFY_AT[step] or 0)
		modApi:scheduleHook(VERIFY_AT[step + 1] - VERIFY_AT[step], function()
			pcall(verify, it, point, step + 1)
		end)
		return
	end

	LOGF("ITB MainMenu: %s click at render (%d,%d) of %dx%d -> still on the "
		.. "main menu after %d ms", it.name, point.x, point.y,
		ScreenSizeX(), ScreenSizeY(), VERIFY_AT[step] or 0)
	ITBSpeech.say("Nothing happened.", false)
end

function ITBMainMenu.activate()
	local it = ITEMS[M.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than pressing something the player has not heard.
	if it == nil then return ITBMainMenu.move(1) end

	--[[
		Mod content is not the game's button, it is the mod loader's own,
		and clicking it does nothing: the 1.35.0 log shows a click at
		render (173,554), squarely inside the 345 x 40 button the loader
		puts at (0,535), followed by "still on the main menu". A second
		identical click did not take either.

		The loader builds that menu from plain global Lua functions, so
		the mod opens its own list of them instead of aiming at a button
		that will not answer.
	--]]
	if it.name == "Mod content" and ITBModContent
		and ITBModContent.available() then
		if ITBModContent.open() then return end
	end

	local x, y, why = pointFor(it)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	LOGF("ITB MainMenu: %s aimed at (%d,%d) of %dx%d, from %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		tostring(why))

	ITBSpeech.sayf("Selecting %s", it.name)
	M.sawDialog = false
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(1200, function() pcall(verify, it, point) end)
end

ITBMainMenu.itemsForTest = function() return ITEMS end
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the main menu", function() return ITEMS end, "centre",
		{ active = function() return ITBMainMenu.active end,
		  aim = function(it) return pointFor(it) end })
end

function ITBMainMenu.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			if ITBDialog and ITBDialog.isOpen() then M.sawDialog = true end
			M.active = isActive()
			if M.active and not M.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				M.focus = 0
				modApi:scheduleHook(500, function()
					if M.active then
						ITBSpeech.say("Main menu. Arrows move through the options, Enter selects. "
							.. "Down arrow starts at Continue.", false)
					end
				end)
			end
			M.wasActive = M.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not M.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBMainMenu.move, -1)    return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBMainMenu.move, 1)     return true
		elseif keycode == SDLKeycodes.HOME then
			M.focus = 0
			pcall(ITBMainMenu.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			M.focus = 0
			pcall(ITBMainMenu.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBMainMenu.activate)    return true
		end
		return false
	end)

	LOG("ITB MainMenu: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBMainMenu.review = { items = function() return ITEMS end,
	words = function(it) return it.name end }

return ITBMainMenu
