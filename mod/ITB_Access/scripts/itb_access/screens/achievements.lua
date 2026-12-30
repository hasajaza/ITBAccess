--[[
	The achievements, three for each squad and a page of general ones. The
	game shows pictures; what they stand for appears for the focused one only.
--]]
local A = ...
local G = A.game

-- the squad an achievement belongs to is written above its three pictures
local function squad_of(entry)
	local key = entry.id and entry.id:match("^(.-)_%d$")
	return key and A.game_text("TipTitle_" .. key) or nil
end

local function line(entry)
	local a = G.achievement(entry.id)
	return a.title .. ", " .. A.text(a.won and "won" or "not_won") .. ". " .. A.clean(a.about)
end

-- the entries of the page in front that can be reached
local function on_page(state)
	local out = {}
	for i, entry in ipairs(state.entries) do
		if entry.open and entry.page == state.page then out[#out + 1] = i end
	end
	return out
end

--[[
	Where the game goes from a place when a button is pressed. In a row it
	goes round from the end to the beginning; up and down go by the length of
	the row one comes from, and to the nearest open entry of the new one.
	Closed entries are passed over, but after five of them it gives up and
	stays. So the next entry of the list may need a way round.
--]]
local ROWS = {
	[0] = { first = 1, last = 45, length = 12, last_row = 37, last_length = 9 },
	[1] = { first = 46, last = 70, length = 10, last_row = 66, last_length = 5 },
}

local function neighbour(state, from, button)
	local entries, rows = state.entries, ROWS[state.page]
	local length, at = from < rows.last_row and rows.length or rows.last_length, from
	for _ = 1, 5 do
		local column = (at - rows.first) % length
		if button == "down" then at = at + length
		elseif button == "up" then at = at - length
		elseif button == "right" then at = column == length - 1 and at + 1 - length or at + 1
		else at = column == 0 and at - 1 + length or at - 1 end
		at = math.max(rows.first, math.min(at, rows.last))
		if (button == "up" or button == "down") and not entries[at].open then
			local start, best = math.floor((at - 1) / length) * length, nil
			for c = 0, length - 2 do
				local entry, distance = entries[start + c + 1], math.abs(c - (from - 1) % length)
				if entry and entry.open and (not best or distance < best) then
					best, at = distance, start + c + 1
				end
			end
		end
		if entries[at].open then return at end
	end
	return from
end

-- the first button on the shortest way, nil on arrival or without a way
local function first_step(state, to)
	if state.focus == to then return nil end
	local queue, seen = { { at = state.focus } }, { [state.focus] = true }
	for _, here in ipairs(queue) do
		for _, button in ipairs({ "right", "left", "down", "up" }) do
			local at = neighbour(state, here.at, button)
			if at == to then return here.first or button end
			if not seen[at] then
				seen[at] = true
				queue[#queue + 1] = { at = at, first = here.first or button }
			end
		end
	end
	return nil
end

local function go(object, to)
	A.walk.to(function()
		local state = G.achievements(object)
		if not state.entries[to] or not state.entries[state.focus] then return nil end
		if state.entries[to].page ~= state.page then return nil end
		return first_step(state, to)
	end, nil, to)
	A.screens.hold(A.walk.busy)
end

local said = nil           -- the squad said last

A.window.define {
	id = "achievements",
	class = "AchScreen",
	hint = "hint_achievements",
	page = function(object) return G.achievement_page(object) end,
	index = function(context) return G.achievement_focus(context.view.object) end,
	describe = function(context, index)
		local state = G.achievements(context.view.object)
		local entry, open = state.entries[index], on_page(state)
		if not entry then return nil end
		local text, squad = line(entry), squad_of(entry)
		if squad and squad ~= said then text = squad .. ". " .. text end
		said = squad
		return { text = text, i = A.index_of(open, index), n = #open }
	end,
	text = function() return {} end,
	intro = function(context)
		said = nil
		return { context.view.title }
	end,
	things = function(context)
		local out, last = {}, nil
		local state = G.achievements(context.view.object)
		for _, entry in ipairs(state.entries) do
			if entry.page == state.page then
				local squad = squad_of(entry)
				if squad ~= last then
					out[#out + 1] = entry.open and squad or squad .. ", " .. A.text("locked")
				end
				last = squad
				if entry.open then out[#out + 1] = line(entry) end
			end
		end
		return out
	end,
	move = function(context, _, step, again)
		if again and A.walk.busy() then return end
		local state = G.achievements(context.view.object)
		local open = on_page(state)
		local at = A.index_of(open, A.walk.goal()) or A.index_of(open, state.focus)
		local to = at and open[at + step] or not at and open[1]
		if to then go(context.view.object, to) end
		A.screens.expect_answer()
	end,
	next_page = function() A.pad.press("y") end,
	previous_page = function() A.pad.press("x") end,
	key_words = { x_button = "act_squad_medals", previous_page = "act_squad_medals",
		y_button = "act_general_medals", next_page = "act_general_medals" },
}
