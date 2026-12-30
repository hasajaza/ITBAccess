--[[
	The credits. The game rolls them over the main menu and draws the whole
	list from the first moment on, so it can be read at any speed.

	After the last battle of a won game they are the end of the story: first a
	picture without words, then a page about the victory, then the credits.
	The page and the credits stay until the player goes on.
--]]
local A = ...
local G = A.game

local PAGE, ROLLING = 3, 4   -- steps of the closing scene; before them the picture

-- the lines of the page about the victory, and those of the credits
local function parts(view)
	local page, credits = {}, {}
	local first = A.game_text("Credits_Studio")
	local won, out = G.ending(view.object), credits
	if won then out = page end
	for _, line in ipairs(A.scene.free_lines(view)) do
		if won and out == page and first and line:sub(1, #first) == first then out = credits end
		out[#out + 1] = line
	end
	return page, credits
end

local function lines(context)
	local page, credits = parts(context.view)
	if context.step < PAGE then return { A.text("closing_scene") } end
	return context.step == PAGE and page or credits
end

local function title(context)
	return context.step == ROLLING and { A.text("credits") } or {}
end

A.screens.register {
	id = "credits",
	order = 70,
	menu = true,
	arrows_read = true,
	back_button = "a",
	find = function()
		-- the picture has no texts, so it does not count as the window in front
		local view = A.scene.view("MainMenu")
		if not view or not G.credits_open(view.object) then return nil end
		local step = math.max(G.credits_step(view.object) or ROLLING, PAGE - 1)
		if step >= PAGE and A.scene.front ~= view then return nil end
		return { key = view.object .. "/" .. step, view = view, step = step }
	end,
	intro = function(context)
		local out = title(context)
		if context.step ~= ROLLING then
			for _, line in ipairs(lines(context)) do out[#out + 1] = line end
		end
		if context.step == PAGE then out[#out + 1] = A.text("hint_victory_page") end
		if context.step == ROLLING then
			out[#out + 1] = A.text(G.ending(context.view.object) and "hint_last_credits" or "hint_credits")
		end
		return out
	end,
	choose = function(context)
		if context.step < PAGE then A.speech.answer(A.text("closing_scene"))
		else A.window.go_on("MainMenu") end
	end,
	buffers = function(context)
		return { { key = "screen", label = title(context)[1] or A.text("buffer_screen"), lines = lines(context) } }
	end,
	read = function(context)
		local out = title(context)
		for _, line in ipairs(lines(context)) do out[#out + 1] = line end
		return out
	end,
}
