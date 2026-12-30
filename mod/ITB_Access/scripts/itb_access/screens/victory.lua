--[[
	The screen after a battle. First it shows what became of the objectives,
	the experience of the pilots and how many people were protected. When a
	time pod was recovered, the pod comes next, closed, and then what is in it.

	A is the only button the game knows here, so Enter goes on wherever the
	player is in the list.
--]]
local A = ...
local C = A.campaign

local NUMBER = 700           -- the font of the number of people

-- the game takes the button only when everything has been counted
local function go_on() A.window.go_on("VictoryScreen") end

--[[
	The game draws each pilot with an origin of its own, and only the pilots.
	So the texts with one origin belong to one of them, and from left to right
	they stand in the order of the mechs. Mostly it is the experience,
	"+3 XP, 5/25", but it may also say that a pilot was promoted or killed.
--]]
local function pilots(view)
	local blocks, at = {}, {}
	for _, t in ipairs(view.texts) do
		local left = t.ax - t.x
		if math.abs(left) > 1 then
			if not at[left] then
				at[left] = { left = left, lines = {} }
				blocks[#blocks + 1] = at[left]
			end
			-- the lines of one text belong together, "Killed in Action"; only the
			-- experience has two things in them
			local line = A.clean(t.s):gsub("%s+(%d+%s*/%s*%d+)$", ", %1")
			-- what the game writes below a machine, which learns nothing
			if line:match("^%-+$") then line = A.text("no_experience") end
			table.insert(at[left].lines, line)
		end
	end
	table.sort(blocks, function(a, b) return a.left < b.left end)
	local names, out = C.crew(view.object), {}
	for i, block in ipairs(blocks) do
		local line = table.concat(block.lines, ", ")
		out[i] = names[i] and #names == #blocks and names[i] .. ": " .. line or line
	end
	return out
end

-- the results that count, and the rest of the texts by their meaning
local function results(view)
	local lost = view.title == A.game_text("Victory_RegionLost")
	local objectives = lost and {} or C.results(view.object)
	local known = { [A.game_text("Victory_Civilians") or ""] = true }
	for _, o in ipairs(objectives) do
		known[o.text], known[A.clean(o.text .. " " .. (A.game_text("Mission_Obj_Failed") or ""))] = true, true
	end
	local people, others = nil, {}
	for _, t in ipairs(view.texts) do
		local text = A.clean(t.s)
		if t.size == NUMBER then people = text
		elseif t.ax - t.x <= 1 and not t.used and not known[text] then A.lines(t.s, others) end
	end
	return objectives, others, people
end

local function summary(view)
	local out = {}
	local function add(id, group, text, lines)
		out[#out + 1] = { id = id, group = group, text = text, lines = lines, choose = go_on }
	end
	local objectives, others, people = results(view)
	add("continue", nil, A.game_text("Gamepad_Continue") or "")
	for i, o in ipairs(objectives) do
		add("objective" .. i, A.game_text("Bonus_Objetives_Title"), A.region_map.result_line(o),
			A.region_map.about_objective(o))
	end
	for i, line in ipairs(others) do add("text" .. i, nil, line) end
	for i, line in ipairs(pilots(view)) do add("pilot" .. i, A.text("buffer_pilots"), line) end
	if people then add("people", nil, (A.game_text("Victory_Civilians") or "") .. ": " .. people) end
	return out
end

A.window.list {
	id = "victory",
	class = "VictoryScreen",
	hint = "hint_victory",
	heard_first = true,
	entries = function(context) return summary(context.view) end,
	when = function(view) return C.pod(view.object) == nil end,
	intro = function(context)
		local out = { context.view.title or A.game_text("Victory_Title") }
		local objectives, others = results(context.view)
		for _, o in ipairs(objectives) do out[#out + 1] = A.region_map.result_line(o) end
		for _, line in ipairs(others) do out[#out + 1] = line end
		return out
	end,
	-- some words come later than the rest. The number of people is not one of
	-- them: it counts up, and it is in the list
	text = function(context)
		local _, others = results(context.view)
		return others
	end,
	key_words = { back = false },
	back = function() A.speech.answer(A.text("only_on")) end,
}

-- ------------------------------------------------------------------- pod

-- The game shows the boxes about all things in the pod at once.
local function contents(pod)
	local out = {}
	local contents = A.clean(A.game_text("Pod_Contents")):gsub(":$", "")
	for i, thing in ipairs(pod.things) do
		local name, lines = A.offers.describe(thing)
		local kind = thing.pilot and "pilot" or thing.weapon and "weapon" or "tip"
		out[i] = {
			id = "thing" .. i, group = contents, text = name, lines = lines, choose = go_on,
			info = function() A.info.read(kind) end,
		}
	end
	out[#out + 1] = { id = "continue", text = A.game_text("Gamepad_Continue") or "", choose = go_on }
	return out
end

A.window.list {
	id = "pod",
	class = "VictoryScreen",
	hint = "hint_victory",
	heard_first = true,
	title = "Pod_Title",
	outside = true,
	when = function(view) return C.pod(view.object) ~= nil end,
	-- open or closed: the game's window stays the same
	page = function(object) return C.pod(object).open and " pod open" or " pod" end,
	entries = function(context)
		local pod = C.pod(context.view.object)
		if pod and pod.open then return contents(pod) end
		return { { id = "open", text = A.game_text("Gamepad_Open_Pod") or "", choose = go_on } }
	end,
	intro = function(context)
		local pod = C.pod(context.view.object)
		return { not (pod and pod.open) and A.game_text("Pod_Title") or nil }
	end,
	text = function() return {} end,
	key_words = { back = false },
	back = function() A.speech.answer(A.text("only_on")) end,
}
