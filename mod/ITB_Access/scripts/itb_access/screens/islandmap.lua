--[[
	The map of the islands, where the player chooses the next one.

	Under the pointer the game shows a panel about an island: the company, its
	CEO, the environment, and pictures of the Vek its scanner has found. An
	island that the profile has not opened yet has no name there, only how
	many islands it takes, so the mod does not tell the name either.
--]]
local A = ...
local C, Maps = A.campaign, A.maps

-- The islands never change places.
local WHERE = { [0] = "top_left", "bottom_centre", "centre_right", "bottom_right", "top_centre" }

local function where(number)
	return A.text("where_" .. WHERE[number])
end

local function heading(id)
	return (A.game_text(id) or ""):gsub(":$", "")
end

local function vek_lines(number)
	local vek, leader = C.scanner(number)
	if not vek then return {} end
	return {
		heading("Island_Threat_Scanner_Text") .. ": " .. table.concat(vek, ", "),
		heading("Island_Boss") .. ": " .. tostring(leader),
	}
end

local function closed_text(island)
	local many = A.game_text(island.needed == 1 and "Island_Unlock_Single" or "Island_Unlock_Mult")
	return A.game_text("Island_Unlock", island.needed, many)
end

local function island_entry(map, number)
	local i = C.island(map, number)
	if not i then return nil end
	local e = { id = "island" .. number, target = { island = number }, lines = {} }
	local parts = {}
	if i.open or i.secured then
		parts[1] = A.text("island_at", i.short or i.name or "", where(number))
	else
		parts[1] = A.text("island_unknown", where(number))
	end
	if i.secured then
		-- the game shows no panel for it any more
		parts[2] = A.game_text("Island_Secured_Text")
		e.target.once = true
	elseif not i.open then
		parts[2], parts[3] = heading("Island_Locked_Text"), closed_text(i)
	else
		parts[2] = i.name
		if i.ceo then parts[3] = heading("Island_CEO") .. " " .. i.ceo end
		if i.environment then parts[4] = heading("Island_Environment") .. ": " .. i.environment end
		for _, line in ipairs(vek_lines(number)) do parts[#parts + 1] = line end
		e.can = true
	end
	e.text = A.join(parts)
	for _, line in ipairs(parts) do e.lines[#e.lines + 1] = line end
	if e.can then A.lines(i.about, e.lines) end
	return e
end

local function last_entry(map)
	local region = C.last_region(map)
	local e = { id = "island4", target = { island = C.LAST_ISLAND }, can = true }
	e.text = A.join { A.text("place_at", region and region.name or A.game_text("Region_Volcanic_Hive") or "", where(4)),
		A.game_text("Mission_Final") }
	e.lines = A.lines(A.game_text("TipText_FinalMission"), { e.text })
	return e
end

local function take(_, e)
	if e.can then
		Maps.choose(e.target)
	else
		A.speech.answer(e.text)
	end
end

local function point(_, e)
	Maps.point_at(e.target)
end

local function islands(map)
	local out = {}
	for number = 0, 3 do out[#out + 1] = island_entry(map, number) end
	if C.last_island_open(map) then out[#out + 1] = last_entry(map) end
	for _, e in ipairs(out) do e.choose, e.show = take, point end
	return out
end

local function entries(context)
	local map = C.map()
	if not map then return {} end
	local out = islands(map)
	for _, e in ipairs(Maps.status(map)) do out[#out + 1] = e end
	for _, e in ipairs(Maps.mechs(map)) do out[#out + 1] = e end
	return out
end

local campaign = nil         -- number of the campaign in which the player saw this map last

A.island_map = A.window.list {
	id = "island_map",
	hint = "hint_island_map",
	waits = Maps.covered_soon,
	game_keys = A.game.mech_key_lines,
	kept = true,
	find = function()
		local map = Maps.in_front()
		if not map or not map.world or map.opened then return nil end
		return { key = Maps.visit, view = Maps.view() }
	end,
	entries = entries,
	-- the first island that can be chosen
	begin = function(_, list)
		for _, e in ipairs(list) do
			if e.can then return e.id end
		end
	end,
	seen = function()
		local map = C.map()
		return map and map.over >= 0 and "island" .. map.over or nil
	end,
	title = function() return A.text("island_map") end,
	intro = function()
		-- another campaign begins with the first island again
		if Maps.campaigns ~= campaign then campaign, A.island_map.at = Maps.campaigns, nil end
		return Maps.opening { A.text("island_map") }
	end,
	again = function() return Maps.new_alerts() end,
	text = Maps.texts,
	text_waits = true,
	extra = function()
		local map = C.map()
		return { { key = "resources", label = A.text("resources"), lines = map and Maps.status_lines(map) or {} } }
	end,
	key_words = { back = false },
	back = Maps.no_way_back,
	-- what it spends belongs to an island that is finished
	y_button = function() A.speech.answer(A.text("not_now")) end,
}
