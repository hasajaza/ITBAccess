--[[
	The last window before a campaign: the difficulty, four switches for the
	contents of the Advanced Edition, and Start.

	The first line is no control for the game but a mere text between two
	arrows; the rest are ordinary controls, which scene.lua can read.
--]]
local A = ...
local G = A.game

local DIFFICULTY, START = 0, 5
local NAMES = { "Toggle_Easy", "Toggle_Normal", "Toggle_Hard", "Toggle_Unfair" }

--[[
	The one text of the window that is the name of a difficulty. It belongs to
	the first line then and is no running text any more.
--]]
local function level(view)
	if view.level then return view.level end
	for _, t in ipairs(view.texts) do
		local text = t.control == 0 and A.clean(t.s)
		for _, name in ipairs(text and NAMES or {}) do
			if text == A.game_text(name) then
				t.used, view.level = true, text
				return text
			end
		end
	end
	return "?"
end

-- what stands above the switches: "Advanced Content:"
local function heading(view)
	level(view)
	return ((A.scene.free_lines(view, true)[1] or ""):gsub(":$", ""))
end

local group = nil          -- true when the last thing said was a switch

A.window.define {
	id = "difficulty",
	class = "AdvancedOptions",
	hint = "hint_difficulty",
	index = function(context) return G.difficulty_focus(context.view.object) end,
	describe = function(context, index)
		local view = context.view
		if index == DIFFICULTY then
			group = false
			return { text = A.text("difficulty", level(view)), state = level(view), i = 1, n = START + 1 }
		end
		local c = view.controls[index]
		if not c then return nil end
		local text = A.scene.control_line(c)
		if index < START and not group then text = heading(view) .. ". " .. text end
		group = index < START
		return { text = text, state = table.concat(A.scene.state_words(c), ", "), i = index + 1, n = START + 1 }
	end,
	intro = function(context) return { context.view.title } end,
	text = function() return {} end,
	read = function(context)
		local view = context.view
		local out = { view.title, A.text("difficulty", level(view)), heading(view) }
		for _, c in ipairs(view.controls) do out[#out + 1] = A.scene.control_line(c) end
		return out
	end,
	things = function(context)
		local out = { A.text("difficulty", level(context.view)) }
		for _, c in ipairs(context.view.controls) do out[#out + 1] = A.scene.control_line(c) end
		return out
	end,
}
