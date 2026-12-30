--[[
	Units and tiles of a battle in words.

	Two lengths: brief for the arrow keys, where every word is heard hundreds
	of times, and full for the key I and the reading lists, where the game's
	own explanations belong.

	What a tile or a status is called and what it means comes from the game.
	The short words are the mod's own.
--]]
local A = ...
local G, B, T = A.game, A.board, A.tiles

local W = {}
A.tell = W

-- a word of the mod's own, nil when there is none
local function own(id)
	local text = A.words[id]
	return text
end

local function add(list, text)
	if text and text ~= "" then list[#list + 1] = text end
end

-- "one" and "many" words for a number
function W.count(id, n)
	if n == 1 and A.words[id .. "_one"] then return A.text(id .. "_one", n) end
	if n == 0 and A.words[id .. "_none"] then return A.text(id .. "_none") end
	return A.text(id, n)
end

-- --------------------------------------------------------------- units

-- the name the player gave a mech, else that of its kind
function W.name(unit)
	if unit.name ~= "" then return A.clean(unit.name) end
	return G.unit_name(unit.type)
end

-- Mechs have names of their own, so theirs is enough, unless the squad has
-- two of a kind; of other units there may always be several.
local function alone(battle, unit)
	for _, u in ipairs(unit.mech and battle.units or {}) do
		if u.mech and u.id ~= unit.id and W.name(u) == W.name(unit) then return false end
	end
	return unit.mech
end

function W.called(battle, unit, x, y)
	if alone(battle, unit) then return W.name(unit) end
	return x and A.text("unit_at", W.name(unit), T.name(x, y)) or W.unit_at(unit)
end

local function pilot_name(unit)
	local name = unit.pilot ~= 0 and A.clean(G.peek("s", unit.pilot, 0x14)) or ""
	return name ~= "" and name or nil
end

-- A mech that has no place on the board yet: the pilot tells two of a kind apart.
function W.unplaced(battle, unit)
	local pilot = not alone(battle, unit) and pilot_name(unit)
	return W.name(unit) .. (pilot and ", " .. pilot or "")
end

--[[
	The statuses of a unit, exactly those the game would show in its window
	about the unit, by their names in the game. Asked once per frame.
--]]
function W.states(unit)
	local frame = A.native.frame()
	if unit.states_at ~= frame then
		unit.states, unit.states_at = {}, frame
		for _, id in ipairs(A.native.unit_states(unit.at) or {}) do
			unit.states[#unit.states + 1] = id
			unit.states[id] = true
		end
	end
	return unit.states
end

-- The statuses worth a word with every arrow key, in this order. The others
-- are kept for I: most of them are the same for every unit of its kind.
local SHORT = { "flying", "fire", "acid", "frozen", "shield", "zoltan_shield", "turnshield", "boosted", "boosted_ari",
	"psion_boosted", "grapple", "guard", "acid_water", "water", "lava", "poweroff", "infected" }

function W.short_states(unit)
	local has, out, said = W.states(unit), {}, {}
	for _, id in ipairs(SHORT) do
		local word = has[id] and own("state_" .. id)
		if word and not said[word] then
			said[word] = true
			out[#out + 1] = word
		end
	end
	return out
end

function W.health(unit)
	if unit.health <= 0 then return A.text("unit_destroyed") end
	return A.text("unit_health", unit.health, unit.most)
end

-- "flying, 2 of 3, on fire". What it is comes before what it has.
function W.condition(unit)
	local out, rest = {}, {}
	if unit.health > 0 then
		for _, word in ipairs(W.short_states(unit)) do
			if word == own("state_flying") then out[1] = word else rest[#rest + 1] = word end
		end
	end
	out[#out + 1] = W.health(unit)
	for _, word in ipairs(rest) do out[#out + 1] = word end
	return table.concat(out, ", ")
end

-- "Hornet, flying, 2 of 3, on fire", or with the tile behind the name
function W.unit(unit, placed)
	return (placed and W.unit_at(unit) or W.name(unit)) .. ", " .. W.condition(unit)
end

function W.unit_at(unit)
	-- some Vek hide there after a hit
	if not B.inside(unit.x, unit.y) and unit.vek then return A.text("vek_is_under", W.name(unit)) end
	return A.text("unit_at", W.name(unit), T.names(B.places(unit)))
end

-- "4 Vek on the board, 1 under the ground"
function W.vek_count(battle)
	local n, under = 0, 0
	for _, u in ipairs(battle.units) do
		if u.vek and u.health > 0 then
			if B.inside(u.x, u.y) then n = n + 1 else under = under + 1 end
		end
	end
	return W.count("event_vek", n) .. (under > 0 and ", " .. A.text("vek_under", under) or "")
end

--[[
	Who stands in water or lava and lives on there: a mech, or one of the heavy
	Vek. None of them can attack from there. A table with the word for each, by
	the number of the unit.
--]]
function W.in_water(battle)
	if not battle.in_water then
		battle.in_water = {}
		for _, u in ipairs(battle.units) do
			local tile = B.tile(battle, u.x, u.y)
			if u.health > 0 and tile and (tile.terrain == B.WATER or tile.terrain == B.LAVA) and not W.states(u).flying then
				battle.in_water[u.id] = (tile.lava or tile.terrain == B.LAVA) and "state_lava"
					or tile.acid and "state_acid_water" or "state_water"
			end
		end
	end
	return battle.in_water
end

-- The name and the explanation of a status in the game's words.
local function state_lines(unit, out)
	for _, id in ipairs(W.states(unit)) do
		local ok, tip = pcall(function() return GetStatusTooltip(id) end)
		if ok and type(tip) == "table" and type(tip[1]) == "string" then
			-- a status without words of its own answers with its bare name
			local name, about = A.game_text(tip[1]), A.game_text(tip[2])
			if name then out[#out + 1] = about and name .. ": " .. about or name end
		end
	end
end

-- What a unit does just by being there, such as the gift of a Psion.
local function passive_line(unit)
	local def = rawget(_G, unit.type)
	local id = type(def) == "table" and type(def.Tooltip) == "string" and def.Tooltip or ""
	local name, about = A.game_text(id .. "_Name"), A.game_text(id .. "_Description")
	if id == "" or not (name or about) then return nil end
	return name and about and name .. ": " .. about or name or about
end

-- "Weapon 1, Titan Fist: Punch an adjacent tile …"
function W.weapon_lines(unit, out)
	local row, off = W.weapon_row(unit)
	for number, w in ipairs(row) do
		local parts = { A.text("unit_weapon", number, w.name) }
		add(parts, W.uses(w.at))
		if unit.mech then add(parts, G.weapon_class(w.id)) end
		G.weapon_about(w.id, parts)
		add(parts, G.weapon_damage(w.id))
		for _, line in ipairs(G.weapon_upgrades(w.id)) do parts[#parts + 1] = line end
		out[#out + 1] = A.join(parts)
	end
	for _, w in ipairs(off) do out[#out + 1] = A.text("weapon_unpowered", w.name) end
end

-- For weapons that can be used a few times only: how often still.
function W.uses(weapon_object)
	local id = G.peek("s", weapon_object)
	local def = id and rawget(_G, id)
	local limited = type(def) == "table" and tonumber(def.Limited) or 0
	if not limited or limited <= 0 then return nil end
	return W.count("unit_uses", W.uses_left(weapon_object))
end

function W.uses_left(weapon_object)
	return G.peek("d", weapon_object, 0x158) or 0
end

-- The weapon in one of the two places of a unit, nil when there is none.
function W.weapon_id(unit, index)
	local at = B.weapon_object(unit, index)
	local id = at and G.peek("s", at)
	if not id or id == "" or id == "Move" then return nil end
	return id, at
end

--[[
	The weapons as the game numbers them for its keys: a mech has only those in
	its row that get power. When the first one has none, the second one is on
	the first key. The others come as a second list.
	  index    the place in the unit
	  id, at, name
	  passive  it always works and is not fired
	  empty    it was used as often as possible in this battle
--]]
function W.weapon_row(unit)
	local row, off = {}, {}
	local class = unit.mech and A.workshop.class_of(unit.type)
	for index = 1, 3 do
		local id, at = W.weapon_id(unit, index)
		if id then
			local fed = not unit.mech or A.workshop.weapon(at, class).on
			local list = fed and row or off
			list[#list + 1] = { index = index, id = id, at = at, name = G.weapon_name(id),
				passive = G.is_passive(id), empty = W.uses(at) ~= nil and W.uses_left(at) < 1 }
		end
	end
	return row, off
end

function W.pilot_line(unit)
	local name = pilot_name(unit)
	if not name then return nil end
	local parts = { A.text("unit_pilot", name) }
	-- only the pilots of mechs learn
	for _, line in ipairs(unit.mech and G.pilot_lines(unit.pilot) or {}) do parts[#parts + 1] = line end
	return A.join(parts)
end

--[[
	Whether a unit can still move and still use a weapon or repair, by the
	rules the game asks its question at the end of a turn with. Smoke and deep
	water stop weapons, ice and webs stop the legs.
--]]
function W.abilities(unit)
	local has = W.states(unit)
	local up = unit.health > 0 and unit.active and unit.powered
	local moves = up and not unit.frozen and not unit.webbed and unit.base_move > 0
		and (not unit.has_moved or unit.extra_moves > 0)
	local acts = up and unit.extra_moves < 1
		and not (has.smoke or has.electric_smoke or has.water or has.acid_water or has.lava)
	return moves, acts
end

-- What a unit of the player can still do in this turn.
function W.readiness(battle, unit)
	if battle.phase ~= B.TURN or unit.health <= 0 or unit.team ~= B.PLAYER or unit.neutral then return nil end
	-- in the first moments of a turn the units have not been woken yet
	if not battle.may_act then return nil end
	local moves, acts = W.abilities(unit)
	if moves then return A.text(acts and "unit_ready" or "unit_ready_no_act") end
	if acts then return A.text(unit.has_moved and "unit_moved" or "unit_ready_no_move") end
	return A.text("unit_done")
end

-- ------------------------------------------------------------- tiles

--[[
	What the game itself would write about a tile: at most two things, the
	ground first. Each is the name of a text, from which the kind can be told,
	with the title and the explanation.
--]]
function W.game_words(tile)
	local frame = A.native.frame()
	if tile.words_at ~= frame then
		tile.words, tile.words_at = {}, frame
		local list = A.native.tile_words(tile.x, tile.y) or {}
		for i = 1, #list, 2 do
			tile.words[#tile.words + 1] = {
				id = list[i]:match("^Tile_(.+)_Title$"),
				title = A.game_text(list[i]) or A.clean(list[i]),
				about = A.game_text(list[i + 1]) or A.clean(list[i + 1]),
			}
		end
	end
	return tile.words
end

-- the kinds that are about the same thing; the game names one of them
local FAMILY = {
	powered = "building", evacuated = "building", pylon = "building", frozen_powered = "building", critical = "building",
	building_rubble = "rubble", mnt_rubble = "rubble",
	acid_water = "water", lava = "water", volcano_lava = "water",
	damaged_mountain = "mountain", supervolcano = "mountain",
	damaged_ice = "ice", acid_ice = "ice", damaged_acid_ice = "ice", frozen_acid = "ice", lava_ice = "ice",
	forest_fire = "fire", electric_smoke = "smoke", ftl_pod = "pod", emerging = "spawning",
}

local function family(id) return FAMILY[id] or id end

local GROUND = {
	[B.BUILDING] = "building", [B.RUBBLE] = "rubble", [B.WATER] = "water", [B.MOUNTAIN] = "mountain", [B.ICE] = "ice",
	[B.FOREST] = "forest", [B.SAND] = "sand", [B.CHASM] = "chasm", [B.LAVA] = "lava",
}

-- What the ground becomes, for attacks that change it: "a chasm"; nil when
-- they do not.
function W.ground_word(terrain, tile)
	if terrain == 0 then return A.text("plain_ground") end
	-- a tile with lava is water to the game, with a mark of its own
	local special = terrain == B.WATER and tile and (tile.lava and "lava" or tile.acid and "acid_water")
	local kind = special or GROUND[terrain]
	return kind and A.text("as_" .. kind) or nil
end

--[[
	Everything there is on a tile apart from units, as names of kinds, the
	ground first. The game's window shows two things at most, so the others
	are taken from the tile itself.
--]]
function W.kinds(tile)
	local out, told = {}, {}
	local by_family = {}
	for _, w in ipairs(W.game_words(tile)) do
		if w.id then by_family[family(w.id)] = w.id end
	end
	local function kind(id)
		if not id or told[family(id)] then return end
		told[family(id)] = true
		out[#out + 1] = by_family[family(id)] or id
	end
	local ground = GROUND[tile.terrain]
	if ground == "water" then ground = tile.lava and "lava" or tile.acid and "acid_water" or "water" end
	if ground == "ice" then
		ground = (tile.health < tile.most and "damaged_" or "") .. (tile.acid and "acid_" or "") .. "ice"
		-- to the game this is "Frozen A.C.I.D.", without a word of the ice
		if tile.acid then by_family.ice = nil end
	end
	if ground == "mountain" and tile.health < tile.most then ground = "damaged_mountain" end
	kind(ground)
	if tile.burning then kind("fire") end
	if tile.smoke then kind("smoke") end
	if tile.acid and tile.terrain ~= B.WATER and tile.terrain ~= B.ICE then kind("acid") end
	if tile.cracked then kind("cracked") end
	if tile.spikes then kind("spikes") end
	if tile.pod == 1 then kind("pod") end
	if tile.emerging then kind("spawning") end
	-- what the game names and the tile's own data did not lead to
	for _, w in ipairs(W.game_words(tile)) do
		if w.id and w.id ~= "ground" then kind(w.id) end
	end
	return out
end

-- the environment's marks have words of their own; belts and pads as well
local ELSEWHERE = { belt = true, tele = true, ground = true }

local function belt_direction(tile)
	return tonumber(tile.ground:match("^conveyor(%d)"))
end

-- The other pad of the same colour.
function W.pad_partner(battle, tile)
	for _, t in ipairs(battle.tiles) do
		if t.pad == tile.pad and t ~= tile then return t end
	end
	return nil
end

-- Where a tile sends whoever stands on it.
local function transport(battle, tile)
	local belt = belt_direction(tile)
	if belt then return A.text("belt", T.direction(belt)) end
	if tile.pad ~= 0 then
		local other = W.pad_partner(battle, tile)
		return A.text("pad_" .. (tile.pad == 1 and 1 or 2), other and T.name(other.x, other.y) or "?")
	end
	return nil
end

--[[
	The pictures that mark what the surroundings are about to do, with the name
	of the text about each. A mission writes the name of its own building over
	that text, and then only the picture tells what will happen there.
--]]
local SIGNS = {
	tile_snowstorm = "ice_storm", tile_hightide = "high_tide", tile_airstrike = "air_strike", tile_lightning = "lightning",
	tile_crack = "seismic", tile_rock = "falling_rock", tile_tentacle = "tentacle_lava", tile_fireball = "flying_rock",
	tile_lava = "volcano_lava", tile_wind_up = "wind", tile_wind_down = "wind", tile_terratide = "terratide",
}
local OF_SIGNS = { ice_wind = true }
for _, id in pairs(SIGNS) do OF_SIGNS[id] = true end

-- the name of the text about what is going to happen to a tile, nil for none
local function coming(tile)
	if tile.sign == "" then return nil end
	return OF_SIGNS[tile.mark] and tile.mark or SIGNS[tile.sign:match("([%w_]+)%.png$") or ""] or tile.mark
end

local SIGN_WAYS = { up = 0, right = 1, down = 2, left = 3 }     -- directions of the game

-- What the surroundings are about to do to a tile: its name, what the game
-- says about it, and the name with the direction in which it pushes.
function W.sign_name(tile)
	local id = coming(tile)
	if not id then return nil end
	local ok, tip = pcall(function() return GetTileTooltip(id) end)
	local name = ok and type(tip) == "table" and (A.game_text(tip[1]) or A.clean(tip[1]))
	name = name ~= "" and name or A.game_text("Order_Env") or id
	-- the picture of the wind is an arrow
	local way = tile.sign:match("_(%a+)%.png$")
	return name, ok and type(tip) == "table" and A.game_text(tip[2]) or nil,
		SIGN_WAYS[way] and A.text("sign_pushes", name, T.direction(SIGN_WAYS[way])) or name
end

--[[
	Something on a tile that a mission is about: its name and what the game
	says of it. Buildings have a picture of their own, other things a mark.
--]]
local function mission_thing(tile)
	if tile.mark ~= "" and tile.mark ~= coming(tile) and not ELSEWHERE[tile.mark] and tile.mark ~= "supervolcano" then
		local ok, tip = pcall(function() return GetTileTooltip(tile.mark) end)
		if ok and type(tip) == "table" and tip[2] ~= "NOT FOUND" then
			return A.game_text(tip[1]) or A.clean(tip[1]), A.game_text(tip[2])
		end
	end
	if tile.building ~= "" then return T.building_name(tile.building) end
	return nil
end
W.mission_thing = mission_thing

--[[
	What to call a building, "Coal Plant" or just "building". In the last two
	battles the game calls all of them power pylons, and it knows these battles
	by the look of the whole board. word is the text for a common building.
--]]
local LOOK, UNDERGROUND = 0x8d68bc, { tiles_volcano = true, tiles_lava = true }
local PYLON = { is_building = "is_pylon", event_building = "event_pylon" }
function W.building(tile, word)
	local pylon = UNDERGROUND[A.native.get("s", LOOK) or ""] and PYLON[word]
	return mission_thing(tile) or A.text(pylon or word)
end

local function kind_word(id)
	if own("is_" .. id) then return A.text("is_" .. id) end
	local ok, tip = pcall(function() return GetTileTooltip(id) end)
	return ok and type(tip) == "table" and (A.game_text(tip[1]) or A.clean(tip[1])) or nil
end
W.kind_word = kind_word

local function building_health(tile)
	if tile.health < tile.most then return A.text("building_damaged", tile.health, tile.most) end
	return A.text("building_health", tile.health)
end

--[[
	What lies on a tile, short. below tells how a unit stands there, "on",
	"in" or "over": then the ground is said as "on forest". nil without one.
--]]
function W.ground(battle, tile, below)
	local out, place = {}, below and "unit_" .. below
	add(out, transport(battle, tile))
	local thing = mission_thing(tile)
	add(out, thing)
	local iced = false                -- "frozen building" says it already
	for i, id in ipairs(W.kinds(tile)) do
		-- what the surroundings are about to do comes last, see below
		local word = not ELSEWHERE[id] and id ~= coming(tile) and kind_word(id)
		-- a building with a name of its own needs no second word
		if thing and family(id) == "building" then word = nil end
		if word and not (thing and word:lower() == thing:lower()) then
			local is_ground = i == 1 and GROUND[tile.terrain] ~= nil
			add(out, place and is_ground and A.text(place, word) or word)
			iced = iced or id:find("frozen", 1, true) ~= nil
		end
		if family(id) == "building" then add(out, building_health(tile)) end
	end
	if tile.shield and (tile.terrain == B.BUILDING or tile.terrain == B.MOUNTAIN) then add(out, A.text("is_shielded")) end
	if tile.frozen and not iced and tile.terrain == B.BUILDING then add(out, A.text("is_frozen")) end
	local special = tile.ground ~= "" and not belt_direction(tile) and tile.terrain ~= B.WATER and tile.terrain ~= B.CHASM
		and T.ground_name(tile)
	if special and special ~= thing then add(out, place and A.text(place, special:lower()) or special:lower()) end
	if tile.item ~= "" then add(out, T.item_name(tile.item)) end
	local _, _, sign = W.sign_name(tile)
	if sign then add(out, A.text(tile.deadly and "marked_deadly" or "marked", sign)) end
	-- the same word twice helps nobody
	local said, short = {}, {}
	for _, word in ipairs(out) do
		if not said[word:lower()] then
			said[word:lower()] = true
			short[#short + 1] = word
		end
	end
	return short
end

-- A unit stands in deep water or lava, and a flying one is above it.
local DEEP = { [B.WATER] = true, [B.LAVA] = true, [B.CHASM] = true }

local function where_it_stands(unit, tile)
	local has = W.states(unit)
	if has.water or has.acid_water or has.lava then return "in" end
	return DEEP[tile.terrain] and has.flying and "over" or "on"
end

--[[
	A tile for the arrow keys: its name, who is there, what lies there, and
	what is about to happen to it. word, if any, is said right behind the name.
--]]
function W.tile(battle, x, y, word)
	local tile = B.tile(battle, x, y)
	if not tile then return A.text("outside_board") end
	local out = { T.name(x, y) }
	add(out, word)
	local units = B.units_on(battle, x, y)
	for _, unit in ipairs(units) do out[#out + 1] = W.unit(unit) end
	-- "in lava" is a status of the unit too and is told with it
	local known = units[1] and W.short_states(units[1]) or {}
	for _, word in ipairs(W.ground(battle, tile, units[1] and where_it_stands(units[1], tile))) do
		if not A.index_of(known, word) then out[#out + 1] = word end
	end
	for _, unit in ipairs(units) do add(out, A.threats.short_text(battle, unit)) end
	add(out, A.threats.on_tile_text(battle, x, y))
	return table.concat(out, ", ")
end

--[[
	A tile in full, line by line: the same first line, then the units with
	their statuses and weapons, then what the game explains about the ground.
--]]
function W.tile_lines(battle, x, y)
	local tile = B.tile(battle, x, y)
	if not tile then return { A.text("outside_board") } end
	local out = { W.tile(battle, x, y) }
	for _, unit in ipairs(B.units_on(battle, x, y)) do W.unit_lines(battle, unit, out) end
	local told = {}
	local function about(name, text)
		if name and text and not told[name] then
			told[name] = true
			out[#out + 1] = name .. ": " .. text
		end
	end
	-- "No special effect" is worth a line only when there is nothing else
	local empty = #out == 1 and out[1] == T.name(x, y)
	for _, w in ipairs(W.game_words(tile)) do
		if w.id ~= "ground" or empty then about(w.title, w.about) end
	end
	for _, id in ipairs(W.kinds(tile)) do
		local ok, tip = pcall(function() return GetTileTooltip(id == "damaged_acid_ice" and "acid_ice" or id) end)
		if ok and type(tip) == "table" then about(A.game_text(tip[1]), A.game_text(tip[2])) end
	end
	if tile.item ~= "" then about(T.item_name(tile.item), T.item_about(tile.item)) end
	about(W.sign_name(tile))
	about(mission_thing(tile))
	return out
end

-- Everything about one unit, line by line.
function W.unit_lines(battle, unit, out)
	out = out or {}
	local before = #out
	local first = { A.text(unit.vek and "unit_vek" or unit.neutral and "unit_neutral" or "unit_yours") }
	if unit.health > 0 then
		add(first, W.move(unit))
		add(first, W.readiness(battle, unit))
	end
	out[#out + 1] = table.concat(first, ", ")
	if unit.health <= 0 then return out end
	add(out, A.threats.of_unit_text(battle, unit))
	if #unit.covers > 0 then add(out, A.text("unit_covers", T.names(B.places(unit)))) end
	state_lines(unit, out)
	add(out, passive_line(unit))
	W.weapon_lines(unit, out)
	add(out, W.pilot_line(unit))
	for i = before + 1, #out do out[i] = A.capital(out[i]) end
	return out
end

-- How far a unit goes, the number in the game's box about it.
function W.move(unit)
	return A.text("unit_moves", A.native.unit_move(unit.at) or unit.base_move)
end
