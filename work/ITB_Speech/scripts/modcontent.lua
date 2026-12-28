-- ITB Access - Mod Content (1.36.0)
--
-- The mod loader's own menu, reached from Mod Content on the main menu.
-- Nothing on it belongs to the game: every button here is built by the
-- loader's Lua UI layer, which is why none of the mod's three usual
-- routes could touch it. The game's button registry does not know these
-- buttons exist ("114 buttons ... 0 drawn now" in the 1.34.0 log), and
-- the shadow-rectangle trick finds tooltips, not windows.
--
-- WHY THE BUTTON DID NOTHING. The 1.34.0 session clicked Mod Content and
-- stayed on the main menu. The aim was right: the loader builds that
-- button as MainMenuButton("short"), 345 x 40, at pospx(0,
-- ScreenSizeY() - 186), so at this render size it occupies x 0-345,
-- y 535-575, and the click went to (173,554) - its middle. The click
-- simply did not reach the loader's UI, and a second identical click did
-- not either.
--
-- Rather than keep aiming at it, this module stops clicking. Every entry
-- on that menu is a plain global Lua function, confirmed in the loader's
-- source (modui/modcontent_entries.lua passes them by name):
--
--   ConfigureMods         mod_configuration.lua:579
--   SelectSquads          squad_selector.lua:271
--   ArrangePilots         pilot_arrange.lua:325
--   ArrangePalettes       palette_arrange.lua:365
--   ConfigureWeaponDeck   weapon_deck_selector.lua:221
--   ConfigurePilotDeck    pilot_deck_selector.lua:288
--   DisplayAchievements   modcontent_entries.lua:39
--   ConfigureModLoader    modloader_configuration.lua:392
--
-- So the mod offers them as its own list and calls the one chosen. No
-- mouse, no coordinates, nothing to miss.
--
-- What each window does AFTER it opens is a separate problem: those are
-- the loader's own scrolling lists and checkboxes, and reaching inside
-- them needs its own work. This module gets you into them and says so
-- honestly.

ITBModContent = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local M = ITBModContent

local function text(id, fallback)
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) end
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return fallback
end

-- id is the loader's caption key, fn the global it calls.
local ENTRIES = {
	{ fn = "ConfigureMods",       id = "ModContent_Button_ModConfig",
	  name = "Configure Mods",
	  note = "turn mods and extensions on or off" },
	{ fn = "ConfigureModLoader",  id = "ModContent_Button_ModLoaderConfig",
	  name = "Configure Mod Loader" },
	{ fn = "SelectSquads",        id = "ModContent_Button_SquadSelect",
	  name = "Edit Squads" },
	{ fn = "ArrangePilots",       id = "ModContent_Button_PilotArrange",
	  name = "Arrange Pilots" },
	{ fn = "ArrangePalettes",     id = "ModContent_Button_PaletteArrange",
	  name = "Arrange Palettes" },
	{ fn = "ConfigureWeaponDeck", id = "ModContent_Button_ConfigureWeaponDeck",
	  name = "Select Weapon Deck" },
	{ fn = "ConfigurePilotDeck",  id = "ModContent_Button_ConfigurePilotDeck",
	  name = "Select Pilot Deck" },
	{ fn = "DisplayAchievements", id = "ModContent_Button_Achievements",
	  name = "Achievements" },
}

--[[
	Only the entries this install actually provides.

	A loader version that drops one of these, or a future one that adds
	another, should not leave a dead item in the list.
--]]
local function items()
	local list = {}
	for _, e in ipairs(ENTRIES) do
		if type(rawget(_G, e.fn)) == "function" then
			local label = text(e.id, e.name)
			if e.note then label = label .. ", " .. e.note end
			list[#list + 1] = { name = label, fn = e.fn }
		end
	end
	return list
end

function ITBModContent.available()
	return #items() > 0
end

function ITBModContent.move(step)
	local list = items()
	if #list == 0 then return end

	M.focus = M.focus + step
	if M.focus > #list then M.focus = 1 end
	if M.focus < 1 then M.focus = #list end
	ITBSpeech.say(list[M.focus].name)
end

function ITBModContent.activate()
	local list = items()
	local it = list[M.focus]
	-- Nothing reached yet: move onto the first entry and read it.
	if it == nil then return ITBModContent.move(1) end

	local fn = rawget(_G, it.fn)
	if type(fn) ~= "function" then
		ITBSpeech.sayf("%s is not available on this mod loader", it.name)
		return
	end

	LOGF("ITB ModContent: calling %s()", it.fn)
	ITBSpeech.sayf("Opening %s", it.name)

	M.active = false      -- the window it opens owns the keys now
	M.wasActive = false

	local ok, err = pcall(fn)
	if not ok then
		LOGF("ITB ModContent: %s() failed: %s", it.fn, tostring(err))
		ITBSpeech.say("That did not open. The log has the details.", false)
		M.active = true
		return
	end

	--[[
		2.11.41: and ITBLoaderUi takes it from here. It announces the
		window itself, so the apology that used to stand in for
		navigation - "its own buttons cannot be reached by keyboard
		yet" - is only said when the loader opened nothing it can see.
	--]]
	modApi:scheduleHook(900, function()
		pcall(function()
			if ITBLoaderUi and ITBLoaderUi.isOpen() then return end
			ITBSpeech.say("Shift F8 reads this window. Escape closes it.",
				false)
		end)
	end)
end

--[[
	Open the list. Called by the main menu when Mod content is chosen,
	instead of clicking a button that does not answer.
--]]
--[[
	2.11.41: THE REAL BUTTON FIRST, NOW THAT THERE IS A WAY TO PRESS IT.

	1.36.0 gave up on this button because a synthetic click did not
	reach the loader's UI, and the substitute list below has stood in
	for it ever since - which works to get into a window and then
	leaves the window itself unreachable.

	ITBLoaderUi walks the loader's own Ui tree and presses with
	Ui:clicked, the call the loader makes on a real press. That reaches
	this button as well as the ones inside, so the REAL Mod Content
	dialog can be opened and then navigated, rather than imitated.

	modui/modcontent.lua builds it as

	    :caption(GetText("MainMenu_Button_ModContent"))

	so the caption is what finds it. Returns true when it was pressed.
--]]
local function pressRealButton()
	local want = text("MainMenu_Button_ModContent", "Mod Content")
	local found = nil

	local function walk(w, depth)
		if w == nil or found ~= nil or (depth or 0) > 24 then return end
		local vis = true
		pcall(function() vis = (w.visible ~= false) end)
		if not vis then return end
		local lbl = ITBLoaderUi and ITBLoaderUi.labelOf and ITBLoaderUi.labelOf(w)
		local can = false
		pcall(function() can = type(w.onclicked) == "function" end)
		if can and lbl == want then found = w return end
		pcall(function()
			for _, c in ipairs(w.children or {}) do walk(c, (depth or 0) + 1) end
		end)
	end

	pcall(function() walk(sdlext.getUiRoot(), 0) end)
	if found == nil then
		LOGF("ITB ModContent: no widget in the loader's tree captioned %q",
			tostring(want))
		return false
	end

	local ok, err = pcall(function() return found:clicked(1) end)
	if not ok then
		LOGF("ITB ModContent: the loader refused the press: %s", tostring(err))
		return false
	end
	LOG("ITB ModContent: pressed the loader's own Mod Content button")
	return true
end
ITBModContent.pressRealButton = pressRealButton

function ITBModContent.open()
	--[[
		The real dialog when it can be had: ITBLoaderUi then owns the
		arrows and every control inside is reachable. The list below
		stays as the fallback for a loader that will not take the
		press.
	--]]
	if pressRealButton() then
		M.active = false
		M.wasActive = false
		modApi:scheduleHook(600, function()
			pcall(function()
				if ITBLoaderUi and ITBLoaderUi.isOpen() then return end
				LOG("ITB ModContent: the press opened no dialog, so the "
					.. "mod's own list is used instead")
				ITBModContent.openList()
			end)
		end)
		return true
	end
	return ITBModContent.openList()
end

function ITBModContent.openList()
	if not ITBModContent.available() then
		ITBSpeech.say("This mod loader does not offer a Mod Content menu.")
		LOG("ITB ModContent: none of the loader's entry functions exist")
		return false
	end

	M.active = true
	M.wasActive = true
	M.focus = 0

	local n = #items()
	ITBSpeech.sayf("Mod Content. %d entries. Arrows move through them, Enter "
		.. "opens one, Escape goes back. Configure Mods is the first.", n)
	return true
end

function ITBModContent.close(spoken)
	if not M.active then return false end
	M.active = false
	M.wasActive = false
	M.focus = 0
	if spoken ~= false then ITBSpeech.say("Back to the main menu") end
	return true
end

function ITBModContent.install()
	sdlext.addPreKeyDownHook(function(keycode)
		if not M.active then return false end
		-- The real dialog outranks the substitute list.
		if ITBLoaderUi and ITBLoaderUi.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBModContent.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBModContent.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			M.focus = 0
			pcall(ITBModContent.move, 1)    return true
		elseif keycode == SDLKeycodes.END then
			M.focus = 0
			pcall(ITBModContent.move, -1)   return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBModContent.activate)   return true
		elseif keycode == SDLKeycodes.ESCAPE then
			pcall(ITBModContent.close)      return true
		end
		return false
	end)

	-- Leaving the main menu takes the list with it.
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			if not M.active then return end
			local ok, main = pcall(function() return sdlext.isMainMenu() end)
			if ok and main ~= true then ITBModContent.close(false) end
		end)
	end)

	LOG("ITB ModContent: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBModContent.review = { items = items, words = function(it) return it.name end }

return ITBModContent
