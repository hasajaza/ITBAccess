--[[
	ITB Speech - the game's Hotkeys screen.

	2.13.0: "make the hot keys screen accessible"

	Options, then Edit Hotkeys. Until now no module owned it, so all the
	automatic reader could do was say the whole thing in one breath. From
	his 19:27 log:

	    window [Hotkeys_Title] shown
	    new text burst of 23 strings: Hotkeys | Mute Volume | Undo Move |
	    Reset Turn | Select Mech 1 | Select Mech 2 | Select Mech 3 |
	    Select Deployed 1 | Select Deployed 2 | Select Deployed 3 |
	    Select Mission Unit 1 | Select Mission Unit 2 | Cycle Units |
	    Deselect / Disarm Weapon | Info Overlay | Attack Order Overlay |
	    Weapon 1 | Weapon 2 | Repair | End Turn | Toggle Fullscreen |
	    Reset to Defaults | Confirm Hotkeys

	Twenty-three strings with no keys in them, which is the one thing the
	screen exists to show.

	The twenty actions below are not a guess. text.lua lists them in that
	exact order from line 1007 - Mute_Title, Undo_Title, Reset_Title and
	so on - and the same log names all twenty HOTKEY constants the game
	has bound:

	    the game has 20 key(s) bound: 100=SELECT_MECH3
	    102=SELECT_DEPLOYED1 ... 9=CYCLE_UNITS

	Every one of those twenty names is used exactly once here, so the
	pairing of label to constant is settled by two independent lists
	rather than by matching names that look alike.

	The key itself is read live from Settings.hotkeys through the HOTKEY
	enum, which is the player's own binding and not a copy of the
	defaults - the same table reportKeyClashes reads.
--]]

ITBHotkeyScreen = {}
local H = ITBHotkeyScreen

H.active  = false
H.focus   = 0
H.waiting = nil        -- the action we have asked him to press a key for

--[[
	Label text id, and the HOTKEY constant it binds. In the order the
	game draws them; see the note above for where both halves come from.
--]]
local ACTIONS = {
	{ "Mute_Title",         "MUTE" },
	{ "Undo_Title",         "UNDO_MOVE" },
	{ "Reset_Title",        "RESET_TURN" },
	{ "SelectMech1_Title",  "SELECT_MECH1" },
	{ "SelectMech2_Title",  "SELECT_MECH2" },
	{ "SelectMech3_Title",  "SELECT_MECH3" },
	{ "SelectDeploy1_Title","SELECT_DEPLOYED1" },
	{ "SelectDeploy2_Title","SELECT_DEPLOYED2" },
	{ "SelectDeploy3_Title","SELECT_DEPLOYED3" },
	{ "SelectMission1_Title","SELECT_MISSION_UNIT1" },
	{ "SelectMission2_Title","SELECT_MISSION_UNIT2" },
	{ "Cycle_Title",        "CYCLE_UNITS" },
	{ "Deselect_Title",     "DESELECT_WEAPON" },
	{ "Info_Title",         "INFO_OVERLAY" },
	{ "Overlay_Title",      "ATTACK_ORDER_OVERLAY" },
	{ "Weapon1_Title",      "WEAPON1" },
	{ "Weapon2_Title",      "WEAPON2" },
	{ "Repair_Title",       "REPAIR" },
	{ "EndTurn_Title",      "END_TURN" },
	{ "Fullscreen_Title",   "TOGGLE_FULLSCREEN" },
}

--[[
	The two buttons under the list. Their words come from the engine, not
	from any Lua file in the game or the loader - grepping both finds
	nothing - so they are matched by what the game actually drew and the
	id it drew them under is written to the log, for a later version to
	use directly.
--]]
local BUTTON_WORDS = { "reset to defaults", "confirm hotkeys" }

local function windowVisible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Hotkeys_Title")
end

local function textOf(id)
	if ITBScreenText == nil or ITBScreenText.raw == nil then return nil end
	local ok, t = pcall(ITBScreenText.raw, id)
	if ok and type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

--[[ Whatever the game drew for the two buttons, found by its words. --]]
local function buttonsOnScreen()
	local found = {}
	if ITBScreenText == nil or type(ITBScreenText.prev) ~= "table" then
		return found
	end
	for id, e in pairs(ITBScreenText.prev) do
		if type(e) == "table" and type(e.text) == "string" then
			local low = e.text:lower()
			for n, want in ipairs(BUTTON_WORDS) do
				if low:find(want, 1, true) then
					found[n] = { id = id, text = e.text }
				end
			end
		end
	end
	return found
end

function ITBHotkeyScreen.items()
	local list = {}
	for i, a in ipairs(ACTIONS) do
		list[#list + 1] = {
			kind = "action",
			index = i,
			label = textOf(a[1]) or a[1],
			hotkey = a[2],
			descId = (a[1]:gsub("_Title$", "_Description")),
		}
	end

	local buttons = buttonsOnScreen()
	for n, want in ipairs(BUTTON_WORDS) do
		local b = buttons[n]
		list[#list + 1] = {
			kind = "button",
			which = n,
			label = (b ~= nil and b.text) or
				(n == 1 and "Reset to Defaults" or "Confirm Hotkeys"),
			id = b ~= nil and b.id or nil,
		}
	end
	return list
end

--[[ What an item says when you reach it. --]]
local function phraseFor(it)
	if it.kind == "button" then return it.label end

	local code = nil
	if ITBHotkeys and ITBHotkeys.binding then
		local ok, c = pcall(ITBHotkeys.binding, it.hotkey)
		if ok then code = c end
	end

	local word = "not bound"
	if code ~= nil and ITBHotkeys and ITBHotkeys.keyWord then
		local ok, w = pcall(ITBHotkeys.keyWord, code)
		if ok and type(w) == "string" then word = w end
	end

	local parts = { string.format("%s, %s", it.label, word) }
	local d = textOf(it.descId)
	if d ~= nil then parts[#parts + 1] = d end
	return table.concat(parts, ". ")
end

ITBHotkeyScreen.phraseFor = phraseFor

local function focusItem()
	local list = ITBHotkeyScreen.items()
	if #list == 0 then return end
	if H.focus < 1 then H.focus = 1 end
	if H.focus > #list then H.focus = #list end

	local it = list[H.focus]
	ITBSpeech.sayf("%d of %d. %s", H.focus, #list, phraseFor(it))
end

function ITBHotkeyScreen.move(step)
	local list = ITBHotkeyScreen.items()
	if #list == 0 then return end
	H.focus = H.focus + step
	if H.focus < 1 then H.focus = #list end
	if H.focus > #list then H.focus = 1 end
	focusItem()
end

--[[
	2.13.0: READING IS CERTAIN; PRESSING A ROW IS NOT, SO IT SAYS SO.

	Every label and every key above comes from the game's own tables, so
	reading this screen needs no measurement and cannot be wrong about
	what is bound.

	Pressing a row is another matter. The rows are drawn inside
	Boxes.escape_hotkeys_box, which his log reports as (90,110) 1100x450,
	and nothing in the game's Lua says how tall a row is or whether the
	twenty are in one column or two. Rather than invent a row height -
	which is how 2.11.97 came to name pilots that were not there - this
	asks the game where the box is, works out a row from it, says plainly
	that it is a first attempt, and writes both the box and the point to
	the log so his next run settles it.
--]]
function ITBHotkeyScreen.rowPoint(index, count)
	--[[
		2.13.1: THE BOX WAS THERE; THE TYPE CHECK WAS WRONG.

		His 20:33 log, three presses in a row:

		    ITB HotkeyScreen: the game has no Boxes.escape_hotkeys_box,
		    so no row can be pressed

		It has one. Two minutes later in the same session, uiprobe read
		the very same table and printed it:

		    ITB UiProbe: 65 Boxes entr(ies) with a position: ...
		    escape_hotkeys_box (90,110) 1100x450 | ...

		The difference is that this asked for type(box) == "table" and
		uiprobe asks for nothing - it just reads the fields inside a
		pcall. The game's UI objects are not all Lua tables: the same
		probe says "a Button is a userdata; fields (not listable)". A
		box that is userdata answers box.x perfectly well and fails
		type(box) == "table" every time.

		So the fields are read the way uiprobe reads them, and the
		message now says which of the two things actually went wrong
		instead of blaming a missing box for a failed type check.
	--]]
	local boxes = rawget(_G, "Boxes")
	if boxes == nil then
		return nil, nil, "there is no Boxes table on this install"
	end

	local box = nil
	pcall(function() box = boxes.escape_hotkeys_box end)
	if box == nil then
		return nil, nil, "Boxes has no escape_hotkeys_box"
	end

	local x0, y0, w, h
	local okRead = pcall(function()
		x0 = box.x
		y0 = box.y
		w = (type(box.w) == "function") and box:w() or box.w
		h = (type(box.h) == "function") and box:h() or box.h
	end)
	if not okRead or type(x0) ~= "number" or type(y0) ~= "number"
		or type(w) ~= "number" or type(h) ~= "number" then
		return nil, nil, string.format(
			"escape_hotkeys_box is a %s whose x,y,w,h read as %s,%s,%s,%s",
			type(box), tostring(x0), tostring(y0), tostring(w), tostring(h))
	end
	box = { x = x0, y = y0 }

	-- A header line at the top, then the rows evenly down the rest.
	local top  = box.y + math.floor(h * 0.12)
	local span = h - (top - box.y)
	local step = span / math.max(count, 1)
	local y    = math.floor(top + step * (index - 0.5))
	local x    = math.floor(box.x + w * 0.5)
	return x, y, string.format("box (%d,%d) %dx%d", box.x, box.y, w, h)
end

function ITBHotkeyScreen.activate()
	local list = ITBHotkeyScreen.items()
	local it = list[H.focus]
	if it == nil then return end

	local x, y, where = ITBHotkeyScreen.rowPoint(H.focus, #list)
	if x == nil then
		LOGF("ITB HotkeyScreen: no row can be pressed - %s",
			tostring(where))
		ITBSpeech.say("This build cannot press a row on this screen. "
			.. "Reading works; use the mouse to change a key.", false)
		return
	end

	LOGF("ITB HotkeyScreen: pressing item %d of %d (%s) at render (%d,%d), "
		.. "%s - UNVERIFIED, report whether it landed", H.focus, #list,
		it.label, x, y, where)

	pcall(ITBSpeech.click, x, y)

	if it.kind == "action" then
		H.waiting = it
		ITBSpeech.say(string.format(
			"Press the new key for %s. Escape cancels.", it.label), false)

		-- Say what it became, once the game has had time to take it.
		local mine = it
		modApi:scheduleHook(1200, function()
			if H.waiting ~= mine then return end
			H.waiting = nil
			if not H.active then return end
			local now = phraseFor(mine)
			LOGF("ITB HotkeyScreen: after the press, %s", now)
			ITBSpeech.say(now, false)
		end)
	else
		ITBSpeech.say(it.label .. " pressed.", false)
	end
end

function ITBHotkeyScreen.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local open = windowVisible()
			if open ~= H.active then
				H.active = open
				H.focus = 0
				H.waiting = nil
				if open then
					--[[ The panel is twenty-three strings long and the
					     automatic reader would say all of it before the
					     first arrow press. See ITBScreenText.hush. --]]
					if ITBScreenText and ITBScreenText.hush then
						ITBScreenText.hush(2.0)
					end

					local list = ITBHotkeyScreen.items()
					local ids = {}
					for _, b in ipairs(list) do
						if b.kind == "button" and b.id then
							ids[#ids + 1] = b.id
						end
					end
					LOGF("ITB HotkeyScreen: opened, %d item(s); the two "
						.. "buttons were drawn as %s", #list,
						#ids > 0 and table.concat(ids, ", ") or "nothing "
						.. "this module could find")

					ITBSpeech.say(string.format(
						"Hotkeys. %d actions and 2 buttons. Arrows move, "
						.. "Enter changes the key under the cursor, "
						.. "Escape goes back.", #ACTIONS), false)
				else
					LOG("ITB HotkeyScreen: closed")
				end
			end
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not H.active then return false end

		--[[ While the game is waiting for the new key, every key belongs
		     to the game. Taking one here would bind the mod's own arrow
		     to the action he was trying to set. --]]
		if H.waiting ~= nil then
			if keycode == SDLKeycodes.ESCAPE then H.waiting = nil end
			return false
		end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBHotkeyScreen.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBHotkeyScreen.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			H.focus = 0
			pcall(ITBHotkeyScreen.move, 1)    return true
		elseif keycode == SDLKeycodes.END then
			H.focus = 0
			pcall(ITBHotkeyScreen.move, -1)   return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBHotkeyScreen.activate)   return true
		end
		-- Escape closes the screen; it is the game's.
		return false
	end)

	LOG("ITB HotkeyScreen: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBHotkeyScreen.review = {
	items = function() return ITBHotkeyScreen.items() end,
	words = phraseFor,
}
