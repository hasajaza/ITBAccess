--[[
	The hangar: the squad, its mechs, the Time Traveler, and the way into a new
	campaign.

	The game spreads this over two sides that are edited with different
	buttons, and some of it can only be clicked. Here it is one list that the
	arrows go through, as in version 2. The game's own focus is taken along, so
	the picture shows what is being read, and Enter sends the button the game
	has for it.
--]]
local A = ...
local G = A.game

local NONE, MEDALS, FIRST_MECH = 7, 3, 4     -- numbers of the game's focus

local H = { at = nil }
A.hangar = H

-- ------------------------------------------------- the entries of the list

local function names(mechs)
	if #mechs == 0 then return A.text("none_chosen") end
	local out = {}
	for _, m in ipairs(mechs) do out[#out + 1] = G.mech_type(m.type).name end
	return table.concat(out, ", ")
end

-- The frames of the mechs, from top to bottom.
local function frames(view)
	local out = {}
	for _, c in ipairs(view.controls) do
		if c.class == "KaijuButton" then out[#out + 1] = c end
	end
	return out
end

--[[
	One mech as the game draws it: name, health, move, class, a sign for flying
	or armoured, and a picture for each weapon.
--]]
local function mech_stop(view, frame, mech, number, flown)
	local kind, name, numbers = G.mech_type(mech.type), nil, {}
	for _, t in ipairs(A.scene.texts_in(view, frame)) do
		local text = A.clean(t.s)
		if text:match("^%d+$") then numbers[#numbers + 1] = text
		elseif not name then name = text end
	end
	local m = { name = name or kind.name, class = kind.class, health = tonumber(numbers[1]) or kind.health,
		move = tonumber(numbers[2]) or kind.move, weapons = {} }
	for _, picture in ipairs(A.scene.pictures_in(view, frame)) do
		if picture:find("icon_flying", 1, true) then m.flying = true end
		if picture:find("icon_armor", 1, true) then m.armoured = true end
	end
	for _, w in ipairs(mech.weapons) do m.weapons[#m.weapons + 1] = G.weapon_name(w) end
	local line = G.mech_line(m)
	if flown then line = A.text("flies", line) end
	return {
		id = "mech" .. number, side = G.SQUAD, focus = FIRST_MECH + number - 1, press = "back",
		text = line, lines = { A.text("mech_edit") }, name = m.name,
	}
end

local function build(hangar, traveler)
	local object = hangar.object
	local state = G.hangar(object)
	local mechs = G.hangar_mechs(object)
	local out = {}
	local function add(stop) out[#out + 1] = stop end

	local start = A.game_text("Button_Hangar_Start") or ""
	local ready = #mechs == 3
	add { id = "start", press = "start", blocked = not ready and A.text("needs_mechs") or nil,
		text = ready and start or start .. ", " .. A.text("unavailable") .. ". " .. A.text("needs_mechs") }

	local title = hangar.title or G.squad_title(state.choice)
	local about = {}
	A.lines(G.squad_about(state.choice), about)
	add { id = "squad", side = G.SQUAD, focus = NONE, press = "a", lines = about,
		text = (A.game_text("Button_Hangar_Squad") or "") .. ", " .. title .. ". " .. names(mechs),
		state = title .. ". " .. names(mechs) }

	if state.choice == G.CUSTOM_SQUAD then
		add { id = "edit", side = G.SQUAD, focus = NONE, press = "y",
			text = A.game_text("Button_Hangar_Recustom"), state = names(mechs) }
	elseif state.choice == G.RANDOM_SQUAD then
		-- the game has the first of these for the mouse only
		add { id = "reroll", click = "Button_Hangar_Reroll", side = G.SQUAD, focus = NONE,
			text = A.game_text("Button_Hangar_Reroll"), state = names(mechs) }
		add { id = "chaos", side = G.SQUAD, focus = NONE, press = "y",
			text = A.game_text("Button_Hangar_RandomRoll"), state = names(mechs) }
	end

	local medals = {}
	for _, m in ipairs(G.medals(state.choice)) do medals[#medals + 1] = m.text end
	add { id = "medals", side = G.SQUAD, focus = MEDALS,
		text = (A.game_text("Hangar_Island_Victory_Title") or "") .. ": " .. table.concat(medals, ", "),
		lines = { A.game_text("Hangar_Island_Victory") } }
	local achievements = G.squad_achievements(state.choice)
	if #achievements == 0 then
		add { id = "no_achievements", side = G.SQUAD, focus = MEDALS, text = A.game_text("No_Achievements") }
	end
	for i, a in ipairs(achievements) do
		add { id = "achievement" .. i, side = G.SQUAD, focus = MEDALS - i,
			text = a.title .. ", " .. A.text(a.won and "won" or "not_won") .. ". " .. A.clean(a.about) }
	end

	-- The mechs of the Secret Squad are their own pilots. Then the frame of the
	-- Time Traveler stays empty.
	local lines = traveler and A.scene.free_lines(traveler) or {}
	local who = table.remove(lines, 1)

	local flown = "?"
	for i, frame in ipairs(frames(hangar)) do
		if mechs[i] then
			local here = who ~= nil and state.traveler_mech == i - 1
			local stop = mech_stop(hangar, frame, mechs[i], i, here)
			if here then flown = stop.name end
			add(stop)
		end
	end

	if who then
		add { id = "traveler", side = G.TRAVELER, press = "a", state = who .. ". " .. table.concat(lines, " "),
			text = (A.game_text("Button_Hangar_Pilot") or "") .. ", " .. who .. ". " .. table.concat(lines, " ") }
		if G.free_pilots(object) > 1 then
			add { id = "random_pilot", side = G.TRAVELER, press = "x", state = who .. ". " .. table.concat(lines, " "),
				text = A.game_text("Button_Hangar_Random_Pilot") }
		end
		if #mechs > 0 then
			add { id = "traveler_mech", side = G.TRAVELER, press = "y", state = flown,
				text = A.text("traveler_mech", flown) }
		end
		add { id = "rename", side = G.TRAVELER, press = "back", state = who,
			text = (A.game_text("Gamepad_Rename") or "") .. ", " .. who }
	end
	add { id = "leave", text = A.game_text("Button_Hangar_Back"), leave = true }
	return out
end

--[[
	The list is made anew when something on the screen has changed. That the
	Time Traveler has gone over to another mech is a picture only, so it is
	looked at by itself.
--]]
local kept = {}
local function stops()
	local hangar = A.scene.view("Hangar")
	if not hangar then return {} end
	local flown = G.hangar(hangar.object).traveler_mech
	if kept.changed ~= A.scene.version or kept.flown ~= flown then
		kept = { changed = A.scene.version, flown = flown, list = build(hangar, A.scene.view("HangarMech")) }
	end
	return kept.list
end

local function current()
	local list = stops()
	for i, stop in ipairs(list) do
		if stop.id == H.at then return stop, i, #list end
	end
	return list[1], 1, #list
end

-- ------------------------------------------------- taking the focus along

local RING = { [7] = 0, [3] = 1, [4] = 2, [5] = 3, [6] = 4 }

--[[
	The next press on the way from the game's focus to the wanted one. Down
	goes none, medals, three mechs, none; the achievements lie to the right of
	the medals. Nil when it is there.
--]]
function H.step(state, side, focus)
	if side and state.side ~= side then return side == G.SQUAD and "rt" or "lt" end
	if side ~= G.SQUAD or state.focus == focus then return nil end
	if state.focus < MEDALS then
		if focus <= MEDALS then return focus > state.focus and "left" or "right" end
		return "down"
	end
	if focus < MEDALS then
		if state.focus == MEDALS then return "right" end
		focus = MEDALS
	end
	local way = (RING[focus] - (RING[state.focus] or 0)) % 5
	return way <= 2 and "down" or "up"
end

--[[
	Brings the game to an entry of the list. With enter, the press or the click
	that belongs to the entry comes at the end.
--]]
local function go(object, stop, enter)
	A.walk.to(function()
		local state = G.hangar(object)
		if stop.leave then return enter and state.focus ~= NONE and "b" or nil end
		return H.step(state, stop.side, stop.focus)
	end, enter and function()
		if stop.leave then A.pad.press("b")
		elseif stop.click then A.mouse.press("Hangar", stop.click)
		elseif stop.press then A.pad.press(stop.press) end
	end)
end

-- Somebody uses a real controller: the list follows the game's focus.
local function follow(object)
	local state = G.hangar(object)
	local now = state.side * 10 + state.focus
	if A.walk.busy() or A.pad.busy() or A.mouse.busy() then H.seen = now return end
	if not H.seen or now == H.seen then H.seen = now return end
	H.seen = now
	local here = current()
	if here and here.side == state.side and (here.focus or state.focus) == state.focus then return end
	for _, stop in ipairs(stops()) do
		if stop.side == state.side and (stop.focus or state.focus) == state.focus then
			H.at = stop.id
			return
		end
	end
end

-- "Edit Squad" and "Edit Time Traveler" are buttons for the two sides of the
-- picture. They lead to the first entry of that side here.
local function to_side(id)
	return function(context)
		for _, stop in ipairs(stops()) do
			if stop.id == id then
				H.at = id
				go(context.view.object, stop)
			end
		end
		A.screens.expect_answer(0)
	end
end

-- ---------------------------------------------------------- the screen

A.screens.register {
	id = "hangar",
	order = 10,
	menu = true,
	hint = "hint_hangar",
	find = function()
		local view, hangar = A.scene.front, A.scene.view("Hangar")
		if not hangar then H.visit, H.at, H.seen = nil, nil, nil end
		if not hangar or not view or (view.class ~= "Hangar" and view.class ~= "HangarMech") then return nil end
		local state = G.hangar(hangar.object)
		if state.editing or state.launching then return nil end
		return { key = hangar.object, view = hangar }
	end,
	-- the whole story once per visit; coming back from a window needs none,
	-- only what has come of putting a squad together
	intro = function(context)
		if H.visit == context.key then return { H.at == "edit" and current().state or nil } end
		H.visit = context.key
		local out = { A.text("hangar") }
		for _, stop in ipairs(stops()) do
			if stop.id == "squad" then out[#out + 1] = stop.state end
			if stop.id == "traveler" then out[#out + 1] = (A.game_text("Hangar_Traveler_Heading") or "") .. ", " .. stop.state end
		end
		return out
	end,
	focus = function(context)
		follow(context.view.object)
		local stop, i, n = current()
		if not stop then return nil end
		H.at = stop.id
		return stop.id, A.screens.with_position(stop.text or "", i, n), stop.state or ""
	end,
	move = function(context, _, step)
		local _, i = current()
		local to = stops()[i + step]
		if to then
			H.at = to.id
			go(context.view.object, to)
		end
		A.screens.expect_answer(0)
	end,
	choose = function(context)
		local stop = current()
		if not stop then return end
		if stop.blocked then A.speech.answer(stop.blocked) return end
		go(context.view.object, stop, true)
	end,
	next_page = to_side("squad"),
	previous_page = to_side("traveler"),
	key_words = { next_page = "act_edit_squad", previous_page = "act_edit_traveler" },
	back = function(context) go(context.view.object, { leave = true }, true) end,
	-- the game shows a box for the weapons of a mech; about the rest the mod
	-- has said, or has in its lines, what the game says there
	info = function(context)
		local stop = current()
		if not stop then return end
		local lines = stop.focus and stop.focus >= FIRST_MECH and stop.focus ~= NONE
			and A.scene.box_lines(context.view) or stop.lines or {}
		A.speech.answer(#lines > 0 and A.join(lines) or stop.text)
	end,
	read = function()
		local out = { A.text("hangar") }
		for _, stop in ipairs(stops()) do out[#out + 1] = stop.text end
		return out
	end,
	buffers = function(context)
		local stop = current()
		local item, list, mechs = { stop and stop.text }, {}, {}
		local function add(lines)
			for _, line in ipairs(lines or {}) do
				if not A.index_of(item, line) then item[#item + 1] = line end
			end
		end
		if stop and stop.focus and stop.focus ~= NONE then add(A.scene.box_lines(context.view)) end
		add(stop and stop.lines)
		for _, s in ipairs(stops()) do
			list[#list + 1] = s.text
			if s.id:match("^mech") then mechs[#mechs + 1] = s.text end
		end
		return {
			{ key = "item", label = A.text("buffer_item"), lines = item, bound = true },
			{ key = "mechs", label = A.text("buffer_mechs"), lines = mechs },
			{ key = "list", label = A.text("buffer_list"), lines = list },
			{ key = "keys", label = A.text("buffer_keys"), lines = A.window.hint_lines(context.view) },
		}
	end,
}
