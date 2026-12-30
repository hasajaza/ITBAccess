--[[
	News about a pilot, which come up on the map after a battle: promoted,
	deceased, revived. A portrait shows who was promoted, and the new skill
	stands in a frame of its own.
--]]
local A = ...
local G = A.game

local PILOT, NAME = 0x1c, 0x14           -- in the window, in the pilot

-- "New Skill Unlocked:" and the skill are one line
local function words(view)
	local out = {}
	for _, t in ipairs(view.texts) do
		local text = not t.used and A.clean(t.s) or ""
		if text ~= "" and #out > 0 and out[#out]:sub(-1) == ":" then
			out[#out] = out[#out] .. " " .. text
		elseif text ~= "" then
			out[#out + 1] = text
		end
	end
	return out
end

local function lines(context)
	local out = words(context.view)
	-- the other news have the name in their words
	local name = A.clean(G.peek("s", G.peek("u", context.view.object, PILOT) or 0, NAME) or "")
	if name ~= "" and not table.concat(out, " "):find(name, 1, true) then table.insert(out, 1, name) end
	for _, line in ipairs(A.window.hint_lines(context.view)) do out[#out + 1] = line end
	return out
end

A.window.define {
	id = "news",
	class = "PilotNews",
	hint = false,
	heard_first = true,
	buttons = true,
	-- one window tells about all pilots, one after the other
	page = function(object) return " " .. tostring(G.peek("u", object, PILOT)) end,
	text = lines,
	things = function() return {} end,
	buffers = function(context)
		return { { key = "screen", label = A.text("buffer_screen"), lines = lines(context) } }
	end,
}
