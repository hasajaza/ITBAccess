--[[
	What is about to happen after the player's turn: the attacks the Vek have
	planned, what the surroundings will do, and where more Vek come up.

	Every attack is read from the weapon of its unit, where the game keeps it
	up to date: after a push it holds the new target at once, and a unit whose
	attack was called off has none. So the arrow keys, the list of threats and
	the list of the Vek can never tell different things.
--]]
local A = ...
local G, B, T, W = A.game, A.board, A.tiles, A.tell

local H = {}
A.threats = H

-- one tile further in a direction of the game
local STEP = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

function H.step(x, y, direction)
	local step = STEP[direction]
	return x + step[1], y + step[2]
end

-- ------------------------------------------------------- single effects

-- What an attack brings to a tile or takes away from it: the field of the
-- step, how it is called on a tile and on a unit, and the two texts.
local BRINGS = {
	{ "shield", "shield", "does_shield", "does_unshield" }, { "fire", "burning", "does_fire", "does_unfire" },
	{ "smoke", "smoke", "does_smoke", "does_unsmoke" }, { "acid", "acid", "does_acid", "does_unacid" },
	{ "ice", "frozen", "does_ice", "does_unice" },
}

-- A repair always puts out the fire, whether there is one or not, and only
-- what is there is worth a word.
local function is_there(battle, x, y, field)
	local tile = B.tile(battle, x, y)
	if tile and tile[field] then return true end
	for _, u in ipairs(B.units_on(battle, x, y)) do
		if u[field] then return true end
	end
	return false
end

--[[
	Some effects come to nothing: fire on water, ice and a shield where there
	is nothing that could have them, a crack where the ground cannot break. The
	game crosses out its picture then. unit is who stands on the tile at that
	moment, nil for nobody.
--]]
local SOLID = { [B.BUILDING] = true, [B.MOUNTAIN] = true }
local NO_CRACK = { [B.BUILDING] = true, [B.WATER] = true, [B.CHASM] = true }

local VAIN = {
	does_fire = function(tile, unit)
		return tile.terrain == B.WATER and not (unit and W.states(unit).flying) and "vain_fire"
	end,
	does_ice = function(tile, unit)
		if unit then return (unit.shield or W.states(unit).turnshield) and "vain_ice" end
		return (tile.shield or not (SOLID[tile.terrain] or tile.terrain == B.WATER)) and "vain_ice"
	end,
	does_shield = function(tile, unit) return not unit and not SOLID[tile.terrain] and "vain_shield" end,
	does_crack = function(tile, unit)
		return (tile.cracked or NO_CRACK[tile.terrain] or tile.pad ~= 0 or tile.mark == "supervolcano"
			or tile.ground:find("conveyor", 1, true) or unit and unit.type == "SatelliteRocket") and "vain_crack"
	end,
	does_flip = function(_, unit)
		return not unit.turnable and "vain_turn" or unit.plan < 0 and "vain_flip"
	end,
}

-- What one step of an attack does to its tile apart from damage and pushes,
-- and what it would do there but cannot.
local function add_effects(battle, e, unit, hit)
	local tile = B.tile(battle, e.x, e.y)
	local function does(id, ...)
		local no = VAIN[id] and VAIN[id](tile, unit)
		local list, text = no and hit.vain or hit.words, A.text(no or id, ...)
		hit.brings[id] = true
		if A.index_of(list, text) then return end
		list[#list + 1], hit.key = text, hit.key .. id .. table.concat({ ... })
	end
	if e.push == 6 and unit then does("does_flip") end
	for _, b in ipairs(BRINGS) do
		if e[b[1]] == 1 then does(b[3])
		elseif e[b[1]] == 2 and is_there(battle, e.x, e.y, b[2]) then does(b[4]) end
	end
	if e.injure == 1 then does("does_injure") end
	if e.crack == 1 then does("does_crack") end
	if e.evacuate then does("does_evacuate") end
	if e.unit ~= "" then
		does("does_unit", G.unit_name(e.unit))
		if unit then hit.becomes = G.unit_name(e.unit) end
	end
	if e.item ~= "" then does("does_item", T.item_name(e.item)) end
	local ground = W.ground_word(e.terrain)
	if ground then does("does_ground", ground) end
end

--[[
	What becomes of the ground: damage burns a forest, turns sand to smoke and
	breaks thin ice and cracked ground. The game shows it with a small moving
	picture on the tile, for the attacks of the Vek as well.
--]]
local function fate(tile, hit)
	local hurts, brings = not hit.kills and (hit.damage or 0) > 0, hit.brings
	if hurts and tile.cracked then return "fate_chasm" end
	if tile.terrain == B.ICE and (hurts and tile.health == 1 or brings.does_fire) then
		return tile.lava and "fate_lava" or (tile.acid or brings.does_acid) and "fate_acid_water" or "fate_water"
	end
	if not hurts or brings.does_smoke then return nil end
	if tile.terrain == B.FOREST and not brings.does_fire then return "fate_fire" end
	return tile.terrain == B.SAND and "fate_smoke" or nil
end

-- Who stands on a tile, nil for nobody. While a walk is shown the mech stands
-- where it would go, because the attacks are worked out for that.
local function standing_on(battle, x, y)
	local shown = A.aim.shown(battle)
	for _, u in ipairs(battle.units) do
		if (u.health > 0 or u.mech) and B.covers(u, x, y, shown and shown.unit == u and shown or nil) then return u end
	end
	return nil
end

--[[
	The steps of an attack gathered by tile, in the order in which they come.
	  damage  all of it together, nil when there is none
	  kills   true when it kills whatever is there
	  push    a direction from 0 to 3
	  words   everything else it does
	  vain    what it cannot do there
	  fate    what becomes of the ground
	  key     the effects without a look at the tile, to compare them
	  at      number of the step that hits first
	The second list has the ways of units: from, to and at. who says who stands
	on a tile by then, when that is not the same as now.
--]]
function H.hits(battle, steps, who)
	local out, by_tile, ways = {}, {}, {}
	for i, e in ipairs(steps) do
		if e.unseen then
			-- the game shows nothing of it
		elseif B.inside(e.x, e.y) then
			local place = e.x * B.SIDE + e.y
			local hit = by_tile[place] or { x = e.x, y = e.y, words = {}, vain = {}, brings = {}, key = "", at = i }
			if not e.no_picture then
				local unit
				if who then unit = who(e.x, e.y) else unit = standing_on(battle, e.x, e.y) end
				add_effects(battle, e, unit, hit)
			end
			local damage = e.damage ~= 0 and e.damage ~= 500 and e.damage or nil
			local push = (e.push >= 0 and e.push <= 3 or e.push == 6) and e.push or nil
			if damage or push or hit.key ~= "" or e.damage == 500 then
				if not by_tile[place] then by_tile[place], out[#out + 1] = hit, hit end
				hit.zero = hit.zero or e.damage == 500
				if damage and damage >= 1000 then hit.kills = true
				elseif damage then hit.damage = (hit.damage or 0) + damage end
				-- 6 turns an attack around and pushes nobody
				hit.push = hit.push or push and push <= 3 and push or nil
			end
		elseif e.points and #e.points >= 2 then
			ways[#ways + 1] = { from = e.points[1], to = e.points[#e.points], kind = e.kind, at = i }
		end
	end
	for _, hit in ipairs(out) do
		local id = fate(B.tile(battle, hit.x, hit.y), hit)
		hit.fate = id and A.text(id)
		-- "ground becomes a chasm" says all about ground that is cracked already
		local crack = id == "fate_chasm" and A.index_of(hit.vain, A.text("vain_crack"))
		if crack then table.remove(hit.vain, crack) end
		hit.key = table.concat({ T.name(hit.x, hit.y), hit.kills and "kills" or hit.damage or "", hit.push or "", hit.key }, " ")
	end
	return out, ways
end

-- The building or the mountain on a tile, nil when there is none. Its health
-- is not said here.
function H.solid(battle, x, y)
	local tile = B.tile(battle, x, y)
	if not tile then return nil end
	if tile.terrain == B.BUILDING then return W.building(tile, "is_building") end
	if tile.terrain == B.MOUNTAIN then return A.text("is_mountain") end
	return nil
end

-- Who or what stands on a tile, nil for an empty one.
function H.occupant(battle, x, y)
	local unit = standing_on(battle, x, y)
	if unit then return W.name(unit), unit end
	return H.solid(battle, x, y)
end

--[[
	Where a push leads: "pushed to E4", or against the edge of the board. Where
	nobody stands it is enough to hear what happens to several tiles alike:
	"pushed away" or "pushed toward H".
--]]
local EDGE = { [0] = "H", "1", "A", "8" }

local function push_word(hit, nobody)
	if nobody and hit.away then return A.text("does_push_away") end
	if nobody and hit.along then return A.text("does_push_toward", EDGE[hit.push]) end
	local x, y = H.step(hit.x, hit.y, hit.push)
	if not B.inside(x, y) then return A.text("does_push_edge") end
	if hit.against and not nobody then return A.text("does_push_against", hit.against, T.name(x, y)) end
	return A.text("does_push", T.name(x, y))
end

-- "1 damage, pushed to E4, forest catches fire". With several attacks upon a
-- tile, what becomes of the ground is said once for all of them; then without
-- is true.
function H.hit_words(hit, nobody, without)
	local out = {}
	if hit.kills then out[1] = A.text("does_kill")
	elseif hit.damage and hit.damage > 0 then out[1] = A.text("does_damage", hit.damage)
	elseif hit.damage then out[1] = A.text("does_heal", -hit.damage) end
	if hit.push then out[#out + 1] = push_word(hit, nobody) end
	for _, word in ipairs(hit.words) do out[#out + 1] = word end
	for _, word in ipairs(hit.vain) do out[#out + 1] = word end
	if #out == 0 then out[1] = A.text("does_nothing") end
	if not without then out[#out + 1] = hit.fate end
	return table.concat(out, ", ")
end

-- ------------------------------------------------------------- attacks

--[[
	The number of the first Vek in the order of the attacks. Fire, the smoke of
	a storm, the tentacles and the healing of a Psion and the surroundings
	come before them, each with a number of its own when there is any.
--]]
local function first_number(battle)
	local o = B.order(battle)
	local before = (o.fire or 0) + (o.tentacle or 0) + (o.signs or 0)
	if o.psion ~= 0 or o.healing ~= 0 then before = before + 1 end
	if o.smoke ~= 0 and H.storm_smoke() then before = before + 1 end
	return before + 1
end

-- smoke that hurts, from an upgrade of the squad
function H.storm_smoke()
	local ok, on = pcall(function() return IsPassiveSkill("Electric_Smoke") end)
	return ok and on == true
end

-- Whether the game gives a unit a number, as it does while the order is shown.
local BOTS = 1               -- the faction, even of a bot that is on our side
local function has_number(unit)
	if unit.team == B.PLAYER and (not unit.neutral or unit.faction == BOTS or unit.type == "Filler_Pawn") then return false end
	return unit.powered and ((unit.weapons_end - unit.weapons) / 8 > 1 or unit.leader ~= 0)
end

-- The hits that are pushed away from a place, all of them right beside it.
local function pushed_from(place, hits)
	local out = {}
	for _, hit in ipairs(hits) do
		if hit.push then
			local x, y = H.step(place.x, place.y, hit.push)
			if x == hit.x and y == hit.y then out[#out + 1] = hit end
		end
	end
	return out
end

--[[
	Marks what is the same for several tiles: away when they are pushed away
	from the one between them, where the unit stands or a shell comes down, and
	along when they are pushed the same way.
--]]
local function mark_pushes(a)
	local most = pushed_from(a.way and a.way.to or a.unit, a.hits)
	for _, center in ipairs(a.hits) do
		local list = pushed_from(center, a.hits)
		if #list > #most then most = list end
	end
	for _, hit in ipairs(#most > 1 and most or {}) do hit.away = true end
	local ways = {}
	for _, hit in ipairs(a.hits) do
		if hit.push then
			local first = ways[hit.push]
			if first then hit.along, first.along = true, true else ways[hit.push] = hit end
		end
	end
end

-- Finds the way of the unit itself. What it does then to the tiles where it was
-- does not meet it any more.
local function own_way(a)
	for _, way in ipairs(a.ways) do
		if way.from.x == a.unit.x and way.from.y == a.unit.y and (way.to.x ~= way.from.x or way.to.y ~= way.from.y) then a.way = way end
	end
	for _, hit in ipairs(a.way and a.hits or {}) do
		hit.left = hit.at > a.way.at and B.covers(a.unit, hit.x, hit.y) and not B.covers(a.unit, hit.x, hit.y, a.way.to)
	end
end

-- Buildings, mountains and some units stay where they are. A push alone is
-- nothing that hits them.
local function stand_firm(battle, hits)
	for i = #hits, 1, -1 do
		local hit = hits[i]
		local who, there = H.occupant(battle, hit.x, hit.y)
		if hit.push and who and not (there and there.pushable) then
			hit.push = nil
			if not (hit.damage or hit.kills or hit.zero or #hit.words + #hit.vain > 0) then table.remove(hits, i) end
		end
	end
end

-- An egg puts another unit in its own place. That is no attack.
local function own_change(a)
	for i = #a.hits, 1, -1 do
		local hit = a.hits[i]
		if hit.becomes and not hit.left and B.covers(a.unit, hit.x, hit.y) then
			a.becomes = hit.becomes
			table.remove(hit.words, A.index_of(hit.words, A.text("does_unit", hit.becomes)))
			if not (hit.damage or hit.kills or hit.zero or hit.push or #hit.words + #hit.vain > 0) then table.remove(a.hits, i) end
		end
	end
end

--[[
	What an attack does to its own unit is no hit upon somebody: a bot repairs
	itself, a Blob dies when it bursts. A train clears its way first, and only
	what comes later meets the train itself.
--]]
local function split(a)
	a.targets, a.own = {}, {}
	for _, hit in ipairs(a.hits) do
		local own = hit.at > (a.way and a.way.at or 0) and B.covers(a.unit, hit.x, hit.y, a.way and a.way.to)
		-- where the unit stands makes no difference to that
		if own then hit.key = hit.key:gsub("^%S+", "itself") end
		table.insert(own and a.own or a.targets, hit)
	end
end

-- Whoever is pushed against something stays, and both are hurt. What the same
-- attack pushes away does not stand there any more, or so late that nobody can
-- tell without trying.
local function mark_against(battle, a)
	local pushed = {}
	for _, hit in ipairs(a.hits) do
		if hit.push then pushed[hit.x * B.SIDE + hit.y] = true end
	end
	for _, hit in ipairs(a.hits) do
		if hit.push then
			local x, y = H.step(hit.x, hit.y, hit.push)
			local who, unit = H.occupant(battle, x, y)
			local gone = pushed[x * B.SIDE + y] or unit == a.unit and a.way
			hit.against = not gone and who or nil
		end
	end
end

--[[
	Everything that takes its turn after the player, in the order of the game.
	  number  as the game writes it beside the unit
	  hits    the tiles it will hit, empty when it attacks nothing; left is true
	          when the unit was on that tile and has gone by then
	  targets those of them that are meant for others
	  own     what it does to itself
	  ways    where it or others will go
	  plan    false when it has nothing planned
	  way     where the unit itself goes, nil when it stays
	  becomes the name of the unit it turns into, nil for most
--]]
function H.attacks(battle)
	if battle.attacks then return battle.attacks end
	local out, number = {}, first_number(battle) - 1
	for _, unit in ipairs(battle.units) do
		if unit.health > 0 and has_number(unit) then
			number = number + 1
			local plan = B.plan(unit)
			local a = { unit = unit, number = number, plan = plan ~= nil, hits = {}, ways = {} }
			if plan then a.hits, a.ways = H.hits(battle, plan.later) end
			stand_firm(battle, a.hits)
			own_way(a)
			own_change(a)
			split(a)
			mark_pushes(a)
			mark_against(battle, a)
			out[#out + 1] = a
		end
	end
	battle.attacks = out
	return out
end

function H.of_unit(battle, unit)
	for _, a in ipairs(H.attacks(battle)) do
		if a.unit == unit then return a end
	end
	return nil
end

-- how the game calls the ways of a unit that are part of its attack
local WAY = { [1] = "will_leap", [2] = "will_charge", [5] = "will_burrow" }

-- "will charge to F6", nil for a unit that stays
local function way_words(a)
	return a.way and A.text(WAY[a.way.kind] or "will_move", T.name(a.way.to.x, a.way.to.y)) or nil
end

local function is_repair(hit)
	return (hit.damage or 0) < 0 and not hit.push and #hit.words + #hit.vain == 0
end

-- True for a unit that is about to repair itself and nothing else.
function H.repairs(a)
	return a ~= nil and #a.targets == 0 and #a.own == 1 and is_repair(a.own[1])
end

-- "will repair itself by 5", "will destroy itself", "itself: pushed to C2",
-- nil when it does nothing to itself
local function own_words(a)
	local out = {}
	for i, hit in ipairs(a.own) do
		if hit.kills then out[i] = A.text("will_destroy_itself")
		elseif is_repair(hit) then out[i] = A.text("will_repair_itself", -hit.damage)
		else out[i] = A.text("hits_itself", H.hit_words(hit, false)) end
	end
	return #out > 0 and table.concat(out, ", ") or nil
end

-- "will attack F6, Cannon Mech, 1 damage",
-- "will charge to F6 and attack F7, Combat Mech, 3 damage"
function H.attack_text(battle, a)
	if not a.plan then return A.text("no_attack") end
	local parts, goes, itself = {}, way_words(a), own_words(a)
	-- an attack upon many tiles does the same to most of them
	local groups, order = {}, {}
	for _, hit in ipairs(a.targets) do
		local who = not hit.left and H.occupant(battle, hit.x, hit.y)
		local words = H.hit_words(hit, not who)
		if not groups[words] then
			groups[words] = {}
			order[#order + 1] = words
		end
		local place = T.name(hit.x, hit.y)
		table.insert(groups[words], who and A.text("attack_where", place, who) or place)
	end
	for i, words in ipairs(order) do
		local target = A.list_text(groups[words]) .. ", " .. words
		parts[#parts + 1] = i == 1 and goes and A.text("and_attacks", goes, target) or A.text("attacks", target)
	end
	if #parts == 0 then parts[1] = goes or not (itself or a.becomes) and A.text("attack_nothing") or nil end
	if itself then parts[#parts + 1] = itself end
	if a.becomes then parts[#parts + 1] = A.text("will_become", a.becomes) end
	return table.concat(parts, "; ")
end

function H.of_unit_text(battle, unit)
	local a = H.of_unit(battle, unit)
	return a and H.attack_text(battle, a) or nil
end

-- For the arrow keys, behind the name of a Vek: only which tiles, or where it
-- goes when it hits none.
function H.short_text(battle, unit)
	local a = H.of_unit(battle, unit)
	if not a then return nil end
	local out = {}
	out[1] = #a.targets > 0 and A.text("attacks", T.names(a.targets)) or way_words(a)
	out[#out + 1] = own_words(a)
	if #out == 0 then return a.becomes and A.text("will_become", a.becomes) or nil end
	return table.concat(out, ", ")
end

-- What takes the damage of the next hit away from whoever is on a tile.
local function cover(battle, x, y)
	local who, unit = H.occupant(battle, x, y)
	local it = who and (unit or B.tile(battle, x, y))
	return it and (it.shield and A.text("state_shield") or it.frozen and A.text("state_frozen")) or nil
end

-- ----------------------------------------------------------- one tile

-- The attacks that will hit a tile, with what they do there.
function H.on_tile(battle, x, y)
	local out = {}
	for _, a in ipairs(H.attacks(battle)) do
		for _, hit in ipairs(a.targets) do
			if hit.x == x and hit.y == y then out[#out + 1] = { unit = a.unit, number = a.number, hit = hit } end
		end
	end
	return out
end

-- The damage of several attacks together, the number of those that do any, and
-- what becomes of the ground.
local function total(list)
	local damage, count, fate_of_all = 0, 0, nil
	for _, t in ipairs(list) do
		if (t.hit.damage or 0) > 0 then damage, count = damage + t.hit.damage, count + 1 end
		fate_of_all = fate_of_all or t.hit.fate
	end
	return damage, count, fate_of_all
end

-- "target of Firefly, 1 damage, and of Hornet, 1 damage, 2 damage in total"
function H.on_tile_text(battle, x, y)
	local list = H.on_tile(battle, x, y)
	if #list == 0 then return nil end
	local out = {}
	for i, t in ipairs(list) do
		local id = t.hit.left and "target_left" or i == 1 and "target_of" or "target_of_more"
		out[i] = A.text(id, W.name(t.unit), H.hit_words(t.hit, false, true))
	end
	local damage, count, becomes = total(list)
	if count > 1 then out[#out + 1] = A.text("target_total", damage) end
	out[#out + 1] = becomes
	return table.concat(out, ", ")
end

-- ------------------------------------------------------- the whole board

-- The marks of the surroundings: each kind with its tiles. name also tells
-- where it pushes to.
function H.signs(battle)
	local groups, order = {}, {}
	for _, tile in ipairs(battle.tiles) do
		local kind, about, name = W.sign_name(tile)
		if name then
			local key = name .. tostring(tile.deadly)
			if not groups[key] then
				groups[key] = { kind = kind, name = name, about = about, deadly = tile.deadly, tiles = {} }
				order[#order + 1] = groups[key]
			end
			table.insert(groups[key].tiles, tile)
		end
	end
	return order
end

--[[
	The tiles of such a mark for somebody who wants to know who is in danger:
	"Combat Mech at D5; building at E5; nobody on F5 and G5". Water or a hole
	does nothing to a unit that flies, so that is told too.
--]]
function H.sign_places(battle, sign)
	local out, free = {}, {}
	for _, tile in ipairs(sign.tiles) do
		local who, unit = H.occupant(battle, tile.x, tile.y)
		if unit or tile.terrain == B.BUILDING then
			local flies = unit and W.states(unit).flying
			out[#out + 1] = A.text("unit_at", who, T.name(tile.x, tile.y)) .. (flies and ", " .. A.text("state_flying") or "")
		else
			free[#free + 1] = tile
		end
	end
	if #out == 0 then return T.names(free) end
	if #free > 0 then out[#out + 1] = A.text("sign_nobody", T.names(free)) end
	return table.concat(out, "; ")
end

-- "F1", or "F1, blocked by Cannon Mech"
local function arrival(battle, place)
	local who, unit = H.occupant(battle, place.x, place.y)
	local name = T.name(place.x, place.y)
	return unit and A.text("emerge_blocked", name, who) or name
end

-- all of them, and how many
function H.arrival_places(battle)
	local places, blocked = {}, false
	for i, place in ipairs(battle.coming) do
		places[i] = arrival(battle, place)
		blocked = blocked or places[i]:find(",") ~= nil
	end
	return blocked and table.concat(places, "; ") or A.list_text(places), #places
end

function H.arrivals_text(battle)
	local places, count = H.arrival_places(battle)
	return A.count("emerge", count, places)
end

-- "Order: 1 Fire Damage, 2 Environment, 3 to 5 Enemy Actions, 6 Enemies Emerge"
function H.order_text(battle)
	local o, out, number = B.order(battle), {}, 0
	local function entry(name, count)
		if not count or count < 1 then return end
		name = A.game_text(name) or name
		if count == 1 then out[#out + 1] = A.text("order_one", number + 1, name)
		else out[#out + 1] = A.text("order_range", number + 1, number + count, name) end
		number = number + count
	end
	entry("Order_Fire", o.fire)
	entry("Order_Smoke", o.smoke ~= 0 and H.storm_smoke() and 1 or 0)
	entry("Order_Tentacle", o.tentacle)
	entry("Order_Psion", (o.psion ~= 0 or o.healing ~= 0) and 1 or 0)
	entry("Order_Env", o.signs)
	entry("Order_Actions", o.vek)
	entry("Order_NPC", o.others)
	entry("Order_Emerge", o.arrivals)
	if #out == 0 then return nil end
	return A.text("order", table.concat(out, ", "))
end

-- What has to be known about a list of attacks before it is read: that it is
-- about a walk that is only shown, or that the Vek have not planned all yet.
-- When none of them has an attack left, they move next.
function H.remarks(battle)
	local shown = A.aim.shown(battle)
	if shown then return { A.text("shown_at", W.name(shown.unit), T.name(shown.x, shown.y)) } end
	if battle.phase ~= B.ATTACKS and battle.phase ~= B.ARRIVALS then return {} end
	if battle.phase == B.ATTACKS then
		for _, a in ipairs(H.attacks(battle)) do
			if a.plan then return { A.text("vek_attacking") } end
		end
	end
	return { A.text("vek_moving") }
end

--[[
	The list of threats: first what the surroundings do, because that comes
	before the attacks, then how many tiles are attacked, each of them with
	everybody who hits it, in the order of the attacks, then who does not
	attack, and where Vek come up.
--]]
function H.lines(battle)
	if battle.test then return { A.text("threat_none") } end
	local tiles, by_tile, idle = {}, {}, {}
	for _, a in ipairs(H.attacks(battle)) do
		if #a.hits == 0 and #a.ways == 0 and not a.becomes and a.unit.vek and B.inside(a.unit.x, a.unit.y) then
			idle[#idle + 1] = W.unit_at(a.unit)
		end
		for _, hit in ipairs(a.targets) do
			local key = hit.x * B.SIDE + hit.y
			if not by_tile[key] then
				by_tile[key] = { x = hit.x, y = hit.y }
				tiles[#tiles + 1] = by_tile[key]
			end
			table.insert(by_tile[key], { unit = a.unit, number = a.number, hit = hit })
		end
	end
	local out = H.remarks(battle)
	for _, s in ipairs(H.signs(battle)) do
		out[#out + 1] = A.text(s.deadly and "threat_signs_deadly" or "threat_signs", s.name, T.names(s.tiles))
	end
	out[#out + 1] = #tiles == 0 and A.text("threat_none") or W.count("threat", #tiles)
	-- empty tiles with the same attackers share a line
	local empty = {}
	for _, t in ipairs(tiles) do
		local who, covered = H.occupant(battle, t.x, t.y), cover(battle, t.x, t.y)
		if covered then who = who .. ", " .. covered end
		if #t == 1 and t[1].hit.left then who = nil end
		local damage, count, becomes = total(t)
		local from, before = {}, ""
		if count > 1 then before = ", " .. A.text("threat_total", damage, count) end
		if becomes and #t > 1 then before = before .. ", " .. becomes end
		for i, hit in ipairs(t) do
			from[i] = A.text("threat_from", W.unit_at(hit.unit), hit.number, H.hit_words(hit.hit, not who, #t > 1))
		end
		from = before .. ": " .. table.concat(from, "; ")
		local together = not who and empty[from]
		if together then
			table.insert(together, t)
			out[together.line] = T.names(together) .. from
		else
			local place = T.name(t.x, t.y)
			out[#out + 1] = (who and A.text("attack_where", place, who) or place) .. from
			if not who then empty[from] = { t, line = #out } end
		end
	end
	for _, a in ipairs(H.attacks(battle)) do
		-- what is about no other tile
		local text
		if #a.targets == 0 and (#a.ways > 0 or a.becomes) then text = H.attack_text(battle, a) else text = own_words(a) end
		if text then out[#out + 1] = A.text("threat_from", W.unit_at(a.unit), a.number, text) end
	end
	if #idle > 0 then out[#out + 1] = A.text("threat_not", table.concat(idle, ", ")) end
	out[#out + 1] = H.arrivals_text(battle)
	out[#out + 1] = H.order_text(battle)
	return out
end
