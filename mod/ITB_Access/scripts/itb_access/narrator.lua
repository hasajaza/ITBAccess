--[[
	What happens in a battle: the attacks of the Vek, what a shot has done,
	who was pushed where, what is planned for the next turn.

	The narrator keeps the battle as the player knows it and compares it with
	the battle as it is, but only once the board has come to rest. So a walk
	over five tiles is one message, and a shot with all it does is another.
	Everything is said in turn and never cuts anything off, and it stays in the
	reading list "Events" until the battle is over.
--]]
local A = ...
local B, T, W, H, S = A.board, A.tiles, A.tell, A.threats, A.aim

-- battles: how many there were since the start of the program, which tells
-- one from the next
local R = { list = {}, settled = false, battles = 0 }
A.narrator = R

local LOOK = 0.05            -- seconds between two looks at the board
local QUIET = 0.3            -- seconds without a change, until it counts as rest
local QUIET_VEK = 1.2        -- the same for a Vek that has walked and may still choose its attack
local KEEP = 80              -- lines of the reading list

local known, last            -- the battle as told, and at the last look
local seen, changed_at, looked_at = nil, 0, 0
local alerts = {}
local stopped = {}                 -- units whose attack was cancelled during the turn of the Vek, by number
local died = {}                    -- units seen without health since the last message, by number
local came = {}                    -- the tile where a unit was first seen that no message has named yet, by number
local walker                       -- number of the Vek that has walked or come up last
local would = { keys = {} }        -- what the player has been told of a walk that was only shown, see R.would

-- ------------------------------------------------------------- helpers

-- "FIRE DAMAGE" as "Fire damage". Letters of other alphabets stay as they are.
local function calm(text)
	if text:find("[\128-\255]") or text ~= text:upper() then return text end
	return text:sub(1, 1) .. text:sub(2):lower()
end

-- Into the reading list only.
local function add(line)
	line = line:gsub("^%l", string.upper)
	R.list[#R.list + 1] = line
	if #R.list > KEEP then table.remove(R.list, 1) end
	return line
end

local function say(lines)
	if #lines == 0 then return end
	for i, line in ipairs(lines) do lines[i] = add(line) end
	A.speech.event(A.join(lines))
end
R.say = say

-- What the turn of the player begins with besides the board itself.
local function complete(battle)
	if battle.complete then return battle end
	battle.complete = true
	H.attacks(battle)
	W.in_water(battle)
	battle.objectives = B.objectives(battle)
	battle.language = A.language.in_use()     -- another one changes the words of an objective
	battle.turns = B.turns_left(battle)
	return battle
end
R.complete = complete

local UNIT_MARKS = { "burning", "frozen", "acid", "shield", "boosted", "webbed", "infected", "powered" }
local TILE_MARKS = { "burning", "smoke", "acid", "cracked", "frozen", "shield", "emerging", "spikes", "deadly" }

local function marks(object, names)
	local out = {}
	for i, name in ipairs(names) do out[i] = object[name] and "1" or "0" end
	return table.concat(out)
end

-- True while the game shows on the board what the chosen weapon or a walk to
-- the tile under the cursor would do.
local function shows(battle)
	local aim = S.current(battle)
	return aim ~= nil and aim.own and S.is_target(aim, battle.cursor_x, battle.cursor_y) or false
end

-- Everything that matters for a message, as one text to compare.
local function signature(battle)
	local out = { battle.phase, battle.resets, #battle.moved, battle.uses, B.objective_marks(battle), battle.grid or 0,
		shows(battle) and 1 or 0 }
	for _, u in ipairs(battle.units) do
		out[#out + 1] = table.concat({ u.id, u.x, u.y, u.health, u.most, u.plan, u.to_x, u.to_y, u.active and 1 or 0,
			u.extra_moves, marks(u, UNIT_MARKS) }, ",")
	end
	for _, t in ipairs(battle.tiles) do
		out[#out + 1] = t.health .. "," .. t.terrain .. "," .. t.pod .. t.item .. t.sign .. marks(t, TILE_MARKS)
	end
	return table.concat(out, ";")
end

local function by_id(battle)
	if not battle.ids then
		battle.ids = {}
		for _, u in ipairs(battle.units) do battle.ids[u.id] = u end
	end
	return battle.ids
end

local function name_of(unit, x, y) return W.called(B.now() or known, unit, x, y) end

-- -------------------------------------------- the game's own messages

--[[
	The game lets short messages float over units and tiles. Most of them say
	why something happens. These are told in better words elsewhere.
--]]
local ELSEWHERE = {
	Alert_Cleared = true, Alert_Attacking = true, Alert_Threat = true, Alert_Healed = true, Alert_Warning = true,
	Alert_Power = true,
}

local floating = {}

local function watch_alerts(battle)
	local here = {}
	local function look(key, on, id, place)
		if not on or id == "" then return end
		here[key] = id
		if floating[key] == id or ELSEWHERE[id] then return end
		-- the name of a pilot floats as well when a mech is chosen
		local text = id:find("^Alert_") and A.game_text(id) or id:find("_") and A.game_text(id)
		if text then alerts[#alerts + 1] = { key = key, id = id, text = calm(text), place = place, at = A.now() } end
	end
	-- over a unit under the ground nobody sees anything
	for _, u in ipairs(battle.units) do look("unit" .. u.id, u.alert_on and B.inside(u.x, u.y), u.alert, u) end
	for _, t in ipairs(battle.tiles) do look("tile" .. t.x .. t.y, t.alert_on, t.alert, t) end
	floating = here
end

-- Takes away the messages of this very moment, and later gives them back.
local function hold_back(now)
	local out = {}
	for i = #alerts, 1, -1 do
		if alerts[i].at >= now then table.insert(out, 1, table.remove(alerts, i)) end
	end
	return out
end

local function take_alert(key)
	for i, a in ipairs(alerts) do
		if a.key == key then
			table.remove(alerts, i)
			return a.text, a.id
		end
	end
	return nil
end

-- Messages that belong to nothing that changed are said by themselves.
local function old_alerts(battle, out)
	for i = #alerts, 1, -1 do
		local a = alerts[i]
		if A.now() - a.at > QUIET then
			table.remove(alerts, i)
			local unit = a.place.id and by_id(battle)[a.place.id] or nil
			local who = unit and name_of(unit)
				or a.place.id and W.name(a.place)
				or (H.occupant(battle, a.place.x, a.place.y) or "")
			if not a.place.id then
				who = who ~= "" and A.text("unit_at", who, T.name(a.place.x, a.place.y)) or T.name(a.place.x, a.place.y)
			end
			table.insert(out, 1, who .. ": " .. a.text)
		end
	end
end

-- ------------------------------------------------- what has changed

local STATES = { burning = "state_fire", frozen = "state_frozen", acid = "state_acid", shield = "state_shield",
	boosted = "state_boosted", webbed = "state_grapple", infected = "state_infected" }
local STATE_ORDER = { "burning", "frozen", "acid", "shield", "boosted", "webbed", "infected" }

-- The tiles and the damage of an attack, to see whether it is still the same.
local function attack_key(a)
	if not a or not a.plan then return "" end
	local out = {}
	for _, hit in ipairs(a.hits) do out[#out + 1] = hit.key end
	if #out > 0 then return table.concat(out, ",") end
	return a.becomes or a.way and "to " .. T.name(a.way.to.x, a.way.to.y) or "nothing"
end

--[[
	What the player knows of the planned attacks, by the number of the unit.

	While a mech is about to walk, the game shows it on the tile under the
	cursor and works out anew what the Vek would attack then. That is no news.
	It belongs to the tile, see R.would. So the attacks are compared only while
	nothing is shown, and until then the player knows what they knew before.
--]]
local function plans(battle)
	if not battle.plans then
		battle.plans = {}
		for _, a in ipairs(H.attacks(battle)) do
			battle.plans[a.unit.id] = { key = attack_key(a), repairs = H.repairs(a) }
		end
	end
	return battle.plans
end

-- True when the player has let that be said to its end before the next key. In
-- front of it there are the words about the tile itself.
local READING, TILE = 25, 40 -- characters that a quick listener takes in within a second, and those for a tile
local function listened(was)
	return was.heard or A.keys.last_press() - was.at > (TILE + #was.text) / READING
end

--[[
	The attacks that would be others if the chosen mech went to the tile under
	the cursor: "Then Firefly at G2 will attack G4, Archive Tank, 1 damage".
	Those that hit only the tile itself are left out, because it is said there
	who hits it. nil when all stays as it is.

	Mostly this is the same on many tiles in a row. With brief, whoever has
	heard it is told no more than that.
--]]
function R.would(battle, brief)
	local out, keys, x, y = {}, {}, battle.cursor_x, battle.cursor_y
	local before = known and S.shown(battle) and plans(known) or {}
	for _, a in ipairs(H.attacks(battle)) do
		local old, key = before[a.unit.id], attack_key(a)
		if old and old.key ~= key and a.plan then
			keys[a.unit.id] = key
			local elsewhere = #a.targets == 0
			for _, hit in ipairs(a.targets) do elsewhere = elsewhere or hit.x ~= x or hit.y ~= y end
			if elsewhere then out[#out + 1] = A.text("would", W.unit_at(a.unit), H.attack_text(battle, a)) end
		end
	end
	local was, text = would, A.join(out)
	local whose = table.concat({ battle.selected and battle.selected.id or "", #battle.moved, battle.uses }, "/")
	would = { text = text, whose = whose, keys = keys, at = A.now() }
	would.heard = text ~= "" and text == was.text and whose == was.whose and listened(was)
	if text == "" then return nil end
	return brief and would.heard and A.text("would_same") or text
end

local function moved_by_player(before, after, id)
	if #after.moved <= #before.moved then return false end
	for _, m in ipairs(after.moved) do
		if m.at_it == id then return true end
	end
	return false
end

-- Some Vek hide under the ground when they are hit, and come up again later.
local function burrows(unit)
	local def = rawget(_G, unit.type)
	return type(def) == "table" and def.Burrows == true
end

--[[
	What the game lets float over a unit says most of the time why something
	happens to it: "Combat Mech: Level up! Gains 2, 7 of 7". When the unit has
	gone somewhere, it is what comes of that: "Artillery Mech goes to E8. Mech
	submerged!"
--]]
local function with_alert(who, alert, parts, moved)
	local words = table.concat(parts, ", ")
	if not alert then return who .. " " .. words end
	if #parts == 0 then return who .. ": " .. alert end
	if moved then return A.join { who .. " " .. words, alert } end
	if alert:find("[.!?]$") then return who .. ": " .. alert .. " " .. words:gsub("^%l", string.upper) end
	return who .. ": " .. alert .. ", " .. words
end

local function about_unit(before, after, old, unit)
	local inside, was_inside = B.inside(unit.x, unit.y), B.inside(old.x, old.y)
	if inside and not was_inside then
		local a, up = H.of_unit(after, unit), burrows(unit)
		-- the mechs land after the others in the second part of the last battle
		local text = A.text(up and "event_comes_up" or "event_appears", W.unplaced(after, unit) .. ", " .. W.condition(unit),
			T.name(unit.x, unit.y))
		return a and a.plan and text .. ", " .. H.attack_text(after, a) or text
	elseif not inside and not was_inside then
		-- under the ground: nobody sees what becomes of it there
		return nil
	end
	local parts, alert, alert_id = {}, take_alert("unit" .. unit.id)
	local function add(text) if text then parts[#parts + 1] = text end end
	if unit.health < old.health then
		if unit.health <= 0 then add(A.text("unit_destroyed"))
		else add(A.text("shot_loses", old.health - unit.health) .. ", " .. A.text("shot_left", unit.health, unit.most)) end
	elseif unit.health > old.health then
		add(A.text("shot_gains", unit.health - old.health) .. ", " .. A.text("unit_health", unit.health, unit.most))
	elseif unit.most ~= old.most and unit.health > 0 then
		add(A.text("unit_health", unit.health, unit.most))
	end
	local moved = (unit.x ~= old.x or unit.y ~= old.y) and unit.health > 0
	if moved and not inside then
		add(A.text(burrows(unit) and "event_goes_under" or "event_gone"))
	elseif moved then
		local walks = after.phase == B.ARRIVALS or before.phase == B.ARRIVALS or moved_by_player(before, after, unit.id)
		add(A.text(walks and "event_goes" or "event_now_at", T.name(unit.x, unit.y)))
	end
	if unit.health > 0 and inside then
		-- by its own way, or because the tide has risen
		local wet, was_wet = W.in_water(after)[unit.id], W.in_water(before)[unit.id]
		if wet and wet ~= was_wet and alert_id ~= "Alert_Water" then add(A.text(wet)) end
		for _, mark in ipairs(STATE_ORDER) do
			if unit[mark] ~= old[mark] then
				add(unit[mark] and A.text(STATES[mark]) or A.text("event_no_more", A.text(STATES[mark])))
			end
		end
		if unit.powered ~= old.powered then add(A.text(unit.powered and "event_powered" or "state_poweroff")) end
		local plan, a = plans(before)[unit.id] or { key = "" }, H.of_unit(after, unit)
		local key = attack_key(a)
		local heard = would.keys[unit.id] == key and listened(would)
		if after.phase ~= B.ATTACKS and not shows(after) and key ~= plan.key and not heard then
			if a and a.plan then add(H.attack_text(after, a))
			elseif after.phase == B.TURN and before.phase == B.TURN then
				add(A.text(plan.repairs and "event_no_repair" or "event_cancelled"))
			end
		end
		if stopped[unit.id] then
			stopped[unit.id] = nil
			add(A.text("event_cancelled"))
		end
	end
	if #parts == 0 and not alert then return nil end
	return with_alert(name_of(unit, old.x, old.y), alert, parts, moved)
end

-- A living unit that is on the board before and gone afterwards.
local function has_gone(after, unit)
	return unit.health > 0 and B.inside(unit.x, unit.y) and not by_id(after)[unit.id]
end

--[[
	Whether this unit has turned into another one. An egg either vanishes for
	that or dies. A Vek that is killed can leave an egg on its tile; that is
	something else.
--]]
local function has_changed(before, after, unit)
	if unit.health <= 0 then return false end
	local a = H.of_unit(before, unit)
	return a and a.becomes and true or has_gone(after, unit) and not died[unit.id]
end

--[[
	One unit can become another: an egg hatches. Then "become" gets the old one.
	Many a Vek walks on as soon as it has come up. Then the place where it came
	up is said as well.
--]]
local function about_new_unit(before, after, unit, become)
	if not B.inside(unit.x, unit.y) or unit.health <= 0 then return nil end
	local from, text = came[unit.id] or unit, nil
	local tile = B.tile(before, from.x, from.y)
	for _, u0 in ipairs(before.units) do
		if u0.x == from.x and u0.y == from.y and has_changed(before, after, u0) then
			become[u0.id] = true
			text = A.text("event_becomes", W.unit_at(u0), W.unit(unit))
		end
	end
	text = text or A.text(tile and tile.emerging and "event_comes_up" or "event_appears", W.unit(unit), T.name(from.x, from.y))
	if from.x ~= unit.x or from.y ~= unit.y then text = text .. ", " .. A.text("event_goes", T.name(unit.x, unit.y)) end
	local a = H.of_unit(after, unit)
	if a and a.plan then text = text .. ", " .. H.attack_text(after, a) end
	return text
end

-- The surroundings strike where their marks were.
local function about_signs(before, after, out)
	if after.phase ~= B.ATTACKS then return end
	local gone = { tiles = {} }
	for i, t in ipairs(after.tiles) do
		if before.tiles[i].sign ~= "" and t.sign == "" then gone.tiles[#gone.tiles + 1] = before.tiles[i] end
	end
	for _, s in ipairs(H.signs(gone)) do out[#out + 1] = A.text("event_item", s.kind, T.names(s.tiles)) end
end

-- Changes of the ground, the same thing on several tiles in one line.
local function about_tiles(before, after, out)
	local groups, order = {}, {}
	local function group(id, tile, word)
		local key = id .. (word or "")
		if not groups[key] then
			groups[key] = { id = id, word = word, tiles = {} }
			order[#order + 1] = groups[key]
		end
		table.insert(groups[key].tiles, tile)
	end
	for i, t in ipairs(after.tiles) do
		local t0 = before.tiles[i]
		local place, alert = T.name(t.x, t.y), take_alert("tile" .. t.x .. t.y)
		if t0.terrain == B.BUILDING and (t.terrain ~= B.BUILDING or t.health < t0.health or alert) then
			local parts = {}
			if t.terrain ~= B.BUILDING or t.health <= 0 then parts[1] = A.text("unit_destroyed")
			elseif t.health < t0.health then parts[1] = A.text("event_hit", t.health, t.most) end
			out[#out + 1] = with_alert(A.text("unit_at", W.building(t0, "event_building"), place), alert, parts)
		elseif t0.terrain == B.MOUNTAIN and (t.terrain ~= B.MOUNTAIN or t.health < t0.health) then
			group(t.terrain ~= B.MOUNTAIN and "event_mountain_gone" or "event_mountain", t)
		elseif alert then
			out[#out + 1] = place .. ": " .. alert
		end
		-- a forest that burns is plain ground to the game, but the player
		-- sees and reads a forest fire
		local lit = t.burning and not t0.burning
		local forest_fire = lit and t0.terrain == B.FOREST
		-- sand that has turned to smoke, which is said by the smoke
		local sand_storm = t.smoke and t0.terrain == B.SAND
		local acid_water = t.acid and not t0.acid and t.terrain == B.WATER
		-- what has been destroyed leaves rubble, and that needs no word
		if t.terrain == B.BUILDING and t0.terrain ~= B.BUILDING then
			-- a new one has come down
			group("event_item", t, W.building(t, "event_building"))
		elseif t.terrain ~= t0.terrain and t.terrain ~= B.RUBBLE and not (t.terrain == 0 and (forest_fire or sand_storm)) and W.ground_word(t.terrain, t) then
			group("event_becomes", t, W.ground_word(t.terrain, t))
		elseif acid_water then
			group("event_becomes", t, W.ground_word(t.terrain, t))
		end
		if lit then group(forest_fire and "event_forest_fire" or "event_fire", t) end
		if t.smoke and not t0.smoke then group("event_smoke", t) end
		if t.acid and not t0.acid and not acid_water then group("event_acid", t) end
		if t.cracked and not t0.cracked then group("event_cracked", t) end
		if t.burning ~= t0.burning and t0.burning then group("event_fire_out", t) end
		if t.smoke ~= t0.smoke and t0.smoke then group("event_smoke_gone", t) end
		if t.terrain == B.BUILDING then
			if t.frozen ~= t0.frozen then group(t.frozen and "event_frozen" or "event_thawed", t) end
			if t.shield ~= t0.shield then group(t.shield and "event_shielded" or "event_unshielded", t) end
		elseif t.terrain == B.MOUNTAIN and t.shield ~= t0.shield then
			group(t.shield and "event_mountain_shielded" or "event_mountain_unshielded", t)
		end
		if t.item ~= t0.item and t.item ~= "" then group("event_item", t, T.item_name(t.item)) end
		if t.pod == 1 and t0.pod ~= 1 then group("event_item", t, A.text("is_pod")) end
		if t.emerging and not t0.emerging then group("event_emerging", t) end
	end
	-- first what was destroyed, then what is there now
	local changed = {}
	for _, g in ipairs(order) do
		local many = #g.tiles > 1
		if g.id == "event_becomes" then
			changed[#changed + 1] = A.text(many and "event_become" or "event_becomes", T.names(g.tiles), g.word)
		elseif g.word then
			out[#out + 1] = A.text(g.id, g.word, T.names(g.tiles))
		else
			out[#out + 1] = A.text(many and A.words[g.id .. "_many"] and g.id .. "_many" or g.id, T.names(g.tiles))
		end
	end
	for _, line in ipairs(changed) do out[#out + 1] = line end
end

local OBJECTIVE = { [1] = "objective_failed", [2] = "objective_done" }

local function about_objectives(before, after, out)
	-- With the Vek gone the game would count a leader who got away as dead.
	-- What was reached is on the next screen.
	if after.phase > B.DEPLOYMENT then return end
	for i, o in ipairs(after.objectives) do
		local o0 = before.objectives[i]
		if not o0 then out[#out + 1] = A.text("objective_new", o.text)
		elseif o.state ~= o0.state and OBJECTIVE[o.state] then out[#out + 1] = A.text(OBJECTIVE[o.state], o.text)
		elseif o.text ~= o0.text and before.language == after.language then out[#out + 1] = o.text end
	end
end

-- The game writes no number either when a battle has no end by itself.
local ENDLESS = 100
local function turn_word(battle)
	if battle.test then return nil end
	if battle.turns > 0 and battle.turns < ENDLESS then return W.count("turns_left", battle.turns) end
	return nil
end
R.turn_word = turn_word

-- What the player hears when their turn begins.
local function turn_lines(battle, out)
	out[#out + 1] = A.join({ A.text("your_turn"), turn_word(battle) })
	local tiles, by_tile = 0, {}
	for _, a in ipairs(H.attacks(battle)) do
		for _, hit in ipairs(a.targets) do
			local key = hit.x * B.SIDE + hit.y
			if not by_tile[key] then by_tile[key], tiles = true, tiles + 1 end
		end
	end
	out[#out + 1] = tiles == 0 and A.join { W.vek_count(battle), A.text("threat_none") }
		or W.vek_count(battle) .. ", " .. W.count("threat", tiles)
	for _, s in ipairs(H.signs(battle)) do
		out[#out + 1] = A.text(s.deadly and "threat_signs_deadly" or "threat_signs", s.name, T.names(s.tiles))
	end
end

--[[
	The differences between two moments of a battle, in this order: what
	happened to units, to the ground, to the power grid, to the objectives.
--]]
local function differences(before, after)
	complete(before)
	complete(after)
	local out = {}
	if after.resets < before.resets then
		return { A.text("event_reset"), W.count("resets_left", after.resets) }
	end
	local ids, ids0 = by_id(after), by_id(before)
	local undone = {}
	-- a shot also empties the list of the moves, and it can carry a mech along
	if after.phase == B.TURN and before.phase == B.TURN and #after.moved < #before.moved and after.uses == before.uses then
		for _, m in ipairs(before.moved) do
			local u, u0 = ids[m.at_it], ids0[m.at_it]
			if u and u0 and (u.x ~= u0.x or u.y ~= u0.y) then
				undone[u.id] = true
				out[#out + 1] = A.text("event_undone", W.name(u), T.name(u.x, u.y)) .. ", " .. (W.readiness(after, u) or "")
			end
		end
	end
	if after.phase == B.ATTACKS and before.phase ~= B.ATTACKS then out[#out + 1] = A.text("enemy_turn") end
	about_signs(before, after, out)
	-- when the battle is over the Vek leave or die one after the other
	local over = after.phase > B.DEPLOYMENT
	local function retreat()
		if R.retreat ~= R.battles then out[#out + 1] = A.text("event_retreat") end
		R.retreat = R.battles
	end
	local swarm, become, news = 0, {}, {}
	for i, u in ipairs(after.units) do
		if not ids0[u.id] then news[i] = about_new_unit(before, after, u, become) end
	end
	for _, u in ipairs(after.units) do
		local u0 = ids0[u.id]
		if undone[u.id] or not u0 then
			-- said already, or below
		elseif over and u.vek then
			if u0.health > 0 and u.health <= 0 then retreat() end
		elseif not become[u.id] then out[#out + 1] = about_unit(before, after, u0, u) end
	end
	for _, u0 in ipairs(before.units) do
		if become[u0.id] or not has_gone(after, u0) then
			-- still there, or told about before
		elseif over and u0.vek then retreat()
		else
			local alert = take_alert("unit" .. u0.id)
			local end_of_it = A.text(died[u0.id] and "unit_destroyed" or "event_gone")
			out[#out + 1] = name_of(u0) .. (alert and ": " .. alert or " " .. end_of_it)
		end
	end
	-- what comes out of a dead unit comes after it
	for i, u in ipairs(after.units) do
		if ids0[u.id] then
			-- it was there before
		elseif after.grid == 0 and not after.simulation and u.vek then swarm = swarm + 1
		elseif not (over and u.vek) then out[#out + 1] = news[i] end
	end
	-- The timeline is lost, and the game lets Vek come up everywhere. The
	-- combat simulation goes on without power.
	if swarm > 0 then out[#out + 1] = W.count("event_swarm", swarm) end
	about_tiles(before, after, out)
	if #out == 0 and after.phase == B.TURN and before.phase == B.TURN then
		-- a shot or a repair that has done nothing
		for _, u in ipairs(after.units) do
			local u0 = ids0[u.id]
			if u0 and u0.active and not u.active and u.team == B.PLAYER then out[1] = A.text("event_nothing", name_of(u)) end
		end
		if #out == 0 and after.uses > before.uses then out[1] = A.text("nothing_changed") end
	end
	-- the unit that has just used a weapon stays selected when it is not done;
	-- in the test of a mech that is so every time
	local shooter = after.phase == B.TURN and not after.test and after.uses > before.uses and after.selected
	if shooter and shooter.team == B.PLAYER and select(2, W.abilities(shooter)) then
		out[#out + 1] = A.text("event_acts_again", name_of(shooter))
	end
	for _, u in ipairs(after.units) do
		local u0 = ids0[u.id]
		if u0 and u.team == B.PLAYER and u.extra_moves > u0.extra_moves then out[#out + 1] = A.text("event_moves_again", name_of(u)) end
	end
	if after.grid and before.grid and after.grid ~= before.grid then
		out[#out + 1] = A.text("event_grid", after.grid, after.most_grid)
	end
	about_objectives(before, after, out)
	if after.phase == B.TURN and before.phase ~= B.TURN then turn_lines(after, out) end
	-- see plans: what is only shown is no news, now or later
	if shows(after) then after.plans = plans(before) else would.keys = {} end
	return out
end
R.differences = differences

-- ------------------------------------------------------------- every frame

local function start(battle)
	known, last, seen = battle and complete(battle), battle, battle and signature(battle)
	R.at, R.mission, R.part = battle and battle.at, battle and battle.mission, battle and battle.part
	alerts, floating, stopped, died, came, walker = {}, {}, {}, {}, {}, nil
	would = { keys = {} }
	if not battle then R.list, R.settled = {}, false end
end

local function busy()
	local ok, answer = pcall(function() return Board:IsBusy() end)
	return ok and answer == true
end
R.busy = busy

--[[
	When a turn is reset the game takes the whole battle away and brings back
	the one it had saved, at once or a moment later. gone remembers the battle
	that was there before. R.again is the number of a battle that has come
	back in this way.
--]]
local gone, COMES_BACK = nil, 10
local function remember(now)
	gone = { mission = known.mission, part = known.part, resets = known.resets, list = R.list, at = now }
end

local function comes_back(battle, now)
	local was = gone
	gone = nil
	if not was or now - was.at > COMES_BACK or battle.resets >= was.resets then return end
	if battle.mission ~= was.mission or battle.part ~= was.part then return end
	R.again = R.battles
	-- what happened before the reset can still be read
	for i, text in ipairs(R.list) do was.list[#was.list + i] = text end
	R.list = was.list
	add(A.text("event_reset"))
end

--[[
	A saved battle comes back piece by piece: the units first, their attacks,
	the objectives and the number of turns up to two seconds later, when the
	board has come to rest. What it is like is told by the opening of the
	screen, so nothing counts as news until then.
--]]
local LOADING, AT_REST = 5, 0.2
local function settle(battle, now)
	if busy() or battle.phase == B.TURN and not battle.may_act then R.rest = nil else R.rest = R.rest or now end
	if R.rest and now - R.rest >= AT_REST or now - R.since > LOADING then
		R.settled = true
		comes_back(battle, now)
	end
	start(battle)
end

-- The game has cancelled the attack of this unit, mostly because there is
-- smoke on its tile now. It says so over the unit for a moment.
local function is_stopped(battle, unit)
	if unit.alert_on and unit.alert == "Alert_Cleared" then return true end
	local tile, def = B.tile(battle, unit.x, unit.y), rawget(_G, unit.type)
	return tile ~= nil and tile.smoke and not (type(def) == "table" and def.IgnoreSmoke)
end

-- A Vek whose plan is gone in its own turn has just begun to attack.
local function attackers(battle)
	local out, before = {}, by_id(last)
	for _, u in ipairs(battle.units) do
		local u0 = before[u.id]
		if u0 and u0.plan >= 0 and u.plan < 0 and u.health > 0 and not u.frozen then
			if is_stopped(battle, u) then stopped[u.id] = true else out[#out + 1] = u0 end
		end
	end
	return out
end

local function watch_walkers(battle)
	local before = by_id(last)
	for _, u in ipairs(battle.units) do
		local u0 = before[u.id]
		if u.vek and (not u0 or u0.x ~= u.x or u0.y ~= u.y) then walker = u.id end
	end
end

--[[
	How long nothing may change until it is told. A Vek walks first and shows
	a moment later what it will attack, and both belong into one sentence. They
	walk one after the other, so only the last one can still have something to
	show. A Psion never does, and the others must not wait for it.
--]]
local function patience(battle)
	if battle.phase ~= B.ARRIVALS then return QUIET end
	local u, u0 = by_id(battle)[walker], by_id(known)[walker]
	if u and u.health > 0 and u.plan < 0 and (not u0 or u0.x ~= u.x or u0.y ~= u.y) then return QUIET_VEK end
	return QUIET
end

-- The number of turns left goes down a moment after the player's turn begins.
local function counting(battle)
	return battle.phase == B.TURN and known.phase ~= B.TURN and not battle.may_act
		and B.turns_left(battle) == complete(known).turns
end

function R.tick()
	local now = A.now()
	if now - looked_at < LOOK then return end
	looked_at = now
	local battle = B.now()
	if not battle then
		if known then
			remember(now)
			start(nil)
		end
		return
	end
	if not known or battle.at ~= R.at or battle.mission ~= R.mission or battle.part ~= R.part then
		local falls = known and battle.at == R.at and battle.mission == R.mission
		if known and battle.at ~= R.at then remember(now) end
		R.list, R.settled, R.rest, R.since, R.battles = {}, false, nil, now, R.battles + 1
		if falls then
			-- the second part of the last battle: its board is there at once
			say({ A.text("event_new_board") })
			R.since, R.fallen = now - LOADING + 0.5, R.battles
		end
		settle(battle, now)
		return
	end
	if not R.settled then settle(battle, now) return end
	-- the screen says itself which mech goes where
	if battle.phase == B.DEPLOYMENT then start(battle) return end

	watch_alerts(battle)
	local sign = signature(battle)
	if sign ~= seen then
		if battle.phase == B.ATTACKS and last.phase == B.ATTACKS then
			local list = attackers(battle)
			if #list > 0 then
				-- what floats up now belongs to this attack, not to the one before
				local late = hold_back(now)
				local out = differences(known, last)
				for _, alert in ipairs(late) do alerts[#alerts + 1] = alert end
				for _, u in ipairs(list) do
					local a = H.of_unit(last, u)
					if a and #a.targets > 0 then out[#out + 1] = A.text("event_attacks_tile", name_of(u), T.names(a.targets))
					elseif H.repairs(a) then out[#out + 1] = A.text("event_repairs", name_of(u))
					elseif not (a and a.becomes) then out[#out + 1] = A.text("event_attacks", name_of(u)) end
				end
				say(out)
				known = last
			end
		end
		watch_walkers(battle)
		for _, u in ipairs(battle.units) do
			died[u.id] = u.health <= 0 or nil
			if by_id(known)[u.id] then came[u.id] = nil
			elseif not came[u.id] and B.inside(u.x, u.y) then came[u.id] = { x = u.x, y = u.y } end
		end
		seen, changed_at = sign, now
	elseif known ~= last and now - changed_at >= patience(battle)
		and (battle.phase ~= B.TURN or not busy() and not counting(battle)) then
		local out = differences(known, battle)
		old_alerts(battle, out)
		say(out)
		-- the player's first turn is the time to hear which keys work in it
		local hint = battle.phase == B.TURN and known.phase ~= B.TURN and A.screens.take_hint(A.battle.hint(battle))
		if hint then A.speech.event(hint) end
		known = battle
		last = battle
		return
	elseif #alerts > 0 and known == last then
		-- what floats up while something still moves is told together with it
		local out = {}
		old_alerts(battle, out)
		say(out)
	end
	-- attacks have to be read while they are there
	if sign ~= R.read then
		R.read = sign
		H.attacks(battle)
		W.in_water(battle)
		last = battle
	end
end

-- The reading list, the newest first.
function R.add_to(lists)
	if #R.list == 0 then return end
	local lines = {}
	for i = #R.list, 1, -1 do lines[#lines + 1] = R.list[i] end
	lists[#lists + 1] = { key = "events", label = A.text("buffer_events"), lines = lines }
end
