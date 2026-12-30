--[[
	The options, and the window for the game's hotkeys behind them.

	The button "Edit Hotkeys" is there for the mouse only, and so is all of
	the window it opens. The mod puts the button into the list at the place
	where the game draws it, and sends a click for it. In the window itself
	every choice is a click as well; the new key is then pressed by the
	player, and the game takes it as it would without the mod.
--]]
local A = ...
local G = A.game
local W = A.window

local LANGUAGE, HOTKEYS = "Button_Options_Language", "Button_Options_Hotkeys"

-- ------------------------------------------------------------ the options

local on_button = false       -- true while the added button has the focus
local coming_back = nil       -- after the window for the hotkeys closed: until when to go back

--[[
	The button stands below the one for the language. It becomes a control of
	the window like the others, so everything else is done by window.lua.
	Returns the added control and the two on either side.
--]]
local function add_button(view)
	local here, before = nil, nil
	for i, c in ipairs(view.controls) do
		if c.added then return c, view.controls[i - 1], view.controls[i + 1] end
		if c.id == HOTKEYS then return nil end
		if c.id == LANGUAGE then here, before = i, c end
	end
	if not here then return nil end
	local added = {
		added = true, kind = "button", class = "KaijuButton", name = A.game_text(HOTKEYS) or "", enabled = true,
		object = 0, offset = 0, texts = {}, x = before.x, y = before.y + 1, w = before.w, h = before.h,
	}
	local after = view.controls[here + 1]
	-- the game's focus stays beside the button while the button is read
	if on_button and (before.focus or after and after.focus) then
		added.focus, added.held_by = true, before.focus and before or after
		added.held_by.focus = false
	else
		on_button = false
	end
	table.insert(view.controls, here + 1, added)
	return added, before, after
end

local function step_onto(added, neighbour)
	on_button = true
	neighbour.focus = false
	added.focus, added.held_by = true, neighbour
end

local function step_off(added)
	on_button = false
	added.focus = false
	added.held_by.focus = true
	return added.held_by
end

--[[
	A click takes the game's focus away, so after the hotkeys it is on the
	first entry. The mod goes back to where the player was. What lies on the
	way there is not said.
--]]
local function go_back()
	if A.now() > coming_back then
		A.walk.stop()
		coming_back = nil
		return
	end
	A.screens.hold(function() return coming_back ~= nil and A.now() <= coming_back end, true)
	if A.walk.busy() then return end
	A.walk.to(function()
		local view = A.scene.view("OptionsMenu")
		local c = view and A.scene.focused(view)
		if not c then return false end
		if c.id == LANGUAGE then return nil end
		return "down"
	end, function()
		coming_back = nil
		on_button = true
	end)
end

A.screens.register {
	id = "options",
	order = 10,
	menu = true,
	hint = "hint_window",
	special_keys = W.special_keys,
	find = function()
		local view = A.scene.front
		if not A.scene.view("OptionsMenu") then on_button, coming_back = false, nil end
		if not view or view.class ~= "OptionsMenu" or G.hotkey_window(view.object) then return nil end
		if coming_back then go_back() end
		if not coming_back then add_button(view) end
		return { key = view.object, view = view }
	end,
	intro = W.intro, focus = W.focus, text = W.body, read = W.read, buffers = W.buffers,
	move = function(context, button, _, again)
		if again and A.pad.busy() then return end
		local added, before, after = add_button(context.view)
		if added and not on_button and (button == "down" and before.focus or button == "up" and after and after.focus) then
			step_onto(added, button == "down" and before or after)
		elseif added and on_button then
			local beside = step_off(added)
			-- back where it came from needs no press
			if not (button == "up" and beside == before or button == "down" and beside == after) then
				A.pad.press(button)
				A.screens.hold(A.pad.busy)
			end
		else
			A.pad.press(button)
		end
		A.screens.expect_answer()
	end,
	choose = function()
		if on_button then
			A.mouse.press("OptionsMenu", HOTKEYS)
			A.screens.hold(A.mouse.busy)
		else
			A.pad.press("a")
		end
	end,
	info = function()
		if on_button then A.speech.answer(A.text("no_info")) else A.info.read() end
	end,
}

-- ------------------------------------------------------------ the hotkeys

local H = { at = 1, second = false }
A.hotkeys = H

-- True while the game waits for the new key; then every key belongs to it.
function H.waiting()
	local view = A.scene.front
	return view ~= nil and view.class == "OptionsMenu" and G.hotkey_window(view.object)
		and G.hotkey_waiting(view.object)
end

local function key_name(code)
	return G.key_name(code) or A.text("key_none")
end

--[[
	The game draws a name for each function and beside it two fields, for a
	first and a second key, and below two buttons. In controller mode it
	writes controller buttons into some of the fields, so the keys come from
	where the game keeps them.
--]]
local function rows(view)
	local out, names, keys = {}, {}, {}
	for _, key in ipairs(G.hotkeys()) do
		if key.name ~= "" then keys[#keys + 1] = key end
	end
	for _, t in ipairs(view.texts) do
		if t.control == 0 and not t.used and t.role == "text" then names[#names + 1] = A.clean(t.s) end
	end
	local fields = {}
	for _, c in ipairs(view.controls) do
		if c.id and c.id ~= "" then
			out[#out + 1] = { text = c.name, button = c }
		else
			fields[#fields + 1] = c
		end
	end
	for i = 1, math.min(math.floor(#fields / 2), #keys) do
		local first, second = key_name(keys[i][1]), key_name(keys[i][2])
		local text = (names[i] or "") .. ": " .. first
		if G.key_name(keys[i][2]) then text = text .. ", " .. A.text("second_key", second) end
		table.insert(out, i, { text = text, name = names[i] or "", keys = { first, second },
			fields = { fields[i * 2 - 1], fields[i * 2] } })
	end
	return out
end

local function row_text(row)
	if row.keys and H.second then return row.name .. ", " .. A.text("second_key", row.keys[2]) end
	return row.text
end

-- the rows, worked out again only when something is different
local kept = {}
local function all(view)
	local stamp = { A.scene.version }
	for _, key in ipairs(G.hotkeys()) do stamp[#stamp + 1] = key[1] .. "/" .. key[2] end
	stamp = table.concat(stamp, " ")
	if kept.stamp ~= stamp then
		kept = { stamp = stamp, list = rows(view) }
		A.keys.rebuild()
	end
	return kept.list
end

W.define {
	id = "hotkeys",
	class = "OptionsMenu",
	hint = "hint_hotkeys",
	when = function(view) return G.hotkey_window(view.object) end,
	index = function(context)
		H.at = math.min(H.at, math.max(#all(context.view), 1))
		return H.at * 2 + (H.second and 1 or 0)
	end,
	describe = function(context)
		local list = all(context.view)
		local row = list[H.at]
		if not row then return nil end
		if G.hotkey_waiting(context.view.object) then
			return { text = row_text(row), i = H.at, n = #list,
				state = A.text("press_hotkey", row.name, H.was or A.text("key_none")) }
		end
		-- a key that belonged to another function is taken away from it
		local state = { row_text(row) }
		for i, other in ipairs(H.before and list or {}) do
			if i ~= H.at and other.text ~= H.before[i] then state[#state + 1] = other.text end
		end
		return { text = row_text(row), i = H.at, n = #list, state = A.join(state) }
	end,
	text = function() return {} end,
	things = function(context)
		local out = {}
		for _, row in ipairs(all(context.view)) do out[#out + 1] = row.text end
		return out
	end,
	only_list = true,
	move = function(context, button, step)
		H.before = nil
		if button == "left" or button == "right" then
			H.second = button == "right" and all(context.view)[H.at].keys ~= nil
		else
			H.at = math.max(1, math.min(H.at + step, #all(context.view)))
			H.second = H.second and all(context.view)[H.at].keys ~= nil
		end
		A.screens.expect_answer(0)
	end,
	choose = function(context)
		local list = all(context.view)
		local row = list[H.at]
		H.before = {}
		for i, r in ipairs(list) do H.before[i] = r.text end
		local place = H.second and 2 or 1
		H.was = row.keys and row.keys[place]
		A.mouse.press("OptionsMenu", (row.button or row.fields[place]).object)
		A.screens.hold(A.mouse.busy)
	end,
	info = function(context) A.speech.answer(all(context.view)[H.at].text) end,
	left = function()
		H.at, H.second, H.before, coming_back = 1, false, nil, A.now() + 5
		A.report_clashes()
	end,
}
