--[[
	A mission before it starts: the box of a region that the player has
	opened, with the threat, the objectives, a warning about the surroundings,
	a small map of the battlefield and the words of the CEO.

	Here it is a list. It begins with the button that starts the mission and
	ends with the one that goes back. The CEO's words are said by talk.lua.
--]]
local A = ...
local C, Maps = A.campaign, A.maps

local function opened()
	local map = Maps.in_front()
	local region = map and map.opened and C.region(map, map.opened)
	if not region then return nil end
	local phase = C.region_phase(region)
	return (phase == "open" or phase == "opening") and map or nil, region
end

local function press(button)
	return function()
		A.pad.press(button)
		A.screens.expect_answer(2)
	end
end

local function entries()
	local map, region = opened()
	if not map then return {} end
	local out = { { id = "start", text = A.game_text("Mission_Map_Deploy"), choose = press("a") } }

	local threat = C.threat(region)
	out[#out + 1] = {
		id = "threat", text = A.game_text(threat) or "",
		lines = threat == "Mission_Final" and Maps.explained("FinalMission") or Maps.explained(threat),
	}
	local objectives = C.objectives(region)
	for i, o in ipairs(objectives) do
		out[#out + 1] = {
			id = "objective" .. i, text = A.text("bonus_objective", A.region_map.objective_line(region, o)),
			lines = A.region_map.about_objective(o),
		}
	end
	local w = C.warning(region)
	if w then
		out[#out + 1] = { id = "warning", text = A.text("warning", w.text), lines = { w.name, w.about } }
	end
	local board = C.board(region)
	for i, line in ipairs(board and A.tiles.summary(board) or {}) do
		out[#out + 1] = { id = "map" .. i, group = A.text("mission_map"), text = line }
	end
	out[#out + 1] = { id = "cancel", text = A.game_text("Gamepad_Cancel"), choose = press("b") }
	return out
end

-- one opening of the box from the next, also when it is the same region
local opening, shut = 0, true

local function title(context)
	return (A.region_map.called(context.region))
end

A.window.list {
	id = "mission",
	order = 12,
	hint = "hint_mission",
	find = function()
		local map, region = opened()
		if not map then
			local now = C.map()
			shut = shut or not now or not now.opened
			return nil
		end
		if shut then opening, shut = opening + 1, false end
		return { key = opening, view = Maps.view(), region = region }
	end,
	entries = entries,
	title = title,
	intro = function(context) return { title(context) } end,
	text = Maps.texts,
	extra = function(context)
		local briefing = C.briefing(context.region)
		local board = C.board(context.region)
		return {
			{ key = "briefing", label = A.text("buffer_briefing"), lines = briefing and A.lines(briefing) or {} },
			{ key = "map", label = A.text("mission_map"), lines = board and A.tiles.summary(board) or {} },
		}
	end,
	back = press("b"),
}
