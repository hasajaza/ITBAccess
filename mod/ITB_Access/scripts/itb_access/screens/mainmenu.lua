--[[
	The main menu.

	The game keeps the focus as a number from 0 to 7 and draws the entries in
	the same order. The mod loader adds a button of its own between Quit and
	the profile. The game does not know that one, so this module puts it into
	the list at the place where it is seen.
--]]
local A = ...

local QUIT, PROFILE, LAST = 4, 5, 7
local CONTINUE, NEW_GAME = 0, 1
local LONGEST_WAIT = 2                -- seconds

-- extra: number of the loader's button that has the focus
-- before: the same while a window of the loader is open
local M = { extra = nil, before = nil }
A.main_menu = M

local game_focus = A.game.menu_focus

-- the buttons the loader and other mods have added, from top to bottom
local function loader_buttons()
	local out = {}
	local root = sdlext.getUiRoot()
	for _, w in ipairs(root and root.children or {}) do
		if w.visible and MainMenuButton and Class.instanceOf(w, MainMenuButton)
			and A.clean(w.captiontext) ~= "" then
			out[#out + 1] = w
		end
	end
	table.sort(out, function(a, b) return (a.y or 0) < (b.y or 0) end)
	return out
end

local function entries(view)
	local out = {}
	for i = 0, LAST do
		local t = view.texts[i + 1]
		if t then
			out[#out + 1] = { game = i, name = A.clean(t.s), grey = t.r < 200 }
		end
		if i == QUIT then
			for k, w in ipairs(loader_buttons()) do
				out[#out + 1] = { extra = k, widget = w, name = A.clean(w.captiontext), grey = w.disabled }
			end
		end
	end
	return out
end

local function entry_text(e)
	local text = e.name
	if e.grey then text = text .. ", " .. A.text("unavailable") end
	if e.game == QUIT then text = text .. ", " .. A.text("quits_at_once") end
	return text
end

local function current(list)
	local index = game_focus()
	for i, e in ipairs(list) do
		if M.extra and e.extra == M.extra or not M.extra and e.game == index then return e, i end
	end
	return nil
end

-- the look a sighted person expects: the loader's button lights up
local function light(widget, on)
	if not widget then return end
	pcall(function()
		if on then widget:onMouseEnter() else widget:onMouseExit() end
	end)
end

local function set_extra(number)
	local buttons = loader_buttons()
	if M.extra then light(buttons[M.extra], false) end
	M.extra = number
	if number then light(buttons[number], true) end
end

--[[
	Leaves the loader's button for an entry of the game. The button keeps
	the focus until the game has moved, so nothing in between is said.
--]]
local function leave_extra(target)
	local index = game_focus()
	local function done() set_extra(nil) end
	if index and index < target then A.pad.press("down", done)
	elseif index and index > target then A.pad.press("up", done)
	else done() end
end

function M.move(step)
	local index, count = game_focus(), #loader_buttons()
	if M.extra then
		local to = M.extra + step
		if to >= 1 and to <= count then
			set_extra(to)
		elseif not A.pad.busy() then
			leave_extra(step > 0 and PROFILE or QUIT)
		end
	elseif count > 0 and step > 0 and index == QUIT then
		set_extra(1)
	elseif count > 0 and step < 0 and index == PROFILE then
		set_extra(count)
	else
		A.pad.press(step > 0 and "down" or "up")
	end
	A.screens.expect_answer()
end

function M.choose()
	local e = current(entries(A.scene.front))
	if e and e.widget then
		M.before = M.extra
		e.widget:clicked(1)
		return
	end
	-- the loader notices these two only when they are clicked with a mouse
	if e and e.game == CONTINUE and not e.grey then modApi.events.onContinueClicked:dispatch() end
	if e and e.game == NEW_GAME then modApi.events.onNewGameClicked:dispatch() end
	A.pad.press("a")
end

A.screens.register {
	id = "main_menu",
	order = 10,
	menu = true,
	hint = "hint_main_menu",
	find = function()
		local view = A.scene.front
		if not view or view.class ~= "MainMenu" or #view.texts < 5 then return nil end
		if A.game.menu_leaving(view.object) or A.game.menu_covered(view.object) then return nil end
		-- after the start the loader's button comes a moment later than the
		-- menu; the number of entries should be right from the beginning
		if not M.complete then
			M.since = M.since or A.now()
			M.complete = #loader_buttons() > 0 or A.now() - M.since > LONGEST_WAIT
			if not M.complete then return nil end
		end
		return { key = view.object, view = view }
	end,
	move = function(_, _, step, again)
		if not (again and A.pad.busy()) then M.move(step) end
	end,
	choose = function() M.choose() end,
	left = function() set_extra(nil) end,
	intro = function()
		-- back from a window of the loader, where the game has changed nothing
		if M.before and (game_focus() == QUIT or game_focus() == PROFILE) then set_extra(M.before) end
		M.before = nil
		return { A.text("main_menu") }
	end,
	focus = function(context)
		local list = entries(context.view)
		local e, i = current(list)
		if not e then return nil end
		return i, A.screens.with_position(entry_text(e), i, #list), e.grey and "grey" or nil
	end,
	buffers = function(context)
		local list, names = entries(context.view), {}
		for _, e in ipairs(list) do names[#names + 1] = entry_text(e) end
		return {
			{ key = "list", label = A.text("buffer_list"), lines = names },
			{ key = "screen", label = A.text("buffer_screen"), lines = A.scene.all_lines(context.view) },
		}
	end,
	read = function(context)
		local parts = { A.text("main_menu") }
		for _, e in ipairs(entries(context.view)) do parts[#parts + 1] = entry_text(e) end
		-- version line and copyright note
		for i = LAST + 2, #context.view.texts do parts[#parts + 1] = context.view.texts[i].s end
		return parts
	end,
}
