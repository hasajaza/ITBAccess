--[[
	The statistics: the best games, one squad, one pilot and the totals.

	The game's focus reaches the best games only, and the rest is worked with
	buttons. Here it is one list again. With which mechs, weapons and pilots a
	game was played is shown as pictures, so that is taken from the record of
	the game.
--]]
local A = ...
local G = A.game

local T = { at = nil }

local NEW_BLOCK = 36                         -- lines further apart than this do not belong together

--[[
	The lines within a part of the window. Three numbers in a row stand beside
	pictures of the medals for two, three and four islands.
--]]
local function rows(texts)
	local out = A.scene.free_lines { texts = texts }
	for i, line in ipairs(out) do
		local label, two, three, four = line:match("^(.-)%s*(%d+) (%d+) (%d+)$")
		if four then out[i] = A.text("victories", label, two, three, four) end
	end
	return out
end

-- The totals are drawn in blocks: numbers of games, sums, three enemies.
local function blocks(texts)
	local out, last = {}, nil
	for _, t in ipairs(texts) do
		if not last or t.ay - last > NEW_BLOCK then out[#out + 1] = {} end
		table.insert(out[#out], t)
		last = t.ay
	end
	return out
end

-- ------------------------------------------------- the entries of the list

-- What the game has written on the button of a score: who, how hard, how many.
local function score_text(view, control, score, number)
	local texts = A.scene.texts_in(view, control)
	table.sort(texts, function(a, b) return a.ay < b.ay or a.ay == b.ay and a.ax < b.ax end)
	local out = {}
	for _, t in ipairs(texts) do out[#out + 1] = A.clean(t.s) end
	-- a victory is shown by medals with the number of islands
	if score.victory then
		table.insert(out, 2, ((A.game_text("Stats_ScoreVictory", score.islands) or ""):gsub("!$", "")))
	end
	return A.text("top_score", number, table.concat(out, ", "))
end

local function score_lines(score)
	local out, pilots = {}, {}
	for _, mech in ipairs(score.mechs) do
		out[#out + 1] = G.mech_type(mech.type).name .. ": " .. table.concat(mech.weapons, ", ")
	end
	for _, id in ipairs(score.pilots) do pilots[#pilots + 1] = G.pilot_type(id).name end
	if #pilots > 0 then out[#out + 1] = A.text("pilots", table.concat(pilots, ", ")) end
	local function add(name, value) out[#out + 1] = (A.game_text(name) or "") .. " " .. value end
	add("Stats_ScoreScore", score.saved)
	add("Stats_ScoreKills", score.kills)
	add("Stats_ScoreFailed", score.failed)
	add("Stats_ScoreTimer", A.clock(score.seconds))
	return out
end

local function build(view)
	local s, out = G.statistics(view.object), {}
	local function add(entry) out[#out + 1] = entry end

	for i, score in ipairs(s.scores) do
		if view.controls[i] then
			add { id = "score" .. i, focus = i - 1, lines = score_lines(score),
				text = score_text(view, view.controls[i], score, i) }
		end
	end

	-- the name stands above the numbers
	local function record(id, press, button, area, more)
		local lines = rows(A.scene.texts_in(view, area))
		local name = table.remove(lines, 1) or ""
		local said = A.join { name, A.join(lines) }
		for _, line in ipairs(more or {}) do lines[#lines + 1] = line end
		add { id = id, press = press, text = (A.game_text(button) or "") .. ", " .. said, state = said, lines = lines }
	end
	-- these two are not drawn while a score is looked at
	if s.focus < 0 then
		T.squad_and_pilot = nil
		record("squad", "a", "Stats_SquadButton", s.squad_area, G.squad_won(s.squad))
		record("pilot", "y", "Stats_PilotButton", s.pilot_area)
		T.squad_and_pilot = { out[#out - 1], out[#out] }
	else
		for _, entry in ipairs(T.squad_and_pilot or {}) do add(entry) end
	end

	local on = A.text(s.filter and "on" or "off") .. ", " .. A.text("top_scores", #s.scores)
	add { id = "filter", press = "x", state = on, text = (A.game_text("Stats_ToggleGlobal") or "") .. ", " .. on }

	for i, block in ipairs(blocks(A.scene.texts_in(view, s.totals_area))) do
		local lines = rows(block)
		local text = A.join(lines)
		-- "Deadliest Enemy", "Scorpion", "Killed Mechs: 1"
		if #lines > 2 and not lines[1]:find("%d") then
			text = lines[1] .. ": " .. A.join { unpack(lines, 2) }
		end
		add { id = "total" .. i, text = text, lines = #lines > 1 and lines or nil }
	end
	return out
end

local kept = {}
local function entries(view)
	if kept.changed ~= A.scene.version then
		kept = { changed = A.scene.version, list = build(view) }
	end
	return kept.list
end

local function current(view)
	local list = entries(view)
	for i, entry in ipairs(list) do
		if entry.id == T.at then return entry, i, #list end
	end
	return list[1], 1, #list
end

-- ------------------------------------------------------------- the keys

-- The buttons of the game only work while none of the scores has the focus;
-- the first B takes it away.
local function go(object, entry, press)
	A.walk.to(function()
		local focus, to = G.statistics_focus(object), entry.focus or -1
		if focus == to then return nil end
		if to < 0 then return "b" end
		return focus < to and "down" or "up"
	end, press and function() A.pad.press(press) end)
end

-- Somebody uses a real controller: the list follows the game's focus.
local function follow(object)
	local focus = G.statistics_focus(object)
	if focus ~= T.seen and T.seen and focus >= 0 and not (A.walk.busy() or A.pad.busy()) then
		T.at = "score" .. focus + 1
	end
	T.seen = focus
end

local function tell(context)
	local entry = current(context.view)
	A.speech.answer(entry.lines and #entry.lines > 0 and A.join(entry.lines) or entry.text)
end

local function press(id)
	return function(context)
		T.at = id
		local entry = current(context.view)
		if entry.id ~= id then return end
		go(context.view.object, entry, entry.press)
		-- the way there needs no word, only what has come of it
		A.screens.hold(function() return A.walk.busy() or A.pad.busy() end)
	end
end

A.window.define {
	id = "statistics",
	class = "StatScreen",
	hint = "hint_statistics",
	index = function(context)
		follow(context.view.object)
		local entry = current(context.view)
		T.at = entry and entry.id
		return T.at
	end,
	describe = function(context)
		local entry, i, n = current(context.view)
		return { text = entry.text, state = entry.state, i = i, n = n, lines = entry.lines }
	end,
	text = function() return {} end,
	things = function(context)
		local out = {}
		for _, entry in ipairs(entries(context.view)) do out[#out + 1] = entry.text end
		return out
	end,
	only_list = true,
	move = function(context, _, step)
		local _, i = current(context.view)
		local to = entries(context.view)[i + step]
		if to then
			T.at = to.id
			go(context.view.object, to)
		end
		A.screens.expect_answer(0)
	end,
	choose = function(context)
		local entry = current(context.view)
		if entry.press then go(context.view.object, entry, entry.press) else tell(context) end
	end,
	info = tell,
	x_button = press("filter"),
	y_button = press("pilot"),
	key_words = { y_button = "act_other_pilot" },
	back = function(context) go(context.view.object, {}, "b") end,
}
