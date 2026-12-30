--[[
	The choice of the language. Every language is written in its own signs,
	and a voice may have no sound for them, so the English name is added.
--]]
local A = ...

local function line(control)
	local name = A.scene.control_name(control)
	-- signs beyond the Latin ones take three bytes, or two from 0xCC on
	if control.id and name:find("[\204-\239]") then
		name = name .. ", " .. control.id:gsub("^Language_", ""):gsub("_", " ")
	end
	return name
end

--[[
	The languages stand in three columns, and the last one is shorter. The
	game itself stops at the end of a column. Up comes before right, and left
	before down, so that the way never leads through a gap.
--]]
local function go(to, number)
	A.walk.to(function()
		local view = A.scene.view("LanguageMenu")
		local c = view and A.scene.focused(view)
		if not c or c.object == to.object then return nil end
		if to.y < c.y then return "up" end
		if to.x ~= c.x then return to.x > c.x and "right" or "left" end
		return "down"
	end, nil, number)
	A.screens.hold(A.walk.busy)
end

A.window.define {
	id = "language",
	class = "LanguageMenu",
	move = function(context, _, step, again)
		if again and A.walk.busy() then return end
		local _, focused = A.scene.focused(context.view)
		local at = A.walk.goal() or focused
		local to = at and context.view.controls[at + step]
		if to then go(to, at + step) end
		A.screens.expect_answer()
	end,
	index = function(context)
		local c = A.scene.focused(context.view)
		return c and c.object
	end,
	describe = function(context)
		local c, i = A.scene.focused(context.view)
		return { text = line(c), i = i, n = #context.view.controls }
	end,
	text = function() return {} end,
	things = function(context)
		local out = {}
		for _, c in ipairs(context.view.controls) do out[#out + 1] = line(c) end
		return out
	end,
	only_list = true,
}
