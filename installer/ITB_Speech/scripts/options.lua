-- ITB Access - options screen (0.34.0)
--
-- The settings window (Options_Title): gameplay, video, gamepad and sound.
--
-- Its ticks and slider positions are pictures, so the states come from the
-- game's Settings instead. 0.31.0 guessed the field names by pattern and
-- got several wrong - "music" matched music_version, not music_volume,
-- which is why the music slider always said 0 percent. The 0.31.0 log
-- listed the real settings, so they are now named exactly.
--
-- Two things the names hide: some are stored INVERTED (no_confirm = 0
-- means the end turn confirmation is on) and volumes and speeds run
-- 0 to 1000, not 0 to 1.
--
-- Settings is only refreshed when the Options window CLOSES
-- (onOptionsWindowHidden in modui/root.lua), and the game writes the file
-- then too, so nothing can be read back while the window is open. 0.33.0
-- recalculated each slider step from that stale value, so every Page Up
-- went to "saved + 10" and every Page Down to "saved - 10" - the slider
-- bounced between two points instead of stepping along.
--
-- So while the window is open the mod keeps its OWN value for each item,
-- seeded from the saved one, and the game confirms everything on close.
--
-- Positions measured on a 1920 x 1080 screenshot of this window.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBOptions = {
	active    = false,
	wasActive = false,
	focus     = 0,
	logged    = false,
}

local O = ITBOptions

-- kind: "check" a tick box, "slider" a bar, "button" a plain button.
-- key: the exact Settings field. invert: the field means the opposite of
-- the label. max: the field's full-scale value (volumes and speeds are
-- 0 to 1000).
local ITEMS = {
	{ kind = "slider", name = "Combat speed",         sx = 501,  sy = 279, x1 = 352, x2 = 652, key = "speed", max = 1000 },
	{ kind = "check",  name = "Tutorial tips",        sx = 371,  sy = 369 },
	{ kind = "check",  name = "End turn confirmation",sx = 371,  sy = 457, key = "no_confirm", invert = true },
	{ kind = "check",  name = "Grid coordinates",     sx = 371,  sy = 543, key = "grid" },
	{ kind = "check",  name = "Game timer",           sx = 371,  sy = 630, key = "timer_ui" },
	{ kind = "check",  name = "Larger fonts",         sx = 371,  sy = 717, key = "large_font" },
	{ kind = "button", name = "Select language",      sx = 517,  sy = 799 },
	{ kind = "button", name = "Edit hotkeys",         sx = 517,  sy = 874 },

	{ kind = "check",  name = "Fullscreen",           sx = 821,  sy = 282, key = "fullscreen" },
	{ kind = "check",  name = "Stretch scaling",      sx = 821,  sy = 369, key = "stretched" },
	{ kind = "check",  name = "Frame limit",          sx = 821,  sy = 457, key = "no_limit", invert = true },
	{ kind = "check",  name = "Colourblind mode",     sx = 821,  sy = 543, key = "colorblind" },
	{ kind = "check",  name = "Disable screen shake", sx = 821,  sy = 630, key = "disable_shake" },
	{ kind = "button", name = "Default windowed",     sx = 966,  sy = 719 },
	{ kind = "button", name = "Max board scale",      sx = 795,  sy = 811, key = "max_scale", plain = true },

	{ kind = "slider", name = "Cursor sensitivity",   sx = 1401, sy = 279, x1 = 1252, x2 = 1552, key = "joystick", max = 1000 },
	{ kind = "button", name = "Gamepad mode",         sx = 1281, sy = 349 },
	{ kind = "check",  name = "Rumble",               sx = 1271, sy = 423, key = "rumble" },
	--[[
		1.53.0: verified, and it is NOT inverted.

		The guess was that a field called snap_none must mean the
		opposite of its label. A screenshot of this window measured
		against the Settings dump taken in the same session says
		otherwise: the Snap to Tiles box is empty while snap_none = 0, so
		reading it straight gives "off" and inverting it gave "on". The
		raw value is logged now, so the next toggle confirms the pairing
		rather than leaving it to the field's name.
	--]]
	{ kind = "check",  name = "Snap to tiles",        sx = 1271, sy = 493, key = "snap_none" },
	{ kind = "button", name = "Gamepad",              sx = 1271, sy = 554 },

	{ kind = "slider", name = "Effects volume",       sx = 1401, sy = 691, x1 = 1252, x2 = 1552, key = "sound_volume", max = 1000 },
	{ kind = "slider", name = "Music volume",         sx = 1401, sy = 777, x1 = 1252, x2 = 1552, key = "music_volume", max = 1000 },
	{ kind = "check",  name = "Mute all audio",       sx = 1271, sy = 851, key = "mute" },

	{ kind = "button", name = "Close",                sx = 1449, sy = 975 },
}

-- ------------------------------------------------------------- settings

local fresh = nil    -- our own copy, reloaded from disk after a click
local pending = {}   -- item name -> value while the window is open

local function settings()
	if type(fresh) == "table" then return fresh end
	local s = rawget(_G, "Settings")
	return (type(s) == "table") and s or nil
end

-- Re-read settings.lua. The loader only refreshes the global when the
-- Options window closes, so this is the only way to see a change while it
-- is still open.
local function reload()
	local ok, s = pcall(function() return modApi:loadSettings() end)
	if ok and type(s) == "table" then fresh = s end
	return settings()
end

--[[
	Settings fields whose name the mod does not know in advance.

	1.53.0. Tutorial Tips was the one tick box that could never be read,
	and the Settings dump says why: there is no tutorial field in it. The
	whole table was logged in this session -

	  buffered_save colorblind debug difficulty disable_backups
	  disable_shake dpad_select fbo_support force_opengl_1 fullscreen
	  fullscreen_id gamepad_image grid hidebarks hotkeys hotkeys2
	  io_failed joystick language large_font large_font_handheld
	  large_font_tv last_profile launch_failed max_id max_scale
	  music_version music_volume mutations mute new_abilities new_enemies
	  new_equip new_missions no_confirm paper_white rumble save_version
	  snap_none sound_volume speed stretched texture_type timer_ui
	  windowpos_x windowpos_y

	- and not one of them is it. Two things can explain that: the game
	  only writes a field once it has been changed from its default, or
	  the setting lives with the profile rather than the settings file.

	Rather than pick one and hard-code a name, the field is SEARCHED for
	by meaning, over the settings and over the profile, every time it is
	needed. If it exists anywhere under any spelling the mod finds it and
	uses it; if it does not, the mod says so instead of saying nothing.
	Every candidate it finds is written to the log once.
--]]
local SEARCH_FOR = {
	["Tutorial tips"] = { "tutorial", "^tips?$", "tip_", "_tips?$", "hint" },
}

local searched = {}

local function searchTables()
	local out = {}
	local s = settings()
	if type(s) == "table" then out[#out + 1] = { name = "Settings", t = s } end
	for _, nm in ipairs({ "Profile", "GameData", "SaveData" }) do
		local t = rawget(_G, nm)
		if type(t) == "table" then out[#out + 1] = { name = nm, t = t } end
	end
	pcall(function()
		local p = modApi.loadProfile and modApi:loadProfile()
		if type(p) == "table" then out[#out + 1] = { name = "profile", t = p } end
	end)
	return out
end

local function searchValue(itemName)
	local pats = SEARCH_FOR[itemName]
	if pats == nil then return nil end

	local found, where, key
	for _, src in ipairs(searchTables()) do
		for k, v in pairs(src.t) do
			local lk = tostring(k):lower()
			for _, pat in ipairs(pats) do
				if lk:find(pat) and (type(v) == "number" or type(v) == "boolean") then
					if found == nil then found, where, key = v, src.name, tostring(k) end
				end
			end
		end
	end

	if not searched[itemName] then
		searched[itemName] = true
		if found == nil then
			LOGF("ITB Options: nothing in the settings or the profile looks like "
				.. "%s, so its state cannot be read", itemName)
		else
			LOGF("ITB Options: %s read from %s.%s = %s",
				itemName, where, key, tostring(found))
		end
	end
	return found
end

local function rawValue(item)
	local s = settings()
	if s ~= nil and item.key ~= nil then
		local v = s[item.key]
		if v ~= nil then return v end
	end
	return searchValue(item.name)
end

local function stateWords(item)
	local v = pending[item.name]
	if v == nil then v = rawValue(item) end
	if v == nil then return nil end

	if item.plain then return tostring(v) end

	if item.kind == "slider" then
		local maxv = item.max or 1000
		if type(v) == "number" and maxv > 0 then
			return string.format("%d percent", math.floor(v / maxv * 100 + 0.5))
		end
		return tostring(v)
	end

	-- Ticks are stored as 0 or 1, some of them inverted.
	local on
	if type(v) == "boolean" then on = v else on = (tonumber(v) or 0) ~= 0 end
	if item.invert then on = not on end
	return on and "on" or "off"
end

local function logSettings()
	if O.logged then return end
	O.logged = true
	local s = settings()
	if s == nil then LOG("ITB Options: no Settings table") return end

	local kv = {}
	for k, v in pairs(s) do
		kv[#kv + 1] = tostring(k) .. "=" ..
			(type(v) == "table" and "<table>" or tostring(v))
	end
	table.sort(kv)
	LOGF("ITB Options: Settings { %s }", table.concat(kv, " "))
end

-- ---------------------------------------------------------------- focus

local function describe(item)
	local parts = { item.name }

	-- A number on a button is an internal code, not a state: "Select
	-- language, 0 percent" is nonsense, so buttons only report text.
	local words, key = stateWords(item)
	if item.kind == "button" and not item.plain then
		-- A number on a button is an internal code, not a state.
		local raw = rawValue(item)
		words = (type(raw) == "string") and raw or nil
	end

	if words then
		parts[#parts + 1] = words
	elseif item.kind == "check" then
		--[[
			1.53.0: a tick box whose state cannot be found says which way
			to settle it rather than leaving the player stuck. The game
			draws the tick as a picture, so there is nothing else to
			read; pressing Enter and listening for the change is the only
			way, and that does work.
		--]]
		parts[#parts + 1] = "state not readable, press Enter to toggle it and "
			.. "the change will be said"
	end
	if item.kind == "slider" then
		parts[#parts + 1] = "Page up and page down change it"
	end
	return table.concat(parts, ", ")
end

local function focusItem()
	local it = ITEMS[O.focus]
	ITBSpeech.say(describe(it))

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 1.0 end
	ITBSpeech.hover(x, y)
end

function ITBOptions.move(step)
	O.focus = O.focus + step
	if O.focus > #ITEMS then O.focus = 1 end
	if O.focus < 1 then O.focus = #ITEMS end
	focusItem()
end

-- --------------------------------------------------------------- acting

--[[
	2.13.28: the language window is drawn OVER this one and owns the keys.

	    "in the options language screen is not read"

	Part of why: Options_Title stays up behind it, so this reader went on
	walking the options list under a modal the player could not see. Same
	rule as the Mod Content list over the main menu and the results screen
	over the island map - whatever is on top owns the arrows.
--]]
local function visible()
	if ITBScreenText == nil then return false end
	if ITBLanguage ~= nil and ITBLanguage.active then return false end
	if ITBScreenText.visible("Language_Title") then return false end
	return ITBScreenText.visible("Options_Title")
end

local function verifyToggle(item, before)
	reload()
	--[[
		2.13.52: the reload's own value, not the prediction.

		stateWords reads the pending table first, and flipPending has
		just written the predicted value into it - so this check used to
		compare the prediction with the state before the press, which
		always differ, and it confirmed the prediction out loud whatever
		the game had done. A click that missed the box was reported as a
		successful toggle, twice.

		pending is set aside for the length of the read, so what comes
		back is the game's own figure.
	--]]
	local held = pending[item.name]
	pending[item.name] = nil
	local after = stateWords(item)
	if after == nil then
		pending[item.name] = held
	elseif held ~= nil and after ~= nil then
		local predicted = (tonumber(held) or 0) ~= 0
		if item.invert then predicted = not predicted end
		local saidOn = (after == "on")
		if saidOn ~= predicted then
			LOGF("ITB Options: %s - the press was announced as %s and the "
				.. "game says %s, so the game is believed", item.name,
				predicted and "on" or "off", after)
		end
	end
	LOGF("ITB Options: %s clicked, shown as %s -> %s", item.name,
		tostring(before), tostring(after))
	if after ~= nil and after ~= before then
		ITBSpeech.sayf("%s %s", item.name, after)
	elseif after == nil and item.kind == "check" then
		-- Nothing to read back, so at least confirm the press landed.
		ITBSpeech.sayf("%s toggled", item.name)
	end
end

-- Flip the mod's own copy of a tick box, since the game will not report it
-- until the window closes.
local function flipPending(item)
	if item.kind ~= "check" or item.key == nil then return nil end

	local now = stateWords(item)
	if now == nil then return nil end

	local raw = pending[item.name]
	if raw == nil then raw = rawValue(item) end
	local on
	if type(raw) == "boolean" then on = raw else on = (tonumber(raw) or 0) ~= 0 end

	pending[item.name] = (not on) and 1 or 0
	return stateWords(item)
end

function ITBOptions.activate()
	local it = ITEMS[O.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBOptions.move(1) end

	local before = select(1, stateWords(it))

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))

	if it.kind == "button" then
		ITBSpeech.sayf("Selecting %s", it.name)
	else
		local after = flipPending(it)
		if after then
			ITBSpeech.sayf("%s %s", it.name, after)
		else
			ITBSpeech.say("Clicked", false)
		end
	end
	modApi:scheduleHook(700, function() pcall(verifyToggle, it, before) end)
end

--[[
	Slider adjustment. The bar is clicked at a fraction along its track, so
	the new value is read back from Settings afterwards rather than assumed.
	NOT YET VERIFIED: that a click sets the value at that point.
--]]
function ITBOptions.slide(delta)
	local it = ITEMS[O.focus]
	if it.kind ~= "slider" then return false end

	local maxv = it.max or 1000
	-- Step from the mod's own value, not from the saved one, which cannot
	-- change until the window closes.
	local current = pending[it.name]
	if current == nil then current = tonumber(rawValue(it)) end
	if current == nil then current = maxv / 2 end

	local target = current + delta * maxv
	if target < 0 then target = 0 end
	if target > maxv then target = maxv end
	pending[it.name] = target

	local fraction = target / maxv
	local sx = it.x1 + (it.x2 - it.x1) * fraction
	local x, y = ITBSpeech.shotPoint(sx, it.sy)
	ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))
	ITBSpeech.sayf("%s %d percent", it.name, math.floor(fraction * 100 + 0.5))

	LOGF("ITB Options: %s set to %d percent, clicked at %d of the bar",
		it.name, math.floor(fraction * 100 + 0.5), math.floor(sx))
	return true
end

function ITBOptions.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			O.active = visible()
			if O.active and not O.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				O.focus = 0
				pending = {}
				reload()
				pcall(logSettings)
				modApi:scheduleHook(400, function()
					if O.active then
						ITBSpeech.say("Options. Arrows move through the settings, Enter changes one. "
							.. "Page up and page down move the sliders. Close is the last item.", false)
					end
				end)
			end
			O.wasActive = O.active
		end)
	end)

	-- The loader reloads Settings here, so this is where the saved values
	-- are finally knowable.
	modApi.events.onSettingsChanged:subscribe(function(old, neu)
		pcall(function()
			fresh = neu
			pending = {}
			local changed = {}
			local fullWord = nil
			for _, it in ipairs(ITEMS) do
				if it.key and old[it.key] ~= neu[it.key] then
					local words = stateWords(it) or "changed"
					if it.key == "fullscreen" then fullWord = words end
					changed[#changed + 1] = it.name .. " " .. words
				end
			end
			if #changed > 0 then
				ITBSpeech.say("Saved: " .. table.concat(changed, ", "), false)
				LOGF("ITB Options: saved %s", table.concat(changed, ", "))
			end

			--[[
				2.13.52: AND THE WINDOW IS ASKED, BECAUSE THIS FIGURE IS
				NOT THE GAME'S.

				    "it's giving me on when it's really off and off when
				     its full screen"

				Settings.fullscreen is the mod loader's own copy. Its
				F11 handler in modui/root.lua does

				    Settings.fullscreen = 1 - Settings.fullscreen

				as the key goes past, before the game has done anything,
				and its own comment says the game writes the real value
				only when the options menu is dismissed. Flip a stale
				copy once and every reading after it is inverted and
				stays inverted. His 20:02 session is three F11 presses
				in seven seconds with no options menu in sight.

				So the saved figure is still said at once - it is what
				the player pressed for and it is usually right - and the
				window is asked straight after. If the two disagree, the
				window wins and says so, because a borderless window the
				size of the display cannot be stale.
			--]]
			if fullWord ~= nil and ITBSpeech.askFullscreen ~= nil then
				local said = fullWord
				ITBSpeech.askFullscreen(function(isOn)
					if isOn == nil then return end
					local truth = isOn and "on" or "off"
					LOGF("ITB Options: Fullscreen - the setting says %s and "
						.. "the window says %s", said, truth)
					if truth ~= said then
						ITBSpeech.sayf("Correction, fullscreen is %s", truth)
					end
				end)
			end
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not O.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBOptions.move, -1)      return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBOptions.move, 1)       return true
		elseif keycode == SDLKeycodes.HOME then
			O.focus = 0
			pcall(ITBOptions.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			O.focus = 0
			pcall(ITBOptions.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBOptions.activate)      return true
		elseif keycode == SDLKeycodes.PAGEUP then
			pcall(ITBOptions.slide, 0.1)    return true
		elseif keycode == SDLKeycodes.PAGEDOWN then
			pcall(ITBOptions.slide, -0.1)   return true
		end
		return false
	end)

	LOG("ITB Options: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBOptions.review = {
	items = function() return ITEMS end, words = describe,
	-- Page Up and Down move the slider he is standing on, as before.
	ownsPageKeys = function()
		local it = ITEMS[ITBOptions.focus]
		return it ~= nil and it.kind == "slider"
	end,
}

return ITBOptions
