--[[
	What a player can look up in a battle: single keys that read one thing,
	keys that take the cursor to the next thing of a kind, and the reading
	lists. All of it is on the screen or in one of the game's own windows.
--]]
local A = ...
local G, B, T, W, H, S, R, F = A.game, A.board, A.tiles, A.tell, A.threats, A.aim, A.narrator, A.battle

local function living(battle, wanted)
	local out = {}
	for _, u in ipairs(battle.units) do
		if u.health > 0 and B.inside(u.x, u.y) and wanted(u) then out[#out + 1] = u end
	end
	return out
end

local function mechs(battle)
	local out = {}
	for _, u in ipairs(battle.units) do
		if u.mech then out[#out + 1] = u end
	end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end

local function is_vek(u) return u.vek end
-- a unit of the player that is no mech, or something the mission is about
local function is_other(u) return not u.vek and not u.mech end

-- ------------------------------------------------------- lists of units

-- "3: Scorpion at E4, 3 of 4, will attack E5, building, 1 damage"
function F.vek_lines(battle)
	local out = H.remarks(battle)
	local before = #out
	for _, a in ipairs(H.attacks(battle)) do
		if is_vek(a.unit) then
			local line = W.unit(a.unit, true)
			-- under the ground a Vek keeps its number, but it does nothing there
			if a.plan or B.inside(a.unit.x, a.unit.y) then line = line .. ", " .. H.attack_text(battle, a) end
			out[#out + 1] = A.text("unit_order", a.number, line)
		end
	end
	-- the ones without a number, such as eggs that do nothing
	for _, u in ipairs(living(battle, is_vek)) do
		if not H.of_unit(battle, u) then out[#out + 1] = W.unit(u, true) end
	end
	if #out == before then out[1] = A.text("event_vek_none") end
	return out
end

function F.own_line(battle, u)
	if u.health <= 0 then return W.name(u) .. ", " .. A.text("unit_destroyed") end
	if not B.inside(u.x, u.y) then return W.name(u) .. ", " .. A.text("unit_not_placed") end
	local line, ready = W.unit(u, true), W.readiness(battle, u)
	return ready and line .. ", " .. ready or line
end

function F.own_lines(battle)
	local out = {}
	for _, u in ipairs(mechs(battle)) do out[#out + 1] = F.own_line(battle, u) end
	for _, u in ipairs(living(battle, is_other)) do
		local line = F.own_line(battle, u)
		local a = H.of_unit(battle, u)
		if a and a.plan then line = line .. ", " .. H.attack_text(battle, a) end
		out[#out + 1] = line
	end
	return out
end

-- The squad with weapons and pilots, and whoever else is under the player's
-- command: a tank of the mission, or what a mech has brought along.
local function is_command(u) return u.team == B.PLAYER and not u.mech and not u.neutral end

function F.squad_lines(battle)
	local out, all = {}, mechs(battle)
	for _, u in ipairs(living(battle, is_command)) do all[#all + 1] = u end
	for _, u in ipairs(all) do
		out[#out + 1] = F.own_line(battle, u)
		if u.health > 0 then W.weapon_lines(u, out) end
		local pilot = W.pilot_line(u)
		if pilot then out[#out + 1] = pilot end
	end
	return out
end

-- -------------------------------------------------------- the mission

local REWARDS = { [0] = "reward_reputation", "reward_power", "reward_core" }

function F.mission_lines(battle)
	if battle.test then return { A.text("mech_test"), F.how_to_end() } end
	R.complete(battle)
	local out = {}
	out[#out + 1] = R.turn_word(battle)
	for _, o in ipairs(battle.objectives) do
		local line = o.text
		if o.state == 1 then line = A.text("objective_failed", line)
		elseif o.state == 2 then line = A.text("objective_done", line)
		elseif o.worth > 0 and REWARDS[o.kind] then line = line .. ", " .. W.count(REWARDS[o.kind], o.worth) end
		out[#out + 1] = line
	end
	if battle.grid then out[#out + 1] = A.text("grid_power", battle.grid, battle.most_grid) end
	local defense = F.grid_defense()
	if defense then out[#out + 1] = A.text("grid_defense", defense) end
	for _, line in ipairs(F.environment_lines(battle)) do out[#out + 1] = line end
	if battle.resets > 0 then out[#out + 1] = W.count("reset_possible", battle.resets) end
	return out
end

-- The chance that a building withstands a hit is only drawn, not stored.
local DEFENSE_FONT = 702
function F.grid_defense()
	local context = A.screens.context
	for _, t in ipairs(context and context.view and context.view.texts or {}) do
		if t.size == DEFENSE_FONT then return A.clean(t.s) end
	end
	return nil
end

-- The surroundings are "High Tides", each marked tile is "High Tide".
local function same_name(whole, mark)
	return whole ~= nil and (whole:find(mark, 1, true) or mark:find(whole, 1, true)) ~= nil
end

--[[
	What the surroundings do in this mission: the marks on the board with what
	the game says about them. When they have the name of the surroundings, what
	it says about those comes first.
--]]
function F.environment_lines(battle, name, about)
	local out = {}
	for _, s in ipairs(H.signs(battle)) do
		local words = { A.text(s.deadly and "threat_signs_deadly" or "threat_signs", s.name, T.names(s.tiles)) }
		if about and same_name(name, s.name) then words[2] = about end
		words[#words + 1] = s.about
		out[#out + 1] = A.join(words)
	end
	return out
end

--[[
	Alt+E: before that the name of the surroundings and what they do, in the
	words with which the map has announced them. At the beginning of a battle
	and in some turns nothing is marked.
--]]
function F.surroundings_lines(battle)
	local name, about = A.campaign.environment(B.mission(battle))
	if about == "" then about = nil end
	local out = F.environment_lines(battle, name, about)
	if #out == 0 then out[1] = A.text("no_environment") end
	for _, s in ipairs(H.signs(battle)) do
		if same_name(name, s.name) then return out end
	end
	if name then table.insert(out, 1, about and name .. ": " .. about or name) end
	return out
end

-- ----------------------------------------------------------- the board

-- left out where the board is counted; Vek below the ground come last
local UNCOUNTED = { building_rubble = true, mnt_rubble = true, spawning = true, emerging = true }

function F.board_lines(battle)
	local n = { mech = #living(battle, function(u) return u.mech end), other = #living(battle, is_other) }
	local count, dark, shielded = 0, 0, 0
	local kinds, order = {}, {}
	local seen
	-- once for each tile, whatever the number of things that go by this name
	local function add(name)
		if not name or seen[name] then return end
		seen[name] = true
		if not kinds[name] then kinds[name] = 0 order[#order + 1] = name end
		kinds[name] = kinds[name] + 1
	end
	for _, t in ipairs(battle.tiles) do
		seen = {}
		if t.terrain == B.BUILDING then
			count = count + 1
			if t.shield then shielded = shielded + 1 end
			for _, w in ipairs(W.game_words(t)) do
				if w.id == "evacuated" then dark = dark + 1 end
			end
		else
			for i, id in ipairs(W.kinds(t)) do
				if not UNCOUNTED[id] then add(W.kind_word(id)) end
			end
		end
		if t.item ~= "" then add(T.item_name(t.item)) end
	end
	local out = { W.count("board_mechs", n.mech) .. ", " .. W.vek_count(battle) }
	if n.other > 0 then out[#out + 1] = W.count("board_others", n.other) end
	local buildings = W.count("board_buildings", count)
	if dark > 0 then buildings = buildings .. ", " .. A.text("board_evacuated", dark) end
	if shielded > 0 then buildings = buildings .. ", " .. A.text("board_shielded", shielded) end
	out[#out + 1] = buildings
	for _, name in ipairs(order) do
		out[#out + 1] = A.text("board_kind", A.capital(name), kinds[name])
	end
	if #battle.coming > 0 then out[#out + 1] = W.count("board_coming", #battle.coming) end
	return out
end

-- A row or a column, without the tiles where there is nothing.
function F.line_of_tiles(battle, x, y, down)
	local out = { down and A.text("column", T.name(x, y):sub(1, 1)) or A.text("row", T.name(x, y):sub(2)) }
	for i = 0, B.SIDE - 1 do
		local tx, ty = down and i or x, down and y or B.SIDE - 1 - i
		local text = W.tile(battle, tx, ty)
		if text ~= T.name(tx, ty) then out[#out + 1] = text end
	end
	if #out == 1 then out[2] = A.text("nothing_found") end
	return out
end

-- ------------------------------------------------- places to jump to

-- The board from H to A and from 1 to 8, as the mission preview reads it.
local function tiles_where(battle, wanted)
	local out = {}
	for y = 0, B.SIDE - 1 do
		for x = B.SIDE - 1, 0, -1 do
			local t = B.tile(battle, x, y)
			if wanted(t) then out[#out + 1] = t end
		end
	end
	return out
end

local PLACES = {
	vek = function(battle)
		local out, had = {}, {}
		for _, a in ipairs(H.attacks(battle)) do
			if is_vek(a.unit) and B.inside(a.unit.x, a.unit.y) then out[#out + 1], had[a.unit] = a.unit, true end
		end
		for _, u in ipairs(living(battle, is_vek)) do
			if not had[u] then out[#out + 1] = u end
		end
		return out
	end,
	mechs = function(battle)
		return living(battle, function(u) return u.mech and F.placing(battle) ~= u end)
	end,
	buildings = function(battle)
		return tiles_where(battle, function(t) return t.terrain == B.BUILDING end)
	end,
	-- what the mission is about: its buildings, and units that belong to it
	objectives = function(battle)
		local out = tiles_where(battle, function(t) return t.building ~= "" or W.mission_thing(t) ~= nil end)
		for _, u in ipairs(living(battle, is_other)) do out[#out + 1] = u end
		return out
	end,
	hazards = function(battle)
		return tiles_where(battle, function(t)
			return t.burning or t.acid or t.smoke or t.cracked or t.spikes or t.sign ~= "" or t.deadly
		end)
	end,
	arrivals = function(battle)
		return battle.coming
	end,
	objects = function(battle)
		local out = tiles_where(battle, function(t) return t.item ~= "" or t.pod ~= 0 end)
		for _, u in ipairs(living(battle, is_other)) do out[#out + 1] = u end
		return out
	end,
	pods = function(battle)
		return tiles_where(battle, function(t) return t.pod == 1 end)
	end,
	special = function(battle)
		return tiles_where(battle, function(t)
			return t.pad ~= 0 or t.cracked or t.ground:find("^conveyor") ~= nil
				or t.ground ~= "" and t.terrain ~= B.WATER and t.terrain ~= B.CHASM and T.ground_name(t) ~= nil
		end)
	end,
	marked = function(battle)
		return tiles_where(battle, function(t) return t.sign ~= "" end)
	end,
}

function F.next_place(kind, nothing)
	local battle = B.now()
	if battle then F.jump(kind, PLACES[kind](battle), nothing) end
end

function F.places(battle, kind) return PLACES[kind](battle) end

-- ------------------------------------------------------- reading lists

function F.buffers(only_bound)
	local battle = B.now()
	if not battle then return {} end
	local x, y = F.cursor(battle)
	local out = {}
	local function add(key, lines, bound)
		if lines and #lines > 0 then out[#out + 1] = { key = key, label = A.text("buffer_" .. key), lines = lines, bound = bound } end
	end
	add("shot", S.lines(battle), true)
	add("tile", W.tile_lines(battle, x, y), true)
	if only_bound then return out end
	if battle.phase ~= B.DEPLOYMENT then add("threats", H.lines(battle)) end
	add("vek", F.vek_lines(battle))
	add("units", F.own_lines(battle))
	local unit = battle.selected
	if unit then
		local lines = { W.unit(unit, true) }
		W.unit_lines(battle, unit, lines)
		add("selected", lines)
	end
	add("mission", F.mission_lines(battle))
	R.add_to(out)
	A.talk.add_to(out)
	return out
end

-- --------------------------------------- the question at the turn's end

--[[
	"You still have units that can act." The game shows which ones as small
	pictures below its question. They are chosen here by the same rules.
--]]
local function active_units()
	local battle, out = B.now(), {}
	for _, u in ipairs(battle and battle.units or {}) do
		if u.team == B.PLAYER and not u.neutral and u.health > 0 and B.inside(u.x, u.y) then
			local moves, acts = W.abilities(u)
			if moves or acts then out[#out + 1] = W.called(battle, u) .. ", " .. W.readiness(battle, u) end
		end
	end
	if #out == 0 then return nil end
	return A.clean(A.game_text("Active_Units") or "") .. " " .. table.concat(out, "; ")
end

--[[
	The two questions of a battle. After a yes the turn ends or starts again,
	and the narrator tells what comes of it. So the board behind the question
	comes back without a word.
--]]
local function question(id, titles, more)
	local function lines(view)
		local out = A.scene.free_lines(view, true)
		out[#out + 1] = more and more()
		return out
	end
	A.window.define {
		id = id,
		order = 11,
		hint = false,
		buttons = true,
		class = "ConfirmBox",
		when = function(view)
			if not view.title or not B.battle_object() then return false end
			for _, title in ipairs(titles) do
				if view.title == A.game_text(title) then return true end
			end
			return false
		end,
		choose = function(context)
			if A.window.buttons.choose(context) == "choose" then F.agreed = A.now() end
		end,
		text = function(context)
			local out = lines(context.view)
			for _, line in ipairs(A.window.hint_lines(context.view)) do out[#out + 1] = line end
			return out
		end,
		buffers = function(context)
			return { { key = "screen", label = A.text("buffer_screen"), lines = lines(context.view) } }
		end,
	}
end

question("end_turn", { "EndTurn_Title" }, active_units)
question("reset_turn", { "Reset_Turn_Title", "Reset_TurnExtra_Title", "Reset_TurnFinal_Title" })
