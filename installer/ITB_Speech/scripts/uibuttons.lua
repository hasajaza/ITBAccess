-- ITB Access - the game's button registry (0.82.0)
--
-- The game builds its buttons in Lua (scripts/images.lua) into a global
-- Buttons table. The 0.81.0 probe showed what that is worth:
--
--   * 114 buttons, every one with a rect
--   * the objects are userdata with no readable fields, so their labels
--     come from images.lua, which parses to 93 of them
--   * the rects are live and exact: the pause menu reported
--     escape_continue at (402,197) 175x50, whose centre is (489,222) -
--     the same point measured by hand from a screenshot
--
-- So a button whose label is currently being drawn can be found and
-- pressed with no measurement at all, at any resolution.
--
-- Two limits the probe also showed, both handled here:
--   * some entries keep a stale (0,0) position - victory_done, hangar_back
--   * some screens have no entries at all, the main menu among them
-- In both cases this module reports nothing and the caller falls back to
-- whatever it did before.

ITBUiButtons = {
	labels = nil,     -- Buttons key -> label text id
}

local B = ITBUiButtons

local function parseLabels()
	local out, n = {}, 0
	local f = io.open("scripts/images.lua", "r")
	if f == nil then return out, 0 end

	for line in f:lines() do
		local key, rest = line:match('Buttons%s*%[%s*"([^"]+)"%s*%]%s*=%s*Button%s*%((.*)')
		if key and rest then
			local label = rest:match('"([^"]*)"')
			if label and label ~= "" then
				out[key] = label
				n = n + 1
			end
		end
	end
	f:close()
	return out, n
end

function ITBUiButtons.load()
	if B.labels ~= nil then return end
	local labels, n = parseLabels()
	B.labels = labels
	LOGF("ITB UiButtons: %d button labels loaded", n)
end

--[[
	Is this rect usable?

	A stale entry keeps its size but sits at (0,0), which is where the
	victory screen's CONTINUE and the hangar's Back button were found. A
	rect at the very corner is not trusted.
--]]
local function usable(x, y, w, h)
	if type(x) ~= "number" or type(w) ~= "number" then return false end
	if w <= 0 or h <= 0 then return false end
	if x <= 0 and y <= 0 then return false end
	return x < ScreenSizeX() and y < ScreenSizeY()
end

local function rectOf(btn)
	local ok, x, y, w, h = pcall(function()
		return btn.pos.x, btn.pos.y, btn.hitstats.w, btn.hitstats.h
	end)
	if ok then return x, y, w, h end
	return nil
end

--[[
	Every button whose label is on screen right now, with its rect.
	Sorted the way they are laid out: top to bottom, then left to right.
--]]
function ITBUiButtons.visible()
	ITBUiButtons.load()

	local buttons = rawget(_G, "Buttons")
	if type(buttons) ~= "table" or ITBScreenText == nil then return {} end

	local drawn = {}
	for _, e in pairs(ITBScreenText.prev or {}) do
		if type(e.id) == "string" then drawn[e.id] = e.text end
	end

	local found, seen = {}, {}
	for key, btn in pairs(buttons) do
		local label = B.labels[key]
		local words = label and drawn[label]
		if words and not seen[words] then
			local x, y, w, h = rectOf(btn)
			if usable(x, y, w, h) then
				seen[words] = true
				found[#found + 1] = {
					key = key, label = label, text = words,
					x = x, y = y, w = w, h = h,
					cx = math.floor(x + w / 2 + 0.5),
					cy = math.floor(y + h / 2 + 0.5),
				}
			end
		end
	end

	table.sort(found, function(a, b)
		if math.abs(a.y - b.y) > 8 then return a.y < b.y end
		return a.x < b.x
	end)
	return found
end

--[[
	One button by its exact key.

	1.65.0. byLabel finds a button by the WORDS on it, and words are not
	unique: "UNDO" belongs to upgrade_undo on the mech screen and to
	upgrade_armory_undo in the armory, and byLabel returns whichever
	sorts higher on screen - the armory one. The log caught it exactly:
	"pressed upgrade_armory_undo (UNDO) at (1140,456)", and three seconds
	later the mech screen was gone. A screen that knows which button it
	means should be able to say so.
--]]
function ITBUiButtons.byKey(key)
	ITBUiButtons.load()
	local buttons = rawget(_G, "Buttons")
	if type(buttons) ~= "table" or ITBScreenText == nil then return nil end

	local btn = buttons[key]
	if btn == nil then return nil end

	--[[
		Not built on visible(): that list drops a button whose words
		another button has already used, which is precisely the case here
		- it keeps one UNDO and throws the other away. The key names the
		button exactly, so only two things are checked, that its label is
		on screen and that its rectangle is real.
	--]]
	local label = B.labels[key]
	local words = nil
	for _, e in pairs(ITBScreenText.prev or {}) do
		if type(e.id) == "string" and e.id == label then words = e.text end
	end
	if words == nil then return nil end

	local x, y, w, h = rectOf(btn)
	if not usable(x, y, w, h) then return nil end

	return {
		key = key, label = label, text = words,
		x = x, y = y, w = w, h = h,
		cx = math.floor(x + w / 2 + 0.5),
		cy = math.floor(y + h / 2 + 0.5),
	}
end

--[[
	The same button, without requiring its words on THIS frame (1.99.0).

	byKey asks whether the label was drawn, and ITBScreenText.prev holds
	only the ids the game fetched in the last frame. The game caches its
	combat HUD text, so Button_UndoTurn is fetched when the HUD changes
	and not again - which is how the 12 October log produced both of
	these, twenty-five minutes apart in the same mission:

		22:03:40  text burst ... UNDO MOVE | RESET TURN | End Turn ...
		22:04:00  the RESET TURN button is not on screen to press

	The button never went anywhere. For a button on a screen the caller
	already knows it is looking at, the registry rect is the better
	answer: the probe reads it live, and it matched a hand measurement to
	the pixel. text is whatever was last seen, or nil.
--]]
function ITBUiButtons.liveByKey(key)
	ITBUiButtons.load()
	local buttons = rawget(_G, "Buttons")
	if type(buttons) ~= "table" then return nil end

	local btn = buttons[key]
	if btn == nil then return nil end

	local x, y, w, h = rectOf(btn)
	if not usable(x, y, w, h) then return nil end

	local label = B.labels[key]
	local words = nil
	if ITBScreenText then
		for _, e in pairs(ITBScreenText.prev or {}) do
			if type(e.id) == "string" and e.id == label then words = e.text end
		end
	end

	return {
		key = key, label = label, text = words,
		x = x, y = y, w = w, h = h,
		cx = math.floor(x + w / 2 + 0.5),
		cy = math.floor(y + h / 2 + 0.5),
	}
end

-- The rect of one button by its label text id, or nil.
function ITBUiButtons.byLabel(labelId)
	for _, e in ipairs(ITBUiButtons.visible()) do
		if e.label == labelId then return e end
	end
	return nil
end

--[[
	Press a button. Its rect is in the game's own coordinates, which is
	what the click command already expects, so nothing is converted.
--]]
--[[
	Buttons whose registry rectangle does not match where they are drawn.

	1.66.0. Almost every entry is exact - SPEND REPUTATION and LEAVE
	ISLAND came out right to the pixel - but the promotion panel's
	Understood is 135 pixels out, and a click there lands in the panel's
	body text and does nothing. It was pressed three times in one session
	with no effect and no complaint.

	The position here was measured on a 1920 x 1080 screenshot of that
	panel, and is converted the same way every other measured position in
	this mod is. An entry belongs in this table only with a measurement
	behind it.
--]]
local MEASURED = {
	-- the promotion panel's Understood, centre of its frame
	--[[
		2.13.26: family, because these three are not on the same screen.

		The promotion panel is Point(ScreenSizeX()/2 - 200,
		ScreenSizeY()/2 - 125), which is centred; UNDO MOVE and RESET
		TURN hang off UI_Box, which is not. 2.13.25 sent all three
		through the combat conversion and so moved this one by the
		combat box's own origin - 93 pixels at 1536 x 865 - on a panel
		that was right. Each entry now names its own anchor.
	--]]
	pilot_news_done = { sx = 1000, sy = 736, family = "centre" },

	--[[
		2.6.0: UNDO MOVE, measured off a 1920x1080 screenshot.

		The registry rect for this one is wrong in x, and by just enough
		to matter. On 13 October the three-gesture probe aimed at the
		centre the registry gave - render (233,88), screen (350,132) -
		and all three gestures "did nothing". They did nothing because
		they landed OUTSIDE the button: scanning the screenshot for the
		button's own frame puts it at

			x 353..509, y 87..176   (screen, 1920x1080)

		so the click went three pixels past its left edge, at the right
		height. The registry's y is right to a pixel (87 and 176); only
		the x is off.

		Centre of the real frame, then: (431, 131).
	--]]
	undo = { sx = 431, sy = 131, family = "combat" },

	--[[
		RESET TURN, measured the same way: frame at x 665..851,
		y 15..74, centre (758,44).

		The registry's centre for this one, screen (783,45), is already
		inside the drawn frame, so this is a smaller correction than
		UNDO MOVE's - but UNDO MOVE proved the registry can be wrong
		about these buttons by enough to miss entirely, and the centre
		of the frame the game actually draws is the better aim.
	--]]
	undoTurn = { sx = 758, sy = 44, family = "combat" },
}

--[[
	Where to aim for this button, in render coordinates.

	The registry rect is right for almost every button and wrong for a
	few, so a measured point wins when there is one. Shared rather than
	buried inside press(), because the 13 October probe clicked
	entry.cx/cy directly and spent a whole test landing three pixels
	outside UNDO MOVE.
--]]
function ITBUiButtons.aimPoint(entry)
	if entry == nil then return nil, nil end

	local fix = MEASURED[tostring(entry.key or "")]
	if fix then
		--[[ 2.13.25: UNDO MOVE is written as Location["combat_morale_bar"]
		     + (387,-5), and combat_morale_bar is UI_Box + (65,15), so this
		     measurement belongs to the combat box and not to the screen's
		     centre. At 1536 x 865 the centred answer was 25 pixels below
		     the button's bottom edge. 2.13.26 takes the anchor from the
		     entry, because the promotion panel in the same table is
		     centred. --]]
		local x, y = (ITBAim ~= nil and ITBAim.convert)
			and ITBAim.convert(fix.sx, fix.sy, fix.family)
			or ITBSpeech.shotPoint(fix.sx, fix.sy)
		local cx, cy = math.floor(x + 0.5), math.floor(y + 0.5)
		LOGF("ITB UiButtons: %s has a bad rectangle, aiming at the measured "
			.. "point (%d,%d) instead of (%d,%d)",
			tostring(entry.key), cx, cy, entry.cx, entry.cy)
		return cx, cy
	end

	return entry.cx, entry.cy
end

function ITBUiButtons.press(entry)
	if entry == nil then return false end

	local cx, cy = ITBUiButtons.aimPoint(entry)

	ITBSpeech.click(cx, cy)
	LOGF("ITB UiButtons: pressed %s (%s) at (%d,%d)",
		entry.key, tostring(entry.text), cx, cy)

	--[[
		Reset Turn and Undo Move put the mechs back, and the mod keeps
		its own record of which mech has already moved - "movement
		spent" is not readable from the game. That record has to be
		cleared with them, or the mod goes on refusing moves the game
		would now allow.

		Checked afterwards as well as cleared, because a click that
		misses leaves everything as it was and the player deserves to
		know which happened.
	--]]
	local key = tostring(entry.key or "")
	if key == "undoTurn" or key == "undo" then
		--[[
			1.97.0: RESET TURN reaches the same place whether it is
			clicked here or pressed as a hotkey, so the report belongs in
			one place. ITBHotkeys watches for the engine's PostLoadGame,
			which is what a reset actually is, and this only tells it that
			one was asked for.
		--]]
		if key == "undoTurn" and ITBHotkeys then
			ITBHotkeys.resetAsked = os.clock()
		end

		if ITBWeapons and ITBWeapons.clearMoved then
			pcall(ITBWeapons.clearMoved, nil)
			LOGF("ITB UiButtons: %s pressed, the mod's moved-this-turn record is cleared", key)
		end

		modApi:scheduleHook(900, function()
			pcall(function()
				local active, total = 0, 0
				for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
					local p = Board:GetPawn(id)
					if p then
						total = total + 1
						local ok, a = pcall(function() return p:IsActive() end)
						if ok and a then active = active + 1 end
					end
				end
				LOGF("ITB UiButtons: after %s, %d of %d mechs can act", key, active, total)
				if total > 0 and active == 0 then
					ITBSpeech.say("That did not take. Your mechs still cannot act.", false)
				end
			end)
		end)
	end

	return true
end

--[[
	Buttons on screen that a screen's own module does not already offer.

	A module that owns a screen hides everything the generic reader would
	otherwise find, so a button the game adds later is invisible: securing
	an island adds SPEND REPUTATION and LEAVE ISLAND to the island map, and
	neither could be reached. Any module can call this and append what
	comes back, so new buttons appear by themselves.

	known is a set of labels already covered, keyed by the button's text.
--]]
function ITBUiButtons.extras(known)
	local out = {}
	for _, e in ipairs(ITBUiButtons.visible()) do
		if not (known and known[e.text]) then
			out[#out + 1] = {
				kind = "gamebutton",
				name = e.text,
				entry = e,
			}
		end
	end
	return out
end

return ITBUiButtons
