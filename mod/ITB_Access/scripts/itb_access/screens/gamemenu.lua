--[[
	The game's menu during a campaign, opened with Escape.

	On its left are the buttons. On its right the game shows how the campaign is
	doing: the achievements and medals of the squad, the islands, the time
	played and the difficulty, much of it as pictures or by colour. Here it is
	one list that the arrows go through.

	The game's focus is taken along to the buttons and to the achievements. For
	the achievement in focus the game shows how far it has got, and that is
	read with it.
--]]
local A = ...
local G = A.game

local ISLANDS = { "Island_Archive", "Island_RST_Corp", "Island_Pinnacle", "Island_Detritus" }
local LEVELS = { "Easy", "Normal", "Hard", "Unfair" }
local HEADINGS = {
	squad = "Game_Menu_Squad_Achievements_Title", islands = "Game_Menu_Island_Progress_Title",
	time = "Game_Menu_Timeline_Playtime_Title", difficulty = "Game_Menu_Difficulty_Title",
}
local LONGEST = 0.5        -- seconds to wait for what the game says about an achievement

local M = { at = nil, seen = nil, group = nil }

local function heading(name)
	return A.game_text(HEADINGS[name]) or ""
end

-- the words the game has written below one of its headings, up to the next one
local function below(view, name)
	local top, bottom = nil, math.huge
	for _, t in ipairs(view.texts) do
		if A.clean(t.s) == heading(name) then top = t.y end
	end
	if not top then return {} end
	for other in pairs(HEADINGS) do
		for _, t in ipairs(view.texts) do
			if A.clean(t.s) == heading(other) and t.y > top then bottom = math.min(bottom, t.y) end
		end
	end
	local found, out = {}, {}
	for _, t in ipairs(view.texts) do
		if t.control == 0 and t.y > top and t.y < bottom then found[#found + 1] = t end
	end
	table.sort(found, function(a, b) return a.y < b.y end)
	for _, t in ipairs(found) do out[#out + 1] = A.clean(t.s) end
	return out
end

-- What the game explains when the mouse is over the difficulty. In controller
-- mode it cannot be called up, but the texts are the same.
local function about_difficulty(level)
	local out = {}
	for _, name in ipairs(LEVELS) do
		if level == A.game_text("Toggle_" .. name) then A.lines(A.game_text("TipText_Hangar" .. name), out) end
	end
	local extra = {}
	for _, e in ipairs({ { IsNewMissions, "Toggle_NewMissions" }, { IsNewEnemies, "Toggle_NewEnemies" },
		{ IsNewEquipment, "Toggle_NewEquipment" } }) do
		if e[1] and e[1]() then extra[#extra + 1] = A.game_text(e[2]) end
	end
	if #extra == 0 then
		out[#out + 1] = A.game_text("Menu_NoNewContent")
	else
		out[#out + 1] = (A.game_text("Menu_NewContent") or "") .. " " .. table.concat(extra, ", ")
	end
	return out
end

-- the lines of the game's box about an achievement that say how it is doing
local function progress(view, a)
	local known, out = { [A.clean(a.title)] = true }, {}
	for _, line in ipairs(A.lines(a.about, {})) do known[line] = true end
	for _, line in ipairs(A.scene.box_lines(view)) do
		if not known[line] then out[#out + 1] = line end
	end
	return out
end

local function entries(view)
	local menu, out = G.game_menu(view.object), {}
	for i, button in ipairs(menu.buttons) do
		for _, c in ipairs(view.controls) do
			if c.object == button then
				out[#out + 1] = { id = "button" .. i, button = i - 1, text = A.scene.control_line(c) }
			end
		end
	end

	local choice = G.squad_choice((menu.achievements[1] or ""):match("^(.-)_%d$"))
	if choice then
		local added = G.campaign_added_squad()
		for i, a in ipairs(G.squad_achievements(choice, added)) do
			local lines = menu.examined == i - 1 and progress(view, a) or {}
			local text = a.title .. ", " .. A.text(a.won and "won" or "not_won") .. ". " .. A.clean(a.about)
			out[#out + 1] = { id = "achievement" .. i, examine = i - 1, title = A.clean(a.title), group = heading("squad"),
				text = A.join { text, unpack(lines) }, state = A.join(lines) }
		end
		local medals = {}
		for _, m in ipairs(G.medals(choice, added)) do medals[#medals + 1] = m.text end
		out[#out + 1] = { id = "medals", lines = { A.game_text("Hangar_Island_Victory") },
			text = (A.game_text("Hangar_Island_Victory_Title") or "") .. ": " .. table.concat(medals, ", ") }
	end

	local islands = {}
	for i, name in ipairs(ISLANDS) do
		islands[i] = (A.game_text(name) or name) .. " " .. A.text(menu.secured[i] and "secured" or "not_secured")
	end
	out[#out + 1] = { id = "islands", text = heading("islands") .. ": " .. table.concat(islands, ", ") }
	out[#out + 1] = { id = "time", text = heading("time") .. ": " .. table.concat(below(view, "time"), " ") }
	local words = below(view, "difficulty")
	out[#out + 1] = { id = "difficulty", lines = about_difficulty(words[1]),
		text = heading("difficulty") .. ": " .. table.concat(words, ", ") }
	return out
end

local function current(view)
	local list = entries(view)
	for i, e in ipairs(list) do
		if e.id == M.at then return e, i, list end
	end
	return list[1], 1, list
end

-- the next press on the way to an entry, nil on arrival
local function step(object, entry, since)
	local focus, examined = G.game_menu_focus(object)
	if entry.examine then
		if examined ~= entry.examine then return examined < entry.examine and "right" or "left" end
		-- the explanation is drawn a moment later
		local view = A.scene.view("GameMenu")
		local there = view and A.scene.box_lines(view)[1] == entry.title
		if not there and A.now() - since < LONGEST then return false end
		return nil
	end
	if examined >= 0 then return "left" end
	if entry.button and entry.button ~= focus then return focus < entry.button and "down" or "up" end
	return nil
end

local function go(object, entry, done)
	local since = A.now()
	M.seen = nil
	A.walk.to(function() return step(object, entry, since) end, done)
	A.screens.hold(A.walk.busy)
end

-- Somebody uses a real controller: the list follows the game's focus.
local function follow(object)
	local focus, examined = G.game_menu_focus(object)
	local now = examined >= 0 and "achievement" .. examined + 1 or "button" .. focus + 1
	if not M.at or M.seen and now ~= M.seen and not A.walk.busy() and not A.pad.busy() then M.at = now end
	M.seen = now
end

-- what there is to know about an entry beyond its name; nil for a button
local function more(entry)
	if entry.lines then return A.join(entry.lines) end
	return not entry.button and entry.text or nil
end

A.window.define {
	id = "game_menu",
	class = "GameMenu",
	title = "Escape_Title",
	hint = "hint_game_menu",
	only_list = true,
	index = function(context)
		follow(context.view.object)
		return M.at
	end,
	describe = function(context)
		local e, i, list = current(context.view)
		if not e then return nil end
		local text = e.text
		if e.group and e.group ~= M.group then text = e.group .. ". " .. text end
		M.group = e.group
		return { text = text, state = e.state, lines = e.lines, i = i, n = #list }
	end,
	intro = function()
		M.at, M.seen, M.group = nil, nil, nil
		return { A.game_text("Escape_Title") }
	end,
	-- the clock runs on, and all the rest is in the list
	text = function() return {} end,
	things = function(context)
		local out = {}
		for i, e in ipairs(entries(context.view)) do out[i] = e.text end
		return out
	end,
	move = function(context, _, by)
		local _, i, list = current(context.view)
		if list[i + by] then
			M.at = list[i + by].id
			go(context.view.object, list[i + by])
		end
		A.screens.expect_answer(0)
	end,
	choose = function(context)
		local e = current(context.view)
		if not e then return end
		if e.button then
			go(context.view.object, e, function() A.pad.press("a") end)
		else
			A.speech.answer(more(e))
		end
	end,
	info = function(context)
		local e = current(context.view)
		A.speech.answer(e and more(e) or A.text("no_info"))
	end,
}
