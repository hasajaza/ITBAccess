--[[
	Windows of the mod loader: Mod Content, Configure Mods, its messages and
	everything other mods build with the same parts.

	The loader draws them itself and the game knows nothing of them, so they
	have no controller focus. This module keeps a focus of its own over the
	loader's widgets and presses them through the loader's own function.

	Drop-down lists open on top and are treated as a window of their own
	until something is chosen.

	Two windows are arranged by dragging. There Enter picks an entry up, the
	arrows move it, and Enter puts it down. Every step goes through the three
	functions the loader calls when the mouse does it.
--]]
local A = ...

local W = { widget = nil, index = 1, carried = nil }
A.loader_window = W

-- window = the widget that had the focus in it
local places = setmetatable({}, { __mode = "k" })

-- ------------------------------------------------------------- widgets

local function own_text(w)
	if type(rawget(w, "text")) == "string" and rawget(w, "text") ~= "" then return rawget(w, "text") end
	for _, d in ipairs(w.decorations or {}) do
		local text = rawget(d, "text")
		if type(text) == "string" and A.clean(text) ~= "" then return text end
	end
	return nil
end

-- a widget's words, or those of its first child that has any
local function label(w, depth)
	local text = own_text(w)
	if text then return A.clean(text) end
	if A.clean(w.captiontext) ~= "" then return A.clean(w.captiontext) end
	if (depth or 0) > 4 then return nil end
	for _, child in ipairs(w.children or {}) do
		if child.visible ~= false then
			local found = label(child, (depth or 0) + 1)
			if found then return found end
		end
	end
	return nil
end

local function is_pane(w)
	return rawget(w, "dismissible") ~= nil
end

local function is_field(w)
	return w.setCaret ~= nil
end

local function is_movable(w)
	return rawget(w, "dragPlaceholder") ~= nil or rawget(w, "paletteId") ~= nil
end

local function is_pressable(w)
	return type(w.onclicked) == "function" or w.checked ~= nil or is_field(w) or w.optionSelected ~= nil
		or is_movable(w)
end

-- an achievement of a mod: a picture that is grey until it is earned
local function is_achievement(w)
	local data = rawget(w, "data")
	return type(data) == "table" and type(data.achievement) == "table"
end

-- a line over a group of others that shows an arrow instead of a tick
local function is_heading(w)
	for _, d in ipairs(w.decorations or {}) do
		if rawget(d, "srfChecked") ~= nil and d.srfChecked == deco.surfaces.dropdownOpenRight then return true end
	end
	return false
end

-- pictures without words have their name in the tooltip, locked pilots none
local function picture_name(w)
	if A.clean(w.tooltip_title) ~= "" then return A.clean(w.tooltip_title) end
	local pilot = rawget(w, "pilotId") or rawget(w, "id")
	if type(pilot) == "string" and pilot:find("^Pilot_") then return A.text("locked_pilot") end
	return nil
end

-- the line of this mod in the list of mods, one of the few places where one
-- key takes the speech away
local function is_own_line(w)
	local box = w.parent and w.parent.parent
	local mod = box and rawget(box, "mod")
	return type(mod) == "table" and mod.id == A.id
end

-- what the order means: which pilots the hangar has room for, and whether the
-- squad that wears the colours is locked
local function order_state(w)
	if rawget(w, "pilotId") and w.parent then
		local i, most = A.index_of(w.parent.children, w), modApi.constants.MAX_PILOTS
		return i and A.text(i <= most and "in_hangar" or "not_in_hangar")
	end
	local lock = rawget(w, "deco_lock")
	return lock and lock.surface and A.text("locked") or nil
end

local function describe(w)
	local e = { widget = w, disabled = w.disabled == true, x = w.screenx or 0, y = w.screeny or 0 }
	if is_movable(w) then
		e.kind = "movable"
		e.name = picture_name(w) or label(w)
		e.state = order_state(w)
	elseif is_achievement(w) then
		e.kind = "achievement"
		e.name = picture_name(w)
		e.state = A.text(w.checked and "won" or "not_won")
		-- the squad or the mod is written above its pictures
		e.group = w.parent and w.parent.parent and label(w.parent.parent)
	elseif rawget(w, "dropdownHolder") then
		-- a small arrow or gear that opens more lines; it shows a picture only
		e.kind = "group"
		e.name = label(w) or (w.owner and label(w.owner)) or A.text("unnamed", A.text("button"))
		e.state = A.text(w.checked and "expanded" or "collapsed")
	elseif w.checked ~= nil and is_heading(w) then
		e.kind = "group"
		e.name = label(w)
		e.state = A.text(w.checked and "collapsed" or "expanded")
	elseif is_field(w) then
		e.kind = "field"
		e.name = A.text("edit")
		local text = A.clean(w.textfield)
		e.state = text ~= "" and text or A.text("empty")
	elseif w.optionSelected ~= nil then
		e.kind = "choice"
		e.name = label(w)
		local i = w.choice
		local value = i and ((w.strings or {})[i] or (w.values or {})[i])
		e.state = value ~= nil and A.clean(tostring(value)) or nil
	elseif w.checked ~= nil then
		e.kind = "tick"
		e.name = label(w) or picture_name(w)
		e.state = A.text(w.checked == true and "ticked" or w.checked == "mixed" and "partly_ticked" or "not_ticked")
		if not w.checked and is_own_line(w) then e.note = A.text("own_mod_off") end
	else
		e.kind = "button"
		e.name = label(w) or picture_name(w)
	end
	e.name = e.name or A.text("unnamed", A.text("button"))
	return e
end

-- the frame of a window shows its caption as the title
local function is_frame(w)
	if not DecoFrameHeader then return false end
	for _, d in ipairs(w.decorations or {}) do
		if Class.instanceOf(d, DecoFrameHeader) then return true end
	end
	return false
end

--[[
	Walks a window: things that can be pressed go to items, other words to
	texts. The words inside a pressable widget are its name and not listed
	again. area is the part with the scroll bar, if the widget is in one.
--]]
local function collect(w, out, depth, area)
	if w.visible == false or depth > 30 then return end
	if depth > 0 and not is_pane(w) and is_pressable(w) then
		local e = describe(w)
		e.area = area
		out.items[#out.items + 1] = e
	elseif depth > 0 then
		local text, caption = own_text(w), A.clean(w.captiontext)
		if caption ~= "" and is_frame(w) and not out.title then
			out.title = caption
		elseif text or caption ~= "" then
			out.words[#out.words + 1] = { text = text or caption, caption = not text, area = area,
				x = w.screenx or 0, y = w.screeny or 0 }
			if type(rawget(w, "text")) == "string" then return end     -- its lines are its children
		end
	end
	if w.dyTarget ~= nil then area = area or w end
	for _, child in ipairs(w.children or {}) do collect(child, out, depth + 1, area) end
end

--[[
	Line by line, as one reads. What can be scrolled stays together, even
	where parts of it are far outside the window at the moment.
--]]
local function by_place(a, b)
	if a.area ~= b.area then
		a, b = a.area and { x = a.area.screenx, y = a.area.screeny } or a, b.area and { x = b.area.screenx, y = b.area.screeny } or b
	end
	if math.abs(a.y - b.y) > 6 then return a.y < b.y end
	return a.x < b.x
end

-- ------------------------------------------------------------- windows

local function open_choice(root)
	for _, w in ipairs(root.dropdownUi and root.dropdownUi.children or {}) do
		if w.visible ~= false and w.owner and w.owner.open then return w end
	end
	return nil
end

local function front_window(root)
	for _, w in ipairs(root.children) do
		if w.visible ~= false and is_pane(w) then return w end
	end
	return nil
end

local function find()
	local root = sdlext.getUiRoot()
	if not root then return nil end
	local window = front_window(root)
	if not window then return nil end
	local choice = open_choice(root)
	local out = { items = {}, texts = {}, words = {}, root = root, window = window, choice = choice }
	collect(choice or window, out, 0)
	table.sort(out.items, by_place)
	table.sort(out.words, by_place)
	-- the name of a group is said with its entries
	local groups = {}
	for _, e in ipairs(out.items) do
		if e.group then groups[e.group] = true end
	end
	for _, word in ipairs(out.words) do
		if word.caption and not out.title and not choice then out.title = A.clean(word.text)
		elseif not groups[A.clean(word.text)] then A.lines(word.text, out.texts) end
	end
	if choice then out.title = label(choice.owner) end
	out.key = tostring(choice or window)
	return out
end

local function focused(context)
	local items = context.items
	if #items == 0 then return nil end
	for i, e in ipairs(items) do
		if e.widget == W.widget then
			W.index = i
			return e, i
		end
	end
	W.index = math.max(1, math.min(W.index, #items))
	W.widget = items[W.index].widget
	return items[W.index], W.index
end

local function entry_text(e)
	local text = e.name
	if e.state then text = text .. (text:find(":$") and " " or ", ") .. e.state end
	if e.disabled then text = text .. ", " .. A.text("unavailable") end
	return text
end

-- scrolls so that somebody who watches can see the focused line
local function show(e)
	local parent = e.widget.parent
	while parent do
		if parent.dyTarget ~= nil and parent.innerHeight and parent.innerHeight > parent.h then
			local top = e.y - parent.screeny
			if top < 0 then parent.dyTarget = math.max(0, parent.dyTarget + top - 10)
			elseif top + e.widget.h > parent.h then
				parent.dyTarget = parent.dyTarget + top + e.widget.h - parent.h + 10
			end
			return
		end
		parent = parent.parent
	end
end

-- ------------------------------------------------------------ dragging

local function place_line(w)
	local all, i, n = w.parent.children, nil, 0
	for _, other in ipairs(all) do
		if is_movable(other) then
			n = n + 1
			if other == w then i = n end
		end
	end
	local e = describe(w)
	return A.screens.with_position(e.state and e.name .. ", " .. e.state or e.name, i, n)
end

-- one place to the left or right, as if dragged over the neighbour
local function carry(step)
	local w = W.carried.widget
	local all = w.parent.children
	local neighbour = all[A.index_of(all, w) + step]
	if not neighbour or rawget(neighbour, "dragPlaceholder") == nil then return false end
	w:startDrag(w.screenx, w.screeny, 1)
	w:onDraggableEntered(w, neighbour)
	w:stopDrag(w.screenx, w.screeny, 1)
	return true
end

-- back to where it was picked up
local function put_back()
	local w, from = W.carried.widget, W.carried.from
	for _ = 1, 200 do
		local at = A.index_of(w.parent.children, w)
		if at == from or not carry(at < from and 1 or -1) then break end
	end
end

-- ------------------------------------------------------------- actions

local function go_to(context, i)
	W.index, W.widget = i, context.items[i].widget
	places[context.window] = W.widget
	show(context.items[i])
	A.screens.expect_answer(0.1)
end

function W.move(step)
	local context = A.screens.context
	local e, i = focused(context)
	if not e then
		A.speech.answer(A.text("nothing_here"))
	elseif W.carried then
		carry(step)
		A.speech.answer(place_line(W.carried.widget))
		A.screens.told()
	else
		go_to(context, math.max(1, math.min(i + step, #context.items)))
	end
end

--[[
	Some windows hold more than a hundred entries. This goes to the next
	heading, or from the part with the scroll bar to what stands below it.
--]]
function W.next_part(step)
	local context = A.screens.context
	local e, i = focused(context)
	if not e or W.carried then return end
	local items = context.items
	local function starts(k)
		return k == 1 or items[k].kind == "group" or items[k].area ~= items[k - 1].area
	end
	repeat i = i + step until not items[i] or starts(i)
	go_to(context, math.max(1, math.min(i, #items)))
end

function W.choose()
	local context = A.screens.context
	local e = focused(context)
	if not e then return end
	if W.carried then
		A.speech.answer(A.text("put_down", place_line(W.carried.widget)))
		W.carried = nil
		return
	end
	if e.disabled then
		A.speech.answer(entry_text(e))
		return
	end
	if e.kind == "field" then
		context.root:setfocus(e.widget)
		A.speech.answer(A.text("typing"))
		return
	end
	if e.kind == "movable" then
		W.carried = { widget = e.widget, from = A.index_of(e.widget.parent.children, e.widget) }
		A.speech.answer(A.text("picked_up", e.name))
		return
	end
	-- to be looked at only, unless the loader is set up for writing mods
	if e.kind == "achievement" and not e.widget.onclicked then W.info() return end
	A.log("loader window: pressed %s", e.name)
	places[context.window] = e.widget
	e.widget:clicked(1)
	A.screens.expect_answer(0.3)
end

--[[
	Closes an open drop-down list or the window, through the loader's own
	answer to Escape. Some windows can only be left by one of their buttons.
--]]
function W.escape()
	local context = A.screens.context
	if W.carried then
		put_back()
		A.speech.answer(A.text("put_back", place_line(W.carried.widget)))
		A.screens.told()
		W.carried = nil
	elseif context.choice then
		context.choice.owner:destroyDropDown()
	elseif context.window.dismissible and context.window.keydown then
		context.window:keydown(SDLKeycodes.ESCAPE)
	else
		A.speech.answer(A.text("no_way_back"))
	end
end

function W.info()
	local e = focused(A.screens.context)
	local parts = {}
	if e then
		local title = A.clean(e.widget.tooltip_title)
		if title ~= "" and title ~= e.name then parts[#parts + 1] = title end
		if A.clean(e.widget.tooltip) ~= "" then parts[#parts + 1] = e.widget.tooltip end
	end
	A.speech.answer(#parts > 0 and A.join(parts) or A.text("no_info"))
end

A.screens.register {
	id = "loader_window",
	order = 100,
	menu = true,
	hint = function(context) return context.window.dismissible and "hint_loader" or "hint_loader_buttons" end,
	find = find,
	move = function(_, _, step) W.move(step) end,
	next_page = function() W.next_part(1) end,
	previous_page = function() W.next_part(-1) end,
	key_words = { next_page = "act_next_page", previous_page = "act_previous_page" },
	choose = function() W.choose() end,
	back = function() W.escape() end,
	info = function() W.info() end,
	-- such as the number of ticked squads
	text = function(context) return context.texts end,
	intro = function(context)
		-- a new window starts at its first entry, one that was open before
		-- and a closed list where the player was
		if context.choice then
			W.index = context.choice.owner.choice or 1
			W.widget = nil
			W.from = context.choice.owner
			return { context.title }
		end
		if W.from then
			W.widget, W.from = W.from, nil
		else
			W.widget, W.index = places[context.window], 1
		end
		W.carried, W.group = nil, nil
		local out, length = { context.title or A.text("loader_window") }, 0
		for _, line in ipairs(context.texts) do length = length + #line end
		if length <= 900 then
			for _, line in ipairs(context.texts) do out[#out + 1] = line end
		elseif #context.texts > 0 then
			out[#out + 1] = context.texts[1]
			out[#out + 1] = A.text("more_text")
		end
		return out
	end,
	focus = function(context)
		local e, i = focused(context)
		if not e then return nil end
		-- the group is said when the focus comes into it
		if e.group ~= W.group then W.group, W.group_at = e.group, e.widget
		elseif e.widget ~= W.group_at then W.group_at = nil end
		local text = A.screens.with_position(entry_text(e), i, #context.items)
		if e.group and W.group_at then text = e.group .. ". " .. text end
		local state = e.state or ""
		if e.note then text, state = text .. ". " .. e.note, state .. ". " .. e.note end
		return tostring(e.widget), text, state .. (e.disabled and "" or " ")
	end,
	-- the intro starts a window anew, so reading must not use it
	read = function(context)
		local parts = { context.title or A.text("loader_window") }
		local group = nil
		for _, line in ipairs(context.texts) do parts[#parts + 1] = line end
		for _, e in ipairs(context.items) do
			if e.group ~= group then
				group = e.group
				parts[#parts + 1] = group
			end
			parts[#parts + 1] = entry_text(e)
		end
		local e = focused(context)
		if e and #context.items > 1 then parts[#parts + 1] = A.text("focus_on", e.name) end
		return parts
	end,
	buffers = function(context)
		local e = focused(context)
		local item, list = {}, {}
		if e then
			item[1] = entry_text(e)
			item[2] = e.note
			A.lines(e.widget.tooltip, item)
		end
		for _, other in ipairs(context.items) do list[#list + 1] = entry_text(other) end
		return {
			{ key = "item", label = A.text("buffer_item"), lines = item, bound = true },
			{ key = "screen", label = A.text("buffer_screen"), lines = context.texts },
			{ key = "list", label = A.text("buffer_list"), lines = list },
		}
	end,
}
