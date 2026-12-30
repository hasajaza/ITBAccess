--[[
	Tiles in words.

	A tile has the name that the game draws at the edge of its board: a letter
	from A to H and a number from 1 to 8. In the game's own numbers x goes
	from 0 at row 8 to 7 at row 1, and y from 0 at column H to 7 at column A.
--]]
local A = ...
local G = A.game

local T = {}
A.tiles = T

local LETTERS = "HGFEDCBA"

function T.name(x, y)
	return LETTERS:sub(y + 1, y + 1) .. (8 - x)
end

--[[
	A direction of the game: 0 to 3. The board stands on one of its corners,
	so "up" alone would be ambiguous. The row or column is named with it, and
	up is the way the up arrow goes.
--]]
local TOWARDS = { [0] = "toward_h", "toward_1", "toward_a", "toward_8" }

function T.direction(number)
	return A.text(TOWARDS[number] or "nothing_here")
end

-- "A1, A3 and B2" for a list of places with x and y, sorted by name
function T.names(places)
	local out = {}
	for i, p in ipairs(places) do out[i] = T.name(p.x, p.y) end
	table.sort(out)
	return A.list_text(out)
end

-- ------------------------------------------------------------- one board

-- numbers of the game for the ground
local BUILDING, WATER, CHASM = 1, 3, 9
local GROUND = {
	[2] = "tile_rubble", [3] = "tile_water", [4] = "tile_mountain", [5] = "tile_ice", [6] = "tile_forest",
	[7] = "tile_sand", [9] = "tile_chasm", [11] = "tile_fire", [12] = "tile_acid", [14] = "tile_lava",
}

--[[
	The name of a building that a mission is about. The tile knows only its
	picture, and the game's table of buildings gives the name to it.
--]]
function T.building_name(picture)
	for id, def in pairs(_G) do
		if type(id) == "string" and id:sub(1, 4) == "Str_" and type(def) == "table" and def.Image == picture then
			return A.game_text(id .. "_Name") or A.clean(def.Name)
		end
	end
	return nil
end

local function volcano_name()
	local tip = type(TILE_TOOLTIPS) == "table" and TILE_TOOLTIPS.supervolcano
	return tip and tip[1] or A.text("tile_mountain")
end

-- what a special ground is, from the name of its picture
function T.ground_name(tile)
	local name = tile.ground:gsub("%.png$", "")
	local belt = name:match("^conveyor(%d)$")
	if belt then return A.text("tile_belt", T.direction(tonumber(belt))) end
	if name == "snow" or name == "" then return nil end          -- only another look
	local known = { ground_rail = "tile_rail", ground_grass = "tile_grass", square_missilesilo = "tile_silo" }
	for part, word in pairs(known) do
		if name:sub(1, #part) == part then return A.text(word) end
	end
	return nil                                                    -- a picture of another mod
end

--[[
	The volcano of the last island is one picture upon four tiles, which are
	mountains. Three of them have a part of it, the one in the corner has
	nothing special and lies behind it.
--]]
local function volcano_tiles(board)
	local out = {}
	for _, t in ipairs(board.tiles) do
		if t.ground:find("^supervolcano") then
			out[T.name(t.x, t.y)] = t
			if t.ground:find("_M") then out[T.name(t.x - 1, t.y - 1)] = { x = t.x - 1, y = t.y - 1 } end
		end
	end
	return out
end

function T.item_name(id)
	local def = rawget(_G, id)
	local tip = type(def) == "table" and def.Tooltip
	local text = type(TILE_TOOLTIPS) == "table" and TILE_TOOLTIPS[tip or ""]
	return A.game_text("Tile_" .. tostring(tip) .. "_Title") or text and text[1] or A.clean((id:gsub("^Item_", ""):gsub("_", " ")))
end

-- what the game explains about something that lies on a tile
function T.item_about(id)
	local def = rawget(_G, id)
	local tip = type(def) == "table" and def.Tooltip
	if type(tip) ~= "string" then return nil end
	local text = type(TILE_TOOLTIPS) == "table" and TILE_TOOLTIPS[tip]
	return A.game_text("Tile_" .. tip .. "_Text") or text and (A.game_text(text[2]) or A.clean(text[2])) or nil
end

--[[
	A whole board as lines, one for each kind of thing, such as
	"Mountain: A3, B7 and C1". The usual ground is left out. The order is
	what matters most first: the Vek, the units, what the mission is about,
	the buildings, and then the ground.
--]]
function T.summary(board)
	local groups, order = {}, {}
	local function add(rank, name, place)
		local key = rank .. name
		if not groups[key] then
			groups[key] = { rank = rank, name = name, places = {} }
			order[#order + 1] = groups[key]
		end
		table.insert(groups[key].places, place)
	end
	for _, place in ipairs(board.coming) do add(1, A.text("tile_coming"), place) end
	for _, unit in ipairs(board.units) do add(2, G.unit_name(unit.type), unit) end
	local volcano = volcano_tiles(board)
	for _, place in pairs(volcano) do add(5, volcano_name(), place) end
	for _, t in ipairs(board.tiles) do
		if volcano[T.name(t.x, t.y)] then
			-- told already
		elseif t.terrain == BUILDING then
			if t.building ~= "" then
				add(3, T.building_name(t.building) or A.text("tile_special"), t)
			else
				add(4, A.text("tile_building"), t)
			end
		elseif t.terrain == WATER and t.lava then
			add(6, A.text("tile_lava"), t)
		elseif t.terrain == WATER and t.acid then
			add(6, A.text("tile_acid"), t)
		elseif GROUND[t.terrain] then
			add(6, A.text(GROUND[t.terrain]), t)
		elseif t.acid then
			add(6, A.text("tile_acid"), t)
		end
		if t.item ~= "" then add(5, T.item_name(t.item), t) end
		-- below water and in a chasm nothing is seen of a special ground
		local seen = t.ground ~= "" and t.terrain ~= WATER and t.terrain ~= CHASM and not volcano[T.name(t.x, t.y)]
		local ground = seen and T.ground_name(t)
		if ground then add(6, ground, t) end
		if t.fire and t.terrain ~= 11 then add(7, A.text("tile_burning"), t) end
		if t.smoke then add(7, A.text("tile_smoke"), t) end
		if t.cracked then add(7, A.text("tile_cracked"), t) end
		if t.frozen then add(7, A.text("tile_frozen"), t) end
	end
	table.sort(order, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.name < b.name
	end)
	local out = {}
	for i, g in ipairs(order) do out[i] = g.name .. ": " .. T.names(g.places) end
	return out
end
