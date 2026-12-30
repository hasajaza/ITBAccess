--[[
	Any window of the game that has no module of its own.

	The game's controller focus moves through the controls, and everything
	said here is what the game draws for them. This makes a window usable
	that nobody has written code for, and it is the base of the others.
--]]
local A = ...

local W = {}
A.window = W

-- controller buttons as the mod's keys, for the line of hints in a window
local KEY_OF_BUTTON = {
	[0] = "choose", [1] = "back", [2] = "x_button", [3] = "y_button", [4] = "select_button",
	[6] = "start_button", [9] = "info", [16] = "next_page", [17] = "previous_page",
}
local ON_SLIDER = { [16] = "more", [17] = "less" }

-- true when the arrows reach something in this window
local function has_focus(view)
	return A.scene.focused(view) ~= nil
end

local function goes_on(control)
	return control.class == "KaijuContinue"
end

-- The controls that belong in a list: those with a name. The button that goes
-- on stands with the keys of the window when nothing can have the focus.
local function listed(view)
	local out, keys_only = {}, not has_focus(view)
	for _, c in ipairs(view.controls) do
		if (c.name ~= "" or c.kind ~= "button") and not (keys_only and goes_on(c)) then out[#out + 1] = c end
	end
	return out
end

-- These buttons do something to what has the focus of the game.
local ON_FOCUS = { choose = true, x_button = true, info = true }

-- True while the player is on an entry that only the mod has.
local function apart(view)
	local screen, context = A.screens.current, A.screens.context
	return screen ~= nil and screen.apart ~= nil and context ~= nil and context.view ~= nil
		and context.view.object == view.object and screen.apart(context)
end

-- What the buttons do that the game shows below or in a window: for each one
-- the action of the mod behind it, the game's words, and a line with the key.
local function hints(view)
	local out, pending, had = {}, nil, {}
	local elsewhere = apart(view)
	local c = A.scene.focused(view)
	local on_slider = c ~= nil and c.kind == "slider"
	for _, h in ipairs(view.hints) do
		local text = A.clean(h.s)
		local action = on_slider and ON_SLIDER[h.button] or KEY_OF_BUTTON[h.button]
		if elsewhere and ON_FOCUS[action] then action = nil end
		local key = action and A.actions.key_name(action)
		if text == "/" then
			pending = action                     -- "LT / RT Modify"
		elseif key and text ~= "" then
			if pending then key = A.actions.key_name(pending) .. ", " .. key end
			-- what cannot be done now is drawn in grey, and so is "Tutorial
			-- Tips: DISABLED", which can be switched on again
			if h.r < 200 and text ~= A.clean(A.game_text("Gamepad_Tutorial_Tips_Off") or "") then
				text = text .. ", " .. A.text("unavailable")
			end
			-- some windows draw their hints once for every entry
			local line = key .. ": " .. text
			if not had[line] then out[#out + 1] = { action = action, with = pending, words = text, line = line } end
			had[line], pending = true, nil
		end
	end
	-- a button that goes on, in windows where nothing can have the focus
	for _, control in ipairs(view.controls) do
		if goes_on(control) and not c and not A.talk.pending(view) then
			local text = A.scene.control_name(control)
			out[#out + 1] = { action = "choose", words = text, line = A.actions.key_name("choose") .. ": " .. text }
		end
	end
	return out
end

-- The same as lines. special leaves out the two that every window has, to
-- choose and to go back.
local EVERYWHERE = { choose = true, back = true }

function W.hint_lines(view, special)
	local out = {}
	for _, h in ipairs(hints(view)) do
		if not (special and EVERYWHERE[h.action]) then out[#out + 1] = h.line end
	end
	return out
end

-- The actions of the mod that these lines tell already, as a table.
function W.told_actions(view)
	local out = {}
	for _, h in ipairs(hints(view)) do
		out[h.action] = true
		if h.with then out[h.with] = true end
	end
	return out
end

--[[
	A window in which nothing can have the focus is worked by these buttons
	alone. The arrows go through all that it has, from top to bottom: its
	title, what somebody says there, its text line by line, and the buttons.
	The mod keeps that place, the game knows nothing of it. Enter presses the
	button that the arrows are on; anywhere else it is the button that it is
	in every window.
--]]
local place = {}             -- object of the window; number, words and action of the line

-- Returns the lines as { words, action }, and how many of them are text.
local function stops(context)
	local view, screen = context.view, A.screens.current
	local out, told, buttons = {}, {}, hints(view)
	for _, h in ipairs(buttons) do told[h.line] = true end
	out[1] = { words = screen.heading(context) }
	for _, line in ipairs(A.talk.now(view)) do
		for _, part in ipairs(A.lines(line)) do out[#out + 1] = { words = part } end
	end
	for _, line in ipairs(screen.text(context)) do
		if not told[line] then out[#out + 1] = { words = line } end
	end
	local texts = #out
	for i, h in ipairs(buttons) do
		-- a single one is told with its key, of several one is chosen
		local words = #buttons == 1 and h.line or A.screens.with_position(h.words, i, #buttons)
		out[#out + 1] = { words = words, action = h.action }
	end
	return out, texts
end

-- a line whose numbers go on by themselves is still the same one
local function plain(words)
	return (words:gsub("%d+", ""))
end

-- Where the arrows are: the line, its number, all lines and how many of them
-- are text. nil before the first arrow, and when that line has gone.
local function stop_at(context)
	if place.object ~= context.view.object or has_focus(context.view) then return nil end
	local list, texts = stops(context)
	local function is_it(there)
		return there ~= nil and there.action == place.action
			and (there.action ~= nil or plain(there.words) == plain(place.words))
	end
	if is_it(list[place.at]) then return list[place.at], place.at, list, texts end
	for i, there in ipairs(list) do
		if is_it(there) then return there, i, list, texts end
	end
	return nil
end

-- What such a window has for the keys, as fields of its screen.
W.buttons = {
	move = function(context, button, step, again)
		local view = context.view
		if has_focus(view) then
			-- holding a key must not fill the queue with presses
			if again and A.pad.busy() then return end
			A.pad.press(button)
			A.screens.expect_answer()
			return
		end
		local there, at, list, texts = stop_at(context)
		if not there then
			-- A window with one button is there to be read, so the first step
			-- down leads into its text. Where there are several, they are what
			-- the player has to choose from: down leads to them, up into the text.
			list, texts = stops(context)
			at = #list - texts < 2 and 1 or step > 0 and texts or texts + 1
		end
		at = math.max(1, math.min(at + step, #list))
		place = { object = view.object, at = at, words = list[at].words, action = list[at].action }
		A.screens.expect_answer(0)
	end,
	-- returns the action that Enter has stood for
	choose = function(context)
		local there = stop_at(context)
		local action = there and there.action or "choose"
		if action == "choose" then A.actions.press("a") else A.actions.run(action) end
		return action
	end,
	where_am_i = function(context)
		local view = context.view
		if has_focus(view) then return nil end
		local lines = W.hint_lines(view)
		return A.join(#lines > 0 and lines or { A.screens.current.heading(context) })
	end,
	tick = function(context)
		W.after_idle_key(has_focus(context.view), function()
			local there = stop_at(context)
			return there ~= nil and there.action == nil
		end)
	end,
}

--[[
	A key that nobody takes, such as the space bar in the question that the
	space bar has brought up: what can be pressed is said again. This is for
	windows without a focus, in the others it is known where the player is.
	in_text is a function that tells whether the arrows are on a line of text;
	on a button that button is said.
--]]
function W.after_idle_key(known, in_text)
	local K, at = A.keys, A.keys.last_code_at or 0
	if at == W.key_seen then return end
	W.key_seen = at
	if at > A.screens.opened and A.pressed_at ~= at and K.is_plain(K.last_code) and not known then
		A.screens.expect_answer(0.4, in_text and in_text())
	end
end

--[[
	The game's questions take no notice of Escape. That key opens the menu of
	a campaign then, but not in the main menu, and not when that menu or the
	options are open already.
--]]
function W.ignores_escape(view)
	if view and view.class == "ProfileSelector" then return A.profiles.keeps_open(view) end
	if not view or view.class ~= "ConfirmBox" then return false end
	return A.game.campaign_object() == nil or A.scene.view("GameMenu") ~= nil or A.scene.view("OptionsMenu") ~= nil
end

--[[
	Buttons that do something special in a window, such as X to delete a
	profile, stand at its edge all the time. They are told the first time a
	window of this kind opens. Where nothing has the focus they belong to the
	text and are told each time.
--]]
function W.special_keys(context)
	local view = context.view
	local lines = has_focus(view) and W.hint_lines(view, true) or {}
	return #lines > 0 and "keys of " .. view.class or nil, A.join(lines)
end

local function position(view, control)
	local n, at = 0, nil
	for _, c in ipairs(view.controls) do
		if c.name ~= "" or c.kind ~= "button" or c == control then
			n = n + 1
			if c == control then at = n end
		end
	end
	return at, n
end

local function focus(context)
	local c = A.scene.focused(context.view)
	if not c then
		local there = stop_at(context)
		if not there then return nil end
		return there.action and "button " .. there.action or "line " .. plain(there.words), there.words, ""
	end
	local i, n = position(context.view, c)
	local words = A.scene.state_words(c)
	local text = A.screens.with_position(A.scene.control_line(c), i, n)
	-- the group is said when the focus comes into it
	local section = A.scene.section(context.view, c)
	if section ~= W.section then
		W.section, W.section_said = section, c.object
	elseif W.section_said ~= c.object then
		W.section_said = nil
	end
	if section and W.section_said == c.object then text = section .. ". " .. text end
	return c.object .. c.name, text, #words > 0 and table.concat(words, ", ") or "", c.kind == "slider"
end

--[[
	The windows in which the game explains itself: weapon effects, artillery,
	rewards and the last mission. Small headings stand over some of the texts,
	and each belongs to the sentence after it. The one about the rewards draws
	a region with the signs of all three, and its name is no sentence at all.
--]]
local SMALL_HEADING = 34     -- the font of these headings

local function explanation(view, out)
	local headings, example = {}, A.game_text("Tutorial_RegionName")
	for _, t in ipairs(view.texts) do
		if t.size == SMALL_HEADING then headings[A.clean(t.s)] = true end
	end
	for i = #out, 1, -1 do
		if headings[out[i]] and out[i + 1] then
			out[i] = A.join { out[i], table.remove(out, i + 1) }
		elseif out[i] == example then
			out[i] = A.text("example_region", example)
		end
	end
end

-- the texts that belong to no control, as lines
local function free_lines(view, without_headings)
	local out = A.scene.free_lines(view, without_headings)
	if view.class == "TutorialAnim" then explanation(view, out) end
	-- "By completing TWO Islands you've unlocked", and below that the island
	if view.class == "UnlockWindow" and out[2] and not out[1]:find("[%.!%?:]$") then
		out[1] = out[1] .. ": " .. table.remove(out, 2)
	end
	return out
end

--[[
	The running text. A window in which nothing can be focused is worked by
	its buttons alone, and what they do may change ("Tutorial Tips: ENABLED"),
	so there the hints belong to the text.
--]]
local function body(context)
	local view = context.view
	local out = free_lines(view, has_focus(view))
	local below = view.class == "ConfirmBox" and A.scene.views[view.parent]
	if below and below.class == "ProfileSelector" then table.insert(out, 1, A.profiles.to_delete(below)) end
	if not has_focus(view) then
		for _, line in ipairs(W.hint_lines(view)) do out[#out + 1] = line end
	end
	return out
end

local function heading(context)
	return context.view.title or A.text("window")
end

local function intro(context)
	local out = { heading(context) }
	W.section, place = nil, {}
	local lines, length = body(context), 0
	for _, line in ipairs(lines) do length = length + #line end
	if length <= 600 then
		for _, line in ipairs(lines) do out[#out + 1] = line end
	elseif #lines > 0 then
		out[#out + 1] = A.text("more_text")
	end
	return out
end

-- F2 ends with the buttons that do something special here, unless the lines
-- have told that already.
local function add_hints(out, view)
	local told = table.concat(out, "\n")
	for _, line in ipairs(W.hint_lines(view, true)) do
		local words = line:match(": (.*)$") or line
		if not told:find(words, 1, true) then out[#out + 1] = line end
	end
end

-- F2: everything in the window, the groups of controls with their titles
local function read(context)
	local view = context.view
	local out = { heading(context) }
	for _, line in ipairs(body(context)) do out[#out + 1] = line end
	local section, controls = nil, listed(view)
	for _, control in ipairs(controls) do
		local line, title = A.scene.control_line(control), A.scene.section(view, control)
		if title and title ~= section then line = title .. ". " .. line end
		section = title
		out[#out + 1] = line
	end
	add_hints(out, view)
	local c = A.scene.focused(view)
	if c and #controls > 1 then out[#out + 1] = A.text("focus_on", A.scene.control_name(c)) end
	return out
end

local function buffers(context)
	local view = context.view
	local c = A.scene.focused(view)
	local list = {}
	for _, control in ipairs(listed(view)) do list[#list + 1] = A.scene.control_line(control) end
	local out = {
		{ key = "item", label = A.text("buffer_item"), bound = true,
			lines = c and { A.scene.control_line(c) } or {} },
		{ key = "screen", label = A.text("buffer_screen"), lines = free_lines(view) },
		{ key = "list", label = A.text("buffer_list"), lines = list },
	}
	A.talk.add_to(out)
	out[#out + 1] = { key = "keys", label = A.text("buffer_keys"), lines = W.hint_lines(view) }
	return out
end

W.focus, W.intro, W.buffers, W.body, W.read, W.has_focus = focus, intro, buffers, body, read, has_focus

--[[
	Goes on with A in a window of this class. The game takes the button only
	when it shows it, which can be a while after the window has come up. A
	press that comes earlier waits for that. hidden is a function that tells
	whether the window has not gone, but is only left out for a while.
--]]
local LONGEST = 11           -- seconds

function W.go_on(class, hidden)
	local began = A.now()
	A.walk.to(function()
		local view = A.scene.view(class)
		if A.now() - began > LONGEST then return nil end
		if not view then
			if hidden and hidden() then return false end
			return nil
		end
		for _, h in ipairs(view.hints) do
			if h.button == 0 then return nil end
		end
		return false
	end, function()
		-- gone in the meantime: the button would mean something else now
		if not A.scene.view(class) then return end
		A.pad.press("a")
		A.screens.expect_answer(2)
	end)
end

-- ------------------------------------------ windows with their own module

--[[
	A window in which the game shows pictures where other windows have words.
	Its module knows what they mean, and this gives it everything else.

	  class     the game's name of the window (or find, as for any screen)
	  when      (view) false when the window shows something else now
	  title     name of the title's text, for a window whose title does not look
	            like one, or a function that returns the title
	  index     (context) returns something that tells the focused thing from
	            the others. It is asked in every frame and has to be quick
	  describe  (context, index) returns the focused thing as a table:
	              text   what is said about it
	              state  what is said when only this changes
	              i, n   its place and how many there are
	              lines  more about it, for the reading list "Item"
	            nil means that the ordinary reading of the window is right
	  page      (object) for windows with pages of their own: the page. A new
	            one is announced like a new window
	  fresh     (context) for windows that change without a change of their
	            texts: returns something else after each change
	  outside   true: the game draws the boxes with information, which the I key
	            asks for, not in this window but over everything
	  find      for a screen that is no window of the game. Its key stays the
	            same as long as the player only comes back to it
	  again     (context) lines said when the player comes back to it from a
	            window on top of it
	  text      (context) running text; without it the free texts
	  things    (context) everything in the window as lines
	  extra     (context) further reading lists
	  only_list true: the reading list "List" holds everything, so there is
	            none for the free texts
	  buttons   true: nothing here can have the focus. The arrows go through the
	            text and the buttons, and coming back the text is said again
	All other fields go to screens.lua as they are, such as arrows_read for a
	window that is only read.
--]]
function W.define(def)
	local kept, visit, born = {}, nil, nil

	-- describe looks up a lot, so its answer is kept until something changes
	local function thing(context)
		local index = def.index(context)
		if index == nil then return nil end
		local fresh = def.fresh and def.fresh(context)
		if kept.index ~= index or kept.changed ~= A.scene.version or kept.object ~= context.view.object
			or kept.fresh ~= fresh then
			kept = {
				index = index, changed = A.scene.version, object = context.view.object, fresh = fresh,
				thing = def.describe(context, index),
			}
		end
		return kept.thing, index
	end

	local function title(context)
		if type(def.title) == "function" then return def.title(context) end
		return context.view.title or def.title and A.game_text(def.title) or A.text("window")
	end

	local function text(context)
		return def.text and def.text(context) or A.scene.free_lines(context.view, true)
	end

	local function things(context)
		if def.things then return def.things(context) end
		local out = {}
		for _, c in ipairs(listed(context.view)) do out[#out + 1] = A.scene.control_line(c) end
		return out
	end

	local screen = {
		order = 10,
		menu = true,
		hint = "hint_window",
		special_keys = def.hint == nil and W.special_keys or nil,
		find = function()
			local view = A.scene.front
			local any = A.scene.view(def.class)
			if not any or def.when and not def.when(any) then visit = nil return nil end
			if not view or view.class ~= def.class then return nil end
			return {
				key = view.object .. (def.page and def.page(view.object) or view.title or ""), view = view,
				boxes = def.outside and A.scene.outside or nil,
			}
		end,
		intro = function(context)
			local out = { title(context) }
			for _, line in ipairs(text(context)) do out[#out + 1] = line end
			return out
		end,
		focus = function(context)
			local t, index = thing(context)
			if not t then return focus(context) end
			return index, A.screens.with_position(t.text, t.i, t.n), t.state or ""
		end,
		heading = title,
		text = text,
		read = function(context)
			local out, list, listed = { title(context) }, things(context), {}
			for _, line in ipairs(list) do listed[line] = true end
			for _, line in ipairs(text(context)) do
				if not listed[line] then out[#out + 1] = line end
			end
			for _, line in ipairs(list) do out[#out + 1] = line end
			add_hints(out, context.view)
			local t, c = thing(context), A.scene.focused(context.view)
			local name = t and t.text or c and #list > 1 and A.scene.control_name(c)
			if name then out[#out + 1] = A.text("focus_on", name) end
			return out
		end,
		buffers = function(context)
			local t = thing(context)
			if not t then return buffers(context) end
			local item = { t.text }
			for _, line in ipairs(t.lines or {}) do item[#item + 1] = line end
			local out = { { key = "item", label = A.text("buffer_item"), bound = true, lines = item } }
			for _, b in ipairs(def.extra and def.extra(context) or {}) do out[#out + 1] = b end
			out[#out + 1] = { key = "list", label = A.text("buffer_list"), lines = things(context) }
			if not def.only_list then
				out[#out + 1] = { key = "screen", label = A.text("buffer_screen"), lines = A.scene.free_lines(context.view) }
			end
			A.talk.add_to(out)
			out[#out + 1] = { key = "keys", label = A.text("buffer_keys"), lines = W.hint_lines(context.view) }
			return out
		end,
	}
	if def.buttons then
		for name, value in pairs(W.buttons) do screen[name] = value end
		def.index = function() return nil end
		def.again = screen.intro
	elseif def.arrows_read then
		screen.where_am_i, screen.tick = W.buttons.where_am_i, W.buttons.tick
	end
	for name, value in pairs(def) do
		if name ~= "text" and name ~= "title" then screen[name] = value end
	end
	-- once for each opening: who comes back from a window on top of this one
	-- knows it already
	local opening = screen.intro
	screen.intro = function(context)
		local now = def.class and A.scene.born[def.class]
		if visit == context.key and born == now then return def.again and def.again(context) or {} end
		context.first = visit == nil or born ~= now
		visit, born, place = context.key, now, {}
		return opening(context)
	end
	screen.cut_off = function() visit = nil end
	return A.screens.register(screen)
end

A.screens.register {
	id = "window",
	order = 0,
	menu = true,
	-- questions and lists can be answered at once by those who know them
	heard_first = function(context) return not has_focus(context.view) and context.view.class ~= "ConfirmBox" end,
	hint = function(context) return has_focus(context.view) and "hint_window" or nil end,
	special_keys = W.special_keys,
	find = function()
		local view = A.scene.front
		if not view or A.scene.WHOLE[view.class] then return nil end
		return { key = view.object .. (view.title or ""), view = view }
	end,
	heading = heading,
	intro = intro,
	focus = focus,
	text = body,
	read = read,
	buffers = buffers,
	move = W.buttons.move,
	choose = W.buttons.choose,
	where_am_i = W.buttons.where_am_i,
	tick = W.buttons.tick,
}
