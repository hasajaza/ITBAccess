--[[
	The tips of the tutorial, yellow boxes that the game shows on the maps, in
	battle and in the window for the upgrades.

	Most of them wait to be read and are closed with the A button. Until then
	nothing else can be done, so such a tip is a screen of its own. Others ask
	for a certain step, for example to open the window with the upgrades, and
	go away when it is taken. Those are said once, and the screen below stays
	as it is.

	The tips speak of controller buttons. Here the keys of the mod are put in
	their place.
--]]
local A = ...

local T = {}
A.tips = T

-- in the object of a tip: it waits for a step; the tile that it points to,
-- and the board of that tile, 0 for a tip about something else; its name; it
-- is being closed
local WAITS, X, Y, BOARD, NAME, CLOSING = 0x2ac, 0x3c, 0x40, 0x300, 0x294, 0x44
local SIZE = 0x304

--[[
	How the game calls the four buttons that its tips name, with the kinds of
	controllers it knows. The Triangle of a PlayStation is a Greek letter.
--]]
local LETTERS = {
	{ "choose", "A", "X" }, { "y_button", "Y", "\206\148" }, { "info", "LB", "L1", "L" }, { "next_page", "RT", "R2", "ZR" },
}

-- Two of the buttons do something else in a battle, for which the game has
-- keys of its own: the end of the turn and the first weapon, by their numbers.
local IN_BATTLE = { y_button = 22, next_page = 19 }

local function key_for(action)
	local index = A.board.now() and IN_BATTLE[action]
	return index and A.game.hotkey(index) or A.actions.key_name(action)
end

-- new is a function: most tips name no button, and then no key is looked up.
-- It gets the text before that place and returns the new words and, when
-- something before them has to change as well, that text.
local function put_in_place(text, old, new)
	local from, to = text:find(old, 1, true)
	while from do
		local before = text:sub(1, from - 1)
		local words, changed = new(before)
		before = (changed or before) .. words
		text = before .. text:sub(to + 1)
		from, to = text:find(old, #before + 1, true)
	end
	return text
end

--[[
	The game shows its boxes with information for as long as a button is held:
	"Hold down the LB Button to get more information". The key of the mod reads
	them after one press.
--]]
local HOLD = { "[Hh]old down the $", "[Hh]old down $", "[Hh]old $" }

local function key_words(before, key)
	for _, words in ipairs(HOLD) do
		local from = before:find(words)
		if from then
			local press, kept = A.text("press_key", key), before:sub(1, from - 1)
			return before:sub(from, from) == "H" and A.capital(press) or press, kept
		end
	end
	return A.text("key", key)            -- "Press the Space key"
end

function T.with_keys(text)
	for _, entry in ipairs(LETTERS) do
		for i = 2, #entry do
			local button = A.game_text("Button_Gamepad_Name", entry[i])
			if button then
				text = put_in_place(text, button, function(before) return key_words(before, key_for(entry[1])) end)
			end
		end
	end
	return put_in_place(text, "[Left Stick]", function() return A.text("arrow_keys") end)
end

-- "here" in a tip of the battle is the tile that its arrow points to
local function tile_of(object)
	local peek = A.game.peek
	if (peek("u", object, BOARD) or 0) == 0 then return nil end
	local x, y = peek("d", object, X), peek("d", object, Y)
	return A.board.inside(x, y) and A.tiles.name(x, y) or nil
end

-- These advise to undo the move. The game shows a button for that, and here
-- is its key.
local UNDO, UNDO_KEY = { Tutorial_CombatUndo = true, Tutorial_WaterUndo = true }, 2

--[[
	In a battle the game leaves a tip out as long as somebody speaks, and while
	the Vek act. The tip is still there: the pointer on the board does not
	move, and button A would close it unseen. So the tip that was on the screen
	stays the current one all that time. It also does when one more follows,
	until that one has opened and has its words.
--]]
local shown = nil

-- the tip that the battle has, on the screen or not: its name, whether A
-- closes it, whether it is being closed already, and whether one more follows
local function in_battle()
	local battle = A.board.now()
	local at = battle and battle.tip
	if not at then return nil end
	local peek = A.game.peek
	return peek("s", at, NAME) or "", peek("b", at, WAITS) == 0, peek("b", at, CLOSING) == 1, battle.tip_end - at > SIZE
end

--[[
	The tip on the screen: view, name, title, lines, tile, nil for one that
	points to no tile, and closes, true when A closes it.
--]]
function T.current()
	local view = A.scene.view("Tutorial")
	local box = view and view.box
	if not box then
		local name, _, closing, more = in_battle()
		local stays
		if closing then stays = more else stays = view ~= nil or shown and shown.name == name end
		if not name or not stays then shown = nil end
		return shown
	end
	local name, lines = A.game.peek("s", view.object, NAME) or "", {}
	for i, line in ipairs(box.lines) do lines[i] = T.with_keys(line) end
	if UNDO[name] then lines[#lines + 1] = A.game.hotkey(UNDO_KEY) .. ": " .. A.keys.game_key_name(UNDO_KEY) end
	shown = {
		view = view, name = name, title = box.title, lines = lines, tile = tile_of(view.object),
		closes = A.game.peek("b", view.object, WAITS) == 0,
	}
	return shown
end

-- True while the pointer of the battle waits for a tip to be closed.
function T.holds_pointer()
	local _, closes = in_battle()
	return closes == true
end

-- True when there is a tip that nobody has seen yet.
function T.to_come()
	local _, closes, closing = in_battle()
	return closes == true and not closing and T.current() == nil
end

-- "Tip: ..." or "Tip at E5: ..."
local function called(tip, words)
	if tip.tile then return A.text("tip_at", tip.tile, words) end
	return A.text("tip", words)
end

-- the tip as one text, nil without one
function T.line()
	local tip = T.current()
	return tip and called(tip, A.join { tip.title or "", unpack(tip.lines) }) or nil
end

-- The tip that waits for a step, as one text: it stays on the screen while
-- the player does something else.
function T.standing()
	local tip = T.current()
	return tip and not tip.closes and T.line() or nil
end

local function hints(context)
	return A.window.hint_lines(context.view)
end

-- True once Enter was pressed on the present tip. Its button may come later.
local closing = false

local function close()
	closing = true
	A.window.go_on("Tutorial", function() return T.current() ~= nil end)
end

A.screens.register {
	id = "tip",
	order = 20,
	menu = true,
	heard_first = true,
	arrows_read = true,
	find = function()
		local front = A.scene.front
		if front and front.class ~= "BoardPlayer" and front.class ~= "ResearchControl" then return nil end
		local tip = T.current()
		if not tip or not tip.closes then return nil end
		return { key = A.join { tip.name, tip.tile or "", tip.title or "", tip.lines[1] or "" }, view = tip.view, tip = tip }
	end,
	intro = function(context)
		return { called(context.tip, A.join { context.tip.title or "", unpack(context.tip.lines) }), unpack(hints(context)) }
	end,
	-- The way to close it can appear a moment later. Whoever has closed it
	-- before that needs not be told.
	text = function(context) return closing and {} or hints(context) end,
	left = function() closing = false end,
	read = function(context)
		return { called(context.tip, context.tip.title or ""), A.join(context.tip.lines), A.join(hints(context)) }
	end,
	-- from the title to the key that closes it, as in every window
	buffers = function(context)
		local lines = { context.tip.title and called(context.tip, context.tip.title) or nil }
		for _, line in ipairs(context.tip.lines) do lines[#lines + 1] = line end
		for _, line in ipairs(hints(context)) do lines[#lines + 1] = line end
		return { { key = "item", label = A.text("buffer_item"), bound = true, lines = lines } }
	end,
	choose = close,
	back = close,
	-- The keys of the board below have to wait until the tip is closed. A key
	-- that the tip has taken needs no such answer.
	where_am_i = function(context)
		if A.pressed_at == A.keys.last_code_at then return nil end
		return A.join { called(context.tip, context.tip.title or ""), unpack(hints(context)) }
	end,
	tick = function() A.window.after_idle_key() end,
}

--[[
	A tip that asks for a step is said when it appears, after the screen it
	belongs to.
--]]
local said = nil

function T.tick()
	local tip = T.current()
	if not tip or tip.closes then said = nil return end
	local line = T.line()
	if line ~= said and A.screens.entered then
		said = line
		A.speech.event(line)
	end
end
