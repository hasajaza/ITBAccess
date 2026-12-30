--[[
	The end of a timeline: lost, or saved by the last battle.

	The game writes this over the main menu, which is hidden meanwhile. Of the
	pilots who are still alive one goes on into the next timeline. The game
	shows only their portraits; who they are is in the box that comes with the
	key for information. Without a pilot there is one button, which leads back
	to the main menu.
--]]
local A = ...
local G = A.game

local PILOT = "pilot"

local function name(pilot) return A.clean(G.peek("s", pilot, 0x14)) end

-- the game's own focus stands on one of the portraits
local function show(number)
	return function(context)
		local menu = context.view.object
		local at = G.ending_focus(menu)
		if at == number then return false end
		A.walk.to(function()
			local now = G.ending_focus(menu)
			if not now or now == number then return nil end
			return now < number and "right" or "left"
		end)
		return true
	end
end

local function take()
	-- only when the focus is where the player has just heard it
	A.walk.after(function() A.pad.press("a") end)
	A.screens.expect_answer(1)
end

local function entries(context)
	local view, out = context.view, {}
	local pilots = G.ending_pilots(view.object)
	for i, pilot in ipairs(pilots) do
		local lines = G.pilot_lines(pilot)
		out[i] = {
			id = PILOT .. i, group = A.text("buffer_pilots"), lines = lines, show = show(i), choose = take,
			text = A.join({ name(pilot), unpack(lines) }),
		}
	end
	if #pilots == 0 then
		out[1] = { id = "leave", text = A.game_text("Gamepad_Return_To_Main_Menu") or "", choose = take }
	end
	for i, line in ipairs(A.scene.free_lines(view)) do
		if i > 1 then out[#out + 1] = { id = "text" .. i, text = line } end
	end
	return out
end

A.window.list {
	id = "ending",
	class = "MainMenu",
	order = 60,
	hint = "hint_ending",
	heard_first = true,
	when = function(view)
		return G.ending(view.object) and not G.credits_open(view.object) and #view.texts > 0
	end,
	entries = entries,
	seen = function(context)
		local at = G.ending_focus(context.view.object)
		return at and #G.ending_pilots(context.view.object) > 0 and PILOT .. at or nil
	end,
	title = function(context) return A.scene.free_lines(context.view)[1] or "" end,
	intro = function(context) return A.scene.free_lines(context.view) end,
	text = function() return {} end,
	key_words = { back = false },
	back = function() A.speech.answer(A.text("no_way_back")) end,
}
