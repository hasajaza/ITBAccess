--[[
	The list of squads: which are unlocked, what a locked one costs, and what
	has been won with each. The game shows the medals and coins as pictures.

	The game puts eight squads on a page, in two columns, and has two pages.
	The arrows go through all of them in the order of reading.
--]]
local A = ...
local G = A.game

local COLUMNS, ON_PAGE, PAGES = 2, 8, 2

-- what the game has written in the frame of a squad: a price and a remark
local function written(view, control)
	local price, words = nil, {}
	for _, t in ipairs(A.scene.texts_in(view, control)) do
		local text = A.clean(t.s)
		if text:match("^%d+$") then price = text elseif text ~= "" then words[#words + 1] = text end
	end
	return price, words
end

local function medal_words(choice)
	local out = {}
	for _, m in ipairs(G.medals(choice)) do
		if m.level then out[#out + 1] = A.text("medal", m.islands, m.level_name) end
	end
	return #out > 0 and A.text("medals", table.concat(out, ", ")) or nil
end

local function squad_text(view, control, choice)
	local out = { G.squad_title(choice) }
	if G.squad_unlocked(choice) then
		local _, words = written(view, control)
		out[1] = words[1] or out[1]
		out[#out + 1] = medal_words(choice)
		local won, all = 0, G.squad_achievements(choice)
		for _, a in ipairs(all) do if a.won then won = won + 1 end end
		if #all > 0 then out[#out + 1] = A.text("won_count", won, #all) end
	else
		local price, words = written(view, control)
		-- where the others only have the word for locked, these two show their name
		if choice == G.RANDOM_SQUAD or choice == G.CUSTOM_SQUAD then
			out[1] = table.remove(words, 1) or out[1]
		end
		out[#out + 1] = A.text("locked")
		if price then out[#out + 1] = A.text(price == "1" and "coins_one" or "coins", price) end
		local locked = A.game_text("Hangar_Locked")
		for _, word in ipairs(words) do
			if word ~= locked and word ~= out[1] then out[#out + 1] = word end
		end
	end
	return table.concat(out, ", ")
end

local function squad_lines(choice)
	local out = {}
	local about = G.squad_about(choice)
	if about then A.lines(about, out) end
	if not G.squad_unlocked(choice) then return out end
	for _, mech in ipairs(G.squad_mechs(choice)) do out[#out + 1] = G.mech_line(G.mech_type(mech)) end
	for _, line in ipairs(G.squad_won(choice)) do out[#out + 1] = line end
	return out
end

-- the eight frames of the squads; the controls after them turn the page
local function frames(view)
	local out = {}
	for _, c in ipairs(view.controls) do
		if #out < ON_PAGE and c.class ~= "Button" then out[#out + 1] = c end
	end
	return out
end

-- the place among all squads, from 0 on
local function place(object)
	local list = G.squad_list(object)
	return list.focus and list.page * ON_PAGE + list.focus
end

local function go(object, to)
	A.walk.to(function()
		local list = G.squad_list(object)
		local page = math.floor(to / ON_PAGE)
		if list.page ~= page then return page > list.page and "rt" or "lt" end
		return A.walk.in_grid(list.focus, to % ON_PAGE, COLUMNS, ON_PAGE)
	end, nil, to)
	A.screens.hold(A.walk.busy)
end

A.window.define {
	id = "squads",
	class = "SquadList",
	index = function(context) return place(context.view.object) end,
	describe = function(context)
		local view = context.view
		local list, all = G.squad_list(view.object), frames(view)
		local choice, control = list.choices[(list.focus or -1) + 1], all[(list.focus or -1) + 1]
		if not choice or not control then return nil end
		return {
			text = squad_text(view, control, choice),
			-- said when the squad has just been bought
			state = G.squad_title(choice) .. ", " .. A.text(G.squad_unlocked(choice) and "unlocked" or "locked"),
			i = place(view.object) + 1, n = ON_PAGE * PAGES,
			lines = squad_lines(choice),
		}
	end,
	text = function(context)
		-- the coins in the corner, the page, the total
		local out, all = {}, frames(context.view)
		for _, t in ipairs(context.view.texts) do
			local text, in_frame = A.clean(t.s), false
			for _, c in ipairs(all) do
				in_frame = in_frame or t.ax >= c.x and t.ax <= c.x + c.w and t.ay >= c.y and t.ay <= c.y + c.h
			end
			if not in_frame and text ~= "" then
				if #out == 0 and text:match("^%-?%d+$") then
					out[1] = A.text(text == "1" and "coins_one" or "coins", text)
				elseif out[#out] and out[#out]:match("^%d+%s*/%s*%d+$") then
					out[#out] = text .. ": " .. out[#out]       -- the number stands above its name
				else
					out[#out + 1] = text
				end
			end
		end
		return out
	end,
	intro = function(context)
		local view, out = context.view, { context.view.title }
		for _, t in ipairs(view.texts) do
			local text = A.clean(t.s)
			if text:match("^%-?%d+$") then
				out[2] = A.text(text == "1" and "coins_one" or "coins", text)
				break
			end
		end
		return out
	end,
	things = function(context)
		local out, list = {}, G.squad_list(context.view.object)
		for i, control in ipairs(frames(context.view)) do
			if list.choices[i] then out[#out + 1] = squad_text(context.view, control, list.choices[i]) end
		end
		return out
	end,
	move = function(context, _, step, again)
		if again and A.walk.busy() then return end
		local here = A.walk.goal() or place(context.view.object)
		local to = here and here + step
		if to and to >= 0 and to < ON_PAGE * PAGES then go(context.view.object, to) end
		A.screens.expect_answer()
	end,
}
