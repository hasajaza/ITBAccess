--[[
	Choosing the Time Traveler. The game shows portraits, and in the place of
	pilots who are not unlocked yet a lock: neither their name nor what they
	can do. The mod says no more than that.
--]]
local A = ...
local G = A.game

local function pilot_text(i, pilot)
	if not pilot then
		return (A.game_text("Hangar_NoTraveler") or "")
	elseif not pilot.unlocked then
		return A.text("locked_pilot")
	end
	-- the first place belongs to the pilot of the last timeline
	return (i == 1 and A.text("last_pilot") .. ", " or "") .. (pilot.name or "")
end

local function pilot_lines(pilot)
	return pilot and pilot.unlocked and G.pilot_type(pilot.id).lines or {}
end

local function whole(i, pilot)
	local lines = pilot_lines(pilot)
	return pilot_text(i, pilot) .. (#lines > 0 and ". " .. table.concat(lines, " ") or "")
end

A.window.define {
	id = "pilots",
	class = "PilotScreen",
	hint = "hint_pilots",
	index = function(context) return G.pilot_focus(context.view.object) end,
	describe = function(context, index)
		local all = G.pilots(context.view.object)
		if all[index + 1] == nil then return nil end
		return {
			text = whole(index + 1, all[index + 1]),
			i = index + 1, n = #all,
			lines = pilot_lines(all[index + 1]),
		}
	end,
	things = function(context)
		local out = {}
		for i, pilot in ipairs(G.pilots(context.view.object)) do out[#out + 1] = whole(i, pilot) end
		return out
	end,
	-- in the game's own order right goes to the next pilot, down to the next row
	move = function(_, _, step, again)
		if again and A.pad.busy() then return end
		A.pad.press(step > 0 and "right" or "left")
		A.screens.expect_answer()
	end,
	choose = function(context)
		local pilot = G.pilots(context.view.object)[(G.pilot_focus(context.view.object) or -1) + 1]
		if pilot and pilot.unlocked then A.pad.press("a")
		else A.speech.answer(pilot and A.text("locked_pilot") or A.game_text("Hangar_NoTraveler") or "") end
	end,
}
