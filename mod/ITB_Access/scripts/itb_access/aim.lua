--[[
	The shot or the move the player is about to make: which tiles can be
	chosen, and what would happen at the one under the cursor.

	Nothing here is worked out by the mod. The game computes the effect of a
	weapon for the tile under its cursor and draws it on the board: numbers of
	damage, arrows of pushes, the health that would be left. The same data are
	put into words.
--]]
local A = ...
local G, B, T, W, H = A.game, A.board, A.tiles, A.tell, A.threats

local S = {}
A.aim = S

local function same(a, b)
	return a ~= nil and b ~= nil and a.x == b.x and a.y == b.y
end

--[[
	The tiles a Vek could walk to. The game colours them while the Vek is
	selected and asks this same function of its own for them.
--]]
local function reach(unit)
	local ok, tiles = pcall(function()
		local pawn = Board:GetPawn(unit.id)
		return extract_table(Board:GetReachable(pawn:GetSpace(), pawn:GetMoveSpeed(), pawn:GetPathProf()))
	end)
	local out = {}
	for i, p in ipairs(ok and tiles or {}) do out[i] = { x = p.x, y = p.y } end
	return out
end

--[[
	What is chosen at the moment, nil when nothing is.
	  unit     the selected unit
	  weapon   its weapon with targets and effects, see board.lua
	  moving   true when the unit is about to walk
	  own      true when the unit takes orders; a Vek can be looked at only
--]]
function S.current(battle)
	if battle.aim == nil then
		battle.aim = false
		local unit = battle.phase == B.TURN and battle.selected
		local own = unit and unit.team == B.PLAYER and not unit.neutral
		local weapon = unit and B.armed(unit)
		if weapon then
			battle.aim = { unit = unit, weapon = weapon, moving = weapon.index == B.MOVE, own = own }
		elseif unit and not own then
			local tiles = reach(unit)
			if #tiles > 0 then
				battle.aim = { unit = unit, weapon = { index = B.MOVE, targets = tiles }, moving = true, own = false }
			end
		end
	end
	return battle.aim or nil
end

function S.is_target(aim, x, y)
	for _, p in ipairs(aim.weapon.targets) do
		if p.x == x and p.y == y then return true end
	end
	return false
end

-- True when what the game has worked out is about this tile.
function S.works_on(aim, x, y)
	local target = aim.weapon.target
	return not target or target.x == x and target.y == y
end

--[[
	Where the game shows the mech that is about to walk: on the tile under the
	cursor, when it can go there. It works out the attacks of the Vek for that
	as well. nil while it shows the mech where it is.
--]]
function S.shown(battle)
	if battle.shown == nil then
		local aim, x, y = S.current(battle), battle.cursor_x, battle.cursor_y
		local on = aim and aim.own and aim.moving and S.is_target(aim, x, y) and S.works_on(aim, x, y)
		battle.shown = on and { unit = aim.unit, x = x, y = y } or false
	end
	return battle.shown or nil
end

-- True once the game has worked out the effect for the tile under the cursor.
function S.ready(battle)
	local aim = S.current(battle)
	if not aim or not S.is_target(aim, battle.cursor_x, battle.cursor_y) then return true end
	return S.works_on(aim, battle.cursor_x, battle.cursor_y)
end

-- True when there is something to tell about the shot at the tile under the
-- cursor, or when that tile is no target.
function S.has_effect(battle)
	local aim = S.current(battle)
	if not aim or not S.is_target(aim, battle.cursor_x, battle.cursor_y) then return true end
	return #aim.weapon.now + #aim.weapon.later > 0
end

--[[
	The tiles that can be chosen in the order in which Page Down goes through
	them. For a move the nearest come first. For a weapon one direction after
	the other, each from near to far.
--]]
function S.targets(aim)
	if aim.sorted then return aim.sorted end
	local ux, uy, out = aim.unit.x, aim.unit.y, {}
	if aim.weapon.first then ux, uy = aim.weapon.first.x, aim.weapon.first.y end
	for i, p in ipairs(aim.weapon.targets) do
		local dx, dy = p.x - ux, p.y - uy
		local far = math.abs(dx) + math.abs(dy)
		local side
		if dx == 0 and dy == 0 then side = 0
		elseif dy < 0 and -dy >= math.abs(dx) then side = 1
		elseif dx > 0 and dx >= math.abs(dy) then side = 2
		elseif dy > 0 and dy >= math.abs(dx) then side = 3
		else side = 4 end
		out[i] = { x = p.x, y = p.y, far = far, side = side, place = i }
	end
	table.sort(out, function(a, b)
		if aim.moving then
			if a.far ~= b.far then return a.far < b.far end
			if a.side ~= b.side then return a.side < b.side end
		else
			if a.side ~= b.side then return a.side < b.side end
			if a.far ~= b.far then return a.far < b.far end
		end
		return a.place < b.place
	end)
	aim.sorted = out
	return out
end

-- ----------------------------------------------------- the shown effect

-- "loses 2, 1 of 3 left", "destroyed", "the shield takes it"
local function health_words(unit, hurt, out)
	local change = unit.change
	if change < 0 then
		if -change >= unit.health then out[#out + 1] = A.text("shot_dies")
		else out[#out + 1] = A.text("shot_loses", -change) .. ", " .. A.text("shot_left", unit.health + change, unit.most) end
	elseif change > 0 then
		-- some repairs promise more than there is room for
		local after = math.min(unit.most, unit.health + change)
		if after > unit.health then
			out[#out + 1] = A.text("shot_gains", after - unit.health) .. ", " .. A.text("unit_health", after, unit.most)
		end
	elseif unit.shield_breaks then out[#out + 1] = A.text("shot_shield")
	elseif unit.ice_breaks then out[#out + 1] = A.text("shot_ice")
	elseif hurt then out[#out + 1] = A.text("does_nothing") end
end

-- What lies where somebody comes down: that matters most to them.
local function place_words(battle, x, y, name)
	local parts = { name }
	for _, word in ipairs(W.ground(battle, B.tile(battle, x, y), false)) do
		parts[#parts + 1] = word == A.text("is_spawning") and A.text("where_spawning") or word
	end
	return table.concat(parts, ", ")
end

local function at_place(name, place, cursor)
	if same(place, cursor) then return name end
	return A.text("unit_at", name, T.name(place.x, place.y))
end

-- Ground that damage does something to, by the names of its kinds.
local FRAGILE = { forest = true, sand = true, ice = true, damaged_ice = true, acid_ice = true, damaged_acid_ice = true,
	lava_ice = true, cracked = true }

local function fragile_ground(tile)
	for _, id in ipairs(W.kinds(tile)) do
		if FRAGILE[id] then return W.kind_word(id) end
	end
	return tile.item ~= "" and T.item_name(tile.item) or nil
end

-- A building or a mountain that is hit.
local function solid_words(tile, hit, out)
	local hurt = hit and (hit.kills or (hit.damage or 0) > 0)
	if tile.terrain == B.BUILDING then
		if tile.loss > 0 then
			if tile.loss >= tile.health then out[#out + 1] = A.text("shot_dies")
			else
				out[#out + 1] = A.text("shot_loses", tile.loss) .. ", "
					.. A.text("shot_left", tile.health - tile.loss, tile.most)
			end
		elseif tile.shield_breaks then out[#out + 1] = A.text("shot_shield")
		elseif tile.ice_breaks then out[#out + 1] = A.text("shot_ice")
		elseif hurt then out[#out + 1] = A.text("does_nothing") end
	elseif hurt then
		out[#out + 1] = A.text(tile.shield and "shot_shield" or (hit.kills or tile.health <= 1) and "shot_dies" or "shot_damaged")
	end
end

local function add_new(list, words)
	for _, word in ipairs(words) do
		if not A.index_of(list, word) then list[#list + 1] = word end
	end
end

--[[
	Goes through the steps of a shot one after the other as the game does,
	because the order matters: a mech that has jumped away is not touched by a
	push on the tile it stood on, and leaves room for others there.

	Returns two lists in the order in which things happen: the units with what
	is done to them, and the tiles on which nobody stands at that moment.
	How much health a unit loses is not counted here, the game has done so.
--]]
local function follow(battle, steps, cursor)
	local place, came, by_unit, units, by_tile, tiles = {}, {}, {}, {}, {}, {}

	local function standing_at(x, y)
		local out = {}
		for _, u in ipairs(battle.units) do
			if (u.health > 0 or u.mech) and B.covers(u, x, y, place[u]) then out[#out + 1] = u end
		end
		return out
	end

	local function about(unit)
		if not by_unit[unit] then
			by_unit[unit] = { unit = unit, ways = {}, words = {}, vain = {} }
			units[#units + 1] = by_unit[unit]
		end
		return by_unit[unit]
	end

	local function push(unit, hit)
		local record = about(unit)
		if not unit.pushable then record.fixed = true return end
		local x, y = H.step(hit.x, hit.y, hit.push)
		if not B.inside(x, y) then add_new(record.ways, { A.text("shot_pushed_off") }) return end
		local who = standing_at(x, y)[1]
		who = who and W.name(who) or H.solid(battle, x, y)
		-- a unit that is pushed against something always loses health or its
		-- shield; when the game shows no loss, the way is free by then
		if who and unit.change == 0 and not unit.shield_breaks and not unit.ice_breaks then who = nil end
		if who then
			record.ways[#record.ways + 1] = A.text("shot_pushed_against", who, T.name(x, y))
		else
			place[unit], record.to = { x = x, y = y }, { x = x, y = y }
			record.ways[#record.ways + 1] = place_words(battle, x, y, A.text("shot_pushed", T.name(x, y)))
		end
	end

	-- what becomes of the ground depends on everything that hits a tile
	local fates = {}
	for _, hit in ipairs((H.hits(battle, steps))) do fates[hit.x * B.SIDE + hit.y] = hit.fate end
	local function take_fate(hit)
		local key = hit.x * B.SIDE + hit.y
		local text = fates[key]
		fates[key] = nil
		return text
	end

	for _, step in ipairs(steps) do
		local hits, ways = H.hits(battle, { step }, function(x, y) return standing_at(x, y)[1] end)
		for _, way in ipairs(ways) do
			-- when two change places, the one that has just come stays
			local there = standing_at(way.from.x, way.from.y)
			local unit = came[there[1]] and there[2] or there[1]
			local tile = by_tile[way.to.x * B.SIDE + way.to.y]
			if unit and (same(way.to, cursor) or not same(way.from, way.to)) then
				local record = about(unit)
				place[unit], came[unit], record.to = way.to, true, way.to
				local goes = same(way.to, cursor) and A.text("shot_goes_there") or A.text("path", T.name(way.to.x, way.to.y))
				record.ways[#record.ways + 1] = place_words(battle, way.to.x, way.to.y, goes)
			end
			if tile then tile.somebody = true end
		end
		for _, hit in ipairs(hits) do
			local there = standing_at(hit.x, hit.y)
			for _, unit in ipairs(there) do
				local record, hurts = about(unit), hit.kills or (hit.damage or 0) > 0
				if hurts and not place[unit] then record.ground = fragile_ground(B.tile(battle, hit.x, hit.y)) end
				record.hurt = record.hurt or hurts
				record.fate = record.fate or take_fate(hit)
				add_new(record.words, hit.words)
				add_new(record.vain, hit.vain)
				if hit.push then push(unit, hit) end
			end
			if #there == 0 then
				local key = hit.x * B.SIDE + hit.y
				local record = by_tile[key]
				if not record then
					record = { x = hit.x, y = hit.y, words = {}, vain = {} }
					by_tile[key], tiles[#tiles + 1] = record, record
				end
				record.kills = record.kills or hit.kills
				if hit.damage then record.damage = (record.damage or 0) + hit.damage end
				record.fate = record.fate or take_fate(hit)
				add_new(record.words, hit.words)
				add_new(record.vain, hit.vain)
			end
		end
	end
	return units, tiles, about
end

--[[
	Some weapons say with a small picture on a tile what cannot be done there,
	for example an arrow that is crossed out when a unit cannot be thrown.
	  unit    what this means for the unit on the tile
	  tiles   what it means for the tiles, all of them together
	The other pictures of these weapons only mark where something is done.
--]]
local MARKS = {
	throw_off = { unit = "mark_no_throw" }, icon_mind_off_glow = { unit = "mark_no_effect" },
	icon_x_glow = { unit = "mark_no_effect" }, icon_guard_glow = { unit = "mark_fixed" },
	icon_throwblocked_glow = { tiles = "mark_blocked" }, icon_water_off = { tiles = "mark_dry" },
}

-- aim.marks: there are such pictures; aim.refused: the tile under the cursor
-- is no use as a target
local function read_marks(battle, aim, steps, cursor, say)
	local places, order = {}, {}
	for _, e in ipairs(steps) do
		local name = (e.image or ""):match("([%w_]+)%.png$")
		local mark = name and MARKS[(name:gsub("^throw_%d+", "throw"))]
		if mark then aim.marks = true end
		if mark and mark.tiles and B.inside(e.x, e.y) then
			if not places[mark.tiles] then places[mark.tiles], order[#order + 1] = {}, mark.tiles end
			table.insert(places[mark.tiles], T.name(e.x, e.y))
		elseif mark and mark.unit then
			local unit = B.units_on(battle, e.x, e.y)[1]
			if same(e, cursor) then aim.refused = true end
			say(e, unit and at_place(W.name(unit), unit, cursor) .. " " .. A.text(unit.pushable and mark.unit or "mark_fixed")
				or same(e, cursor) and A.text("mark_nobody") or A.text("shot_nobody", T.name(e.x, e.y)))
		end
	end
	for _, id in ipairs(order) do say({ x = -1, y = -1 }, A.text(id, A.list_text(places[id]))) end
end

--[[
	The effect of the weapon on the tile under the cursor, one sentence for
	each unit, building or tile that something happens to. What happens at the
	cursor comes first, then the others in the order of the game, then empty
	tiles with the same effect together, then the cost in grid power.
--]]
local AT_CURSOR, ELSEWHERE, GROUND, COST = 1, 2, 3, 4

-- "Hornet pushed to C2", but "Hornet, the shield takes it"
local APART = { "does_flip", "vain_flip", "shot_shield", "shot_ice" }

-- about the ground and not about who stands there
local function of_the_ground(words)
	if words == A.text("does_crack") or words == A.text("vain_crack") then return true end
	local before, after = A.text("does_ground"):match("^(.-)%%[%d%$]*s(.*)$")
	return before ~= nil and #words > #before + #after and words:sub(1, #before) == before
		and (after == "" or words:sub(-#after) == after)
end

local function about_it(name, words, fate)
	local apart = words[1] == fate or of_the_ground(words[1])
	for _, id in ipairs(APART) do apart = apart or words[1] == A.text(id) end
	return name .. (apart and ", " or " ") .. table.concat(words, ", ")
end

function S.effects(battle, aim)
	if aim.effects then return aim.effects end
	local weapon, cursor = aim.weapon, { x = battle.cursor_x, y = battle.cursor_y }
	local said, steps = { {}, {}, {}, {} }, {}
	for _, list in ipairs({ weapon.now, weapon.later }) do
		for _, e in ipairs(list) do steps[#steps + 1] = e end
	end
	local function say(place, text) table.insert(said[same(place, cursor) and AT_CURSOR or ELSEWHERE], text) end

	read_marks(battle, aim, steps, cursor, say)
	local units, tiles, about = follow(battle, steps, cursor)
	-- whoever is bumped into, and the mech itself
	for _, unit in ipairs(battle.units) do
		if unit.health > 0 and (unit.change ~= 0 or unit.shield_breaks or unit.ice_breaks) then about(unit) end
	end

	-- where nothing happens is told only when nothing happens anywhere, but
	-- the crossed-out sign on the chosen tile in any case
	local nothing, nothing_here = nil, nil
	local function no_effect(place, text)
		if same(place, cursor) then nothing_here = nothing_here or text end
		nothing = nothing or text
	end

	for _, record in ipairs(units) do
		local unit, words = record.unit, {}
		local dies = unit.health > 0 and unit.health + unit.change <= 0
		health_words(unit, record.hurt, words)
		-- the ground is what it stood on, not where it is pushed
		words[#words + 1] = record.fate
		if record.fixed and not dies then words[#words + 1] = A.text("shot_not_pushed") end
		for _, way in ipairs(record.ways) do words[#words + 1] = way end
		for _, word in ipairs(record.words) do
			-- turning an attack around is nothing to one who dies
			if not dies or word ~= A.text("does_flip") then words[#words + 1] = word end
		end
		for _, word in ipairs(dies and {} or record.vain) do words[#words + 1] = word end
		local name = unit == aim.unit and W.name(unit) or at_place(W.name(unit), unit, cursor)
		if record.ground and not record.fate then name = name .. " " .. A.text("unit_on", record.ground) end
		if #words > 0 then
			say(record.to and same(record.to, cursor) and cursor or unit, about_it(name, words, record.fate))
		else
			no_effect(unit, name .. " " .. A.text(unit.change > 0 and "shot_full" or "shot_unaffected"))
		end
	end

	local told, alike, order = {}, {}, {}
	for _, hit in ipairs(tiles) do
		local tile, words, rest = B.tile(battle, hit.x, hit.y), {}, hit.words
		local solid = H.solid(battle, hit.x, hit.y)
		if solid then
			told[tile] = true
			solid_words(tile, hit, words)
			add_new(words, rest)
			add_new(words, hit.vain)
			if #words > 0 then say(hit, about_it(at_place(solid, hit, cursor), words, hit.fate))
			else no_effect(hit, at_place(solid, hit, cursor) .. " " .. A.text("shot_unaffected")) end
		else
			-- damage to the bare ground: it burns, breaks or does nothing
			local ground = (hit.kills or (hit.damage or 0) > 0) and fragile_ground(tile)
			if ground then
				words[1] = hit.kills and A.text("does_kill") or A.text("does_damage", hit.damage)
				add_new(words, rest)
				local place = at_place(ground, hit, cursor) .. ": "
				if hit.fate then
					words[#words + 1] = hit.fate
					place = same(hit, cursor) and "" or T.name(hit.x, hit.y) .. ": "
				end
				say(hit, place .. table.concat(words, ", "))
			elseif #rest > 0 then
				words[1], words[2] = table.concat(rest, ", "), hit.fate
				local text = table.concat(words, ", ")
				if not alike[text] then alike[text], order[#order + 1] = { others = {} }, text end
				if same(hit, cursor) then alike[text].here = true else table.insert(alike[text].others, T.name(hit.x, hit.y)) end
			elseif #hit.vain > 0 then
				local text = table.concat(hit.vain, ", ")
				if same(hit, cursor) then say(hit, text)
				else no_effect(hit, T.name(hit.x, hit.y) .. ": " .. text) end
			elseif not hit.somebody then
				no_effect(hit, same(hit, cursor) and A.text("shot_empty") or A.text("shot_nobody", T.name(hit.x, hit.y)))
			end
		end
	end
	for _, text in ipairs(order) do
		local group = alike[text]
		if group.here then
			say(cursor, #group.others > 0 and A.text("shot_also", text, A.list_text(group.others)) or text)
		else
			table.insert(said[GROUND], A.list_text(group.others) .. ": " .. text)
		end
	end

	-- buildings somebody is pushed against
	for _, tile in ipairs(battle.tiles) do
		if tile.terrain == B.BUILDING and not told[tile] and (tile.loss > 0 or tile.shield_breaks or tile.ice_breaks) then
			local words = {}
			solid_words(tile, nil, words)
			say(tile, about_it(at_place(H.solid(battle, tile.x, tile.y), tile, cursor), words))
		end
	end
	if battle.grid_loss > 0 then table.insert(said[COST], A.text("shot_grid", battle.grid_loss)) end
	local out = {}
	for _, list in ipairs(said) do
		for _, text in ipairs(list) do out[#out + 1] = text end
	end
	-- the first of two tiles is often only a step on the way
	if #out == 0 and not (S.takes_two(aim) and not weapon.first) then out[1] = nothing_here or nothing end
	aim.effects = out
	return out
end

--[[
	What an arrow key adds to the tile while a move or a weapon is chosen.
	Two texts: a word that belongs right behind the name of the tile, and the
	effect, which takes the place of the rest when there is no such word. For
	the first of two tiles it matters who is there, so it has a word.
--]]
function S.words(battle, aim, x, y)
	local target = S.is_target(aim, x, y)
	if aim.moving then
		return target and A.text("in_reach") or nil
	end
	if not target then return A.text("no_target") end
	local effects = S.effects(battle, aim)
	if #effects == 0 then
		if S.takes_two(aim) and not aim.weapon.first then return A.text("first_of_two") end
		-- some weapons do something that cannot be shown as numbers and arrows
		local lines = G.weapon_about(aim.weapon.id)
		return nil, #lines > 0 and table.concat(lines, " ") or A.text("shot_nothing")
	end
	local text = table.concat(effects, "; ")
	if aim.marks and not aim.refused and S.takes_two(aim) and not aim.weapon.first then
		return A.text("first_of_two"), text
	end
	return nil, text
end

-- The reading list "This shot", nil while no weapon is chosen.
function S.lines(battle)
	local aim = S.current(battle)
	if not aim or aim.moving then return nil end
	local out = { S.title(aim) }
	if S.is_target(aim, battle.cursor_x, battle.cursor_y) then
		for _, line in ipairs(S.effects(battle, aim)) do out[#out + 1] = line end
	else
		out[#out + 1] = A.text("cannot_target", T.name(battle.cursor_x, battle.cursor_y))
	end
	return S.about(aim, out)
end

-- What the game's own box says about the chosen weapon, without its name.
function S.about(aim, out)
	local id = aim.weapon.id
	G.weapon_about(id, out)
	out[#out + 1] = G.weapon_damage(id)
	for _, line in ipairs(G.weapon_upgrades(id)) do out[#out + 1] = line end
	return out
end

-- Some weapons take two tiles, one after the other.
function S.takes_two(aim)
	local def = not aim.moving and aim.weapon.id and rawget(_G, aim.weapon.id)
	return type(def) == "table" and def.TwoClick == true
end

-- "Titan Fist, 4 targets", "Move, 12 tiles in reach", "Repair"
function S.title(aim)
	local n = #aim.weapon.targets
	if aim.moving then return W.count("reach", n) end
	local name = G.weapon_name(aim.weapon.id)
	local uses = W.uses(aim.weapon.at)
	if aim.weapon.first then return name .. ", " .. W.count("second_target", n) end
	if uses then name = name .. ", " .. uses end
	if S.takes_two(aim) then name = name .. ", " .. A.text("takes_two") end
	return name .. ", " .. W.count("targets", n)
end
