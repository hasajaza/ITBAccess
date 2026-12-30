--[[
	What the game knows about a battlefield: its tiles, the units on it and
	what they are about to do. Everything here only reads, and nothing here
	speaks.

	All of it is what the game itself has worked out for its own pictures. A
	planned attack, the tiles a weapon can reach and what a shot would do are
	taken from the weapon as the game fills it in for every frame. The mod
	never works out an attack by itself.
--]]
local A = ...
local G = A.game
local N = A.native

local B = {}
A.board = B

B.SIDE = 8
B.PLAYER, B.VEK = 1, 6                       -- teams
B.MOVE, B.REPAIR = 0, 50                     -- places of a unit's weapons

-- the ground, in the numbers of the game
B.BUILDING, B.RUBBLE, B.WATER, B.MOUNTAIN, B.ICE = 1, 2, 3, 4, 5
B.FOREST, B.SAND, B.CHASM, B.FIRE, B.ACID, B.LAVA = 6, 7, 9, 11, 12, 14

--[[
	Descriptions for the helper: the name of a value, its kind and its place
	in the object. They are handed over when they are used for the first time.
--]]
local function shape(text)
	local number
	return function()
		number = number or N.shape(text)
		return number
	end
end

local BOARD = shape [[units=u3c units_end=u40 columns=u50 first_number=d2cac coming=u2d44 coming_end=u2d48
	places=u2d50 places_end=u2d54]]
local COLUMN, COLUMN_SIZE = shape "first=u0", 12
local TILE_SIZE = 0x2bbc
local TILE = shape [[health=d78 most=d7c marked_x=d6ac marked_damage=d6b4 marked_push=d6b8 marked_hidden=b6c0
	sign=s265c mark=s26f8 deadly=b2bb9 bump=b2790 building=s279c ground=s27b4 emerging=b27e8
	alert_on=b27f4 alert=s2838 frozen=b2aa1 shield=d2aa4 lava=b2ac8 terrain=d2ae0 pod=d2ae4 burning=d2aec
	spikes=b2af0 acid=b2af1 item=s2af4 smoke=b2b25 cracked=b2b26 pad=d2ba0 loss=d2ba8 shield_breaks=b2bac
	ice_breaks=b2bad]]
local UNIT = shape [[weapons=u4 weapons_end=u8 from_x=d18 from_y=d1c to_x=d20 to_y=d24 plan=d28 armed=d40 id=d48
	type=s94 team=db0 health=d8a8 most=d8ac change=d8b0 burning=b8d0 frozen=b8d1 acid=b8d3 shield=b8d4
	boosted=b8d5 infected=b8dc x=d8ec y=d8f0 active=b91c pushable=b91e turnable=b91f has_moved=b99e extra_moves=da64 neutral=b97c pilot=u980 base_move=d990 mech=b9e4
	number=d9a4 name=s9e8 before_x=da40 before_y=da44 undo=ba48 all_damage=da4c own_damage=da50 shield_breaks=bc49
	ice_breaks=bc4a extra=uc6c extra_end=uc70 webbed=bf81 faction=d10bc powered=b10c0 minor=b10d0 placed=d115c alert_on=b11a4 alert=s11e8 leader=d1318 owner=d1320]]
local POINTER, POINT = shape "at_it=u0", shape "x=d0 y=d4"
local WEAPON = shape [[id=s0 done=u18 done_end=u1c queued=u24 queued_end=u28 team=d70 done_2=u94 done_2_end=u98
	queued_2=ua0 queued_2_end=ua4 team_2=dec targets=u118 targets_end=u11c target_x=d124 target_y=d128 uses=d158
	first_x=d220 first_y=d224]]
local EFFECT_SIZE = 0x134
local EFFECT = shape [[x=d0 y=d4 damage=d8 push=dc shield=d10 fire=d18 ice=d1c injure=d20 smoke=d24 acid=d28
	crack=d2c image=s80 from_x=d9c from_y=da0 unit=sa4 unseen=bc4 no_picture=bc6 evacuate=bc7
	path=ucc path_end=ud0 kind=dd8 terrain=ddc item=s118]]

-- one object; nil when it cannot be read
local function one(which, at)
	if not at or at == 0 then return nil end
	local _, list = N.records(which(), at, 1, 0)
	return list and list[1]
end

local function many(which, first, last, size, most)
	if not first or not last or first == 0 or last <= first then return {} end
	local _, list = N.records(which(), first, math.min((last - first) / size, most or 400), size)
	return list or {}
end

local function flags(object, names)
	for _, name in ipairs(names) do object[name] = object[name] ~= 0 end
	return object
end

--[[
	The board is looked at in every frame and hardly ever changes. What is
	still the same is not taken apart again: the same tables are given back.
	So a tile or a unit that is the same table as before has not changed.
--]]
local rows = {}
local function same_or_new(key, which, at, count, stride, prepare)
	local old = rows[key]
	local hash, list = N.records(which(), at, count, stride, old and old.at == at and old.hash or nil)
	if not hash then return nil end
	if not list then return old.list end
	for i, object in ipairs(list) do prepare(object, i) end
	rows[key] = { at = at, hash = hash, list = list }
	return list
end

local TILE_FLAGS = { "deadly", "bump", "emerging", "shield", "frozen", "lava", "burning", "spikes", "acid", "smoke",
	"cracked", "shield_breaks", "ice_breaks", "alert_on", "marked_hidden" }
local UNIT_FLAGS = { "burning", "frozen", "acid", "shield", "boosted", "infected", "active", "pushable", "turnable", "has_moved",
	"neutral", "mech", "undo", "shield_breaks", "ice_breaks", "webbed", "powered", "minor", "alert_on" }

--[[
	A whole board.
	  tiles    64 of them, column by column of the game; B.tile finds one
	  units    in the order in which the Vek attack
	  coming   the places where Vek are about to come up

	Of a tile
	  sign     the picture with which the surroundings mark it: something will
	           happen there before the Vek attack. deadly says how bad it is
	  mark     the name of the words that belong to the mark, or to something a
	           mission is about
	  pad      1 or 2 for the two colours of teleporter pads, else 0
	  loss     what the shown shot would take from a building
--]]
function B.read(at)
	local head = one(BOARD, at)
	local columns = head and many(COLUMN, head.columns, head.columns + B.SIDE * COLUMN_SIZE, COLUMN_SIZE)
	if not columns or #columns < B.SIDE then return nil end
	local out = { at = at, tiles = {}, units = {}, coming = {}, first_number = head.first_number }
	for x = 0, B.SIDE - 1 do
		local list = same_or_new(x, TILE, columns[x + 1].first, B.SIDE, TILE_SIZE, function(tile, i)
			flags(tile, TILE_FLAGS)
			tile.x, tile.y = x, i - 1
		end)
		if not list then return nil end
		for y = 1, B.SIDE do out.tiles[#out.tiles + 1] = list[y] end
	end
	for _, slot in ipairs(many(POINTER, head.units, head.units_end, 4, 80)) do
		local list = same_or_new("unit " .. slot.at_it, UNIT, slot.at_it, 1, 0, function(unit)
			flags(unit, UNIT_FLAGS)
			-- some things that a mission is about stand on the side of the Vek,
			-- such as vats of acid, and are none
			unit.vek = unit.team == B.VEK and not (unit.neutral and unit.minor)
			unit.covers = many(POINT, unit.extra, unit.extra_end, 8, 4)
		end)
		if list then out.units[#out.units + 1] = list[1] end
	end
	local coming = many(POINTER, head.coming, head.coming_end, 4, 40)
	for i, p in ipairs(many(POINT, head.places, head.places_end, 8, 40)) do
		out.coming[i] = { x = p.x, y = p.y, unit = coming[i] and coming[i].at_it }
	end
	-- the game does not show who comes first, so in the order of the names
	table.sort(out.coming, function(a, b)
		if a.y ~= b.y then return a.y > b.y end
		return a.x > b.x
	end)
	return out
end

function B.inside(x, y)
	return x ~= nil and y ~= nil and x >= 0 and x < B.SIDE and y >= 0 and y < B.SIDE
end

function B.tile(board, x, y)
	return B.inside(x, y) and board.tiles[x * B.SIDE + y + 1] or nil
end

-- The units on a tile. A mech that was destroyed can lie below another unit.
-- A dam and a train cover a second tile, given as a distance from the first.
-- With a place: whether the unit would cover the tile if it stood there.
function B.covers(unit, x, y, place)
	place = place or unit
	if place.x == x and place.y == y then return true end
	for _, p in ipairs(unit.covers) do
		if place.x + p.x == x and place.y + p.y == y then return true end
	end
	return false
end

-- all the tiles of a unit
function B.places(unit)
	local out = { { x = unit.x, y = unit.y } }
	for i, p in ipairs(unit.covers) do out[i + 1] = { x = unit.x + p.x, y = unit.y + p.y } end
	return out
end

function B.units_on(board, x, y)
	local out = {}
	for _, u in ipairs(board.units) do
		if B.covers(u, x, y) then out[#out + 1] = u end
	end
	return out
end

function B.unit_by_id(board, id)
	for _, u in ipairs(board.units) do
		if u.id == id then return u end
	end
	return nil
end

function B.unit_at(board, at)
	for _, u in ipairs(board.units) do
		if u.at == at then return u end
	end
	return nil
end

-- ------------------------------------------------------------- weapons

-- The weapon a unit holds in a place: 0 moving, 1 and 2 its weapons, 50 the
-- repair.
local REPAIR_AT = 0x68
function B.weapon_object(unit, index)
	if not index or index < 0 or index > 60 then return nil end
	if index == B.REPAIR then
		-- it has a place of its own beside the row of the weapons
		local at = G.peek("u", unit.at, REPAIR_AT)
		return at and at ~= 0 and at or nil
	end
	local at = unit.weapons + index * 8
	if unit.weapons == 0 or at >= unit.weapons_end then return nil end
	local at_it = G.peek("u", at)
	return at_it and at_it ~= 0 and at_it or nil
end

--[[
	A step of an attack: a tile with what is done to it. A damage of 1000 kills,
	500 does nothing by itself, less than 0 repairs. A push goes in a direction
	from 0 to 3, 4 is none, 6 turns the attack of the unit there around. For
	fire, smoke, acid and so on 1 brings it and 2 takes it away.

	A step without a tile is the way of a unit from the first of its points to
	the last.
--]]
local function effects(first, last)
	local list = many(EFFECT, first, last, EFFECT_SIZE, 200)
	for _, e in ipairs(list) do
		-- the game leaves these out of its pictures
		e.unseen, e.no_picture = e.unseen ~= 0, e.no_picture ~= 0
		e.evacuate = e.evacuate ~= 0
		if e.path ~= 0 and e.path_end > e.path then e.points = many(POINT, e.path, e.path_end, 8, 64) end
	end
	return list
end

--[[
	A weapon as the game has worked it out for this moment.
	  id        its name in the game
	  targets   the tiles that can be chosen, the coloured ones on the screen
	  now       what happens at once when it is used
	  later     what it does when the turn of its unit comes
	  first     the first tile that was chosen, for weapons that take two
	  uses      how often it can still be used, if that is limited at all
--]]
function B.weapon(at)
	local w = one(WEAPON, at)
	if not w then return nil end
	local out = { at = at, id = w.id, target = { x = w.target_x, y = w.target_y }, uses = w.uses }
	-- some weapons count tiles past the edge as well, which nobody can choose
	out.targets = {}
	for _, p in ipairs(many(POINT, w.targets, w.targets_end, 8, 200)) do
		if B.inside(p.x, p.y) then out.targets[#out.targets + 1] = p end
	end
	-- a weapon that takes two tiles keeps what it does in a second place
	-- once the first one is chosen
	local chosen = B.inside(w.first_x, w.first_y)
	if chosen then out.first = { x = w.first_x, y = w.first_y } end
	local first_empty = w.done_end <= w.done and w.queued_end <= w.queued
	if chosen and first_empty then
		out.now, out.later = effects(w.done_2, w.done_2_end), effects(w.queued_2, w.queued_2_end)
	else
		out.now, out.later = effects(w.done, w.done_end), effects(w.queued, w.queued_end)
	end
	return out
end

-- What a unit is about to do when its turn comes, nil without a plan.
function B.plan(unit)
	if unit.plan < 0 then return nil end
	local at = B.weapon_object(unit, unit.plan)
	return at and B.weapon(at)
end

-- The weapon the player has chosen for a unit, with the tiles it reaches.
function B.armed(unit)
	if unit.armed < 0 then return nil end
	local at = B.weapon_object(unit, unit.armed)
	local w = at and B.weapon(at)
	if w then w.index = unit.armed end
	return w
end

-- ---------------------------------------------------- the running battle

local BATTLE_IN_CAMPAIGN, BATTLE_VTABLE = 0xc204, 0x830148
local BATTLE = shape [[vtable=u0 board=u4 cursor_x=d1c cursor_y=d20 selected=u148 hovered=u14c phase=dfc8
	mission=sfd4 test=b170c simulation=b170d zone=u18f4 zone_end=u18f8 moved=u392c moved_end=u3930 may_act=b4178 environment=s427c
	resets=d455c uses=d4564 placing=d42fc held=b3928 grid_at=u1c94 tip=u3918 tip_end=u391c goals=u23f4 goals_end=u23f8]]
-- the power grid that the battle shows: that of the campaign, but the combat
-- simulation has one of its own. loss is what the shown shot would cost
local GRID = shape "power=d4 most=d8 loss=dc"

-- phases of a battle
B.TURN, B.ATTACKS, B.ARRIVALS, B.DEPLOYMENT = 0, 1, 2, 3

--[[
	The order in which things happen after the player's turn, as the game shows
	it while its key for that is held: what there is of each kind, and how many
	attacks. The number of the first Vek is one more than what comes before.
--]]
local ORDER, ORDER_AT = shape [[fire=b18c smoke=b18d psion=b18e healing=b18f tentacle=b190 signs=b191 arrivals=b193
	vek=d194 others=d198]], 0x1e78
-- An objective: its text with the two numbers that stand in it.
local GOAL, GOAL_SIZE = shape "id=s0 first=s18 second=s30 state=d48 kind=d4c worth=d50", 0x58
local TURNS_LEFT = 0x2494

function B.battle_object()
	local campaign = G.campaign_object()
	local at = campaign and G.peek("u", campaign, BATTLE_IN_CAMPAIGN)
	if not at or at == 0 or G.peek("u", at) ~= N.get("a", BATTLE_VTABLE) then return nil end
	return at
end

-- The mission of a battle as the scripts of the game know it, nil without one.
function B.mission(battle)
	local ok, found = pcall(function() return GAME:GetMission(battle.mission) end)
	return ok and type(found) == "table" and found or nil
end

--[[
	The last battle has two parts, each with a board of its own, in the same
	region. The scripts of the game know which part it is: only the first has
	another one after it.
--]]
local function part_of(battle)
	local mission = B.mission(battle)
	return mission and mission.NextPhase or ""
end

--[[
	Everything about the battle that is going on, nil without one. It is read
	once per frame at most; fresh reads it again at once.
--]]
local kept, kept_at
function B.now(fresh)
	if not N.reading then return nil end
	local frame = N.frame()
	if not fresh and kept_at == frame then return kept end
	kept, kept_at = nil, frame
	local at = B.battle_object()
	local battle = at and one(BATTLE, at)
	local board = battle and B.read(battle.board)
	if not board then return nil end
	battle.at, battle.board_at, battle.part = at, battle.board, part_of(battle)
	for name, value in pairs(board) do
		if name ~= "at" then battle[name] = value end
	end
	battle.may_act, battle.test, battle.simulation = battle.may_act ~= 0, battle.test ~= 0, battle.simulation ~= 0
	-- the combat simulation lets nobody end the turn until its tip is followed
	battle.held = battle.held ~= 0
	-- the first of the tips that the battle has, on the screen or not
	battle.tip = battle.tip ~= battle.tip_end and battle.tip or nil
	local grid = one(GRID, battle.grid_at)
	battle.grid, battle.most_grid, battle.grid_loss = grid and grid.power, grid and grid.most, grid and grid.loss or 0
	battle.selected, battle.hovered = B.unit_at(battle, battle.selected), B.unit_at(battle, battle.hovered)
	battle.zone = many(POINT, battle.zone, battle.zone_end, 8, 64)
	battle.moved = many(POINTER, battle.moved, battle.moved_end, 4, 20)
	kept = battle
	return battle
end

function B.order(battle)
	if not battle.order then battle.order = one(ORDER, battle.at + ORDER_AT) or {} end
	return battle.order
end

--[[
	The objectives as the game keeps them. The number changes whenever one of
	them does; when it is the one that was given, there is no list.
--]]
local function goals(battle, known)
	local count = (battle.goals_end - battle.goals) / GOAL_SIZE
	if battle.goals == 0 or count < 1 then return 0, {} end
	return N.records(GOAL(), battle.goals, math.min(count, 12), GOAL_SIZE, known)
end

--[[
	The objectives of the mission with the numbers they have at this moment.
	  state  0 open, 1 failed, 2 done
	  kind   what they pay: 0 reputation, 1 power, 2 a reactor core
	  worth  how much of it
--]]
function B.objectives(battle)
	local out, _, list = {}, goals(battle)
	local function words(id) return A.game_text(id or "") or A.clean(id or "") end
	for i, o in ipairs(list or {}) do
		out[i] = {
			text = A.game_text(o.id or "", words(o.first), words(o.second)) or A.clean(o.id or ""),
			state = o.state, kind = o.kind, worth = o.worth,
		}
	end
	return out
end

-- A number that changes whenever an objective does.
local marks
function B.objective_marks(battle)
	marks = goals(battle, marks) or 0
	return marks
end

function B.turns_left(battle)
	return G.peek("d", battle.at, TURNS_LEFT) or 0
end
