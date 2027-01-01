--[[
	The keys of the mod: the ones that work everywhere and the ones for
	menus and windows. Each battle and map module adds its own later on.

	The letters are those of version 2. What was on Ctrl there is on Alt
	here, because Left Ctrl is a key of the game.
--]]
local A = ...
local K = A.keys

local C = {}
A.actions = C

local by_id = {}

local function define(def)
	by_id[def.id] = def
	return K.define(def)
end
C.define = define

function C.key_name(id)
	local def = by_id[id]
	if not def or not def.now then return A.text("key_none") end
	return K.speakable(def.now.text)
end

-- ------------------------------------------------------------ everywhere

local function global(id, key, text, run)
	define { id = id, key = key, text = text, run = run, layer = "global" }
end

global("repeat", "F1", "act_repeat", function() A.speech.again() end)
global("older", "Alt+F1", "act_older", function() A.speech.step(-1) end)
-- not with Shift: in a battle the game takes a move back with Left Shift
global("newer", "Alt+F2", "act_newer", function() A.speech.step(1) end)
global("read_screen", "F2", "act_screen", function() A.screens.read_all() end)
global("silence", "F3", "act_silence", function() A.speech.stop() end)
global("next_engine", "Alt+F3", "act_next_engine", function() A.settings.next_engine() end)
global("settings", "F5", "act_settings", function() A.settings.open() end)
global("keys", "F6", "act_keys", function() C.open_key_list() end)
for i, number in ipairs(A.stock.numbers) do
	define { id = "stock_" .. number.id, key = "Alt+" .. i, text = "act_stock_" .. number.id, layer = "global",
		listed = A.stock.running, run = function() A.stock.tell(number) end }
end
global("selftest", "F7", "act_selftest", function() A.selftest.run() end)
global("dump", "Alt+F7", "act_dump", function() A.selftest.dump() end)

-- ----------------------------------------------------- menus and windows

local function in_menu()
	local s = A.screens.current
	return s ~= nil and s.menu == true
end

local function in_game_window()
	return in_menu() and not A.screens.is("loader_window")
end

local function menu(def)
	def.layer = "screen"
	def.menu = true
	def.where = def.where or in_menu
	define(def)
end

local function arrow(button, step)
	return function(again)
		local s = A.screens.current
		if s.move then
			s.move(A.screens.context, button, step, again)
		elseif s.arrows_read then
			A.review.line(step)
		elseif not (again and A.pad.busy()) then
			-- holding a key must not fill the queue with presses
			A.pad.press(button)
			A.screens.expect_answer()
		end
	end
end

-- one line for the four in the list of keys
local function arrows_text() return A.screens.current.arrows_read and "act_arrows_read" or "act_arrows" end

menu { id = "up", key = "Up", text = "act_up", run = arrow("up", -1), repeats = true, fixed = true }
menu { id = "down", key = "Down", text = "act_down", run = arrow("down", 1), repeats = true, fixed = true }
menu { id = "left", key = "Left", text = "act_left", run = arrow("left", -1), repeats = true, fixed = true }
menu { id = "right", key = "Right", text = "act_right", run = arrow("right", 1), repeats = true, fixed = true }

-- Presses a button of the game once the way there is done.
function C.press(button)
	A.walk.after(function()
		A.pad.press(button)
		A.screens.expect_answer(0.6)
	end)
end

-- Runs what the screen has for a key of its own, else presses the button.
local function own_or(name, button)
	return function()
		if A.screens.too_soon() then return end
		local s, answers = A.screens.current, A.speech.answers
		if s[name] then
			s[name](A.screens.context)
			if A.speech.answers == answers then A.screens.expect_answer(0.6) end
			return
		end
		C.press(type(button) == "function" and button(s) or button)
	end
end

-- does what the key of this action does
function C.run(id)
	by_id[id].run()
end

menu { id = "choose", key = "Enter", text = "act_choose", fixed = true, run = own_or("choose", "a") }

menu { id = "back", key = "K", text = "act_back",
	run = own_or("back", function(s) return s.back_button or "b" end) }

-- A drop-down list of the loader does not react to Escape by itself, and an
-- entry that was picked up is put back before the window can be closed. A
-- window that has no way back does nothing at all, and the mod says so.
menu { id = "close_choice", key = "Escape", fixed = true, run = function() A.loader_window.escape() end,
	where = function()
		local s = A.screens
		return s.is("loader_window") and s.context ~= nil and (s.context.choice ~= nil
			or A.loader_window.carried ~= nil or not s.context.window.dismissible)
	end }

-- a question that does not know Escape
menu { id = "close_question", key = "Escape", fixed = true, run = function() C.run("back") end,
	where = function()
		local context = A.screens.context
		return in_menu() and context ~= nil and A.window.ignores_escape(context.view)
	end }

menu { id = "info", key = "I", text = "act_info", run = function()
	local s = A.screens.current
	if s.info then s.info(A.screens.context) else A.walk.after(A.info.read) end
end }

-- The other buttons of the controller. What they do depends on the window,
-- which says so itself; the list of keys (F6) reads it.
local function button(id, key, text, name)
	menu { id = id, key = key, text = text, run = own_or(id, name),
		where = function() return in_game_window() or in_menu() and A.screens.current[id] ~= nil end }
end

button("x_button", "X", "act_x", "x")
button("y_button", "Y", "act_y", "y")
button("start_button", "Alt+S", "act_start", "start")
button("select_button", "Alt+E", "act_select", "back")
button("next_page", "Alt+PageDown", "act_next_page", "rt")
button("previous_page", "Alt+PageUp", "act_previous_page", "lt")

-- keys of single screens, there only when the screen has something for them
local function special(id, key, text)
	menu { id = id, key = key, text = text, where = function() return in_menu() and A.screens.current[id] ~= nil end,
		run = function() A.screens.current[id](A.screens.context) end }
end

special("next_target", "N", "act_next_target")
special("rewards", "R", "act_rewards")
special("undo", "U", "act_undo")

-- only in windows where something can be taken out
menu { id = "remove", key = "Delete", text = "act_remove", run = own_or("remove", "x"),
	where = function() return in_game_window() and A.screens.current.remove ~= nil end }

-- ------------------------------------------------------ reading by lines

local function on_slider()
	local s = A.screens
	if not s.current or s.is("loader_window") or not s.context or not s.context.view then return false end
	local c = A.scene.focused(s.context.view)
	return c ~= nil and c.kind == "slider"
end

local function line_or_slider(step, trigger)
	return function(again)
		if on_slider() then
			if again and A.pad.busy() then return end
			A.pad.press(trigger)
			A.screens.expect_answer()
		else
			A.review.line(step)
		end
	end
end

menu { id = "less", key = "PageDown", text = "act_page_down", repeats = true, run = line_or_slider(1, "lt") }
menu { id = "more", key = "PageUp", text = "act_page_up", repeats = true, run = line_or_slider(-1, "rt") }
menu { id = "line_next", key = "Alt+Down", text = "act_line_next", repeats = true,
	run = function() A.review.line(1) end }
menu { id = "line_previous", key = "Alt+Up", text = "act_line_previous", repeats = true,
	run = function() A.review.line(-1) end }
menu { id = "list_next", key = "Alt+Right", text = "act_buffer_next", run = function() A.review.list(1) end }
menu { id = "list_previous", key = "Alt+Left", text = "act_buffer_previous", run = function() A.review.list(-1) end }
menu { id = "list_next_2", key = "End", text = "act_buffer_next", run = function() A.review.list(1) end }
menu { id = "list_previous_2", key = "Home", text = "act_buffer_previous", run = function() A.review.list(-1) end }

-- ---------------------------------------------------------- the key list

function C.describe(def)
	return def.text and A.text(def.text) or def.id
end

-- Page Down and Page Up move sliders only where there are any.
local LINES = { less = "act_line_next", more = "act_line_previous" }

local function has_slider(view)
	for _, c in ipairs(view and view.controls or {}) do
		if c.kind == "slider" then return true end
	end
	return false
end

-- What these buttons of the controller do is known only where the window says
-- so, or the screen of the mod with its key_words.
local UNNAMED = { x_button = true, y_button = true, start_button = true, select_button = true,
	next_page = true, previous_page = true }
local ARROWS = { up = true, down = true, left = true, right = true }

--[[
	Every action once: what the window itself says about its buttons comes
	first, keys that do the same share a line, and so do the arrows of a menu.
--]]
function C.key_list()
	local lines, by_words = {}, {}
	local function add(key, words)
		local line = by_words[words]
		if not line then
			line = { keys = {}, words = words }
			by_words[words] = line
			lines[#lines + 1] = line
		end
		line.keys[#line.keys + 1] = key
	end

	local context, screen = A.screens.context, A.screens.current or {}
	local own = screen.key_words or {}
	local view = context and not screen.names_all_keys and context.view
	local told, first = view and A.window.told_actions(view) or {}, view and A.window.hint_lines(view) or {}
	for _, layer in ipairs({ "screen", "global" }) do
		for _, def in ipairs(K.active(layer)) do
			if def.menu and ARROWS[def.id] then
				if def.id == "up" then add(A.text("key_arrows"), A.text(arrows_text())) end
			elseif own[def.id] == false then
				-- it only says here that there is nothing to do
			elseif own[def.id] and not told[def.id] then
				add(K.speakable(def.now.text), A.text(own[def.id]))
			elseif def.listed and not def.listed() then
				-- it works here, but has nothing to tell
			elseif def.text and not told[def.id] and not UNNAMED[def.id] then
				local plain = not has_slider(context and context.view) and LINES[def.id]
				add(K.speakable(def.now.text), plain and A.text(plain) or C.describe(def))
			end
		end
		if layer == "screen" and screen.game_keys then
			for _, line in ipairs(screen.game_keys()) do lines[#lines + 1] = line end
		end
	end
	add("Escape", A.text("act_escape"))
	-- mute and full screen
	for _, line in ipairs(A.game.hotkey_lines { 1, 23 }) do lines[#lines + 1] = line end

	local out = {}
	for _, line in ipairs(first) do out[#out + 1] = line end
	for _, line in ipairs(lines) do
		out[#out + 1] = type(line) == "string" and line or table.concat(line.keys, ", ") .. ": " .. line.words
	end
	return out
end

-- The same key closes the list again.
local key_list = nil

function C.open_key_list()
	if key_list and A.list.front() == key_list then A.list.close() return end
	local items = {}
	for i, line in ipairs(C.key_list()) do items[i] = { text = line } end
	key_list = { title = A.text("keys_title"), hint = A.text("keys_hint"), items = items }
	A.list.open(key_list)
end
