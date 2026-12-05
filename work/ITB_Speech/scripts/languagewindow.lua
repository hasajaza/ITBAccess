-- ITB Access - the language window (2.13.28)
--
--[[
	    "in the options language screen is not read"

	His 15:42 log, exactly:

	    15:42:39  window [Language_Title] shown
	    15:42:39  new text burst of 18 strings: Language | English |
	              简体中文 | 繁體中文 | Français | Deutsch | Italiano |
	              Polski | Português (Brasil) | Русский | ...
	    15:42:39  ITB Options: Select language clicked, shown as nil -> nil

	So the window opened, the mod saw every word in it, and had no module
	to do anything with them. Worse, the options reader stayed active
	underneath: this window is drawn over Options, Options_Title is still
	up, and the arrows went on walking the options list behind a modal
	nobody could see.

	WHAT THIS CAN AND CANNOT DO. The rows can be READ: screentext records
	the order the game drew each string, so the list comes out top to
	bottom from the game itself, in whatever order this build draws it,
	with no table of languages here to go stale.

	The rows cannot yet be PRESSED. The game draws this window from C++
	and declares nothing about it - there is no Language key anywhere in
	scripts/images.lua, no Button and no Box - so the mod has no position
	for any row and will not invent one. Enter says so, and says the two
	things that do work today: the screen-reader cursor with Shift+F9,
	and F9 to save a screenshot, which is all it takes to measure this
	window once and for all.

	That is the honest state of it, and it is a great deal better than
	silence over a modal window.
--]]

ITBLanguage = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local L = ITBLanguage

--[[
	Every language the game has a string for (text.lua 1115-1131). This is
	not a list of positions and not an order: it is only how a drawn string
	is recognised as a language row rather than as the window's title or
	something behind it.
--]]
local IDS = {
	Language_English = true,
	Language_Chinese_Simplified = true,
	Language_Chinese_Traditional = true,
	Language_French = true,
	Language_German = true,
	Language_Italian = true,
	Language_Polish = true,
	Language_Portuguese_Brazil = true,
	Language_Russian = true,
	Language_Spanish = true,
	Language_Spanish_LatAm = true,
	Language_Japanese = true,
	Language_Korean = true,
	Language_Swedish = true,
	Language_Thai = true,
	Language_Turkish = true,
	Language_Arabic = true,
}

local function visible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Language_Title")
end

--[[ The rows on screen now, in the order the game drew them. --]]
local function rows()
	local out = {}
	if ITBScreenText == nil then return out end
	for _, e in pairs(ITBScreenText.prev or {}) do
		if type(e.id) == "string" and IDS[e.id]
			and type(e.text) == "string" and e.text ~= "" then
			out[#out + 1] = { id = e.id, text = e.text,
			                  order = e.order or 0 }
		end
	end
	table.sort(out, function(a, b) return a.order < b.order end)
	return out
end
ITBLanguage.rowsForTest = rows

local function announce()
	local list = rows()
	if #list == 0 then
		ITBSpeech.say("Language. The list could not be read. "
			.. "F8 reads the screen.", false)
		LOG("ITB Language: the window is up but no language row was drawn")
		return
	end
	LOGF("ITB Language: %d row(s) in the order the game drew them: %s",
		#list, table.concat((function()
			local n = {}
			for _, r in ipairs(list) do n[#n + 1] = r.text end
			return n
		end)(), " | "))
	ITBSpeech.sayf("Language. %d choices. Up and down read them. "
		.. "Escape closes this window.", #list)
end

local function focusItem()
	local list = rows()
	if #list == 0 then return end
	if L.focus < 1 then L.focus = #list end
	if L.focus > #list then L.focus = 1 end
	local r = list[L.focus]
	ITBSpeech.sayf("%s, %d of %d", r.text, L.focus, #list)
end

function ITBLanguage.move(step)
	local list = rows()
	if #list == 0 then
		ITBSpeech.say("Nothing to move through here", false)
		return
	end
	L.focus = L.focus + step
	focusItem()
end

--[[
	2.13.28: this says what it cannot do, rather than clicking somewhere.

	The rule this mod is held to is that the game decides and the mod
	reports. A press here would be the mod inventing a position for a row
	the game declares nothing about, which is how the display-scaling
	faults were made in the first place.
--]]
function ITBLanguage.activate()
	local list = rows()
	local name = (list[L.focus] and list[L.focus].text) or "that row"
	LOGF("ITB Language: Enter on %s - this window has no position the "
		.. "game will give up, so nothing was clicked", tostring(name))
	ITBSpeech.sayf("%s cannot be pressed yet. This window is drawn without "
		.. "telling the mod where its rows are. Put your screen reader's "
		.. "cursor on the row and press shift F9 to click there. "
		.. "F9 saves a screenshot, which is what it takes to measure this "
		.. "window properly.", name)
end

function ITBLanguage.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			L.active = visible()
			if L.active and not L.wasActive then
				L.focus = 0
				modApi:scheduleHook(600, function()
					if L.active then pcall(announce) end
				end)
			end
			L.wasActive = L.active
		end)
	end)

	--[[
		The arrows and Enter, and nothing else. Escape belongs to the
		game, which closes this window itself - the same rule the Yes/No
		dialog is held to.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if not L.active then return false end
		if keycode == SDLKeycodes.UP then
			pcall(ITBLanguage.move, -1)       return true
		elseif keycode == SDLKeycodes.DOWN then
			pcall(ITBLanguage.move, 1)        return true
		elseif keycode == SDLKeycodes.RETURN
			or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBLanguage.activate)       return true
		end
		return false
	end)

	LOG("ITB Language: installed")
end

return ITBLanguage
