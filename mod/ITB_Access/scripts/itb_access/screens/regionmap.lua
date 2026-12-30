--[[
	The map of one island with its regions, where the player chooses the next
	mission.

	A region that is not available yet is dark on the screen and has no name,
	but the rewards that it holds are drawn on it. The game knows its name and
	its objectives already; the mod says only what is shown.
--]]
local A = ...
local C, Maps = A.campaign, A.maps

local M = {}

-- ---------------------------------------------------------- where it lies

--[[
	Places in words, as "top left" or "centre", measured against the spread of
	all regions of the island. No two regions may get the same words: of those
	in the same corner one is then the upper and one the lower.
--]]
local function band(value, lowest, highest)
	if highest == lowest then return 2 end
	local part = (value - lowest) / (highest - lowest)
	return part < 0.34 and 1 or part > 0.66 and 3 or 2
end

local ACROSS, DOWN = { "left", "centre", "right" }, { "top", "centre", "bottom" }

local function places(regions)
	local spots, by_word = {}, {}
	local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
	for _, r in ipairs(regions) do
		local area = C.area(r.object)
		if not area then return {} end
		local spot = { number = r.number, x = area.x + area.w / 2, y = area.y + area.h / 2 }
		spots[#spots + 1] = spot
		x1, x2 = math.min(x1, spot.x), math.max(x2, spot.x)
		y1, y2 = math.min(y1, spot.y), math.max(y2, spot.y)
	end
	for _, s in ipairs(spots) do
		s.row, s.column = band(s.y, y1, y2), band(s.x, x1, x2)
		local word = DOWN[s.row] .. "_" .. ACROSS[s.column]
		if word == "centre_centre" then word = "centre" end
		s.word = A.text("where_" .. word)
		by_word[word] = by_word[word] or {}
		table.insert(by_word[word], s)
	end
	for _, same in pairs(by_word) do
		if #same > 1 then
			table.sort(same, function(a, b) return a.y < b.y end)
			local down = same[#same].y - same[1].y
			table.sort(same, function(a, b) return a.x < b.x end)
			local across = same[#same].x - same[1].x
			local kinds = across > down and { "left", "middle", "right" } or { "upper", "middle", "lower" }
			if across <= down then table.sort(same, function(a, b) return a.y < b.y end) end
			for i, s in ipairs(same) do
				local kind = #same == 2 and i == 2 and 3 or i
				s.word = kinds[kind] and A.text("where_which", s.word, A.text("which_" .. kinds[kind]))
					or A.text("where_number", s.word, i, #same)
			end
		end
	end
	local out = {}
	for _, s in ipairs(spots) do out[s.number] = s end
	return out
end

--[[
	The regions with their places in words, in the order in which one reads:
	from the top to the bottom and there from left to right.
--]]
local kept = {}

local function all(map)
	if kept.changed == A.scene.version and kept.map == map.object and kept.island == map.island then return kept.list end
	local list = C.regions(map)
	local spots = places(list)
	for _, r in ipairs(list) do r.spot = spots[r.number] end
	table.sort(list, function(a, b)
		local p, q = a.spot, b.spot
		if not p or not q then return a.number < b.number end
		if p.row ~= q.row then return p.row < q.row end
		return p.x < q.x
	end)
	kept = { changed = A.scene.version, map = map.object, island = map.island, list = list }
	return list
end

-- "Safeguard Valley, centre right", or "Region at the top left"
local function called(r)
	local where = r.spot and r.spot.word
	if r.name and r.name ~= "" then
		return where and A.text("place_at", r.name, where) or r.name
	end
	return where and A.text("region_at", where) or A.text("region")
end

-- ------------------------------------------------------------- objectives

local KINDS = { [0] = "reputation", "power", "core", "pod" }

local function amount(kind, count)
	return A.text("reward_" .. (KINDS[kind] or "other") .. (count == 1 and "_one" or ""), count)
end

-- "2 reputation, 1 grid power"
local function sum(objectives, field)
	local total, out = {}, {}
	for _, o in ipairs(objectives) do total[o.kind] = (total[o.kind] or 0) + o[field] end
	for kind = 0, 3 do
		if (total[kind] or 0) > 0 then out[#out + 1] = amount(kind, total[kind]) end
	end
	return table.concat(out, ", ")
end

-- How an objective went, once the battle is over. That of the combat
-- simulation pays nothing.
local function result_line(o)
	if o.reached <= 0 then return o.text .. ", " .. A.text("failed") end
	if o.worth <= 0 then return A.text("reached", o.text) end
	if o.reached < o.worth then return A.text("paid_part", o.text, o.reached, amount(o.kind, o.worth)) end
	return A.text("paid", o.text, amount(o.kind, o.worth))
end

local function objective_line(r, o)
	if r.state ~= C.MISSION then return result_line(o) end
	return o.worth > 0 and A.text("pays", o.text, amount(o.kind, o.worth)) or o.text
end
M.objective_line, M.result_line, M.sum, M.amount = objective_line, result_line, sum, amount

-- the game's explanation of what an objective pays
local EXPLAINED = { [0] = "RepObj", "PowerObj", "CoreObj", "PodObj" }

function M.about_objective(o)
	return Maps.explained(EXPLAINED[o.kind] or "")
end

-- ---------------------------------------------------------------- entries

local function state_line(r)
	if r.state == C.MISSION then return A.text("mission_available") end
	if r.state == C.LOST then return A.game_text("Mission_Failed") end
	if r.empty then return A.game_text("Mission_None") end
	if r.state == C.DONE then return A.game_text("Victory_Title") end
	return A.text("not_available_yet")
end

--[[
	What is said about a region, and the lines to read about it. The box of a
	lost region shows no objectives.
--]]
local function describe(map, r)
	local parts = { called(r) .. ", " .. state_line(r) }
	local lines = {}
	local objectives = r.state ~= C.LOST and not r.empty and C.objectives(r) or {}
	if r.state == C.MISSION then
		local threat = C.threat(r)
		parts[#parts + 1] = A.game_text(threat)
		for _, o in ipairs(objectives) do parts[#parts + 1] = A.text("bonus_objective", objective_line(r, o)) end
		local w = C.warning(r)
		if w then parts[#parts + 1] = A.text("warning", w.text) end
		for _, line in ipairs(parts) do lines[#lines + 1] = line end
		local about = A.game_text("TipText_" .. threat)
		if about then table.insert(lines, 3, about) end
		if w and w.about then lines[#lines + 1] = w.about end
	elseif r.state == C.DONE then
		for _, o in ipairs(objectives) do parts[#parts + 1] = objective_line(r, o) end
		for _, line in ipairs(parts) do lines[#lines + 1] = line end
	else
		if #objectives > 0 then parts[#parts + 1] = A.text("rewards", sum(objectives, "worth")) end
		for _, line in ipairs(parts) do lines[#lines + 1] = line end
	end
	if #objectives > 1 and r.state == C.MISSION then
		lines[#lines + 1] = A.text("in_total", sum(objectives, "worth"))
	end
	local names, by_number = {}, {}
	for _, other in ipairs(all(map)) do by_number[other.number] = other end
	for _, number in ipairs(C.borders(map, r)) do
		if by_number[number] then names[#names + 1] = called(by_number[number]) end
	end
	if #names > 0 then lines[#lines + 1] = A.text("borders", table.concat(names, "; ")) end
	return A.join(parts), lines
end

local function region_entry(map, r)
	local e = { id = "region" .. r.number, region = r }
	e.text, e.lines = describe(map, r)
	e.target = { region = r.object, name = r.name, once = r.state == C.HIDDEN }
	e.show = function(_, entry) Maps.point_at(entry.target) end
	e.choose = function(_, entry)
		if r.state == C.MISSION then
			Maps.choose(entry.target)
		else
			A.speech.answer(entry.text)
		end
	end
	return e
end

--[[
	When the island is done, the game offers what the CEO gives and the way to
	the other islands. These buttons come first then.
--]]
local function button_entry(id, text, button)
	return { id = id, text = text, choose = function() A.pad.press(button) A.screens.expect_answer(1) end }
end

local function entries()
	local map = C.map()
	if not map then return {} end
	local out = {}
	if map.finished or map.reward then
		out[1] = button_entry("reward", A.game_text(map.reward and "Gamepad_Claim_Reward" or "Gamepad_Spend_Reputation"), "y")
		out[2] = button_entry("leave", A.game_text("Gamepad_Leave_Island"), "b")
	end
	for _, r in ipairs(all(map)) do out[#out + 1] = region_entry(map, r) end
	for _, e in ipairs(Maps.status(map)) do out[#out + 1] = e end
	for _, e in ipairs(Maps.mechs(map)) do out[#out + 1] = e end
	return out
end

local function with_mission(map)
	local out = {}
	for _, r in ipairs(all(map)) do
		if r.state == C.MISSION then out[#out + 1] = r end
	end
	return out
end

local function title()
	local map = C.map()
	local island = map and C.island(map, map.island)
	return A.text("region_map", island and island.name or "")
end

local list
local place = nil            -- the island the player was on last, and whether it was finished

list = A.window.list {
	id = "region_map",
	hint = "hint_region_map",
	waits = Maps.covered_soon,
	game_keys = A.game.mech_key_lines,
	kept = true,
	find = function()
		local map = Maps.in_front()
		if not map or map.world or map.opened then return nil end
		return { key = Maps.visit, view = Maps.view() }
	end,
	entries = entries,
	begin = function(_, found)
		for _, e in ipairs(found) do
			if not e.region or e.region.state == C.MISSION then return e.id end
		end
	end,
	seen = function()
		local map = C.map()
		for _, r in ipairs(map and map.hovered and all(map) or {}) do
			if r.object == map.hovered then return "region" .. r.number end
		end
	end,
	title = title,
	intro = function()
		local map = C.map()
		-- on another island the list begins anew, and so it does on a finished
		-- one, where what the island has to give comes first
		local here = Maps.island_key(C.regions(map)) .. (map.finished and " finished" or "")
		if here ~= place then place, list.at = here, nil end
		if map.finished then return Maps.opening { title(), A.text("island_finished") } end
		local count = #with_mission(map)
		return Maps.opening { title(), A.text(count == 1 and "missions_one" or "missions", count) }
	end,
	again = function() return Maps.new_alerts() end,
	text = Maps.texts,
	text_waits = true,
	extra = function()
		local map = C.map()
		if not map then return {} end
		local missions = {}
		for _, r in ipairs(with_mission(map)) do missions[#missions + 1] = (describe(map, r)) end
		return {
			{ key = "missions", label = A.text("buffer_missions"), lines = missions },
			{ key = "resources", label = A.text("resources"), lines = Maps.status_lines(map) },
		}
	end,
	-- when the island is finished, the game itself says what this key does
	key_words = { back = false },
	back = function()
		local map = C.map()
		if map and map.finished then A.pad.press("b") return end
		Maps.no_way_back()
	end,
	y_button = function()
		local map = C.map()
		if map and (map.finished or map.reward) then A.pad.press("y") return end
		A.speech.answer(A.text("not_now"))
	end,
	-- N: the next region with a mission
	next_target = function(context, step)
		local map = C.map()
		local found = map and with_mission(map) or {}
		if #found == 0 then A.speech.answer(A.text("no_mission")) return end
		local all_entries, order = entries(), {}
		for i, e in ipairs(all_entries) do order[e.id] = i end
		local at, best = order[list.at] or 0, nil
		for _, r in ipairs(found) do
			local id = "region" .. r.number
			if order[id] > at then best = id break end
		end
		list.go(context, best or "region" .. found[1].number)
		A.screens.expect_answer(0)
	end,
	-- R: what the region pays
	rewards = function(context)
		local e = list.entry(context)
		local r = e and e.region
		if not r then A.speech.answer(A.text("no_info")) return end
		local objectives = C.objectives(r)
		if #objectives == 0 or r.state == C.LOST then A.speech.answer(A.text("no_rewards")) return end
		local out = {}
		if r.state ~= C.HIDDEN then
			for _, o in ipairs(objectives) do out[#out + 1] = objective_line(r, o) end
		end
		if #objectives > 1 or r.state == C.HIDDEN then
			out[#out + 1] = r.state == C.DONE and A.text("got_total", sum(objectives, "reached"), sum(objectives, "worth"))
				or A.text("in_total", sum(objectives, "worth"))
		end
		A.speech.answer(A.join(out))
	end,
}
for name, value in pairs(list) do M[name] = value end
M.called, M.describe, M.all = called, describe, all

--[[
	What has changed on the map since the player last saw it: new missions,
	and regions that were lost while the player was elsewhere. That a region
	is secured was said when the battle was over, and the game writes it over
	the region once more.
--]]
function M.news(map, objects)
	local missions, lost = {}, {}
	for _, r in ipairs(all(map)) do
		if A.index_of(objects, r.object) then
			if r.state == C.MISSION then missions[#missions + 1] = called(r)
			elseif r.state == C.LOST then lost[#lost + 1] = called(r) end
		end
	end
	local out = {}
	if #missions > 0 then
		out[#out + 1] = A.text(#missions == 1 and "new_mission" or "new_missions", table.concat(missions, "; "))
	end
	if #lost > 0 then out[#out + 1] = (A.game_text("Mission_Failed") or "") .. ": " .. table.concat(lost, "; ") end
	return #out > 0 and A.join(out) or nil
end

A.region_map = M
