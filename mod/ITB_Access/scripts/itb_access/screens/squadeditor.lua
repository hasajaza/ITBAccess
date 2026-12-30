--[[
	Putting together a squad of one's own from the mechs of all squads.

	The game shows one class at a time as a page of pictures. Here the arrows
	go through the mechs of all classes one after the other, and behind the
	last one stands the button that confirms the three.
--]]
local A = ...
local G = A.game

local COLUMNS, FULL = 6, 3

local E = { confirm = false }          -- confirm: the last entry is in focus
A.squad_editor = E

local function count(list, wanted)
	local n = 0
	for _, v in ipairs(list) do if v == wanted then n = n + 1 end end
	return n
end

-- all mechs in the order of the classes
local function entries(e)
	local out = {}
	for c, class in ipairs(e.classes) do
		for i, mech in ipairs(class.mechs) do
			out[#out + 1] = { class = c - 1, place = i - 1, mech = mech, count = #class.mechs }
		end
	end
	return out
end

-- where the game's focus is; the same mech could stand in two classes
local function here(e, list)
	for i, entry in ipairs(list) do
		if entry.class == e.class and entry.mech == e.focus then return i end
	end
	return nil
end

local function chosen_names(e)
	local out = {}
	for _, mech in ipairs(e.chosen) do
		out[#out + 1] = G.mech_type(e.mechs[mech] and e.mechs[mech].type).name
	end
	return out
end

local function chosen_line(e)
	local names = chosen_names(e)
	if #names == 0 then return A.text("none_chosen") end
	local line = A.text("chosen_mechs", #names, FULL, table.concat(names, ", "))
	if #names == FULL then
		line = line .. ". " .. A.actions.key_name("start_button") .. ": " .. (A.game_text("Gamepad_Confirm_Squad") or "")
	end
	return line
end

local function mech_text(e, entry, with_class)
	local mech = e.mechs[entry.mech] or {}
	if not mech.unlocked then
		return A.text("locked_mech") .. ". " .. (A.game_text("Hangar_Custom_Locked", mech.squad) or "")
	end
	local kind, times = G.mech_type(mech.type), count(e.chosen, entry.mech)
	-- otherwise the class is said once, when the focus comes into it
	if not with_class then kind.class = nil end
	local text = G.mech_line(kind)
	if times == 1 then text = text .. ", " .. A.text("chosen")
	elseif times > 1 then text = text .. ", " .. A.text("chosen_times", times) end
	return text
end

local function confirm_text(e)
	local text = A.game_text("Gamepad_Confirm_Squad") or ""
	if #e.chosen < FULL then text = text .. ", " .. A.text("unavailable") end
	return text
end

local function state_of(view)
	local e = G.squad_editor(view.hangar)
	return e, entries(e)
end

local function go(view, target, number)
	A.walk.to(function()
		local e, list = state_of(view)
		local i = here(e, list)
		if not i then return nil end
		if e.class ~= target.class then
			local way = (target.class - e.class) % #e.classes
			return way <= #e.classes / 2 and "rt" or "lt"
		end
		return A.walk.in_grid(list[i].place, target.place, COLUMNS, target.count)
	end, nil, number)
	A.screens.hold(A.walk.busy)
end

A.screens.register {
	id = "squad_editor",
	order = 20,
	menu = true,
	hint = "hint_editor",
	find = function()
		local hangar, view = A.scene.view("Hangar"), A.scene.view("MainMenu")
		if not hangar or not view or not G.hangar(hangar.object).editing then return nil end
		-- nothing else may be open above it
		local front = A.scene.front
		if front.class ~= "Hangar" and front.class ~= "HangarMech" and front.class ~= "MainMenu" then return nil end
		view.hangar = hangar.object
		return { key = hangar.object, view = view }
	end,
	intro = function(context)
		E.confirm, E.class = false, nil
		return { A.game_text("Hangar_Custom") or A.text("window"), chosen_line(state_of(context.view)) }
	end,
	focus = function(context)
		local e, list = state_of(context.view)
		local state = chosen_line(e)
		if E.confirm then
			return "confirm", A.screens.with_position(confirm_text(e), #list + 1, #list + 1), state
		end
		local i = here(e, list)
		if not i then return nil end
		local entry = list[i]
		local text = A.screens.with_position(mech_text(e, entry), i, #list + 1)
		-- the class is said when it changes
		if E.class ~= entry.class then
			E.class, E.class_at = entry.class, i
		end
		if E.class_at == i then text = G.class_name(e.classes[entry.class + 1].id) .. ". " .. text end
		return i, text, state
	end,
	move = function(context, _, step, again)
		if again and A.walk.busy() then return end
		local e, list = state_of(context.view)
		local at = E.confirm and #list + 1 or A.walk.goal() or here(e, list) or 1
		local to = at + step
		if to > #list then E.confirm = true
		elseif to >= 1 then
			E.confirm = false
			go(context.view, list[to], to)
		end
		A.screens.expect_answer()
	end,
	-- these keys mean the mech the focus goes to, so they wait for the way there
	choose = function(context)
		if E.confirm then A.screens.current.start_button(context) return end
		A.walk.after(function()
			local e, list = state_of(context.view)
			local entry = list[here(e, list) or 0]
			local mech = entry and e.mechs[entry.mech]
			if not mech then return end
			if not mech.unlocked then A.speech.answer(A.text("not_added"))
			elseif #e.chosen >= FULL then A.speech.answer(A.text("squad_full"))
			else A.pad.press("a") end
		end)
	end,
	remove = function(context)
		A.walk.after(function()
			local e, list = state_of(context.view)
			local entry = list[not E.confirm and here(e, list) or 0]
			if not entry or count(e.chosen, entry.mech) == 0 then A.speech.answer(A.text("not_chosen"))
			else A.pad.press("x") end
		end)
	end,
	-- the game's box shows what the line has said already, and the class
	info = function(context)
		local on_the_way = A.walk.busy()
		A.walk.after(function()
			local e, list = state_of(context.view)
			local entry = list[here(e, list) or 0]
			if E.confirm or not entry then A.speech.answer(chosen_line(e))
			else A.speech.answer(mech_text(e, entry, true)) end
			-- the arrival itself would say the same once more
			if on_the_way then A.screens.told() end
		end)
	end,
	start_button = function(context)
		if #state_of(context.view).chosen < FULL then
			A.speech.answer(A.game_text("Hangar_Num_Mech_Error") or A.text("needs_mechs"))
		else
			A.walk.after(function() A.pad.press("start") end)
		end
	end,
	read = function(context)
		local e, list = state_of(context.view)
		local out = { A.game_text("Hangar_Custom") or "", chosen_line(e) }
		local class = nil
		for _, entry in ipairs(list) do
			if entry.class ~= class then
				class = entry.class
				out[#out + 1] = G.class_name(e.classes[class + 1].id)
			end
			out[#out + 1] = mech_text(e, entry)
		end
		return out
	end,
	buffers = function(context)
		local e, list = state_of(context.view)
		local at = here(e, list)
		local item, all, chosen = { E.confirm and confirm_text(e) or at and mech_text(e, list[at]) }, {}, {}
		for _, entry in ipairs(list) do all[#all + 1] = mech_text(e, entry) end
		for _, mech in ipairs(e.chosen) do
			chosen[#chosen + 1] = G.mech_line(G.mech_type(e.mechs[mech] and e.mechs[mech].type))
		end
		return {
			{ key = "item", label = A.text("buffer_item"), lines = item, bound = true },
			{ key = "mechs", label = A.text("buffer_mechs"), lines = chosen },
			{ key = "list", label = A.text("buffer_list"), lines = all },
			{ key = "keys", label = A.text("buffer_keys"), lines = A.window.hint_lines(context.view) },
		}
	end,
}
