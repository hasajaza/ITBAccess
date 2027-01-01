--[[
	Where the game keeps a campaign: the two maps, the islands and their
	regions, the missions, and what the player owns.

	This goes on where game.lua ends, with the same rules: the places belong to
	Into the Breach 1.2.93, everything here only reads, and what cannot be read
	is nil. The game's own Lua table of the regions, RegionData, is not used:
	it is written when the game is saved and is out of date in between.

	Only what a player can see on the screen or call up there may be told.
	The game knows more than it shows: a region that is not available yet has a
	name and its objectives already. What is hidden is marked here as such.
--]]
local A = ...
local G = A.game
local peek = G.peek

local C = {}
A.campaign = C

local function flag(object, offset)
	return (peek("b", object, offset) or 0) ~= 0
end

local function pointer(object, offset)
	local at = peek("u", object, offset)
	return at and at ~= 0 and at or nil
end

-- a text by its name, or what stands there when it is no name of a text
local function words(object, offset)
	local id = peek("s", object, offset)
	if not id or id == "" then return nil end
	return A.game_text(id) or A.clean(id)
end

-- For what is asked several times in a frame about the same object: the answer
-- is worked out once per frame.
local function once(work_out)
	local number, about, answer = nil, nil, nil
	return function(object)
		if not number or number ~= A.scene.number or about ~= object then
			number, about, answer = A.scene.number, object, work_out(object)
		end
		return answer
	end
end

-- ------------------------------------------------------------ the maps

local MAP = 0x04                             -- in the campaign's object
local PANEL = 0x5624                         -- the mechs and what an island offers at its end
local WORKSHOP = 0x5674                      -- the window in which mechs are upgraded
local GRID = 0xc03c                          -- the power grid

--[[
	Where the campaign stands now. Asked by several screens in every frame, so
	it is read once per frame.
	  world     true on the map with the islands, false on that of one island
	  moving    true while the game goes from one map to the other
	  island    number of the island the player is on, from 0 on
	  over      number of the island under the pointer, -1 for none, 4 the last
	  opened    the region whose mission is being shown
	  hovered   the region under the pointer
	  finished  the island is done and can be left
	  reward    a perfect island: its reward has not been taken yet
--]]
local kept = {}

function C.map()
	if kept.number == A.scene.number and kept.number then return kept.map end
	kept = { number = A.scene.number }
	local campaign = G.campaign_object()
	if not campaign then return nil end
	local m, panel = campaign + MAP, campaign + PANEL
	kept.map = {
		campaign = campaign, object = m,
		world = flag(m, 0x5320), moving = flag(m, 0x5278),
		island = peek("d", m, 0x5238) or -1, over = peek("d", m, 0x5324) or -1,
		opened = pointer(m, 0x5240), hovered = pointer(m, 0x5244),
		finished = flag(panel, 0x5d5e), reward = flag(panel, 0x5d5c),
		battle = pointer(campaign, 0xc204), grid = campaign + GRID,
	}
	return kept.map
end

-- What the player owns; the rest of the bar at the top is only drawn.
local owned = once(function(campaign)
	return {
		reputation = peek("d", campaign, 0x848c), cores = peek("d", campaign, 0x8490),
		power = peek("d", campaign, GRID + 4), most_power = peek("d", campaign, GRID + 8),
	}
end)

-- A power grid, that of the campaign or of a battle. The defense, in percent,
-- is the sum the game works out each time it draws it.
function C.grid(at)
	local power, most = peek("d", at, 4), peek("d", at, 8)
	local a, b, c = peek("d", at, 0xe0), peek("d", at, 0xec), peek("d", at, 0x138)
	if not (power and most and a and b and c) then return nil end
	return { power = power, most = most, defense = a + b + c }
end

function C.resources(map) return owned(map.campaign) end

--[[
	The three mechs, as the game's card about a mech has them: with the name
	the player gave them, and with what pilot and upgrades add. pilot is the
	name of who flies it, nil when nobody does.
--]]
function C.mechs(map)
	local out = {}
	for i, slot in ipairs(G.vector(map.campaign + WORKSHOP, 0x248, 4, 3)) do
		local mech = pointer(slot, 0)
		if mech then
			local m = G.mech_type(peek("s", mech, 0x94))
			local pilot = pointer(mech, 0x980)
			m.object, m.weapons = mech, {}
			for _, id in ipairs(G.mech(mech).weapons) do m.weapons[#m.weapons + 1] = G.weapon_name(id) end
			m.pilot = pilot and A.clean(peek("s", pilot, 0x14)) or nil
			pcall(function()
				local unit = Game:GetPawn(i - 1)
				m.name, m.health, m.move = unit:GetMechName(), unit:GetHealth(), unit:GetMoveSpeed()
				m.flying, m.armoured = unit:IsFlying(), unit:IsArmor()
			end)
			out[#out + 1] = m
		end
	end
	return out
end

-- The mech whose upgrades are being shown, nil while that window is closed.
function C.workshop_mech(map)
	if not flag(map.campaign + WORKSHOP, 0x04) then return nil end
	return pointer(map.campaign + WORKSHOP, 0x244)
end

-- ------------------------------------------------------------- islands

local ISLANDS, ISLAND_SIZE = 0x5334, 0x16c   -- in the map
C.LAST_ISLAND = 4

--[[
	One of the four islands. open is false for one the profile has not opened
	yet; the game shows only how many islands that takes.
--]]
function C.island(map, number)
	local at = pointer(map.object, ISLANDS)
	if not at then return nil end
	at = at + number * ISLAND_SIZE
	local needed = peek("d", at, 0x00) or 0
	return {
		number = number, id = peek("s", at, 0x04), needed = needed,
		open = needed <= G.islands_unlocked(), secured = flag(at, 0x15c),
		name = words(at, 0x1c), short = words(at, 0xdc), about = words(at, 0x11c),
		ceo = words(at, 0x94), environment = words(at, 0x134),
	}
end

-- The CEO with this portrait, by the name of its picture.
function C.ceo_by_picture(picture)
	local map = C.map()
	for number = 0, map and 3 or -1 do
		local island = C.island(map, number)
		local corporation = island and rawget(_G, island.id)
		if type(corporation) == "table" and corporation.CEO_Image == picture then return island.ceo end
	end
	return nil
end

-- The last island is there when two islands are secured.
function C.last_island_open(map)
	return (peek("d", map.object, 0x5234) or 0) >= 2 or flag(map.object, 0x5340)
end

--[[
	The Vek of an island as its threat scanner lists them, and their leader.
	The game draws their pictures there; these are their names.
--]]
function C.scanner(number)
	local ok, types = pcall(function()
		if not GAME.Bosses or #GAME.Bosses == 0 then return nil end
		return GAME:GetIslandList(number + 1)
	end)
	if not ok or type(types) ~= "table" or #types < 2 then return nil end
	local names = {}
	for i, id in ipairs(types) do names[i] = G.unit_name(id) end
	return names, table.remove(names)
end

-- Where the game draws an island or a region, in the units of the pointer.
function C.area(which)
	if not A.native.map_area then return nil end
	local x, y, w, h = A.native.map_area(which)
	return x and { x = x, y = y, w = w, h = h } or nil
end

-- ------------------------------------------------------------- regions

C.HIDDEN, C.MISSION, C.DONE, C.LOST = 0, 1, 2, 3
local NO_MISSION = "Mission_Test"
local RESULTS, RESULT_SIZE = 0x4e14, 0x8c

local function region_at(map, at, number)
	local state, mission, name = peek("d", at, 0x485c) or 0, peek("s", at, 0x1228), peek("s", at, 0x4df0)
	return {
		object = at, number = number, state = state, mission = mission,
		-- A region that is not available yet has a name that the game does not
		-- show. true_name is for comparisons only and must never be said.
		name = state ~= C.HIDDEN and A.clean(name) or nil, true_name = name or "",
		last = flag(at, 0x501c),
		-- The head office waits for its mission and looks like a region that is
		-- done. In a campaign that was loaded no such region knows its mission
		-- any more, but a mission has left its results.
		empty = state == C.DONE and mission == NO_MISSION and #G.vector(at, RESULTS, RESULT_SIZE, 1) == 0,
	}
end

-- The regions of the island in the game's own order.
function C.regions(map)
	local out = {}
	for i, slot in ipairs(G.vector(map.object, 0x1f4, 4, 20)) do
		local at = pointer(slot, 0)
		if at then out[#out + 1] = region_at(map, at, i - 1) end
	end
	return out
end

function C.last_region(map)
	local at = pointer(map.object, 0x5380)
	return at and region_at(map, at, -1) or nil
end

-- the region with this object, one of the island or that of the final mission
function C.region(map, object)
	if object == pointer(map.object, 0x5380) then return C.last_region(map) end
	for _, r in ipairs(C.regions(map)) do
		if r.object == object then return r end
	end
	return nil
end

--[[
	The objectives of a region. kind is what one pays: 0 reputation, 1 power
	for the grid, 2 a reactor core, 3 a time pod; worth is how much of it, and
	reached how much was earned, once the mission is over. The game shows the
	rewards of every region, but the words only of those that are available.
--]]
local function objectives_at(object, offset)
	local out = {}
	for _, at in ipairs(G.vector(object, offset, RESULT_SIZE, 12)) do
		out[#out + 1] = {
			text = A.game_text(peek("s", at, 0x00), words(at, 0x18) or "", words(at, 0x30) or "")
				or A.clean(peek("s", at, 0x00)),
			kind = peek("d", at, 0x48) or 0, worth = peek("d", at, 0x50) or 0, reached = peek("d", at, 0x4c) or 0,
		}
	end
	return out
end

function C.objectives(region)
	return objectives_at(region.object, RESULTS)
end

-- The same as the screen after a battle has them. The region gets them later.
function C.results(victory_screen)
	return objectives_at(victory_screen, 0x5a0)
end

local function mission(region)
	local ok, found = pcall(function() return GAME:GetMission(region.mission) end)
	return ok and type(found) == "table" and found or nil
end

-- The name of the text that says how bad it is in a region.
function C.threat(region)
	if region.last then return "Mission_Final" end
	if region.state == C.LOST then return "Mission_Failed" end
	if region.state ~= C.MISSION then return "Mission_None" end
	local ok, level = pcall(function() return mission(region):GetDiffMod() end)
	return ok and ({ "Mission_Easy", "Mission_Hard" })[level] or "Mission_Normal"
end

-- The surroundings of a mission in the game's own words: their name and what
-- they do. Nil for a mission in which they do nothing.
function C.environment(m)
	local id = m and m.Environment
	local def = type(id) == "string" and id ~= "Env_Null" and rawget(_G, id)
	if type(def) ~= "table" then return nil end
	local name = A.game_text(id .. "_Name") or A.clean(def.Name)
	if name == "" then return nil end
	return name, A.game_text(id .. "_Text") or A.clean(def.Text)
end

--[[
	The warning about the surroundings that the game shows for a mission, with
	its name and explanation. Nil when there is none.
--]]
function C.warning(region)
	if region.state ~= C.MISSION or region.last then return nil end
	local text = A.clean(peek("s", region.object, 0x44d0))
	-- a warning can be the name of a text that is empty; then there is none
	if text == "" or not A.game_text(text) and text:match("^%w+_[%w_]+$") then return nil end
	local name, about = C.environment(mission(region))
	return { text = A.game_text(text) or text, name = name, about = about }
end

-- What the CEO says about a mission. The game thinks of it when the region is
-- opened for the first time.
function C.briefing(region)
	return words(region.object, 0x4dd8)
end

--[[
	What an opened region is doing: "open", "opening", "closing", "starting"
	or nil. Only when it is open does it take a press.
--]]
function C.region_phase(region)
	local at = region.object
	if flag(at, 0x49f0) then return "starting" end
	if flag(at, 0x4a0c) then return "closing" end
	if flag(at, 0x49c8) then return "opening" end
	return flag(at, 0x49dc) and "open" or nil
end

--[[
	The regions a region has a border with, as numbers. They are from the
	game's own table for the shape of each island.
--]]
function C.borders(map, region)
	local island = rawget(_G, "Network_Island_" .. tostring(map.island))
	local list = type(island) == "table" and island[tostring(region.number)]
	return type(list) == "table" and list or {}
end

-- ----------------------------------------------------- store and reward

--[[
	Something that changes hands: a weapon, a pilot, reactor cores or power for
	the grid. Things on offer have the names of weapon and pilot, things of the
	player only their objects, and the store keeps those in a place of its own.
	  price   what it costs in reputation
	  count   how many there are, -1 for as many as one likes
--]]
local ITEM_SIZE = 0x164

-- from the values of a thing as they are in the memory
local function fill_in(thing)
	local function id(name, object, inside)
		local text = name or ""
		if text == "" and object then text = peek("s", object, inside) or "" end
		return text ~= "" and text or nil
	end
	local weapon = thing.weapon_object ~= 0 and thing.weapon_object or nil
	local pilot = thing.pilot_object ~= 0 and thing.pilot_object or nil
	thing.price, thing.weapon_object, thing.pilot_object = math.max(0, -thing.price), weapon, pilot
	thing.weapon, thing.pilot = id(thing.weapon, weapon, 0x00), id(thing.pilot, pilot, 0x78)
	thing.pilot_name = pilot and A.clean(peek("s", pilot, 0x14)) or nil
	return thing
end

local function item(at)
	return fill_in {
		price = peek("d", at, 0x18) or 0, count = peek("d", at, 0xf4) or 0,
		power = peek("d", at, 0x20) or 0, cores = peek("d", at, 0xf8) or 0,
		weapon = peek("s", at, 0x70), pilot = peek("s", at, 0x88),
		weapon_object = peek("u", at, 0x80) or 0, pilot_object = peek("u", at, 0x11c) or 0,
	}
end

--[[
	The store of an island. Its focus goes through three rows: what can be
	bought, the weapons and the pilots that can be given away.
--]]
local STORE_ITEM = 400
local ROWS = { [0] = 0x1c, 0x34, 0x28 }

-- A row is read as one block. As long as nothing in it changes, its things
-- are the same tables.
local row_shape, rows = nil, {}

local function store_row(object, row)
	local first, last = pointer(object, ROWS[row]), peek("u", object, ROWS[row] + 4) or 0
	if not first or last <= first then return {} end
	row_shape = row_shape or A.native.shape("price=d18 power=d20 weapon=s70 pilot=s88 count=df4 cores=df8 weapon_object=u164 pilot_object=u16c")
	local had = rows[row]
	local hash, list = A.native.records(row_shape, first, math.min((last - first) / STORE_ITEM, 60), STORE_ITEM,
		had and had.first == first and had.hash or nil)
	if not hash then return {} end
	if list then
		for _, thing in ipairs(list) do fill_in(thing) end
		rows[row] = { first = first, hash = hash, list = list }
	end
	return rows[row].list
end

C.store = once(function(object)
	local out = {
		row = peek("d", object, 0x1e40) or 0, column = peek("d", object, 0x1e3c) or 0,
		can_undo = peek("u", object, 0x40) ~= peek("u", object, 0x44), rows = {},
	}
	for row = 0, 2 do out.rows[row] = store_row(object, row) end
	return out
end)

-- The reputation one gets for giving something away. That is the game's own
-- rule, and the number it writes above the picture.
function C.brings(thing)
	return thing.pilot_object and G.pilot_has(thing.pilot_object, "Popular") and 4 or 1
end

-- The reward for a perfect island. While the CEO talks, nothing can be chosen.
function C.rewards(object)
	local out = { choosing = peek("d", object, 0x594) == 1, focus = peek("d", object, 0x184) or 0 }
	for i, at in ipairs(G.vector(object, 0x16c, ITEM_SIZE, 3)) do out[i] = item(at) end
	return out
end

--[[
	The time pod on the screen after a battle, nil while that screen still
	shows the results. The game keeps everything that was in it in one item.
--]]
function C.pod(screen)
	if not flag(screen, 0x490) then return nil end
	local all = item(screen + 0x2e8)
	local out = { open = flag(screen, 0x4ba), things = {} }
	if all.weapon or all.pilot then
		out.things[1] = {
			weapon = all.weapon, pilot = all.pilot, pilot_name = all.pilot_name,
			weapon_object = all.weapon_object, pilot_object = all.pilot_object, cores = 0, power = 0,
		}
	end
	if all.cores > 0 then out.things[#out.things + 1] = { cores = all.cores, power = 0 } end
	return out
end

-- Who flew the mechs of the battle this screen is about, from left to right.
function C.crew(screen)
	local out = {}
	for i, slot in ipairs(G.vector(screen, 0x20, 4, 8)) do
		local mech = pointer(slot, 0)
		local pilot = mech and (pointer(mech, 0x980) or pointer(mech, 0xa6c))
		out[i] = pilot and A.clean(peek("s", pilot, 0x14)) or ""
	end
	return out
end

-- the weapons and pilots that the three mechs carry, by their objects
local carried = once(function(campaign)
	local out = {}
	for _, slot in ipairs(G.vector(campaign + WORKSHOP, 0x248, 4, 3)) do
		local mech = pointer(slot, 0)
		if mech then
			out[pointer(mech, 0x980) or 0] = true
			for _, weapon in ipairs(G.vector(mech, 0x04, 8, 12)) do out[pointer(weapon, 0) or 0] = true end
		end
	end
	return out
end)

-- True when one of the three mechs carries this weapon or this pilot.
function C.in_use(map, thing)
	local objects = carried(map.campaign)
	return thing.pilot_object and objects[thing.pilot_object] or thing.weapon_object and objects[thing.weapon_object] or false
end

-- ------------------------------------------------- the map of a mission

--[[
	The small map in the box of an opened region, tile by tile. x and y count
	from 0 on as in the game's Lua.
	  terrain    number as in TERRAIN_WATER
	  health     of a building or a mountain, and most, what it has when whole
	  ground     name of the picture of a special ground, as in "conveyor0.png"
	  building   name of a building with a name of its own, as in "Str_Power"
	  item       name of what lies there, as in "Item_Mine"
	  smoke, fire, acid, lava, cracked, frozen   true when it is so
	units are those that stand there, as type, x and y. coming are the places
	where the game has marked Vek; it does not show which ones they are, so
	nothing more is given here.
--]]
local SIDE, TILE_SIZE = 8, 0x2bbc

function C.board(region)
	local board = pointer(region.object, 0x258)
	local columns = board and pointer(board, 0x50)
	if not columns then return nil end
	local out = { tiles = {}, units = {}, coming = {} }
	for x = 0, SIDE - 1 do
		local column = pointer(columns, x * 12)
		for y = 0, SIDE - 1 do
			local at = column and column + y * TILE_SIZE
			if not at then return nil end
			out.tiles[#out.tiles + 1] = {
				x = x, y = y, terrain = peek("d", at, 0x2ae0) or 0,
				health = peek("d", at, 0x78), most = peek("d", at, 0x7c),
				ground = peek("s", at, 0x27b4) or "", building = peek("s", at, 0x279c) or "",
				item = peek("s", at, 0x2af4) or "",
				smoke = flag(at, 0x2b25), fire = (peek("d", at, 0x2aec) or 0) ~= 0, acid = flag(at, 0x2af1),
				lava = flag(at, 0x2ac8), cracked = flag(at, 0x2b26), frozen = flag(at, 0x2aa1),
			}
		end
	end
	for _, slot in ipairs(G.vector(board, 0x3c, 4, 60)) do
		local unit = pointer(slot, 0)
		if unit then
			out.units[#out.units + 1] = { type = peek("s", unit, 0x94), x = peek("d", unit, 0x8ec), y = peek("d", unit, 0x8f0) }
		end
	end
	for _, place in ipairs(G.vector(board, 0x2d50, 8, 60)) do
		out.coming[#out.coming + 1] = { x = peek("d", place, 0), y = peek("d", place, 4) }
	end
	return out
end
